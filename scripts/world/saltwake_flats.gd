class_name SaltwakeFlats
extends MapBuilder

## Saltwake Flats, a medium map: a pale salt pan between two bases on raised
## terraces at x = ±430 m, built from a MapSpec:
##   - The pan falls gently from the foot of each terrace to a shallow wake in
##     the middle, a long open downhill run, and the terrace's front is a
##     steep rim you jet up, the hard way home.
##   - A drainage cut to the north (-z) with a smooth floor that climbs to
##     each terrace's flank: the sheltered back road and the tow lane.
##   - A wind berm to the south (+z), a high crest with takeoff humps along
##     it that joins the terraces level.
##   - A few salt stacks and windbreak walls across the pan for cover.
## The wind blows across the map from the berm towards the cut, so both
## teams get the same crosswind. The map is mirrored in x.

const CELLS := 336
const CELL := 4.0
const BASE_X := 430.0
const BASE_GROUND := 24.0
const MAP_SEED := 481
const PLAY_X := 570.0
const PLAY_Z := 380.0
const WALL := 630.0
const ROUTES_FILE := "res://maps/saltwake_flats.routes"
## The pan's height out from the terraces, before the wake and the noise.
const PAN := -4.0
## How high each terrace stands over the pan, and where along x its rim rises.
const TERRACE := 28.0
const RIM := Vector2(255.0, 330.0)
## How far out the relay point is along the cut, from the middle.
const RELAY_X := 215.0


## with_graph false leaves out the route graph, for a backdrop with no bots.
func _init(colours: Palette = null, with_graph := true) -> void:
	super(SaltwakeFlats.make_spec(), colours, with_graph)


static func make_spec() -> MapSpec:
	var s := MapSpec.new()
	s.key = "saltwake_flats"
	s.title = "Saltwake Flats"
	s.seed = MAP_SEED
	s.cells = CELLS
	s.cell = CELL
	s.play_half = Vector2(PLAY_X, PLAY_Z)
	s.wall = WALL
	s.edge_height = 80.0
	s.base_x = BASE_X
	s.base_ground = BASE_GROUND
	s.base_flat = 45.0
	s.base_blend = 100.0
	s.spawn_side = 90.0
	s.spawn_back = 14.0
	s.deck_depth = 5.0
	s.broad_amount = 1.6
	s.detail_amount = 0.5
	s.palette = palette_for_map()
	s.routes_file = ROUTES_FILE

	# Low ripples over the pan and the terraces lifted at each end, their
	# fronts a steep rim.
	s.add_ridges(4.0, 2.0, 10.0, Vector2(200.0, 330.0), 0.5, TERRACE, RIM)
	s.add_basin(Vector2(0.0, 0.0), 9.0, 50.0, 320.0)
	var cut := MapSpec.curve(SaltwakeFlats.cut_z, -40.0, 440.0, 20.0)
	s.add_channel(cut, MapSpec.along_path(cut, SaltwakeFlats.cut_floor), 22.0, 62.0, 0.6, 26.0)
	var berm := MapSpec.curve(SaltwakeFlats.berm_z, -40.0, 440.0, 10.0)
	s.add_crest(berm, MapSpec.along_path(berm, SaltwakeFlats.berm_top), 9.0, 52.0, 1.0)
	# Salt stacks off the middle of the pan.
	s.add_mesa(Vector2(165.0, -78.0), 13.0, 11.0, 20.0)
	s.add_mesa(Vector2(205.0, 92.0), 15.0, 12.0, 22.0)

	s.add_base_site(RouteGraph.DEFENCE, 30.0, 24.0)
	s.add_base_site(RouteGraph.DEFENCE, 30.0, -24.0)
	s.add_base_site(RouteGraph.VEHICLE_PAD, -60.0, 0.0)
	for team in 2:
		for spot in [Vector2(-20.0, 30.0), Vector2(-20.0, -30.0), Vector2(34.0, 0.0)]:
			s.add_site(RouteGraph.DEPLOY, team, s.base_place(team, spot.x, spot.y))
	# The relay: in the cut below the rim, where a runner coming down hands
	# over for the climb or a Sled tows it up the cut.
	s.relays.assign([Vector2(-RELAY_X, cut_z(RELAY_X)), Vector2(RELAY_X, cut_z(RELAY_X))])
	for spot in [Vector2(RIM.y + 20.0, -45.0), Vector2(110.0, 0.0), Vector2(RELAY_X, cut_z(RELAY_X))]:
		s.add_mirrored_site(RouteGraph.HIGH_GROUND, spot)
	s.add_mirrored_site(RouteGraph.SNIPER, Vector2(300.0, berm_z(300.0)))
	# Haul's pod on the pan between the wake and the berm, a drop behind each
	# base, and the hold points in the cut, the wake and on the berm.
	s.add_site(RouteGraph.POD, -1, Vector2(0.0, 70.0))
	s.add_base_site(RouteGraph.DROP, -30.0, -40.0)
	for z in [cut_z(0.0), 0.0, berm_z(0.0)]:
		s.add_site(RouteGraph.HOLD, -1, Vector2(0.0, z))

	var cut_road := PackedVector2Array([Vector2(-370.0, -55.0)])
	for x in [-385.0, -300.0, -180.0, -60.0, 60.0, 180.0, 300.0, 385.0]:
		cut_road.append(Vector2(x, cut_z(absf(x))))
	cut_road.append(Vector2(370.0, -55.0))
	var pan := PackedVector2Array()
	for x in [-370.0, -250.0, -110.0, 110.0, 250.0, 370.0]:
		pan.append(Vector2(x, 0.0))
	var berm_road := PackedVector2Array([Vector2(-370.0, 60.0)])
	for x in [-340.0, -220.0, -90.0, 90.0, 220.0, 340.0]:
		berm_road.append(Vector2(x, berm_z(absf(x))))
	berm_road.append(Vector2(370.0, 60.0))
	s.add_lane("drainage cut", cut_road)
	s.add_lane("salt pan", pan)
	s.add_lane("wind berm", berm_road)

	s.add_props(MapSpec.ROCKS, 10, 300, Rect2(40.0, -330.0, 480.0, 660.0), Vector2(2.0, 4.0))
	s.add_mesa_rocks(3, Vector2(2.0, 3.5))
	s.add_wind(270.0, 35.0, Vector2(3.0, 9.0), 15.0)
	return s


## Pale salt in the low pan, lilac crust and slate rock under a rose sky.
static func palette_for_map() -> Palette:
	var made := Palette.paperback()
	made.title = "Saltwake Flats"
	made.grass = Color("#ebe2ce")
	made.grass_dark = Color("#d8cad6")
	made.dirt = Color("#aa91a8")
	made.rock = Color("#627892")
	made.rock_alt = Color("#8296ab")
	made.low_height = -9.5
	made.low = Color("#d4e6e6")
	made.patch_colour = Color("#b3c9cd")
	made.patch_amount = 0.045
	made.variation_colour = Color("#e6efeb")
	made.variation = 0.24
	made.strata = 0.0
	made.horizon = Color("#e6b391")
	made.sky_middle = Color("#be819e")
	made.zenith = Color("#494377")
	made.fog_colour = Color("#c7b2bf")
	made.ambient = Color(0.66, 0.57, 0.76)
	return made


## Where the cut runs, its middle in z for a spot along x, bending towards
## the base as it climbs.
static func cut_z(x: float) -> float:
	return -175.0 + 8.0 * cos(x / 70.0) + 75.0 * smoothstep(250.0, 430.0, absf(x))


## The cut's floor along x: low in the middle and rising evenly to just
## under the terrace, no steeper than about 1 in 7.
static func cut_floor(x: float) -> float:
	return PAN - 12.0 + (TERRACE + 15.0) * smoothstep(40.0, 430.0, absf(x))


## Where the berm runs, its middle in z for a spot along x.
static func berm_z(x: float) -> float:
	return 168.0 + 12.0 * cos(x / 95.0)


## The berm's top along x: humps every 140 m or so to take off from, rising
## to the terrace at the ends.
static func berm_top(x: float) -> float:
	var ax := absf(x)
	return PAN + 13.0 + 3.5 * cos(ax / 22.0) + 15.0 * smoothstep(200.0, 380.0, ax)


## Windbreak walls between the open pan and the lanes, and tall slate
## markers by the cut and the berm.
func _dress(parent: Node3D) -> void:
	for side: float in [-1.0, 1.0]:
		for x: float in [75.0, 170.0]:
			cover_box(parent, Vector2(side * x, -52.0), Vector3(3.6, 3.1, 15.0), Color("#879da6"), side * 0.32)
			cover_box(parent, Vector2(side * (x + 13.0), 40.0), Vector3(4.0, 3.9, 14.0), Color("#a596af"), side * -0.24)
		cover_box(parent, Vector2(side * 225.0, -120.0), Vector3(6.0, 8.4, 5.3), Color("#748e9f"), side * 0.22)
		cover_box(parent, Vector2(side * 130.0, 120.0), Vector3(6.0, 8.4, 5.3), Color("#748e9f"), side * -0.3)
