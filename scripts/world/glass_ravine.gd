class_name GlassRavine
extends MapBuilder

## Glass Ravine, a medium canyon map: two bases on a plateau at x = ±370 m
## with a ravine cut between them along the middle, built from a MapSpec:
##   - The ravine floor, low and sheltered, ending at a steep headwall below
##     each base: the straight way across and the hard way home.
##   - A shelf road cut into the ravine's south wall, falling evenly from
##     each base to the middle: the long downhill haul and the tow lane.
##   - The north and south ledges, level along the top of each wall, with a
##     high service span between them over the middle and broken bridges
##     reaching out from them.
## The wind blows across the ravine towards the south ledge. The map is
## mirrored in x.

const CELLS := 288
const CELL := 4.0
const BASE_X := 370.0
const BASE_GROUND := 42.0
const MAP_SEED := 138
const PLAY_X := 470.0
const PLAY_Z := 250.0
const WALL := 520.0
const ROUTES_FILE := "res://maps/glass_ravine.routes"
## The ledges' height, which the service span's deck matches, and where
## along x the headwall below each base rises.
const LEDGE := 40.0
const HEADWALL := Vector2(235.0, 305.0)
## How far out past its lane each ledge's middle runs, so its flat top
## reaches the edge mountains.
const LEDGE_OUT := 145.0
## The broken bridges: along x, from the ledge at BRIDGE_BANK out to the tip
## in z. The service span reaches SPAN_BANK either side of the middle.
const BRIDGE_X := 84.0
const BRIDGE_BANK := 100.0
const BRIDGE_TIP := 20.0
const SPAN_BANK := 100.0
const SPAN_DECK := LEDGE
## Where the broken bridges' pedestals stand on the walls, in z.
const PEDESTAL_Z := 38.0
## The relay point on the ravine floor at the headwall's foot.
const RELAY_X := 215.0
const BRIDGE_FRAME := Color("394758")
const BRIDGE_DECK := Color("8f929c")
const BRIDGE_MARK := Color("ecb98e")


## with_graph false leaves out the route graph, for a backdrop with no bots.
func _init(colours: Palette = null, with_graph := true) -> void:
	super(GlassRavine.make_spec(), colours, with_graph)


static func make_spec() -> MapSpec:
	var s := MapSpec.new()
	s.key = "glass_ravine"
	s.title = "Glass Ravine"
	s.seed = MAP_SEED
	s.cells = CELLS
	s.cell = CELL
	s.play_half = Vector2(PLAY_X, PLAY_Z)
	s.wall = WALL
	s.edge_height = 100.0
	s.base_x = BASE_X
	s.base_ground = BASE_GROUND
	s.base_flat = 45.0
	s.base_blend = 100.0
	s.spawn_side = 80.0
	s.spawn_back = 14.0
	s.deck_depth = 5.0
	s.broad_amount = 2.0
	s.detail_amount = 0.7
	s.palette = palette_for_map()
	s.routes_file = ROUTES_FILE

	# Low folds over the middle and the plateau lifted at each end, its front
	# the headwall.
	s.add_ridges(3.0, 2.5, 8.0, Vector2(150.0, 300.0), 0.6, LEDGE, HEADWALL)
	# The ledges, level from the top of each wall out to the edge mountains.
	for side: float in [-1.0, 1.0]:
		var ledge := MapSpec.curve(func(x: float) -> float: return side * (LEDGE_OUT + absf(GlassRavine.north_z(x))), -40.0, 440.0, 20.0)
		s.add_crest(ledge, MapSpec.along_path(ledge, func(_x: float) -> float: return LEDGE), LEDGE_OUT + 40.0, LEDGE_OUT + 78.0)
	# The ravine floor, stopping short of the headwall.
	var ravine := MapSpec.curve(func(_x: float) -> float: return 0.0, -40.0, 240.0, 20.0)
	s.add_channel(ravine, MapSpec.along_path(ravine, func(_x: float) -> float: return 2.0), 16.0, 40.0, 0.4, 18.0)
	# The shelf road down the south wall.
	var shelf := MapSpec.curve(GlassRavine.shelf_z, -40.0, 440.0, 20.0)
	s.add_channel(shelf, MapSpec.along_path(shelf, GlassRavine.shelf_floor), 10.0, 26.0, 0.3, 14.0)

	s.add_base_site(RouteGraph.DEFENCE, 30.0, 24.0)
	s.add_base_site(RouteGraph.DEFENCE, 30.0, -24.0)
	s.add_base_site(RouteGraph.VEHICLE_PAD, -60.0, 0.0)
	for team in 2:
		for spot in [Vector2(-20.0, 30.0), Vector2(-20.0, -30.0), Vector2(34.0, 0.0)]:
			s.add_site(RouteGraph.DEPLOY, team, s.base_place(team, spot.x, spot.y))
	# The relay at the foot of the headwall, where a runner coming along the
	# floor hands over for the climb.
	s.relays.assign([Vector2(-RELAY_X, 0.0), Vector2(RELAY_X, 0.0)])
	for spot in [Vector2(130.0, -75.0), Vector2(130.0, 125.0), Vector2(RELAY_X, 0.0)]:
		s.add_mirrored_site(RouteGraph.HIGH_GROUND, spot)
	s.add_mirrored_site(RouteGraph.SNIPER, Vector2(260.0, north_z(260.0) - 10.0))
	# Haul's pod on the south ledge, a drop on the ravine floor out from each
	# base, clear of the north wall, and the hold points on each ledge and the
	# ravine floor.
	s.add_site(RouteGraph.POD, -1, Vector2(0.0, 125.0))
	s.add_drop_sites(-20.0)
	for z in [-120.0, 0.0, 115.0]:
		s.add_site(RouteGraph.HOLD, -1, Vector2(0.0, z))

	var north_road := PackedVector2Array([Vector2(-320.0, -60.0)])
	for x in [-290.0, -190.0, -60.0, 60.0, 190.0, 290.0]:
		north_road.append(Vector2(x, north_z(x) - 15.0))
	north_road.append(Vector2(320.0, -60.0))
	var floor_road := PackedVector2Array()
	for x in [-320.0, -260.0, -160.0, -50.0, 50.0, 160.0, 260.0, 320.0]:
		floor_road.append(Vector2(x, 0.0))
	var shelf_road := PackedVector2Array([Vector2(-330.0, 45.0)])
	for x in [-300.0, -200.0, -100.0, 100.0, 200.0, 300.0]:
		shelf_road.append(Vector2(x, shelf_z(x)))
	shelf_road.append(Vector2(330.0, 45.0))
	s.add_lane("north ledge", north_road)
	s.add_lane("ravine floor", floor_road)
	s.add_lane("south ledge", shelf_road)

	s.add_props(MapSpec.ROCKS, 10, 300, Rect2(40.0, -230.0, 400.0, 460.0), Vector2(2.0, 4.0))
	s.add_props(MapSpec.SPIRES, 6, 200, Rect2(60.0, -220.0, 380.0, 440.0), Vector2(8.0, 16.0))
	s.add_wind(90.0, 40.0, Vector2(3.0, 11.0), 12.0)
	return s


static func palette_for_map() -> Palette:
	var made := Palette.paperback()
	made.title = "Glass Ravine"
	made.zenith = Color("3e7487")
	made.horizon = Color("f3d6b7")
	made.sky_middle = Color("93bab6")
	made.sky_middle_height = 0.37
	made.sky_ground = Color("9eb6ad")
	made.far_range = Color("7a979d")
	made.near_range = Color("557d85")
	made.far_range_height = 0.22
	made.near_range_height = 0.12
	made.sun_direction = Vector3(-0.42, 0.78, 0.46)
	made.sun_colour = Color("fff0ce")
	made.ambient = Color("83babe")
	made.ambient_energy = 0.54
	made.shade_dark = 0.43
	made.shade_colour = Color(0.22, 0.39, 0.52, 0.42)
	made.fog_colour = Color("aac6bc")
	made.fog_density = 0.0019
	made.ink = Color("172832")
	made.line_width = 1.18
	made.grass = Color("80b5a3")
	made.grass_dark = Color("6a9e94")
	made.dirt = Color("719991")
	made.rock = Color("317b81")
	made.rock_alt = Color("569c97")
	made.strata = 6.0
	made.strata_fade_distance = 340.0
	made.low = Color("abccba")
	made.low_height = 8.0
	made.high = Color("8ab9a7")
	made.high_height = LEDGE + 2.0
	made.patch_colour = Color("96bab0")
	made.patch_size = 9.0
	made.patch_amount = 0.16
	made.variation_colour = Color("a5d2c0")
	made.variation_size = 29.0
	made.variation = 0.3
	made.structure = Color("b2b9bd")
	made.boulder = Color("4c8287")
	return made


## Where the north ledge's lane runs, in z for a spot along x. The ledges'
## flat tops start 40 m on from it towards the middle, and the south ledge's
## is its mirror.
static func north_z(x: float) -> float:
	return -100.0 + 5.0 * cos(x / 60.0)


## Where the shelf road runs along the south wall, bending in to the base.
static func shelf_z(x: float) -> float:
	return 65.0 - 25.0 * smoothstep(260.0, 360.0, absf(x))


## The shelf road's floor along x: low in the middle, rising evenly to the
## plateau at no more than about 1 in 7.
static func shelf_floor(x: float) -> float:
	return 12.0 + (BASE_GROUND - 12.0) * smoothstep(40.0, 345.0, absf(x))


## The service span over the middle, linked into the route graph.
func build_route_graph() -> RouteGraph:
	var graph := super()
	var north := graph.nearest(Vector3(0, SPAN_DECK, -SPAN_BANK + 4.0))
	var south := graph.nearest(Vector3(0, SPAN_DECK, SPAN_BANK - 4.0))
	var previous := north
	for z: float in [-75.0, -50.0, -25.0, 0.0, 25.0, 50.0, 75.0]:
		var point := graph.add_point(Vector3(0, SPAN_DECK, z))
		graph.add_link(previous, point, RouteGraph.Kind.RUN)
		graph.add_link(point, previous, RouteGraph.Kind.RUN)
		previous = point
	graph.add_link(previous, south, RouteGraph.Kind.RUN)
	graph.add_link(south, previous, RouteGraph.Kind.RUN)
	return graph


## The service span, the broken bridges reaching out from each ledge, and
## cover on the floor and the ledges.
func _dress(parent: Node3D) -> void:
	var details := []
	_service_span(parent, details)
	for direction: float in [-1.0, 1.0]:
		for side: float in [-1.0, 1.0]:
			_bridge_stub(parent, direction * BRIDGE_X, side, details)
			cover_box(parent, Vector2(direction * 60.0, side * 9.0), Vector3(9.6, 3.1, 4.3), BRIDGE_FRAME, direction * side * 0.26)
			cover_box(parent, Vector2(direction * 143.0, side * 128.0), Vector3(10.0, 4.2, 4.8), BRIDGE_FRAME, -direction * side * 0.2)
		cover_box(parent, Vector2(direction * 180.0, -8.0), Vector3(7.0, 4.6, 3.8), BRIDGE_DECK, -direction * 0.37)
	var view := MeshInstance3D.new()
	view.mesh = Cel.merged(details)
	view.material_override = Cel.material(Color.WHITE, 0.0, false, true)
	parent.add_child(view)


func _service_span(parent: Node3D, details: Array) -> void:
	var centre := Vector3(0.0, SPAN_DECK - 0.9, 0.0)
	_box(parent, Vector3(13.0, 1.8, SPAN_BANK * 2.0), Transform3D(Basis.IDENTITY, centre), Cel.material(BRIDGE_DECK))
	for edge: float in [-1.0, 1.0]:
		var at := centre + Vector3(edge * 6.0, -1.35, 0.0)
		_box(parent, Vector3(0.85, 1.35, SPAN_BANK * 2.0 - 8.0), Transform3D(Basis.IDENTITY, at), Cel.material(BRIDGE_FRAME))
		for z: float in [-64.0, -32.0, 0.0, 32.0, 64.0]:
			_detail(details, Vector3(0.36, 0.03, 13.0), Vector3(edge * 5.85, SPAN_DECK + 0.02, z), BRIDGE_MARK)
	# Piers down to the floor either side of the middle.
	for z: float in [-30.0, 30.0]:
		var ground := ground_height(0.0, z) - 2.0
		var height := SPAN_DECK - 1.8 - ground
		_box(parent, Vector3(4.0, height, 4.0), Transform3D(Basis.IDENTITY, Vector3(0.0, ground + height * 0.5, z)), Cel.material(BRIDGE_FRAME))
		obstacles.append(Vector3(0.0, z, 3.0))


## A broken bridge reaching out from a ledge, its root on the ledge kept out
## of the route graph so routes go round its rails.
func _bridge_stub(parent: Node3D, x: float, side: float, details: Array) -> void:
	var deck := ground_height(x, side * BRIDGE_BANK) + 0.28
	var length := BRIDGE_BANK - BRIDGE_TIP
	var middle := Vector3(x, deck - 0.8, side * (BRIDGE_BANK + BRIDGE_TIP) * 0.5)
	_box(parent, Vector3(11.0, 1.6, length), Transform3D(Basis.IDENTITY, middle), Cel.material(BRIDGE_DECK))
	for z: float in [BRIDGE_BANK - 2.0, BRIDGE_BANK - 10.0, BRIDGE_BANK - 18.0]:
		obstacles.append(Vector3(x, side * z, 6.0))
	var pedestal_z := side * PEDESTAL_Z
	var ground := ground_height(x, pedestal_z) - 2.0
	var height := deck - 1.2 - ground
	_box(parent, Vector3(6.0, height, 5.5), Transform3D(Basis.IDENTITY, Vector3(x, ground + height * 0.5, pedestal_z)), Cel.material(BRIDGE_FRAME))
	obstacles.append(Vector3(x, pedestal_z, 4.0))
	for edge: float in [-1.0, 1.0]:
		var rail_x := x + edge * 5.2
		var rail := Vector3(rail_x, deck + 0.46, middle.z + side * 2.0)
		_box(parent, Vector3(0.64, 0.92, length - 4.0), Transform3D(Basis.IDENTITY, rail), Cel.material(BRIDGE_FRAME))
		_detail(details, Vector3(0.16, 0.16, length - 7.0), rail + Vector3(edge * 0.36, 0.18, 0), BRIDGE_MARK)
		var tip := Vector3(rail_x, deck - 2.15, side * (BRIDGE_TIP - 2.4))
		var tilt := Basis(Vector3.RIGHT, side * (0.22 if edge < 0.0 else 0.42))
		_box(parent, Vector3(1.15, 1.1, 7.1), Transform3D(tilt, tip), Cel.material(BRIDGE_FRAME))
		var brace_top := Vector3(rail_x, deck - 1.9, side * (BRIDGE_TIP + 4.0))
		var brace_base := Vector3(x + edge * 2.7, maxf(ground + 0.5, deck - 15.0), pedestal_z)
		var brace := Transform3D(Basis.IDENTITY, brace_top.lerp(brace_base, 0.5)).looking_at(brace_top)
		_box(parent, Vector3(1.2, 1.3, brace_top.distance_to(brace_base)), brace, Cel.material(BRIDGE_FRAME))
	for offset: float in [-3.5, 0.0, 3.5]:
		_detail(details, Vector3(1.6, 0.06, 0.67), Vector3(x + offset, deck - 0.02, side * (BRIDGE_TIP + 2.2)), BRIDGE_MARK)


static func _detail(parts: Array, size: Vector3, at: Vector3, colour: Color) -> void:
	parts.append([Cel.box(size), Transform3D(Basis.IDENTITY, at), Color(colour, 0.0)])
