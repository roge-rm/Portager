class_name WorldState
extends RefCounted

## Things that change during a match: the tide, the wind, how far you can see
## and a coarse grid of ski wear. Tide, wind and visibility follow seeded
## timelines from a map spec's features, worked out from the sim tick alone,
## so the same seed and tick always give the same values. Values are kept
## rounded (centimetres, tenths of a m/s, whole metres) so both ends hold
## exactly the same numbers and a snapshot only carries ones that changed.

## Sim ticks per second.
const TICK_RATE := 60
## The tide level where a map has no water, in centimetres.
const DRY_CM := -1000000
## How far you can see when no storm is on, in metres.
const CLEAR_SIGHT := 1200
## Wear grid cell size in metres, and the most wear a cell holds.
const WEAR_CELL := 8.0
const WEAR_MAX := 255
## A snapshot repeats changes from this many ticks back, so a client that
## misses a few snapshots in a row still gets them.
const WINDOW := 32
## The wear grid is resent a band of rows at a time, one band per snapshot,
## so a client that missed more than WINDOW catches up within BANDS snapshots.
const BANDS := 16

var seed_value := 0
var tick := 0
var features: Array[Dictionary] = []

## The synced values, rounded.
var tide_cm := DRY_CM
var wind_dm := Vector2i.ZERO
var sight := CLEAR_SIGHT
## The tick each of those last changed.
var tide_changed := 0
var wind_changed := 0
var sight_changed := 0

## Wear grid: side cells along each side from origin (x, z), each cell's wear
## when last written and the tick it was written. A cell loses 1 wear every
## fade_ticks ticks after that, worked out when it's read.
var origin := Vector2.ZERO
var side := 0
var wear := PackedByteArray()
var wear_ticks := PackedInt32Array()
var fade_ticks := 30
## Cells written in the last WINDOW ticks, index to tick.
var recent: Dictionary[int, int] = {}
var last_write := -1
## Which wear band the next snapshot sends. Network only, not sim state.
var _band := 0


## Takes a spec's features and a seed and works out the values for tick.
func setup(spec_features: Array[Dictionary], world_seed: int) -> void:
	features = spec_features.duplicate(true)
	seed_value = world_seed
	_sample_into(tick, true)


## Lays the wear grid over a square of the given size from its -x, -z corner.
func setup_grid(corner: Vector2, size: float) -> void:
	origin = corner
	side = maxi(0, ceili(size / WEAR_CELL))
	wear = PackedByteArray()
	wear.resize(side * side)
	wear_ticks = PackedInt32Array()
	wear_ticks.resize(side * side)
	recent.clear()
	last_write = -1


## Moves the timeline to a sim tick. Match calls it once a tick.
func step(sim_tick: int) -> void:
	tick = sim_tick
	_sample_into(tick, false)
	if tick % 8 == 0 and not recent.is_empty():
		for index: int in recent.keys():
			if recent[index] <= tick - WINDOW:
				recent.erase(index)


# Read accessors for soldiers, projectiles and vehicles.

## The water surface height at a spot, or DRY_CM / 100 metres where there's
## no water.
func water_level_at(at: Vector3) -> float:
	if tide_cm == DRY_CM:
		return DRY_CM * 0.01
	for feature in features:
		if feature.kind == MapSpec.TIDE and feature.has("area") and not (feature.area as Rect2).has_point(Vector2(at.x, at.z)):
			return DRY_CM * 0.01
	return tide_cm * 0.01


## The wind at a spot in m/s, flat along x and z.
func wind_at(_at: Vector3) -> Vector3:
	return Vector3(wind_dm.x * 0.1, 0.0, wind_dm.y * 0.1)


## How far you can see right now, in metres.
func visibility() -> float:
	return float(sight)


## A spot's wear from 0 (none) to 1 (worn as far as it goes).
func wear_at(at: Vector2) -> float:
	var index := cell_index(at)
	return 0.0 if index < 0 else cell_wear(index) / float(WEAR_MAX)


## The cell a spot is in, or -1 off the grid.
func cell_index(at: Vector2) -> int:
	if side == 0:
		return -1
	var x := floori((at.x - origin.x) / WEAR_CELL)
	var z := floori((at.y - origin.y) / WEAR_CELL)
	if x < 0 or z < 0 or x >= side or z >= side:
		return -1
	return z * side + x


## A cell's wear now, after fading.
func cell_wear(index: int) -> int:
	var value := wear[index]
	if value == 0:
		return 0
	return maxi(0, value - (tick - wear_ticks[index]) / maxi(1, fade_ticks))


## Adds wear to the cell under a spot, up to WEAR_MAX. Server sim only.
func add_wear(at: Vector2, amount: int) -> void:
	var index := cell_index(at)
	if index < 0 or amount <= 0:
		return
	wear[index] = mini(WEAR_MAX, cell_wear(index) + amount)
	wear_ticks[index] = tick
	recent[index] = tick
	last_write = tick


## True while any cell could still have wear left.
func any_wear() -> bool:
	return last_write >= 0 and tick - last_write < WEAR_MAX * maxi(1, fade_ticks)


## The values a timeline gives at any tick, for looking ahead (a storm on its
## way) as well as now: {tide, wind, sight}, rounded like the synced values.
func sample(at_tick: int) -> Dictionary:
	var seconds := at_tick / float(TICK_RATE)
	var tide := -INF
	var wind := Vector2.ZERO
	var seen := INF
	var has_tide := false
	var has_storm := false
	for k in features.size():
		var feature := features[k]
		var kind: String = feature.get("kind", "")
		if kind == MapSpec.TIDE:
			has_tide = true
			tide = maxf(tide, _tide(feature, k, seconds))
		elif kind == MapSpec.WIND:
			wind += _wind(feature, k, seconds)
		elif kind == MapSpec.STORM:
			has_storm = true
			seen = minf(seen, _storm(feature, k, seconds))
	return {
		"tide": roundi(tide * 100.0) if has_tide else DRY_CM,
		"wind": Vector2i(roundi(wind.x * 10.0), roundi(wind.y * 10.0)),
		"sight": roundi(seen) if has_storm else CLEAR_SIGHT,
	}


func _sample_into(at_tick: int, force: bool) -> void:
	var now := sample(at_tick)
	if force or now.tide != tide_cm:
		tide_cm = now.tide
		tide_changed = at_tick
	if force or now.wind != wind_dm:
		wind_dm = now.wind
		wind_changed = at_tick
	if force or now.sight != sight:
		sight = now.sight
		sight_changed = at_tick


## A number from 0 to 1 for a feature, a step along its timeline and a slot,
## from the seed alone.
func _random(feature: int, step_index: int, slot: int) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 1000003 + feature * 7919 + step_index * 31 + slot
	return rng.randf()


func _tide(feature: Dictionary, k: int, seconds: float) -> float:
	var low: float = feature.low
	var high: float = feature.high
	var period: float = maxf(1.0, feature.period)
	var t := seconds + _random(k, -1, 0) * period
	var cycle := floori(t / period)
	var phase := t / period - cycle
	var top := high - (high - low) * float(feature.get("spread", 0.0)) * _random(k, cycle, 0)
	return low + (top - low) * (0.5 - 0.5 * cos(TAU * phase))


func _wind(feature: Dictionary, k: int, seconds: float) -> Vector2:
	var gust: float = maxf(1.0, feature.gust)
	var key := floori(seconds / gust)
	var blend := smoothstep(0.0, 1.0, seconds / gust - key)
	return _wind_key(feature, k, key).lerp(_wind_key(feature, k, key + 1), blend)


func _wind_key(feature: Dictionary, k: int, key: int) -> Vector2:
	var swing: float = feature.get("swing", 0.0)
	var angle := deg_to_rad(float(feature.heading) + swing * (_random(k, key, 0) * 2.0 - 1.0))
	var speeds: Vector2 = feature.speed
	return Vector2.from_angle(angle) * lerpf(speeds.x, speeds.y, _random(k, key, 1))


func _storm(feature: Dictionary, k: int, seconds: float) -> float:
	var every: float = maxf(1.0, feature.every)
	var length: float = clampf(feature.length, 0.0, every)
	var ramp: float = clampf(feature.get("ramp", 0.0), 0.0, length * 0.5)
	var window := floori(seconds / every)
	var start := window * every + _random(k, window, 0) * (every - length)
	var into := seconds - start
	var strength := 0.0
	if into > 0.0 and into < length:
		strength = 1.0 if ramp <= 0.0 else minf(1.0, minf(into, length - into) / ramp)
	return lerpf(feature.clear, feature.fog, strength)


## Everything, for saving or a client joining.
func get_state() -> Dictionary:
	var state := {"full": true, "seed": seed_value, "n": side, "t": tide_cm, "w": wind_dm, "s": sight}
	var live := PackedInt32Array()
	if any_wear():
		for index in wear.size():
			if cell_wear(index) > 0:
				live.append(index)
	_put_cells(state, live)
	return state


## What changed lately, for a snapshot: the rounded values that changed in
## the last WINDOW ticks, wear cells written in that time, and while there's
## any wear one band of the grid in full ("b"). Empty when nothing changed.
func snapshot() -> Dictionary:
	var state := {}
	var since := tick - WINDOW
	if tide_changed > since:
		state["t"] = tide_cm
	if wind_changed > since:
		state["w"] = wind_dm
	if sight_changed > since:
		state["s"] = sight
	var cells := {}
	for index: int in recent:
		if recent[index] > since:
			cells[index] = true
	if any_wear() and side > 0:
		var band := _band
		_band = (_band + 1) % BANDS
		state["b"] = band
		var rows := ceili(side / float(BANDS))
		for index in range(mini(band * rows, side) * side, mini((band + 1) * rows, side) * side):
			if cell_wear(index) > 0:
				cells[index] = true
	if not cells.is_empty():
		var indices := PackedInt32Array(cells.keys())
		indices.sort()
		_put_cells(state, indices)
	return state


func _put_cells(state: Dictionary, indices: PackedInt32Array) -> void:
	if indices.is_empty() and not state.has("full"):
		return
	var values := PackedByteArray()
	var stamps := PackedInt32Array()
	values.resize(indices.size())
	stamps.resize(indices.size())
	for k in indices.size():
		values[k] = wear[indices[k]]
		stamps[k] = wear_ticks[indices[k]]
	state["c"] = indices
	state["a"] = values
	state["k"] = stamps


## Takes a full state from get_state() or a snapshot() delta at a sim tick.
## Keys a delta leaves out keep their values.
func set_state(state: Dictionary, sim_tick: int) -> void:
	tick = sim_tick
	if state.get("full") == true:
		if state.get("seed") is int and state.seed != seed_value:
			seed_value = state.seed
		wear.fill(0)
		wear_ticks.fill(0)
		recent.clear()
		last_write = -1
		tide_changed = tick
		wind_changed = tick
		sight_changed = tick
	if state.get("t") is int:
		tide_cm = state.t
		tide_changed = tick
	if state.get("w") is Vector2i:
		wind_dm = state.w
		wind_changed = tick
	if state.get("s") is int:
		sight = state.s
		sight_changed = tick
	if state.has("n") and state.n != side:
		return
	var band: Variant = state.get("b")
	if band is int and band >= 0 and band < BANDS and side > 0:
		var rows := ceili(side / float(BANDS))
		for index in range(mini(band * rows, side) * side, mini((band + 1) * rows, side) * side):
			wear[index] = 0
	var indices: Variant = state.get("c")
	var values: Variant = state.get("a")
	var stamps: Variant = state.get("k")
	if not indices is PackedInt32Array or not values is PackedByteArray or not stamps is PackedInt32Array:
		return
	if indices.size() != values.size() or indices.size() != stamps.size():
		return
	for k in indices.size():
		var index: int = indices[k]
		if index < 0 or index >= wear.size():
			continue
		wear[index] = values[k]
		wear_ticks[index] = stamps[k]
		last_write = maxi(last_write, stamps[k])
		if stamps[k] > tick - WINDOW:
			recent[index] = stamps[k]
