class_name FeatureView
extends Node3D

## Draws a map's world features from the match's WorldState: the tide's
## water, a windsock beside each base, light wind streaks round the camera,
## and the fog closing in for a storm. Drawing only, nothing in the sim
## reads it.

## Streaks drawn at once, how far from the camera they start, in metres, and
## how long each one lasts, in seconds.
const STREAKS := 36
const STREAK_RANGE := 30.0
const STREAK_LIFE := 1.4
## No streaks below this wind speed, in m/s.
const STREAK_CALM := 1.5
## A windsock stands straight out from this wind speed, in m/s.
const SOCK_FULL := 12.0
const POLE_HEIGHT := 6.0
const SEA := Color("47768b")
const POLE := Color("4b555c")
const SOCK := Color("e07a3c")
const SOCK_BAND := Color("eee8dc")

var world: WorldState
var map: GameMap
var water: MeshInstance3D
var socks: Array[Node3D] = []
var streaks: MultiMeshInstance3D
var _starts := PackedVector3Array()
var _born := PackedFloat32Array()
var _rng := RandomNumberGenerator.new()
var _time := 0.0


func _init(world_state: WorldState, game_map: GameMap) -> void:
	name = "FeatureView"
	world = world_state
	map = game_map
	_rng.seed = 5


func _ready() -> void:
	if world.has_feature(MapSpec.TIDE):
		_make_water()
	if world.has_feature(MapSpec.WIND):
		for team in 2:
			_make_sock(team)
		_make_streaks()


func _make_water() -> void:
	var colour := SEA
	var whole := false
	for feature in world.features:
		if feature.get("kind") == MapSpec.TIDE:
			colour = feature.get("colour", colour)
			whole = whole or not feature.has("area")
	var plane := PlaneMesh.new()
	var size := 2000.0
	var centre := Vector2.ZERO
	if map.terrain != null:
		size = map.terrain.size()
		centre = map.terrain.origin + Vector2.ONE * size * 0.5
	# A tide over the whole map reaches past the ground, out to open sea.
	if whole:
		size *= 3.0
	plane.size = Vector2.ONE * size
	water = MeshInstance3D.new()
	water.name = "Tide"
	water.mesh = plane
	water.position = Vector3(centre.x, 0.0, centre.y)
	water.material_override = Cel.material(colour, 0.0, false)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.visible = false
	add_child(water)


## A pole beside the base, to the side of its back half, with a banded sock
## on a pivot at the top.
func _make_sock(team: int) -> void:
	var at := map.base_place(team, -8.0, 19.0, 0.0)
	at.y = map.surface_at(at.x, at.z)
	var pole := MeshInstance3D.new()
	pole.mesh = Cel.cylinder(0.07, 0.1, POLE_HEIGHT)
	pole.material_override = Cel.material(POLE)
	pole.position = at + Vector3.UP * POLE_HEIGHT * 0.5
	add_child(pole)
	var pivot := Node3D.new()
	pivot.name = "Windsock%d" % team
	pivot.position = at + Vector3.UP * (POLE_HEIGHT - 0.2)
	add_child(pivot)
	var length := 0.75
	for k in 3:
		var band := MeshInstance3D.new()
		var near := 0.34 - k * 0.07
		band.mesh = Cel.cylinder(near - 0.07, near, length, 10)
		band.material_override = Cel.material(SOCK if k % 2 == 0 else SOCK_BAND)
		# Along -z from the pivot, wide end first.
		band.basis = Basis(Vector3.RIGHT, -PI * 0.5)
		band.position = Vector3(0.0, 0.0, -length * (k + 0.5))
		pivot.add_child(band)
	socks.append(pivot)


func _make_streaks() -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.07, 0.07, 1.0)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.vertex_color_use_as_albedo = true
	look.disable_fog = false
	mesh.material = look
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = STREAKS
	streaks = MultiMeshInstance3D.new()
	streaks.name = "WindStreaks"
	streaks.multimesh = multi
	streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The instances move round the camera, so never cull them as a block.
	streaks.custom_aabb = AABB(Vector3.ONE * -1.0e5, Vector3.ONE * 2.0e5)
	add_child(streaks)
	_starts.resize(STREAKS)
	_born.resize(STREAKS)
	for k in STREAKS:
		_starts[k] = Vector3.INF
		_born[k] = -_rng.randf() * STREAK_LIFE


func _process(delta: float) -> void:
	if world == null:
		return
	_time += delta
	map.set_storm_sight(world.visibility() if world.sight < WorldState.CLEAR_SIGHT else INF)
	if water != null:
		water.visible = world.tide_cm != WorldState.DRY_CM
		water.position.y = world.tide_cm * 0.01
	var wind := world.wind_at(Vector3.ZERO)
	for k in socks.size():
		_pose_sock(socks[k], wind, k)
	if streaks != null:
		_move_streaks(wind)


func _pose_sock(pivot: Node3D, wind: Vector3, k: int) -> void:
	var speed := wind.length()
	var stiff := clampf(speed / SOCK_FULL, 0.0, 1.0)
	var flat := wind / speed if speed > 0.01 else Vector3.FORWARD
	# A little flutter, more in a strong wind.
	flat = flat.rotated(Vector3.UP, sin(_time * 6.0 + k * 1.7) * 0.07 * stiff)
	var way := (flat * (0.15 + stiff) + Vector3.DOWN * (1.0 - stiff) * 1.4).normalized()
	pivot.basis = Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.98 else Vector3.BACK)


func _move_streaks(wind: Vector3) -> void:
	var multi := streaks.multimesh
	var speed := wind.length()
	var camera := get_viewport().get_camera_3d()
	streaks.visible = Settings.wind_streaks and speed > STREAK_CALM and camera != null
	if not streaks.visible:
		return
	var eye := camera.global_position
	# Centre them a little ahead of the camera, where they're seen.
	var ahead := -camera.global_basis.z
	var centre := Vector2(eye.x, eye.z) + Vector2(ahead.x, ahead.z).normalized() * STREAK_RANGE * 0.5
	var flat := wind / speed
	var length := clampf(speed * 0.25, 0.8, 3.5)
	var shown := Basis.looking_at(flat, Vector3.UP) * Basis.from_scale(Vector3(1.0, 1.0, length))
	var fade := clampf((speed - STREAK_CALM) / 6.0, 0.0, 1.0)
	for k in STREAKS:
		var age := _time - _born[k]
		if age >= STREAK_LIFE or not _starts[k].is_finite():
			_born[k] = _time - (0.0 if _starts[k].is_finite() else _rng.randf() * STREAK_LIFE)
			age = _time - _born[k]
			# Start upwind so they blow across the view.
			var spot := centre + Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * STREAK_RANGE
			spot -= Vector2(flat.x, flat.z) * speed * STREAK_LIFE * 0.5
			var ground := map.surface_at(spot.x, spot.y)
			_starts[k] = Vector3(spot.x, maxf(ground, eye.y - 12.0) + _rng.randf_range(0.4, 7.0), spot.y)
		var at := _starts[k] + wind * age * 1.1
		var life := age / STREAK_LIFE
		var alpha := sin(life * PI) * 0.7 * fade
		multi.set_instance_transform(k, Transform3D(shown, at))
		multi.set_instance_color(k, Color(1.0, 1.0, 1.0, alpha))
