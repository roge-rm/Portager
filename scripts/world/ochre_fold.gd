class_name OchreFold
extends MapBuilder

## Ochre Fold, the first full size map: 1.5 km of folded sand between two
## bases on high ground at x = ±560 m, built from a MapSpec:
##   - Ridges across the middle every 187 m, broad on top, with the bases on
##     the outermost pair. Skiing down from a base and jetting over each ridge
##     is the short, open way across.
##   - A long winding canyon to the north (+z), sinking gently to the middle:
##     longer and sheltered, a carrier's back road.
##   - A high spine to the south (-z) joining the two bases' ridges, with
##     saddles along its top: exposed, with sniper perches along it.
##   - Four flat topped mesas in the middle for cover and perches, boulders
##     and rock spires scattered over it all.
##   - Mountains round the edge with an invisible wall past them.
## The canyon is the tow lane, and the forward Sled waits on the nearest
## ridge top, where a carrier coming down off the ridges hands over for the
## climb home. A dust storm blows through now and then. The map is mirrored
## in x, so both teams have the same ground.

const CELLS := 384
const CELL := 4.0
const HALF := CELLS * CELL * 0.5
const BASE_X := 560.0
const BASE_GROUND := 46.0
const MAP_SEED := 31
## The playable area, past which the edge mountains rise.
const PLAY_X := 690.0
const PLAY_Z := 590.0
## The invisible wall at the edge.
const WALL := 742.0
## Where the baked route links are kept (tools/bake-routes.sh).
const ROUTES_FILE := "res://maps/ochre_fold.routes"


## with_graph false leaves out the route graph, for a backdrop with no bots.
func _init(colours: Palette = null, with_graph := true) -> void:
	super(OchreFold.make_spec(), colours, with_graph)


static func make_spec() -> MapSpec:
	var s := MapSpec.new()
	s.key = "ochre_fold"
	s.title = "Ochre Fold"
	s.seed = MAP_SEED
	s.cells = CELLS
	s.cell = CELL
	s.play_half = Vector2(PLAY_X, PLAY_Z)
	s.wall = WALL
	s.base_x = BASE_X
	s.base_ground = BASE_GROUND
	s.base_flat = 50.0
	s.base_blend = 110.0
	# Spawns are 200 m out to the side, on the flat spine top to the south
	# and the canyon floor to the north, so a carrier at the stand isn't next
	# to enemies coming back to life.
	s.spawn_side = 200.0
	s.spawn_back = 20.0
	s.deck_depth = 6.0
	s.palette = palette_for_map()
	s.routes_file = ROUTES_FILE

	# Three ridges from the middle to each base, 36 m ridge to valley, lower
	# towards the bases, and the ground 46 m higher round them.
	s.add_ridges(3.0, 36.0, 16.0, Vector2(300.0, 520.0), 0.6, 46.0, Vector2(100.0, 620.0))
	var canyon := MapSpec.curve(OchreFold.canyon_z, -40.0, 770.0, 40.0)
	s.add_channel(canyon, MapSpec.along_path(canyon, func(x: float) -> float: return -18.0 + 40.0 * smoothstep(250.0, 600.0, absf(x))), 45.0, 125.0, 2.0, 30.0)
	var spine := MapSpec.curve(OchreFold.spine_z, -40.0, 770.0, 20.0)
	s.add_crest(spine, MapSpec.along_path(spine, func(x: float) -> float: return 30.0 + 14.0 * smoothstep(200.0, 560.0, absf(x)) + 6.0 * cos(absf(x) / 70.0)), 18.0, 115.0, 3.0)
	s.add_mesa(Vector2(250.0, -105.0), 16.0)
	s.add_mesa(Vector2(150.0, 120.0), 14.0)

	# Spots round the base to hold, on the flat ground off the deck.
	s.add_base_site(RouteGraph.DEFENCE, 30.0, 25.0)
	s.add_base_site(RouteGraph.DEFENCE, 30.0, -25.0)
	# Behind the base for the vehicle pads, and spots to deploy on.
	s.add_base_site(RouteGraph.VEHICLE_PAD, -60.0, 0.0)
	# The forward Sled on the flat top of the nearest ridge, beside its
	# high ground spot.
	s.relays.assign([Vector2(-373.0, 30.0), Vector2(373.0, 30.0)])
	for team in 2:
		for spot in [Vector2(-20.0, 32.0), Vector2(-20.0, -32.0), Vector2(36.0, 0.0)]:
			s.add_site(RouteGraph.DEPLOY, team, s.base_place(team, spot.x, spot.y))
	# Ridge tops in the middle of each half, for midfield and the offence's
	# rally, and a perch on the spine.
	for spot in [Vector2(187.0, -50.0), Vector2(187.0, 50.0), Vector2(373.0, 0.0)]:
		s.add_mirrored_site(RouteGraph.HIGH_GROUND, spot)
	s.add_mirrored_site(RouteGraph.SNIPER, Vector2(300.0, spine_z(300.0)))
	# Haul's pods on the middle ridge and a drop beside each base, and the
	# Capture and Hold points across the middle.
	s.add_site(RouteGraph.POD, -1, Vector2(0.0, -60.0))
	s.add_site(RouteGraph.POD, -1, Vector2(0.0, 60.0))
	s.add_base_site(RouteGraph.DROP, -30.0, -40.0)
	for z in [spine_z(0.0), 0.0, canyon_z(0.0)]:
		s.add_site(RouteGraph.HOLD, -1, Vector2(0.0, z))

	# The three ways across: along the canyon, over the ridges and along the
	# spine. Each starts at team 0's flag approach and ends at team 1's.
	var front := PackedVector2Array([Vector2(-440.0, 0.0)])
	for x in [-280.0, -93.0, 93.0, 280.0, 440.0]:
		front.append(Vector2(x, 0.0))
	var back_road := PackedVector2Array([Vector2(-490.0, canyon_z(-490.0) - 60.0)])
	for x in [-400.0, -250.0, -100.0, 100.0, 250.0, 400.0]:
		back_road.append(Vector2(x, canyon_z(x)))
	back_road.append(Vector2(490.0, canyon_z(490.0) - 60.0))
	var ridge_road := PackedVector2Array([Vector2(-490.0, spine_z(-BASE_X) + 30.0)])
	for x in [-400.0, -150.0, 150.0, 400.0]:
		ridge_road.append(Vector2(x, spine_z(x)))
	ridge_road.append(Vector2(490.0, spine_z(BASE_X) + 30.0))
	s.add_lane("north canyon", back_road)
	s.add_lane("middle", front)
	s.add_lane("south spine", ridge_road)

	s.add_props(MapSpec.ROCKS, 26, 400, Rect2(60.0, -520.0, 460.0, 1040.0), Vector2(2.5, 6.0))
	s.add_mesa_rocks(3, Vector2(2.5, 4.5))
	s.add_props(MapSpec.SPIRES, 5, 200, Rect2(80.0, -480.0, 400.0, 960.0), Vector2(10.0, 22.0))
	# A dust storm every seven minutes or so that closes in to 260 m.
	s.add_storm(1200.0, 260.0, 420.0, 70.0, 25.0, Color("c99a72"))
	return s


## The paperback look, with pale sand on the canyon floor and the deepest
## valleys, and turquoise on the mountain tops.
static func palette_for_map() -> Palette:
	var made := Palette.paperback()
	made.title = "Ochre Fold"
	made.low_height = -16.0
	made.high_height = 80.0
	made.ambient = Color(0.69, 0.54, 0.8)
	made.ambient_energy = 0.53
	made.shade_dark = 0.41
	made.shade_colour.a = 0.48
	made.figure_line_scale = 0.8
	made.fog_colour = Color(0.95, 0.64, 0.5)
	made.rock = Color(0.22, 0.56, 0.57)
	made.rock_alt = Color(0.15, 0.48, 0.53)
	made.strata = 6.0
	made.strata_fade_distance = 230.0
	made.patch_amount = 0.07
	made.patch_size = 9.0
	made.variation_size = 34.0
	return made


## Where the canyon runs, its middle in z for a point along x.
static func canyon_z(x: float) -> float:
	return 270.0 + 30.0 * cos(x / 160.0)


## Where the spine runs, its middle in z for a point along x.
static func spine_z(x: float) -> float:
	return -230.0 - 50.0 * cos(x * PI / (BASE_X * 2.0))
