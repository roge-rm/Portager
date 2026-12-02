class_name LocalInput
extends Node

## Turns keyboard and mouse, gamepad and touch into PlayerCommands for the
## local soldier, and keeps track of which kind of device was used last so the
## touch controls show only when you're using touch. Look speeds, invert
## look, gyro, aim assist, auto ski and auto fire come from Settings each
## tick, so changes apply at once. Gyro aim and aim assist only change the
## yaw and pitch sent.

enum Device { KEYBOARD, GAMEPAD, TOUCH }

signal device_changed(device: Device)
## Esc, the gamepad's Start or the touch pause button, with the order menu shut.
signal pause_requested
## I, B or the gamepad's Back, for the loadout screen.
signal loadout_requested

## Radians per mouse pixel.
@export var mouse_sensitivity := 0.0025
## Radians per second at full right stick.
@export var stick_look_speed := 3.2
## Radians per pixel of touch drag.
@export var touch_sensitivity := 0.006
## Gyro turn rates below this, in radians per second, are drift and ignored.
const GYRO_DEAD_ZONE := 0.04
## Gravity across the screen past this, in m/s², says which way up the phone is.
const GYRO_UPRIGHT := 3.0
## Guns auto fire works with.
const AUTO_FIRE_WEAPONS := [Weapon.CHAINGUN, Weapon.BLASTER]

var device := Device.KEYBOARD
var source := Source.new()
var touch: TouchControls
## The soldier these commands drive, read for auto ski.
var soldier: Soldier
## The order menu, which the number keys and D-pad drive while it's open.
var menu: OrderMenu
var _mouse_look := Vector2.ZERO
## Weapon switches pressed since the last command, sent one tick each.
var _next_presses := 0
var _prev_presses := 0
var _slot_wanted := -1
## A grenade throw, mine or pass pressed since the last command, sent for one tick.
## Taken from events rather than held state, so the D-pad picking from the
## open order menu doesn't also throw.
var _grenade_pending := false
var _mine_pending := false
var _pass_pending := false
## An order picked from the menu, sent in the next command.
var _order := 0
var _order_arg := 0
var _order_point := Vector2.ZERO
## A loadout picked on the loadout screen, sent in the next command.
var _loadout: Dictionary = {}
## A respawn spot picked while dead (see PlayerCommand.spawn), or -1. It's
## sent in each command and shown until the soldier is alive again, as online
## the soldier's spawn_hull only takes it when a snapshot comes back.
var _spawn := -1
## While true, as when the loadout screen is open, commands only keep looking
## where they were and carry orders and loadouts.
var held_off := false
var hold_respawn := false
## Read each tick for gyro aim: the turn rate in radians per second and the
## gravity, both in the screen's frame. Tests swap in their own.
var read_gyro: Callable = Input.get_gyroscope
var read_gravity: Callable = Input.get_gravity
## True while the phone's screen frame reads upside down, see gyro_look().
var _gyro_flipped := false
var assist := AimAssist.new()


## The CommandSource the match asks each tick.
class Source:
	extends CommandSource
	var input: LocalInput

	func make_command(delta: float) -> PlayerCommand:
		return input.make_command(delta)


func _init() -> void:
	name = "LocalInput"
	source.input = self
	if DisplayServer.is_touchscreen_available() and OS.has_feature("mobile"):
		device = Device.TOUCH


func _input(event: InputEvent) -> void:
	var used := -1
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		used = Device.TOUCH
	elif event is InputEventKey or event is InputEventMouseButton:
		if event.device != InputEvent.DEVICE_ID_EMULATION:
			used = Device.KEYBOARD
	elif event is InputEventMouseMotion:
		if event.device != InputEvent.DEVICE_ID_EMULATION and event.relative.length() > 2.0:
			used = Device.KEYBOARD
	elif event is InputEventJoypadButton:
		used = Device.GAMEPAD
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.4:
		used = Device.GAMEPAD
	if used != -1 and used != device:
		set_device(used)


## Sends an order or team call with the next command.
func queue_order(order: int, arg: int, point := Vector2.ZERO) -> void:
	_order = order
	_order_arg = arg
	_order_point = point


## Sends the loadout you want with the next command: worn at once on a
## station, otherwise at your next respawn.
func want_loadout(loadout: Loadout) -> void:
	_loadout = loadout.to_dict()


## Picks the next place to respawn while dead: the base, then each of the
## team's open Cairn Drays.
func cycle_spawn() -> void:
	if soldier == null or soldier.game == null or not soldier.dead:
		return
	var options: Array[int] = [0]
	for hull in soldier.game.spawn_drays(soldier.team):
		options.append(hull.entity_id)
	var now := options.find(spawn_choice())
	_spawn = options[(now + 1) % options.size()]


## Where the soldier will respawn now: an open Dray's hull id, or 0 for the
## base. A pick the server hasn't agreed to yet counts.
func spawn_choice() -> int:
	if soldier == null or soldier.game == null:
		return 0
	var wanted := _pending_spawn()
	if wanted < 0:
		wanted = soldier.spawn_hull
	return wanted if soldier.game.spawn_dray(soldier.team, wanted) != null else 0


## The pick made while dead, or -1. It's dropped once it's no longer an
## open Dray or once the soldier is alive again. It's kept after the soldier
## has it, since a snapshot can bring back an earlier pick.
func _pending_spawn() -> int:
	if _spawn < 0:
		return -1
	if soldier == null or soldier.game == null or not soldier.dead or (_spawn != 0 and soldier.game.spawn_dray(soldier.team, _spawn) == null):
		_spawn = -1
	return _spawn


## V and the D-pad up open the menu; while it's open the number keys pick from
## it and the D-pad moves through it. True if the event was the menu's.
func _menu_input(event: InputEvent) -> bool:
	if menu == null:
		return false
	var pad := event as InputEventJoypadButton
	if pad != null and pad.pressed:
		if not menu.visible:
			if pad.button_index == JOY_BUTTON_DPAD_UP:
				menu.open()
				return true
			return false
		match pad.button_index:
			JOY_BUTTON_DPAD_UP:
				menu.move(-1)
			JOY_BUTTON_DPAD_DOWN:
				menu.move(1)
			JOY_BUTTON_DPAD_RIGHT:
				menu.pick_selected()
			JOY_BUTTON_DPAD_LEFT:
				menu.back()
			_:
				return false
		return true
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return false
	if key.physical_keycode == KEY_V:
		menu.toggle()
		return true
	if not menu.visible:
		return false
	if key.physical_keycode >= KEY_1 and key.physical_keycode <= KEY_9:
		menu.pick(key.physical_keycode - KEY_1)
		return true
	if key.physical_keycode == KEY_0 and menu.entries().size() >= 10:
		menu.pick(9)
		return true
	if key.physical_keycode == KEY_ESCAPE or key.physical_keycode == KEY_BACKSPACE:
		menu.back()
		return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if not held_off and _menu_input(event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("next_weapon"):
		_next_presses += 1
	elif event.is_action_pressed("prev_weapon"):
		_prev_presses += 1
	elif event.is_action_pressed("weapon_1"):
		_slot_wanted = 0
	elif event.is_action_pressed("weapon_2"):
		_slot_wanted = 1
	elif event.is_action_pressed("weapon_3"):
		_slot_wanted = 2
	elif event.is_action_pressed("weapon_4"):
		_slot_wanted = 3
	elif event.is_action_pressed("loadout"):
		loadout_requested.emit()
	elif event.is_action_pressed("use") and soldier != null and soldier.dead:
		cycle_spawn()
	elif event.is_action_pressed("grenade"):
		_grenade_pending = true
	elif event.is_action_pressed("mine"):
		_mine_pending = true
	elif event.is_action_pressed("pass"):
		_pass_pending = true
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		pause_requested.emit()
	elif event is InputEventMouseButton and event.pressed and event.device != InputEvent.DEVICE_ID_EMULATION:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not DisplayServer.get_name() == "headless":
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_mouse_look += event.screen_relative


func set_device(value: Device) -> void:
	device = value
	if device == Device.TOUCH and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	device_changed.emit(device)


func make_command(delta: float) -> PlayerCommand:
	var command := PlayerCommand.new()
	var mouse := -_mouse_look * mouse_sensitivity * Settings.look_mouse
	_mouse_look = Vector2.ZERO
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	# Squared response, finer near the middle of the stick.
	var look := -stick * stick.abs() * stick_look_speed * Settings.look_pad * delta
	if touch != null:
		look -= touch.take_look() * touch_sensitivity * Settings.look_touch
	if Settings.invert_look:
		mouse.y = -mouse.y
		look.y = -look.y
	var gyro := Vector2.ZERO
	var aim: AimAssist.Aim = null
	if held_off:
		mouse = Vector2.ZERO
		look = Vector2.ZERO
	else:
		if device == Device.TOUCH and Settings.gyro > 0.0 and (menu == null or not menu.visible):
			gyro = gyro_look(read_gyro.call(), read_gravity.call(), delta)
		var on_foot := soldier == null or soldier.vehicle_id == 0
		if device != Device.KEYBOARD and on_foot and (Settings.aim_assist > 0 or _auto_fire_ready()):
			aim = assist.find(soldier, source.yaw, source.pitch)
		if aim != null and Settings.aim_assist > 0:
			look *= AimAssist.slowdown(aim, Settings.aim_assist)
	var turn := mouse + look + gyro
	source.yaw = wrapf(source.yaw + turn.x, -PI, PI)
	source.pitch = clampf(source.pitch + turn.y, -Soldier.PITCH_LIMIT, Soldier.PITCH_LIMIT)
	# The pull only works while you move or look, so it never aims for you.
	if aim != null and Settings.aim_assist > 0 and (turn != Vector2.ZERO or _moving()):
		var pulled := AimAssist.pull(source.yaw, source.pitch, aim, AimAssist.PULL[Settings.aim_assist] * delta)
		source.yaw = wrapf(pulled.x, -PI, PI)
		source.pitch = clampf(pulled.y, -Soldier.PITCH_LIMIT, Soldier.PITCH_LIMIT)
	command.yaw = source.yaw
	command.pitch = source.pitch
	command.order = _order
	command.order_arg = _order_arg
	command.order_point = _order_point
	_order = 0
	_order_arg = 0
	command.loadout = _loadout
	_loadout = {}
	command.spawn = _pending_spawn()
	command.hold_respawn = hold_respawn
	if held_off:
		_next_presses = 0
		_prev_presses = 0
		_slot_wanted = -1
		_grenade_pending = false
		_mine_pending = false
		_pass_pending = false
		if touch != null:
			touch.take_pulses()
		return command

	if device == Device.TOUCH:
		# Touches also make pretend mouse clicks, which mustn't fire.
		if touch != null:
			command.move = touch.stick
			command.buttons = touch.buttons | touch.take_pulses()
			# Holding the touch jump button skis, except with two thumbs,
			# where JUMP is a flick and skiing is automatic.
			if command.buttons & PlayerCommand.JUMP and not TouchControls.two_thumbs():
				command.buttons |= PlayerCommand.SKI
		if aim != null and _auto_fire_ready() and aim_on(aim) and _shot_clear(aim.target_id):
			command.buttons |= PlayerCommand.FIRE
		_auto_ski(command, TouchControls.two_thumbs())
		return command
	command.weapon = _slot_wanted
	_slot_wanted = -1
	if _next_presses > 0:
		command.buttons |= PlayerCommand.NEXT_WEAPON
		_next_presses -= 1
	elif _prev_presses > 0:
		command.buttons |= PlayerCommand.PREV_WEAPON
		_prev_presses -= 1
	if _grenade_pending:
		command.buttons |= PlayerCommand.GRENADE
		_grenade_pending = false
	if _mine_pending:
		command.buttons |= PlayerCommand.MINE
		_mine_pending = false
	if _pass_pending:
		command.buttons |= PlayerCommand.PASS
		_pass_pending = false
	command.move = Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	for pair: Array in [["fire", PlayerCommand.FIRE], ["jump", PlayerCommand.JUMP], ["jet", PlayerCommand.JET], ["use", PlayerCommand.USE], ["deploy", PlayerCommand.DEPLOY], ["board", PlayerCommand.BOARD], ["ski", PlayerCommand.SKI]]:
		if Input.is_action_pressed(pair[0]):
			command.buttons |= pair[1]
	_auto_ski(command)
	return command


## Yaw and pitch to add for a gyro turn rate over delta seconds. With the
## screen's x right, y up and z out of it, turning about y is yaw and about x
## is pitch. Godot turns the sensor into the screen's frame but can miss a
## flip from one landscape to the other, so gravity pointing up the screen
## means the frame is upside down and both turns change sign.
func gyro_look(rate: Vector3, gravity: Vector3, delta: float) -> Vector2:
	if absf(gravity.y) > GYRO_UPRIGHT:
		_gyro_flipped = gravity.y > 0.0
	var turn := Vector2(rate.y, rate.x)
	# A soft dead zone, so turns just past it start from nothing.
	var size := turn.length()
	if size <= GYRO_DEAD_ZONE:
		return Vector2.ZERO
	turn *= (size - GYRO_DEAD_ZONE) / size
	if _gyro_flipped:
		turn = -turn
	if Settings.invert_gyro:
		turn.y = -turn.y
	return turn * Settings.gyro * delta


## Whether the move stick or keys are pushed, for the aim assist pull.
func _moving() -> bool:
	if device == Device.TOUCH:
		return touch != null and touch.stick.length() > 0.1
	return Input.get_vector("move_left", "move_right", "move_back", "move_forward").length() > 0.1


## Whether auto fire could fire now: on, on touch, alive on foot with the
## chaingun or blaster.
func _auto_fire_ready() -> bool:
	if not Settings.auto_fire or device != Device.TOUCH or soldier == null or soldier.dead or soldier.vehicle_id != 0:
		return false
	return AUTO_FIRE_WEAPONS.has(soldier.weapon_slot())


## Whether a fresh ray from the eye to the target hits the target first,
## not the world, a teammate, a vehicle, a deployable or a force field.
func _shot_clear(target_id: int) -> bool:
	var target := soldier.game.soldier(target_id)
	if target == null or target.dead:
		return false
	var eye := soldier.eye_transform().origin
	var body := target.at() + Vector3.UP * target.tuning.height * 0.5
	# A little past the body's middle, so the ray reaches it.
	var end := body + (body - eye).normalized() * 1.0
	var mask := Match.WORLD_LAYER | Match.SOLDIER_LAYER | Match.ASSET_LAYER | Match.FIELD_LAYER | Vehicle.HULL_LAYER
	var hit := soldier.game.world_ray(eye, end, mask, [soldier.get_rid()])
	return not hit.is_empty() and hit.collider == target


## Whether the view sent now is on an aim point: within half its slow angle,
## about 0.75 m round it.
func aim_on(aim: AimAssist.Aim) -> bool:
	var view := AimAssist.direction(source.yaw, source.pitch)
	return view.angle_to(AimAssist.direction(aim.yaw, aim.pitch)) <= aim.slow_angle * 0.5


## With auto ski on, or always when `always` is true as with two thumbs on
## touch, skis in the air or while jetting, and on the ground while you push
## to move faster than a run. On the ground, letting go stops skiing and
## pulling back brakes. In the air it always skis, so landings keep speed.
func _auto_ski(command: PlayerCommand, always := false) -> void:
	if not (Settings.auto_ski or always) or soldier == null:
		return
	if not soldier.grounded:
		command.buttons |= PlayerCommand.SKI
		return
	if command.move.y < -0.3:
		return
	if command.buttons & PlayerCommand.JET:
		command.buttons |= PlayerCommand.SKI
		return
	var speed := Vector2(soldier.velocity.x, soldier.velocity.z).length()
	if command.move.length() > 0.3 and speed > soldier.tuning.run_speed + 1.0:
		command.buttons |= PlayerCommand.SKI
