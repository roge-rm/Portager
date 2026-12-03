class_name MapSpec
extends RefCounted

## A map described as data, for MapBuilder to turn into ground, bases, props
## and a route graph. Team 0's base is at -x and team 1's at +x, both at z = 0.
## Positions are world (x, z) in metres. On a mirrored spec the height layers
## and prop sets are read at |x|, so only give the +x half of them; sites and
## lanes are always given in full.

## Height layer kinds.
## Folds across the map between the bases, with the ground lifted towards them.
const RIDGES := "ridges"
## A raised line along a path, the ground pulled up to its top.
const CREST := "crest"
## A sunk line along a path, the ground pulled down to its floor.
const CHANNEL := "channel"
## A flat topped hill, its top a set height above the ground round it.
const MESA := "mesa"
## A round dip.
const BASIN := "basin"
## A step up along a line from a to b, higher on the side of a spot p where
## (b - a).cross(p - a) is negative.
const CLIFF := "cliff"

## World feature kinds, read by WorldState. Times are in seconds of match
## time and lengths in metres.
## A water level rising and falling between low and high once every period.
const TIDE := "tide"
## Wind that drifts between seeded headings and speeds every gust seconds.
const WIND := "wind"
## A storm once in each stretch of every seconds that closes visibility in
## from clear to fog.
const STORM := "storm"

## Map sizes, for the default vehicle lineup.
const SMALL := "small"
const MEDIUM := "medium"
const LARGE := "large"
## Pad rules: the base Sled pad goes at most this far from the flag stand, and
## no pad closer than STAND_CLEAR, in metres.
const SLED_REACH := 60.0
const STAND_CLEAR := 25.0
## Spacing of the default pad row along z, in metres.
const PAD_SPACING := 13.0

## Prop set kinds.
const ROCKS := "rocks"
const SPIRES := "spires"
## Rocks round the foot of each mesa.
const MESA_ROCKS := "mesa_rocks"

## The key GameMap.make() knows the map by, and its title.
var key := ""
var title := ""
var seed := 0
## Ground cells along each side and their size in metres.
var cells := 384
var cell := 4.0
## Half the playable area along x and z, past which the edge mountains rise.
var play_half := Vector2(690.0, 590.0)
## The invisible wall's distance from the middle.
var wall := 742.0
## 1 or -1 for an open sea past the +z or -z edge, where the ground falls to
## sea_floor metres in place of the edge mountains, or 0 for none.
var sea_side := 0
var sea_floor := -40.0
## How high the edge mountains get, before noise, and how far in they start.
var edge_height := 100.0
var edge_rise := 70.0
var mirrored := true
## False builds just the ground and the map's own dressing, with no bases,
## walls or flat round the base sites, for a practice course.
var bases := true

## Base sites: each base's distance from the middle along x, the ground it
## stands on, the flat round it and where that blends into the hills.
var base_x := 560.0
var base_ground := 46.0
var base_flat := 50.0
var base_blend := 110.0
## Spawn rows' distance to the side of the flag stand and back from it.
var spawn_side := 40.0
var spawn_back := 0.0
var deck_depth := 0.0

## Noise over the whole map: frequency, octaves and height in metres.
var broad_frequency := 0.0035
var broad_octaves := 3
var broad_amount := 6.0
var detail_frequency := 0.016
var detail_octaves := 2
var detail_amount := 1.8
var patch_frequency := 0.018

## Height layers in the order they're applied, from the helpers below.
var layers: Array[Dictionary] = []
## Ways across from base to base, each {title, path}: path runs from team 0's
## side to team 1's, its first point team 0's flag approach and its last
## team 1's.
var lanes: Array[Dictionary] = []
## Route graph points of interest and other places, each {kind, team, at},
## team -1 for neither. Kinds are RouteGraph's interest kinds plus the ones
## below.
var sites: Array[Dictionary] = []
## Prop sets, each {kind, count, tries, area, size, ...}.
var props: Array[Dictionary] = []
## Where props stop being drawn, in metres.
var prop_range := 380.0
## The map's colours and light.
var palette: Palette
## Things that change during a match, from add_tide(), add_wind() and
## add_storm(). Each is a {kind, ...} dictionary.
var features: Array[Dictionary] = []

## small, medium or large, or "" to go by base_x.
var size := ""
## Vehicle pads from add_pad(), each {kind, team, at, facing}, team -1 for a
## neutral pad, which only Haul puts in. Left empty, default_pads() is used.
var pads: Array[Dictionary] = []
## Each team's relay point for a large map's forward Sled, team 0's first, or
## empty to work them out from the lanes.
var relays: Array[Vector2] = []

## Route graph settings: lattice spacing, link reach and ground sampling
## steps near buildings and elsewhere, in metres, and the flattest normal a
## lattice point can stand on.
var lattice := 32.0
var link_reach := 74.0
var link_step := 1.5
var link_flat_step := 4.0
var stand_normal := 0.64
## Baked route links, or "" to always build them at load.
var routes_file := ""
## How far each Haul drop sits from its base towards the middle, as a share
## of the base's distance from it. Nearer the middle the pod gets delivered
## more often in 8v8 bot matches.
const DROP_SHARE := 0.6
## This map's drop share, for a map whose ground needs another.
var drop_share := DROP_SHARE


## Where a base-relative spot (along towards the other base, side in z) is
## for a team.
func base_place(team: int, along: float, side: float) -> Vector2:
	var x := -base_x + along if team == 0 else base_x - along
	return Vector2(x, side)


func half_size() -> float:
	return cells * cell * 0.5


## The flag sites, one per team: on the stand in the middle of each base.
func flag_site(team: int) -> Vector2:
	return base_place(team, 0.0, 0.0)


func add_site(kind: String, team: int, at: Vector2) -> void:
	sites.append({"kind": kind, "team": team, "at": at})


## Each team's Haul drop, drop_share of the way from its base to the
## middle and side metres off the centre line.
func add_drop_sites(side: float) -> void:
	add_base_site(RouteGraph.DROP, base_x * drop_share, side)


## A site at a base-relative spot, for both teams.
func add_base_site(kind: String, along: float, side: float) -> void:
	for team in 2:
		add_site(kind, team, base_place(team, along, side))


## A neutral site and its twin across x = 0.
func add_mirrored_site(kind: String, at: Vector2) -> void:
	add_site(kind, -1, Vector2(-at.x, at.y))
	add_site(kind, -1, at)


## Every site of a kind for a team (-1 for the neutral ones), in order.
func site_points(kind: String, team: int) -> Array[Vector2]:
	var found: Array[Vector2] = []
	for s in sites:
		if s.kind == kind and s.team == team:
			found.append(s.at)
	return found


## A vehicle pad of a Vehicle.Kind for a team, or -1 for a neutral one,
## facing yaw radians.
func add_pad(kind: int, team: int, at: Vector2, facing: float) -> void:
	pads.append({"kind": kind, "team": team, "at": at, "facing": facing})


## The map's size: its own, or by how far apart the bases are.
func map_size() -> String:
	if size != "":
		return size
	if base_x < 300.0:
		return SMALL
	return MEDIUM if base_x < 450.0 else LARGE


## The pads the map puts in: its own list, or the default lineup.
func pad_list() -> Array[Dictionary]:
	return pads if not pads.is_empty() else default_pads()


## The default lineup by size. Small maps get a Sled, Needlewing and
## Crawler, medium ones all five, and large ones all five, a Cairn Dray at the
## end of the row and a forward Sled at each team's relay point. On a map with a tide or wind a Shoal Skiff
## takes the Crawler's place. The base Sled sits between the pad site and
## the flag stand, within SLED_REACH of the stand, with the rest in a row
## across z at the pad site. A neutral Sled goes beside the first pod site.
func default_pads() -> Array[Dictionary]:
	var made: Array[Dictionary] = []
	var others: Array[int] = [Vehicle.Kind.GUNSHIP, Vehicle.Kind.TANK]
	if map_size() != SMALL:
		others = [Vehicle.Kind.TANK, Vehicle.Kind.GUNSHIP, Vehicle.Kind.BOMBER, Vehicle.Kind.TRANSPORT]
	if skiff_map():
		others[others.find(Vehicle.Kind.TANK)] = Vehicle.Kind.SKIFF
	var slots: Array[float] = [-PAD_SPACING, PAD_SPACING, -PAD_SPACING * 2.0, PAD_SPACING * 2.0]
	for team in 2:
		var facing := -PI * 0.5 if team == 0 else PI * 0.5
		var anchors := site_points(RouteGraph.VEHICLE_PAD, team)
		var anchor := anchors[0] if not anchors.is_empty() else base_place(team, -60.0, 0.0)
		var stand := flag_site(team)
		var sled := anchor
		if anchor.distance_to(stand) > SLED_REACH - 10.0:
			sled = stand + (anchor - stand).normalized() * (SLED_REACH - 10.0)
		made.append({"kind": Vehicle.Kind.BIKE, "team": team, "at": sled, "facing": facing})
		for k in others.size():
			made.append({"kind": others[k], "team": team, "at": anchor + Vector2(0.0, slots[k]), "facing": facing})
		if map_size() == LARGE:
			made.append({"kind": Vehicle.Kind.DRAY, "team": team, "at": anchor + Vector2(0.0, -PAD_SPACING * 3.0), "facing": facing})
			made.append({"kind": Vehicle.Kind.BIKE, "team": team, "at": relay_point(team), "facing": facing})
	var pods := site_points(RouteGraph.POD, -1)
	if not pods.is_empty():
		var side := signf(pods[0].y) if pods[0].y != 0.0 else 1.0
		made.append({"kind": Vehicle.Kind.BIKE, "team": -1, "at": pods[0] + Vector2(0.0, 18.0 * side), "facing": 0.0})
	return made


## A team's forward spot on the way across: its own from relays, or the point
## of the lane nearest the middle in z that's nearest halfway from its flag
## to the middle, on its own side. Halfway along x when there are no lanes.
func relay_point(team: int) -> Vector2:
	if relays.size() == 2:
		return relays[team]
	var home := flag_site(team)
	var goal := Vector2(home.x * 0.5, 0.0)
	var best_lane: Dictionary = {}
	var best_z := INF
	for lane in lanes:
		var path: PackedVector2Array = lane.path
		var total := 0.0
		for p in path:
			total += absf(p.y)
		if total / maxf(path.size(), 1) < best_z:
			best_z = total / maxf(path.size(), 1)
			best_lane = lane
	if best_lane.is_empty():
		return goal
	var best := goal
	var gap := INF
	for p: Vector2 in best_lane.path:
		if signf(p.x) == signf(home.x) and p.distance_to(goal) < gap:
			gap = p.distance_to(goal)
			best = p
	return best


## True for a map with a tide or wind, which offers the Shoal Skiff in place
## of the Basalt Crawler.
func skiff_map() -> bool:
	for feature in features:
		if feature.kind == TIDE or feature.kind == WIND:
			return true
	return false


## The lowest any tide over a spot gets, or -INF if none reaches it.
func low_water_at(at: Vector2) -> float:
	var level := -INF
	for feature in features:
		if feature.kind != TIDE:
			continue
		if feature.has("area") and not (feature.area as Rect2).has_point(at):
			continue
		level = maxf(level, float(feature.low))
	return level


## The highest any tide over a spot gets, or -INF if none reaches it.
func high_water_at(at: Vector2) -> float:
	var level := -INF
	for feature in features:
		if feature.kind != TIDE:
			continue
		if feature.has("area") and not (feature.area as Rect2).has_point(at):
			continue
		level = maxf(level, float(feature.high))
	return level


func add_lane(lane_title: String, path: PackedVector2Array) -> void:
	lanes.append({"title": lane_title, "path": path})


## Ridges across the map: cycles folds from the middle to each base, height
## from ridge to valley, fading to far_scale of that between far.x and far.y
## from the middle, bent along z by up to bend metres. lift raises the ground
## towards the bases between lift_span.x and lift_span.y from the middle.
func add_ridges(cycles: float, height: float, bend: float, far: Vector2, far_scale: float, lift: float, lift_span: Vector2) -> void:
	layers.append({"kind": RIDGES, "cycles": cycles, "height": height, "bend": bend, "far": far, "far_scale": far_scale, "lift": lift, "lift_span": lift_span})


## A crest along a path, its top height at each path point, full height
## within inner metres of the path and blending out by outer. noise adds that
## many metres of broad noise to the top.
func add_crest(path: PackedVector2Array, tops: PackedFloat32Array, inner: float, outer: float, noise := 0.0) -> void:
	layers.append({"kind": CREST, "path": path, "heights": tops, "inner": inner, "outer": outer, "noise": noise})


## A channel along a path, its floor height at each path point. Props keep
## clear metres off its middle.
func add_channel(path: PackedVector2Array, floors: PackedFloat32Array, inner: float, outer: float, noise := 0.0, clear := 30.0) -> void:
	layers.append({"kind": CHANNEL, "path": path, "heights": floors, "inner": inner, "outer": outer, "noise": noise, "clear": clear})


## A mesa at a spot, its flat top height above the ground there, flat within
## top metres and down to the ground by foot.
func add_mesa(at: Vector2, height: float, top := 15.0, foot := 25.0) -> void:
	layers.append({"kind": MESA, "at": at, "height": height, "top": top, "foot": foot})


## A basin depth metres deep, full depth within inner and back to the ground
## by outer.
func add_basin(at: Vector2, depth: float, inner: float, outer: float) -> void:
	layers.append({"kind": BASIN, "at": at, "depth": depth, "inner": inner, "outer": outer})


## A cliff along a to b, height metres high on the side CLIFF says, rising
## over width metres and fading out over fade metres past each end.
func add_cliff(a: Vector2, b: Vector2, height: float, width: float, fade := 40.0) -> void:
	layers.append({"kind": CLIFF, "a": a, "b": b, "height": height, "width": width, "fade": fade})


## count props of a kind, tried up to tries times at random spots in area,
## sized between size.x and size.y (a spire's size is its height).
func add_props(kind: String, count: int, tries: int, area: Rect2, size: Vector2) -> void:
	props.append({"kind": kind, "count": count, "tries": tries, "area": area, "size": size})


func add_mesa_rocks(per_mesa: int, size: Vector2) -> void:
	props.append({"kind": MESA_ROCKS, "count": per_mesa, "size": size})


## A tide between low and high metres, one cycle every period seconds.
## spread from 0 to 1 is how much lower than high a cycle's top can be.
## area limits the water to a part of the map; an empty one covers it all.
## colour is the water's, or the default sea colour when left out.
func add_tide(low: float, high: float, period: float, spread := 0.0, area := Rect2(), colour := Color(0, 0, 0, 0)) -> void:
	var feature := {"kind": TIDE, "low": low, "high": high, "period": period, "spread": spread}
	if area.has_area():
		feature["area"] = area
	if colour.a > 0.0:
		feature["colour"] = colour
	features.append(feature)


## Wind blowing towards heading degrees (0 along +x, 90 along +z), up to
## swing degrees either side, at speed.x to speed.y m/s, a new heading and
## speed every gust seconds.
func add_wind(heading: float, swing: float, speed: Vector2, gust: float) -> void:
	features.append({"kind": WIND, "heading": heading, "swing": swing, "speed": speed, "gust": gust})


## A storm length seconds long somewhere in each stretch of every seconds,
## taking visibility from clear down to fog metres over ramp seconds each way.
## colour is what the fog turns towards, or grey when left out.
func add_storm(clear: float, fog: float, every: float, length: float, ramp: float, colour := Color(0, 0, 0, 0)) -> void:
	var feature := {"kind": STORM, "clear": clear, "fog": fog, "every": every, "length": length, "ramp": ramp}
	if colour.a > 0.0:
		feature["colour"] = colour
	features.append(feature)


## The layers of a kind.
func layers_of(kind: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for layer in layers:
		if layer.kind == kind:
			found.append(layer)
	return found


## Every mesa as (x, z, height), with each one's twin across x = 0 after it
## on a mirrored spec.
func mesa_spots() -> Array[Vector3]:
	var found: Array[Vector3] = []
	for layer in layers_of(MESA):
		var at: Vector2 = layer.at
		found.append(Vector3(at.x, at.y, layer.height))
		if mirrored:
			found.append(Vector3(-at.x, at.y, layer.height))
	return found


## Distance from a spot to a path and how far along it the nearest point is,
## from 0 at its first point to size - 1 at its last, as (distance, along).
static func path_distance(path: PackedVector2Array, at: Vector2) -> Vector2:
	var best := INF
	var along := 0.0
	for k in path.size() - 1:
		var a := path[k]
		var ab := path[k + 1] - a
		var t := clampf((at - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := at.distance_squared_to(a + ab * t)
		if d < best:
			best = d
			along = k + t
	return Vector2(sqrt(best), along)


## A path's per-point value at a spot along it.
static func path_value(values: PackedFloat32Array, along: float) -> float:
	var k := mini(floori(along), values.size() - 2)
	return lerpf(values[k], values[k + 1], along - k)


## Samples a curve z = f(x) from x0 to x1 every step metres, as a path.
static func curve(f: Callable, x0: float, x1: float, step: float) -> PackedVector2Array:
	var path := PackedVector2Array()
	var count := maxi(ceili(absf(x1 - x0) / step), 1)
	for k in count + 1:
		var x := lerpf(x0, x1, float(k) / count)
		path.append(Vector2(x, f.call(x)))
	return path


## A value g(x) at each point of a path.
static func along_path(path: PackedVector2Array, g: Callable) -> PackedFloat32Array:
	var values := PackedFloat32Array()
	for p in path:
		values.append(g.call(p.x))
	return values
