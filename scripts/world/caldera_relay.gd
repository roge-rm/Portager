class_name CalderaRelay
extends MapBuilder

## Caldera Relay, a large map: a crater between two bases on its outer
## plateau at x = ±460 m, built from a MapSpec:
##   - The crater road, cut down through the rim and across the crater wall
##     at an even grade from each base to the crater floor: the long downhill
##     haul and the tow lane. Where it leaves the rim stands a relay mast,
##     the relay point, with the forward Sled.
##   - The crater wall beside the road, steep all the way round: the hard
##     climb home.
##   - A volcanic plug in the middle that splits the floor into two ski runs.
##   - The north and south rims, a raised lip round the crater, high and
##     exposed.
## The map is mirrored in x.

const CELLS := 320
const CELL := 4.0
const BASE_X := 460.0
const BASE_GROUND := 48.0
const MAP_SEED := 809
const PLAY_X := 570.0
const PLAY_Z := 340.0
const WALL := 615.0
const ROUTES_FILE := "res://maps/caldera_relay.routes"
## The crater: its floor's depth below the plateau, the floor's radius and
## where the wall meets the plateau. The rim's lip stands RIM metres over the
## plateau at RIM_RADIUS.
const CRATER_DEPTH := 56.0
const CRATER_FLOOR := 110.0
const CRATER_EDGE := 270.0
const RIM := 7.0
const RIM_RADIUS := 285.0
## The plug's height over the floor, its flat top and its foot.
const PLUG := Vector3(58.0, 16.0, 70.0)
## How far out the relay point is along the road, from the middle.
const RELAY_X := 215.0
const RELAY_FRAME := Color("68617a")
const RELAY_SIGNAL := Color("ffc28a")


## with_graph false leaves out the route graph, for a backdrop with no bots.
func _init(colours: Palette = null, with_graph := true) -> void:
	super(CalderaRelay.make_spec(), colours, with_graph)


static func make_spec() -> MapSpec:
	var s := MapSpec.new()
	s.key = "caldera_relay"
	s.title = "Caldera Relay"
	s.seed = MAP_SEED
	s.cells = CELLS
	s.cell = CELL
	s.play_half = Vector2(PLAY_X, PLAY_Z)
	s.wall = WALL
	s.edge_height = 90.0
	s.base_x = BASE_X
	s.base_ground = BASE_GROUND
	s.base_flat = 50.0
	s.base_blend = 110.0
	s.spawn_side = 80.0
	s.spawn_back = 14.0
	s.deck_depth = 5.0
	s.broad_amount = 3.0
	s.detail_amount = 0.9
	s.palette = palette_for_map()
	s.routes_file = ROUTES_FILE

	# Low folds over the plateau, all of it lifted to the bases' height.
	s.add_ridges(2.0, 2.5, 8.0, Vector2(200.0, 400.0), 0.6, BASE_GROUND, Vector2(-2.0, -1.0))
	s.add_basin(Vector2.ZERO, CRATER_DEPTH, CRATER_FLOOR, CRATER_EDGE)
	s.add_basin(Vector2.ZERO, -PLUG.x, PLUG.y, PLUG.z)
	# The rim's lip, given on the +x half.
	var rim := PackedVector2Array()
	for k in 19:
		rim.append(Vector2.from_angle(deg_to_rad(-90.0 + k * 10.0)) * RIM_RADIUS)
	s.add_crest(rim, MapSpec.along_path(rim, func(_x: float) -> float: return BASE_GROUND + RIM), 5.0, 26.0, 2.0)
	var road := MapSpec.curve(CalderaRelay.road_z, -40.0, 440.0, 20.0)
	s.add_channel(road, MapSpec.along_path(road, CalderaRelay.road_floor), 14.0, 34.0, 0.5, 18.0)

	s.add_base_site(RouteGraph.DEFENCE, 30.0, 24.0)
	s.add_base_site(RouteGraph.DEFENCE, 30.0, -24.0)
	s.add_base_site(RouteGraph.VEHICLE_PAD, -60.0, 0.0)
	for team in 2:
		for spot in [Vector2(-20.0, 30.0), Vector2(-20.0, -30.0), Vector2(34.0, 0.0)]:
			s.add_site(RouteGraph.DEPLOY, team, s.base_place(team, spot.x, spot.y))
	s.relays.assign([Vector2(-RELAY_X, road_z(RELAY_X)), Vector2(RELAY_X, road_z(RELAY_X))])
	for spot in [Vector2(RELAY_X, road_z(RELAY_X)), Vector2(170.0, 150.0), Vector2(330.0, 90.0)]:
		s.add_mirrored_site(RouteGraph.HIGH_GROUND, spot)
	for angle in [-60.0, 60.0]:
		s.add_mirrored_site(RouteGraph.SNIPER, Vector2.from_angle(deg_to_rad(angle)) * RIM_RADIUS)
	# Haul's pod on the south ski run, a drop behind each base, and the hold
	# points on the north rim, the road across the floor and the south run.
	s.add_site(RouteGraph.POD, -1, Vector2(0.0, 95.0))
	s.add_base_site(RouteGraph.DROP, -30.0, -40.0)
	for at in [Vector2(0.0, -RIM_RADIUS), Vector2(0.0, road_z(0.0)), Vector2(0.0, 95.0)]:
		s.add_site(RouteGraph.HOLD, -1, at)

	var lanes := {}
	for side: float in [-1.0, 1.0]:
		var path := PackedVector2Array([Vector2(-400.0, side * 60.0)])
		for angle in [150.0, 120.0, 90.0, 60.0, 30.0]:
			path.append(Vector2(cos(deg_to_rad(angle)), side * sin(deg_to_rad(angle))) * RIM_RADIUS)
		path.append(Vector2(400.0, side * 60.0))
		lanes[side] = path
	var floor_road := PackedVector2Array([Vector2(-400.0, 0.0)])
	for x in [-330.0, -250.0, -160.0, -70.0, 0.0, 70.0, 160.0, 250.0, 330.0]:
		floor_road.append(Vector2(x, road_z(x)))
	floor_road.append(Vector2(400.0, 0.0))
	s.add_lane("north rim", lanes[-1.0])
	s.add_lane("crater floor", floor_road)
	s.add_lane("south rim", lanes[1.0])

	s.add_props(MapSpec.ROCKS, 18, 400, Rect2(40.0, -320.0, 480.0, 640.0), Vector2(2.5, 5.5))
	s.add_props(MapSpec.SPIRES, 6, 200, Rect2(120.0, -260.0, 300.0, 520.0), Vector2(10.0, 20.0))
	return s


static func palette_for_map() -> Palette:
	var made := Palette.paperback()
	made.title = "Caldera Relay"
	made.zenith = Color("35284d")
	made.sky_middle = Color("885877")
	made.horizon = Color("efb192")
	made.fog_colour = Color("a187a0")
	made.fog_density = 0.0018
	made.far_range = Color("9f7188")
	made.near_range = Color("644965")
	made.ambient = Color("b4a2c9")
	made.grass = Color("675568")
	made.grass_dark = Color("57495f")
	made.dirt = Color("9b6a6d")
	made.rock = Color("453c52")
	made.rock_alt = Color("765464")
	made.strata = 4.8
	made.strata_fade_distance = 335.0
	made.low = Color("8f756d")
	made.low_height = -3.0
	made.high = Color("877080")
	made.high_height = BASE_GROUND + 2.0
	made.patch_colour = Color("b98f75")
	made.patch_size = 15.0
	made.patch_amount = 0.13
	made.variation_colour = Color("d2b3b6")
	made.variation = 0.26
	made.variation_size = 33.0
	made.structure = Color("cab6b3")
	made.boulder = Color("594757")
	made.tech_glow = Color("ffbd8c")
	return made


## Where the road runs, its middle in z for a spot along x: straight in from
## the base, then curving north round the plug.
static func road_z(x: float) -> float:
	return -95.0 * (1.0 - smoothstep(50.0, 300.0, absf(x)))


## The road's floor along x: the crater floor in the middle, rising evenly
## to the plateau at no more than about 1 in 4.
static func road_floor(x: float) -> float:
	return BASE_GROUND - CRATER_DEPTH + CRATER_DEPTH * smoothstep(90.0, 440.0, absf(x))


## A relay mast by each relay point and four more on the crater wall, with
## low walls on the rim.
func _dress(parent: Node3D) -> void:
	var lamps := []
	for team: float in [-1.0, 1.0]:
		_relay(parent, Vector2(team * RELAY_X, road_z(RELAY_X) - 30.0), lamps)
		for side: float in [-1.0, 1.0]:
			_relay(parent, Vector2(team * 175.0, side * 170.0), lamps)
			cover_box(parent, Vector2(team * 268.0, side * 200.0), Vector3(18.0, 2.9, 4.2), RELAY_FRAME, team * side * -0.26)
	var signals := MeshInstance3D.new()
	signals.mesh = Cel.merged(lamps)
	signals.material_override = Cel.glow(RELAY_SIGNAL)
	parent.add_child(signals)


func _relay(parent: Node3D, at: Vector2, lamps: Array) -> void:
	var ground := ground_height(at.x, at.y)
	cover_box(parent, at, Vector3(3.8, 14.6, 4.8), RELAY_FRAME)
	for side: float in [-1.0, 1.0]:
		var rib := Vector3(at.x + side * 3.3, ground + 12.3, at.y)
		var tilt := Basis(Vector3.BACK, -side * 0.46)
		_box(parent, Vector3(0.92, 7.8, 2.6), Transform3D(tilt, rib), Cel.material(RELAY_FRAME))
		var light_at := rib + tilt * Vector3(0.0, 3.25, 0.0)
		lamps.append([Cel.box(Vector3(1.0, 0.86, 2.68)), Transform3D(tilt, light_at), Color.WHITE])
