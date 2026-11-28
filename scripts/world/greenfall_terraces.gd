class_name GreenfallTerraces
extends MapBuilder

## Greenfall Terraces, a medium map: two bases on the top terrace at
## x = ±400 m above green terraces stepping down to a low valley, built from
## a MapSpec:
##   - Two terrace steps across the map below each base, cliffs you jet up,
##     the hard way home, and a fast ski down.
##   - The spillway, a smooth channel switching from bank to bank as it
##     falls evenly through the steps from each base to the valley: the long
##     downhill haul and the tow lane, with a sluice beam over each bend.
##   - The north and south banks, high ridges along each side of the valley
##     rising to the top terrace.
## Rain squalls blow through now and then. The map is mirrored in x.

const CELLS := 288
const CELL := 4.0
const BASE_X := 400.0
const BASE_GROUND := 48.0
const MAP_SEED := 162
const PLAY_X := 500.0
const PLAY_Z := 300.0
const WALL := 550.0
const ROUTES_FILE := "res://maps/greenfall_terraces.routes"
## The terrace steps below each base: where along x each cliff stands and
## how high it is.
const STEPS: Array[Vector2] = [Vector2(170.0, 14.0), Vector2(275.0, 22.0)]
## The spillway's bends: how far it swings either way in z and how far
## apart its bends are along x.
const SWEEP := 70.0
const TURN_X := 130.0
## The relay point on the spillway between the steps.
const RELAY_X := 200.0
const CONCRETE := Color("9eaba1")
const STEEL := Color("566b61")
const CAP := Color("c1c6ab")
const WARNING := Color("e5b673")


## with_graph false leaves out the route graph, for a backdrop with no bots.
func _init(colours: Palette = null, with_graph := true) -> void:
	super(GreenfallTerraces.make_spec(), colours, with_graph)


static func make_spec() -> MapSpec:
	var s := MapSpec.new()
	s.key = "greenfall_terraces"
	s.title = "Greenfall Terraces"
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
	s.spawn_side = 88.0
	s.spawn_back = 14.0
	s.deck_depth = 5.0
	s.broad_amount = 2.0
	s.detail_amount = 0.6
	s.palette = palette_for_map()
	s.routes_file = ROUTES_FILE

	# Low rolls over the terraces and a gentle rise towards each base.
	s.add_ridges(3.0, 2.5, 10.0, Vector2(150.0, 350.0), 0.6, 10.0, Vector2(60.0, 400.0))
	for step in STEPS:
		s.add_cliff(Vector2(step.x, -1000.0), Vector2(step.x, 1000.0), step.y, 22.0 + step.y * 0.2)
	for side: float in [-1.0, 1.0]:
		var bank := MapSpec.curve(func(x: float) -> float: return side * GreenfallTerraces.bank_z(x), -40.0, 440.0, 20.0)
		s.add_crest(bank, MapSpec.along_path(bank, GreenfallTerraces.bank_top), 10.0, 46.0, 1.0)
	var spill := MapSpec.curve(GreenfallTerraces.spillway_z, -40.0, 440.0, 10.0)
	s.add_channel(spill, MapSpec.along_path(spill, GreenfallTerraces.spillway_floor), 12.0, 32.0, 0.3, 20.0)

	s.add_base_site(RouteGraph.DEFENCE, 30.0, 24.0)
	s.add_base_site(RouteGraph.DEFENCE, 30.0, -24.0)
	s.add_base_site(RouteGraph.VEHICLE_PAD, -60.0, 0.0)
	for team in 2:
		for spot in [Vector2(-20.0, 30.0), Vector2(-20.0, -30.0), Vector2(34.0, 0.0)]:
			s.add_site(RouteGraph.DEPLOY, team, s.base_place(team, spot.x, spot.y))
	# The relay on the spillway between the steps, where a runner coming up
	# hands over for the climb or a Sled tows it on up the spillway.
	s.relays.assign([Vector2(-RELAY_X, spillway_z(RELAY_X)), Vector2(RELAY_X, spillway_z(RELAY_X))])
	for spot in [Vector2(RELAY_X, spillway_z(RELAY_X)), Vector2(STEPS[1].x + 25.0, -90.0), Vector2(STEPS[0].x + 25.0, 120.0)]:
		s.add_mirrored_site(RouteGraph.HIGH_GROUND, spot)
	s.add_mirrored_site(RouteGraph.SNIPER, Vector2(300.0, -bank_z(300.0)))
	# Haul's pod in the valley, a drop behind each base, and the hold points
	# on the north bank, the valley floor and the spillway's middle bend.
	s.add_site(RouteGraph.POD, -1, Vector2(0.0, -95.0))
	s.add_base_site(RouteGraph.DROP, -30.0, -40.0)
	for z in [-bank_z(0.0), -25.0, spillway_z(0.0)]:
		s.add_site(RouteGraph.HOLD, -1, Vector2(0.0, z))

	var north := PackedVector2Array([Vector2(-360.0, -60.0)])
	var south := PackedVector2Array([Vector2(-360.0, 60.0)])
	for x in [-320.0, -220.0, -110.0, 0.0, 110.0, 220.0, 320.0]:
		north.append(Vector2(x, -bank_z(x)))
		south.append(Vector2(x, bank_z(x)))
	north.append(Vector2(360.0, -60.0))
	south.append(Vector2(360.0, 60.0))
	var switchbacks := MapSpec.curve(GreenfallTerraces.spillway_z, -360.0, 360.0, 20.0)
	s.add_lane("north bank", north)
	s.add_lane("switchbacks", switchbacks)
	s.add_lane("south bank", south)

	s.add_props(MapSpec.ROCKS, 10, 300, Rect2(40.0, -260.0, 420.0, 520.0), Vector2(2.0, 4.0))
	s.add_storm(1200.0, 220.0, 360.0, 60.0, 20.0, Color("9fb3a9"))
	return s


static func palette_for_map() -> Palette:
	var made := Palette.meadow()
	made.title = "Greenfall Terraces"
	made.zenith = Color("55767c")
	made.horizon = Color("d6e3d3")
	made.sky_middle = Color("9bb6ad")
	made.cloud_amount = 0.73
	made.cloud_colour = Color("e3e7de")
	made.cloud_shade = Color("9caeab")
	made.far_range = Color("8fa7a5")
	made.near_range = Color("6b8981")
	made.fog_colour = Color("b8cdc7")
	made.fog_density = 0.0022
	made.sun_colour = Color("f4f4d8")
	made.ambient = Color("a2b9b5")
	made.ambient_energy = 0.54
	made.grass = Color("75944d")
	made.grass_dark = Color("42684c")
	made.dirt = Color("647354")
	made.low = Color("a3a992")
	made.low_height = 8.0
	made.high = Color("8ea15c")
	made.high_height = 36.0
	made.rock = Color("4b5b52")
	made.rock_alt = Color("65776b")
	made.strata = 2.8
	made.patch_colour = Color("9da978")
	made.patch_amount = 0.095
	made.patch_alt_amount = 0.0
	made.variation = 0.21
	made.variation_size = 23.0
	made.structure = Color("c4cdc0")
	return made


## Where the spillway runs, in z for a spot along x: bending from bank to
## bank, straightening out below each base.
static func spillway_z(x: float) -> float:
	return SWEEP * cos(PI * x / TURN_X) * (1.0 - smoothstep(200.0, 300.0, absf(x)))


## The spillway's floor along x: low in the valley and rising evenly to the
## top terrace, no steeper than about 1 in 6.
static func spillway_floor(x: float) -> float:
	return 4.0 + (BASE_GROUND - 2.0) * smoothstep(30.0, 385.0, absf(x))


## Where the south bank runs, in z for a spot along x; the north bank is its
## mirror.
static func bank_z(x: float) -> float:
	return 185.0 + 10.0 * cos(x / 70.0)


## The banks' tops along x, well above the valley and rising to the top
## terrace.
static func bank_top(x: float) -> float:
	return 16.0 + (BASE_GROUND - 18.0) * smoothstep(60.0, 380.0, absf(x))


## A sluice beam over each bend of the spillway, and concrete and steel
## pieces along the terrace edges for cover.
func _dress(parent: Node3D) -> void:
	_sluice(parent, Vector2(0.0, spillway_z(0.0)))
	for side: float in [-1.0, 1.0]:
		_sluice(parent, Vector2(side * TURN_X, spillway_z(TURN_X)))
		for bank: float in [-1.0, 1.0]:
			cover_box(parent, Vector2(side * (STEPS[0].x + 28.0), bank * 110.0), Vector3(10.0, 6.2, 6.0), CONCRETE, bank * side * 0.28)
			cover_box(parent, Vector2(side * (STEPS[1].x + 26.0), bank * 130.0), Vector3(9.0, 4.0, 5.0), CONCRETE, -bank * side * 0.22)
			cover_box(parent, Vector2(side * (STEPS[0].x - 30.0), bank * 95.0), Vector3(8.4, 2.8, 3.7), STEEL, bank * side * 0.34)


## A sluice beam across the spillway with a pier on each bank, high enough
## for a tow to pass under, and steel gates on the side away from the
## middle. The one on the middle has none, so the map stays mirrored.
func _sluice(parent: Node3D, at: Vector2) -> void:
	var bed := ground_height(at.x, at.y)
	var out := signf(at.x)
	for bank: float in [-1.0, 1.0]:
		cover_box(parent, Vector2(at.x, at.y + bank * 18.0), Vector3(5.0, 13.0, 3.4), CONCRETE)
		if out != 0.0:
			cover_box(parent, Vector2(at.x + out * 6.2, at.y + bank * 21.5), Vector3(8.4, 2.8, 3.7), STEEL, out * bank * 0.34)
	_box(parent, Vector3(5.4, 2.4, 38.0), Transform3D(Basis.IDENTITY, Vector3(at.x, bed + 10.15, at.y)), Cel.material(CONCRETE))
	_box(parent, Vector3(3.8, 0.6, 40.0), Transform3D(Basis.IDENTITY, Vector3(at.x, bed + 11.58, at.y)), Cel.material(CAP))
	for face: float in [-1.0, 1.0]:
		var warning := MeshInstance3D.new()
		warning.mesh = Cel.box(Vector3(0.18, 0.30, 8.0))
		warning.material_override = Cel.glow(WARNING)
		warning.position = Vector3(at.x + face * 2.77, bed + 10.15, at.y)
		parent.add_child(warning)
