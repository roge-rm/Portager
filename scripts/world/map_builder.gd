class_name MapBuilder
extends GameMap

## A map built from a MapSpec: the ground from its height layers and noise,
## the two bases, its props and walls, and the bots' route graph from its
## lattice, sites and lanes. The route links come from the spec's baked file
## when it matches, or are worked out at load.

## False builds the route links from the ground, as the baking tool does.
static var use_baked_routes := true
## False works the route links out through surface_at() and blocked_at(),
## for checking the sampled way (RouteGraph._link_pairs_threaded()) against.
static var threaded_links := true
## The ground's rows are worked out on WorkerThreadPool when true, one after
## another on this thread when false. Off, since Godot 4.7's GDScript can
## crash when two threads run a line for the first time at once (see
## BotDirector.threads).
static var threads := false

var spec: MapSpec
var broad := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var patch_noise := FastNoiseLite.new()
## Seconds spent cutting the terrain into chunks and meshes.
var terrain_seconds := 0.0
## Each team's vehicle pad anchors and deploy spots, team 0's first.
var vehicle_pads: Array[Vector3] = []
var deploy_spots: Array[Vector3] = []
## The key the baked links must match, the range of them in the graph, and
## whether they were loaded from the file.
var route_key := ""
var route_first_link := 0
var route_end_link := 0
var routes_loaded := false
## Each path layer's area, grown by its blend, so samples outside skip it.
var _bounds: Array[Rect2] = []
## Each mesa layer's top height by layer index, from the ground round it.
var _mesa_tops := {}
## Mesas as (x, z, foot) and cliffs as (ax, az, bx, bz), for _needs_sides().
var _mesa_list: Array[Vector3] = []
var _cliff_list: Array[Vector4] = []


## with_graph false leaves out the route graph, for a backdrop with no bots.
func _init(map_spec: MapSpec, colours: Palette = null, with_graph := true) -> void:
	spec = map_spec
	features = spec.features
	name = spec.title.replace(" ", "")
	title = spec.title
	var started := Time.get_ticks_usec()
	base_distance = spec.base_x
	base_ground = spec.base_ground
	spawn_side = spec.spawn_side
	spawn_back = spec.spawn_back
	deck_depth = spec.deck_depth
	if colours != null:
		palette = colours
	else:
		palette = spec.palette if spec.palette != null else Palette.paperback()
	rng.seed = spec.seed
	broad.seed = spec.seed
	broad.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	broad.frequency = spec.broad_frequency
	broad.fractal_octaves = spec.broad_octaves
	detail.seed = spec.seed + 1
	detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	detail.frequency = spec.detail_frequency
	detail.fractal_octaves = spec.detail_octaves
	patch_noise.seed = spec.seed + 2
	patch_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	patch_noise.frequency = spec.patch_frequency
	_prepare_layers()
	atmosphere = Atmosphere.new(palette)
	add_child(atmosphere)
	var t := Time.get_ticks_usec()
	_build_ground()
	if Prof.on:
		Prof.add("build.ground_heights", int(Time.get_ticks_usec() - t - terrain_seconds * 1000000.0))
		Prof.add("build.terrain_chunks", int(terrain_seconds * 1000000.0))
		t = Time.get_ticks_usec()
	if spec.bases:
		for team in 2:
			_build_base(team)
	if Prof.on:
		Prof.add("build.bases", Time.get_ticks_usec() - t)
		t = Time.get_ticks_usec()
	var dressing := Node3D.new()
	dressing.name = "Dressing"
	add_child(dressing)
	_dress(dressing)
	_build_props()
	if Prof.on:
		Prof.add("build.props", Time.get_ticks_usec() - t)
		t = Time.get_ticks_usec()
	if spec.bases:
		_build_walls()
	if Prof.on:
		Prof.add("build.walls", Time.get_ticks_usec() - t)
	for team in 2:
		for at in spec.site_points(RouteGraph.VEHICLE_PAD, team):
			vehicle_pads.append(Vector3(at.x, surface_at(at.x, at.y), at.y))
	for team in 2:
		for at in spec.site_points(RouteGraph.DEPLOY, team):
			deploy_spots.append(Vector3(at.x, surface_at(at.x, at.y), at.y))
	var graph_started := Time.get_ticks_usec()
	if with_graph:
		route_graph = build_route_graph()
	graph_seconds = (Time.get_ticks_usec() - graph_started) / 1000000.0
	build_seconds = (Time.get_ticks_usec() - started) / 1000000.0


func height_at(x: float, z: float) -> float:
	return terrain.height_at(x, z) if terrain != null else _shape(x, z)


func ground_height(x: float, z: float) -> float:
	return terrain.height_at(x, z) if terrain != null else _shape(x, z)


## The ground alone on a map with no bases.
func surface_at(x: float, z: float) -> float:
	return super(x, z) if spec.bases else ground_height(x, z)


func control_sites() -> Array[Vector2]:
	return spec.site_points(RouteGraph.HOLD, -1)


## The spec's first pod site, or the middle.
func pod_site() -> Vector2:
	var sites := spec.site_points(RouteGraph.POD, -1)
	return sites[0] if not sites.is_empty() else super()


## The spec's pads for a team, in place of the fixed row.
func add_vehicle_pads(game: Match, team: int) -> void:
	for pad in spec.pad_list():
		if pad.team == team:
			game.fleet.add_pad(team, pad.kind, pad_spot(pad.kind, pad.at, pad.facing), pad.facing)


## The spec's neutral pads, in Haul only, or a Sled by the pod as on any
## map when it has none.
func add_neutral_pads(game: Match) -> void:
	if not game.haul():
		return
	var added := false
	for pad in spec.pad_list():
		if pad.team < 0:
			game.fleet.add_pad(-1, pad.kind, pad_spot(pad.kind, pad.at, pad.facing), pad.facing)
			added = true
	if not added:
		super(game)


func drop_point(team: int) -> Vector3:
	var sites := spec.site_points(RouteGraph.DROP, team)
	if sites.is_empty():
		return super(team)
	return Vector3(sites[0].x, surface_at(sites[0].x, sites[0].y) + 0.5, sites[0].y)


func _prepare_layers() -> void:
	_bounds.clear()
	for layer in spec.layers:
		var area := Rect2()
		if layer.has("path"):
			var path: PackedVector2Array = layer.path
			area = Rect2(path[0], Vector2.ZERO)
			for p in path:
				area = area.expand(p)
			area = area.grow(layer.outer)
		_bounds.append(area)
	_mesa_tops.clear()
	for k in spec.layers.size():
		var layer := spec.layers[k]
		if layer.kind == MapSpec.MESA:
			var at: Vector2 = layer.at
			_mesa_tops[k] = _shape(at.x, at.y, false) + layer.height


## The ground's shape before it's cut into a mesh. A mirrored spec reads its
## noise and layers at |x|. Only reads, so it's safe on worker threads.
func _shape(x: float, z: float, mesas := true) -> float:
	var ax := absf(x)
	var az := absf(z)
	var sx := ax if spec.mirrored else x
	var at := Vector2(sx, z)
	var vary := broad.get_noise_2d(sx, z)
	var h := vary * spec.broad_amount + detail.get_noise_2d(sx, z) * spec.detail_amount
	for k in spec.layers.size():
		var layer := spec.layers[k]
		match layer.kind:
			MapSpec.RIDGES:
				# Folds bent along z away from the middle one, with broad tops
				# that don't throw you and tighter valleys.
				var bend: float = layer.bend * (sin(z * 0.011) + 0.5625 * sin(z * 0.029 + 1.3)) * smoothstep(0.0, 120.0, ax)
				var wave := cos(TAU * layer.cycles * (ax + bend) / spec.base_x)
				var ridge := 1.0 - pow(1.0 - (wave + 1.0) * 0.5, 1.5)
				var far: Vector2 = layer.far
				var lift: Vector2 = layer.lift_span
				var depth: float = layer.height * (0.85 + 0.3 * vary) * lerpf(1.0, layer.far_scale, smoothstep(far.x, far.y, ax))
				h += (ridge - 1.0) * depth + layer.lift * smoothstep(lift.x, lift.y, ax)
			MapSpec.CHANNEL, MapSpec.CREST:
				if not _bounds[k].has_point(at):
					continue
				var near := MapSpec.path_distance(layer.path, at)
				var s := 1.0 - smoothstep(layer.inner, layer.outer, near.x)
				if s <= 0.0:
					continue
				var level: float = MapSpec.path_value(layer.heights, near.y) + vary * layer.noise
				var blended := lerpf(h, level, s * s * (3.0 - 2.0 * s))
				h = blended if layer.kind == MapSpec.CHANNEL else maxf(h, blended)
			MapSpec.MESA:
				if not mesas:
					continue
				var d := at.distance_to(layer.at)
				if d < layer.foot:
					var up := 1.0 - smoothstep(layer.top, layer.foot, d)
					h = maxf(h, lerpf(h, _mesa_tops[k], up))
			MapSpec.BASIN:
				var d := at.distance_to(layer.at)
				h -= layer.depth * (1.0 - smoothstep(layer.inner, layer.outer, d))
			MapSpec.CLIFF:
				var a: Vector2 = layer.a
				var ab: Vector2 = layer.b - a
				var length := ab.length()
				var dir := ab / maxf(length, 0.001)
				var along := (at - a).dot(dir)
				var past := maxf(maxf(-along, along - length), 0.0)
				var fade := 1.0 - smoothstep(0.0, layer.fade, past)
				if fade > 0.0:
					var left := dir.cross(at - a)
					var w: float = layer.width * 0.5
					h += layer.height * smoothstep(-w, w, -left) * fade
	# Flat round each base.
	if spec.bases:
		var to_base := minf(Vector2(x - spec.base_x, z).length(), Vector2(x + spec.base_x, z).length())
		h = lerpf(spec.base_ground, h, smoothstep(spec.base_flat, spec.base_blend, to_base))
	# Lumpy mountains round the edge, or on a sea side the ground falling
	# away to the sea floor.
	var half := spec.half_size()
	var edge_x := smoothstep(spec.play_half.x - spec.edge_rise, half + 30.0, ax)
	var edge_z := smoothstep(spec.play_half.y - spec.edge_rise, half + 30.0, az)
	if spec.sea_side != 0 and signf(z) == spec.sea_side:
		h = lerpf(h, spec.sea_floor, smoothstep(spec.play_half.y - spec.edge_rise, spec.play_half.y + spec.edge_rise, az))
		edge_z = 0.0
	var edge := maxf(edge_x, edge_z)
	if edge <= 0.0:
		return h
	return h + edge * edge * spec.edge_height * (1.0 + 0.5 * vary + 0.25 * detail.get_noise_2d(sx * 0.3, z * 0.3))


func _build_ground() -> void:
	var cells := spec.cells
	var cell := spec.cell
	var half := spec.half_size()
	var row := cells + 1
	var heights := PackedFloat32Array()
	var patches := PackedFloat32Array()
	var shown := PackedFloat32Array()
	var middle := cells / 2 if spec.mirrored else 0
	# Under each generator room the ground drops below the room's floor, so
	# it doesn't show or collide inside. Every corner of a cell that reaches
	# into the room drops, so no slope comes up inside; that stays under the
	# deck as the room is more than a cell from the deck's edges. The coarser
	# levels of detail keep the ground as it was, so they show no dip by the
	# base from far off.
	var dropped := room_floor() - 1.5
	# A mirrored map works out the +x half and copies it over. With threads,
	# rows are worked out on worker threads, which only read the noise and
	# each fill their own slot of rows.
	var rows: Array = []
	rows.resize(row)
	var fill_row := func(j: int) -> void:
		var z := -half + j * cell
		var h := PackedFloat32Array()
		var p := PackedFloat32Array()
		var d := PackedFloat32Array()
		h.resize(row)
		p.resize(row)
		d.resize(row)
		for i in range(middle, row):
			var x := -half + i * cell
			var dv := _shape(x, z)
			var hv := minf(dv, dropped) if spec.bases and under_room(x, z, cell) else dv
			var pv := patch_noise.get_noise_2d(absf(x) if spec.mirrored else x, z) * 0.5 + 0.5
			h[i] = hv
			p[i] = pv
			d[i] = dv
			if spec.mirrored:
				h[cells - i] = hv
				p[cells - i] = pv
				d[cells - i] = dv
		rows[j] = [h, p, d]
	if threads:
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(fill_row, row))
	else:
		for j in row:
			fill_row.call(j)
	for j in row:
		heights.append_array(rows[j][0])
		patches.append_array(rows[j][1])
		shown.append_array(rows[j][2])
	var shaped := Time.get_ticks_usec()
	terrain = Terrain.new(cells, cell, Vector2(-half, -half), heights, patches, shown)
	add_child(terrain)
	terrain_seconds = (Time.get_ticks_usec() - shaped) / 1000000.0


## A map's own pieces, added before the spec's props, which keep clear of
## them, and the route graph, so their obstacles count. Nothing by default.
func _dress(_parent: Node3D) -> void:
	pass


## A box of cover standing on the ground, yaw radians round, kept out of the
## route graph and drawn out to the prop range.
func cover_box(parent: Node3D, at: Vector2, size: Vector3, colour: Color, yaw := 0.0) -> void:
	var where := Vector3(at.x, ground_height(at.x, at.y) + size.y * 0.5 - 0.15, at.y)
	var body := _box(parent, size, Transform3D(Basis(Vector3.UP, yaw), where), Cel.material(colour))
	var view := body.get_child(0) as MeshInstance3D
	view.mesh = Cel.bevel_box(size, 0.16)
	_far_cut(body)
	obstacles.append(Vector3(at.x, at.y, Vector2(size.x, size.z).length() * 0.5))


## The spec's prop sets, kept off the bases, spawns, sites, mesas, channel
## floors and each other. A mirrored spec places each prop on both sides.
func _build_props() -> void:
	var props := Node3D.new()
	props.name = "Props"
	add_child(props)
	var mesas := spec.mesa_spots()
	var mesa_layers := spec.layers_of(MapSpec.MESA)
	var foot := func(k: int) -> float:
		return mesa_layers[k / 2 if spec.mirrored else k].foot
	for k in mesas.size():
		obstacles.append(Vector3(mesas[k].x, mesas[k].y, foot.call(k) - 4.0))
	var sides := [-1.0, 1.0] if spec.mirrored else [1.0]
	for group in spec.props:
		var size: Vector2 = group.size
		if group.kind == MapSpec.MESA_ROCKS:
			for k in mesas.size():
				var m := mesas[k]
				var out: float = foot.call(k) + 4.0
				for n in group.count:
					var angle := rng.randf_range(0.0, TAU)
					var x := m.x + cos(angle) * out
					var z := m.y + sin(angle) * out
					var s := rng.randf_range(size.x, size.y)
					_far_cut(_rock(props, Vector3(x, ground_height(x, z) - s * 0.3, z), s))
					obstacles.append(Vector3(x, z, s * 1.2))
			continue
		var area: Rect2 = group.area
		var placed := 0
		var tries := 0
		while placed < group.count and tries < group.tries:
			tries += 1
			var x := rng.randf_range(area.position.x, area.end.x)
			var z := rng.randf_range(area.position.y, area.end.y)
			if not _prop_spot(x, z):
				continue
			var s := rng.randf_range(size.x, size.y)
			for side: float in sides:
				if group.kind == MapSpec.SPIRES:
					_far_cut(_pillar(props, Vector3(side * x, ground_height(side * x, z) - 1.0 + s * 0.5, z), 1.8, s))
					obstacles.append(Vector3(side * x, z, 1.8))
				else:
					_far_cut(_rock(props, Vector3(side * x, ground_height(side * x, z) - s * 0.3, z), s))
					obstacles.append(Vector3(side * x, z, s * 1.2))
			placed += 1


## True where a prop can go, and on a mirrored spec its twin too.
func _prop_spot(x: float, z: float) -> bool:
	for side in ([-1.0, 1.0] if spec.mirrored else [1.0]):
		var at := Vector2(side * x, z)
		for team in 2:
			if at.distance_to(spec.flag_site(team)) < spec.base_blend + 20.0:
				return false
			# The spawn rows on each side of the base.
			for s in [-1.0, 1.0]:
				if at.distance_to(spec.base_place(team, -spawn_back, s * spawn_side)) < 25.0:
					return false
		for site in spec.sites:
			if at.distance_to(site.at) < 12.0:
				return false
		for lane in spec.lanes:
			for p: Vector2 in lane.path:
				if at.distance_to(p) < 12.0:
					return false
	var sx := absf(x) if spec.mirrored else x
	for layer in spec.layers_of(MapSpec.CHANNEL):
		if MapSpec.path_distance(layer.path, Vector2(sx, z)).x < layer.clear:
			return false
	for o in obstacles:
		if Vector2(x - o.x, z - o.y).length() < o.z + 25.0:
			return false
	return true


## Stops drawing a prop far away, where it's under a pixel or two.
func _far_cut(body: StaticBody3D) -> void:
	for child in body.get_children():
		if child is GeometryInstance3D:
			(child as GeometryInstance3D).visibility_range_end = spec.prop_range


## Invisible walls just inside the map's edge, past the mountains.
func _build_walls() -> void:
	var half := spec.half_size()
	for k in 4:
		var along_x := k < 2
		var side := -1.0 if k % 2 == 0 else 1.0
		var body := StaticBody3D.new()
		body.name = "Wall%d" % k
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(half * 2.0, 1200.0, 10.0) if along_x else Vector3(10.0, 1200.0, half * 2.0)
		shape.shape = box
		body.add_child(shape)
		body.position = Vector3(0.0, 300.0, side * (spec.wall + 5.0)) if along_x else Vector3(side * (spec.wall + 5.0), 300.0, 0.0)
		add_child(body)


## Each route point's twin across x = 0, or -1, matched by position.
func _mirrors(graph: RouteGraph) -> PackedInt32Array:
	var by_place := {}
	for k in graph.points.size():
		by_place[Vector2i(roundi(graph.points[k].x * 10.0), roundi(graph.points[k].z * 10.0))] = k
	var twins := PackedInt32Array()
	for k in graph.points.size():
		twins.append(by_place.get(Vector2i(roundi(-graph.points[k].x * 10.0), roundi(graph.points[k].z * 10.0)), -1))
	return twins


## The ground's height and whether it's blocked at a spread of spots over the
## playable area, and the link rules, as text for the baked links' key.
func _probe() -> String:
	var text := "%s %s %s %s %s %s" % [RouteGraph.WALL_SLOPE, RouteGraph.STEEP_SLOPE, RouteGraph.WALL_KINK, RouteGraph.SIDE_CHECK, RouteGraph.JET_SLOPE, RouteGraph.SKI_SLOPE]
	var span := spec.play_half * 2.0
	for k in 97:
		var x := fposmod(k * 137.5, span.x) - spec.play_half.x + 0.37 * k
		var z := fposmod(k * 71.3, span.y) - spec.play_half.y + 0.11 * k
		text += " %.3f %d" % [surface_at(x, z), 1 if blocked_at(x, z) else 0]
	# The deck over each generator room and its openings.
	for team in 2:
		for at in [base_place(team, OPENING_AT.x, OPENING_AT.y, 0.0), base_place(team, -2.0, 0.0, 0.0)]:
			text += " %.3f" % surface_at(at.x, at.z)
	return text


## True for a link near a base, a mesa or a cliff, where the ground beside it
## can hide a wall, so it's checked in finer steps and to each side.
func _needs_sides(a: Vector3, b: Vector3) -> bool:
	for p in [a, b]:
		if Vector2(absf(p.x) - spec.base_x, p.z).length() < 90.0:
			return true
		for m in _mesa_list:
			if Vector2(p.x - m.x, p.z - m.y).length() < m.z + 30.0:
				return true
		for c in _cliff_list:
			if Vector2(p.x, p.z).distance_to(Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), Vector2(c.x, c.y), Vector2(c.z, c.w))) < 30.0:
				return true
	return false


## The lanes in order from -z to +z, as Lanes sorts the flag approaches.
func _lanes_by_z() -> Array[Dictionary]:
	var sorted: Array[Dictionary] = spec.lanes.duplicate()
	var middle := func(lane: Dictionary) -> float:
		var total := 0.0
		for p: Vector2 in lane.path:
			total += p.y
		return total / maxf(lane.path.size(), 1)
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return middle.call(a) < middle.call(b))
	return sorted


## The bots' route graph: a lattice over the playable ground, the base
## points, the spec's sites and lane points, linked to neighbours within the
## spec's reach, then the mesa tops, tower tops and generator rooms.
func build_route_graph() -> RouteGraph:
	var graph_t := Time.get_ticks_usec()
	var graph := RouteGraph.new()
	var lanes := _lanes_by_z()
	for lane in lanes:
		graph.lane_titles.append(lane.title)
	var reach_x := int(spec.play_half.x / spec.lattice)
	var reach_z := int(spec.play_half.y / spec.lattice)
	for i in range(-reach_x, reach_x + 1):
		for j in range(-reach_z, reach_z + 1):
			var x := i * spec.lattice
			var z := j * spec.lattice
			if near_base(x, z, 6.0) or blocked_at(x, z):
				continue
			# Too steep to stand on.
			if terrain.normal_at(x, z).y < spec.stand_normal:
				continue
			graph.add_point(Vector3(x, surface_at(x, z), z))
	add_base_points(graph)
	for site in spec.sites:
		var at: Vector2 = site.at
		graph.add_interest(site.kind, site.team, graph.add_point(Vector3(at.x, surface_at(at.x, at.y), at.y)))
	# Each lane's ends are its flag approaches, team 0's first.
	for lane in lanes:
		var path: PackedVector2Array = lane.path
		for k in path.size():
			var p := graph.add_point(Vector3(path[k].x, surface_at(path[k].x, path[k].y), path[k].y))
			if k == 0 or k == path.size() - 1:
				graph.add_interest(RouteGraph.FLAG_APPROACH, 0 if k == 0 else 1, p)
	if Prof.on:
		Prof.add("build.graph.points", Time.get_ticks_usec() - graph_t)
		graph_t = Time.get_ticks_usec()
	var twins := _mirrors(graph) if spec.mirrored else PackedInt32Array()
	_mesa_list.clear()
	var mesa_layers := spec.layers_of(MapSpec.MESA)
	var spots := spec.mesa_spots()
	for k in spots.size():
		_mesa_list.append(Vector3(spots[k].x, spots[k].y, mesa_layers[k / 2 if spec.mirrored else k].foot))
	_cliff_list.clear()
	for c in spec.layers_of(MapSpec.CLIFF):
		_cliff_list.append(Vector4(c.a.x, c.a.y, c.b.x, c.b.y))
		if spec.mirrored:
			_cliff_list.append(Vector4(-c.a.x, c.a.y, -c.b.x, c.b.y))
	# blocked_at() sorts its obstacles the first time; do that here, before
	# any worker threads call it.
	blocked_at(0.0, 0.0)
	route_first_link = graph.links.size()
	route_key = RouteBake.key_for(graph.points, "%d %d %s %s %s %s" % [spec.seed, graph.links.size(), spec.link_reach, spec.link_step, spec.link_flat_step, _probe()])
	routes_loaded = use_baked_routes and spec.routes_file != "" and RouteBake.load_into(spec.routes_file, route_key, graph)
	if not routes_loaded:
		if use_baked_routes and spec.routes_file != "":
			push_warning("%s: baked route links missing or out of date, building them (run tools/bake-routes.sh)" % title)
		graph.auto_link_pairs(spec.link_reach, surface_at, blocked_at, spec.link_step, spec.link_flat_step, _needs_sides, twins, route_sampling() if threaded_links else {})
	route_end_link = graph.links.size()
	if Prof.on:
		Prof.add("build.graph.auto_link_pairs", Time.get_ticks_usec() - graph_t)
		graph_t = Time.get_ticks_usec()
	# Each mesa top, jetted up to from a point at its foot on the side facing
	# the middle, and dropped off back to it.
	var mesa_ids: Array[int] = []
	for k in spec.layers.size():
		if spec.layers[k].kind == MapSpec.MESA:
			mesa_ids.append(k)
			if spec.mirrored:
				mesa_ids.append(k)
	for n in spots.size():
		var m := spots[n]
		var top := graph.add_point(Vector3(m.x, _mesa_tops[mesa_ids[n]], m.y))
		graph.add_interest(RouteGraph.SNIPER, -1, top)
		var toward := Vector2(-m.x, -m.y).normalized()
		var foot_at: Vector2 = Vector2(m.x, m.y) + toward * (float(spec.layers[mesa_ids[n]].foot) + 3.0)
		var foot := graph.nearest(Vector3(foot_at.x, surface_at(foot_at.x, foot_at.y), foot_at.y))
		graph.add_link(foot, top, RouteGraph.Kind.JET, true)
		graph.add_link(top, foot, RouteGraph.Kind.SKI)
	link_tower_tops(graph)
	link_generator_rooms(graph)
	if Prof.on:
		Prof.add("build.graph.mesas_towers", Time.get_ticks_usec() - graph_t)
	return graph


## What's wrong with the built map, empty if nothing: each team's spawns
## reach both flags, both bases' ways in and every site over the route
## graph; no spawn, vehicle pad or site is inside a blocker; and each lane's
## points follow on from each other both ways, from team 0's flag to team 1's.
func spec_problems() -> Array[String]:
	var problems: Array[String] = []
	var graph := route_graph
	if graph == null:
		return ["no route graph"]
	var stands: Array[int] = []
	for team in 2:
		var found := graph.interest_points(RouteGraph.FLAG_STAND, team)
		if found.size() != 1:
			return ["team %d has %d flag stands" % [team, found.size()]]
		stands.append(found[0])
	var targets: Array[int] = stands.duplicate()
	for team in 2:
		targets.append_array(graph.interest_points(RouteGraph.WAY_IN, team))
	var site_points: Array[int] = []
	for e in graph.interest:
		if e.kind in [RouteGraph.POD, RouteGraph.DROP, RouteGraph.HOLD, RouteGraph.VEHICLE_PAD, RouteGraph.DEPLOY, RouteGraph.FLAG_APPROACH, RouteGraph.DEFENCE, RouteGraph.HIGH_GROUND, RouteGraph.SNIPER]:
			site_points.append(e.point)
	for team in 2:
		var spawns := graph.interest_points(RouteGraph.SPAWN, team)
		if spawns.is_empty():
			problems.append("team %d has no spawn points in the graph" % team)
		for spawn in spawns:
			for to in targets + site_points:
				if not graph.reachable(spawn, to) or not graph.reachable(to, spawn):
					problems.append("team %d's spawn %s and %s at %s aren't joined both ways" % [team, graph.points[spawn], _kind_of(graph, to), graph.points[to]])
		for point in spawn_points(team, 16):
			if blocked_at(point.origin.x, point.origin.z):
				problems.append("team %d's spawn at %s is inside a blocker" % [team, point.origin])
		if graph.interest_points(RouteGraph.VEHICLE_PAD, team).is_empty():
			problems.append("team %d has no vehicle pad site" % team)
	problems.append_array(pad_problems())
	for site in spec.sites:
		var at: Vector2 = site.at
		if blocked_at(at.x, at.y):
			problems.append("%s site at %s is inside a blocker" % [site.kind, at])
		# Sites stand above high water on a map with a tide.
		if height_at(at.x, at.y) <= spec.high_water_at(at) + 1.0:
			problems.append("%s site at %s is below the high-water line" % [site.kind, at])
	for lane in spec.lanes:
		var path: PackedVector2Array = lane.path
		var chain: Array[int] = [stands[0]]
		for p in path:
			chain.append(graph.nearest(Vector3(p.x, surface_at(p.x, p.y), p.y)))
		chain.append(stands[1])
		# Each step planned both ways, and not more than twice as long as the
		# straight line, give or take 80 m.
		var planner := RoutePlanner.new()
		for k in chain.size() - 1:
			if chain[k] == chain[k + 1]:
				continue
			for way in [[chain[k], chain[k + 1]], [chain[k + 1], chain[k]]]:
				var route := planner.plan(graph, way[0], way[1], 0.0, 100.0)
				var length := 0.0
				for n in route.size() - 1:
					length += graph.points[route[n]].distance_to(graph.points[route[n + 1]])
				var straight := graph.points[way[0]].distance_to(graph.points[way[1]])
				if route.is_empty() or length > straight * 2.0 + 80.0:
					problems.append("lane %s can't be followed from %s to %s (%.0f m for %.0f m)" % [lane.title, graph.points[way[0]], graph.points[way[1]], length, straight])
	return problems


## What's wrong with the spec's pads: each team has a Sled within
## MapSpec.SLED_REACH of its stand, no pad is in a blocker or within
## MapSpec.STAND_CLEAR of a stand, aircraft stand on open ground with a clear
## climb, and ground pads stand above the high-water line, or the low-water
## line for the Shoal Skiff.
func pad_problems() -> Array[String]:
	var problems: Array[String] = []
	var list := spec.pad_list()
	for team in 2:
		var stand := spec.flag_site(team)
		var near := INF
		for pad in list:
			if pad.team == team and pad.kind == Vehicle.Kind.BIKE:
				near = minf(near, (pad.at as Vector2).distance_to(stand))
		if near > MapSpec.SLED_REACH:
			problems.append("team %d has no Sled pad within %.0f m of its stand" % [team, MapSpec.SLED_REACH])
	for pad in list:
		var at: Vector2 = pad.at
		var label := "%s %s pad at (%.0f, %.0f)" % ["neutral" if pad.team < 0 else "team %d's" % pad.team, Vehicle.NAMES[pad.kind], at.x, at.y]
		if _frame_blocked(pad.kind, at, pad.facing):
			problems.append("%s is inside a blocker" % label)
		for team in 2:
			if at.distance_to(spec.flag_site(team)) < MapSpec.STAND_CLEAR:
				problems.append("%s can be boarded off team %d's flag stand" % [label, team])
		var y := pad_spot(pad.kind, at, pad.facing).y
		if pad.kind in [Vehicle.Kind.GUNSHIP, Vehicle.Kind.BOMBER, Vehicle.Kind.TRANSPORT]:
			# Open ground: nothing in the way round the frame and no ground
			# much higher than the pad close by, so it can lift straight off.
			var open := not _frame_blocked(pad.kind, at, pad.facing, 6.0)
			for k in 12:
				var spot := at + Vector2.from_angle(k * TAU / 12.0) * 22.0
				open = open and surface_at(spot.x, spot.y) < y + 10.0
			if not open:
				problems.append("%s has no clear climb" % label)
		elif pad.kind == Vehicle.Kind.SKIFF:
			# The Skiff can sit at the waterline, but on dry ground at low tide.
			if y < spec.low_water_at(at) + 0.5:
				problems.append("%s is below the low-water line" % label)
		elif y < spec.high_water_at(at) + 0.5:
			problems.append("%s is below the high-water line" % label)
	return problems


func _kind_of(graph: RouteGraph, point: int) -> String:
	for e in graph.interest:
		if e.point == point:
			return e.kind
	return "point"
