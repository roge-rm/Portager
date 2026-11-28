class_name CopperSteps
extends MapBuilder

## Copper Steps, a medium map: a copper basin with three rock steps up each
## side to clifftop bases at x = ±400 m, built from a MapSpec:
##   - The straight climb up the middle, over each step's cliff face: the
##     quick way down and the hard way home, jetting up every step.
##   - Two ramp roads, north and south, winding up through cuts in the steps
##     at an even grade: the long downhill haul and the tow lanes.
##   - The old landing shelves and perch cover on the steps.
## A light wind blows across the basin. The map is mirrored in x.

const CELLS := 304
const CELL := 4.0
const BASE_X := 400.0
const BASE_GROUND := 58.0
const MAP_SEED := 73
const PLAY_X := 500.0
const PLAY_Z := 290.0
const WALL := 555.0
const ROUTES_FILE := "res://maps/copper_steps.routes"
## Each step's cliff along x, how high it is and how wide its face.
const STEPS: Array[Vector3] = [Vector3(95.0, 18.0, 18.0), Vector3(185.0, 19.0, 18.0), Vector3(275.0, 21.0, 20.0)]
## The old landing shelves beside each base.
const PAD_X := 359.0
const PAD_Z := 140.0
## How far out the relay point is along the south road, from the middle.
const RELAY_X := 245.0
const COPPER := Color("945c53")
const PALE := Color("edc9a7")


## with_graph false leaves out the route graph, for a backdrop with no bots.
func _init(colours: Palette = null, with_graph := true) -> void:
	super(CopperSteps.make_spec(), colours, with_graph)


static func make_spec() -> MapSpec:
	var s := MapSpec.new()
	s.key = "copper_steps"
	s.title = "Copper Steps"
	s.seed = MAP_SEED
	s.cells = CELLS
	s.cell = CELL
	s.play_half = Vector2(PLAY_X, PLAY_Z)
	s.wall = WALL
	s.edge_height = 90.0
	s.base_x = BASE_X
	s.base_ground = BASE_GROUND
	s.base_flat = 45.0
	s.base_blend = 100.0
	s.spawn_side = 80.0
	s.spawn_back = 14.0
	s.deck_depth = 5.0
	s.broad_amount = 2.0
	s.detail_amount = 0.8
	s.palette = palette_for_map()
	s.routes_file = ROUTES_FILE

	# The three steps, each a cliff across the map, higher towards the base
	# and slanting a little, so the two sides meet in a chevron.
	for k in STEPS.size():
		var step := STEPS[k]
		var slant := 30.0 if k % 2 == 0 else -30.0
		s.add_cliff(Vector2(step.x - slant, -400.0), Vector2(step.x + slant, 400.0), step.y, step.z)
	# The ramp roads, cut through the steps.
	for side: float in [-1.0, 1.0]:
		var road := MapSpec.curve(func(x: float) -> float: return side * CopperSteps.road_z(x), -40.0, 440.0, 20.0)
		s.add_channel(road, MapSpec.along_path(road, CopperSteps.road_floor), 16.0, 34.0, 0.4, 18.0)

	s.add_base_site(RouteGraph.DEFENCE, 30.0, 24.0)
	s.add_base_site(RouteGraph.DEFENCE, 30.0, -24.0)
	s.add_base_site(RouteGraph.VEHICLE_PAD, -60.0, 0.0)
	for team in 2:
		for spot in [Vector2(-20.0, 30.0), Vector2(-20.0, -30.0), Vector2(34.0, 0.0)]:
			s.add_site(RouteGraph.DEPLOY, team, s.base_place(team, spot.x, spot.y))
	# The relay on the south road below the top step, where a runner coming
	# down the steps hands over for the climb or a Sled tows it up the road.
	s.relays.assign([Vector2(-RELAY_X, road_z(RELAY_X)), Vector2(RELAY_X, road_z(RELAY_X))])
	for spot in [Vector2(137.0, 40.0), Vector2(233.0, -45.0), Vector2(RELAY_X, road_z(RELAY_X))]:
		s.add_mirrored_site(RouteGraph.HIGH_GROUND, spot)
	for spot in [Vector2(290.0, 0.0), Vector2(PAD_X, -PAD_Z)]:
		s.add_mirrored_site(RouteGraph.SNIPER, spot)
	# Haul's pod on the basin floor, a drop behind each base, and the hold
	# points on each road and in the middle.
	s.add_site(RouteGraph.POD, -1, Vector2(0.0, 55.0))
	s.add_base_site(RouteGraph.DROP, -30.0, -40.0)
	for z in [-road_z(0.0), 0.0, road_z(0.0)]:
		s.add_site(RouteGraph.HOLD, -1, Vector2(0.0, z))

	var middle := PackedVector2Array()
	for x in [-350.0, -230.0, -140.0, -50.0, 50.0, 140.0, 230.0, 350.0]:
		middle.append(Vector2(x, 0.0))
	for side: float in [-1.0, 1.0]:
		var road := PackedVector2Array([Vector2(-345.0, side * 50.0)])
		for x in [-320.0, -220.0, -110.0, 0.0, 110.0, 220.0, 320.0]:
			road.append(Vector2(x, side * road_z(x)))
		road.append(Vector2(345.0, side * 50.0))
		s.add_lane("north ledge" if side < 0.0 else "south ledge", road)
		if side < 0.0:
			s.add_lane("straight climb", middle)

	s.add_props(MapSpec.ROCKS, 12, 300, Rect2(30.0, -260.0, 420.0, 520.0), Vector2(2.0, 4.5))
	s.add_wind(90.0, 30.0, Vector2(2.0, 7.0), 16.0)
	return s


static func palette_for_map() -> Palette:
	var made := Palette.paperback()
	made.title = "Copper Steps"
	made.zenith = Color(0.19, 0.39, 0.48)
	made.horizon = Color(0.98, 0.83, 0.65)
	made.sky_middle = Color(0.42, 0.61, 0.62, 1.0)
	made.far_range = Color(0.47, 0.44, 0.58, 1.0)
	made.near_range = Color(0.37, 0.32, 0.46, 1.0)
	made.fog_colour = Color(0.79, 0.67, 0.65)
	made.fog_density = 0.0016
	made.ambient_energy = 0.52
	made.shade_dark = 0.40
	made.figure_line_scale = 0.8
	made.grass = Color(0.81, 0.45, 0.33)
	made.grass_dark = Color(0.73, 0.39, 0.31)
	made.dirt = Color(0.63, 0.34, 0.33)
	made.rock = Color(0.53, 0.28, 0.35)
	made.rock_alt = Color(0.65, 0.36, 0.36)
	made.strata = 7.8
	made.strata_fade_distance = 340.0
	made.low = Color(0.96, 0.69, 0.48)
	made.low_height = 6.0
	made.high = Color(0.92, 0.61, 0.42)
	made.high_height = BASE_GROUND - 6.0
	made.patch_colour = Color(0.73, 0.49, 0.46)
	made.patch_amount = 0.15
	made.patch_size = 13.0
	made.variation_size = 36.0
	made.structure = Color(0.88, 0.79, 0.71)
	made.boulder = Color(0.53, 0.35, 0.41)
	return made


## Where the south road runs, its middle in z for a spot along x, winding
## and bending in to the base at the top. The north road is its mirror in z.
static func road_z(x: float) -> float:
	var ax := absf(x)
	return 125.0 + 18.0 * sin(ax * 0.02 - 0.8) - 65.0 * smoothstep(300.0, 390.0, ax)


## The road's floor along x: the basin in the middle, rising evenly to the
## clifftop at no more than about 1 in 4.
static func road_floor(x: float) -> float:
	return BASE_GROUND * smoothstep(40.0, 395.0, absf(x))


## Perch cover on the steps and the old landing shelves' marks and pylons.
func _dress(parent: Node3D) -> void:
	for direction: float in [-1.0, 1.0]:
		for side: float in [-1.0, 1.0]:
			_landing_marks(parent, Vector2(direction * PAD_X, side * PAD_Z))
			cover_box(parent, Vector2(direction * 137.0, side * 61.0), Vector3(10.0, 4.4, 5.0), COPPER, side * 0.22)
			cover_box(parent, Vector2(direction * 233.0, side * 74.0), Vector3(7.0, 5.8, 9.0), COPPER.darkened(0.12), side * -0.27)
			cover_box(parent, Vector2(direction * (PAD_X + 22.0), side * (PAD_Z + 21.0)), Vector3(2.8, 2.2, 2.8), PALE)
		cover_box(parent, Vector2(direction * 50.0, 22.0), Vector3(9.0, 3.2, 4.0), COPPER, direction * 0.3)
		cover_box(parent, Vector2(direction * 50.0, -22.0), Vector3(9.0, 3.2, 4.0), COPPER, direction * -0.3)


func _landing_marks(parent: Node3D, at: Vector2) -> void:
	var strips := []
	var paint := Color(PALE, 0.0)
	for side: float in [-1.0, 1.0]:
		var bar := Cel.box(Vector3(22.0, 0.035, 0.52))
		strips.append([bar, Transform3D(Basis.IDENTITY, Vector3(0, 0, side * 7.8)), paint])
	var crossbar := Cel.box(Vector3(0.58, 0.035, 15.4))
	strips.append([crossbar, Transform3D.IDENTITY, paint])
	var view := MeshInstance3D.new()
	view.mesh = Cel.merged(strips)
	view.material_override = Cel.material(Color.WHITE, 0.0, false, true)
	view.position = Vector3(at.x, ground_height(at.x, at.y) + 0.045, at.y)
	view.visibility_range_end = 355.0
	parent.add_child(view)
