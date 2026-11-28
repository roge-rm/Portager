class_name Flag
extends RigidBody3D

## A team's flag. At home it sits on its stand, carried it follows the soldier
## holding it, and dropped it's a physics body that keeps the carrier's
## velocity and tumbles to rest. The match decides which state it's in, only on
## physics ticks, and moves it while it's home or carried.

enum Mode { HOME, CARRIED, DROPPED }

const POLE := 4.0
const CLOTH := Vector2(2.0, 1.2)
## Mass in kg added to whoever carries it, unless the match is Classic flag.
const CARGO_MASS := MovementTuning.CARGO_MASS
## A pass: launch speed in m/s, how far above the aim it leaves in radians,
## and the share of the thrower's velocity it keeps. Tuned so a pass aimed
## level or a little up lands 25 to 40 m away.
const PASS_SPEED := 21.0
const PASS_LIFT := 0.4
const PASS_INHERIT := 0.5
## Seconds a thrown flag can be caught by the thrower's team, and how close
## to a body counts, in metres.
const CATCH_WINDOW := 3.0
const CATCH_RANGE := 2.5
## Seconds after a throw before the thrower can catch it again.
const RECATCH_LOCK := 1.0
## A teammate this close in front of you, in metres, gets it handed straight over.
const SWAP_RANGE := 3.0
## Ticks after a pass in which a capture by its catcher credits the passer.
const ASSIST_TICKS := 20 * 60
## Gravity and damping a thrown flag flies with, for working out where a
## pass lands: the project's gravity and its own damping plus the default.
const FLIGHT_GRAVITY := 9.8
const FLIGHT_DAMP := 0.25
## Height of its middle above the thrower's feet as it leaves.
const RELEASE_HEIGHT := POLE * 0.5 + 0.1

var entity_id := 0
var team := 0
var mode := Mode.HOME
var carrier_id := 0
## Seconds until a dropped flag goes home.
var return_in := 0.0
## Where its stand holds it.
var home := Vector3.ZERO
## Who threw it and seconds since, while it's a pass in flight, else 0.
var passer_id := 0
var flight_age := 0.0
## The last pass: who threw it, who caught it, and the tick a capture by the
## catcher stops crediting the passer. 0 and -1 with none.
var assist_by := 0
var assist_to := 0
var assist_until := -1
var observer: Soldier

## The position at the start of the tick, for bot threads. See Soldier.at().
var _seen_pos := Vector3.ZERO
var _seen_vel := Vector3.ZERO
var _beam: MeshInstance3D
var _beam_material: StandardMaterial3D


func _init() -> void:
	collision_layer = 0
	collision_mask = Match.WORLD_LAYER | Match.ASSET_LAYER
	mass = 2.0
	continuous_cd = true
	linear_damp = 0.15
	angular_damp = 2.5
	var surface := PhysicsMaterial.new()
	surface.friction = 0.8
	surface.bounce = 0.25
	physics_material_override = surface
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.2
	capsule.height = POLE
	shape.shape = capsule
	add_child(shape)


func _ready() -> void:
	name = "Flag%d" % entity_id
	_set_mask()
	var colour := Palette.team(team)
	# Pole, cloth in the full team colour with a pale band across it, and a
	# ball on top, as one mesh. The band keeps it clear of its own base.
	var cloth_at := Vector3(CLOTH.x * 0.5 + 0.05, POLE * 0.5 - CLOTH.y * 0.5 - 0.1, 0.0)
	var pale := Color(0.96, 0.94, 0.88, 0.0)
	var team_part := Color(1.0, 1.0, 1.0, 1.0)
	var view := MeshInstance3D.new()
	view.name = "Look"
	view.mesh = _look_mesh(cloth_at, pale, team_part)
	view.material_override = Cel.material(Color.WHITE, 1.0, true, true, false, true)
	add_child(view)
	Cel.set_team(view, colour)
	# An upright beam of light that stays vertical however the flag lies.
	_beam_material = StandardMaterial3D.new()
	_beam_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beam_material.disable_fog = true
	_beam_material.albedo_color = Color(colour.r, colour.g, colour.b, 0.2)
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 1.0
	cylinder.bottom_radius = 1.0
	cylinder.height = 1.0
	cylinder.radial_segments = 12
	cylinder.rings = 1
	cylinder.cap_top = false
	cylinder.cap_bottom = false
	_beam = MeshInstance3D.new()
	_beam.mesh = cylinder
	_beam.material_override = _beam_material
	_beam.top_level = true
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam)
	_update_beam()


func _process(_delta: float) -> void:
	_update_beam()


static var _look_meshes: Dictionary[String, ArrayMesh] = {}


static func _look_mesh(cloth_at: Vector3, pale: Color, team_part: Color) -> ArrayMesh:
	if not _look_meshes.has("flag"):
		_look_meshes["flag"] = Cel.merged([
			[Cel.cylinder(0.07, 0.1, POLE), Transform3D.IDENTITY, pale],
			[Cel.box(Vector3(CLOTH.x, CLOTH.y, 0.06)), Transform3D(Basis.IDENTITY, cloth_at), team_part],
			[Cel.box(Vector3(CLOTH.x * 0.98, CLOTH.y * 0.22, 0.08)), Transform3D(Basis.IDENTITY, cloth_at), pale],
			[Cel.sphere(0.2, 0.4), Transform3D(Basis.IDENTITY, Vector3(0.0, POLE * 0.5 + 0.1, 0.0)), team_part],
		])
	return _look_meshes["flag"]


## A thin faint beam while it's home, a wide bright one when it's away, so it
## can be found from across the map.
func _update_beam() -> void:
	_beam.visible = not is_instance_valid(observer) or observer.game.tactical_flag_visible(observer, self)
	if not _beam.visible:
		return
	var away := mode != Mode.HOME
	var radius := 0.9 if away else 0.35
	var height := 400.0 if away else 70.0
	_beam_material.albedo_color.a = 0.4 if away else 0.3
	var base := global_position
	_beam.global_transform = Transform3D(Basis.from_scale(Vector3(radius, height, radius)), base + Vector3.UP * (height * 0.5 - 1.0))


## Copies the position and velocity for bot threads. Main thread only.
func take_snapshot() -> void:
	_seen_pos = global_position
	_seen_vel = Vector3.ZERO if freeze else linear_velocity


## The position, from the snapshot in the bot phase. Off it, main thread only.
func at() -> Vector3:
	if Soldier.use_snapshot:
		return _seen_pos
	assert(OS.get_thread_caller_id() == OS.get_main_thread_id(), "a node read off the main thread")
	return global_position


## The velocity, from the snapshot in the bot phase, like at().
func vel() -> Vector3:
	if Soldier.use_snapshot:
		return _seen_vel
	assert(OS.get_thread_caller_id() == OS.get_main_thread_id(), "a node read off the main thread")
	return Vector3.ZERO if freeze else linear_velocity


## Where the match holds it to the soldier carrying it: on their back.
func hold_on(who: Soldier) -> void:
	var basis := Basis(Vector3.UP, who.yaw)
	global_transform = Transform3D(basis, who.global_position + Vector3.UP * (POLE * 0.5 - 0.3) + basis * Vector3(0.0, 0.0, 0.45))


func send_home() -> void:
	mode = Mode.HOME
	carrier_id = 0
	return_in = 0.0
	passer_id = 0
	flight_age = 0.0
	clear_assist()
	_freeze_at(Transform3D(Basis.IDENTITY, home))


func _freeze_at(where: Transform3D) -> void:
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = where


## Lets go of the flag at the carrier's speed with a bit of random spin from
## the match's numbers.
func drop(velocity: Vector3, spin: Vector3, time: float) -> void:
	mode = Mode.DROPPED
	carrier_id = 0
	return_in = time
	passer_id = 0
	flight_age = 0.0
	clear_assist()
	freeze = false
	linear_velocity = velocity
	angular_velocity = spin


## Lets go of it as a pass from `where`, catchable for CATCH_WINDOW.
func throw(where: Transform3D, velocity: Vector3, spin: Vector3, time: float, by: int) -> void:
	global_transform = where
	drop(velocity, spin, time)
	passer_id = by
	flight_age = 0.0


## True while it's a pass its thrower's team can still catch.
func in_flight() -> bool:
	return mode == Mode.DROPPED and passer_id != 0 and flight_age < CATCH_WINDOW


func clear_assist() -> void:
	assist_by = 0
	assist_to = 0
	assist_until = -1


## The velocity a pass leaves with for a look and the thrower's velocity.
static func pass_velocity(yaw: float, pitch: float, carrier_velocity: Vector3) -> Vector3:
	var lift := clampf(pitch + PASS_LIFT, -1.2, 1.3)
	return Basis.from_euler(Vector3(lift, yaw, 0.0)) * Vector3.FORWARD * PASS_SPEED + carrier_velocity * PASS_INHERIT


## Where a flag leaving `from` at `velocity` comes down through height
## floor_y, stepping its flight at 30 Hz for up to 4 s.
static func fall_point(from: Vector3, velocity: Vector3, floor_y: float) -> Vector3:
	var at := from
	var v := velocity
	var dt := 1.0 / 30.0
	for _step in 120:
		v.y -= FLIGHT_GRAVITY * dt
		v *= maxf(1.0 - FLIGHT_DAMP * dt, 0.0)
		var next := at + v * dt
		if next.y <= floor_y and v.y < 0.0:
			var share := (at.y - floor_y) / maxf(at.y - next.y, 0.001)
			return at.lerp(next, clampf(share, 0.0, 1.0))
		at = next
	return at


## The yaw and pitch that pass from a thrower's feet at `from` to land near
## `to`, aimed at its middle height. A plain search over pitch, then yaw
## nudged for the sideways speed it inherits.
static func pass_aim(from: Vector3, to: Vector3, carrier_velocity: Vector3) -> Vector2:
	var start := from + Vector3.UP * RELEASE_HEIGHT
	var floor_y := to.y + 1.0
	var flat := Vector2(to.x - from.x, to.z - from.z)
	var yaw := atan2(-flat.x, -flat.y)
	var best_pitch := 0.0
	for _attempt in 2:
		var best_miss := INF
		for k in 33:
			var pitch := -0.6 + k * 0.05
			var landing := fall_point(start, pass_velocity(yaw, pitch, carrier_velocity), floor_y)
			var miss := Vector2(landing.x - to.x, landing.z - to.z).length()
			if miss < best_miss:
				best_miss = miss
				best_pitch = pitch
		var landing := fall_point(start, pass_velocity(yaw, best_pitch, carrier_velocity), floor_y)
		var went := Vector2(landing.x - from.x, landing.z - from.z)
		if went.length() > 1.0 and flat.length() > 1.0:
			yaw += wrapf(flat.angle() - went.angle(), -PI, PI) * -1.0
	return Vector2(wrapf(yaw, -PI, PI), best_pitch)


## It collides with the world, base assets and the other team's force
## fields, like its own team's soldiers.
func _set_mask() -> void:
	collision_mask = Match.WORLD_LAYER | Match.ASSET_LAYER | Match.enemy_fields(team)


func get_state() -> Dictionary:
	return {
		"kind": "flag",
		"id": entity_id,
		"team": team,
		"mode": mode,
		"carrier": carrier_id,
		"return_in": return_in,
		"home": home,
		"passer": passer_id,
		"flight_age": flight_age,
		"assist_by": assist_by,
		"assist_to": assist_to,
		"assist_until": assist_until,
		"position": global_position,
		"rotation": global_transform.basis.get_rotation_quaternion(),
		"velocity": linear_velocity,
		"spin": angular_velocity,
		"sleeping": sleeping,
	}


func set_state(state: Dictionary) -> void:
	entity_id = state.id
	team = state.team
	mode = state.mode
	carrier_id = state.carrier
	return_in = state.return_in
	home = state.home
	passer_id = state.get("passer", 0)
	flight_age = state.get("flight_age", 0.0)
	assist_by = state.get("assist_by", 0)
	assist_to = state.get("assist_to", 0)
	assist_until = state.get("assist_until", -1)
	_set_mask()
	var where := Transform3D(Basis(state.rotation as Quaternion), state.position)
	if mode == Mode.DROPPED:
		freeze = false
		global_transform = where
		linear_velocity = state.velocity
		angular_velocity = state.spin
		sleeping = state.sleeping
	else:
		_freeze_at(where)
