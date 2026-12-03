extends Node

## Pictures of the view at rest and at 60 m/s, and frame times at speed with
## Speed effects on and off, then quits. It needs a screen:
##   DISPLAY=:0 ANDROID_ADB_SERVER_PORT=5052 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --resolution 1280x720 --path . res://tools/shots/p5_shot.tscn -- [map] [fov]
## Saves in /srv/downloads/temp/debug/portager/p5 as rest.png, speed.png and
## speed-off.png, and prints render cpu and gpu time per frame. Uses its own
## settings file.

const FOLDER := "/srv/downloads/temp/debug/portager/p5/"


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var args := OS.get_cmdline_user_args()
	Settings.path = "user://shot-settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	DirAccess.make_dir_recursive_absolute(FOLDER)
	Settings.reset()
	var tag := ""
	if args.size() > 1:
		Settings.fov = float(args[1])
		tag = "-fov" + args[1]
	GameMap.chosen = args[0] if not args.is_empty() else "ochre_fold"
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	var game: Match = main.game
	var map: GameMap = main.map
	var player: Soldier = main.player
	for k in 6:
		main.bots.add_bot(k % 2, map.spawn_point(k % 2, k % 8))
	while game.counting_down():
		await get_tree().physics_frame
	var x: float = map.base_x(0) + 60.0
	var dir := 1.0 if player.team == 0 else -1.0
	player.global_position = Vector3(x, map.height_at(x, 0.0) + 0.5, 0.0)
	main.input.source.yaw = -PI * 0.5 * dir
	main.input.source.pitch = -0.08
	for i in 20:
		await get_tree().physics_frame
	game.process_mode = Node.PROCESS_MODE_DISABLED
	main.bots.process_mode = Node.PROCESS_MODE_DISABLED
	player.velocity = Vector3.ZERO
	await _save("rest" + tag, 40)
	player.velocity = Vector3(-dir * 60.0, 0.0, 0.0)
	await _save("speed" + tag, 150)
	print("fov at speed: ", main.camera.fov)
	await _measure("effects on", main.camera)
	Settings.speed_effects = false
	await _save("speed-off" + tag, 150)
	print("fov at speed, effects off: ", main.camera.fov)
	await _measure("effects off", main.camera)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	get_tree().quit()


func _measure(label: String, _camera: Camera3D) -> void:
	var viewport := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	for i in 30:
		await get_tree().process_frame
	var cpu := 0.0
	var gpu := 0.0
	var frames := 400
	var started := Time.get_ticks_usec()
	for i in frames:
		await RenderingServer.frame_post_draw
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(viewport)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
	print("%s: render cpu %.3f ms, gpu %.3f ms, frame %.3f ms" % [label, cpu / frames, gpu / frames, (Time.get_ticks_usec() - started) / 1000.0 / frames])


func _save(what: String, frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var path := FOLDER + what + ".png"
	if get_viewport().get_texture().get_image().save_png(path) != OK:
		push_error("Could not save " + path)
		get_tree().quit(1)
		return
	print("Saved ", path)
