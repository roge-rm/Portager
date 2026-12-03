class_name MainMenu
extends Node

## The first screen, a paperback cover with a trail map: the menu items are
## stops along a portage route between two flag stands. Quick match starts a
## match at once (QuickMatch), Play goes to match
## setup, Training to drills, ski practice and the bot ladder, Records to
## your totals and bests, then Online,
## Settings, How to play and Quit (not on Android or the web). The sounds are
## made a couple of frames after it shows.

const MATCH_SCENE := "res://scenes/main.tscn"
const PRACTICE_SCENE := "res://scenes/ski_practice.tscn"
const DRILL_SCENE := "res://scenes/training_drill.tscn"

var ui: Control
var home: CoverPage
var setup_screen: SetupScreen
var settings_screen: SettingsScreen
var how_to: HowToPlay
var online: OnlineScreen
var training: TrainingScreen
var records: RecordsScreen
var ladder: LadderScreen
var drills: DrillsScreen
## Last input used, as a LocalInput.Device.
var device := LocalInput.Device.KEYBOARD
var _loading: Label
var _starting := false
var _home_focus: Control
## Frames shown, to make the sounds on the third.
var _frames := 0


func _ready() -> void:
	Settings.load_file()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	if DisplayServer.is_touchscreen_available() and OS.has_feature("mobile"):
		device = LocalInput.Device.TOUCH
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.name = "MenuUi"
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.theme = MenuKit.theme()
	layer.add_child(ui)
	var back := ColorRect.new()
	back.color = InkUi.CREAM
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(back)
	home = CoverPage.new()
	home.name = "Home"
	ui.add_child(home)
	for stop in stops():
		home.add_stop(stop.words, stop.pressed, stop.get("back", false))
	setup_screen = SetupScreen.new()
	setup_screen.visible = false
	setup_screen.closed.connect(show_home)
	setup_screen.start_pressed.connect(start_match)
	ui.add_child(setup_screen)
	settings_screen = SettingsScreen.new()
	settings_screen.visible = false
	settings_screen.closed.connect(show_home)
	ui.add_child(settings_screen)
	how_to = HowToPlay.new()
	how_to.visible = false
	how_to.closed.connect(show_home)
	ui.add_child(how_to)
	online = OnlineScreen.new()
	online.hide()
	online.closed.connect(show_home)
	ui.add_child(online)
	training = TrainingScreen.new()
	training.closed.connect(show_home)
	training.drills_pressed.connect(show_drills)
	training.practice_pressed.connect(start_practice)
	training.ladder_pressed.connect(show_ladder)
	ui.add_child(training)
	records = RecordsScreen.new()
	records.closed.connect(func() -> void: show_home())
	ui.add_child(records)
	ladder = LadderScreen.new()
	ladder.closed.connect(func() -> void: show_training(training.ladder_button))
	ladder.round_pressed.connect(start_ladder_round)
	ui.add_child(ladder)
	drills = DrillsScreen.new()
	drills.closed.connect(func() -> void: show_training(training.drills_button))
	drills.drill_pressed.connect(start_drill)
	ui.add_child(drills)
	_loading = MenuKit.heading("Loading", 48)
	_loading.set_anchors_preset(Control.PRESET_CENTER)
	_loading.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_loading.grow_vertical = Control.GROW_DIRECTION_BOTH
	_loading.visible = false
	ui.add_child(_loading)
	if BotLadder.active != BotLadder.Round.NONE:
		BotLadder.active = BotLadder.Round.NONE
		show_ladder()
	elif TrainingDrill.returning:
		TrainingDrill.returning = false
		show_drills()
	elif not OnlineClient.last_error.is_empty() or not OnlineScreen.linked_server().is_empty():
		show_online()
	else:
		show_home()


## The stops along the cover's trail, in order. Daily and Expedition go in
## here when they're ready; the cover spaces out however many there are.
func stops() -> Array[Dictionary]:
	var list: Array[Dictionary] = [
		{"words": "Quick", "pressed": start_quick},
		{"words": "Play", "pressed": show_setup},
		{"words": "Training", "pressed": show_training},
		{"words": "Records", "pressed": show_records},
		{"words": "Online", "pressed": show_online},
		{"words": "Settings", "pressed": show_settings},
		{"words": "How to play", "pressed": show_how_to},
	]
	if not OS.has_feature("android") and not OS.has_feature("web"):
		list.append({"words": "Quit", "pressed": func() -> void: get_tree().quit(), "back": true})
	return list


func _process(_delta: float) -> void:
	# The sounds are made once the menu has been on screen for two frames.
	_frames += 1
	if _frames == 2 and OS.has_feature("web"):
		JavaScriptBridge.eval("window.portagerShown?.()")
	if _frames == 3:
		SoundBank.build()


## The map, team sizes and mode of the next match, for the cover's footnote.
static func footnote(setup: MatchSetup) -> String:
	var map_title := SetupScreen.MAP_TITLES[maxi(GameMap.NAMES.find(setup.map), 0)]
	return "%s · %d against %d · bots" % [map_title, setup.own_bots + 1, setup.enemy_bots]


func _hide_all() -> void:
	if home.visible:
		var focused := get_viewport().gui_get_focus_owner()
		if focused in home.buttons:
			_home_focus = focused
	for screen: Control in [home, setup_screen, settings_screen, how_to, online, training, records, ladder, drills]:
		screen.visible = false


func show_home() -> void:
	_hide_all()
	home.footnote = footnote(MatchSetup.load_saved())
	home.visible = true
	home.queue_redraw()
	if _home_focus != null:
		_home_focus.grab_focus()
	else:
		MenuKit.focus_first(home)


func show_setup() -> void:
	_hide_all()
	setup_screen.open()


func show_training(focus: MenuKit.CoverButton = null) -> void:
	_hide_all()
	training.open(focus)


func show_records() -> void:
	_hide_all()
	records.open()


func show_ladder() -> void:
	_hide_all()
	ladder.open()


func show_online() -> void:
	_hide_all()
	online.open()


func show_settings() -> void:
	_hide_all()
	settings_screen.open()


func show_how_to() -> void:
	_hide_all()
	how_to.open(device)


func show_drills() -> void:
	_hide_all()
	drills.open(TrainingDrill.selected)


func start_drill(index: int) -> void:
	if _starting:
		return
	_starting = true
	TrainingDrill.selected = index as TrainingDrill.Kind
	get_tree().change_scene_to_file(DRILL_SCENE)


## Starts a QuickMatch without touching the saved Match setup.
func start_quick() -> void:
	start_match(QuickMatch.make())


func start_practice() -> void:
	if _starting:
		return
	_starting = true
	get_tree().change_scene_to_file(PRACTICE_SCENE)


func start_ladder_round(round_index: int) -> void:
	if _starting or not BotLadder.unlocked(round_index, BotLadder.completed()):
		return
	BotLadder.active = round_index
	if round_index == BotLadder.Round.SKI:
		start_practice()
	else:
		_load_match(BotLadder.match_setup(round_index).map)


## Starts a match with these choices, after a frame showing Loading.
func start_match(setup: MatchSetup) -> void:
	if _starting:
		return
	MatchSetup.current = setup.duplicate()
	MatchSetup.current.seed = MatchSetup.RANDOM_SEED
	_load_match(setup.map)


func _load_match(map_name: String) -> void:
	_starting = true
	_hide_all()
	_loading.text = ("Loading %s" % SetupScreen.MAP_TITLES[maxi(GameMap.NAMES.find(map_name), 0)]).to_upper()
	_loading.visible = true
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().change_scene_to_file(MATCH_SCENE)


func _notification(what: int) -> void:
	# Android's back button quits from the home screen; the other screens
	# go back by themselves.
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and home != null and home.visible and not _starting:
		get_tree().quit()


func _input(event: InputEvent) -> void:
	var previous := device
	if event is InputEventScreenTouch:
		device = LocalInput.Device.TOUCH
	elif event is InputEventJoypadButton:
		device = LocalInput.Device.GAMEPAD
	elif event is InputEventKey or ((event is InputEventMouseButton or event is InputEventMouseMotion)
			and event.device != InputEvent.DEVICE_ID_EMULATION):
		device = LocalInput.Device.KEYBOARD
	if device != previous and home != null:
		for button in home.buttons:
			button.highlight_hover = device != LocalInput.Device.GAMEPAD
			button.queue_redraw()


## The home screen: the ink title band with the tagline, the stripes, the
## trail map filling the rest with a button at each stop, the footnote and
## the round version badge. Laid out in design pixels (a 390 pixel high
## screen at least 693 wide); taller screens give the map more height.
class CoverPage:
	extends Control

	const TAGLINE: Array[String] = ["Ski the flag, pass it, tow it home", "Play with bots, offline or online"]
	## Height of the ink band and the stripes under it.
	const BAND := 92.0
	const TOP := BAND + 18.0
	const BUTTON_HEIGHT := 40.0
	const BUTTON_FONT := 28.0
	## Design pixels kept between two labels in a row.
	const ROW_GAP := 8.0

	var footnote := ""
	var buttons: Array[MenuKit.CoverButton] = []
	var map: TrailMap
	var cargo: Cargo
	## Over everything, for the version badge.
	var _badge: Control
	var _title_font: FontVariation

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		map = TrailMap.new()
		add_child(map)
		cargo = Cargo.new()
		cargo.map = map
		add_child(cargo)
		_badge = Control.new()
		_badge.set_anchors_preset(Control.PRESET_FULL_RECT)
		_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_badge.draw.connect(_draw_badge)
		add_child(_badge)
		_title_font = FontVariation.new()
		_title_font.base_font = InkUi.face(InkUi.Face.BLACK)

	## Adds a stop at the end of the trail, its button numbered in order.
	func add_stop(words: String, pressed: Callable, back := false) -> void:
		var made := MenuKit.button(words, pressed, BUTTON_FONT, back)
		made.centre_words = true
		made.paper = true
		made.focus_entered.connect(map.queue_redraw)
		made.focus_exited.connect(map.queue_redraw)
		made.mouse_entered.connect(map.queue_redraw)
		made.mouse_exited.connect(map.queue_redraw)
		add_child(made)
		move_child(_badge, -1)
		buttons.append(made)
		map.buttons = buttons
		# Up and left go back along the trail, down and right go on, round
		# from the last stop to the first.
		for k in buttons.size():
			var before := buttons[k].get_path_to(buttons[k - 1])
			var after := buttons[k].get_path_to(buttons[(k + 1) % buttons.size()])
			buttons[k].focus_neighbor_top = before
			buttons[k].focus_neighbor_left = before
			buttons[k].focus_previous = before
			buttons[k].focus_neighbor_bottom = after
			buttons[k].focus_neighbor_right = after
			buttons[k].focus_next = after
		_layout()

	func _unit() -> float:
		return InkUi.unit(size, 693.0)

	## Places the stops along the middle of the map, labels taking turns above
	## and below the trail, and hands the map its shape.
	func _layout() -> void:
		if size.y <= 0.0:
			return
		var u := _unit()
		var wide := size.x / u
		var high := size.y / u
		var bottom := high - 26.0
		var mid := (TOP + bottom) * 0.5 + 4.0
		var reach := clampf((bottom - TOP) * 0.26, 62.0, 100.0)
		var count := buttons.size()
		var first := 104.0
		var last := wide - 104.0
		var markers := PackedVector2Array()
		var widths: Array[float] = []
		var centres: Array[float] = []
		for k in count:
			var x := (first + last) * 0.5 if count == 1 else lerpf(first, last, float(k) / (count - 1))
			var above := k % 2 == 0
			markers.append(Vector2(x, mid + reach * (-0.24 if above else 0.24)))
			var button := buttons[k]
			button.font_size = roundi(BUTTON_FONT * u)
			widths.append(maxf(InkUi.width(button.words, InkUi.Face.BLACK, button.font_size) / u + 40.0, 116.0))
			centres.append(x)
		# Labels in a row slide apart until they clear each other, each still
		# over its own marker.
		for row in 2:
			var ids: Array[int] = []
			for k in range(row, count, 2):
				ids.append(k)
			for pass_count in 8:
				for n in ids.size():
					var k := ids[n]
					var floor_x := 20.0 + widths[k] * 0.5 if n == 0 else centres[ids[n - 1]] + (widths[ids[n - 1]] + widths[k]) * 0.5 + ROW_GAP
					centres[k] = maxf(centres[k], floor_x)
				for n in range(ids.size() - 1, -1, -1):
					var k := ids[n]
					var limit := wide - 20.0 - widths[k] * 0.5 if n == ids.size() - 1 else centres[ids[n + 1]] - (widths[ids[n + 1]] + widths[k]) * 0.5 - ROW_GAP
					centres[k] = minf(centres[k], limit)
		for k in count:
			var above := k % 2 == 0
			var button := buttons[k]
			var centre := Vector2(centres[k], mid + (-reach if above else reach))
			button.custom_minimum_size = Vector2(widths[k], BUTTON_HEIGHT) * u
			button.size = button.custom_minimum_size
			button.position = (centre - Vector2(widths[k], BUTTON_HEIGHT) * 0.5) * u
		map.position = Vector2(0.0, 0.0)
		map.size = size
		map.shape(u, wide, high, TOP, mid, reach, markers)
		cargo.size = size
		_title_font.spacing_glyph = roundi(2.0 * u)
		queue_redraw()
		_badge.queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			_layout()
		elif what == NOTIFICATION_VISIBILITY_CHANGED:
			cargo.set_process(is_visible_in_tree())

	func _draw() -> void:
		var u := _unit()
		var wide := size.x
		var band := BAND * u
		draw_rect(Rect2(0.0, 0.0, wide, band), InkUi.INK)
		InkUi.stripes(self, Rect2(0.0, band, wide, 18.0 * u))
		var title_size := roundi(84.0 * u)
		_title_font.draw_string(get_canvas_item(), Vector2(28.0 * u, band - 12.0 * u), str(ProjectSettings.get_setting("application/config/name")).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1.0, title_size, InkUi.CREAM)
		var tag_size := roundi(13.0 * u)
		for k in TAGLINE.size():
			var baseline := band - (14.0 + (TAGLINE.size() - 1 - k) * 17.0) * u
			InkUi.words(self, Vector2(wide - 28.0 * u, baseline), TAGLINE[k], InkUi.Face.ITALIC, tag_size, InkUi.AMBER, HORIZONTAL_ALIGNMENT_RIGHT)

	## The version badge, over the stripes and the map's corner, turned 10
	## degrees, and the footnote along the bottom.
	func _draw_badge() -> void:
		var u := _unit()
		var centre := Vector2(size.x - (18.0 + 31.0) * u, (104.0 + 31.0) * u)
		_badge.draw_circle(centre, 31.0 * u, InkUi.INK)
		_badge.draw_circle(centre, 29.0 * u, InkUi.PINK)
		_badge.draw_set_transform(centre, deg_to_rad(10.0))
		var version := "v%s" % ProjectSettings.get_setting("application/config/version", "")
		InkUi.centred(_badge, Vector2.ZERO, version, InkUi.Face.BLACK, roundi(18.0 * u), InkUi.CREAM)
		_badge.draw_set_transform(Vector2.ZERO)
		InkUi.words(_badge, Vector2(28.0 * u, size.y - 12.0 * u), footnote, InkUi.Face.ITALIC, roundi(12.0 * u), InkUi.BROWN_GREY)


## The trail map: a faint grid, ridges in contour lines, a lake at each end
## with a flag stand on its shore, and the dotted portage route between them
## through a numbered marker at each stop, with a short line up or down to
## its button. Works in design pixels, scaled by u.
class TrailMap:
	extends Control

	const RINGS := 5
	const DOT_GAP := 7.0

	var buttons: Array[MenuKit.CoverButton] = []
	## The route from stand to stand in design pixels, and how far along it
	## each point is.
	var route := PackedVector2Array()
	var lengths := PackedFloat32Array()
	## Pixels per design pixel.
	var u := 1.0
	var _wide := 693.0
	var _high := 390.0
	var _top := 110.0
	var _mid := 240.0
	var _reach := 60.0
	var _markers := PackedVector2Array()
	var _ridges: Array[PackedVector2Array] = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func shape(unit: float, wide: float, high: float, top: float, mid: float, reach: float, markers: PackedVector2Array) -> void:
		u = unit
		_wide = wide
		_high = high
		_top = top
		_mid = mid
		_reach = reach
		_markers = markers
		_make_route()
		_make_ridges()
		queue_redraw()

	func left_stand() -> Vector2:
		return Vector2(46.0, _mid + 8.0)

	func right_stand() -> Vector2:
		return Vector2(_wide - 46.0, _mid + 8.0)

	## A smooth curve from stand to stand through every marker.
	func _make_route() -> void:
		var through: Array[Vector2] = [left_stand()]
		for p in _markers:
			through.append(p)
		through.append(right_stand())
		route = PackedVector2Array()
		for k in through.size() - 1:
			var p0 := through[maxi(k - 1, 0)]
			var p1 := through[k]
			var p2 := through[k + 1]
			var p3 := through[mini(k + 2, through.size() - 1)]
			for s in 16:
				var t := s / 16.0
				route.append(0.5 * (2.0 * p1 + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t))
		route.append(through[-1])
		lengths = PackedFloat32Array([0.0])
		for k in range(1, route.size()):
			lengths.append(lengths[k - 1] + route[k].distance_to(route[k - 1]))

	## The point length along the route.
	func along(length: float) -> Vector2:
		var k := lengths.bsearch(length)
		if k <= 0:
			return route[0]
		if k >= route.size():
			return route[-1]
		var t := (length - lengths[k - 1]) / maxf(lengths[k] - lengths[k - 1], 0.001)
		return route[k - 1].lerp(route[k], t)

	## A ridge on the far side of the trail from each label, so the route
	## climbs over their lower slopes, and one more between each pair.
	func _make_ridges() -> void:
		_ridges.clear()
		var count := _markers.size()
		var gap := (_markers[-1].x - _markers[0].x) / maxf(count - 1, 1.0) if count > 1 else 160.0
		for k in count:
			var above := k % 2 == 0
			var centre := Vector2(_markers[k].x, _mid + (_reach if above else -_reach))
			_add_ridge(centre, Vector2(gap * 0.52, _reach * 0.82), 0.35 if above else -0.35, k * 1.7)

	func _add_ridge(centre: Vector2, radii: Vector2, turn: float, seed: float) -> void:
		for ring in RINGS:
			var scale := 1.0 - ring * 0.19
			var points := PackedVector2Array()
			for s in 49:
				var a := TAU * s / 48.0
				var wobble := 1.0 + 0.11 * sin(3.0 * a + seed) + 0.06 * sin(5.0 * a + seed * 2.0 + ring * 0.4)
				points.append(centre + (Vector2(cos(a) * radii.x, sin(a) * radii.y) * scale * wobble).rotated(turn))
			_ridges.append(points)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		if route.is_empty():
			return
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * u)
		var line := Color(InkUi.BROWN_GREY, 0.16)
		var x := 48.0
		while x < _wide:
			draw_line(Vector2(x, _top), Vector2(x, _high), line, 1.0 / u)
			x += 48.0
		var y := _top + 48.0
		while y < _high:
			draw_line(Vector2(0.0, y), Vector2(_wide, y), line, 1.0 / u)
			y += 48.0
		_draw_lake(Vector2(-14.0, _mid + 26.0), 1.0)
		_draw_lake(Vector2(_wide + 14.0, _mid + 26.0), -1.0)
		for k in _ridges.size():
			var index := k % RINGS == 1 or k % RINGS == 3
			draw_polyline(_ridges[k], Color(InkUi.RUST if index else InkUi.BROWN_GREY, 0.5 if index else 0.35), 1.6 if index else 1.0, true)
			if k % RINGS == RINGS - 1:
				var peak := _centre_of(_ridges[k])
				draw_colored_polygon(PackedVector2Array([peak + Vector2(0.0, -4.0), peak + Vector2(4.0, 3.0), peak + Vector2(-4.0, 3.0)]), Color(InkUi.RUST, 0.8))
		# Leaders from each marker to its button.
		for k in mini(buttons.size(), _markers.size()):
			var rect := Rect2(buttons[k].position / u, buttons[k].size / u)
			var edge := Vector2(_markers[k].x, rect.end.y if k % 2 == 0 else rect.position.y)
			edge.x = clampf(edge.x, rect.position.x + 8.0, rect.end.x - 8.0)
			draw_line(_markers[k], edge, InkUi.INK, 1.5, true)
		# The dotted route.
		var dot := 0.0
		while dot <= lengths[-1]:
			draw_circle(along(dot), 2.0, InkUi.INK, true, -1.0, true)
			dot += DOT_GAP
		_draw_stand(left_stand(), InkUi.ORANGE, 1.0)
		_draw_stand(right_stand(), InkUi.PURPLE, -1.0)
		for k in _markers.size():
			var lit := k < buttons.size() and (buttons[k].has_focus() or buttons[k].is_hovered())
			draw_circle(_markers[k], 10.5, InkUi.INK, true, -1.0, true)
			draw_circle(_markers[k], 8.5, InkUi.ORANGE if lit else InkUi.CREAM, true, -1.0, true)
		draw_set_transform(Vector2.ZERO)
		for k in _markers.size():
			InkUi.centred(self, _markers[k] * u, str(k + 1), InkUi.Face.BLACK, roundi(13.0 * u), InkUi.INK)

	func _centre_of(points: PackedVector2Array) -> Vector2:
		var sum := Vector2.ZERO
		for p in points:
			sum += p
		return sum / points.size()

	## A lake running off the side of the map, its shore drawn again a few
	## times further out on the water, the way old maps draw water.
	func _draw_lake(centre: Vector2, side: float) -> void:
		var radii := Vector2(52.0, _reach * 1.1)
		for ring in 4:
			var points := PackedVector2Array()
			for s in 41:
				var a := TAU * s / 40.0
				var wobble := 1.0 + 0.08 * sin(4.0 * a + side)
				points.append(centre + Vector2(cos(a) * (radii.x - ring * 7.0), sin(a) * (radii.y - ring * 7.0)) * wobble)
			if ring == 0:
				draw_colored_polygon(points, Color(InkUi.PURPLE, 0.14))
			draw_polyline(points, Color(InkUi.PURPLE, 0.6 - ring * 0.13), 1.5 if ring == 0 else 1.0, true)

	## A flag stand on the shore: an ink post and base, its flag blowing
	## toward the middle.
	func _draw_stand(base: Vector2, colour: Color, side: float) -> void:
		draw_rect(Rect2(base + Vector2(-9.0, -3.0), Vector2(18.0, 5.0)), InkUi.INK)
		draw_line(base + Vector2(0.0, -2.0), base + Vector2(0.0, -34.0), InkUi.INK, 2.2)
		var flag := PackedVector2Array([base + Vector2(1.0, -34.0), base + Vector2(side * 18.0, -29.0), base + Vector2(1.0, -23.0)])
		if side < 0.0:
			flag = PackedVector2Array([base + Vector2(-1.0, -34.0), base + Vector2(side * 18.0, -29.0), base + Vector2(-1.0, -23.0)])
		draw_colored_polygon(flag, colour)
		var closed := flag.duplicate()
		closed.append(flag[0])
		draw_polyline(closed, InkUi.INK, 1.2, true)


## A small crate hauled along the trail from stand to stand, then a pause,
## round again. Its own layer so only it redraws each frame.
class Cargo:
	extends Control

	## Design pixels a second, and the pause at the far stand in seconds.
	const SPEED := 34.0
	const REST := 2.0

	var map: TrailMap
	var _time := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_time += delta
		queue_redraw()

	func _draw() -> void:
		if map == null or map.route.size() < 2:
			return
		var total := map.lengths[-1]
		var length := fmod(_time * SPEED, total + REST * SPEED)
		length = minf(length, total)
		var at := map.along(length)
		var ahead := map.along(minf(length + 4.0, total)) - map.along(maxf(length - 4.0, 0.0))
		var u := map.u
		draw_set_transform(at * u + Vector2(0.0, -7.0 * u), clampf(ahead.angle(), -0.5, 0.5), Vector2.ONE * u)
		draw_rect(Rect2(-7.0, -5.0, 14.0, 10.0), InkUi.INK)
		draw_rect(Rect2(-5.5, -3.5, 11.0, 7.0), InkUi.PINK)
		draw_line(Vector2(0.0, -3.5), Vector2(0.0, 3.5), InkUi.INK, 1.2)
		draw_set_transform(Vector2.ZERO)
