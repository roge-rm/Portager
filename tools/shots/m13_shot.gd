extends Node

## Pictures of the M13 screens and drills at one window size, and quits. It
## needs a screen:
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --resolution 1280x720 --path . res://tools/shots/m13_shot.tscn
## Saves in /srv/downloads/temp/debug/portager/m13 (or PORTAGER_SHOT_DIR) as
## <width>-<what>.png: training, drills, ladder (Haul open), howto-touch,
## howto-keyboard, howto-gamepad, howto-rules, and each drill in play:
## cargo-start, cargo-run, pass-start, pass-touch, pass-flight, pass-return,
## tow-start, tow-board, tow-hooked. Uses its own settings file.

const FOLDER := "/srv/downloads/temp/debug/portager/m13"

var folder := FOLDER
var tag := ""


func _ready() -> void:
	var chosen := OS.get_environment("PORTAGER_SHOT_DIR")
	if not chosen.is_empty():
		folder = chosen
	DirAccess.make_dir_recursive_absolute(folder)
	for i in 3:
		await get_tree().process_frame
	tag = str(get_window().size.x)
	Settings.path = "user://m13-shot.cfg"
	var file := ConfigFile.new()
	file.set_value("ladder", "completed_round", BotLadder.Round.HOLD)
	file.set_value("practice", "best_ticks", 5400)
	file.save(Settings.path)

	var menu: MainMenu = load("res://scenes/menu.tscn").instantiate()
	add_child(menu)
	menu.show_training()
	await _save("training")
	menu.show_drills()
	await _save("drills")
	menu.show_ladder()
	await _save("ladder")
	var scroll := menu.how_to.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer
	menu.show_how_to()
	for scheme in 3:
		menu.how_to.show_scheme([HowToPlay.Scheme.TOUCH, HowToPlay.Scheme.KEYBOARD, HowToPlay.Scheme.GAMEPAD][scheme])
		scroll.scroll_vertical = 0
		await _save("howto-" + ["touch", "keyboard", "gamepad"][scheme])
	menu.how_to.show_scheme(HowToPlay.Scheme.KEYBOARD)
	await _frames(3)
	scroll.scroll_vertical = int(menu.how_to._controls.size.y)
	await _save("howto-rules")
	scroll.scroll_vertical = int(menu.how_to._controls.size.y + 300.0 * MenuKit.U)
	await _save("howto-rules-end")
	menu.queue_free()
	await _frames(2)

	await _cargo()
	await _pass()
	await _tow()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	get_tree().quit()


func _drill(kind: TrainingDrill.Kind) -> TrainingDrill:
	TrainingDrill.selected = kind
	var drill: TrainingDrill = load("res://scenes/training_drill.tscn").instantiate()
	add_child(drill)
	await _frames(25)
	return drill


func _cargo() -> void:
	var drill := await _drill(TrainingDrill.Kind.CARGO)
	await _save("cargo-start")
	for action in ["move_forward", "jump", "ski"]:
		Input.action_press(action)
	for i in 160:
		if drill.finished or drill._grabbed >= 0 and drill._seconds(drill._grabbed) > 1.6:
			break
		await get_tree().physics_frame
	await _save("cargo-run")
	for action in ["move_forward", "jump", "ski"]:
		Input.action_release(action)
	drill.queue_free()
	await _frames(3)


func _pass() -> void:
	var drill := await _drill(TrainingDrill.Kind.PASS)
	await _save("pass-start")
	drill.input.set_device(LocalInput.Device.TOUCH)
	await _save("pass-touch")
	drill.input.set_device(LocalInput.Device.KEYBOARD)
	var aim := Flag.pass_aim(drill.player.global_position, drill.mate.global_position, drill.player.velocity)
	drill.input.source.yaw = aim.x
	drill.input.source.pitch = aim.y
	drill.input._pass_pending = true
	for i in 25:
		await get_tree().physics_frame
	await _save("pass-flight")
	for i in 400:
		if drill._pass_stage == 1 and drill.flag.in_flight():
			break
		await get_tree().physics_frame
	for i in 20:
		await get_tree().physics_frame
	await _save("pass-return")
	drill.queue_free()
	await _frames(3)


func _tow() -> void:
	var drill := await _drill(TrainingDrill.Kind.TOW)
	await _save("tow-start")
	Input.action_press("board")
	await _frames(3)
	Input.action_release("board")
	await _frames(10)
	await _save("tow-board")
	var hull: Vehicle = drill.game.fleet.hulls.get(drill.sled.hull_id)
	Input.action_press("move_forward")
	var hooked := -1
	for i in 900:
		if hooked >= 0 and i - hooked > 70 or drill.finished:
			break
		var goal := DrillMap.TOW_MARKER if drill.flag.mode == Flag.Mode.TOWED else DrillMap.TOW_FLAG
		var to := goal - Vector2(hull.position.x, hull.position.z)
		drill.input.source.yaw = atan2(-to.x, -to.y)
		if hooked < 0 and drill.flag.mode == Flag.Mode.TOWED:
			hooked = i
		await get_tree().physics_frame
	Input.action_release("move_forward")
	await _save("tow-hooked")
	drill.queue_free()
	await _frames(3)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _save(what: String) -> void:
	await _frames(10)
	await RenderingServer.frame_post_draw
	var path := "%s/%s-%s.png" % [folder, tag, what]
	if get_viewport().get_texture().get_image().save_png(path) != OK:
		push_error("Could not save " + path)
		get_tree().quit(1)
		return
	print("Saved ", path)
