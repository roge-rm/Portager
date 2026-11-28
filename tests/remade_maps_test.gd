extends SceneTree

## Checks the maps remade on the kit for cargo play: each has a long
## downhill haul off the enemy's ground, a hard climb home, a relay point at
## the foot of it, a tow lane gentle and clear enough for a Sled to tow up,
## Haul's pod and drops and three hold points, dry at high tide, its world
## feature and its pads. The maps other than Ochre Fold also pass the map
## checks and load their route links from the baked files, which match fresh
## ones, and each has a check of its own landmark. Ochre Fold's own map
## checks are in map_spec_test and ochre_fold_test.
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . -s tests/remade_maps_test.gd

## Each map's tow lane, its middle lane and its world feature, "" for none.
const MAPS := {
	"ochre_fold": ["north canyon", "middle", MapSpec.STORM],
	"saltwake_flats": ["drainage cut", "salt pan", MapSpec.WIND],
	"gannet_reach": ["causeway", "causeway", MapSpec.TIDE],
	"white_signal": ["south snowfield", "signal tunnel", MapSpec.STORM],
	"glass_ravine": ["south ledge", "ravine floor", MapSpec.WIND],
	"copper_steps": ["south ledge", "straight climb", MapSpec.WIND],
	"caldera_relay": ["crater floor", "crater floor", ""],
	"nightline_foundry": ["north service road", "casting yard", ""],
	"greenfall_terraces": ["switchbacks", "switchbacks", MapSpec.STORM],
	"beacon_wreck": ["south dunes", "cargo bays", MapSpec.WIND],
}
## The steepest a tow lane may get, rise over run along it.
const TOW_GRADE := 0.3
## A haul runs at least this far down, over at least this far across, in
## metres.
const HAUL_DROP := 25.0
const HAUL_LENGTH := 250.0
## The climb home is at least this steep somewhere off the tow lane.
const HARD_CLIMB := 0.4

var checks := TestWorld.Checks.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for map_name: String in MAPS:
		var map := GameMap.make(map_name) as MapBuilder
		root.add_child(map)
		var plan: Array = MAPS[map_name]
		_check_layout(map, plan[0], plan[1])
		_check_sites(map)
		if plan[2] == "":
			checks.check(map.spec.features.is_empty(), "%s has no world feature" % map.title)
		else:
			checks.check(_has_feature(map.spec, plan[2]), "%s has a %s" % [map.title, plan[2]])
		if map_name != "ochre_fold":
			_check_kit(map)
		# The landmark checks cast rays, which need the map's bodies in the
		# physics world.
		await physics_frame
		await physics_frame
		match map_name:
			"white_signal":
				_check_tunnel(map)
			"glass_ravine":
				_check_span(map)
			"copper_steps":
				_check_steps(map)
			"caldera_relay":
				_check_plug(map)
			"nightline_foundry":
				_check_foundry(map)
			"greenfall_terraces":
				_check_sluices(map)
			"beacon_wreck":
				_check_wreck(map)
		map.free()
		await process_frame
	checks.finish(self)


func _has_feature(spec: MapSpec, kind: String) -> bool:
	return spec.features.any(func(f: Dictionary) -> bool: return f.kind == kind)


func _lane(spec: MapSpec, lane_title: String) -> PackedVector2Array:
	for lane in spec.lanes:
		if lane.title == lane_title:
			return lane.path
	return PackedVector2Array()


## Points every 4 m along a path.
func _samples(path: PackedVector2Array) -> PackedVector2Array:
	var found := PackedVector2Array()
	for k in path.size() - 1:
		var n := maxi(int(path[k].distance_to(path[k + 1]) / 4.0), 1)
		for s in n:
			found.append(path[k].lerp(path[k + 1], float(s) / n))
	found.append(path[path.size() - 1])
	return found


func _check_layout(map: MapBuilder, tow_title: String, middle_title: String) -> void:
	var spec := map.spec
	var tow := _lane(spec, tow_title)
	checks.check(tow.size() >= 2, "%s has a %s lane" % [map.title, tow_title])
	if tow.size() < 2:
		return
	# The tow lane: gentle and clear all the way.
	var steepest := 0.0
	var clear := true
	var along := _samples(tow)
	for k in along.size() - 1:
		var a := along[k]
		var b := along[k + 1]
		steepest = maxf(steepest, absf(map.height_at(b.x, b.y) - map.height_at(a.x, a.y)) / maxf(a.distance_to(b), 0.01))
		clear = clear and not map.blocked_at(a.x, a.y)
	checks.check(steepest <= TOW_GRADE and clear, "%s's %s is a tow lane, clear and no steeper than %.2f (%.2f)" % [map.title, tow_title, TOW_GRADE, steepest])
	# The haul: from team 1's end of the tow lane down to its lowest point.
	var top := along[along.size() - 1]
	var low := top
	for p in along:
		if map.height_at(p.x, p.y) < map.height_at(low.x, low.y):
			low = p
	var drop := map.height_at(top.x, top.y) - map.height_at(low.x, low.y)
	checks.check(drop >= HAUL_DROP and absf(top.x - low.x) >= HAUL_LENGTH, "%s has a long downhill haul, %.0f m down over %.0f m" % [map.title, drop, absf(top.x - low.x)])
	# The hard way home: the middle lane climbs steeply on team 0's side.
	var middle := _samples(_lane(spec, middle_title))
	var climb := 0.0
	for k in middle.size() - 1:
		var a := middle[k + 1]
		var b := middle[k]
		if b.x < 0.0:
			climb = maxf(climb, (map.height_at(b.x, b.y) - map.height_at(a.x, a.y)) / maxf(a.distance_to(b), 0.01))
	if middle_title == tow_title:
		# On a map whose tow lane is the middle, the climb is straight up the
		# slope beside it.
		climb = 0.0
		for z in [-60.0, -40.0, 40.0, 60.0]:
			for x in range(-int(spec.base_x) + 40, -60, 4):
				climb = maxf(climb, (map.height_at(x - 4.0, z) - map.height_at(x, z)) / 4.0)
	checks.check(climb >= HARD_CLIMB, "%s has a hard climb home, %.2f at its steepest" % [map.title, climb])
	# The relay at the foot of that climb, on team 0's side.
	var relay := spec.relay_point(0)
	var flag := spec.flag_site(0)
	var below := map.height_at(flag.x, flag.y) - map.height_at(relay.x, relay.y)
	checks.check(relay.x < 0.0 and relay.distance_to(flag) > 100.0 and relay.distance_to(flag) < 320.0 and below > 15.0,
		"%s's relay point is %.0f m out from team 0's flag and %.0f m below it" % [map.title, relay.distance_to(flag), below])


## Haul's pod and drops and three hold points, all above high water, and the
## Skiff on the pad row of a tide or wind map.
func _check_sites(map: MapBuilder) -> void:
	var spec := map.spec
	var sites: Array[Vector2] = []
	sites.append_array(spec.site_points(RouteGraph.POD, -1))
	var count := sites.size()
	for team in 2:
		sites.append_array(spec.site_points(RouteGraph.DROP, team))
	var holds := spec.site_points(RouteGraph.HOLD, -1)
	sites.append_array(holds)
	var dry := true
	for at in sites:
		dry = dry and map.height_at(at.x, at.y) > spec.high_water_at(at) + 1.0
	checks.check(count >= 1 and sites.size() == count + 2 + holds.size() and holds.size() == 3, "%s has a pod site, a drop a team and three hold points" % map.title)
	checks.check(dry, "%s's pod, drops and hold points stand above high water" % map.title)
	var list := spec.pad_list()
	var skiffs := list.filter(func(pad: Dictionary) -> bool: return pad.kind == Vehicle.Kind.SKIFF).size()
	var crawlers := list.filter(func(pad: Dictionary) -> bool: return pad.kind == Vehicle.Kind.TANK).size()
	var drays := list.filter(func(pad: Dictionary) -> bool: return pad.kind == Vehicle.Kind.DRAY).size()
	var lineup := (skiffs == 2 and crawlers == 0) if spec.skiff_map() else (skiffs == 0 and crawlers == 2)
	lineup = lineup and drays == (2 if spec.map_size() == MapSpec.LARGE else 0)
	checks.check(lineup and map.pad_problems().is_empty(), "%s's pads follow the lineup rules (%s, %d Skiffs, %d Drays)" % [map.title, spec.map_size(), skiffs, drays])


## The map checks, and the baked route links against fresh ones.
func _check_kit(map: MapBuilder) -> void:
	var problems := map.spec_problems()
	for problem in problems.slice(0, 8):
		print("        " + problem)
	checks.check(problems.is_empty(), "%s passes the map checks (%d problems)" % [map.title, problems.size()])
	checks.check(map.routes_loaded, "%s's route links came from the baked file" % map.title)
	MapBuilder.use_baked_routes = false
	var fresh := GameMap.make(map.spec.key) as MapBuilder
	MapBuilder.use_baked_routes = true
	var a := map.route_graph
	var b := fresh.route_graph
	var same := a.points == b.points and a.links.size() == b.links.size() and a.interest == b.interest
	if same:
		for k in a.links.size():
			var x := a.links[k]
			var y := b.links[k]
			if x.from != y.from or x.to != y.to or x.kind != y.kind or x.must_jet != y.must_jet or x.steep != y.steep or x.length != y.length or x.climb != y.climb:
				same = false
				break
	checks.check(same and fresh.route_key == map.route_key, "%s's baked links equal freshly built ones (%d links)" % [map.title, a.links.size()])
	fresh.free()


## Two lattice points, by where they are, joined both ways by ground links.
## Keep clear of sites, whose points can sit on a lattice point's spot.
func _ground_link(map: MapBuilder, a: Vector2, b: Vector2) -> bool:
	var graph := map.route_graph
	var from := graph.nearest(Vector3(a.x, map.surface_at(a.x, a.y), a.y))
	var to := graph.nearest(Vector3(b.x, map.surface_at(b.x, b.y), b.y))
	if from < 0 or to < 0 or Vector2(graph.points[from].x, graph.points[from].z).distance_to(a) > 1.0 or Vector2(graph.points[to].x, graph.points[to].z).distance_to(b) > 1.0:
		return false
	var there := graph.link_between(from, to)
	var back := graph.link_between(to, from)
	return there != null and back != null and there.kind != RouteGraph.Kind.JET and back.kind != RouteGraph.Kind.JET


## White Signal's tunnel: routes run along it but not through its walls, and
## its roof covers the floor.
func _check_tunnel(map: MapBuilder) -> void:
	var along := true
	for x in [-64.0, 32.0]:
		along = along and _ground_link(map, Vector2(x, 0.0), Vector2(x + 32.0, 0.0))
	var walls := map.blocked_at(0.0, WhiteSignal.TUNNEL_WALL) and map.blocked_at(0.0, -WhiteSignal.TUNNEL_WALL)
	var through := _ground_link(map, Vector2(32.0, 0.0), Vector2(32.0, 32.0)) or _ground_link(map, Vector2(32.0, 0.0), Vector2(32.0, -32.0))
	var ray := PhysicsRayQueryParameters3D.create(Vector3(0, 40, 0), Vector3(0, 5, 0), 1)
	var roof := map.get_world_3d().direct_space_state.intersect_ray(ray)
	checks.check(along and walls and not through and not roof.is_empty(), "White Signal's tunnel is roofed and walled, with a clear route along it")


## Glass Ravine's service span: its deck at ledge height joined into the
## routes from ledge to ledge, over an open ravine floor.
func _check_span(map: MapBuilder) -> void:
	var graph := map.route_graph
	var north := graph.nearest(Vector3(0, GlassRavine.SPAN_DECK, -GlassRavine.SPAN_BANK + 4.0))
	var south := graph.nearest(Vector3(0, GlassRavine.SPAN_DECK, GlassRavine.SPAN_BANK - 4.0))
	var span := graph.nearest(Vector3(0, GlassRavine.SPAN_DECK, 0))
	var crossing := graph.connected(north, span) and graph.connected(span, south) and absf(graph.points[span].y - GlassRavine.SPAN_DECK) < 0.01
	var floor_open := _ground_link(map, Vector2(-64.0, 0.0), Vector2(-32.0, 0.0)) and _ground_link(map, Vector2(32.0, 0.0), Vector2(64.0, 0.0))
	var ray := PhysicsRayQueryParameters3D.create(Vector3(0, 60, 0), Vector3(0, 30, 0), 1)
	var hit := map.get_world_3d().direct_space_state.intersect_ray(ray)
	var deep := GlassRavine.SPAN_DECK - map.height_at(0.0, 0.0) > 30.0
	checks.check(crossing and floor_open and deep and not hit.is_empty() and absf(hit.position.y - GlassRavine.SPAN_DECK) < 0.01, "Glass Ravine has a high span over the open ravine floor")


## Copper Steps: each step a cliff along the straight climb, and the roads
## cut through them.
func _check_steps(map: MapBuilder) -> void:
	var cliffs := true
	for step in CopperSteps.STEPS:
		for side: float in [-1.0, 1.0]:
			cliffs = cliffs and map.height_at(side * (step.x + 15.0), 0.0) - map.height_at(side * (step.x - 15.0), 0.0) > step.y * 0.8
	checks.check(cliffs, "Copper Steps climbs three cliff steps up the middle")


## Caldera Relay's plug stands high between the two ski runs, each open
## across the floor.
func _check_plug(map: MapBuilder) -> void:
	var peak := map.height_at(0.0, 0.0)
	var split := true
	for z: float in [-96.0, 96.0]:
		split = split and peak - map.height_at(0.0, z) > 45.0
	split = split and _ground_link(map, Vector2(-32.0, 96.0), Vector2(0.0, 96.0)) and _ground_link(map, Vector2(0.0, 96.0), Vector2(32.0, 96.0))
	checks.check(split, "Caldera's plug splits the crater floor into two ski runs")


## Nightline Foundry: the furnaces split the yard round an open cross aisle,
## and each flag stands under its covered loading bay.
func _check_foundry(map: MapBuilder) -> void:
	var split := map.blocked_at(-28.0, 0.0) and map.blocked_at(28.0, 0.0)
	var aisle := _ground_link(map, Vector2(0.0, -32.0), Vector2(0.0, 32.0)) or (_ground_link(map, Vector2(0.0, -32.0), Vector2(0.0, 0.0)) and _ground_link(map, Vector2(0.0, 0.0), Vector2(0.0, 32.0)))
	var roofed := true
	for team in 2:
		var stand := map.stand_point(team)
		var ray := PhysicsRayQueryParameters3D.create(stand + Vector3.UP * 14.0, stand + Vector3.UP * 2.0, 1)
		roofed = roofed and not map.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	checks.check(split and aisle and roofed, "Nightline Foundry's furnaces split the yard round a cross aisle, with each flag under a roof")


## Greenfall Terraces: the terrace steps rise as cliffs off the spillway,
## and a sluice beam crosses each bend high over the spillway's floor.
func _check_sluices(map: MapBuilder) -> void:
	var steps := true
	for step in GreenfallTerraces.STEPS:
		for side: float in [-1.0, 1.0]:
			for z: float in [-100.0, 100.0]:
				steps = steps and map.height_at(side * (step.x + 15.0), z) - map.height_at(side * (step.x - 15.0), z) > step.y * 0.7
	var beams := true
	for x: float in [-GreenfallTerraces.TURN_X, 0.0, GreenfallTerraces.TURN_X]:
		var z := GreenfallTerraces.spillway_z(x)
		var bed := map.height_at(x, z)
		var ray := PhysicsRayQueryParameters3D.create(Vector3(x, bed + 30.0, z), Vector3(x, bed + 1.0, z), 1)
		var hit := map.get_world_3d().direct_space_state.intersect_ray(ray)
		beams = beams and not hit.is_empty() and hit.position.y - bed > 9.0
	checks.check(steps and beams, "Greenfall's terraces step up as cliffs, with a sluice beam high over each bend of the spillway")


## Beacon Wreck: the collapsed drive breaks the cargo spine, the gaps
## between the bays lead out to the dunes and the way round the drive is
## open.
func _check_wreck(map: MapBuilder) -> void:
	var graph := map.route_graph
	var west := graph.nearest(Vector3(-32.0, map.surface_at(-32.0, 0.0), 0.0))
	var east := graph.nearest(Vector3(32.0, map.surface_at(32.0, 0.0), 0.0))
	var severed := map.blocked_at(0.0, 0.0) and graph.link_between(west, east) == null and graph.link_between(east, west) == null
	var exits := _ground_link(map, Vector2(-64.0, 0.0), Vector2(-64.0, 32.0)) and _ground_link(map, Vector2(64.0, 0.0), Vector2(64.0, 32.0))
	var around := _ground_link(map, Vector2(-32.0, 64.0), Vector2(0.0, 64.0)) and _ground_link(map, Vector2(0.0, 64.0), Vector2(32.0, 64.0))
	var spine := _ground_link(map, Vector2(-64.0, 0.0), Vector2(-32.0, 0.0)) and _ground_link(map, Vector2(64.0, 0.0), Vector2(32.0, 0.0))
	checks.check(severed and exits and around and spine, "Beacon Wreck's drive breaks the cargo spine, with exits between the bays and a way round")
