extends Node

## Pictures of the match flow: the start countdown on the HUD, the OVERTIME
## clock, the end card with Next map and the Overtime row in match setup, and
## quits. It needs a screen:
##   DISPLAY=:0 ANDROID_ADB_SERVER_PORT=5052 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --resolution 1280x720 --path . res://tools/shots/p4_shot.tscn
## Saves in /srv/downloads/temp/debug/portager/p4 as countdown.png,
## overtime.png, end.png and setup.png. Uses its own settings file.

const FOLDER := "/srv/downloads/temp/debug/portager/p4/"


func _ready() -> void:
	for i in 3:
		await get_tree().process_frame
	Settings.path = "user://shot-settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	DirAccess.make_dir_recursive_absolute(FOLDER)
	MatchSetup.current = MatchSetup.new()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	var player: Soldier = main.player
	var game: Match = main.game
	main.input.source.yaw = -PI * 0.5 if player.team == 0 else PI * 0.5
	main.input.source.pitch = -0.08
	while game.countdown_left() > 100:
		await get_tree().physics_frame
	await _save("countdown", 2)
	while game.counting_down():
		await get_tree().physics_frame
	game.overtime = true
	game.time_left = 150.0
	await _save("overtime")
	game.overtime = false
	game.match_over.emit(player.team)
	await _save("end")
	main.queue_free()
	await get_tree().process_frame
	var menu: MainMenu = load("res://scenes/menu.tscn").instantiate()
	add_child(menu)
	menu.show_setup()
	# Scrolled to the bottom, where the Overtime row is.
	var scroll := menu.setup_screen.find_children("*", "ScrollContainer", true, false)
	await get_tree().process_frame
	if not scroll.is_empty():
		(scroll[0] as ScrollContainer).scroll_vertical = 100000
	await _save("setup")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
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
