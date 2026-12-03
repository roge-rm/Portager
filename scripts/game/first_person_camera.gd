class_name FirstPersonCamera
extends Camera3D

## Sits at a soldier's eyes each frame, with the weapon in view. While the
## soldier is dead it stays near the body and turns to the killer for a
## moment, then back to the body. Aboard a vehicle, the view follows the
## rendered hull.

## Chase cameras on vehicles keep this view whatever the setting.
const VEHICLE_FOV := 75.0

var soldier: Soldier:
	set(value):
		soldier = value
		view_model.soldier = value
var view_model := ViewModel.new()
## Degrees added to the field of view by speed, eased.
var _widen := 0.0
## The death view: who killed the soldier (0 for nobody to look at), with what,
## the last place seen, and seconds since. Camera and HUD only.
var _killer_id := 0
var _killer_weapon := 0
var _killer_at := Vector3.ZERO
var _since_death := 0.0
## How far the camera has turned from the body to the killer, 0 to 1.
var _turn := 0.0

## Seconds to turn to the killer or back, and to hold on them.
const TURN_TIME := 0.3
const HOLD_TIME := 2.0
## Where the camera sits for the body view, relative to the body.
const BODY_VIEW := Vector3(0.0, 2.6, 3.2)
## While on the killer: metres up and sideways from the body, how far down the
## screen the killer sits, and the zoom limits.
const SIDE_UP := 2.5
const SIDE_OVER := 1.5
const KILLER_SCREEN_Y := 0.63
const SOLDIER_HEIGHT := 1.8
const ZOOM_MIN := 25.0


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
		soldier.game.killed.connect(_on_killed)


func _on_vehicle_crashed(driver_id: int, _at: Vector3, loss: float) -> void:
	if soldier != null and driver_id == soldier.entity_id:
		v_offset = minf(v_offset, -clampf(loss * 0.003, 0.012, 0.15))


func _on_killed(victim_id: int, killer_id: int, weapon_slot: int) -> void:
	_killer_id = 0
	_turn = 0.0
	if soldier == null or victim_id != soldier.entity_id or killer_id == victim_id:
		return
	if weapon_slot == Weapon.FALL_IMPACT or killer_id == 0:
		return
	_killer_id = killer_id
	_killer_weapon = weapon_slot
	_since_death = 0.0
	_killer_at = _killer_position()


## Where the killer is now, or where they were last seen. A soldier in a
## vehicle is where the hull is. Online the soldiers and hulls sit where the
## replica draws them.
func _killer_position() -> Vector3:
	var game := soldier.game
	var who := game.soldier(_killer_id)
	if who != null:
		var hull: Vehicle = game.fleet.hulls.get(who.vehicle_id)
		if hull != null:
			return hull.global_position + Vector3.UP * Vehicle.SIZE[hull.kind].y * 0.5
		return who.global_position + Vector3.UP * 1.0
	var machine := game.asset(_killer_id)
	if machine != null:
		return machine.global_position + Vector3.UP * 0.8
	return _killer_at


## True while the death view is on the killer, for the HUD.
func on_killer() -> bool:
	return soldier != null and soldier.dead and _killer_id != 0 and _since_death < HOLD_TIME


## The HUD's line for the killer: name, weapon and health left. A base asset
## has no health.
func killer_line() -> String:
	if not on_killer():
		return ""
	var game := soldier.game
	var weapon := ""
	if _killer_weapon >= 0 and _killer_weapon < Weapon.all.size():
		weapon = Weapon.all[_killer_weapon].name.to_lower()
	elif _killer_weapon == Weapon.VEHICLE_IMPACT:
		weapon = "vehicle impact"
	var who := game.soldier(_killer_id)
	if who != null:
		var words := who.display_name
		if not weapon.is_empty():
			words += " · " + weapon
		return "%s · %d health" % [words, ceili(who.health)]
	var machine := game.asset(_killer_id)
	var label := BaseAsset.NAMES[machine.kind] if machine != null else "Turret"
	return label if weapon.is_empty() else "%s · %s" % [label, weapon]


## The camera's place and aim while dead.
func _dead_view(delta: float) -> void:
	var body := soldier.global_position
	var behind := body + Basis(Vector3.UP, soldier.yaw) * BODY_VIEW
	var body_aim := body + Vector3.UP * 0.4
	var target := 0.0
	if _killer_id != 0:
		_since_death += delta
		if on_killer():
			_killer_at = _killer_position()
			target = 1.0
	_turn = move_toward(_turn, target, delta / TURN_TIME)
	if _killer_id != 0 and target == 0.0 and _turn == 0.0:
		_killer_id = 0
	var weight := ease(_turn, -2.0)
	var at := behind
	var to := Vector3.ZERO
	var zoom := Settings.fov
	if weight > 0.0:
		var game := soldier.game
		var flat := Vector3(_killer_at.x - body.x, 0.0, _killer_at.z - body.z)
		var heading := flat.normalized() if flat.length() > 0.5 else -Basis(Vector3.UP, soldier.yaw).z
		# Up and to one side of the body, so it stays out of the way of the
		# line to the killer. A wall pulls the camera in.
		var side := body + Vector3.UP * SIDE_UP + heading.cross(Vector3.UP) * SIDE_OVER
		var wall := game.world_ray(body + Vector3.UP, side, Match.WORLD_LAYER)
		if not wall.is_empty():
			side = (wall.position as Vector3).move_toward(body + Vector3.UP, 0.3)
		at = behind.lerp(side, weight)
		# A soldier fills about a sixth of the screen height, between
		# ZOOM_MIN and the field of view setting.
		var distance := maxf(at.distance_to(_killer_at), 1.0)
		var tight := rad_to_deg(2.0 * atan(SOLDIER_HEIGHT * 3.0 / distance))
		zoom = clampf(tight, minf(ZOOM_MIN, Settings.fov), Settings.fov)
		fov = lerpf(Settings.fov, zoom, weight)
		# Aim above the killer so they sit KILLER_SCREEN_Y of the way down.
		var lift := at.distance_to(_killer_at) * (KILLER_SCREEN_Y - 0.5) * 2.0 * tan(deg_to_rad(fov) * 0.5)
		to = _killer_at + Vector3.UP * lift
	else:
		fov = Settings.fov
	global_position = at
	var from := Basis.looking_at(body_aim - at, Vector3.UP)
	global_basis = from.slerp(Basis.looking_at(to - at, Vector3.UP), weight) if weight > 0.0 else from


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
		_dead_view(delta)
	else:
		_killer_id = 0
		_turn = 0.0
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
