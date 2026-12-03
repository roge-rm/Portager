class_name FirstPersonCamera
extends Camera3D

## Sits at a soldier's eyes each frame, with the weapon in view. While the
## soldier is dead it pulls back and looks down at the body. Aboard a
## vehicle, the view follows the rendered hull.

## Chase cameras on vehicles keep this view whatever the setting.
const VEHICLE_FOV := 75.0

var soldier: Soldier:
	set(value):
		soldier = value
		view_model.soldier = value
var view_model := ViewModel.new()
## Degrees added to the field of view by speed, eased.
var _widen := 0.0


func _init() -> void:
	name = "FirstPersonCamera"
	fov = Settings.fov
	near = 0.05
	far = 700.0
	cull_mask = 0xFFFFF & ~Soldier.OWN_BODY_LAYER
	add_child(view_model)


func _ready() -> void:
	if soldier != null and soldier.game != null:
		soldier.game.vehicle_crashed.connect(_on_vehicle_crashed)


func _on_vehicle_crashed(driver_id: int, _at: Vector3, loss: float) -> void:
	if soldier != null and driver_id == soldier.entity_id:
		v_offset = minf(v_offset, -clampf(loss * 0.003, 0.012, 0.15))


func _process(delta: float) -> void:
	v_offset = move_toward(v_offset, 0.0, delta * 0.65)
	if soldier == null:
		return
	var wide := 0.0
	if SpeedFx.applies(soldier):
		wide = SpeedFx.widening(soldier.horizontal_speed(), Settings.speed_effects)
	_widen = SpeedFx.ease_to(_widen, wide, delta)
	view_model.base_fov = Settings.fov
	if soldier.dead:
		fov = Settings.fov
		cull_mask = 0xFFFFF
		var back := Basis(Vector3.UP, soldier.yaw) * Vector3(0.0, 3.0, 4.0)
		var at := soldier.global_position + back
		look_at_from_position(at, soldier.global_position + Vector3.UP * 0.4)
	else:
		cull_mask = 0xFFFFF & ~Soldier.OWN_BODY_LAYER
		var eye := soldier.eye_transform()
		var hull: Vehicle = soldier.game.fleet.hulls.get(soldier.vehicle_id) if soldier.game != null else null
		if hull != null:
			# Online the hull moves between snapshots. The rider's position
			# still comes from the last snapshot.
			eye.origin = hull.seat_eye(soldier.vehicle_seat)
		if hull == null or hull.uses_personal_weapon(soldier.vehicle_seat):
			global_transform = eye
			fov = Settings.fov + _widen
		else:
			fov = VEHICLE_FOV
			var zoom := Vehicle.SIZE[hull.kind].z * 1.16
			var start := hull.global_position + Vector3.UP * Vehicle.SIZE[hull.kind].y * 0.72
			var flat := Basis(Vector3.UP, soldier.yaw)
			var at := start + flat * Vector3(0, 2.1 + zoom * 0.22, zoom + 2.2)
			var hit := soldier.game.world_ray(start, at, Match.WORLD_LAYER)
			if not hit.is_empty():
				at = (hit.position as Vector3).move_toward(start, 0.2)
			look_at_from_position(at, eye.origin - eye.basis.z * 110.0)
