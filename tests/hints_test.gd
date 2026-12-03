extends SceneTree

## Checks the first-time hints: each shows once, the shown flags survive a
## save and load, Show hints off shows none, Reset hints brings them back, a
## hint names the right control for keyboard, gamepad and touch, a match's
## HUD puts the hint in its feed for a while, and a drill has no HUD and so
## no hints. Uses its own settings file, not yours.
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . -s tests/hints_test.gd

const TEST_FILE := "user://hints-test-settings.cfg"

var checks := TestWorld.Checks.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Settings.path = TEST_FILE
	_remove()
	Settings.show_hints = true
	Settings.hints_shown.clear()
	_words()
	await _match()
	await _drill()
	_remove()
	checks.finish(self)


func _remove() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_FILE))


## Marks every hint but one as shown.
func _only(key: String) -> void:
	Settings.hints_shown.clear()
	for other in Hints.KEYS:
		if other != key:
			Settings.hints_shown.append(other)


func _words() -> void:
	var keys := LocalInput.Device.KEYBOARD
	var pad := LocalInput.Device.GAMEPAD
	var touch := LocalInput.Device.TOUCH
	for key in Hints.KEYS:
		checks.check(not Hints.words(key, keys).is_empty(), "%s has words" % key)
	checks.check(Hints.words("grab", keys).contains("Press X") and Hints.words("grab", keys).contains("your stand"), "keyboard grab hint: %s" % Hints.words("grab", keys))
	checks.check(Hints.words("grab", pad).contains("D-pad down"), "gamepad grab hint names the D-pad: %s" % Hints.words("grab", pad))
	checks.check(Hints.words("grab", touch).contains("Tap PASS"), "touch grab hint names PASS: %s" % Hints.words("grab", touch))
	checks.check(Hints.words("grab", keys, true).contains("enemy drop"), "a pod goes to the enemy drop")
	checks.check(Hints.words("board", keys).contains("Press R") and Hints.words("board", pad).contains("Press B") and Hints.words("board", touch).contains("Tap BOARD"), "the board hint follows the scheme")
	Settings.pad_layout = Settings.PadLayout.NINTENDO
	checks.check(Hints.words("board", pad).contains("Press A"), "the gamepad's face buttons follow the Nintendo layout")
	Settings.pad_layout = Settings.PadLayout.XBOX
	checks.check(Hints.words("energy", keys).contains("right click") and Hints.words("energy", pad).contains("left trigger") and Hints.words("energy", touch).contains("JET"), "the energy hint names the jet control")
	checks.check(Hints.words("death", keys).contains("Press I") and Hints.words("death", pad).contains("left stick") and Hints.words("death", touch).contains("LOADOUT"), "the death hint names the loadout control")


func _match() -> void:
	MatchSetup.current = MatchSetup.new()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await physics_frame
	var game: Match = main.game
	var player: Soldier = main.player
	game.countdown_end = 0
	player.energy = 0.0
	# Each hint once.
	_only("energy")
	var first := Hints.new().update(1.0, game, player, LocalInput.Device.KEYBOARD)
	checks.check(first.contains("Low energy") and first.contains("right click"), "low energy gives its hint: %s" % first)
	checks.check("energy" in Settings.hints_shown, "and it's marked shown")
	checks.check(Hints.new().update(1.0, game, player, LocalInput.Device.KEYBOARD).is_empty(), "it doesn't show again")
	# The shown flags survive a save and load.
	Settings.save_file()
	Settings.hints_shown.clear()
	Settings.load_file()
	checks.check(Settings.hints_shown.size() == Hints.KEYS.size() and Settings.show_hints, "the shown flags survive a save and load")
	# Show hints off.
	_only("energy")
	Settings.show_hints = false
	checks.check(Hints.new().update(1.0, game, player, LocalInput.Device.KEYBOARD).is_empty(), "Show hints off shows none")
	Settings.save_file()
	Settings.show_hints = true
	Settings.load_file()
	checks.check(not Settings.show_hints, "and the choice is saved")
	Settings.show_hints = true
	# Reset.
	Settings.reset_hints()
	checks.check(Settings.hints_shown.is_empty(), "Reset hints clears the shown ones")
	_only("energy")
	Settings.hints_shown.erase("energy")
	checks.check(Hints.new().update(1.0, game, player, LocalInput.Device.GAMEPAD).contains("left trigger"), "and the hint shows again, in gamepad words")
	# The settings rows.
	var screen := SettingsScreen.new()
	root.add_child(screen)
	var reset := screen.find_child("ResetHints", true, false) as Button
	checks.check(reset != null, "Settings has a Reset hints button")
	Settings.show_hints = false
	Settings.hints_shown.append("grab")
	reset.pressed.emit()
	checks.check(Settings.hints_shown.is_empty(), "the button makes them show again")
	screen.free()
	Settings.show_hints = true
	# Death, and one hint at a time.
	_only("death")
	player.dead = true
	var death := Hints.new()
	checks.check(death.update(1.0, game, player, LocalInput.Device.TOUCH).contains("Tap LOADOUT"), "a first death gives the loadout hint in touch words")
	player.dead = false
	Settings.hints_shown.clear()
	player.energy = 0.0
	var spaced := Hints.new()
	var count := 0
	for k in 4:
		count += 1 if not spaced.update(0.5, game, player, LocalInput.Device.KEYBOARD).is_empty() else 0
	checks.check(count == 1, "hints come one at a time, with a gap (%d in 2 seconds)" % count)
	# In the HUD's feed.
	_only("energy")
	Settings.hints_shown.erase("energy")
	player.energy = 0.0
	for k in 30:
		await physics_frame
		await process_frame
	var found := false
	for line in main.hud.feed_text():
		found = found or line.contains("Low energy")
	checks.check(found and main.hud._lines.back().left > Hints.SHOW_TIME - 4.0 and main.hud._lines.back().left > Hud.FEED_TIME, "the HUD shows it in the feed for longer than a normal line")
	main.queue_free()
	await process_frame


func _drill() -> void:
	_remove()
	Settings.hints_shown.clear()
	TrainingDrill.selected = TrainingDrill.Kind.FLAG
	var drill: Node = load("res://scenes/training_drill.tscn").instantiate()
	root.add_child(drill)
	for i in 30:
		await physics_frame
	checks.check(drill.find_child("Hud", true, false) == null and Settings.hints_shown.is_empty(), "a drill has no HUD and shows no hints")
	drill.queue_free()
	await process_frame
