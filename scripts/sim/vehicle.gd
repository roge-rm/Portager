class_name Vehicle
extends CharacterBody3D

enum Kind { BIKE, GUNSHIP, BOMBER, TRANSPORT, TANK, SKIFF, DRAY }

const NAMES: Array[String] = ["Tern Sled", "Needlewing", "Cinder Kite", "Morrow Ferry", "Basalt Crawler", "Shoal Skiff", "Cairn Dray"]
const MAX_HEALTH: Array[float] = [135.0, 280.0, 325.0, 420.0, 550.0, 230.0, 600.0]
const SEATS: Array[int] = [1, 2, 2, 4, 2, 2, 2]
const SIZE: Array[Vector3] = [
	Vector3(1.8, 0.95, 3.5), Vector3(4.1, 1.5, 4.8), Vector3(5.4, 1.55, 5.3),
	Vector3(4.8, 2.1, 6.4), Vector3(3.8, 1.7, 4.9), Vector3(2.7, 1.1, 4.6),
	Vector3(3.2, 1.8, 5.4),
]
const SPEED: Array[float] = [52.0, 62.0, 52.0, 44.0, 29.0, 46.0, 21.0]
const ACCEL: Array[float] = [22.0, 30.0, 22.0, 19.0, 14.0, 15.0, 9.0]
const TURN: Array[float] = [3.0, 2.2, 1.55, 1.6, 2.0, 2.5, 1.3]
const MASS: Array[float] = [190.0, 550.0, 770.0, 1000.0, 1300.0, 380.0, 1700.0]
const WEAPONS: Array[int] = [-1, Weapon.TURRET, Weapon.MORTAR, -1, Weapon.DISC, -1, -1]
const MUZZLE: Array[Vector3] = [
	Vector3.ZERO, Vector3(0, 0.8, -1.1), Vector3(0, -0.65, -0.3),
	Vector3.ZERO, Vector3(0, 1.1, -0.55), Vector3.ZERO, Vector3.ZERO,
]
const ALTITUDE_LIMIT := 115.0
const CLIMB_SPEED := 15.0
const SINK_SPEED := 11.0
const BOARD_SPEED := 5.5
const HULL_LAYER := 64
## Aircraft drift with this share of the wind's speed.
const AIR_DRIFT := 0.5
## Ground vehicles can't drive into water deeper than this, in metres.
const FORD_DEPTH := 0.6
## The Skiff rides this far over the ground or water under its hull, and
## drifts with this share of the wind's speed while it's driven.
const HOVER_GAP := 0.5
const HOVER_DRIFT := 0.35
## Seconds a pad waits to make a new hull of each kind.
const RESPAWN: Array[float] = [12.0, 25.0, 40.0, 25.0, 40.0, 20.0, 45.0]
## The Dray unfolds in UNFOLD_TIME seconds and folds in FOLD_TIME. It can
## start to unfold below PARK_SPEED m/s on ground no steeper than PARK_NORMAL
## (normal y, about 18°) and no more than PARK_STEP metres uneven under its
## corners and station pad, about 10° nose up.
const UNFOLD_TIME := 4.0
const FOLD_TIME := 2.5
const PARK_SPEED := 0.6
const PARK_NORMAL := 0.95
const PARK_STEP := 1.2

var entity_id := 0
var team := 0
var kind := Kind.BIKE
var pad_id := 0
## Driver is seat zero. The gunship's second seat takes over the gun, and the
## Kite's and Skiff's second seats use their own weapon. The Skiff's rear seat
## can also catch a pass.
var crew: Array[int] = []
var health := 0.0
var yaw := 0.0
var gun_yaw := 0.0
var gun_pitch := 0.0
var cooldown := 0.0
var unattended := 0.0
var kick := Vector3.ZERO
var ram_until: Dictionary[int, int] = {}
## A Dray's fold, 0 folded and driving to 1 open as a station and spawn
## point, heading for 1 while opening. It can't drive until it's back at 0.
var fold := 0.0
var opening := false
## The station a Dray puts down when it's open, or 0.
var station_id := 0
var gun_mount: Node3D
## A Dray's parts that move as it unfolds, see VehicleLook.pose_dray().
var fold_look: Node3D
var _shown_fold := -1.0


func _ready() -> void:
	name = "Vehicle%d" % entity_id
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = HULL_LAYER
	collision_mask = Match.WORLD_LAYER | Match.ASSET_LAYER | HULL_LAYER | Match.enemy_fields(team)
	var collider := CollisionShape3D.new()
	var hull := BoxShape3D.new()
	hull.size = SIZE[kind]
	collider.shape = hull
	add_child(collider)
	gun_mount = VehicleLook.build(self)
	_pose()


func _process(_delta: float) -> void:
	if fold_look != null and fold != _shown_fold:
		_shown_fold = fold
		VehicleLook.pose_dray(self, fold)


static func ride_height(of_kind: int) -> float:
	if of_kind == Kind.SKIFF:
		return SIZE[of_kind].y * 0.5 + HOVER_GAP
	return SIZE[of_kind].y * 0.5 + (0.75 if of_kind == Kind.BIKE else 0.12)


## A hull from a neutral pad takes the team of whoever boards it while empty.
func set_team(value: int) -> void:
	if value == team:
		return
	team = value
	collision_mask = Match.WORLD_LAYER | Match.ASSET_LAYER | HULL_LAYER | Match.enemy_fields(team)
	VehicleLook.recolour(self)


func flies() -> bool:
	return kind in [Kind.GUNSHIP, Kind.BOMBER, Kind.TRANSPORT]


## True for the Skiff, which rides over water as well as ground.
func hovers() -> bool:
	return kind == Kind.SKIFF


## True for a Dray that's unfolded or on the way, which can't drive.
func parked() -> bool:
	return kind == Kind.DRAY and (fold > 0.0 or opening)


## True for a Dray open all the way: a working station and spawn point.
func open() -> bool:
	return kind == Kind.DRAY and fold >= 1.0 and opening


## Moves a Dray's fold on by one tick. True the tick it opens all the way.
func step_fold(delta: float) -> bool:
	if kind != Kind.DRAY:
		return false
	var was_open := fold >= 1.0
	if opening:
		fold = minf(fold + delta / UNFOLD_TIME, 1.0)
		return fold >= 1.0 and not was_open
	fold = maxf(fold - delta / FOLD_TIME, 0.0)
	return false


func weapon_seat() -> int:
	return 1 if kind == Kind.GUNSHIP and crew[1] != 0 else 0


func uses_personal_weapon(seat: int) -> bool:
	return seat > 0 and (kind != Kind.GUNSHIP or seat != weapon_seat())


func open_seat() -> int:
	return crew.find(0)


func empty() -> bool:
	return crew.count(0) == crew.size()


func seat_eye(seat: int) -> Vector3:
	var offset := Vector3(0.0, SIZE[kind].y * 0.52, -SIZE[kind].z * 0.2)
	if seat > 0 and kind == Kind.BOMBER:
		return global_transform * Vector3(0.0, SIZE[kind].y * 0.62, SIZE[kind].z * 0.44)
	if seat > 0 and kind == Kind.DRAY:
		# Stood up behind the cab, over the bed.
		return global_transform * Vector3(0.0, SIZE[kind].y * 0.95, -SIZE[kind].z * 0.08)
	if seat > 0 and kind == Kind.SKIFF:
		# Up on a ring, so the gunner sees over the fans.
		return global_transform * Vector3(0.0, SIZE[kind].y * 1.05, SIZE[kind].z * 0.27)
	if seat > 0:
		offset.x = 0.0 if kind == Kind.GUNSHIP else (1.0 if seat % 2 else -1.0) * SIZE[kind].x * 0.43
		offset.z = SIZE[kind].z * (0.2 if seat < 3 else 0.38)
	return global_transform * offset


## Where a Kite's bomb dropped now lands at height target_y, from the drop
## speed in VehicleFleet._fire, pushed by the wind in m/s.
func bomb_landing(target_y: float, wind := Vector3.ZERO) -> Vector3:
	var start := to_global(MUZZLE[Kind.BOMBER]) + Vector3.DOWN * 0.3
	var height := maxf(start.y - target_y, 0.0)
	var downward := 5.0 - minf(velocity.y, 0.0)
	var mortar := Weapon.all[Weapon.MORTAR]
	var fall := 2.0 * height / (sqrt(downward * downward + 2.0 * mortar.gravity * height) + downward)
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	return start + flat * 0.72 * fall + wind * mortar.wind * 0.5 * fall * fall


func distance_to_body(at: Vector3) -> float:
	var outside := (to_local(at).abs() - SIZE[kind] * 0.5).max(Vector3.ZERO)
	return outside.length()


func push(impulse: Vector3) -> void:
	kick = (kick + impulse / MASS[kind]).limit_length(15.0)


## load is extra mass in kg, like a towed flag. It takes a little off top
## speed and acceleration. An aircraft or a driven Skiff drifts with the wind
## (m/s), and a ground vehicle can't move along wall, a flat unit direction
## into deep water, or zero for none. floor_y is the ground, or the water for
## the Skiff. An aircraft can't climb past ceiling metres above floor_y, and
## sinks back to it if it's higher.
func drive(command: PlayerCommand, floor_y: float, delta: float, load := 0.0, wind := Vector3.ZERO, wall := Vector3.ZERO, ceiling := ALTITUDE_LIMIT) -> Vector3:
	var heft := sqrt(MASS[kind] / (MASS[kind] + load))
	var goal := Vector3.ZERO
	if command != null and parked():
		command = null
	if command != null:
		yaw = rotate_toward(yaw, command.yaw, TURN[kind] * delta)
		var normal := command.move.limit_length()
		var across := 0.7 if flies() else (0.35 if kind == Kind.BIKE else (0.45 if hovers() else 0.0))
		goal = Basis(Vector3.UP, yaw) * Vector3(normal.x * across, 0.0, -normal.y)
		goal *= SPEED[kind] * heft * (0.4 if normal.y < 0.0 else 1.0)
		if flies():
			goal += wind * AIR_DRIFT
		elif hovers():
			goal += wind * HOVER_DRIFT
	rotation.y = yaw
	var ground_band := ride_height(kind)
	var lift := clampf((floor_y + ground_band - position.y) * 9.0, -12.0, 20.0)
	if flies() and command != null:
		lift = maxf(0.0, lift)
		if command.has(PlayerCommand.JUMP):
			lift = maxf(-SINK_SPEED, (floor_y + ground_band - position.y) * 9.0)
		elif command.has(PlayerCommand.JET):
			lift = clampf((floor_y + ceiling - position.y) * 2.0, 0.0, CLIMB_SPEED)
		if position.y > floor_y + ceiling:
			lift = minf(lift, maxf(-SINK_SPEED, (floor_y + ceiling - position.y) * 2.0))
	var flat := Vector3(velocity.x, 0, velocity.z).move_toward(goal, ACCEL[kind] * heft * delta)
	if wall != Vector3.ZERO:
		flat -= wall * maxf(0.0, flat.dot(wall))
	velocity = flat + Vector3.UP * move_toward(velocity.y, lift, 36.0 * delta)
	velocity += kick * delta * 4.0
	kick = kick.move_toward(Vector3.ZERO, delta * 7.0)
	var incoming := velocity
	if velocity.length_squared() > 0.0004:
		move_and_slide()
	cooldown = maxf(0.0, cooldown - delta)
	return incoming


func aim(command: PlayerCommand, delta: float) -> void:
	var aim_yaw := yaw if kind == Kind.GUNSHIP and weapon_seat() == 0 else command.yaw
	gun_yaw = rotate_toward(gun_yaw, aim_yaw, 3.5 * delta)
	gun_pitch = move_toward(gun_pitch, clampf(command.pitch, -0.9, 0.85), 3.5 * delta)
	_pose()


func _pose() -> void:
	rotation.y = yaw
	if gun_mount != null:
		gun_mount.rotation = Vector3(gun_pitch, gun_yaw - yaw, 0.0)


func get_state() -> Dictionary:
	return {
		"id": entity_id, "pad": pad_id, "team": team, "kind": kind, "position": position,
		"velocity": velocity, "yaw": yaw, "crew": crew.duplicate(), "health": health,
		"gun_yaw": gun_yaw, "gun_pitch": gun_pitch, "cooldown": cooldown,
		"unattended": unattended, "kick": kick, "ram_until": ram_until.duplicate(),
		"fold": fold, "opening": opening, "station": station_id,
	}


func set_state(state: Dictionary) -> void:
	position = state.position
	velocity = state.velocity
	set_team(state.team)
	yaw = state.yaw
	crew.assign(state.crew)
	health = state.health
	gun_yaw = state.gun_yaw
	gun_pitch = state.gun_pitch
	cooldown = state.cooldown
	unattended = state.unattended
	kick = state.kick
	ram_until.assign(state.get("ram_until", {}))
	fold = state.get("fold", 0.0)
	opening = state.get("opening", false)
	station_id = state.get("station", 0)
	_pose()
