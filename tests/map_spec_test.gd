extends SceneTree

## Checks the map kit: Ochre Fold and a small test spec using every height
## layer each pass MapBuilder.spec_problems() (spawns reach both flags, both
## bases and every site, nothing stands in a blocker, lanes can be followed),
## their route links built at load fit a time budget, and the threaded link
## building gives the same links as working them out through surface_at()
## and blocked_at().
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . -s tests/map_spec_test.gd

## Seconds the route graph may take to build at load, links and all, on
## this machine. A phone is about three times slower.
const OCHRE_BUDGET := 1.5
const SMALL_BUDGET := 0.5

var checks := TestWorld.Checks.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	MapBuilder.use_baked_routes = false
	var fold := OchreFold.new()
	MapBuilder.use_baked_routes = true
	print("  Ochre Fold's route graph built at load in %.2f s (%d points, %d links)" % [fold.graph_seconds, fold.route_graph.points.size(), fold.route_graph.links.size()])
	checks.check(fold.graph_seconds < OCHRE_BUDGET, "Ochre Fold's route graph builds at load in %.2f s, under %.1f s" % [fold.graph_seconds, OCHRE_BUDGET])
	_check_map(fold)
	_check_worn_routes(fold)
	checks.check(fold.control_sites().size() == 3, "Ochre Fold has three hold points")
	checks.check(Array(fold.route_graph.lane_titles) == ["south spine", "middle", "north canyon"], "Ochre Fold's lane titles run from -z to +z")
	fold.free()

	var small := MapBuilder.new(small_spec())
	print("  the small spec built in %.2f s, its route graph in %.2f s (%d points, %d links)" % [small.build_seconds, small.graph_seconds, small.route_graph.points.size(), small.route_graph.links.size()])
	checks.check(small.graph_seconds < SMALL_BUDGET, "the small spec's route graph builds at load in %.2f s, under %.1f s" % [small.graph_seconds, SMALL_BUDGET])
	_check_map(small)
	for kind in [MapSpec.RIDGES, MapSpec.CREST, MapSpec.CHANNEL, MapSpec.MESA, MapSpec.BASIN, MapSpec.CLIFF]:
		checks.check(not small.spec.layers_of(kind).is_empty(), "the small spec has a %s layer" % kind)
	var cliff: Dictionary = small.spec.layers_of(MapSpec.CLIFF)[0]
	var cliff_mid: Vector2 = (cliff.a + cliff.b) * 0.5
	var across := Vector2(-(cliff.b - cliff.a).y, (cliff.b - cliff.a).x).normalized() * 20.0
	var step := absf(small.height_at(cliff_mid.x + across.x, cliff_mid.y + across.y) - small.height_at(cliff_mid.x - across.x, cliff_mid.y - across.y))
	checks.check(step > cliff.height * 0.6, "the cliff stands %.1f m high" % step)
	var basin: Dictionary = small.spec.layers_of(MapSpec.BASIN)[0]
	var basin_at: Vector2 = basin.at
	var dip := small.height_at(basin_at.x + 90.0, basin_at.y) - small.height_at(basin_at.x, basin_at.y)
	checks.check(dip > basin.depth * 0.5, "the basin dips %.1f m" % dip)

	# The same small map with its links worked out on one thread.
	MapBuilder.threaded_links = false
	var serial := MapBuilder.new(small_spec())
	MapBuilder.threaded_links = true
	checks.check(_same_links(small.route_graph, serial.route_graph), "threaded links equal links worked out on one thread (%d links)" % serial.route_graph.links.size())
	small.free()
	serial.free()
	checks.finish(self)


func _check_map(map: MapBuilder) -> void:
	var problems := map.spec_problems()
	for problem in problems.slice(0, 8):
		print("        " + problem)
	checks.check(problems.is_empty(), "%s passes the map checks (%d problems)" % [map.title, problems.size()])
	var pads := true
	var game := Match.new(2)
	game.terrain = map.terrain
	root.add_child(game)
	for team in 2:
		map.add_vehicle_pads(game, team)
	for pad: VehiclePad in game.fleet.pads.values():
		pads = pads and not map.blocked_at(pad.global_position.x, pad.global_position.z)
	checks.check(pads and game.fleet.pads.size() == 10, "%s's ten vehicle pads are clear of blockers" % map.title)
	root.remove_child(game)
	game.free()


## For trips from the base to spots round the middle, plans the quickest
## route, then one kept off its links, then wears that second one's ground and
## plans again. A worn line close to the quickest should take over, and one
## much slower shouldn't.
func _check_worn_routes(map: MapBuilder) -> void:
	var graph := map.route_graph
	var planner := RoutePlanner.new()
	var start := graph.nearest(map.stand_point(0))
	var taken := 0
	var trips := 0
	for k in 12:
		var spot := Vector2.from_angle(k * TAU / 12.0) * 250.0
		var goal := graph.nearest(Vector3(spot.x, map.height_at(spot.x, spot.y), spot.y))
		planner.worn = PackedFloat32Array()
		var first := planner.plan(graph, start, goal, 20.0, 100.0)
		if first.size() < 4:
			continue
		var avoid := {}
		for n in first.size() - 1:
			var link := graph.link_between(first[n], first[n + 1])
			if link != null:
				avoid[link] = RoutePlanner.AVOID_COST
		var other := planner.plan(graph, start, goal, 20.0, 100.0, avoid)
		planner.worn.resize(graph.points.size())
		for at in other:
			planner.worn[at] = 1.0
		var worn := planner.plan(graph, start, goal, 20.0, 100.0)
		trips += 1
		if worn == other:
			taken += 1
	checks.check(taken > 0 and taken < trips, "bots take a worn line on some trips, not all (%d of %d)" % [taken, trips])


func _same_links(a: RouteGraph, b: RouteGraph) -> bool:
	if a.points != b.points or a.links.size() != b.links.size():
		return false
	for k in a.links.size():
		var x := a.links[k]
		var y := b.links[k]
		if x.from != y.from or x.to != y.to or x.kind != y.kind or x.must_jet != y.must_jet or x.steep != y.steep:
			print("        first different link %d: %d to %d" % [k, x.from, x.to])
			return false
	return true


## A small map that isn't mirrored, with one of every height layer and no
## baked routes.
static func small_spec() -> MapSpec:
	var s := MapSpec.new()
	s.key = "kit_test"
	s.title = "Kit test"
	s.seed = 5
	s.cells = 160
	s.cell = 4.0
	s.play_half = Vector2(270.0, 230.0)
	s.wall = 300.0
	s.edge_height = 60.0
	s.edge_rise = 40.0
	s.mirrored = false
	s.base_x = 220.0
	s.base_ground = 18.0
	s.base_flat = 30.0
	s.base_blend = 70.0
	s.spawn_side = 40.0
	s.add_ridges(2.0, 14.0, 8.0, Vector2(100.0, 200.0), 0.7, 12.0, Vector2(40.0, 230.0))
	var low := PackedVector2Array([Vector2(-260.0, 150.0), Vector2(-80.0, 170.0), Vector2(80.0, 150.0), Vector2(260.0, 170.0)])
	s.add_channel(low, PackedFloat32Array([4.0, -6.0, -6.0, 4.0]), 20.0, 60.0, 1.0, 15.0)
	var high := PackedVector2Array([Vector2(-260.0, -160.0), Vector2(0.0, -150.0), Vector2(260.0, -160.0)])
	s.add_crest(high, PackedFloat32Array([26.0, 20.0, 26.0]), 12.0, 50.0, 2.0)
	s.add_mesa(Vector2(-90.0, 70.0), 12.0, 10.0, 18.0)
	s.add_basin(Vector2(80.0, -60.0), 10.0, 20.0, 60.0)
	s.add_cliff(Vector2(-30.0, 90.0), Vector2(50.0, 100.0), 8.0, 6.0, 30.0)
	s.add_base_site(RouteGraph.VEHICLE_PAD, -45.0, 0.0)
	s.add_base_site(RouteGraph.DEFENCE, 25.0, 20.0)
	s.add_base_site(RouteGraph.DEPLOY, 30.0, 0.0)
	s.add_base_site(RouteGraph.DROP, -25.0, -30.0)
	s.add_site(RouteGraph.POD, -1, Vector2(0.0, 30.0))
	s.add_site(RouteGraph.HOLD, -1, Vector2(0.0, -120.0))
	s.add_site(RouteGraph.HOLD, -1, Vector2(0.0, 0.0))
	s.add_mirrored_site(RouteGraph.HIGH_GROUND, Vector2(110.0, 0.0))
	s.add_lane("middle", PackedVector2Array([Vector2(-120.0, 0.0), Vector2(0.0, 10.0), Vector2(120.0, 0.0)]))
	s.add_lane("low road", PackedVector2Array([Vector2(-160.0, 90.0), Vector2(-100.0, 160.0), Vector2(100.0, 160.0), Vector2(160.0, 90.0)]))
	s.add_props(MapSpec.ROCKS, 10, 200, Rect2(-200.0, -200.0, 400.0, 400.0), Vector2(2.0, 4.0))
	s.add_mesa_rocks(2, Vector2(2.0, 3.0))
	s.add_props(MapSpec.SPIRES, 3, 100, Rect2(-180.0, -180.0, 360.0, 360.0), Vector2(8.0, 14.0))
	s.palette = Palette.paperback()
	return s
