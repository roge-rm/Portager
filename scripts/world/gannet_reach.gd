class_name GannetReach
extends MapBuilder

## Gannet Reach, a medium coastal map: two bases on grassy headlands at
## x = ±382 m with the open sea to the south (+z), built from a MapSpec:
##   - A causeway along the middle, a raised road that runs down off each
##     headland at an even grade, lined with concrete barriers: the long
##     downhill haul and the tow lane.
##   - A cliff path to the north (-z), high ground above a sheer face, open
##     and exposed, with the headlands' steep fronts the hard way up.
##   - Tidal flats to the south, cut by a creek and dotted with sea stacks,
##     that flood at high tide. A dry sand spit runs out from the causeway to
##     an island hold point that stays above the water.
## The map is mirrored in x.

const CELLS := 288
const CELL := 4.0
const BASE_X := 382.0
const HEADLAND_HEIGHT := 39.0
const MAP_SEED := 295
const PLAY_X := 490.0
const PLAY_Z := 330.0
const WALL := 540.0
const ROUTES_FILE := "res://maps/gannet_reach.routes"
## The tide: low and high water in metres and one cycle in seconds.
const LOW_WATER := -5.0
const HIGH_WATER := 2.6
const TIDE_PERIOD := 240.0
## Where the cliff's face runs in z, and the causeway's top in the middle.
const CLIFF_Z := -105.0
const CAUSEWAY := 7.0
## The spit's top, clear of high water.
const SPIT := 4.4
const CONCRETE := Color("969995")
const STEEL := Color("526064")
const SEA := Color("47768b")


## with_graph false leaves out the route graph, for a backdrop with no bots.
func _init(colours: Palette = null, with_graph := true) -> void:
	super(GannetReach.make_spec(), colours, with_graph)


static func make_spec() -> MapSpec:
	var s := MapSpec.new()
	s.key = "gannet_reach"
	s.title = "Gannet Reach"
	s.seed = MAP_SEED
	s.cells = CELLS
	s.cell = CELL
	s.play_half = Vector2(PLAY_X, PLAY_Z)
	s.wall = WALL
	s.edge_height = 90.0
	s.sea_side = 1
	s.sea_floor = -30.0
	s.base_x = BASE_X
	s.base_ground = HEADLAND_HEIGHT
	s.base_flat = 45.0
	s.base_blend = 100.0
	s.spawn_side = 80.0
	s.spawn_back = 14.0
	s.deck_depth = 5.0
	s.broad_amount = 1.8
	s.detail_amount = 0.7
	s.palette = palette_for_map()
	s.routes_file = ROUTES_FILE

	# Low swells over the flats, and the headlands lifted at each end with a
	# steep front.
	s.add_ridges(3.0, 2.0, 12.0, Vector2(150.0, 300.0), 0.6, HEADLAND_HEIGHT - 3.0, Vector2(190.0, 320.0))
	# The north bank stands a few metres over the tidal flats, and the cliff
	# path's plateau over that, its face a sheer drop, rising to meet each
	# headland.
	var bank := MapSpec.curve(func(_x: float) -> float: return -35.0, -40.0, 440.0, 40.0)
	s.add_crest(bank, MapSpec.along_path(bank, func(_x: float) -> float: return 5.0), 70.0, 100.0)
	var plateau := MapSpec.curve(func(_x: float) -> float: return CLIFF_Z - 125.0, -40.0, 440.0, 20.0)
	s.add_crest(plateau, MapSpec.along_path(plateau, GannetReach.plateau_top), 117.0, 133.0, 1.5)
	var creek := MapSpec.curve(GannetReach.creek_z, -40.0, 220.0, 20.0)
	s.add_channel(creek, MapSpec.along_path(creek, func(_x: float) -> float: return -4.0), 9.0, 30.0, 0.5, 14.0)
	# The causeway, banked up over the flats and cut into each headland.
	var road := MapSpec.curve(func(_x: float) -> float: return 0.0, -40.0, 420.0, 20.0)
	s.add_channel(road, MapSpec.along_path(road, GannetReach.causeway_top), 11.0, 38.0, 0.0, 18.0)
	var spit := PackedVector2Array([Vector2(0.0, 10.0), Vector2(0.0, 135.0)])
	s.add_crest(spit, PackedFloat32Array([SPIT, SPIT]), 6.0, 24.0)
	s.add_basin(Vector2(0.0, 150.0), -6.0, 20.0, 46.0)
	# Sea stacks on the flats.
	s.add_mesa(Vector2(150.0, 175.0), 15.0, 8.0, 18.0)
	s.add_mesa(Vector2(245.0, 215.0), 11.0, 7.0, 16.0)

	s.add_base_site(RouteGraph.DEFENCE, 30.0, 24.0)
	s.add_base_site(RouteGraph.DEFENCE, 30.0, -24.0)
	s.add_base_site(RouteGraph.VEHICLE_PAD, -60.0, 0.0)
	for team in 2:
		for spot in [Vector2(-20.0, 30.0), Vector2(-20.0, -30.0), Vector2(34.0, 0.0)]:
			s.add_site(RouteGraph.DEPLOY, team, s.base_place(team, spot.x, spot.y))
	# The relay on the causeway at the foot of each headland, where it levels
	# out and the climb home starts.
	s.relays.assign([Vector2(-180.0, 0.0), Vector2(180.0, 0.0)])
	s.add_mirrored_site(RouteGraph.HIGH_GROUND, Vector2(120.0, -70.0))
	for spot in [Vector2(120.0, -135.0), Vector2(260.0, -130.0)]:
		s.add_mirrored_site(RouteGraph.SNIPER, spot)
	# Haul's pod on the north bank by the causeway, a drop behind each base,
	# and the hold points on the cliff top, the causeway and the island, all
	# above high water.
	s.add_site(RouteGraph.POD, -1, Vector2(0.0, -42.0))
	s.add_base_site(RouteGraph.DROP, -30.0, -40.0)
	for at in [Vector2(0.0, -150.0), Vector2(0.0, 0.0), Vector2(0.0, 150.0)]:
		s.add_site(RouteGraph.HOLD, -1, at)

	var cliff_path := PackedVector2Array([Vector2(-330.0, -60.0)])
	for x in [-300.0, -180.0, -60.0, 60.0, 180.0, 300.0]:
		cliff_path.append(Vector2(x, -135.0))
	cliff_path.append(Vector2(330.0, -60.0))
	var causeway := PackedVector2Array()
	for x in [-330.0, -220.0, -100.0, 100.0, 220.0, 330.0]:
		causeway.append(Vector2(x, 0.0))
	var flats := PackedVector2Array([Vector2(-330.0, 60.0)])
	for at in [Vector2(-270.0, 175.0), Vector2(-90.0, 200.0), Vector2(90.0, 200.0), Vector2(270.0, 175.0)]:
		flats.append(at)
	flats.append(Vector2(330.0, 60.0))
	s.add_lane("cliff path", cliff_path)
	s.add_lane("causeway", causeway)
	s.add_lane("tidal flats", flats)

	s.add_props(MapSpec.ROCKS, 14, 300, Rect2(40.0, -300.0, 420.0, 260.0), Vector2(2.5, 5.0))
	s.add_mesa_rocks(3, Vector2(2.0, 4.0))
	s.add_tide(LOW_WATER, HIGH_WATER, TIDE_PERIOD, 0.1, Rect2(), SEA)
	return s


static func palette_for_map() -> Palette:
	var made := Palette.paperback()
	made.title = "Gannet Reach"
	made.zenith = Color("50778c")
	made.sky_middle = Color("8daeb9")
	made.horizon = Color("e1d5bf")
	made.sky_ground = Color("a7b1af")
	made.fog_colour = Color("a3b6bc")
	made.fog_density = 0.0017
	made.far_range = Color("8c9da6")
	made.near_range = Color("6a7d85")
	made.near_range_height = 0.08
	made.cloud_amount = 0.38
	made.cloud_colour = Color("f3e6d6")
	made.cloud_shade = Color("a9b7c2")
	made.sun_colour = Color("fff0ce")
	made.ambient = Color("a0b9c6")
	made.shade_colour = Color(Color("63879a"), 0.55)
	made.grass = Color("879384")
	made.grass_dark = Color("757f77")
	made.dirt = Color("ae9d8a")
	made.rock = Color("626773")
	made.rock_alt = Color("80848b")
	made.strata = 3.4
	made.strata_fade_distance = 350.0
	made.low = Color("b7ad9d")
	made.low_height = 3.0
	made.high = Color("acaa95")
	made.high_height = HEADLAND_HEIGHT - 2.0
	made.patch_colour = Color("83918d")
	made.patch_size = 12.0
	made.patch_amount = 0.18
	made.variation_colour = Color("c4ccbf")
	made.variation = 0.28
	made.variation_size = 25.0
	made.structure = Color("c7c6b9")
	made.boulder = Color("727477")
	made.tech_glow = Color("fbe0a0")
	return made


## The causeway's top along x: level over the middle, then up the headland
## at no more than about 1 in 6.
static func causeway_top(x: float) -> float:
	return CAUSEWAY + (HEADLAND_HEIGHT - CAUSEWAY) * smoothstep(90.0, 370.0, absf(x))


## The plateau's top along x: level over the middle and up to the headland
## at each end.
static func plateau_top(x: float) -> float:
	return 24.0 + (HEADLAND_HEIGHT - 24.0) * smoothstep(170.0, 330.0, absf(x))


## Where the creek runs across the flats, its middle in z for a spot along x.
static func creek_z(x: float) -> float:
	return 100.0 + 14.0 * cos(x / 60.0)


func midfield_supply() -> Vector2:
	return Vector2(0, 12)


## Concrete barriers along the causeway with a painted line down it, steel
## light masts where it climbs, and reef rocks on the flats.
func _dress(parent: Node3D) -> void:
	var road_marks := []
	for side: float in [-1.0, 1.0]:
		for offset: float in [46.0, 101.0, 156.0, 211.0]:
			var x := side * offset
			cover_box(parent, Vector2(x, -16.0), Vector3(11.2, 1.7, 2.4), CONCRETE, side * 0.05)
			cover_box(parent, Vector2(x, 16.0), Vector3(11.2, 1.7, 2.4), CONCRETE, side * -0.05)
			var rise := ground_height(x + 2.0, 0.0) - ground_height(x - 2.0, 0.0)
			var tilt := Basis(Vector3.BACK, atan2(rise, 4.0))
			var centre := Vector3(x, ground_height(x, 0.0) + 0.1, 0.0)
			road_marks.append([Cel.box(Vector3(4.0, 0.018, 0.24)), Transform3D(tilt, centre), Color(Color("ddd6b4"), 0.0)])
		for z: float in [-22.0, 22.0]:
			var mast := Vector2(side * 262.0, z)
			cover_box(parent, mast, Vector3(3.5, 8.1, 3.8), STEEL)
			var top := Vector3(mast.x, ground_height(mast.x, mast.y) + 7.95, mast.y)
			_box(parent, Vector3(3.6, 0.45, 3.9), Transform3D(Basis.IDENTITY, top), Cel.glow(Color("f9dca4")))
		for offset: float in [72.0, 220.0]:
			_reef_rock(parent, Vector2(side * offset, 238.0 + 10.0 * sin(offset * 0.031)), 5.0 + offset / 100.0)
	var marks := MeshInstance3D.new()
	marks.mesh = Cel.merged(road_marks)
	marks.material_override = Cel.material(Color.WHITE, 0.0, false, true)
	parent.add_child(marks)


func _reef_rock(parent: Node3D, at: Vector2, size: float) -> void:
	var centre := Vector3(at.x, ground_height(at.x, at.y) + size * 0.27, at.y)
	_far_cut(_rock(parent, centre, size))
	obstacles.append(Vector3(at.x, at.y, size * 1.2))
