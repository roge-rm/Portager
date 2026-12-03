extends Node

## Pictures of the title with its Quick match stop, a hint line in the feed
## and the end card with a new record line. It needs a screen:
##   DISPLAY=:0 ANDROID_ADB_SERVER_PORT=5052 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --resolution 1280x720 --path . res://tools/shots/p10_shot.tscn
## Pass a size after -- (like -- 1024x768) for the title alone at that size.
## Saves in /srv/downloads/temp/debug/portager/p10 as title.png, hint.png and
## endcard.png. Uses its own settings and profile files.

const FOLDER := "/srv/downloads/temp/debug/portager/p10/"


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
	profile.add_match({"won": true, "captures": 1, "top_speed": 41.0, "seconds": 600.0}, "Ochre Fold", "2026-11-28")
	profile.save()
	var menu: MainMenu = load("res://scenes/menu.tscn").instantiate()
	add_child(menu)
	for i in 4:
		await get_tree().process_frame
	menu.home.buttons[0].grab_focus()
	await _save("title" + suffix)
	if not suffix.is_empty():
		_finish()
		return
	menu.queue_free()
	await get_tree().process_frame
	MatchSetup.current = MatchSetup.new()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	var game: Match = main.game
	var player: Soldier = main.player
	while game.counting_down():
		await get_tree().physics_frame
	player.energy = 0.0
	for i in 40:
		await get_tree().physics_frame
	await _save("hint", 5)
	var row := MatchResults.empty_row()
	row[MatchResults.Stat.CAPTURES] = 3
	game.results.counts[player.entity_id] = row
	var bests := MatchResults.empty_best()
	bests[MatchResults.Best.TOP_SPEED] = 63.0
	game.results.bests[player.entity_id] = bests
	game._end(player.team)
	await _save("endcard", 20)
	_finish()


func _finish() -> void:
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
