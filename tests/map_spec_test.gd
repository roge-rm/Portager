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
	_check_lineup(fold.spec, MapSpec.LARGE, 7)
	fold.free()

	var small := MapBuilder.new(small_spec())
	print("  the small spec built in %.2f s, its route graph in %.2f s (%d points, %d links)" % [small.build_seconds, small.graph_seconds, small.route_graph.points.size(), small.route_graph.links.size()])
	checks.check(small.graph_seconds < SMALL_BUDGET, "the small spec's route graph builds at load in %.2f s, under %.1f s" % [small.graph_seconds, SMALL_BUDGET])
	_check_map(small)
	_check_lineup(small.spec, MapSpec.SMALL, 3)
	var medium := small_spec()
	medium.base_x = 380.0
	_check_lineup(medium, MapSpec.MEDIUM, 5)
	_check_skiff_lineup()
	_check_pad_rules()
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
	var count := map.spec.pad_list().filter(func(pad: Dictionary) -> bool: return pad.team >= 0).size()
	checks.check(pads and game.fleet.pads.size() == count, "%s's %d vehicle pads are clear of blockers" % [map.title, count])
	root.remove_child(game)
	game.free()


## A spec's default lineup by size: small gets a Sled, Needlewing and
## Crawler, medium all five and large all five, a Cairn Dray and a forward
## Sled, per team, and one neutral Sled by the pod.
func _check_lineup(spec: MapSpec, size: String, per_team: int) -> void:
	var list := spec.pad_list()
	checks.check(spec.map_size() == size, "%s is %s" % [spec.title if spec.base_x != 380.0 else "a 380 m spec", size])
	var kinds: Array[int] = [Vehicle.Kind.BIKE, Vehicle.Kind.GUNSHIP, Vehicle.Kind.TANK]
	if size != MapSpec.SMALL:
		kinds = [Vehicle.Kind.BIKE, Vehicle.Kind.GUNSHIP, Vehicle.Kind.BOMBER, Vehicle.Kind.TRANSPORT, Vehicle.Kind.TANK]
	var good := true
	for team in 2:
		var own := list.filter(func(pad: Dictionary) -> bool: return pad.team == team)
		good = good and own.size() == per_team
		for kind in kinds:
			good = good and own.any(func(pad: Dictionary) -> bool: return pad.kind == kind)
		if size == MapSpec.LARGE:
			var sleds := own.filter(func(pad: Dictionary) -> bool: return pad.kind == Vehicle.Kind.BIKE)
			good = good and sleds.size() == 2 and sleds.any(func(pad: Dictionary) -> bool: return (pad.at as Vector2).is_equal_approx(spec.relay_point(team)))
			good = good and own.filter(func(pad: Dictionary) -> bool: return pad.kind == Vehicle.Kind.DRAY).size() == 1
		else:
			good = good and not own.any(func(pad: Dictionary) -> bool: return pad.kind == Vehicle.Kind.DRAY)
	var neutral := list.filter(func(pad: Dictionary) -> bool: return pad.team < 0)
	good = good and neutral.size() == 1 and neutral[0].kind == Vehicle.Kind.BIKE
	checks.check(good, "a %s map gets %d pads a team and a neutral Sled" % [size, per_team])


## On a tide or wind map the Shoal Skiff takes the Crawler's pad.
func _check_skiff_lineup() -> void:
	for kind in [MapSpec.TIDE, MapSpec.WIND]:
		var spec := small_spec()
		spec.base_x = 380.0
		if kind == MapSpec.TIDE:
			spec.add_tide(-5.0, 2.0, 200.0)
		else:
			spec.add_wind(90.0, 30.0, Vector2(4.0, 10.0), 20.0)
		var list := spec.pad_list()
		var skiffs := list.filter(func(pad: Dictionary) -> bool: return pad.kind == Vehicle.Kind.SKIFF)
		var crawlers := list.filter(func(pad: Dictionary) -> bool: return pad.kind == Vehicle.Kind.TANK)
		checks.check(skiffs.size() == 2 and crawlers.is_empty(), "a %s map gets a Shoal Skiff a team in place of the Crawler" % kind)
	var gannet := GameMap.make("gannet_reach")
	var dry := GameMap.make("white_signal")
	checks.check(gannet.skiff_map() and not dry.skiff_map(), "Gannet Reach's tide puts a Skiff in its pad row")
	gannet.free()
	dry.free()


## The pad rules catch a Sled too far from the stand, a pad by the stand, an
## aircraft pad under a mesa's side and a ground pad below high water, and
## let a Skiff sit below high water but not below low water.
func _check_pad_rules() -> void:
	var spec := small_spec()
	spec.add_tide(-20.0, 60.0, 300.0, 0.0, Rect2(-20.0, -140.0, 40.0, 40.0))
	spec.add_pad(Vehicle.Kind.BIKE, 0, spec.base_place(0, -100.0, 0.0), -PI * 0.5)
	spec.add_pad(Vehicle.Kind.BIKE, 1, spec.base_place(1, -40.0, 0.0), PI * 0.5)
	spec.add_pad(Vehicle.Kind.TANK, 1, spec.base_place(1, 10.0, 0.0), PI * 0.5)
	spec.add_pad(Vehicle.Kind.GUNSHIP, 0, Vector2(-90.0, 86.0), 0.0)
	spec.add_pad(Vehicle.Kind.TANK, 0, Vector2(0.0, -120.0), 0.0)
	spec.add_pad(Vehicle.Kind.SKIFF, 0, Vector2(0.0, -108.0), 0.0)
	var map := MapBuilder.new(spec, null, false)
	var problems := map.pad_problems()
	var found := func(words: String) -> bool: return problems.any(func(problem: String) -> bool: return words in problem)
	checks.check(found.call("team 0 has no Sled pad within"), "the pad rules want a Sled near the stand")
	checks.check(found.call("Basalt Crawler pad at (210, 0) can be boarded off team 1's flag stand"), "the pad rules keep pads off the flag stand")
	checks.check(found.call("Needlewing pad at (-90, 86) has no clear climb"), "the pad rules want aircraft on open ground")
	checks.check(found.call("Basalt Crawler pad at (0, -120) is below the high-water line"), "the pad rules keep ground pads above high water")
	checks.check(not found.call("team 1 has no Sled"), "a Sled 40 m from the stand passes")
	checks.check(not found.call("Shoal Skiff"), "a Skiff pad may sit below high water")
	checks.check(spec.low_water_at(Vector2(0.0, -120.0)) == -20.0 and spec.low_water_at(Vector2.ZERO) == -INF, "low water is read from the tide over a spot")
	if problems.size() != 4:
		for problem in problems:
			print("        " + problem)
	map.free()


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
