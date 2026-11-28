class_name WhiteSignal
extends MapBuilder

## White Signal, a medium snow map: two bases on high snowy shoulders at
## x = ±360 m, built from a MapSpec:
##   - The signal tunnel through a snow hump in the middle, the low straight
##     way across, its far end a steep shoulder you jet up, the hard way home.
##   - The south snowfield, a wide open run that falls evenly from each
##     shoulder to the middle: the long downhill haul and the tow lane.
##   - The north cornice, a narrow wind scoured crest, high and exposed.
## A storm closes in for a minute and a half in each five. The map is
## mirrored in x.

const CELLS := 288
const CELL := 4.0
const BASE_X := 360.0
const BASE_GROUND := 44.0
const MAP_SEED := 726
const PLAY_X := 470.0
const PLAY_Z := 300.0
const WALL := 525.0
const ROUTES_FILE := "res://maps/white_signal.routes"
## The tunnel's half length along x, its walls' distance off the middle in z,
## its floor and how high the roof is over it.
const TUNNEL_HALF := 66.0
const TUNNEL_WALL := 16.0
const TUNNEL_FLOOR := 2.0
const TUNNEL_HEIGHT := 10.0
## The hump's top over the tunnel.
const HUMP := 16.0
## Where along x the shoulder in front of each base rises.
const SHOULDER := Vector2(215.0, 295.0)
## How far out the relay point is along the snowfield, from the middle.
const RELAY_X := 190.0
const FRAME := Color("364959")
const LINER := Color("657e8a")
const SNOW := Color("e2e9e9")
const MARK := Color("cf9458")


## with_graph false leaves out the route graph, for a backdrop with no bots.
func _init(colours: Palette = null, with_graph := true) -> void:
	super(WhiteSignal.make_spec(), colours, with_graph)


static func make_spec() -> MapSpec:
	var s := MapSpec.new()
	s.key = "white_signal"
	s.title = "White Signal"
	s.seed = MAP_SEED
	s.cells = CELLS
	s.cell = CELL
	s.play_half = Vector2(PLAY_X, PLAY_Z)
	s.wall = WALL
	s.edge_height = 110.0
	s.base_x = BASE_X
	s.base_ground = BASE_GROUND
	s.base_flat = 45.0
	s.base_blend = 100.0
	s.spawn_side = 80.0
	s.spawn_back = 14.0
	s.deck_depth = 5.0
	s.broad_amount = 2.5
	s.detail_amount = 0.8
	s.palette = palette_for_map()
	s.routes_file = ROUTES_FILE

	# Low drifts over the middle, and the shoulders lifted at each end with a
	# steep front.
	s.add_ridges(3.0, 3.0, 10.0, Vector2(150.0, 300.0), 0.6, BASE_GROUND - 2.0, SHOULDER)
	# The snow hump the tunnel runs through, level with its roof either side.
	for side: float in [-1.0, 1.0]:
		var hump := PackedVector2Array([Vector2(-40.0, side * 40.0), Vector2(40.0, side * 40.0)])
		s.add_crest(hump, PackedFloat32Array([HUMP, HUMP]), 22.0, 60.0, 1.0)
	var cornice := MapSpec.curve(WhiteSignal.cornice_z, -40.0, 440.0, 10.0)
	s.add_crest(cornice, MapSpec.along_path(cornice, WhiteSignal.cornice_top), 8.0, 50.0, 1.5)
	var tunnel := MapSpec.curve(func(_x: float) -> float: return 0.0, -40.0, 150.0, 20.0)
	s.add_channel(tunnel, MapSpec.along_path(tunnel, func(_x: float) -> float: return TUNNEL_FLOOR), 13.0, 26.0, 0.0, 16.0)
	var snowfield := MapSpec.curve(WhiteSignal.snowfield_z, -40.0, 440.0, 20.0)
	s.add_channel(snowfield, MapSpec.along_path(snowfield, WhiteSignal.snowfield_floor), 24.0, 70.0, 0.6, 26.0)
	# Rock knobs off the cornice's foot.
	s.add_mesa(Vector2(160.0, -58.0), 11.0, 9.0, 18.0)

	s.add_base_site(RouteGraph.DEFENCE, 30.0, 24.0)
	s.add_base_site(RouteGraph.DEFENCE, 30.0, -24.0)
	s.add_base_site(RouteGraph.VEHICLE_PAD, -60.0, 0.0)
	for team in 2:
		for spot in [Vector2(-20.0, 30.0), Vector2(-20.0, -30.0), Vector2(34.0, 0.0)]:
			s.add_site(RouteGraph.DEPLOY, team, s.base_place(team, spot.x, spot.y))
	# The relay: on the snowfield below the shoulder, where a runner coming
	# down hands over for the climb or a Sled tows it up.
	s.relays.assign([Vector2(-RELAY_X, snowfield_z(RELAY_X)), Vector2(RELAY_X, snowfield_z(RELAY_X))])
	for spot in [Vector2(SHOULDER.y + 15.0, 45.0), Vector2(25.0, 42.0), Vector2(RELAY_X, snowfield_z(RELAY_X))]:
		s.add_mirrored_site(RouteGraph.HIGH_GROUND, spot)
	for x in [110.0, 260.0]:
		s.add_mirrored_site(RouteGraph.SNIPER, Vector2(x, cornice_z(x)))
	# Haul's pod on the snowfield, a drop behind each base, and the hold
	# points on the cornice, in the tunnel and on the snowfield.
	s.add_site(RouteGraph.POD, -1, Vector2(0.0, 108.0))
	s.add_base_site(RouteGraph.DROP, -30.0, -40.0)
	for z in [cornice_z(0.0), 0.0, snowfield_z(0.0)]:
		s.add_site(RouteGraph.HOLD, -1, Vector2(0.0, z))

	var cornice_road := PackedVector2Array([Vector2(-320.0, -60.0)])
	for x in [-280.0, -180.0, -70.0, 70.0, 180.0, 280.0]:
		cornice_road.append(Vector2(x, cornice_z(absf(x))))
	cornice_road.append(Vector2(320.0, -60.0))
	var middle := PackedVector2Array()
	for x in [-320.0, -240.0, -140.0, -40.0, 40.0, 140.0, 240.0, 320.0]:
		middle.append(Vector2(x, 0.0))
	var snow_road := PackedVector2Array([Vector2(-320.0, 60.0)])
	for x in [-300.0, -200.0, -90.0, 90.0, 200.0, 300.0]:
		snow_road.append(Vector2(x, snowfield_z(absf(x))))
	snow_road.append(Vector2(320.0, 60.0))
	s.add_lane("north cornice", cornice_road)
	s.add_lane("signal tunnel", middle)
	s.add_lane("south snowfield", snow_road)

	s.add_props(MapSpec.ROCKS, 12, 300, Rect2(40.0, -280.0, 400.0, 560.0), Vector2(2.0, 4.5))
	s.add_mesa_rocks(3, Vector2(2.0, 3.5))
	s.add_storm(1200.0, 150.0, 300.0, 90.0, 20.0, Color("dfe5ea"))
	return s


static func palette_for_map() -> Palette:
	var made := Palette.highland()
	made.title = "White Signal"
	made.zenith = Color("67829d")
	made.horizon = Color("e2e7ed")
	made.sky_middle = Color("aec6d5")
	made.sky_middle_height = 0.38
	made.sky_ground = Color("b4c0cf")
	made.far_range = Color("a4adc1")
	made.far_range_height = 0.24
	made.near_range = Color("788ba3")
	made.near_range_height = 0.16
	made.sun_direction = Vector3(-0.45, 0.73, 0.51)
	made.sun_colour = Color("fff3e8")
	made.fog_colour = Color("c7d4e1")
	made.fog_density = 0.0021
	made.shade_mid = 0.65
	made.shade_dark = 0.44
	made.shade_colour = Color(0.34, 0.48, 0.66, 0.42)
	made.hatching = false
	made.line_brush = 0.0
	made.grit = 0.012
	made.grass = SNOW
	made.grass_dark = Color("c9d9df")
	made.dirt = Color("a6b7c8")
	made.rock = Color("5e6e87")
	made.rock_alt = Color("76859a")
	made.strata = 4.8
	made.strata_fade_distance = 310.0
	made.low = Color("d5e0e6")
	made.low_height = 4.0
	made.high = Color("f2f3f0")
	made.high_height = BASE_GROUND - 4.0
	made.patch_colour = Color("b7cbd7")
	made.patch_size = 12.0
	made.patch_amount = 0.13
	made.variation_colour = Color("bdcddd")
	made.variation = 0.23
	made.variation_size = 27.0
	made.structure = Color("aab9c4")
	made.boulder = Color("76849a")
	return made


## Where the cornice runs, its middle in z for a spot along x, bending in to
## the base at each end.
static func cornice_z(x: float) -> float:
	return -125.0 + 10.0 * cos(x / 80.0) + 60.0 * smoothstep(250.0, 360.0, absf(x))


## The cornice's top along x: a sharp crest rising to the shoulder.
static func cornice_top(x: float) -> float:
	var ax := absf(x)
	return 26.0 + 2.0 * cos(ax / 30.0) + 18.0 * smoothstep(150.0, 330.0, ax)


## Where the snowfield runs, its middle in z for a spot along x.
static func snowfield_z(x: float) -> float:
	return 135.0 + 8.0 * cos(x / 70.0) - 75.0 * smoothstep(240.0, 360.0, absf(x))


## The snowfield's floor along x: low in the middle, rising evenly to the
## shoulder at no more than about 1 in 5.
static func snowfield_floor(x: float) -> float:
	return -1.0 + (BASE_GROUND + 1.0) * smoothstep(40.0, 375.0, absf(x))


## The tunnel: two lined walls and a snow covered roof over the middle lane,
## portal frames with a signal mast over each end, and cover by the portals.
## The walls go in as a row of obstacles so routes run along the tunnel and
## not through its sides.
func _dress(parent: Node3D) -> void:
	var ceiling := TUNNEL_FLOOR + TUNNEL_HEIGHT
	var length := TUNNEL_HALF * 2.0
	_box(parent, Vector3(length, 1.7, 39.0), Transform3D(Basis.IDENTITY, Vector3(0, ceiling, 0)), Cel.material(FRAME))
	_box(parent, Vector3(length - 6.0, 1.8, 37.0), Transform3D(Basis.IDENTITY, Vector3(0, ceiling + 1.72, 0)), Cel.material(SNOW))
	var panels := []
	var lamps := []
	for side: float in [-1.0, 1.0]:
		_box(parent, Vector3(length, 14.0, 2.5), Transform3D(Basis.IDENTITY, Vector3(0, ceiling - 6.3, side * TUNNEL_WALL)), Cel.material(LINER))
		for x in range(-int(TUNNEL_HALF), int(TUNNEL_HALF) + 1, 3):
			obstacles.append(Vector3(x, side * TUNNEL_WALL, 2.0))
		for z: float in [-1.0, 1.0]:
			var portal := Vector3(side * TUNNEL_HALF, ceiling - 6.4, z * TUNNEL_WALL)
			_box(parent, Vector3(3.4, 13.9, 4.5), Transform3D(Basis.IDENTITY, portal), Cel.material(FRAME))
			_detail(panels, Vector3(0.12, 5.8, 0.65), portal + Vector3(side * 1.76, 1.6, -z * 0.85), MARK)
			cover_box(parent, Vector2(side * 112.0, z * 44.0), Vector3(9.0, 4.2, 3.5), LINER, side * z * 0.24)
		var lintel := Vector3(side * TUNNEL_HALF, ceiling + 0.42, 0)
		_box(parent, Vector3(3.4, 2.65, 36.0), Transform3D(Basis.IDENTITY, lintel), Cel.material(FRAME))
		_detail(panels, Vector3(0.12, 0.48, 24.0), lintel + Vector3(side * 1.76, 0.39, 0), MARK)
		_detail(lamps, Vector3(0.28, 0.12, 22.0), lintel + Vector3(0, -1.38, 0), Color.WHITE)
		_signal(parent, side * 47.0, ceiling + 2.62, panels, lamps)
		# Marker posts along the snowfield and the cornice.
		for x: float in [150.0, 250.0]:
			cover_box(parent, Vector2(side * x, snowfield_z(x) - 34.0), Vector3(4.2, 3.6, 7.0), FRAME, side * -0.33)
		cover_box(parent, Vector2(side * 215.0, cornice_z(215.0) + 30.0), Vector3(3.0, 6.5, 3.0), FRAME)
	for x: float in [-50.0, -25.0, 0.0, 25.0, 50.0]:
		_detail(panels, Vector3(0.8, 0.25, 30.0), Vector3(x, ceiling - 0.88, 0), LINER)
		_detail(lamps, Vector3(0.64, 0.1, 9.0), Vector3(x, ceiling - 1.05, 0), Color.WHITE)
	_details_view(parent, panels, Cel.material(Color.WHITE, 0.0, false, true))
	_details_view(parent, lamps, Cel.glow(Color("ffe4b3")))


func _signal(parent: Node3D, x: float, y: float, panels: Array, lamps: Array) -> void:
	var at := Vector3(x, y, 0)
	_box(parent, Vector3(5.0, 1.4, 5.0), Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.7), Cel.material(FRAME))
	_box(parent, Vector3(1.8, 14.0, 1.8), Transform3D(Basis.IDENTITY, at + Vector3.UP * 7.0), Cel.material(LINER))
	_box(parent, Vector3(6.8, 1.0, 1.8), Transform3D(Basis.IDENTITY, at + Vector3.UP * 10.5), Cel.material(FRAME))
	_detail(panels, Vector3(2.3, 0.75, 2.3), at + Vector3.UP * 13.9, MARK)
	_detail(lamps, Vector3(1.2, 1.3, 1.2), at + Vector3.UP * 14.9, Color.WHITE)


static func _detail(parts: Array, size: Vector3, at: Vector3, colour: Color) -> void:
	parts.append([Cel.box(size), Transform3D(Basis.IDENTITY, at), Color(colour, 0.0)])


static func _details_view(parent: Node3D, parts: Array, material: Material) -> void:
	var view := MeshInstance3D.new()
	view.mesh = Cel.merged(parts)
	view.material_override = material
	parent.add_child(view)
