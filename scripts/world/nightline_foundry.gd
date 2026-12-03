class_name NightlineFoundry
extends MapBuilder

## Nightline Foundry, a medium map at night: a low casting yard between two
## bases on slag terraces at x = ±340 m, built from a MapSpec:
##   - The yard, flat and low, with the furnaces splitting its middle round a
##     cross aisle and open casting bays either side. Its front below each
##     base is a steep slag bank, the hard way home.
##   - The north service road, a graded haul road falling evenly from each
##     terrace to the yard: the long downhill haul and the tow lane.
##   - The south service road along a raised slag bank, high and quick.
## Each flag stands under a covered loading bay, with the reactor in a shed
## off to one side. The map is mirrored in x.

const CELLS := 272
const CELL := 4.0
const BASE_X := 340.0
const BASE_GROUND := 36.0
const MAP_SEED := 54
const PLAY_X := 440.0
const PLAY_Z := 260.0
const WALL := 490.0
const ROUTES_FILE := "res://maps/nightline_foundry.routes"
## Where along x the slag bank below each terrace rises.
const BANK := Vector2(225.0, 285.0)
## The relay point at the foot of the bank, along the yard.
const RELAY_X := 215.0
## The reinforcements' rows, along and to the side of each base.
const FLANK := Vector2(0.0, 86.0)
const FRAME := Color("44445a")
const CLADDING := Color("756a81")
const CASTING := Color("5a374c")
const SAFETY := Color("edaa61")
const LAMP := Color("ffbd79")


## with_graph false leaves out the route graph, for a backdrop with no bots.
func _init(colours: Palette = null, with_graph := true) -> void:
	super(NightlineFoundry.make_spec(), colours, with_graph)


static func make_spec() -> MapSpec:
	var s := MapSpec.new()
	s.key = "nightline_foundry"
	s.title = "Nightline Foundry"
	s.seed = MAP_SEED
	s.cells = CELLS
	s.cell = CELL
	s.play_half = Vector2(PLAY_X, PLAY_Z)
	s.wall = WALL
	s.edge_height = 70.0
	s.base_x = BASE_X
	s.base_ground = BASE_GROUND
	s.base_flat = 45.0
	s.base_blend = 100.0
	s.spawn_side = 77.0
	s.spawn_back = 14.0
	s.deck_depth = 5.0
	s.broad_amount = 1.2
	s.detail_amount = 0.4
	s.palette = palette_for_map()
	s.routes_file = ROUTES_FILE
	# The furnaces and bays are landmarks, seen from across the yard.
	s.prop_range = 520.0

	# A nearly flat yard and the terraces lifted at each end, their fronts the
	# slag bank.
	s.add_ridges(2.0, 1.2, 6.0, Vector2(150.0, 300.0), 0.5, BASE_GROUND, BANK)
	var road := MapSpec.curve(NightlineFoundry.road_z, -40.0, 440.0, 20.0)
	s.add_channel(road, MapSpec.along_path(road, NightlineFoundry.road_floor), 12.0, 30.0, 0.3, 22.0)
	var bank := MapSpec.curve(NightlineFoundry.bank_z, -40.0, 440.0, 20.0)
	s.add_crest(bank, MapSpec.along_path(bank, NightlineFoundry.bank_top), 8.0, 40.0, 0.4)

	s.add_base_site(RouteGraph.DEFENCE, 30.0, 24.0)
	s.add_base_site(RouteGraph.DEFENCE, 30.0, -24.0)
	s.add_base_site(RouteGraph.VEHICLE_PAD, -60.0, 0.0)
	for team in 2:
		for spot in [Vector2(-20.0, 30.0), Vector2(-20.0, -30.0), Vector2(34.0, 0.0)]:
			s.add_site(RouteGraph.DEPLOY, team, s.base_place(team, spot.x, spot.y))
	# The relay at the foot of the bank, where a runner coming across the yard
	# hands over for the climb.
	s.relays.assign([Vector2(-RELAY_X, 0.0), Vector2(RELAY_X, 0.0)])
	for spot in [Vector2(RELAY_X, 0.0), Vector2(150.0, -75.0), Vector2(160.0, 100.0)]:
		s.add_mirrored_site(RouteGraph.HIGH_GROUND, spot)
	s.add_mirrored_site(RouteGraph.SNIPER, Vector2(260.0, bank_z(260.0)))
	# Haul's pod on the south side of the yard, a drop out from each base,
	# and the hold points on the north road, in the cross aisle (B, with the
	# midfield ammo) and on the slag bank.
	s.add_site(RouteGraph.POD, -1, Vector2(0.0, 92.0))
	# Further out the drop sits among the sheds and fails the map checks.
	s.drop_share = 0.42
	s.add_drop_sites(40.0)
	for z in [road_z(0.0), 0.0, bank_z(0.0)]:
		s.add_site(RouteGraph.HOLD, -1, Vector2(0.0, z))

	var north := PackedVector2Array()
	for x in [-310.0, -270.0, -200.0, -120.0, -40.0, 40.0, 120.0, 200.0, 270.0, 310.0]:
		north.append(Vector2(x, road_z(x)))
	var yard := PackedVector2Array()
	for x in [-300.0, -250.0, -190.0, -110.0, -60.0, 0.0, 60.0, 110.0, 190.0, 250.0, 300.0]:
		yard.append(Vector2(x, 0.0))
	var south := PackedVector2Array([Vector2(-305.0, 60.0)])
	for x in [-260.0, -170.0, -60.0, 60.0, 170.0, 260.0]:
		south.append(Vector2(x, bank_z(x)))
	south.append(Vector2(305.0, 60.0))
	s.add_lane("north service road", north)
	s.add_lane("casting yard", yard)
	s.add_lane("south service road", south)

	s.add_props(MapSpec.ROCKS, 8, 300, Rect2(70.0, -230.0, 360.0, 460.0), Vector2(1.6, 3.2))
	return s


static func palette_for_map() -> Palette:
	var made := Palette.neon_frontier()
	made.title = "Nightline Foundry"
	made.zenith = Color("201634")
	made.horizon = Color("db8097")
	made.sky_middle = Color("793a68")
	made.fog_colour = Color("865471")
	made.fog_density = 0.0039
	made.sun_colour = Color("ffd4ae")
	made.ambient = Color("a49bd0")
	made.ambient_energy = 0.65
	made.hatching = false
	made.line_brush = 0.0
	made.line_width = 1.12
	made.figure_line_scale = 0.82
	made.grass = Color("80747f")
	made.grass_dark = Color("766979")
	made.patch_colour = Color("736278")
	made.patch_amount = 0.09
	made.patch_size = 15.0
	made.dirt = Color("6c5365")
	made.rock = Color("624963")
	made.strata = 0.0
	made.structure = Color("9e929f")
	made.tech_glow = Color("f9a664")
	return made


## Where the north road runs, in z for a spot along x, bending in to the
## base as it climbs.
static func road_z(x: float) -> float:
	return -150.0 + 95.0 * smoothstep(250.0, 335.0, absf(x))


## The north road's floor along x: the yard in the middle, rising evenly to
## the terrace at no more than about 1 in 6.
static func road_floor(x: float) -> float:
	return 36.0 * smoothstep(40.0, 330.0, absf(x))


## Where the slag bank along the south road runs, in z for a spot along x.
static func bank_z(x: float) -> float:
	return 150.0 + 8.0 * cos(x / 80.0)


## The slag bank's top along x, a few metres over the yard and rising to the
## terrace.
static func bank_top(x: float) -> float:
	return 7.0 + 29.0 * smoothstep(60.0, 320.0, absf(x))


func ctf_respawn_points(team: int, count: int) -> Array[Transform3D]:
	return flank_spawns(team, count, FLANK.x, FLANK.y)


func stand_top(team: int) -> Vector3:
	return base_place(team, -1.0, 0.0, deck_height() + STAND_HEIGHT)


func generator_offset() -> Vector2:
	return Vector2(-19, -48)


func turret_points(team: int) -> Array[Vector3]:
	var guard := base_place(team, -6, -43, 0)
	guard.y = surface_at(guard.x, guard.z)
	var front_post := base_place(team, 28, 19, 0)
	front_post.y = surface_at(front_post.x, front_post.z)
	return [front_post, guard]


func _build_service_bays(base: Node3D, team: int, structure: Material, trim: Material) -> void:
	var deck := deck_height()
	var frame := Cel.material(FRAME)
	var cladding := Cel.material(CLADDING)
	var stripe := Cel.material(SAFETY)
	var glow := Cel.glow(LAMP)
	# Three loading aisles cross the covered stand.
	for along: float in [-8.0, 8.0]:
		base_piece(base, team, Vector3(along, deck + 7.15, 0), Vector3(2.4, 1.0, 29.0), frame)
		for side: float in [-1.0, 1.0]:
			base_piece(base, team, Vector3(along, deck + 3.4, side * 12.8), Vector3(1.6, 6.8, 1.9), trim, true)
			base_piece(base, team, Vector3(along, deck + 1.55, side * 12.8), Vector3(1.66, 0.22, 1.96), stripe)
		base_piece(base, team, Vector3(along, deck + 6.60, 0), Vector3(0.24, 0.11, 23.0), glow)
	base_piece(base, team, Vector3(0, deck + 7.8, 0), Vector3(18.5, 0.6, 28.5), cladding)
	for side: float in [-1.0, 1.0]:
		base_piece(base, team, Vector3(0, deck + 7.4, side * 14.1), Vector3(18.6, 0.22, 0.2), stripe)
	for side: float in [-1.0, 1.0]:
		# Crates beside the stand, clear of the deck's back corners.
		base_piece(base, team, Vector3(12.0, deck + 1.25, side * 7.0), Vector3(1.7, 2.5, 4.5), structure, true)
		# The yard can't fire straight down the side exit.
		base_piece(base, team, Vector3(9.0, base_ground + 1.85, side * 25.0), Vector3(2.0, 3.7, 16.0), frame, true)
		base_piece(base, team, Vector3(9.0, base_ground + 3.75, side * 25.0), Vector3(2.1, 0.12, 16.0), stripe)

	# The service road reaches the reactor without crossing the flag stand.
	var gen := generator_offset()
	base_piece(base, team, Vector3(gen.x, base_ground + 7.0, gen.y), Vector3(29.0, 0.85, 20.0), cladding)
	for side: float in [-1.0, 1.0]:
		var z := gen.y + side * 8.8
		base_piece(base, team, Vector3(gen.x, base_ground + 6.35, z), Vector3(29.5, 0.48, 1.4), frame)
		for end: float in [-1.0, 1.0]:
			var x := gen.x + end * 12.0
			base_piece(base, team, Vector3(x, base_ground + 3.15, z), Vector3(1.7, 6.3, 1.8), trim, true)
			base_piece(base, team, Vector3(x, base_ground + 1.55, z), Vector3(1.75, 0.22, 1.85), stripe)
		base_piece(base, team, Vector3(gen.x, base_ground + 6.55, z - side), Vector3(25.0, 0.12, 0.18), glow)
	base_piece(base, team, Vector3(gen.x, base_ground + 2.2, gen.y + 8.8), Vector3(13.0, 4.4, 1.1), frame, true)
	base_piece(base, team, Vector3(gen.x - 5, base_ground + 1.65, gen.y - 8.8), Vector3(7.0, 3.3, 1.1), structure, true)


func add_base_points(graph: RouteGraph) -> void:
	super(graph)
	for team in 2:
		# The side exits open under the roof and between its corner pillars.
		for side: float in [-1.0, 1.0]:
			for edge: float in [12.0, 19.0, 33.0]:
				var at := base_place(team, -1.0, side * edge, 0)
				var point := graph.add_point(Vector3(at.x, surface_at(at.x, at.z), at.z))
				graph.add_interest(RouteGraph.WAY_IN, team, point)
				if edge == 12.0:
					graph.add_interest(RouteGraph.FLAG_ENTRY, team, point)
				if edge == 19.0:
					graph.add_interest(RouteGraph.FLAG_EXIT, team, point)
		for along: float in [-37.0, -4.0, 10.0]:
			var at := base_place(team, along, generator_offset().y, 0)
			graph.add_interest(RouteGraph.WAY_IN, team, graph.add_point(Vector3(at.x, surface_at(at.x, at.z), at.z)))


## The furnaces and casting bays in the yard, castings for cover, stacks
## on the terraces, and markings and lamps along the north road.
func _dress(parent: Node3D) -> void:
	var finishes := []
	var lights := []
	for side: float in [-1.0, 1.0]:
		_furnace(parent, side, finishes, lights)
		for lane: float in [-1.0, 1.0]:
			_casting_bay(parent, Vector2(side * 60.0, lane * 27.0), finishes, lights)
			_casting_bay(parent, Vector2(side * 140.0, lane * 27.0), finishes, lights)
			_stack(parent, Vector2(side * 300.0, lane * 128.0), lights)
			# Low castings break sightlines without narrowing either road.
			cover_box(parent, Vector2(side * 110.0, lane * 37.0), Vector3(15.0, 3.0, 5.0), CASTING)
			cover_box(parent, Vector2(side * 13.0, lane * 48.0), Vector3(12.0, 2.3, 5.0), CLADDING)
			cover_box(parent, Vector2(side * 168.0, lane * 22.0), Vector3(12.0, 3.4, 5.0), CASTING, side * lane * 0.3)
		_road_markings(side, finishes, lights)
	_add_details(parent, finishes, Cel.material(Color.WHITE, 0.0, false, true))
	_add_details(parent, lights, Cel.glow(LAMP))


func _furnace(parent: Node3D, side: float, finishes: Array, lights: Array) -> void:
	var x := side * 28.0
	var floor := ground_height(x, 0.0)
	# Each furnace splits the approach, with a cross aisle between them.
	cover_box(parent, Vector2(x, 0.0), Vector3(9.0, 10.0, 38.0), FRAME)
	for z: float in [-12.0, 0.0, 12.0]:
		var face := Vector3(x + side * 4.52, floor + 3.8, z)
		_detail(finishes, Vector3(0.13, 4.8, 7.6), face, CASTING)
		_detail(lights, Vector3(0.12, 0.4, 5.5), face + Vector3(side * 0.13, 0.6, 0), Color.WHITE)


func _casting_bay(parent: Node3D, at: Vector2, finishes: Array, lights: Array) -> void:
	var floor := ground_height(at.x, at.y)
	var roof := floor + 9.8
	for x_side: float in [-1.0, 1.0]:
		for z_side: float in [-1.0, 1.0]:
			var corner := at + Vector2(x_side * 13.0, z_side * 9.0)
			cover_box(parent, corner, Vector3(1.5, 10.1, 1.5), FRAME)
			var mark := Vector3(corner.x, ground_height(corner.x, corner.y) + 1.7, corner.y)
			_detail(finishes, Vector3(1.54, 0.31, 1.54), mark, SAFETY)
		var cross := Vector3(at.x + x_side * 13.0, roof, at.y)
		_box(parent, Vector3(2.2, 0.87, 20.0), Transform3D(Basis.IDENTITY, cross), Cel.material(FRAME))
		_detail(lights, Vector3(0.14, 0.08, 14.0), cross - Vector3.UP * 0.46, Color.WHITE)
		var canopy := cross - Vector3.RIGHT * (x_side * 2.8) + Vector3.UP * 0.74
		_box(parent, Vector3(8.1, 0.66, 20.4), Transform3D(Basis.IDENTITY, canopy), Cel.material(CLADDING))
		_detail(finishes, Vector3(0.16, 0.25, 18.0),
			canopy + Vector3(x_side * 4.02, -0.06, 0), SAFETY)
	# High ducts along the bay, with gaps between them for pilots to see
	# the yard. Only the support feet are obstacles for bots on the ground.
	for side: float in [-1.0, 1.0]:
		var rail := Vector3(at.x, roof + 0.36, at.y + side * 8.8)
		_box(parent, Vector3(27.8, 0.77, 1.7), Transform3D(Basis.IDENTITY, rail), Cel.material(CLADDING))
		_detail(finishes, Vector3(23.0, 0.29, 0.035),
			rail + Vector3(0.0, 0.02, side * 0.86), SAFETY)
	var outside := signf(at.y)
	cover_box(parent, at + Vector2(0, outside * 9.0), Vector3(12.0, 4.0, 1.25), FRAME)
	cover_box(parent, at + Vector2(0, outside * 3.6), Vector3(8.0, 2.7, 3.0), CASTING)
	var service := Vector3(at.x, floor + 2.32, at.y + outside * 8.30)
	for offset: float in [-3.9, 0.0, 3.9]:
		_detail(finishes, Vector3(2.3, 1.32, 0.12), service + Vector3(offset, 0, 0), CLADDING)
		_detail(lights, Vector3(1.13, 0.09, 0.08), service + Vector3(offset, 0.5, -outside * 0.09), Color.WHITE)


## A tall stack with a lamp band near its top, seen from across the map.
func _stack(parent: Node3D, at: Vector2, lights: Array) -> void:
	var foot := ground_height(at.x, at.y) - 1.0
	var tall := 38.0
	_box(parent, Vector3(6.0, tall, 6.0), Transform3D(Basis.IDENTITY, Vector3(at.x, foot + tall * 0.5, at.y)), Cel.material(FRAME))
	_box(parent, Vector3(7.0, 1.2, 7.0), Transform3D(Basis.IDENTITY, Vector3(at.x, foot + tall - 0.6, at.y)), Cel.material(CLADDING))
	lights.append([Cel.box(Vector3(6.1, 0.5, 6.1)), Transform3D(Basis.IDENTITY, Vector3(at.x, foot + tall - 4.0, at.y)), Color.WHITE])
	obstacles.append(Vector3(at.x, at.y, 4.3))


## Safety marks across the north road and lamp posts beside it.
func _road_markings(side: float, parts: Array, lights: Array) -> void:
	for offset: float in [40.0, 90.0, 140.0, 190.0, 240.0, 290.0]:
		var x := side * offset
		var z := road_z(x)
		var a := ground_height(x - 2.0, z)
		var b := ground_height(x + 2.0, z)
		var tilt := Basis(Vector3.BACK, atan2(b - a, 4.0))
		parts.append([Cel.box(Vector3(0.3, 0.025, 7.0)),
			Transform3D(tilt, Vector3(x, ground_height(x, z) + 0.11, z)), Color(SAFETY, 0.0)])
		var post := Vector2(x, z - 15.0)
		var foot := ground_height(post.x, post.y)
		parts.append([Cel.box(Vector3(0.4, 7.0, 0.4)), Transform3D(Basis.IDENTITY, Vector3(post.x, foot + 3.5, post.y)), Color(FRAME, 0.0)])
		lights.append([Cel.box(Vector3(1.2, 0.3, 0.6)), Transform3D(Basis.IDENTITY, Vector3(post.x, foot + 7.1, post.y + 0.4)), Color.WHITE])


static func _detail(parts: Array, size: Vector3, at: Vector3, colour: Color) -> void:
	parts.append([Cel.box(size), Transform3D(Basis.IDENTITY, at), Color(colour, 0.0)])


static func _add_details(parent: Node3D, parts: Array, material: Material) -> void:
	var view := MeshInstance3D.new()
	view.mesh = Cel.merged(parts)
	view.material_override = material
	parent.add_child(view)


func midfield_supply() -> Vector2:
	return Vector2(0, 30)


func controlled_supply_site() -> int:
	return 1


## A base piece in along, height, side coordinates, kept out of the route
## graph when it obstructs.
func base_piece(parent: Node3D, team: int, at: Vector3, size: Vector3, material: Material, obstructs := false) -> void:
	var where := base_place(team, at.x, at.z, at.y)
	_box(parent, size, Transform3D(Basis.IDENTITY, where), material)
	if obstructs:
		obstacles.append(Vector3(where.x, where.z, Vector2(size.x, size.z).length() * 0.5))
