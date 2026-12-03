extends SceneTree

## The menus: settings save, load, reset and apply, a settings row changes
## and saves its setting, match setup choices are remembered and reach the
## match (team, bots, skill, time and captures, map), the main menu opens its
## screens, pausing stops the sim ticking and resuming starts it, settings
## changed from the pause menu reach the match, and auto ski skis when fast.
## The home screen's footnote follows the chosen match. Saved loadouts round
## trip through the settings file. Gyro aim turns only when on, and aim
## assist slows look near an enemy, pulls toward its lead and leaves the
## mouse alone. Two thumbs: a flick up the stick jumps, a still look touch
## fires after a moment and a quick drag doesn't, FIRE with the disc fires
## on release, a swipe along the weapon strip changes weapon, skiing is
## automatic and auto fire is off until turned on.
## Uses its own settings file, not yours.
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . -s tests/menu_test.gd

const TEST_FILE := "user://test-settings.cfg"

var checks := TestWorld.Checks.new()


func _initialize() -> void:
	_run.call_deferred()


func ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	Settings.path = TEST_FILE
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_FILE))
	_settings()
	_settings_row()
	await _menu()
	_quick()
	await _match()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_FILE))
	checks.finish(self)


func _settings() -> void:
	Settings.reset()
	Settings.look_mouse = 1.5
	Settings.invert_look = true
	Settings.render_scale = 0.67
	Settings.view_distance = 900.0
	Settings.outlines = false
	Settings.voice_volume = 0.3
	Settings.auto_ski = true
	Settings.commander_mode = true
	Settings.touch_size = 1.3
	Settings.touch_opacity = 0.4
	Settings.touch_swap = true
	Settings.touch_low = true
	Settings.touch_scheme = 1
	Settings.gyro = 1.5
	Settings.invert_gyro = true
	Settings.aim_assist = 2
	var sniper := Loadout.make(SoldierBody.Armour.LIGHT, [Weapon.SNIPER, Weapon.GRENADE_LAUNCHER], Pack.JAMMER)
	Settings.save_loadout(2, sniper)
	Settings.save_file()
	Settings.reset()
	checks.check(Settings.look_mouse == 1.0 and not Settings.invert_look and Settings.outlines and Settings.gyro == 0.0 and Settings.aim_assist == 1, "reset puts the settings back, gyro off and aim assist low")
	Settings.load_file()
	var loaded := Settings.look_mouse == 1.5 and Settings.invert_look and Settings.render_scale == 0.67 and Settings.view_distance == 900.0 and not Settings.outlines and Settings.auto_ski and Settings.commander_mode and Settings.touch_size == 1.3 and Settings.touch_opacity == 0.4 and Settings.touch_swap and Settings.touch_low and Settings.touch_scheme == 1
	loaded = loaded and Settings.gyro == 1.5 and Settings.invert_gyro and Settings.aim_assist == 2
	checks.check(loaded and is_equal_approx(Settings.voice_volume, 0.3), "settings save and load")
	checks.check(Settings.loadout_slot == 2 and Settings.current_loadout().equals(sniper) and Settings.loadout(0).equals(Loadout.from_dict(Settings.default_loadouts()[0])), "saved loadouts and the last one used save and load")
	var voices := AudioServer.get_bus_index(Sound.VOICES_BUS)
	checks.check(voices != -1 and is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(voices)), 0.3), "loading applies the voice volume to its bus")
	checks.check(is_equal_approx(root.scaling_3d_scale, 0.67), "loading applies the render scale")
	checks.check(not Cel.outlines_on(), "loading applies outlines off")
	Settings.reset()
	Settings.apply()
	Settings.save_file()
	checks.check(Cel.outlines_on() and root.scaling_3d_scale == 1.0, "defaults apply outlines and full scale")


## Stepping a row on the settings screen changes, applies and saves it.
func _settings_row() -> void:
	var screen := SettingsScreen.new()
	root.add_child(screen)
	var changed := [0]
	screen.changed.connect(func() -> void: changed[0] += 1)
	var row := _row(screen, "Invert look")
	row.get_meta("step").call(1)
	var file := ConfigFile.new()
	file.load(TEST_FILE)
	checks.check(Settings.invert_look and file.get_value("controls", "invert_look", false) and changed[0] == 1, "the Invert look row turns it on, saves it and says so")
	row.get_meta("step").call(1)
	row.get_meta("step").call(-1)
	checks.check(Settings.invert_look and changed[0] == 3, "a row wraps round at both ends")
	row = _row(screen, "View distance")
	row.get_meta("step").call(-1)
	checks.check(Settings.view_distance == 900.0, "the View distance row steps down to 900 m (%.0f)" % Settings.view_distance)
	row = _row(screen, "Render scale")
	row.get_meta("step").call(-1)
	checks.check(is_equal_approx(root.scaling_3d_scale, 0.8), "the Render scale row applies at once")
	row = _row(screen, "Aim assist")
	row.get_meta("step").call(1)
	checks.check(Settings.aim_assist == AimAssist.Level.MEDIUM, "the Aim assist row steps up to Medium")
	row.get_meta("step").call(1)
	checks.check(Settings.aim_assist == AimAssist.Level.HIGH, "and then to High")
	row.get_meta("step").call(-2)
	row = _row(screen, "Touch scheme")
	row.get_meta("step").call(2)
	var assist_words: String = _row(screen, "Aim assist").get_meta("value").words
	checks.check(Settings.touch_scheme == Settings.TWO_THUMBS and Settings.aim_assist == AimAssist.Level.MEDIUM and assist_words == "MEDIUM",
		"picking Two thumbs puts aim assist from Low to Medium and shows it (%s)" % assist_words)
	checks.check(_row(screen, "Auto fire") != null and not Settings.auto_fire, "there's an Auto fire row, off to start with")
	_pad_layout(screen)
	screen._reset()
	checks.check(not Settings.invert_look and Settings.view_distance == 1200.0 and root.scaling_3d_scale == 1.0, "Defaults puts everything back and applies it")
	checks.check(Settings.pad_layout == Settings.PadLayout.XBOX and _face_bindings(JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y),
		"Defaults restores the Xbox face buttons")
	screen.free()


func _pad_layout(screen: SettingsScreen) -> void:
	var file := ConfigFile.new()
	file.load(TEST_FILE)
	file.erase_section_key("controls", "pad_layout")
	file.save(TEST_FILE)
	Settings.load_file()
	checks.check(Settings.pad_layout == Settings.PadLayout.XBOX and _face_bindings(JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y),
		"settings saved before gamepad layouts still use the Xbox face buttons")
	_row(screen, "Gamepad layout").get_meta("step").call(1)
	file.load(TEST_FILE)
	checks.check(file.get_value("controls", "pad_layout") == Settings.PadLayout.NINTENDO and _face_bindings(JOY_BUTTON_B, JOY_BUTTON_A, JOY_BUTTON_Y, JOY_BUTTON_X),
		"the Gamepad layout row saves and applies Nintendo face buttons to menus and play")
	var south := InputEventJoypadButton.new()
	south.button_index = JOY_BUTTON_A
	south.pressed = true
	var east := south.duplicate() as InputEventJoypadButton
	east.button_index = JOY_BUTTON_B
	checks.check(east.is_action_pressed("ui_accept") and not east.is_action_pressed("ui_cancel")
		and south.is_action_pressed("ui_cancel") and not south.is_action_pressed("ui_accept"),
		"Nintendo A accepts on the right and B cancels at the bottom")
	var bumper := south.duplicate() as InputEventJoypadButton
	bumper.button_index = JOY_BUTTON_LEFT_SHOULDER
	var trigger := InputEventJoypadMotion.new()
	trigger.axis = JOY_AXIS_TRIGGER_LEFT
	trigger.axis_value = 1.0
	checks.check(bumper.is_action_pressed("ski") and not bumper.is_action_pressed("jet")
		and bumper.is_action_pressed("jump") and trigger.is_action_pressed("jet")
		and east.is_action_pressed("jump") and east.is_action_pressed("ski")
		and not south.is_action_pressed("ski"),
		"left bumper and Nintendo A both jump and ski, and left trigger jets")
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	var reset_key := InputEventKey.new()
	reset_key.physical_keycode = KEY_R
	reset_key.pressed = true
	var shoulder := south.duplicate() as InputEventJoypadButton
	shoulder.button_index = JOY_BUTTON_RIGHT_SHOULDER
	checks.check(enter.is_action_pressed("ui_accept") and reset_key.is_action_pressed("practice_reset") and shoulder.is_action_pressed("next_weapon"),
		"changing gamepad layout leaves keyboard and shoulder bindings in place")
	Settings.reset()
	Settings.load_file()
	Settings.apply()
	checks.check(Settings.pad_layout == Settings.PadLayout.NINTENDO and _face_bindings(JOY_BUTTON_B, JOY_BUTTON_A, JOY_BUTTON_Y, JOY_BUTTON_X),
		"loading reapplies the saved layout without duplicating bindings")


func _face_bindings(a: JoyButton, b: JoyButton, x: JoyButton, y: JoyButton) -> bool:
	return (
		_only_face_button(a, [&"ui_accept", &"jump", &"ski"])
		and _only_face_button(b, [&"ui_cancel", &"board"])
		and _only_face_button(x, [&"use"])
		and _only_face_button(y, [&"next_weapon", &"practice_reset"])
	)


func _only_face_button(button: JoyButton, actions: Array[StringName]) -> bool:
	for action in actions:
		var found: Array[JoyButton] = []
		for event in InputMap.action_get_events(action):
			var pad := event as InputEventJoypadButton
			if pad != null and pad.button_index in Settings.NINTENDO_BUTTONS:
				found.append(pad.button_index)
		if found != [button]:
			return false
	return true


func _row(screen: Node, words: String) -> HBoxContainer:
	for row in screen.find_children("*", "HBoxContainer", true, false):
		if row.has_meta("step") and (row.get_child(0) as Label).text == words:
			return row
	return null


func _menu() -> void:
	var menu: MainMenu = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	checks.check(menu.home.visible and not menu.setup_screen.visible, "the main menu starts on its home screen")
	menu.show_setup()
	checks.check(menu.setup_screen.visible and not menu.home.visible, "Play opens match setup")
	var setup := menu.setup_screen.setup
	checks.check(setup.own_bots == MatchSetup.MAX_OWN_BOTS and setup.enemy_bots == MatchSetup.MAX_ENEMY_BOTS, "setup starts 7 and 8 bots with no saved choices")
	_row(menu.setup_screen, "Bots on their team").get_meta("step").call(-1)
	_row(menu.setup_screen, "Your team").get_meta("step").call(1)
	_row(menu.setup_screen, "Map").get_meta("step").call(1)
	var mode := _row(menu.setup_screen, "Mode")
	var captures := _row(menu.setup_screen, "Captures to win")
	mode.get_meta("step").call(1)
	checks.check(mode.visible and setup.hold and not captures.visible, "Test map can select Capture and Hold")
	var hold_setup := setup.duplicate()
	hold_setup.save()
	checks.check(MatchSetup.load_saved().hold, "the selected mode reloads on Test map")
	mode.get_meta("step").call(-1)
	checks.check(not setup.hold and captures.visible, "switching back to Capture the Flag shows the capture limit")
	mode.get_meta("step").call(1)
	mode.get_meta("step").call(1)
	var flag_row := _row(menu.setup_screen, "Classic flag")
	checks.check(setup.haul and not setup.hold and setup.mode == MatchSettings.Mode.HAUL and captures.visible and flag_row.visible
		and (captures.get_child(0) as Label).text == "Hauls to win", "Haul shows the haul limit and Classic flag")
	setup.duplicate().save()
	var reloaded := MatchSetup.load_saved()
	checks.check(reloaded.haul and not reloaded.hold, "Haul reloads")
	mode.get_meta("step").call(1)
	checks.check(not setup.haul and not setup.hold and (captures.get_child(0) as Label).text == "Captures to win", "the mode wraps back round to Capture the Flag")
	var started: Array[MatchSetup] = []
	menu.setup_screen.start_pressed.connect(func(chosen: MatchSetup) -> void: started.append(chosen))
	menu.setup_screen.start()
	checks.check(started.size() == 1 and started[0].enemy_bots == 7 and started[0].team == 1 and started[0].map == "test", "Start sends the choices")
	var again := MatchSetup.load_saved()
	checks.check(again.enemy_bots == 7 and again.team == 1 and again.map == "test", "the choices are remembered")
	menu.setup_screen.close()
	checks.check(menu.home.visible, "Back goes home")
	menu.show_settings()
	checks.check(menu.settings_screen.visible, "Settings opens")
	menu.settings_screen.close()
	menu.show_how_to()
	checks.check(menu.how_to.visible and menu.how_to.scheme == HowToPlay.Scheme.KEYBOARD, "How to play opens on the keyboard scheme on a computer")
	menu.how_to.show_scheme(HowToPlay.Scheme.TOUCH)
	checks.check(menu.how_to._controls.text.contains("JUMP"), "the touch tab shows the touch controls")
	menu.show_home()
	checks.check(menu.home.footnote == "Test map · 8 against 7 · bots", "the cover's footnote shows the chosen map and teams (%s)" % menu.home.footnote)
	checks.check(menu.get_viewport().gui_get_focus_owner() == menu.home.buttons[0] and menu.home.buttons[0].words == "QUICK", "Quick match, the first stop, has the focus on the home screen")
	var boxes: Array[Rect2] = []
	for button in menu.home.buttons:
		boxes.append(Rect2(button.position, button.size))
	var clear := true
	for a in boxes.size():
		var inside := Rect2(Vector2.ZERO, menu.home.size).encloses(boxes[a])
		clear = clear and inside and boxes[a].size.x >= InkUi.width(menu.home.buttons[a].words, InkUi.Face.BLACK, menu.home.buttons[a].font_size)
		for b in range(a + 1, boxes.size()):
			clear = clear and not boxes[a].intersects(boxes[b])
	checks.check(clear, "no stop's box overlaps another, leaves the screen or is narrower than its label")
	var play := menu.home.buttons[1]
	var training := menu.home.buttons[2]
	play.grab_focus()
	var down := InputEventJoypadButton.new()
	down.button_index = JOY_BUTTON_DPAD_DOWN
	down.pressed = true
	root.push_input(down)
	down.pressed = false
	root.push_input(down)
	checks.check(training.has_focus() and training.words == "TRAINING" and not play.has_focus() and not play.filled and not play.highlight_hover,
		"moving down with the controller moves the highlight off Play")
	var accept := InputEventJoypadButton.new()
	accept.button_index = JOY_BUTTON_A
	accept.pressed = true
	root.push_input(accept)
	accept.pressed = false
	root.push_input(accept)
	checks.check(menu.training.visible and not menu.home.visible and menu.training.drills_button.has_focus(), "controller confirm opens Training")
	var back := InputEventJoypadButton.new()
	back.button_index = JOY_BUTTON_B
	back.pressed = true
	root.push_input(back)
	back.pressed = false
	root.push_input(back)
	checks.check(menu.home.visible and training.has_focus(), "controller Back restores focus to Training")
	menu.free()


## Quick match: the same saved state gives the same match, it skips the last
## three maps, modes join once played, and the saved setup stays as it was.
func _quick() -> void:
	Settings.recent_maps.clear()
	Settings.modes_played.clear()
	var saved := MatchSetup.new()
	saved.map = "test"
	saved.team = 1
	saved.enemy_bots = 3
	saved.time_limit = 300.0
	saved.save()
	var menu := MainMenu.new()
	var first := QuickMatch.make()
	checks.check(QuickMatch.make().map == first.map and QuickMatch.make().mode == first.mode, "the same saved state picks the same match")
	checks.check(first.mode == MatchSettings.Mode.CTF and first.own_bots == 4 and first.enemy_bots == 5 and first.own_skill == BotDirector.NORMAL
		and first.time_limit == 720.0 and first.capture_limit == 3 and first.team == 0, "it's CTF, 5 against 5, Normal, 12 minutes and 3 captures")
	for name in QuickMatch.MAPS:
		var base_x: float = (load("res://scripts/world/%s.gd" % name) as GDScript).get_script_constant_map().get("BASE_X", 999.0)
		checks.check(base_x < 450.0 and GameMap.NAMES.has(name), "%s is a small or medium arena" % name)
	var recent: Array[String] = []
	var played: Array[int] = []
	var seen := {}
	for k in 12:
		var picked := QuickMatch.make(recent, played)
		seen[picked.map] = true
		checks.check(picked.map not in recent and picked.mode == MatchSettings.Mode.CTF, "pick %d avoids the last 3 maps and stays CTF" % k)
		recent.append(picked.map)
		if recent.size() > Settings.RECENT_MAPS:
			recent.pop_front()
	checks.check(seen.size() > 3, "over a run of picks, several maps come up (%d)" % seen.size())
	played.append(MatchSettings.Mode.HAUL)
	var haul_seen := false
	var hold_seen := false
	for k in 40:
		var picked := QuickMatch.make([("pick%d" % k)] as Array[String], played)
		haul_seen = haul_seen or picked.haul
		hold_seen = hold_seen or picked.hold
	checks.check(haul_seen and not hold_seen, "Haul joins the pick once played, Hold doesn't yet")
	played.append(MatchSettings.Mode.HOLD)
	hold_seen = false
	for k in 40:
		hold_seen = hold_seen or QuickMatch.make([("pick%d" % k)] as Array[String], played).hold
	checks.check(hold_seen, "Hold joins once played")
	Settings.note_match("test", MatchSettings.Mode.HAUL)
	Settings.note_match("ochre_fold", MatchSettings.Mode.CTF)
	Settings.note_match("copper_steps", MatchSettings.Mode.CTF)
	Settings.note_match("glass_ravine", MatchSettings.Mode.CTF)
	checks.check(Settings.recent_maps == (["ochre_fold", "copper_steps", "glass_ravine"] as Array[String]) and Settings.modes_played == ([MatchSettings.Mode.HAUL, MatchSettings.Mode.CTF] as Array[int]),
		"a started match keeps its map in the last 3 and its mode as played")
	Settings.recent_maps.clear()
	Settings.modes_played.clear()
	Settings.load_file()
	checks.check(Settings.recent_maps.size() == 3 and Settings.modes_played.size() == 2, "the recent maps and modes survive a save and load")
	var quick := QuickMatch.make()
	checks.check(quick.map not in Settings.recent_maps, "Quick match skips them")
	var home_started := menu.stops()[0]
	checks.check(home_started.words == "Quick", "Quick is the first stop on the trail")
	var after := MatchSetup.load_saved()
	checks.check(after.map == "test" and after.team == 1 and after.enemy_bots == 3 and after.time_limit == 300.0, "the saved Match setup is untouched")
	menu.free()


func _match() -> void:
	var chosen := MatchSetup.new()
	chosen.map = "test"
	chosen.team = 1
	chosen.own_bots = 2
	chosen.enemy_bots = 5
	chosen.own_skill = 4
	chosen.enemy_skill = 0
	chosen.time_limit = 300.0
	chosen.capture_limit = 3
	MatchSetup.current = chosen
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await ticks(60)
	var game: Match = main.game
	checks.check(game.countdown_end == Match.COUNTDOWN_TICKS and main.hud.countdown_number() in [1, 2, 3], "a match from the menu starts with the countdown (%d at tick %d)" % [main.hud.countdown_number(), game.tick])
	while game.counting_down():
		await ticks(1)
	checks.check(main.map is TestMap, "the chosen map loads")
	checks.check(main.game.fleet.hulls.size() == 10, "the Test map spawns all five vehicles for each team")
	checks.check(main.player.team == 1 and game.entities.size() == 8, "you're on the chosen team with 2 and 5 bots (%d soldiers)" % game.entities.size())
	var own := 0
	for brain: BotBrain in main.bots.brains:
		if brain.soldier.team == 1:
			own += 1
	checks.check(own == 2, "2 bots on your team")
	checks.check(main.bots.skill_levels == [0, 4], "skills go to the right teams (%s)" % [main.bots.skill_levels])
	checks.check(game.settings.capture_limit == 3 and game.time_left <= 300.0 and game.time_left > 290.0, "time limit and captures reach the match")

	# Hold the stick and FIRE, pause, let go while paused, and resume.
	var touch: TouchControls = main.touch
	main.input.set_device(LocalInput.Device.TOUCH)
	await process_frame
	var to_window := root.get_final_transform() * touch.get_global_transform_with_canvas()
	var held: Array[InputEventScreenTouch] = []
	for at: Vector2 in [touch.stick_home(), touch.button_centre(0)]:
		var press := InputEventScreenTouch.new()
		press.index = held.size()
		press.pressed = true
		press.position = to_window * at
		Input.parse_input_event(press)
		held.append(press)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = held[0].position + to_window.basis_xform(Vector2(0.0, -300.0))
	Input.parse_input_event(drag)
	await process_frame
	var was_held := touch.buttons & PlayerCommand.FIRE != 0 and touch.stick.length() > 0.5
	var pause_at := touch.pause_rect().get_center()
	await _touch_at(touch, 2, pause_at, true)
	var waited_for_release := not paused
	await _touch_at(touch, 2, pause_at, false)
	await process_frame
	checks.check(waited_for_release and paused and main.pause_menu.visible,
		"a touch opens the pause menu after release")
	for press in held:
		var lift := press.duplicate() as InputEventScreenTouch
		lift.pressed = false
		Input.parse_input_event(lift)
	await process_frame
	main.pause_menu.resume()
	await process_frame
	checks.check(was_held and touch.buttons == 0 and touch.stick == Vector2.ZERO, "touches held through a pause are let go")
	var marker := main.hud._clear_of_touch(touch.button_centre(TouchControls.ORDERS_BUTTON), 10.0) as Vector2
	checks.check(marker.distance_to(touch.button_centre(TouchControls.ORDERS_BUTTON)) >= touch.button_radius(TouchControls.ORDERS_BUTTON) + 9.9, "edge markers keep clear of the touch buttons")
	main.input.set_device(LocalInput.Device.KEYBOARD)
	await process_frame

	main.pause()
	var audio_clock: int = main.audio._clock
	var tick: int = game.tick
	await process_frame
	await process_frame
	await process_frame
	checks.check(paused and main.pause_menu.visible, "pause opens the pause menu and pauses the tree")
	checks.check(game.tick == tick, "the sim doesn't tick while paused (%d to %d)" % [tick, game.tick])
	checks.check(main.audio._clock == audio_clock, "the sound clock stops while paused")
	var pause_menu: PauseMenu = main.pause_menu
	var resume_button := root.gui_get_focus_owner()
	var settings_button := resume_button.find_next_valid_focus() as MenuKit.CoverButton
	settings_button.grab_focus()
	settings_button.pressed.emit()
	pause_menu.settings.close()
	checks.check(pause_menu.home.visible and settings_button.has_focus() and settings_button.words == "SETTINGS",
		"closing pause settings restores focus to Settings")
	Settings.view_distance = 600.0
	Settings.touch_size = 0.8
	main.pause_menu.settings.changed.emit()
	checks.check(main.camera.far == 600.0 and main.touch.scale_factor == 0.8, "settings changed while paused reach the match")
	Settings.touch_opacity = 0.3
	Settings.touch_swap = false
	main.touch.size = Vector2(1200.0, 600.0)
	var pause_x: float = main.touch.pause_rect().position.x
	var orders_x: float = main.touch.orders_rect().position.x
	var stick_x: float = main.touch.stick_home().x
	var fire_x: float = main.touch.button_centre(0).x
	Settings.touch_swap = true
	main.pause_menu.settings.changed.emit()
	await ticks(2)
	checks.check(main.touch.pause_rect().position.x > 600.0 and pause_x < 600.0 and main.touch.orders_rect().position.x < 600.0 and orders_x > 600.0
		and main.touch.stick_home().x > 600.0 and stick_x < 600.0 and main.touch.button_centre(0).x < 600.0 and fire_x > 600.0, "swapped touch layout mirrors the stick, buttons, pause and ORDERS")
	Settings.touch_swap = false
	Settings.touch_low = false
	var mid_fire: float = main.touch.button_centre(0).y
	var mid_home: float = main.touch.stick_home().y
	Settings.touch_low = true
	checks.check(main.touch.button_centre(0).y > mid_fire and main.touch.stick_home().y > mid_home, "touch_low puts FIRE and the stick lower than the middle layout")
	Settings.touch_low = false
	Settings.touch_swap = true
	main.pause_menu.resume()
	await ticks(5)
	main.hud.device = LocalInput.Device.TOUCH
	await ticks(5)
	checks.check(is_equal_approx(main.hud._map_button.modulate.a, 0.3), "the touch opacity setting changes the MAP button's opacity")
	Settings.touch_opacity = Settings.DEFAULT_TOUCH_OPACITY
	Settings.touch_swap = false
	await ticks(10)
	checks.check(not paused and game.tick > tick, "resume starts the sim again")

	await _check_stick_jet(main)
	_check_gyro(main)
	_check_aim_assist(main)
	await _check_two_thumbs(main)
	Settings.auto_ski = true
	var player: Soldier = main.player
	player.velocity = Vector3(20.0, 0.0, 0.0)
	main.input.set_device(LocalInput.Device.KEYBOARD)
	var grounded := player.grounded
	player.grounded = true
	Input.action_press("move_forward")
	var command: PlayerCommand = main.input.make_command(1.0 / 60.0)
	checks.check(command.buttons & PlayerCommand.SKI != 0, "auto ski skis when you push on faster than a run")
	Input.action_release("move_forward")
	command = main.input.make_command(1.0 / 60.0)
	checks.check(command.buttons & PlayerCommand.SKI == 0, "letting go stops auto ski on the ground")
	player.grounded = false
	command = main.input.make_command(1.0 / 60.0)
	checks.check(command.buttons & PlayerCommand.SKI != 0, "and it skis in the air")
	Input.action_press("move_back")
	command = main.input.make_command(1.0 / 60.0)
	Input.action_release("move_back")
	checks.check(command.buttons & PlayerCommand.SKI != 0, "pulling back in the air still skis")
	player.grounded = grounded
	Settings.auto_ski = false
	Input.action_press("move_forward")
	command = main.input.make_command(1.0 / 60.0)
	Input.action_release("move_forward")
	checks.check(command.buttons & PlayerCommand.SKI == 0, "and doesn't with it off")
	main.hud._on_match_over(-1)
	await ticks(2)
	var next_button: Button = main.hud._next_map_button
	var again: Button = main.hud._restart_button
	checks.check(main.hud.next_map_shown() and next_button.focus_mode == Control.FOCUS_ALL
		and absf(next_button.global_position.y - again.global_position.y) < 1.0 and next_button.global_position.x > again.global_position.x,
		"the end card offers Next map beside Restart")
	_next_map(main)
	main.free()
	MatchSetup.current = MatchSetup.new()


## Next map moves a Match setup on and saves it, and keeps a Quick match a
## Quick match without saving.
func _next_map(main: Node) -> void:
	var saved := MatchSetup.new()
	saved.map = "test"
	saved.team = 1
	saved.time_limit = 300.0
	saved.save()
	var next: MatchSetup = main.next_setup()
	var after := MatchSetup.load_saved()
	checks.check(not next.quick and next.map == GameMap.NAMES[(GameMap.NAMES.find("test") + 1) % GameMap.NAMES.size()]
		and after.map == next.map and after.team == 1, "Next map after a match saves the next map in the setup")
	saved.save()
	Settings.recent_maps.assign(["test"])
	main.setup.quick = true
	next = main.next_setup()
	main.setup.quick = false
	after = MatchSetup.load_saved()
	checks.check(next.quick and next.map in QuickMatch.MAPS and next.own_bots == QuickMatch.OWN_BOTS,
		"Next map after a Quick match is another Quick match")
	checks.check(after.map == "test" and after.team == 1 and after.time_limit == 300.0, "and leaves the saved Match setup untouched")


## A touch down or up on the touch controls at a point in their own space.
func _touch_at(touch: TouchControls, index: int, at: Vector2, pressed: bool) -> void:
	var to_window := root.get_final_transform() * touch.get_global_transform_with_canvas()
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = to_window * at
	Input.parse_input_event(event)
	await process_frame


func _check_stick_jet(main: Node) -> void:
	var touch: TouchControls = main.touch
	var home := touch.stick_home()
	var jet := PlayerCommand.JET
	Settings.touch_scheme = 0
	await _touch_at(touch, 0, home, true)
	await _touch_at(touch, 0, home, false)
	await _touch_at(touch, 0, home, true)
	checks.check(touch.buttons & jet == 0, "double-tap and hold does nothing with the jet scheme off")
	await _touch_at(touch, 0, home, false)
	Settings.touch_scheme = 1
	touch.release_all()
	await create_timer(0.4).timeout
	await _touch_at(touch, 0, home, true)
	checks.check(touch.buttons & jet == 0, "a single stick touch doesn't jet")
	await _touch_at(touch, 0, home, false)
	await _touch_at(touch, 0, home, true)
	checks.check(touch.buttons & jet != 0, "double-tap and hold on the stick jets")
	await _touch_at(touch, 0, home, false)
	checks.check(touch.buttons & jet == 0, "and stops when the touch lifts")
	await create_timer(0.4).timeout
	await _touch_at(touch, 0, home, true)
	checks.check(touch.buttons & jet == 0, "a second touch after 0.3 s is a new single touch")
	var to_window := root.get_final_transform() * touch.get_global_transform_with_canvas()
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = to_window * (home + Vector2(0.0, -touch.stick_radius() * 1.3))
	Input.parse_input_event(drag)
	await process_frame
	checks.check(touch.buttons & jet != 0 and touch.stick.y > 0.9, "pushing past the ring jets and still steers")
	Settings.touch_scheme = 0
	Input.parse_input_event(drag.duplicate())
	touch._update_buttons()
	checks.check(touch.buttons & jet == 0, "past the ring does nothing with the scheme off")
	await _touch_at(touch, 0, home, false)
	touch.release_all()
	Settings.touch_scheme = 0


## Gyro aim adds the fake turn rate to yaw while on, and nothing while off.
func _check_gyro(main: Node) -> void:
	var input: LocalInput = main.input
	input.set_device(LocalInput.Device.TOUCH)
	Settings.aim_assist = 0
	input.read_gyro = func() -> Vector3: return Vector3(0.0, 1.0, 0.0)
	input.read_gravity = func() -> Vector3: return Vector3(0.0, -9.8, 0.0)
	input.source.yaw = 0.0
	Settings.gyro = 0.0
	input.make_command(1.0 / 60.0)
	checks.check(input.source.yaw == 0.0, "gyro off doesn't turn")
	Settings.gyro = 1.0
	input.make_command(1.0 / 60.0)
	var want := (1.0 - LocalInput.GYRO_DEAD_ZONE) / 60.0
	checks.check(is_equal_approx(input.source.yaw, want), "gyro on turns left at the phone's rate (%.4f, want %.4f)" % [input.source.yaw, want])
	input.read_gravity = func() -> Vector3: return Vector3(0.0, 9.8, 0.0)
	input.make_command(1.0 / 60.0)
	checks.check(is_zero_approx(input.source.yaw), "the other landscape way up turns the other way (%.4f)" % input.source.yaw)
	input.read_gyro = func() -> Vector3: return Vector3(0.0, 0.03, 0.0)
	input.make_command(1.0 / 60.0)
	checks.check(is_zero_approx(input.source.yaw), "drift under the dead zone doesn't turn")
	input.read_gyro = Input.get_gyroscope
	input.read_gravity = Input.get_gravity
	Settings.gyro = 0.0
	Settings.aim_assist = 1


## Aim assist with an enemy hung in the air in front of you.
func _check_aim_assist(main: Node) -> void:
	var input: LocalInput = main.input
	var player: Soldier = main.player
	var enemy: Soldier = main.enemy
	var touch: TouchControls = main.touch
	input.set_device(LocalInput.Device.TOUCH)
	Settings.aim_assist = 1
	var up := player.global_position + Vector3.UP * 40.0
	player.global_position = up
	player.velocity = Vector3.ZERO
	player.weapon = player.weapons.find(Weapon.DISC)
	enemy.global_position = up + Vector3(0.0, 0.0, -25.0)
	enemy.velocity = Vector3.ZERO
	var aim := input.assist.find(player, 0.0, 0.0)
	checks.check(aim != null and aim.target_id == enemy.entity_id, "aim assist finds the enemy in front")
	if aim == null:
		return
	# A drag right, on the aim point and with the enemy behind you.
	var turned := func(yaw: float, pitch: float) -> float:
		input.source.yaw = yaw
		input.source.pitch = pitch
		touch._look = Vector2(10.0, 0.0)
		input.make_command(1.0 / 60.0)
		return absf(wrapf(input.source.yaw - yaw, -PI, PI))
	var full := 10.0 * input.touch_sensitivity * Settings.look_touch
	var near: float = turned.call(aim.yaw, aim.pitch)
	var away: float = turned.call(PI, 0.0)
	checks.check(near < full * 0.7 and near > full * 0.5, "aim assist slows look on an enemy (%.4f of %.4f)" % [near, full])
	checks.check(is_equal_approx(away, full), "and not looking away from one (%.4f)" % away)

	# The enemy runs right: the pull turns you right toward its lead while
	# you move, and not while you're idle.
	enemy.velocity = Vector3(10.0, 0.0, 0.0)
	var at_body := enemy.global_position + Vector3.UP * enemy.tuning.height * 0.5 - player.eye_transform().origin
	var body_yaw := atan2(-at_body.x, -at_body.z)
	input.source.yaw = body_yaw
	input.source.pitch = 0.0
	input.make_command(1.0 / 60.0)
	checks.check(input.source.yaw == body_yaw, "no pull while idle")
	touch.stick = Vector2(0.0, 1.0)
	input.make_command(1.0 / 60.0)
	var pulled := wrapf(input.source.yaw - body_yaw, -PI, PI)
	var step := AimAssist.PULL[1] / 60.0
	checks.check(pulled < 0.0 and absf(pulled) <= step * 1.01, "moving pulls toward the lead ahead of a running enemy (%.5f, step %.5f)" % [pulled, step])
	touch.stick = Vector2.ZERO

	# A mouse gets no slowdown and no pull.
	input.set_device(LocalInput.Device.KEYBOARD)
	input.source.yaw = aim.yaw
	input.source.pitch = aim.pitch
	enemy.velocity = Vector3.ZERO
	input._mouse_look = Vector2(-10.0, 0.0)
	input.make_command(1.0 / 60.0)
	var mouse_full := 10.0 * input.mouse_sensitivity * Settings.look_mouse
	checks.check(is_equal_approx(wrapf(input.source.yaw - aim.yaw, -PI, PI), mouse_full), "aim assist leaves the mouse alone")
	Settings.aim_assist = 1


## A touch event straight to the touch controls, in their own space, so
## time only passes when the check moves the clock on.
func _touch(touch: TouchControls, index: int, at: Vector2, pressed := true) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = at
	touch._input(event)


func _drag(touch: TouchControls, index: int, at: Vector2, from: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	event.relative = at - from
	touch._input(event)


func _check_two_thumbs(main: Node) -> void:
	var touch: TouchControls = main.touch
	var input: LocalInput = main.input
	var player: Soldier = main.player
	var enemy: Soldier = main.enemy
	input.set_device(LocalInput.Device.TOUCH)
	Settings.touch_scheme = Settings.TWO_THUMBS
	touch.release_all()
	var s := touch.design_unit()
	checks.check(not touch.button_shown(1) and not touch.button_shown(2), "two thumbs has no JET or JUMP on foot")

	# A flick up and back jumps; pushes to run don't.
	var home := touch.stick_home()
	var flicked := func(steps: Array) -> bool:
		touch._process(1.0)
		touch.take_pulses()
		_touch(touch, 0, home)
		var was := home
		for y: float in steps:
			touch._process(0.03)
			_drag(touch, 0, home + Vector2(0.0, y * s), was)
			was = home + Vector2(0.0, y * s)
		var jumped := touch.take_pulses() & PlayerCommand.JUMP != 0
		_touch(touch, 0, was, false)
		return jumped
	checks.check(flicked.call([-12.0, -26.0, -10.0]), "a quick flick up and back jumps")
	checks.check(not flicked.call([-20.0, -39.0, -45.0]), "a fast push forward to run doesn't jump")
	checks.check(not flicked.call([20.0, 5.0, -25.0, -40.0]), "pulling back then pushing forward doesn't jump")
	checks.check(not flicked.call([-25.0, -45.0, -37.0]), "settling back a little after a push doesn't jump")
	touch._process(1.0)
	_touch(touch, 0, home)
	var at := home
	for k in 8:
		touch._process(0.05)
		_drag(touch, 0, at + Vector2(0.0, -5.0 * s), at)
		at += Vector2(0.0, -5.0 * s)
	checks.check(touch.take_pulses() & PlayerCommand.JUMP == 0 and touch.stick.y > 0.9, "a slow push up runs without jumping")
	_drag(touch, 0, home + Vector2(0.0, -touch.stick_radius() * 1.3), at)
	checks.check(touch.buttons & PlayerCommand.JET != 0, "pushing past the ring jets")
	_touch(touch, 0, home, false)

	# Auto ski in two thumbs, with the setting off.
	Settings.auto_ski = false
	touch.release_all()
	player.velocity = Vector3(20.0, 0.0, 0.0)
	var command := input.make_command(1.0 / 60.0)
	checks.check(command.buttons & PlayerCommand.SKI != 0, "two thumbs skis by itself when you're fast")
	Settings.touch_scheme = 0
	command = input.make_command(1.0 / 60.0)
	checks.check(command.buttons & PlayerCommand.SKI == 0, "and the other schemes don't")
	Settings.touch_scheme = Settings.TWO_THUMBS

	# Only the left 30% starts the stick; a touch further in aims.
	touch.release_all()
	touch.take_look()
	var left_look := Vector2(touch.size.x * 0.4, touch.size.y * 0.15)
	_touch(touch, 2, left_look)
	_drag(touch, 2, left_look + Vector2(30.0 * s, 0.0), left_look)
	checks.check(touch.stick == Vector2.ZERO and touch.take_look().x > 0.0, "a left thumb touch past 30% of the width aims")
	_touch(touch, 2, left_look + Vector2(30.0 * s, 0.0), false)
	touch._process(0.5)

	# Hold still on the right to fire; a quick drag only looks.
	var look_at := Vector2(touch.size.x * 0.6, touch.size.y * 0.4)
	_touch(touch, 1, look_at)
	touch._process(0.05)
	checks.check(touch.buttons & PlayerCommand.FIRE == 0, "a look touch doesn't fire at once")
	touch._process(0.15)
	checks.check(touch.buttons & PlayerCommand.FIRE != 0, "held still for 0.15 s it fires")
	_drag(touch, 1, look_at + Vector2(60.0 * s, 0.0), look_at)
	touch._process(0.02)
	checks.check(touch.buttons & PlayerCommand.FIRE != 0 and touch.take_look().x > 0.0, "and keeps firing while it drags to aim")
	_touch(touch, 1, look_at, false)
	touch._process(0.02)
	checks.check(touch.buttons & PlayerCommand.FIRE == 0, "lifting it stops firing")
	_touch(touch, 1, look_at)
	_drag(touch, 1, look_at + Vector2(30.0 * s, 0.0), look_at)
	touch._process(0.5)
	checks.check(touch.buttons & PlayerCommand.FIRE == 0, "a quick drag looks without firing")
	_touch(touch, 1, look_at, false)

	# FIRE with the disc fires when you let go; with the chaingun while held.
	player.weapon = player.weapons.find(Weapon.DISC)
	var fire := touch.button_centre(0)
	_touch(touch, 2, fire)
	touch._process(0.3)
	checks.check(touch.buttons & PlayerCommand.FIRE == 0, "holding FIRE with the disc doesn't fire yet")
	touch.take_look()
	_drag(touch, 2, fire + Vector2(-20.0 * s, 0.0), fire)
	checks.check(touch.take_look().x < 0.0, "dragging from FIRE aims")
	_touch(touch, 2, fire, false)
	touch._process(0.01)
	checks.check(touch.buttons & PlayerCommand.FIRE != 0, "letting go of FIRE with the disc fires")
	touch._process(0.4)
	checks.check(touch.buttons & PlayerCommand.FIRE == 0, "for one shot")
	var chaingun := player.weapons.find(Weapon.CHAINGUN)
	_touch(touch, 2, fire)
	_touch(touch, 2, fire, false)
	if chaingun >= 0:
		player.weapon = chaingun
	touch._process(0.01)
	checks.check(chaingun >= 0 and touch.buttons & PlayerCommand.FIRE == 0, "switching weapon just after letting go cancels the shot")
	player.weapon = player.weapons.find(Weapon.DISC)
	_touch(touch, 2, fire)
	if chaingun >= 0:
		player.weapon = chaingun
	_touch(touch, 2, fire, false)
	touch._process(0.01)
	checks.check(chaingun >= 0 and touch.buttons & PlayerCommand.FIRE == 0, "switching weapon while FIRE is down doesn't fire on release")
	player.weapon = player.weapons.find(Weapon.DISC)
	var sniper := Weapon.all[Weapon.SNIPER]
	var weapons_were := player.weapons.duplicate()
	player.weapons[player.weapon] = Weapon.SNIPER
	_touch(touch, 1, look_at)
	touch._process(0.3)
	checks.check(sniper != null and touch.buttons & PlayerCommand.FIRE == 0, "holding still with the sniper rifle doesn't fire")
	_touch(touch, 1, look_at, false)
	player.weapons = weapons_were
	if chaingun >= 0:
		player.weapon = chaingun
		_touch(touch, 2, fire)
		checks.check(touch.buttons & PlayerCommand.FIRE != 0, "FIRE with the chaingun fires while held")
		_touch(touch, 2, fire, false)

	# The weapon strip: swipe right for next, left for previous, tap for next.
	var strip := touch.button_centre(TouchControls.WEAPON_BUTTON)
	checks.check(touch.swap_rect().end.y < fire.y - touch.button_radius(0), "the weapon strip sits above FIRE")
	touch.take_pulses()
	_touch(touch, 3, strip)
	_drag(touch, 3, strip + Vector2(25.0 * s, 0.0), strip)
	_touch(touch, 3, strip + Vector2(25.0 * s, 0.0), false)
	checks.check(touch.take_pulses() == PlayerCommand.NEXT_WEAPON, "a swipe right along the strip is the next weapon")
	_touch(touch, 3, strip)
	_drag(touch, 3, strip + Vector2(-25.0 * s, 0.0), strip)
	_touch(touch, 3, strip + Vector2(-25.0 * s, 0.0), false)
	checks.check(touch.take_pulses() == PlayerCommand.PREV_WEAPON, "a swipe left is the previous one")
	_touch(touch, 3, strip)
	_touch(touch, 3, strip, false)
	checks.check(touch.take_pulses() == PlayerCommand.NEXT_WEAPON, "a tap on the strip is the next weapon")
	var pack := touch.button_centre(TouchControls.PACK_BUTTON)
	checks.check(touch.button_radius(TouchControls.PACK_BUTTON) == 22.0 * s and pack.y < touch.swap_rect().position.y, "PACK, GREN and MINE are bigger, in a row above the strip")

	# Auto fire, with the chaingun on an enemy in front.
	if chaingun >= 0:
		player.weapon = chaingun
		var up := player.global_position + Vector3.UP * 40.0
		player.global_position = up
		player.velocity = Vector3.ZERO
		enemy.global_position = up + Vector3(0.0, 0.0, -25.0)
		enemy.velocity = Vector3.ZERO
		# Physics sees moved bodies after a step.
		await ticks(2)
		var aim := input.assist.find(player, 0.0, 0.0)
		if aim != null:
			input.source.yaw = aim.yaw
			input.source.pitch = aim.pitch
		touch.release_all()
		command = input.make_command(1.0 / 60.0)
		checks.check(aim != null and command.buttons & PlayerCommand.FIRE == 0, "auto fire is off to start with")
		Settings.auto_fire = true
		input.source.yaw = aim.yaw if aim != null else 0.0
		input.source.pitch = aim.pitch if aim != null else 0.0
		command = input.make_command(1.0 / 60.0)
		checks.check(command.buttons & PlayerCommand.FIRE != 0, "with it on the chaingun fires on an enemy")
		var mate: Soldier = null
		for node: Node in main.game.entities.values():
			var other := node as Soldier
			if other != null and other != player and other.team == player.team and not other.dead:
				mate = other
		if mate != null:
			var mate_was := mate.global_position
			mate.global_position = up + Vector3(0.0, 0.0, -12.0)
			await ticks(2)
			aim = input.assist.find(player, 0.0, 0.0)
			if aim == null:
				aim = AimAssist.Aim.new()
			input.source.yaw = aim.yaw
			input.source.pitch = aim.pitch
			command = input.make_command(1.0 / 60.0)
			checks.check(command.buttons & PlayerCommand.FIRE == 0, "and not with a teammate in the way")
			mate.global_position = mate_was
		input.source.yaw = PI
		input.source.pitch = 0.0
		command = input.make_command(1.0 / 60.0)
		checks.check(command.buttons & PlayerCommand.FIRE == 0, "and not looking away")
		Settings.auto_fire = false
	touch.release_all()
	Settings.touch_scheme = 0
	Settings.aim_assist = 1
