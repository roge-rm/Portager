extends SceneTree

## Checks the local profile: a finished match adds to the totals and sets
## records with its map and date, a record only improves, the totals and
## records survive a save and load, a corrupt or odd file resets without
## crashing, a drill doesn't count, and the Records screen and the cover's
## Records stop show it.
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . -s tests/records_test.gd

const TEST_PATH := "user://records-test.cfg"
const TEST_SETTINGS := "user://records-test-settings.cfg"

var checks := TestWorld.Checks.new()


func _initialize() -> void:
	_run.call_deferred()


func _clear() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))


func _run() -> void:
	Profile.path = TEST_PATH
	Settings.path = TEST_SETTINGS
	_clear()
	_profile()
	_played()
	await _match()
	_corrupt()
	await _drill()
	await _screens()
	_clear()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	checks.finish(self)


func _stats(speed: float, capture: float, pass_m: float, kill_m: float, captures: int) -> Dictionary:
	return {"won": true, "captures": captures, "hauls": 0, "kills": 4, "passes": 2, "midairs": 1,
		"seconds": 720.0, "top_speed": speed, "fastest_capture": capture, "longest_pass": pass_m, "longest_kill": kill_m}


func _profile() -> void:
	var profile := Profile.load_file()
	checks.check(profile.totals.matches == 0.0 and profile.records.is_empty(), "no file gives an empty profile")
	var set := profile.add_match(_stats(50.0, 30.0, 80.0, 120.0, 2), "Ochre Fold", "2026-01-02")
	checks.check(set.size() == 5, "a first match sets all five records")
	checks.check(profile.totals.matches == 1.0 and profile.totals.wins == 1.0 and profile.totals.kills == 4.0 and profile.totals.captures == 2.0
		and profile.totals.passes == 2.0 and profile.totals.midairs == 1.0 and profile.totals.seconds == 720.0, "the totals add up")
	checks.check(profile.records.top_speed.map == "Ochre Fold" and profile.records.top_speed.date == "2026-01-02", "a record keeps its map and date")
	set = profile.add_match(_stats(40.0, 45.0, 60.0, 100.0, 1), "Greenfall Terraces", "2026-02-03")
	checks.check(set.is_empty() and profile.records.top_speed.value == 50.0 and profile.records.fastest_capture.value == 30.0
		and profile.records.longest_pass.value == 80.0 and profile.records.most_captures.value == 2.0, "worse numbers leave the records alone")
	checks.check(profile.totals.matches == 2.0 and profile.totals.captures == 3.0, "but the totals still add")
	set = profile.add_match(_stats(55.0, 20.0, 80.0, 0.0, 2), "Caldera Relay", "2026-03-04")
	checks.check(set.size() == 2 and "top_speed" in set and "fastest_capture" in set and profile.records.fastest_capture.value == 20.0
		and profile.records.top_speed.map == "Caldera Relay" and profile.records.longest_pass.map == "Ochre Fold",
		"a better speed and a quicker capture replace theirs, a tied pass doesn't")
	profile.add_match({"won": false}, "Ochre Fold", "2026-03-05")
	checks.check(profile.records.top_speed.value == 55.0 and profile.totals.wins == 3.0, "a match with no stats keeps the records")
	var loaded := Profile.load_file()
	checks.check(loaded.totals == profile.totals and loaded.records == profile.records, "the profile survives a save and load")
	checks.check(Profile.describe("top_speed", 55.4) == "55 m/s" and Profile.describe("fastest_capture", 20.0) == "20.0 s"
		and Profile.describe("longest_kill", 212.4) == "212 m" and Profile.describe_total("seconds", 5400.0) == "1.5", "values show with their units")


## A match played in the main scene and ended with a win.
func _match() -> void:
	_clear()
	MatchSetup.current = MatchSetup.new()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await physics_frame
	var game: Match = main.game
	var player: Soldier = main.player
	var row := MatchResults.empty_row()
	row[MatchResults.Stat.CAPTURES] = 2
	row[MatchResults.Stat.KILLS] = 5
	game.results.counts[player.entity_id] = row
	var bests := MatchResults.empty_best()
	bests[MatchResults.Best.TOP_SPEED] = 61.0
	bests[MatchResults.Best.MIDAIRS] = 2
	game.results.bests[player.entity_id] = bests
	game._end(player.team)
	var profile := Profile.load_file()
	checks.check(profile.totals.matches == 1.0 and profile.totals.wins == 1.0 and profile.totals.captures == 2.0
		and profile.totals.kills == 5.0 and profile.totals.midairs == 2.0, "a finished match updates the saved profile")
	checks.check(profile.records.top_speed.value == 61.0 and profile.records.most_captures.value == 2.0
		and not profile.records.top_speed.map.is_empty() and profile.records.top_speed.date.length() == 10, "and sets records with a map and a date")
	checks.check("top_speed" in main.recorder.new_records and main.hud.callouts.waiting.is_empty()
		and main.hud._end_records.visible and main.hud._end_records.text.contains("New record: top speed 61 m/s"), "a new record is a line in the end card, not a banner")
	main.results_board.open()
	checks.check(main.results_board.record_line.visible and main.results_board.record_line.text.contains("Top speed 61 m/s"), "the results board tags the record")
	game.match_over.emit(player.team)
	checks.check(Profile.load_file().totals.matches == 1.0, "a match is only counted once")
	main.queue_free()
	await process_frame
	# A lower result leaves the record, and no callout.
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await physics_frame
	main.game.results.bests[main.player.entity_id] = MatchResults.empty_best()
	main.game._end(1 - main.player.team)
	profile = Profile.load_file()
	checks.check(profile.totals.matches == 2.0 and profile.totals.wins == 1.0 and profile.records.top_speed.value == 61.0
		and not main.hud._end_records.visible, "a later match with less keeps the record and has no record line")
	main.queue_free()
	await process_frame


## Time played counts from the end of the countdown, or from a later join.
func _played() -> void:
	var game := Match.new(1)
	game.start_countdown()
	var recorder := MatchRecorder.new(game, null)
	game.tick = game.countdown_end + 600
	checks.check(is_equal_approx(recorder.played_seconds(), 10.0), "time played leaves out the countdown (%.2f s)" % recorder.played_seconds())
	game.tick = 5000
	var late := MatchRecorder.new(game, null)
	game.tick = 6200
	checks.check(is_equal_approx(late.played_seconds(), 20.0), "and a late join counts from the join (%.2f s)" % late.played_seconds())
	game.free()


func _corrupt() -> void:
	for text in ["this is { not a config file\n[[[", "[totals]\nmatches=\"lots\"\nkills=-5\n[top_speed]\nvalue=\"fast\"\n", ""]:
		var file := FileAccess.open(TEST_PATH, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		var profile := Profile.load_file()
		checks.check(profile.totals.matches == 0.0 and profile.totals.kills == 0.0 and profile.records.is_empty(),
			"an unreadable or odd profile is reset (%d characters)" % text.length())
		profile.add_match(_stats(30.0, 0.0, 0.0, 0.0, 0), "Ochre Fold", "2026-01-01")
		checks.check(Profile.load_file().totals.matches == 1.0, "and can be saved over")


func _drill() -> void:
	_clear()
	TrainingDrill.selected = TrainingDrill.Kind.FLAG
	var drill: Node = load("res://scenes/training_drill.tscn").instantiate()
	root.add_child(drill)
	for i in 30:
		await physics_frame
	drill.game.match_over.emit(0)
	checks.check(not FileAccess.file_exists(TEST_PATH) and not "recorder" in drill, "a drill doesn't count")
	drill.queue_free()
	await process_frame


func _screens() -> void:
	_clear()
	var profile := Profile.new()
	profile.add_match(_stats(48.0, 12.5, 70.0, 150.0, 3), "Ochre Fold", "2026-04-05")
	var menu: MainMenu = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	await process_frame
	var words: Array[String] = []
	for button in menu.home.buttons:
		words.append(button.words)
	checks.check(words.find("TRAINING") + 1 == words.find("RECORDS"), "Records comes right after Training")
	menu.home.buttons[words.find("RECORDS")].grab_focus()
	menu.home.buttons[words.find("RECORDS")].pressed.emit()
	checks.check(menu.records.visible and not menu.home.visible and root.gui_get_focus_owner() == menu.records.scroll, "the Records stop opens the screen with focus")
	menu.records.close()
	checks.check(menu.home.visible and root.gui_get_focus_owner() == menu.home.buttons[words.find("RECORDS")], "Back goes home with focus on Records")
	menu.show_records()
	var escape := InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	Input.parse_input_event(escape)
	await process_frame
	await process_frame
	checks.check(menu.home.visible, "ui_cancel closes the screen")
	menu.records.refresh(profile)
	var text := _texts(menu.records.rows)
	checks.check("Ochre Fold" in text and "48 m/s" in text and "12.5 s" in text and "150 m" in text and "2026-04-05" in text, "the table shows the records with map and date")
	checks.check("0.2" in text and "None yet" not in text, "and the totals show hours")
	menu.records.refresh(Profile.new())
	checks.check("None yet" in _texts(menu.records.rows), "an empty profile says none yet")
	menu.queue_free()
	await process_frame


func _texts(node: Node) -> Array[String]:
	var found: Array[String] = []
	if node is Label:
		found.append(node.text)
	for child in node.get_children():
		found.append_array(_texts(child))
	return found
