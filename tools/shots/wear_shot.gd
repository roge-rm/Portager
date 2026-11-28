extends Node

## Pictures of worn ski lines, and the frame time with them drawn High, Low
## and not at all. It needs a screen:
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --resolution 1280x720 --path . res://tools/shots/wear_shot.tscn
## PORTAGER_SHOT_MAP picks the map (ochre_fold by default). Saves
## wear-<map>-<width>-high.png, -low.png and -fresh.png (no wear) in FOLDER
## or PORTAGER_SHOT_DIR. PORTAGER_SHOT_SIZE=2400x1080 draws at that size
## off screen, for a screen smaller than that. Lines are worn by 1, 3, 8 and 20 passes.

const FOLDER := "/srv/downloads/temp/debug/portager/m8"
const PASSES: Array[int] = [1, 3, 8, 20]

var folder := FOLDER
var main: Node
var game: Match
var shot_view: SubViewport


func _ready() -> void:
	var chosen := OS.get_environment("PORTAGER_SHOT_DIR")
	if not chosen.is_empty():
		folder = chosen
	DirAccess.make_dir_recursive_absolute(folder)
	# The window can come up smaller than --resolution on a small screen, so
	# a set size draws into a viewport of its own.
	var parent: Node = self
	var wanted := OS.get_environment("PORTAGER_SHOT_SIZE").split("x")
	if wanted.size() == 2:
		shot_view = SubViewport.new()
		shot_view.size = Vector2i(int(wanted[0]), int(wanted[1]))
		shot_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(shot_view)
		parent = shot_view
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	Settings.path = "user://wear-shot.cfg"
	var map_name := OS.get_environment("PORTAGER_SHOT_MAP")
	if map_name.is_empty():
		map_name = "ochre_fold"
	MatchSetup.current = MatchSetup.new()
	MatchSetup.current.map = map_name
	MatchSetup.current.own_bots = 0
	MatchSetup.current.enemy_bots = 0
	main = load("res://scenes/main.tscn").instantiate()
	parent.add_child(main)
	game = main.game
	var player: Soldier = main.player
	await _ticks(20)
	game.running = false

	# Stand on the slope above the first base, looking towards the middle.
	var base := Vector3(main.map.base_x(0), 0.0, 0.0)
	var heading := Vector3(-base.x, 0.0, 0.0).normalized()
	var eye := base + heading * 70.0 + Vector3(0.0, 0.0, 30.0)
	player.global_position = Vector3(eye.x, main.map.surface_at(eye.x, eye.z) + 4.0, eye.z)
	player.velocity = Vector3.ZERO
	player.yaw = atan2(-heading.x, -heading.z) - 0.1
	main.input.source.yaw = player.yaw
	main.input.source.pitch = -0.2
	player.pitch = -0.2
	await _frames(20)
	var size := Vector2(shot_view.size) if shot_view != null else get_viewport().get_visible_rect().size
	var tag := "wear-%s-%d" % [map_name, int(size.x)]
	await _save(tag + "-fresh.png")
	var fresh_ms := await _frame_ms()

	var world := game.world_state
	for k in PASSES.size():
		var from := Vector2(eye.x, eye.z) + Vector2(heading.x, heading.z) * 30.0 + Vector2(0.0, (k - 1.5) * 34.0)
		_wear_line(world, from, Vector2(heading.x, heading.z), 420.0, k * 1.3, PASSES[k])
	Settings.set_value("ski_lines_high", true)
	Settings.apply()
	await _frames(30)
	await _save(tag + "-high.png")
	var high_ms := await _frame_ms()
	Settings.set_value("ski_lines_high", false)
	Settings.apply()
	await _frames(10)
	await _save(tag + "-low.png")
	var low_ms := await _frame_ms()
	var live := 0
	for index in world.wear.size():
		if world.cell_wear(index) > 0:
			live += 1
	print("%s: %d worn cells; frame %.2f ms fresh, %.2f ms high, %.2f ms low" % [tag, live, fresh_ms, high_ms, low_ms])
	get_tree().quit()


## Wears a line the way skiers do: a mark every 3 m, a wavy path, passes deep.
func _wear_line(world: WorldState, from: Vector2, heading: Vector2, length: float, phase: float, passes: int) -> void:
	var across := Vector2(-heading.y, heading.x)
	var along := 0.0
	while along < length:
		var at := from + heading * along + across * sin(along / 70.0 + phase) * 18.0
		world.add_wear(at, WorldState.MARK * passes)
		along += 3.0


## Average frame time over 120 frames, in ms.
func _frame_ms() -> float:
	var started := Time.get_ticks_usec()
	for i in 120:
		await get_tree().process_frame
	return (Time.get_ticks_usec() - started) / 120000.0


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
	await _frames(10)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(file: String) -> void:
	await RenderingServer.frame_post_draw
	var view := shot_view if shot_view != null else get_viewport()
	var saved := view.get_texture().get_image().save_png(folder.path_join(file))
	print("Saved ", file, " ", saved)
