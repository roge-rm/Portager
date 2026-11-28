class_name BeaconWreck
extends MapBuilder

## Beacon Wreck, a large desert map: a wrecked ship lying in the furrow it
## ploughed across a dune sea, between two bases on a high plateau at
## x = ±470 m, built from a MapSpec:
##   - The furrow, a broad flat wash down the middle with the wreck's cargo
##     bays along it, the spine broken by the collapsed drive. Its end below
##     each base is a steep scarp up to the plateau, the hard way home.
##   - The south dunes, a smooth valley between the dunes falling evenly from
##     each plateau to the furrow: the long downhill haul and the tow lane.
##   - The north dunes, rolling open sand.
## The wind blows across the dunes from the north. Each team has a Cairn
## Dray and a forward Sled in the furrow below its scarp. The map is mirrored
## in x.

const CELLS := 320
const CELL := 4.0
const BASE_X := 470.0
const BASE_GROUND := 44.0
const MAP_SEED := 267
const PLAY_X := 580.0
const PLAY_Z := 340.0
const WALL := 625.0
const ROUTES_FILE := "res://maps/beacon_wreck.routes"
## Where along x the scarp below each plateau rises.
const SCARP := Vector2(330.0, 390.0)
## The relay point in the furrow below the scarp.
const RELAY_X := 300.0
const FRAME := Color("3b464f")
const HULL := Color("aab3ac")
const BELT := Color("657a7c")
const MARK := Color("d8ad72")
const SIGNAL := Color("ffe3ae")
const CORE_Z := -6.0
const CORE_HALF := Vector2(12.0, 34.0)


## with_graph false leaves out the route graph, for a backdrop with no bots.
func _init(colours: Palette = null, with_graph := true) -> void:
	super(BeaconWreck.make_spec(), colours, with_graph)


static func make_spec() -> MapSpec:
	var s := MapSpec.new()
	s.key = "beacon_wreck"
	s.title = "Beacon Wreck"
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
	s.broad_amount = 2.5
	s.detail_amount = 0.6
	s.palette = palette_for_map()
	s.routes_file = ROUTES_FILE
	s.prop_range = 520.0

	# Dunes folded across the map and the plateau lifted at each end, its
	# front the scarp.
	s.add_ridges(3.0, 9.0, 40.0, Vector2(120.0, 380.0), 0.5, BASE_GROUND - 4.0, SCARP)
	var furrow := MapSpec.curve(func(_x: float) -> float: return 0.0, -40.0, 280.0, 20.0)
	s.add_channel(furrow, MapSpec.along_path(furrow, BeaconWreck.furrow_floor), 30.0, 70.0, 0.4, 30.0)
	var valley := MapSpec.curve(BeaconWreck.south_z, -40.0, 460.0, 20.0)
	s.add_channel(valley, MapSpec.along_path(valley, BeaconWreck.valley_floor), 12.0, 34.0, 0.4, 22.0)

	s.add_base_site(RouteGraph.DEFENCE, 30.0, 24.0)
	s.add_base_site(RouteGraph.DEFENCE, 30.0, -24.0)
	s.add_base_site(RouteGraph.VEHICLE_PAD, -60.0, 0.0)
	for team in 2:
		for spot in [Vector2(-20.0, 30.0), Vector2(-20.0, -30.0), Vector2(34.0, 0.0)]:
			s.add_site(RouteGraph.DEPLOY, team, s.base_place(team, spot.x, spot.y))
	# The relay in the furrow at the foot of the scarp, where the forward Sled
	# waits.
	s.relays.assign([Vector2(-RELAY_X, 0.0), Vector2(RELAY_X, 0.0)])
	for spot in [Vector2(RELAY_X - 20.0, -40.0), Vector2(SCARP.y + 20.0, -60.0), Vector2(200.0, -150.0)]:
		s.add_mirrored_site(RouteGraph.HIGH_GROUND, spot)
	s.add_mirrored_site(RouteGraph.SNIPER, Vector2(SCARP.y + 10.0, 110.0))
	# Haul's pod on the north edge of the furrow, a drop behind each base, and
	# the hold points in the north dunes, beside the wreck and in the south
	# valley.
	s.add_site(RouteGraph.POD, -1, Vector2(0.0, -80.0))
	s.add_base_site(RouteGraph.DROP, -30.0, -40.0)
	for z in [north_z(0.0), 60.0, south_z(0.0)]:
		s.add_site(RouteGraph.HOLD, -1, Vector2(0.0, z))

	var north := PackedVector2Array()
	var south := PackedVector2Array()
	for x in [-430.0, -390.0, -320.0, -220.0, -110.0, 0.0, 110.0, 220.0, 320.0, 390.0, 430.0]:
		north.append(Vector2(x, north_z(x)))
		south.append(Vector2(x, south_z(x)))
	# The cargo spine is broken in the middle, so the way along the furrow
	# steps out round the drive.
	var bays := PackedVector2Array()
	for x in [-430.0, -380.0, -320.0, -250.0, -170.0, -110.0, -70.0]:
		bays.append(Vector2(x, 0.0))
	bays.append(Vector2(0.0, 60.0))
	for x in [70.0, 110.0, 170.0, 250.0, 320.0, 380.0, 430.0]:
		bays.append(Vector2(x, 0.0))
	s.add_lane("north dunes", north)
	s.add_lane("cargo bays", bays)
	s.add_lane("south dunes", south)

	s.add_props(MapSpec.ROCKS, 12, 300, Rect2(60.0, -320.0, 500.0, 640.0), Vector2(2.0, 4.0))
	s.add_wind(90.0, 30.0, Vector2(3.0, 10.0), 14.0)
	return s


static func palette_for_map() -> Palette:
	var made := Palette.desert()
	made.title = "Beacon Wreck"
	made.zenith = Color("333954")
	made.horizon = Color("e3bb9a")
	made.sky_middle = Color("918196")
	made.far_range = Color("978288")
	made.near_range = Color("776773")
	made.near_range_height = 0.1
	made.fog_colour = Color("c9a5a5")
	made.fog_density = 0.0018
	made.sun_direction = Vector3(-0.45, 0.62, 0.64)
	made.sun_colour = Color("ffe1b7")
	made.ambient = Color("a6a2c4")
	made.ambient_energy = 0.57
	made.shade_dark = 0.34
	made.shade_colour = Color(0.34, 0.26, 0.48, 0.55)
	made.grass = Color("d0a385")
	made.grass_dark = Color("bb8879")
	made.dirt = Color("aa7770")
	made.rock = Color("775565")
	made.rock_alt = Color("906f77")
	made.low = Color("d6b399")
	made.low_height = 12.0
	made.high = Color("d9b498")
	made.high_height = 38.0
	made.variation_colour = Color("e9a6ae")
	made.variation = 0.22
	made.variation_size = 47.0
	made.strata = 3.5
	made.patch_colour = Color("ba8d7e")
	made.patch_amount = 0.07
	made.patch_size = 18.0
	made.hatching = false
	made.structure = Color("c1bfb8")
	made.tech_glow = Color("f0cf9a")
	return made


## The furrow's floor along x, rising a little towards each end.
static func furrow_floor(x: float) -> float:
	return 6.0 + 10.0 * smoothstep(60.0, 320.0, absf(x))


## Where the north dunes' way runs, in z for a spot along x, bending in to
## the base at each end.
static func north_z(x: float) -> float:
	return -175.0 + 110.0 * smoothstep(340.0, 440.0, absf(x))


## Where the south valley runs, in z for a spot along x.
static func south_z(x: float) -> float:
	return 170.0 - 110.0 * smoothstep(340.0, 440.0, absf(x))


## The south valley's floor along x: low by the furrow and rising evenly to
## the plateau at no more than about 1 in 7.
static func valley_floor(x: float) -> float:
	return 8.0 + (BASE_GROUND - 8.0) * smoothstep(40.0, 430.0, absf(x))


## The wreck in the furrow: four torn cargo bays along the spine with a
## beacon on the roof of each inner pair, the collapsed drive between them,
## and plating scattered round it.
func _dress(parent: Node3D) -> void:
	var finishes := []
	var lights := []
	var floor_y := ground_height(0.0, 0.0)
	for side: float in [-1.0, 1.0]:
		for bank: float in [-1.0, 1.0]:
			_cargo_bay(parent, side, bank, floor_y, finishes, lights)
			# Scattered plating sits between the wreck and the dune runs.
			cover_box(parent, Vector2(side * 31.0, bank * 41.0), Vector3(9.0, 3.8, 4.1), BELT, side * bank * 0.4)
			cover_box(parent, Vector2(side * 146.0, bank * 54.0), Vector3(14.0, 5.2, 5.5), HULL, -side * bank * 0.44)
		_beacon(parent, side, floor_y, finishes, lights)
	_drive_wreck(parent, floor_y, finishes, lights)
	# The collapsed drive closes the spine between the two sets of bays.
	for z: float in [-34.0, -20.0, -6.0, 8.0, 22.0]:
		obstacles.append(Vector3(0.0, z, CORE_HALF.x))
	_add_details(parent, finishes, Cel.material(Color.WHITE, 0.0, false, true))
	_add_details(parent, lights, Cel.glow(SIGNAL))


func _drive_wreck(parent: Node3D, floor_y: float, finishes: Array, lights: Array) -> void:
	var centre := Vector3(0.0, floor_y + 5.0, CORE_Z)
	_box(parent, Vector3(22.0, 14.0, 65.0), Transform3D(Basis.IDENTITY, centre), Cel.material(FRAME))
	var shell := centre + Vector3.UP * 7.55
	_detail(finishes, Vector3(19.0, 1.1, 59.0), Transform3D(Basis.IDENTITY, shell), HULL)
	for z: float in [-19.0, 0.0, 19.0]:
		var rib := shell + Vector3(0, 0.8, z)
		_detail(finishes, Vector3(20.0, 0.7, 3.2), Transform3D(Basis.IDENTITY, rib), BELT)
		_detail(lights, Vector3(13.0, 0.12, 0.42), Transform3D(Basis.IDENTITY, rib + Vector3.UP * 0.39), Color.WHITE)
	for side: float in [-1.0, 1.0]:
		var edge := centre + Vector3(side * 10.85, 1.0, 0)
		_detail(finishes, Vector3(0.3, 4.4, 59.0), Transform3D(Basis.IDENTITY, edge), BELT)
		_detail(finishes, Vector3(0.4, 0.65, 32.0), Transform3D(Basis.IDENTITY, edge + Vector3.UP * 1.5), MARK)


func _cargo_bay(parent: Node3D, side: float, bank: float, floor_y: float, finishes: Array, lights: Array) -> void:
	var tilt := Basis(Vector3.RIGHT, bank * 0.22)
	for bay: float in [43.0, 105.0]:
		var wall_z := bank * 22.5
		cover_box(parent, Vector2(side * bay, wall_z), Vector3(36.0, 12.5, 1.45), FRAME)
		var roof := Transform3D(tilt, Vector3(side * bay, floor_y + 14.45, bank * 11.9))
		_box(parent, Vector3(39.0, 0.92, 24.0), roof, Cel.material(HULL))
		# The gap between bays opens from the cargo spine to the dunes.
		var sill := Vector3(side * bay, floor_y + 4.2, wall_z)
		_detail(finishes, Vector3(32.0, 2.1, 1.6), Transform3D(Basis.IDENTITY, sill), BELT)
		_detail(lights, Vector3(14.0, 0.13, 1.62), Transform3D(Basis.IDENTITY, sill + Vector3.UP * 1.12), Color.WHITE)
		for rail: float in [-1.0, 1.0]:
			_detail(finishes, Vector3(0.9, 0.47, 24.4), roof.translated_local(Vector3(side * rail * 16.8, 0.61, 0)), FRAME)
		for stripe: float in [0.0, 3.4]:
			var mark := roof.translated_local(Vector3(side * (8.0 + stripe), 0.49, bank * 2.0))
			_detail(finishes, Vector3(1.25, 0.04, 13.0), mark, MARK)
		var lane_mark := Vector3(side * bay, floor_y + 0.025, bank * 5.7)
		_detail(finishes, Vector3(17.0, 0.025, 0.22), Transform3D(Basis.IDENTITY, lane_mark), MARK)
		cover_box(parent, Vector2(side * (bay + 6.2), bank * 13.3), Vector3(9.3, 3.1, 5.0), BELT, side * bank * 0.15)
	# A bent bulkhead marks the end of each torn hull.
	var end := Vector3(side * 26.0, floor_y + 8.55, bank * 20.4)
	var lean := Basis(Vector3.FORWARD, side * 0.29)
	_box(parent, Vector3(3.0, 17.5, 3.0), Transform3D(lean, end), Cel.material(BELT))
	obstacles.append(Vector3(end.x, end.z, 4.6))


func _beacon(parent: Node3D, side: float, floor_y: float, finishes: Array, lights: Array) -> void:
	var roof := Vector3(side * 45.0, floor_y + 14.7, 5.2)
	var aim := Basis(Vector3.FORWARD, side * 0.2)
	_box(parent, Vector3(2.2, 14.0, 2.2), Transform3D(aim, roof + Vector3.UP * 7.2), Cel.material(FRAME))
	var head := roof + Vector3(side * 1.7, 14.2, 0)
	_detail(finishes, Vector3(4.0, 2.3, 4.0), Transform3D(aim, head), HULL)
	_detail(lights, Vector3(4.1, 0.72, 4.1), Transform3D(aim, head + Vector3.UP * 0.37), Color.WHITE)
	_detail(finishes, Vector3(0.65, 4.0, 0.65), Transform3D(aim, head + Vector3.UP * 2.9), BELT)


static func _detail(parts: Array, size: Vector3, placement: Transform3D, colour: Color) -> void:
	parts.append([Cel.box(size), placement, Color(colour, 0.0)])


static func _add_details(parent: Node3D, parts: Array, material: Material) -> void:
	var view := MeshInstance3D.new()
	view.mesh = Cel.merged(parts)
	view.material_override = material
	parent.add_child(view)


