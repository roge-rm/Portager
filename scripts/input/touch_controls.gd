class_name TouchControls
extends Control

## On-screen controls: a stick that appears where your left thumb lands in the left STICK_SHARE of the screen, drag
## anywhere else to look (either thumb), and round buttons for fire, jet,
## jump (hold it to ski) and the weapon in hand (a tap switches to the next),
## small PACK, GREN and MINE buttons, PASS while you carry the flag, and a
## small second FIRE just above the stick. JUMP, JET and the right FIRE sit
## close together on the right, with the small ones in the gaps round them.
## The default layout puts them about halfway up the screen's sides, and
## Settings.touch_low keeps the older one down in the corners.
## A touch that starts on JUMP or JET holds that button until it lifts, and
## also holds whichever of the three it's sliding over, so one thumb can jet
## and fire or ski and jet. A touch that starts on a FIRE button also looks
## when dragged, and doesn't slide onto other buttons. ORDERS, at the top
## right, opens the order menu, and while it's open a tap on it picks; the
## menu sits clear of the stick's half and the buttons. A small square pause
## button sits in the top left corner.
## With Settings.TWO_THUMBS the left thumb does all moving: the stick jets
## past its ring and jumps on a quick flick up, and skiing is automatic. JET
## and JUMP only show as UP and DOWN in a flying vehicle. The right thumb
## aims anywhere on the right, and a look touch held still for
## HOLD_FIRE_SECONDS fires until it lifts. FIRE fires on release with the
## disc, grenade launcher and mortar, and while held with the rest. The weapon
## button is a strip above FIRE: swipe left or right for the previous or next
## weapon, or tap for the next. PACK, GREN and MINE sit in a row above it.
## Sizes are design pixels on a 390 pixel high screen (InkUi), scaled by the
## shorter side of the screen times Settings.touch_size, then held to the
## caps below so the middle of the view stays clear on any screen shape.

signal pause_pressed

## Left thumb movement for a full push, in design pixels.
const STICK_REACH := 39.0
## Share of the screen's width, from the stick's side, where a touch starts
## the stick. A touch anywhere else that misses the buttons looks, so either
## thumb can aim.
const STICK_SHARE := 0.3
## The stick's ring when no thumb is on it: centre from the bottom left
## corner (the low layout, then the middle one) and radius, and the thumb's
## radius, in design pixels.
const STICK_HOME := Vector2(89.0, 81.0)
const STICK_HOME_MIDDLE := Vector2(100.0, 175.0)
const STICK_RING := 55.0
const STICK_THUMB := 20.0
## Name, command bit, distance of the centre from the bottom corner, radius,
## whether the corner is the left one, label size, fill and label colour.
## Distances and sizes in design pixels, for the low layout. MIDDLE_PLACES
## has the default one. ORDERS is a box at the top right instead, see
## orders_rect().
const BUTTONS := [
	["FIRE", PlayerCommand.FIRE, Vector2(66.0, 162.0), 42.0, false, 20, InkUi.PINK, InkUi.CREAM],
	["JET", PlayerCommand.JET, Vector2(64.0, 64.0), 40.0, false, 19, InkUi.ORANGE, InkUi.INK],
	["JUMP", PlayerCommand.JUMP, Vector2(151.0, 65.0), 35.0, false, 17, InkUi.CREAM, InkUi.INK],
	["FIRE", PlayerCommand.FIRE, Vector2(118.0, 186.0), 32.0, true, 16, InkUi.CREAM, InkUi.INK],
	["SWAP", PlayerCommand.NEXT_WEAPON, Vector2(150.0, 134.0), 24.0, false, 13, InkUi.CREAM, InkUi.INK],
	["ORDERS", 0, Vector2.ZERO, 0.0, false, 16, InkUi.INK, InkUi.CREAM],
	["PACK", PlayerCommand.USE, Vector2(108.0, 114.0), 15.0, false, 10, InkUi.CREAM, InkUi.INK],
	["GREN", PlayerCommand.GRENADE, Vector2(84.0, 222.0), 15.0, false, 10, InkUi.CREAM, InkUi.INK],
	["MINE", PlayerCommand.MINE, Vector2(48.0, 222.0), 15.0, false, 10, InkUi.CREAM, InkUi.INK],
	["BOARD", PlayerCommand.BOARD, Vector2(145.0, 197.0), 24.0, false, 12, InkUi.CREAM, InkUi.INK],
	["PASS", PlayerCommand.PASS, Vector2(145.0, 197.0), 24.0, false, 12, InkUi.ORANGE, InkUi.INK],
]
## How opaque the round buttons are when not held.
## The left FIRE and spent buttons are this share of the button opacity.
const FADED_SHARE := 0.3 / 0.55
## Indexes in BUTTONS of the weapon button, which shows the weapon in hand,
## and of ORDERS, PACK, GREN and MINE.
const WEAPON_BUTTON := 4
const ORDERS_BUTTON := 5
const PACK_BUTTON := 6
const GRENADE_BUTTON := 7
const MINE_BUTTON := 8
const BOARD_BUTTON := 9
## PASS shares BOARD's place: it only shows while you carry the flag on
## foot, when BOARD never does. Driving a tow it lets go, and in a Skiff's
## rear seat it passes a caught flag, both in PACK's place.
## Driving a Cairn Dray, PACK unfolds and folds it, and gives way to PASS
## while the pod's in the bed.
const PASS_BUTTON := 10
## BUTTONS indexes a touch can slide between, once it started on JET or JUMP.
const SLIDE_GROUP := [0, 1, 2]
## How far past its edge a button still counts: where a touch starts, and for
## the buttons a sliding touch didn't start on.
const START_REACH := 1.2
const SLIDE_REACH := 1.3
## Design pixels the right cluster (FIRE, JET, JUMP and the small ones) takes in from the
## bottom right corner, and the stick and left FIRE from the bottom left.
const RIGHT_SPAN := Vector2(186.0, 238.0)
const RIGHT_SPAN_MIDDLE := Vector2(186.0, 280.0)
const LEFT_WIDE := 150.0
## Most of the screen each side may take: the right cluster within the right
## 30% of the width and the lower 60% of the height, the left side within the
## left 25% of the width. Both keep the middle third clear.
const RIGHT_SHARE := Vector2(0.3, 0.6)
const RIGHT_SHARE_MIDDLE_Y := 0.75
const LEFT_SHARE := 0.25
## On a phone or tablet, the most a design pixel can be in millimetres at
## 100%, so a big tablet doesn't get huge buttons. A 20:9 phone of about 400
## dpi stays under it and looks the same as without it.
const MM_PER_DESIGN := 0.22
## With Settings.touch_scheme 1 the stick also jets: a second touch within
## STICK_TAP_SECONDS of the last one lifting, held, or a push past
## STICK_JET_PUSH times the ring's radius.
const STICK_TAP_SECONDS := 0.3
const STICK_JET_PUSH := 1.15
## Places for the middle layout by BUTTONS index, like TWO_THUMBS_PLACES.
## The radii and label sizes are the low layout's.
const MIDDLE_PLACES := {
	0: [Vector2(70.0, 200.0), 42.0, 20],
	1: [Vector2(72.0, 108.0), 40.0, 19],
	2: [Vector2(158.0, 150.0), 35.0, 17],
	3: [Vector2(150.0, 250.0), 32.0, 16],
	4: [Vector2(150.0, 236.0), 24.0, 13],
	6: [Vector2(150.0, 72.0), 15.0, 10],
	7: [Vector2(88.0, 262.0), 15.0, 10],
	8: [Vector2(50.0, 262.0), 15.0, 10],
	9: [Vector2(205.0, 205.0), 24.0, 12],
	10: [Vector2(205.0, 205.0), 24.0, 12],
}
## Places for Settings.TWO_THUMBS by BUTTONS index: distance of the centre
## from the bottom corner, radius and label size, in design pixels. The weapon strip's
## radius is half its height, see swap_rect().
const TWO_THUMBS_PLACES := {
	0: [Vector2(78.0, 92.0), 42.0, 20],
	1: [Vector2(184.0, 158.0), 26.0, 14],
	2: [Vector2(184.0, 100.0), 26.0, 14],
	4: [Vector2(78.0, 160.0), 17.0, 14],
	6: [Vector2(134.0, 214.0), 22.0, 13],
	7: [Vector2(82.0, 214.0), 22.0, 13],
	8: [Vector2(30.0, 214.0), 22.0, 13],
	9: [Vector2(168.0, 40.0), 24.0, 12],
	10: [Vector2(168.0, 40.0), 24.0, 12],
}
const TWO_THUMBS_SPAN := Vector2(212.0, 238.0)
## Width of the weapon strip in design pixels.
const SWAP_WIDE := 140.0
## A look touch that stays within HOLD_FIRE_SLOP design pixels of where it
## landed for HOLD_FIRE_SECONDS starts firing.
const HOLD_FIRE_SECONDS := 0.15
const HOLD_FIRE_SLOP := 10.0
## A flick on the stick jumps: up at least FLICK_RISE design pixels, more up
## than sideways, then back down at least FLICK_FALL, all within
## FLICK_SECONDS. A push to run never comes back, so it can't jump. One per
## FLICK_COOLDOWN seconds.
const FLICK_RISE := 20.0
const FLICK_FALL := 12.0
const FLICK_SECONDS := 0.2
const FLICK_COOLDOWN := 0.35
## Design pixels sideways along the weapon strip that change weapon.
const SWIPE_STEP := 18.0
## Seconds FIRE stays held after letting go of a fire on release button, so
## a shot just before the gun is ready still goes. Shorter than any of their
## fire intervals, so it's one shot.
const RELEASE_FIRE_SECONDS := 0.3
## Weapons a still look touch doesn't fire, see hold_fires_weapon().
const HOLD_FIRE_SKIPS := [Weapon.SNIPER, Weapon.PLASMA]
## Weapons the FIRE button fires on release with Settings.TWO_THUMBS.
const RELEASE_WEAPONS := [Weapon.DISC, Weapon.GRENADE_LAUNCHER, Weapon.MORTAR]
## Buttons sent for one tick per tap.
const PULSES := PlayerCommand.NEXT_WEAPON | PlayerCommand.GRENADE | PlayerCommand.MINE | PlayerCommand.BOARD | PlayerCommand.PASS
## Buttons held while touched and also sent for a tick on the tap, so a
## quick tap between ticks still toggles a pack.
const HELD_AND_TAPPED := PlayerCommand.USE

## x is right and y is forward, like PlayerCommand.move.
var stick := Vector2.ZERO
var buttons := 0
var _look := Vector2.ZERO
## Taps on PULSES buttons not yet sent.
var _pulses := 0
## Touch index to what it's doing: "stick", "look", "pulse", "aim_fire" (a
## fire on release touch), "swap" (the weapon strip), a button's bit (a FIRE
## touch) or a [start bit, bits held now] pair for a sliding touch.
var _touches: Dictionary[int, Variant] = {}
## For each look or swap touch with Settings.TWO_THUMBS: where and when it
## landed, whether it went past the slop or changed weapon, and if it fires.
var _holds: Dictionary[int, Dictionary] = {}
## Recent stick positions as [clock, position], for the flick.
var _stick_trail: Array = []
var _flick_ready := 0.0
## FIRE is held until this clock time after a fire on release.
var _release_fire_until := -1.0
## The weapon slot and vehicle at that release. A change cancels it.
var _release_fire_slot := -1
var _release_fire_vehicle := 0
## Touch index to the [weapon slot, vehicle] when an "aim_fire" touch began.
## A release with a different one doesn't fire.
var _aim_fire_from := {}
var _stick_origin := Vector2.ZERO
var _stick_at := Vector2.ZERO
## When the last stick touch lifted, in msec, and whether this one is a double tap.
var _clock := 0.0
var _stick_lifted := -100000.0
var _stick_double := false
## The order menu, opened by ORDERS and picked from by taps.
var menu: OrderMenu
## Size of the controls, times the normal size.
var scale_factor := 1.0
## The soldier they drive, read for the weapon in hand and what's left.
var soldier: Soldier
var movement_only := false
## While true, as when the loadout screen is open, touches are left to the
## screen above.
var blocked := false:
	set(value):
		blocked = value
		if blocked:
			release_all()
var _orders_rect := Rect2()
var _orders_for_size := Vector2(-1.0, -1.0)
var _orders_for_scale := 0.0
var _orders_for_layout: Array = []


func _init() -> void:
	name = "TouchControls"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Taps on one-shot buttons since the last call.
func take_pulses() -> int:
	var taken := _pulses
	_pulses = 0
	return taken


## Look movement in pixels since the last call.
func take_look() -> Vector2:
	var look := _look
	_look = Vector2.ZERO
	return look


func _short_side() -> float:
	return minf(size.x, size.y)


## Pixels per design pixel for the buttons and stick: the short side times
## the size setting, held to the screen share caps and on a phone or tablet
## to MM_PER_DESIGN.
func design_unit() -> float:
	var s := _short_side() * scale_factor / InkUi.DESIGN_HEIGHT
	s = minf(s, physical_cap())
	var span := TWO_THUMBS_SPAN if two_thumbs() else (RIGHT_SPAN_MIDDLE if _middle() else RIGHT_SPAN)
	var share_y := RIGHT_SHARE_MIDDLE_Y if _middle() else RIGHT_SHARE.y
	s = minf(s, size.x * RIGHT_SHARE.x / span.x)
	s = minf(s, size.y * share_y / span.y)
	return minf(s, size.x * LEFT_SHARE / LEFT_WIDE)


## The most pixels per design pixel the screen's size in millimetres allows
## at this size setting, or INF off a phone or tablet.
func physical_cap() -> float:
	if not OS.has_feature("mobile") or not is_inside_tree():
		return INF
	var dpi := float(DisplayServer.screen_get_dpi())
	var window := Vector2(DisplayServer.window_get_size())
	var view := get_viewport_rect().size
	if dpi <= 0.0 or window.y <= 0.0 or view.y <= 0.0:
		return INF
	# Screen pixels per pixel here, as the canvas is stretched to the window.
	var stretch := window.y / view.y
	return MM_PER_DESIGN / 25.4 * dpi * scale_factor / stretch


static func two_thumbs() -> bool:
	return Settings.touch_scheme == Settings.TWO_THUMBS


## Whether the middle layout is in use: not Two thumbs and not touch_low.
static func _middle() -> bool:
	return not two_thumbs() and not Settings.touch_low


## A button's distance from its bottom corner, radius and label size in
## design pixels, for the scheme in use.
func _place(k: int) -> Array:
	if two_thumbs() and TWO_THUMBS_PLACES.has(k):
		return TWO_THUMBS_PLACES[k]
	if _middle() and MIDDLE_PLACES.has(k):
		return MIDDLE_PLACES[k]
	return [BUTTONS[k][2], BUTTONS[k][3], BUTTONS[k][5]]


func button_centre(k: int) -> Vector2:
	if k == ORDERS_BUTTON:
		return orders_rect().get_center()
	var s := design_unit()
	var from_corner: Vector2 = _place(k)[0]
	if k == PASS_BUTTON and soldier != null and soldier.vehicle_id != 0:
		# Letting go of a tow or passing from a seat sits in PACK's place,
		# which nobody aboard has.
		from_corner = _place(PACK_BUTTON)[0]
	var from_left: bool = BUTTONS[k][4] != Settings.touch_swap
	var x := from_corner.x * s if from_left else size.x - from_corner.x * s
	return Vector2(x, size.y - from_corner.y * s)


## For ORDERS and the weapon strip, half the width.
func button_radius(k: int) -> float:
	if k == ORDERS_BUTTON:
		return orders_rect().size.x * 0.5
	if k == WEAPON_BUTTON and two_thumbs():
		return swap_rect().size.x * 0.5
	return float(_place(k)[1]) * design_unit()


## The weapon strip above FIRE with Settings.TWO_THUMBS.
func swap_rect() -> Rect2:
	var s := design_unit()
	var high := float(_place(WEAPON_BUTTON)[1]) * 2.0 * s
	var wide := SWAP_WIDE * s
	return Rect2(button_centre(WEAPON_BUTTON) - Vector2(wide, high) * 0.5, Vector2(wide, high))


## The ORDERS box: 12 from the right, 48 from the top, 44 high. Kept until
## the size or the size setting changes.
func orders_rect() -> Rect2:
	var layout := [Settings.touch_swap, Settings.touch_scheme, Settings.touch_low]
	if size == _orders_for_size and scale_factor == _orders_for_scale and layout == _orders_for_layout:
		return _orders_rect
	var s := design_unit()
	var wide := InkUi.width("ORDERS", InkUi.Face.BLACK, roundi(16.0 * s)) + 28.0 * s
	var left := 12.0 * s if Settings.touch_swap else size.x - 12.0 * s - wide
	_orders_rect = Rect2(left, 48.0 * s, wide, 44.0 * s)
	_orders_for_layout = layout
	_orders_for_size = size
	_orders_for_scale = scale_factor
	return _orders_rect


## The stick's ring when no thumb is on it, and its radius.
func stick_home() -> Vector2:
	var s := design_unit()
	var home := STICK_HOME_MIDDLE if _middle() else STICK_HOME
	var x := home.x * s
	return Vector2(size.x - x if Settings.touch_swap else x, size.y - home.y * s)


func stick_radius() -> float:
	return STICK_RING * design_unit()


## The pause button, a 34 design pixel square at the top left, or top right when swapped. It doesn't
## grow with the touch size setting.
func pause_rect() -> Rect2:
	var s := _short_side() / InkUi.DESIGN_HEIGHT
	var at := Vector2(12.0, 8.0) * s
	if Settings.touch_swap:
		at.x = size.x - at.x - 34.0 * s
	return Rect2(at, Vector2(34.0, 34.0) * s)


func pause_centre() -> Vector2:
	return pause_rect().get_center()


func pause_radius() -> float:
	return pause_rect().size.x * 0.5


# Touches are tracked even while hidden, since the first touch is what shows
# the controls.
func _input(event: InputEvent) -> void:
	if blocked:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_press(event.index, event.position)
		else:
			_release(event)
		queue_redraw()
	elif event is InputEventScreenDrag and _touches.has(event.index):
		var role: Variant = _touches[event.index]
		if role is Array:
			role[1] = _slide_bits(role[0], event.position)
			_update_buttons()
			queue_redraw()
		elif role is int and role == PlayerCommand.FIRE:
			_look += event.relative
		elif role is String and role == "aim_fire":
			_look += event.relative
		elif role is String and role == "stick":
			_stick_at = event.position
			var reach := STICK_REACH * design_unit()
			var offset: Vector2 = (_stick_at - _stick_origin).limit_length(reach) / reach
			stick = Vector2(offset.x, -offset.y)
			if two_thumbs():
				_check_flick()
			_update_buttons()
			queue_redraw()
		elif role is String and role == "look":
			_look += event.relative
			if _holds.has(event.index):
				var hold := _holds[event.index]
				if event.position.distance_to(hold.from) > HOLD_FIRE_SLOP * design_unit():
					hold.far = true
		elif role is String and role == "swap" and _holds.has(event.index):
			var hold := _holds[event.index]
			var moved: Vector2 = event.position - hold.from
			if not hold.far and absf(moved.x) >= SWIPE_STEP * design_unit() and absf(moved.x) > absf(moved.y):
				hold.far = true
				_pulses |= PlayerCommand.NEXT_WEAPON if moved.x > 0.0 else PlayerCommand.PREV_WEAPON


## Jumps once on a flick: up FLICK_RISE and back FLICK_FALL within
## FLICK_SECONDS. Screen y grows downward, so the top is the smallest y.
func _check_flick() -> void:
	_stick_trail.append([_clock, _stick_at])
	while not _stick_trail.is_empty() and _clock - float(_stick_trail[0][0]) > FLICK_SECONDS:
		_stick_trail.pop_front()
	if _clock < _flick_ready:
		return
	var top := 0
	for k in _stick_trail.size():
		if _stick_trail[k][1].y < _stick_trail[top][1].y:
			top = k
	var peak: Vector2 = _stick_trail[top][1]
	if _stick_at.y - peak.y < FLICK_FALL * design_unit():
		return
	for k in top:
		var rise: Vector2 = _stick_trail[k][1] - peak
		if rise.y >= FLICK_RISE * design_unit() and rise.y > absf(rise.x):
			_pulses |= PlayerCommand.JUMP
			_flick_ready = _clock + FLICK_COOLDOWN
			_stick_trail.clear()
			return


func button_shown(k: int) -> bool:
	if movement_only:
		return (k == 1 or k == 2) and not two_thumbs()
	var on_foot := soldier == null or soldier.game == null or soldier.vehicle_id == 0
	if two_thumbs() and on_foot and (k == 1 or k == 2):
		return false
	if soldier == null or soldier.game == null:
		return k != BOARD_BUTTON and k != PASS_BUTTON
	var hull: Vehicle = soldier.game.fleet.hulls.get(soldier.vehicle_id)
	if k == PASS_BUTTON:
		if hull != null and soldier.vehicle_seat > 0:
			return soldier.game.catches_aboard(soldier) and soldier.game.carried_flag(soldier.entity_id) != null
		if hull != null:
			return soldier.game.towed_by(hull.entity_id) != null
		return not soldier.dead and soldier.game.carried_flag(soldier.entity_id) != null
	if hull == null:
		return k != BOARD_BUTTON or soldier.game.fleet.nearby(soldier) != null
	match k:
		PACK_BUTTON:
			return hull.kind == Vehicle.Kind.DRAY and soldier.vehicle_seat == 0 and soldier.game.towed_by(hull.entity_id) == null
		GRENADE_BUTTON, MINE_BUTTON:
			return false
		WEAPON_BUTTON:
			return hull.uses_personal_weapon(soldier.vehicle_seat)
		1, 2:
			return hull.flies() and soldier.vehicle_seat == 0
		0, 3:
			return hull.uses_personal_weapon(soldier.vehicle_seat) or (Vehicle.WEAPONS[hull.kind] >= 0 and soldier.vehicle_seat == hull.weapon_seat())
	return true


## The button under a point, or -1. Where circles overlap the nearest centre wins.
func _button_at(at: Vector2, reach: float, only: Array = []) -> int:
	var best := -1
	var best_score := reach
	for k in BUTTONS.size():
		if not button_shown(k):
			continue
		if not only.is_empty() and not only.has(k):
			continue
		var score := at.distance_to(button_centre(k)) / button_radius(k)
		if k == ORDERS_BUTTON or (k == WEAPON_BUTTON and two_thumbs()):
			# Distance out from the box as a share of its half size.
			var rect := orders_rect() if k == ORDERS_BUTTON else swap_rect()
			var off := (at - rect.get_center()).abs() / (rect.size * 0.5)
			score = maxf(off.x, off.y)
		if score < best_score:
			best_score = score
			best = k
	return best


## Bits held by a touch that started on the button with bit `start`.
func _slide_bits(start: int, at: Vector2) -> int:
	var k := _button_at(at, SLIDE_REACH, SLIDE_GROUP)
	return start if k < 0 else start | int(BUTTONS[k][1])


func _press(index: int, at: Vector2) -> void:
	# Buttons come first, then the open menu, so a tap meant for a button
	# never picks an order.
	if pause_rect().grow(pause_radius() * (START_REACH - 1.0)).has_point(at):
		_touches[index] = "pause"
		get_viewport().set_input_as_handled()
		return
	var k := _button_at(at, START_REACH)
	if k < 0 and menu != null and menu.covers(at):
		_touches[index] = "menu"
		menu.pick(menu.item_at(at))
		return
	if k == ORDERS_BUTTON:
		_touches[index] = "menu"
		if menu != null:
			menu.toggle()
		return
	if k >= 0:
		var bit: int = BUTTONS[k][1]
		if k == WEAPON_BUTTON and two_thumbs():
			_touches[index] = "swap"
			_holds[index] = {"from": at, "far": false}
			return
		if bit == PlayerCommand.FIRE and two_thumbs() and fires_on_release():
			_touches[index] = "aim_fire"
			if soldier != null:
				_aim_fire_from[index] = [soldier.weapon_slot(), soldier.vehicle_id]
			return
		if bit & PULSES:
			_touches[index] = "pulse"
			_pulses |= bit
		elif k == 1 or k == 2:
			_touches[index] = [bit, _slide_bits(bit, at)]
		else:
			_touches[index] = bit
			if bit & HELD_AND_TAPPED:
				_pulses |= bit
		_update_buttons()
		return
	if (at.x > size.x * (1.0 - STICK_SHARE)) if Settings.touch_swap else (at.x < size.x * STICK_SHARE):
		_touches[index] = "stick"
		_stick_origin = at
		_stick_at = at
		stick = Vector2.ZERO
		_stick_double = _clock - _stick_lifted <= STICK_TAP_SECONDS
		_stick_trail = [[_clock, at]]
		_update_buttons()
	else:
		_touches[index] = "look"
		if two_thumbs():
			_holds[index] = {"from": at, "since": _clock, "far": false, "fires": false}


## Whether FIRE fires on release now: on foot with the disc, grenade
## launcher or mortar in hand.
func fires_on_release() -> bool:
	return soldier != null and soldier.vehicle_id == 0 and RELEASE_WEAPONS.has(soldier.weapon_slot())


func _release(event: InputEventScreenTouch) -> void:
	var index := event.index
	if not _touches.has(index):
		return
	var role: Variant = _touches[index]
	_touches.erase(index)
	var hold: Dictionary = _holds.get(index, {})
	_holds.erase(index)
	if role is String:
		match role:
			"aim_fire":
				var began: Array = _aim_fire_from.get(index, [])
				_aim_fire_from.erase(index)
				var same: bool = soldier == null or began.is_empty() or (began[0] == soldier.weapon_slot() and began[1] == soldier.vehicle_id)
				if not event.canceled and same:
					_release_fire_until = _clock + RELEASE_FIRE_SECONDS
					if soldier != null:
						_release_fire_slot = soldier.weapon_slot()
						_release_fire_vehicle = soldier.vehicle_id
			"swap":
				if not event.canceled and not hold.get("far", true):
					_pulses |= PlayerCommand.NEXT_WEAPON
			"stick":
				stick = Vector2.ZERO
				_stick_lifted = _clock
				_stick_double = false
			"pause":
				# Open after this tap so its emulated click can't reach the menu.
				get_viewport().set_input_as_handled()
				if not event.canceled and pause_rect().has_point(event.position):
					pause_pressed.emit.call_deferred()
	_update_buttons()


## Frame time for the double tap, so it matches in tests and on a device.
## With Settings.TWO_THUMBS it also starts hold to fire and ends a fire on
## release.
func _process(delta: float) -> void:
	_clock += delta
	if not _holds.is_empty() or _release_fire_until >= 0.0:
		var before := buttons
		_update_buttons()
		if buttons != before:
			queue_redraw()


## Buttons held are the ones any touch holds.
func _update_buttons() -> void:
	buttons = 0
	for role: Variant in _touches.values():
		if role is int:
			buttons |= role
		elif role is Array:
			buttons |= role[1]
	if stick_jets():
		buttons |= PlayerCommand.JET
	if not two_thumbs():
		return
	if _release_fire_until >= 0.0 and soldier != null and (soldier.weapon_slot() != _release_fire_slot or soldier.vehicle_id != _release_fire_vehicle):
		_release_fire_until = -1.0
	if _release_fire_until >= 0.0:
		if _clock <= _release_fire_until:
			buttons |= PlayerCommand.FIRE
		else:
			_release_fire_until = -1.0
	var can_fire := not movement_only and button_shown(0) and hold_fires_weapon()
	for index: int in _holds:
		var hold := _holds[index]
		if not hold.has("fires"):
			continue
		if not hold.fires and not hold.far and _clock - float(hold.since) >= HOLD_FIRE_SECONDS:
			hold.fires = true
		if hold.fires and can_fire:
			buttons |= PlayerCommand.FIRE


## Whether a still look touch may fire: on foot, and not with the sniper
## rifle or plasma gun, whose shots are too slow or costly to start by
## accident. FIRE still fires those.
func hold_fires_weapon() -> bool:
	if soldier == null:
		return true
	return soldier.vehicle_id == 0 and not HOLD_FIRE_SKIPS.has(soldier.weapon_slot())


## Whether a look touch is firing, for the tests and the drawing.
func look_firing() -> bool:
	for hold: Dictionary in _holds.values():
		if hold.get("fires", false):
			return true
	return false


## Whether the stick is jetting: on the second touch of a double tap, or
## pushed past its ring.
func stick_jets() -> bool:
	if Settings.touch_scheme == 0 or not _touches.values().has("stick"):
		return false
	return _stick_double or (_stick_at - _stick_origin).length() > STICK_JET_PUSH * stick_radius()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not visible:
		release_all()


## Lets go of every touch, for when releases can't be seen, like while
## paused.
func release_all() -> void:
	_touches.clear()
	_holds.clear()
	_aim_fire_from.clear()
	_stick_trail.clear()
	_release_fire_until = -1.0
	stick = Vector2.ZERO
	_stick_double = false
	buttons = 0
	_look = Vector2.ZERO
	_pulses = 0
	queue_redraw()


func _draw() -> void:
	if size.y <= 0.0:
		return
	var s := design_unit()
	var line := maxf(2.0, 2.0 * s)
	for k in BUTTONS.size():
		if not button_shown(k):
			continue
		var held: bool = buttons & BUTTONS[k][1] != 0 or (k == ORDERS_BUTTON and menu != null and menu.visible)
		if k == 0 or k == 3:
			held = held or _touches.values().has("aim_fire")
		if k == WEAPON_BUTTON and two_thumbs():
			held = _touches.values().has("swap")
		var fill: Color = BUTTONS[k][6]
		var ink: Color = BUTTONS[k][7]
		var label: String = BUTTONS[k][0]
		var label_size := roundi(float(_place(k)[2]) * s)
		# Faded while there's nothing for it to do.
		var spent := false
		if soldier != null:
			if soldier.vehicle_id != 0:
				match k:
					1: label = "UP"
					2: label = "DOWN"
					BOARD_BUTTON: label = "EXIT"
					PASS_BUTTON: label = "RELEASE" if soldier.vehicle_seat == 0 else "PASS"
			match k:
				WEAPON_BUTTON:
					label = Weapon.all[soldier.weapon_slot()].short_name
				PACK_BUTTON when soldier.vehicle_id != 0:
					var hull: Vehicle = soldier.game.fleet.hulls.get(soldier.vehicle_id)
					var opening := hull != null and hull.opening
					label = "FOLD" if opening else "DEPLOY"
					if opening:
						fill = InkUi.ORANGE
				PACK_BUTTON:
					spent = soldier.pack() == null
					if soldier.pack() != null and soldier.pack().use == Pack.Use.DEPLOY:
						label = "PLACE"
						spent = not soldier.deploy_ready
					if soldier.pack_on:
						fill = InkUi.ORANGE
				GRENADE_BUTTON:
					spent = soldier.grenades <= 0
				MINE_BUTTON:
					spent = soldier.mines <= 0
		if k == ORDERS_BUTTON:
			var rect := orders_rect()
			draw_rect(rect, InkUi.PINK if held else Color(fill, Settings.touch_opacity))
			InkUi.centred(self, rect.get_center(), label, InkUi.Face.BLACK, label_size, InkUi.INK if held else ink)
			continue
		if k == WEAPON_BUTTON and two_thumbs():
			var strip := swap_rect()
			var strip_a := 1.0 if held else Settings.touch_opacity
			InkUi.box(self, strip, InkUi.INK if held else Color(fill, strip_a), line)
			var words := "<  %s  >" % label
			var words_size := label_size
			var words_wide := InkUi.width(words, InkUi.Face.BLACK, words_size)
			if words_wide > strip.size.x * 0.9:
				words_size = maxi(1, floori(words_size * strip.size.x * 0.9 / words_wide))
			InkUi.centred(self, strip.get_center(), words, InkUi.Face.BLACK, words_size, InkUi.CREAM if held else Color(ink, minf(1.0, strip_a + 0.3)))
			continue
		var centre := button_centre(k)
		var radius := button_radius(k)
		# See-through so the view shows behind, the left FIRE most of all.
		# Held buttons go solid ink with cream words.
		var a := 1.0 if held else (Settings.touch_opacity * FADED_SHARE if BUTTONS[k][4] or spent else Settings.touch_opacity)
		var words_a := minf(1.0, a + 0.3)
		# Long weapon names shrink to fit inside the circle.
		var fit := InkUi.width(label, InkUi.Face.BLACK, label_size)
		if fit > radius * 1.7:
			label_size = maxi(1, floori(label_size * radius * 1.7 / fit))
		draw_circle(centre, radius, Color(InkUi.INK, a))
		draw_circle(centre, radius - line, InkUi.INK if held else Color(fill, a))
		InkUi.centred(self, centre, label, InkUi.Face.BLACK, label_size, InkUi.CREAM if held else Color(ink, words_a))
	var origin := _stick_origin
	var knob := _stick_at
	if not _touches.values().has("stick"):
		origin = stick_home()
		knob = origin
	var ring := stick_radius()
	draw_circle(origin, ring, Color(InkUi.INK, 0.25))
	draw_arc(origin, ring - line * 0.5, 0.0, TAU, 48, InkUi.CREAM, line, true)
	# The thumb travels to the ring's edge at a full push.
	var thumb := STICK_THUMB * s
	var reach := STICK_REACH * s
	var push := (knob - origin).limit_length(reach) / reach
	var knob_at := origin + push * (ring - thumb)
	var jetting := stick_jets()
	draw_circle(knob_at, thumb, InkUi.INK)
	draw_circle(knob_at, thumb - line, InkUi.ORANGE if jetting else InkUi.CREAM)
	if jetting:
		draw_arc(origin, ring - line * 0.5, 0.0, TAU, 48, Color(InkUi.ORANGE, 0.8), line * 1.5, true)
	# The pause button: two ink bars in a cream square.
	var pause := pause_rect()
	var p := pause.size.x
	var pa := Settings.touch_opacity
	InkUi.box(self, pause, Color(InkUi.CREAM, pa), maxf(2.0, p / 17.0))
	for side: float in [-1.0, 1.0]:
		var bar := Rect2(pause.get_center() + Vector2(side * p * 0.14 - p * 0.06, -p * 0.22), Vector2(p * 0.12, p * 0.44))
		draw_rect(bar, Color(InkUi.INK, minf(1.0, pa + 0.3)))
