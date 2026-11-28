extends SceneTree

## Checks the maps remade on the kit for cargo play: each has a long
## downhill haul off the enemy's ground, a hard climb home, a relay point at
## the foot of it, a tow lane gentle and clear enough for a Sled to tow up,
## Haul's pod and drops and three hold points, dry at high tide, its world
## feature and its pads. Saltwake Flats and Gannet Reach also pass the map
## checks and load their route links from the baked files, which match fresh
## ones. Ochre Fold's own map checks are in map_spec_test and ochre_fold_test.
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . -s tests/remade_maps_test.gd

## Each map's tow lane, its middle lane and its world feature.
const MAPS := {
	"ochre_fold": ["north canyon", "middle", MapSpec.STORM],
	"saltwake_flats": ["drainage cut", "salt pan", MapSpec.WIND],
	"gannet_reach": ["causeway", "causeway", MapSpec.TIDE],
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
		checks.check(_has_feature(map.spec, plan[2]), "%s has a %s" % [map.title, plan[2]])
		if map_name != "ochre_fold":
			_check_kit(map)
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
