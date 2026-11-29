extends SceneTree

## Checks the world state: the same seed gives the same tide, wind and
## visibility timeline and another seed doesn't, a map with no features keeps
## the defaults, wear adds up, caps and fades, a match's get_state() and
## set_state() carry it all, and snapshot deltas are empty when nothing
## changed and bring a client to the server's state, lost snapshots and all.
## The timeline isn't sent: a client works it out from the seed and tick.
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . -s tests/world_state_test.gd

const GRID_CORNER := Vector2(-768.0, -768.0)
const GRID_SIZE := 1536.0

var checks := TestWorld.Checks.new()


func _initialize() -> void:
	_run.call_deferred()


func _spec() -> MapSpec:
	var spec := MapSpec.new()
	spec.add_tide(2.0, 9.0, 90.0, 0.4)
	spec.add_wind(30.0, 60.0, Vector2(2.0, 12.0), 20.0)
	spec.add_storm(1200.0, 180.0, 240.0, 60.0, 15.0)
	return spec


func _world(spec: MapSpec, world_seed: int) -> WorldState:
	var world := WorldState.new()
	world.setup(spec.features, world_seed)
	world.setup_grid(GRID_CORNER, GRID_SIZE)
	return world


func _timeline(world: WorldState, ticks: int) -> Array:
	var values := []
	for at in range(0, ticks, 30):
		world.step(at)
		values.append([world.tide_cm, world.wind_dm, world.sight])
	return values


func _run() -> void:
	var spec := _spec()
	var first := _timeline(_world(spec, 7), 60 * 600)
	var again := _timeline(_world(spec, 7), 60 * 600)
	var other := _timeline(_world(spec, 8), 60 * 600)
	checks.check(first == again, "the same seed gives the same timeline")
	checks.check(first != other, "another seed gives another timeline")
	var tides := first.map(func(v: Array) -> int: return v[0])
	var sights := first.map(func(v: Array) -> int: return v[2])
	checks.check(tides.min() >= 195 and tides.max() <= 905 and tides.max() - tides.min() > 300,
		"the tide rises and falls between low and high (%d to %d cm)" % [tides.min(), tides.max()])
	checks.check(sights.max() == 1200 and sights.min() <= 200, "a storm closes visibility in and clears again")
	var speeds := first.map(func(v: Array) -> float: return Vector2(v[1]).length() * 0.1)
	checks.check(speeds.max() <= 12.01 and speeds.min() > 0.5, "the wind stays within its speeds")
	var looked := _world(spec, 7).sample(60 * 300)
	checks.check([looked.tide, looked.wind, looked.sight] == first[600], "sample() looks ahead to the same values")

	var plain := _world(MapSpec.new(), 7)
	plain.step(5000)
	checks.check(plain.tide_cm == WorldState.DRY_CM and plain.wind_dm == Vector2i.ZERO and plain.sight == WorldState.CLEAR_SIGHT,
		"a map with no features keeps the defaults")
	checks.check(plain.water_level_at(Vector3.ZERO) < -1000.0 and plain.wind_at(Vector3.ZERO) == Vector3.ZERO and plain.visibility() == 1200.0,
		"the read accessors give no water, no wind and clear sight on it")
	var bay := MapSpec.new()
	bay.add_tide(3.0, 3.0, 60.0, 0.0, Rect2(-100.0, -100.0, 200.0, 200.0))
	var bay_world := _world(bay, 1)
	checks.check(is_equal_approx(bay_world.water_level_at(Vector3(10.0, 0.0, 10.0)), 3.0) and bay_world.water_level_at(Vector3(500.0, 0.0, 0.0)) < -1000.0,
		"a tide with an area only floods inside it")

	_check_wear()
	await _check_skiing()
	await _check_match(spec)
	_check_snapshots(spec)
	_check_shot_drift()
	checks.finish(self)


func _check_wear() -> void:
	var world := _world(MapSpec.new(), 1)
	world.step(100)
	var spot := Vector2(12.0, -40.0)
	world.add_wear(spot, 100)
	world.add_wear(spot + Vector2(1.0, 1.0), 100)
	checks.check(world.cell_wear(world.cell_index(spot)) == 200, "wear adds up in a cell")
	world.add_wear(spot, 100)
	checks.check(world.cell_wear(world.cell_index(spot)) == WorldState.WEAR_MAX and is_equal_approx(world.wear_at(spot), 1.0), "wear caps at WEAR_MAX")
	world.step(100 + world.fade_ticks * 55)
	checks.check(world.cell_wear(world.cell_index(spot)) == 200, "wear fades 1 every fade_ticks")
	world.step(100 + world.fade_ticks * 400)
	checks.check(world.wear_at(spot) == 0.0 and not world.any_wear(), "wear fades out")
	world.add_wear(Vector2(9000.0, 0.0), 50)
	checks.check(world.cell_index(Vector2(9000.0, 0.0)) == -1 and not world.any_wear(), "wear off the grid is ignored")


## A match on flat ground with two skiers, one skiing a line along x and one
## standing. Returns [match, skier].
func _ski_match(ground: Terrain, match_seed: int) -> Array:
	var game := Match.new(match_seed)
	game.running = false
	game.terrain = ground
	game.world_state.setup_grid(ground.origin, ground.size())
	root.add_child(game)
	var input := TestWorld.Scripted.new()
	input.command.buttons = PlayerCommand.SKI
	input.command.yaw = -PI * 0.5
	var skier := game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(-150.0, 0.05, 20.0)), input)
	game.add_soldier(1, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, -60.0)), TestWorld.Scripted.new())
	skier.velocity = Vector3.RIGHT * 30.0
	game.prepare_terrain()
	return [game, skier]


func _check_skiing() -> void:
	var heights := PackedFloat32Array()
	heights.resize(97 * 97)
	var ground := Terrain.new(96, 4.0, Vector2(-192.0, -192.0), heights, heights)
	root.add_child(ground)
	var made := _ski_match(ground, 4)
	var game: Match = made[0]
	var skier: Soldier = made[1]
	for n in 120:
		game.step(1.0 / 60.0)
	var world := game.world_state
	var line := 0
	for x in range(-146, -98, 8):
		if world.wear_at(Vector2(x, 20.0)) > 0.0:
			line += 1
	checks.check(skier.skiing and line == 6, "skiing on the ground wears a line of cells (%d of 6, at %.0f m/s)" % [line, skier.horizontal_speed()])
	checks.check(world.wear_at(Vector2(0.0, -60.0)) == 0.0, "standing doesn't wear the ground")
	var copy_made := _ski_match(ground, 9)
	var copy: Match = copy_made[0]
	copy.set_state(game.get_state())
	for n in 240:
		game.step(1.0 / 60.0)
		copy.step(1.0 / 60.0)
	checks.check(copy.world_state.get_state() == world.get_state() and copy.world_state.wear_at(Vector2(skier.global_position.x - 20.0, 20.0)) > 0.0,
		"a restored match wears the same cells")
	game.queue_free()
	copy.queue_free()
	ground.queue_free()
	await process_frame


func _check_match(spec: MapSpec) -> void:
	var game := Match.new(5)
	game.running = false
	game.world_state.setup(spec.features, 5)
	game.world_state.setup_grid(GRID_CORNER, GRID_SIZE)
	root.add_child(game)
	for index in 300:
		game.step(1.0 / 60.0)
		if index % 10 == 0:
			game.world_state.add_wear(Vector2(index, index * 0.5), 40)
	var copy := Match.new(1)
	copy.running = false
	copy.world_state.setup(spec.features, 1)
	copy.world_state.setup_grid(GRID_CORNER, GRID_SIZE)
	root.add_child(copy)
	var saved := game.get_state()
	copy.set_state(saved)
	checks.check(saved.has("world") and copy.world_state.get_state() == game.world_state.get_state(),
		"a match's get_state() and set_state() carry the world state")
	var at := Vector3(40.0, 0.0, 20.0)
	checks.check(copy.world_state.water_level_at(at) == game.world_state.water_level_at(at)
		and copy.world_state.wind_at(at) == game.world_state.wind_at(at)
		and copy.world_state.visibility() == game.world_state.visibility()
		and copy.world_state.wear_at(Vector2(40.0, 20.0)) == game.world_state.wear_at(Vector2(40.0, 20.0))
		and game.world_state.wear_at(Vector2(40.0, 20.0)) > 0.0,
		"the copy reads the same water, wind, visibility and wear")
	for index in 600:
		game.step(1.0 / 60.0)
		copy.step(1.0 / 60.0)
	checks.check(copy.world_state.get_state() == game.world_state.get_state(), "the restored match runs the same timeline on")
	var bytes := var_to_bytes(game.get_state(false, true).get("world", {})).size()
	print("  a match snapshot's world delta is %d bytes" % bytes)
	game.queue_free()
	copy.queue_free()
	await process_frame


func _check_snapshots(spec: MapSpec) -> void:
	var calm := _world(MapSpec.new(), 3)
	calm.step(4)
	var calm_client := _world(MapSpec.new(), 3)
	calm_client.set_state(calm.get_state(), 4)
	calm.step(4 + WorldState.WINDOW + 4)
	checks.check(calm.snapshot().is_empty(), "a snapshot with nothing changed is empty")

	var server := _world(spec, 11)
	var client := _world(spec, 2)
	server.step(0)
	var full := server.get_state()
	print("  a full world state with no wear is %d bytes" % var_to_bytes(full).size())
	client.set_state(full, 0)
	checks.check(client.get_state() == full, "a full state round trips")
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var sizes := []
	var lost := 0
	for at in range(1, 60 * 90):
		server.step(at)
		# 32 skiers wearing a line each.
		for skier in 32:
			var spot := Vector2(-600.0 + skier * 37.0, 0.0) + Vector2(at * 0.5, skier * 3.0).rotated(skier * 0.2)
			server.add_wear(spot, 3)
		if at % 4 != 0:
			continue
		var delta := server.snapshot()
		sizes.append(var_to_bytes(delta).size())
		# Lose a third of the snapshots, and a long run of them once.
		if rng.randf() < 0.33 or (at > 2000 and at < 2400):
			lost += 1
			continue
		client.set_state(delta, at)
	# Some more snapshots, none lost, so the refresh walks the whole grid.
	var cells := server.side * server.side
	var live := 0
	for index in cells:
		if server.cell_wear(index) > 0:
			live += 1
	var walk := (cells / WorldState.REFRESH_SCAN + live / WorldState.REFRESH_CELLS + 3) * 4
	print("  %d worn cells, caught up within %.1f s" % [live, walk / 60.0])
	for at in range(60 * 90, 60 * 90 + walk):
		server.step(at)
		if at % 4 == 0:
			client.set_state(server.snapshot(), at)
	client.step(server.tick)
	checks.check(client.get_state() == server.get_state(),
		"a client catches up from deltas with %d of %d snapshots lost" % [lost, sizes.size()])
	sizes.sort()
	print("  snapshot world deltas with 32 skiers: median %d bytes, largest %d (uncompressed)" % [sizes[sizes.size() / 2], sizes[-1]])
	checks.check(sizes[-1] <= 1200, "a snapshot's wear with 32 skiers stays within 1.2 KB (largest %d bytes)" % sizes[-1])
	var raw := var_to_bytes(server.snapshot())
	print("  that deflated: %d bytes from %d" % [raw.compress(FileAccess.COMPRESSION_DEFLATE).size(), raw.size()])

	var steady := _world(spec, 11)
	steady.step(60 * 30)
	steady.step(60 * 30 + WorldState.WINDOW + 4)
	var quiet := steady.snapshot()
	checks.check(quiet.is_empty(), "a snapshot with only the timeline moving is empty")
	var joined := _world(spec, 2)
	joined.set_state(steady.get_state(), steady.tick)
	joined.set_state({}, steady.tick + 600)
	steady.step(steady.tick + 600)
	checks.check([joined.tide_cm, joined.wind_dm, joined.sight] == [steady.tide_cm, steady.wind_dm, steady.sight],
		"a client works the tide, wind and visibility out from the seed and the tick")


## Online, a shot between snapshots is drawn carried on by the same gravity,
## wind and drag the server steps it with, from where it was drawn before.
func _check_shot_drift() -> void:
	var game := Match.new(3)
	game.world_state.wind_dm = Vector2i(100, 0)
	var replica := MatchReplica.new()
	replica.game = game
	var shot := Projectile.new()
	shot.id = 1
	shot.weapon = Weapon.MORTAR
	shot.position = Vector3(0.0, 50.0, 0.0)
	shot.velocity = Vector3(0.0, 20.0, -30.0)
	shot.age = 1.0
	var weapon := Weapon.all[Weapon.MORTAR]
	var delta := 1.0 / 60.0
	var at := shot.position
	var velocity := shot.velocity
	var ticks := 4
	for k in ticks:
		velocity += Vector3.DOWN * weapon.gravity * delta
		velocity += game.world_state.wind_at(at) * weapon.wind * delta
		if weapon.drag > 0.0:
			velocity *= maxf(1.0 - weapon.drag * delta, 0.0)
		at += velocity * delta
	var drawn := replica.projectile_ahead(shot, shot.position, ticks * delta)
	checks.check(drawn.distance_to(at) < 0.05, "a shot is drawn where the server steps it (%.3f m off)" % drawn.distance_to(at))
	var still := game.world_state.wind_dm
	game.world_state.wind_dm = Vector2i.ZERO
	var calm := replica.projectile_ahead(shot, shot.position, ticks * delta)
	game.world_state.wind_dm = still
	checks.check(drawn.x - calm.x > 0.001, "the wind carries a drawn mortar shell along (%.3f m)" % (drawn.x - calm.x))
	var before := Vector3(0.5, 50.0, 0.0)
	replica.shot_origins = {1: before}
	replica.elapsed = 0.0
	checks.check(replica.projectile_position(shot).distance_to(before) < 0.001, "a new snapshot doesn't move a drawn shot")
	replica.elapsed = MatchReplica.SNAP_SECONDS
	checks.check(replica.projectile_position(shot).distance_to(shot.position) < 0.001, "after a snapshot's time it's at the snapshot, a snapshot behind like the soldiers")
	replica.elapsed = MatchReplica.SNAP_SECONDS * 3.0
	checks.check(replica.projectile_position(shot).distance_to(shot.position) < 0.001, "a late snapshot doesn't carry it past the last one")
	replica.shot_origins = {}
	replica.elapsed = MatchReplica.SNAP_SECONDS * 0.5
	checks.check(replica.projectile_position(shot).distance_to(replica.projectile_ahead(shot, shot.position, -MatchReplica.SNAP_SECONDS * 0.5)) < 0.001, "between snapshots it's on the arc")
	# A young shot's muzzle offset fades along the same clock, so the next
	# snapshot starts where this one left off.
	shot.age = 0.05
	shot.muzzle_offset = Vector3(0.3, -0.2, 0.0)
	replica.elapsed = MatchReplica.SNAP_SECONDS
	var left_off := replica.projectile_position(shot)
	var next := Projectile.new()
	next.id = 1
	next.weapon = shot.weapon
	next.muzzle_offset = shot.muzzle_offset
	next.age = shot.age + MatchReplica.SNAP_SECONDS
	next.velocity = shot.velocity + (Vector3.DOWN * weapon.gravity + game.world_state.wind_at(shot.position) * weapon.wind) * MatchReplica.SNAP_SECONDS
	next.position = replica.projectile_ahead(shot, shot.position, MatchReplica.SNAP_SECONDS)
	replica.shot_origins = {}
	replica.elapsed = 0.0
	checks.check(replica.projectile_position(next).distance_to(left_off) < 0.02, "a young shot's muzzle offset doesn't step at a snapshot (%.3f m)" % replica.projectile_position(next).distance_to(left_off))
	game.free()
