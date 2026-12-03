extends Node

## Pictures of a callout banner in play, with a teammate's callout in the
## feed, and of the results board with its awards. It needs a screen:
##   DISPLAY=:0 ANDROID_ADB_SERVER_PORT=5052 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --resolution 1280x720 --path . res://tools/shots/p7_shot.tscn
## Pass a size after -- (like -- 1024x768) to add it to the file names.
## Saves in /srv/downloads/temp/debug/portager/p7 as callout.png and
## awards.png. Uses its own settings file.

const FOLDER := "/srv/downloads/temp/debug/portager/p7/"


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
	MatchSetup.current = MatchSetup.new()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	var player: Soldier = main.player
	var game: Match = main.game
	while game.counting_down():
		await get_tree().physics_frame
	var mate: Soldier = null
	var ids := game.entities.keys()
	ids.sort()
	for id: int in ids:
		var each := game.soldier(id)
		if each != null and each != player and each.team == player.team:
			mate = each
			break
	game.callout.emit(mate.entity_id, MatchResults.Callout.DOUBLE, 0.0)
	game.callout.emit(player.entity_id, MatchResults.Callout.LONG_SHOT, 182.0)
	await get_tree().create_timer(0.5).timeout
	await _save("callout" + suffix, 2)
	# Results for an end of match board.
	var count := 0
	for id: int in ids:
		var each := game.soldier(id)
		if each == null:
			continue
		count += 1
		var row := MatchResults.empty_row()
		row[MatchResults.Stat.KILLS] = (count * 3) % 7
		row[MatchResults.Stat.CAPTURES] = 2 if count == 3 else 0
		row[MatchResults.Stat.RETURNS] = count % 4
		row[MatchResults.Stat.PASSES] = count % 3
		game.results.counts[id] = row
		var bests := MatchResults.empty_best()
		bests[MatchResults.Best.TOP_SPEED] = 30.0 + count * 2.7
		bests[MatchResults.Best.MIDAIRS] = 4 if each == player else 0
		game.results.bests[id] = bests
	game._end(player.team)
	await get_tree().create_timer(0.3).timeout
	main.results_board.open()
	await _save("awards" + suffix)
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
