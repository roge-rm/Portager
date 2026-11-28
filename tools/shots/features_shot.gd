extends Node

## Pictures of the map features: the tide on Gannet Reach at low and high
## water, a storm closing in on White Signal, and the windsock and streaks on
## Glass Ravine. It needs a screen:
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --resolution 1280x720 --path . res://tools/shots/features_shot.tscn
## PORTAGER_SHOT_MAP picks the map (gannet_reach by default; white_signal or
## glass_ravine for the others). Saves <feature>-<map>-<width>-<moment>.png in
## FOLDER or PORTAGER_SHOT_DIR, and prints the frame time for each.
## PORTAGER_SHOT_SIZE=2400x1080 draws at that size off screen.

const FOLDER := "/srv/downloads/temp/debug/portager/m9"

var folder := FOLDER
var main: Node
var game: Match
var player: Soldier
var shot_view: SubViewport
var tag := ""


func _ready() -> void:
	var chosen := OS.get_environment("PORTAGER_SHOT_DIR")
	if not chosen.is_empty():
		folder = chosen
	DirAccess.make_dir_recursive_absolute(folder)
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
	Settings.path = "user://features-shot.cfg"
	var map_name := OS.get_environment("PORTAGER_SHOT_MAP")
	if map_name.is_empty():
		map_name = "gannet_reach"
	MatchSetup.current = MatchSetup.new()
	MatchSetup.current.map = map_name
	MatchSetup.current.own_bots = 0
	MatchSetup.current.enemy_bots = 0
	main = load("res://scenes/main.tscn").instantiate()
	parent.add_child(main)
	game = main.game
	player = main.player
	await _ticks(20)
	game.running = false
	var size := Vector2(shot_view.size) if shot_view != null else get_viewport().get_visible_rect().size
	match map_name:
		"white_signal":
			tag = "storm-%s-%d" % [map_name, int(size.x)]
			await _storm()
		"glass_ravine":
			tag = "wind-%s-%d" % [map_name, int(size.x)]
			await _wind()
		_:
			tag = "tide-%s-%d" % [map_name, int(size.x)]
			await _tide()
	get_tree().quit()


## Looking along the creek across the tidal flats from the causeway's edge.
func _tide() -> void:
	_stand(Vector3(-70.0, 0.0, 40.0), Vector3(0.0, 0.0, 150.0), 9.0, -0.22)
	var world := game.world_state
	var low := 0
	var high := 0
	for at in range(0, 60 * 480, 30):
		var tide: int = world.sample(at).tide
		if tide < world.sample(low).tide:
			low = at
		if tide > world.sample(high).tide:
			high = at
	for moment: Array in [["low", low], ["high", high]]:
		world.step(moment[1])
		await _frames(20)
		await _shoot(moment[0], "tide %.1f m" % (world.tide_cm * 0.01))


## From the first base out over the field as a storm comes, closes in and
## is at its thickest.
func _storm() -> void:
	var base := Vector3(float(main.map.base_x(0)), 0.0, 0.0)
	_stand(base + Vector3(40.0, 0.0, 30.0), base + Vector3(300.0, 0.0, 0.0), 4.0, -0.08)
	var world := game.world_state
	var start := -1
	for at in range(0, 60 * 900, 30):
		if world.sample(at).sight < WorldState.CLEAR_SIGHT:
			start = at
			break
	var thick := start
	while world.sample(thick).sight > 160:
		thick += 30
	var middle := start
	while world.sample(middle).sight > 500:
		middle += 30
	for moment: Array in [["coming", start - 60 * 12], ["closing", middle], ["thick", thick]]:
		world.step(moment[1])
		await _frames(20)
		await _shoot(moment[0], "sight %d m, storm in %.0f s" % [world.sight, world.storm_in(30.0)])


## Close to the windsock beside the first base in a strong wind, then out
## over the field with streaks on and off.
func _wind() -> void:
	var world := game.world_state
	var strong := 0
	for at in range(0, 60 * 600, 30):
		if Vector2(world.sample(at).wind).length() > Vector2(world.sample(strong).wind).length():
			strong = at
	world.step(strong)
	var sock: Vector3 = main.map.base_place(0, -8.0, 19.0, 0.0)
	sock.y = main.map.surface_at(sock.x, sock.z)
	var wind := world.wind_at(sock)
	var side := Vector3(-wind.z, 0.0, wind.x).normalized()
	_stand(sock + side * 11.0 + wind.normalized() * 3.0, sock + Vector3.UP * 4.0 + side * 3.0, 3.0, 0.0)
	await _frames(40)
	await _shoot("sock", "wind %.1f m/s" % wind.length())
	var base := Vector3(float(main.map.base_x(0)), 0.0, 0.0)
	_stand(base + Vector3(40.0, 0.0, 0.0), base + Vector3(300.0, 0.0, 0.0), 3.0, -0.05)
	Settings.set_value("wind_streaks", true)
	# Long enough in real time for every streak to start round the camera.
	await get_tree().create_timer(FeatureView.STREAK_LIFE * 1.5).timeout
	await _shoot("streaks", "streaks on")
	Settings.set_value("wind_streaks", false)
	await _frames(10)
	await _shoot("no-streaks", "streaks off")


## Puts the player above a spot looking at another, pitch added on.
func _stand(at: Vector3, look_at: Vector3, height: float, pitch: float) -> void:
	var map: GameMap = main.map
	player.global_position = Vector3(at.x, map.surface_at(at.x, at.z) + height, at.z)
	player.velocity = Vector3.ZERO
	var to := look_at - player.global_position
	player.yaw = atan2(-to.x, -to.z)
	var level := atan2(to.y, Vector2(to.x, to.z).length()) if look_at.y != 0.0 else 0.0
	player.pitch = level + pitch
	main.input.source.yaw = player.yaw
	main.input.source.pitch = player.pitch


func _shoot(moment: String, note: String) -> void:
	var file := "%s-%s.png" % [tag, moment]
	await _save(file)
	var ms := await _frame_ms()
	print("%s: %s, frame %.2f ms" % [file, note, ms])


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
