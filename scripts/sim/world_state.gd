class_name WorldState
extends RefCounted

## Things that change during a match: the tide, the wind, how far you can see
## and a coarse grid of ski wear. Tide, wind and visibility follow seeded
## timelines from a map spec's features, worked out from the sim tick alone,
## so the same seed and tick always give the same values. Values are kept
## rounded (centimetres, tenths of a m/s, whole metres) so both ends hold
## exactly the same numbers. A client works them out from the tick and the
## map's features too, so only the seed and the wear go over the network.

## Sim ticks per second.
const TICK_RATE := 60
## The tide level where a map has no water, in centimetres.
const DRY_CM := -1000000
## How far you can see when no storm is on, in metres.
const CLEAR_SIGHT := 1200
## Wear grid cell size in metres, and the most wear a cell holds.
const WEAR_CELL := 8.0
const WEAR_MAX := 255
## A skier on loose ground marks the cell under them every MARK_TICKS ticks
## with MARK wear, about 16 a pass across a cell at 30 m/s.
const MARK_TICKS := 6
const MARK := 6
## Ticks per lost point of wear, so a full cell fades in about four minutes.
const FADE_TICKS := 60
## A snapshot repeats cells written in the last WINDOW ticks, so a client that
## misses a few snapshots in a row still gets them.
const WINDOW := 32
## Each snapshot also resends up to REFRESH_CELLS worn cells, walking the grid
## from where the last one stopped and looking at no more than REFRESH_SCAN
## cells, so a client that missed more than WINDOW catches up in time.
const REFRESH_CELLS := 40
const REFRESH_SCAN := 4096
## Changed cells kept for the drawn lines before it's simpler to redo them all.
const TOUCHED_MAX := 2048

var seed_value := 0
var tick := 0
var features: Array[Dictionary] = []

## The timeline values now, rounded.
var tide_cm := DRY_CM
var wind_dm := Vector2i.ZERO
var sight := CLEAR_SIGHT

## Wear grid: side cells along each side from origin (x, z), each cell's wear
## when last written and the tick it was written. A cell loses 1 wear each
## time the tick passes a multiple of fade_ticks, worked out when it's read,
## so a value sent at one tick fades the same on both ends.
var origin := Vector2.ZERO
var side := 0
var wear := PackedByteArray()
var wear_ticks := PackedInt32Array()
var fade_ticks := FADE_TICKS
## Cells written in the last WINDOW ticks, index to tick.
var recent: Dictionary[int, int] = {}
var last_write := -1
## Where the next snapshot's refresh starts. Network only, not sim state.
var _refresh_at := 0
## Cells whose wear changed by a write or from the network, for the drawn
## lines to pick up, and true when the whole grid changed. Not sim state.
var touched := PackedInt32Array()
var touched_all := false


## Takes a spec's features and a seed and works out the values for tick.
func setup(spec_features: Array[Dictionary], world_seed: int) -> void:
	features = spec_features.duplicate(true)
	seed_value = world_seed
	_sample_into(tick)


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
	touched_all = true


## Moves the timeline to a sim tick. Match calls it once a tick.
func step(sim_tick: int) -> void:
	tick = sim_tick
	_sample_into(tick)
	if tick % 8 == 0 and not recent.is_empty():
		for index: int in recent.keys():
			if recent[index] <= tick - WINDOW:
				recent.erase(index)


# Read accessors for soldiers, projectiles and vehicles.

## How deep the water is over a spot at height y, in metres, 0 when dry.
func water_depth_at(at: Vector3) -> float:
	return maxf(0.0, water_level_at(at) - at.y)


## True if the map has a feature of a kind (MapSpec.TIDE, WIND or STORM).
func has_feature(kind: String) -> bool:
	for feature in features:
		if feature.get("kind", "") == kind:
			return true
	return false


## Seconds until the next storm starts closing in, looking up to ahead
## seconds on, 0 while one is on and -1 for none in that time. Checks every
## second along the timeline.
func storm_in(ahead: float) -> float:
	if sight < CLEAR_SIGHT:
		return 0.0
	if not has_feature(MapSpec.STORM):
		return -1.0
	for k in range(1, ceili(ahead) + 1):
		if sample(tick + k * TICK_RATE).sight < CLEAR_SIGHT:
			return float(k)
	return -1.0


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
	var fade := maxi(1, fade_ticks)
	return maxi(0, value - (tick / fade - wear_ticks[index] / fade))


## Adds wear to the cell under a spot, up to WEAR_MAX. Server sim only.
func add_wear(at: Vector2, amount: int) -> void:
	var index := cell_index(at)
	if index < 0 or amount <= 0:
		return
	wear[index] = mini(WEAR_MAX, cell_wear(index) + amount)
	wear_ticks[index] = tick
	recent[index] = tick
	last_write = tick
	_touch(index)


## Notes a changed cell for the drawn lines. With nothing reading them, as on
## a server, the list turns into one "everything changed".
func _touch(index: int) -> void:
	if touched_all:
		return
	if touched.size() >= TOUCHED_MAX:
		touched.clear()
		touched_all = true
		return
	touched.append(index)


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


func _sample_into(at_tick: int) -> void:
	var now := sample(at_tick)
	tide_cm = now.tide
	wind_dm = now.wind
	sight = now.sight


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


## Everything, for saving or a client joining: the seed, the grid size and
## each worn cell's value now. The timeline values come from the seed.
func get_state() -> Dictionary:
	var state := {"full": true, "seed": seed_value, "n": side}
	var live := PackedInt32Array()
	if any_wear():
		for index in wear.size():
			if wear[index] != 0 and cell_wear(index) > 0:
				live.append(index)
	state["c"] = pack_cells(live)
	return state


## What changed lately, for a snapshot: wear cells written in the last
## WINDOW ticks and a short walk of the grid ("r", the cells from x to y, all
## of which the client takes). Wear goes as packed cells, about 2 to 3 bytes
## each. Empty when nothing changed.
func snapshot() -> Dictionary:
	var state := {}
	var since := tick - WINDOW
	var cells := {}
	for index: int in recent:
		if recent[index] > since:
			cells[index] = true
	if any_wear() and side > 0:
		var start := _refresh_at
		var at := start
		var total := side * side
		var found := 0
		var looked := 0
		while looked < mini(REFRESH_SCAN, total) and found < REFRESH_CELLS:
			if wear[at] != 0 and cell_wear(at) > 0:
				cells[at] = true
				found += 1
			at += 1
			looked += 1
			if at >= total:
				break
		_refresh_at = 0 if at >= total else at
		state["r"] = Vector2i(start, at)
	if not cells.is_empty():
		var indices := PackedInt32Array(cells.keys())
		indices.sort()
		state["c"] = pack_cells(indices)
	return state


## Sorted cells as bytes: for each, the gap from the last one as a varint
## (7 bits a byte) and its wear now.
func pack_cells(indices: PackedInt32Array) -> PackedByteArray:
	var out := PackedByteArray()
	var last := -1
	for index in indices:
		var gap := index - last - 1
		last = index
		while gap >= 0x80:
			out.append((gap & 0x7f) | 0x80)
			gap >>= 7
		out.append(gap)
		out.append(cell_wear(index))
	return out


## Takes a full state from get_state() or a snapshot() delta at a sim tick,
## and works the timeline values out for that tick.
func set_state(state: Dictionary, sim_tick: int) -> void:
	tick = sim_tick
	if state.get("full") == true:
		if state.get("seed") is int and state.seed != seed_value:
			seed_value = state.seed
		wear.fill(0)
		wear_ticks.fill(0)
		recent.clear()
		last_write = -1
		touched_all = true
	_sample_into(tick)
	if state.has("n") and state.n != side:
		return
	var walked: Variant = state.get("r")
	if walked is Vector2i:
		for index in range(clampi(walked.x, 0, wear.size()), clampi(walked.y, 0, wear.size())):
			if wear[index] != 0:
				wear[index] = 0
				_touch(index)
	var packed: Variant = state.get("c")
	if not packed is PackedByteArray:
		return
	var bytes: PackedByteArray = packed
	var index := -1
	var k := 0
	while k + 1 < bytes.size():
		var gap := 0
		var shift := 0
		while k < bytes.size() and bytes[k] >= 0x80 and shift < 28:
			gap |= (bytes[k] & 0x7f) << shift
			shift += 7
			k += 1
		if k + 1 >= bytes.size():
			return
		gap |= bytes[k] << shift
		index += gap + 1
		var value := bytes[k + 1]
		k += 2
		if index >= wear.size():
			return
		wear[index] = value
		wear_ticks[index] = tick
		_touch(index)
		if value > 0:
			last_write = maxi(last_write, tick)
