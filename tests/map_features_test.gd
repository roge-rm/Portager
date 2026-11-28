extends SceneTree

## Checks the map features on flat ground: deep water slows a runner and a
## skier and stops a ground vehicle, routes go round flooded points (and the
## tide on Gannet Reach floods some of them at high water), the wind pushes
## a mortar shell the same way on a restored match, and a storm cuts how far
## a bot sees.
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . -s tests/map_features_test.gd

const TICK := 1.0 / 60.0

var checks := TestWorld.Checks.new()


func _initialize() -> void:
	TestWorld.flat_ground(root)
	_run.call_deferred()


func ticks(count: int) -> void:
	for i in count:
		await physics_frame


## A tide that stays at level metres, only over area.
func _still_tide(level: float, area: Rect2) -> Array[Dictionary]:
	var spec := MapSpec.new()
	spec.add_tide(level, level, 60.0, 0.0, area)
	return spec.features


func _run() -> void:
	await _check_wading()
	await _check_vehicle()
	_check_routes()
	await _check_gannet()
	await _check_mortar()
	await _check_storm()
	checks.finish(self)


func _check_wading() -> void:
	var game := Match.new(3)
	game.running = false
	game.world_state.setup(_still_tide(1.0, Rect2(0.0, -500.0, 500.0, 1000.0)), 3)
	root.add_child(game)
	var run := TestWorld.Scripted.new()
	run.command.move = Vector2(0.0, 1.0)
	var ski := TestWorld.Scripted.new()
	ski.command.buttons = PlayerCommand.SKI
	var dry_run := game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(-100.0, 0.05, 0.0)), run)
	var wet_run := game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(100.0, 0.05, 0.0)), run)
	var dry_ski := game.add_soldier(1, Transform3D(Basis.IDENTITY, Vector3(-100.0, 0.05, 150.0)), ski)
	var wet_ski := game.add_soldier(1, Transform3D(Basis.IDENTITY, Vector3(100.0, 0.05, 150.0)), ski)
	for n in 10:
		game.step(TICK)
	dry_ski.velocity = Vector3(0.0, 0.0, -30.0)
	wet_ski.velocity = Vector3(0.0, 0.0, -30.0)
	for n in 60:
		game.step(TICK)
	checks.check(wet_run.wading() > 0.8 and dry_run.wading() == 0.0, "a soldier in a metre of water is wading (%.2f)" % wet_run.wading())
	checks.check(wet_run.horizontal_speed() < dry_run.horizontal_speed() * 0.6,
		"wading slows a runner (%.1f m/s against %.1f)" % [wet_run.horizontal_speed(), dry_run.horizontal_speed()])
	checks.check(dry_ski.horizontal_speed() > 25.0 and wet_ski.horizontal_speed() < 2.0,
		"deep water stops ski speed (%.1f m/s, dry %.1f)" % [wet_ski.horizontal_speed(), dry_ski.horizontal_speed()])
	game.queue_free()
	await process_frame


func _check_vehicle() -> void:
	var game := Match.new(12)
	# Water over z < -30.
	game.world_state.setup(_still_tide(1.0, Rect2(-500.0, -530.0, 1000.0, 500.0)), 12)
	root.add_child(game)
	var pad := game.fleet.add_pad(0, Vehicle.Kind.BIKE, Vector3.ZERO, 0.0)
	var input := TestWorld.Scripted.new()
	var pilot := game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, 8.0)), input)
	await ticks(4)
	var bike: Vehicle = game.fleet.hulls.get(pad.hull_id)
	if bike == null:
		checks.check(false, "the sled spawns")
		game.queue_free()
		return
	pilot.position = bike.position + Vector3(Vehicle.SIZE[bike.kind].x * 0.5 + 1.2, -bike.position.y + 0.05, 1.0)
	pilot.velocity = Vector3.ZERO
	await ticks(4)
	input.command.board_id = bike.entity_id
	input.command.buttons |= PlayerCommand.BOARD
	await ticks(2)
	input.command.buttons = 0
	input.command.board_id = 0
	await ticks(2)
	checks.check(pilot.vehicle_id == bike.entity_id, "the pilot boards the sled")
	input.command.move = Vector2(0.0, 1.0)
	await ticks(180)
	var stopped := bike.position.z
	checks.check(stopped > -33.0 and stopped < -20.0, "a ground vehicle stops at deep water (at z %.1f, water from -30)" % stopped)
	input.command.move = Vector2(0.0, -1.0)
	await ticks(40)
	checks.check(bike.position.z > stopped + 2.0, "and can back away from it")
	game.world_state.setup([], 12)
	input.command.move = Vector2(0.0, 1.0)
	await ticks(150)
	checks.check(bike.position.z < -45.0, "with the tide out it drives on (to z %.1f)" % bike.position.z)
	game.queue_free()
	await process_frame


func _check_routes() -> void:
	var graph := RouteGraph.new()
	var a := graph.add_point(Vector3(0.0, 0.0, 0.0))
	var low := graph.add_point(Vector3(50.0, -2.0, 0.0))
	var b := graph.add_point(Vector3(100.0, 0.0, 0.0))
	var round := graph.add_point(Vector3(50.0, 0.0, 70.0))
	graph.add_link(a, low, RouteGraph.Kind.RUN)
	graph.add_link(low, b, RouteGraph.Kind.RUN)
	graph.add_link(a, round, RouteGraph.Kind.RUN)
	graph.add_link(round, b, RouteGraph.Kind.RUN)
	var planner := RoutePlanner.new()
	checks.check(planner.plan(graph, a, b, 0.0, 100.0) == [a, low, b], "a dry route goes straight through the low point")
	var flooded := PackedByteArray()
	flooded.resize(4)
	flooded[low] = 1
	planner.flooded = flooded
	checks.check(planner.plan(graph, a, b, 0.0, 100.0) == [a, round, b], "a flooded point is routed round")
	checks.check(planner.plan(graph, a, low, 0.0, 100.0) == [a, low], "a route can still end at a flooded point")


func _check_gannet() -> void:
	var map := GameMap.make("gannet_reach")
	root.add_child(map)
	var game := ArenaMatch.make(root, map, 10.0, 3, 7)
	game.running = false
	var director := BotDirector.new(game, map.route_graph)
	var world := game.world_state
	checks.check(world.has_feature(MapSpec.TIDE), "Gannet Reach has a tide")
	var high := 0
	var low := 0
	for at in range(0, 60 * 240, 60):
		var tide: int = world.sample(at).tide
		if tide > world.sample(high).tide:
			high = at
		if tide < world.sample(low).tide:
			low = at
	world.step(high)
	director._refresh_flooded()
	var at_high := director.planner.flooded.count(1)
	world.step(low)
	director._refresh_flooded()
	var at_low := director.planner.flooded.count(1)
	checks.check(at_high > at_low and at_high > 0,
		"the high tide floods route points on Gannet Reach (%d at %.1f m, %d at %.1f m)" % [at_high, world.sample(high).tide * 0.01, at_low, world.sample(low).tide * 0.01])
	var stands_dry := true
	for team in 2:
		world.step(high)
		stands_dry = stands_dry and world.water_depth_at(map.stand_point(team)) == 0.0 and world.water_depth_at(map.spawn_point(team).origin) == 0.0
	checks.check(stands_dry, "the bases stay dry at high tide")
	var sites: Array[Vector3] = [map.pod_rest(), map.drop_point(0), map.drop_point(1)]
	for at in map.control_sites():
		sites.append(Vector3(at.x, map.surface_at(at.x, at.y), at.y))
	var sites_dry := sites.size() == 6
	for at in sites:
		sites_dry = sites_dry and world.water_depth_at(at) == 0.0
	checks.check(sites_dry, "Gannet Reach's pod, drops and hold points stay dry at high tide")
	game.queue_free()
	map.queue_free()
	await process_frame


## A mortar shell lobbed along +x in a match with a gusting wind towards +z,
## or none. With restore, a fresh match takes the state at tick 20 and flies
## the rest. Returns where it went off.
func _mortar_match(wind: bool, restore := false) -> Vector3:
	var features: Array[Dictionary] = []
	if wind:
		var spec := MapSpec.new()
		spec.add_wind(90.0, 30.0, Vector2(6.0, 12.0), 2.0)
		features = spec.features
	var game := Match.new(21)
	game.running = false
	game.world_state.setup(features, 21)
	root.add_child(game)
	var landed := [Vector3.INF]
	game.impacted.connect(func(_weapon: int, at: Vector3, _normal: Vector3) -> void: landed[0] = at)
	var shot := Projectile.new()
	shot.id = 500
	shot.weapon = Weapon.MORTAR
	shot.position = Vector3(-200.0, 2.0, 0.0)
	shot.velocity = Vector3(26.0, 18.0, 0.0)
	shot.bounces_left = 0
	game.projectiles.append(shot)
	for n in 20:
		game.step(TICK)
	var runner := game
	if restore:
		runner = Match.new(1)
		runner.running = false
		runner.world_state.setup(features, 1)
		root.add_child(runner)
		runner.impacted.connect(func(_weapon: int, at: Vector3, _normal: Vector3) -> void: landed[0] = at)
		runner.set_state(game.get_state())
	for n in 400:
		if not landed[0].is_finite():
			runner.step(TICK)
	game.queue_free()
	if runner != game:
		runner.queue_free()
	return landed[0]


func _check_mortar() -> void:
	var still := _mortar_match(false)
	var blown := _mortar_match(true)
	var replayed := _mortar_match(true, true)
	checks.check(still.is_finite() and absf(still.z) < 0.01, "a mortar shell with no wind lands on its line")
	checks.check(blown.is_finite() and blown.z > 3.0, "the wind pushes it off its line (%.1f m)" % blown.z)
	checks.check(replayed == blown, "a restored match lands it in the very same spot (%s and %s)" % [replayed, blown])
	await process_frame


func _check_storm() -> void:
	var game := Match.new(8)
	game.running = false
	var spec := MapSpec.new()
	spec.add_storm(1200.0, 150.0, 60.0, 60.0, 0.0)
	root.add_child(game)
	var graph := RouteGraph.new()
	graph.add_point(Vector3.ZERO)
	var director := BotDirector.new(game, graph)
	var facing := Basis(Vector3.UP, -PI * 0.5)
	var me := game.add_soldier(0, Transform3D(facing, Vector3(0.0, 0.05, 0.0)))
	var far := game.add_soldier(1, Transform3D(facing, Vector3(250.0, 0.05, 0.0)))
	await ticks(4)
	var clear := BotPerception.new()
	clear.reaction_time = 0.0
	clear.update(me, game, director)
	var seen_clear: bool = clear.contacts.has(far.entity_id) and clear.contacts[far.entity_id].visible
	game.world_state.setup(spec.features, 8)
	game.world_state.step(120)
	var stormy := BotPerception.new()
	stormy.reaction_time = 0.0
	stormy.update(me, game, director)
	var seen_storm: bool = stormy.contacts.has(far.entity_id) and stormy.contacts[far.entity_id].visible
	checks.check(game.world_state.visibility() == 150.0, "a storm closes visibility in to its fog distance")
	checks.check(seen_clear and not seen_storm, "a bot sees an enemy 250 m off in clear air but not in the storm")
	var warn := WorldState.new()
	var later := MapSpec.new()
	later.add_storm(1200.0, 150.0, 600.0, 60.0, 10.0)
	warn.setup(later.features, 4)
	var start := -1
	for at in range(0, 60 * 600, 60):
		if warn.sample(at).sight < WorldState.CLEAR_SIGHT:
			start = at
			break
	warn.step(maxi(0, start - 60 * 10))
	var coming := warn.storm_in(30.0)
	warn.step(start + 60 * 5)
	checks.check(start > 60 * 10 and coming > 0.0 and coming <= 11.0 and warn.storm_in(30.0) == 0.0,
		"storm_in() warns of a storm ten seconds off (%.0f s) and says when it's on" % coming)
	game.queue_free()
	await process_frame
