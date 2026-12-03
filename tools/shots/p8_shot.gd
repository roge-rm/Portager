extends Node

## Pictures of the title with its Records stop, the Records screen and a NEW
## RECORD callout. It needs a screen:
##   DISPLAY=:0 ANDROID_ADB_SERVER_PORT=5052 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --resolution 1280x720 --path . res://tools/shots/p8_shot.tscn
## Pass a size after -- (like -- 1024x768) to add it to the file names.
## Saves in /srv/downloads/temp/debug/portager/p8 as title.png, records.png
## and callout.png. Uses its own settings and profile files.

const FOLDER := "/srv/downloads/temp/debug/portager/p8/"


func _ready() -> void:
	for i in 3:
		await get_tree().process_frame
	var suffix := ""
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		suffix = "-" + args[0]
		var parts := args[0].split("x")
		get_window().size = Vector2i(int(parts[0]), int(parts[1]))
		for i in 3:
			await get_tree().process_frame
	Settings.path = "user://shot-settings.cfg"
	Profile.path = "user://shot-profile.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Profile.path))
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var profile := Profile.new()
	profile.add_match({"won": true, "captures": 2, "kills": 14, "passes": 5, "midairs": 3, "seconds": 11400.0, "top_speed": 63.0,
		"fastest_capture": 18.4, "longest_pass": 92.0, "longest_kill": 231.0}, "Saltwake Flats", "2026-11-21")
	profile.add_match({"won": false, "captures": 1, "kills": 6, "passes": 1, "seconds": 8000.0, "top_speed": 41.0,
		"longest_pass": 40.0}, "Ochre Fold", "2026-11-28")
	profile.totals.matches = 37.0
	profile.totals.wins = 21.0
	profile.save()
	var menu: MainMenu = load("res://scenes/menu.tscn").instantiate()
	add_child(menu)
	for i in 4:
		await get_tree().process_frame
	menu.home.buttons[2].grab_focus()
	await _save("title" + suffix)
	menu.show_records()
	await _save("records" + suffix)
	menu.queue_free()
	await get_tree().process_frame
	MatchSetup.current = MatchSetup.new()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	var game: Match = main.game
	var player: Soldier = main.player
	while game.counting_down():
		await get_tree().physics_frame
	var row := MatchResults.empty_row()
	row[MatchResults.Stat.CAPTURES] = 3
	game.results.counts[player.entity_id] = row
	var bests := MatchResults.empty_best()
	bests[MatchResults.Best.TOP_SPEED] = 71.0
	game.results.bests[player.entity_id] = bests
	game._end(player.team)
	await _save("callout" + suffix, 20)
	main.results_board.open()
	await _save("board" + suffix)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Profile.path))
	get_tree().quit()


func _save(what: String, frames := 12) -> void:
	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var path := FOLDER + what + ".png"
	if get_viewport().get_texture().get_image().save_png(path) != OK:
		push_error("Could not save " + path)
		get_tree().quit(1)
		return
	print("Saved ", path)
