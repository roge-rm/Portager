extends Node

## Pictures of the remade maps, Ochre Fold, Saltwake Flats and Gannet Reach,
## set up for Haul, and quits. It needs a screen:
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --resolution 1280x720 --path . res://tools/shots/m10_shot.tscn
## Name maps after -- to take only those. PORTAGER_SHOT_SIZE=2400x1080 draws
## at that size off screen. Saves, with the map and width in each name, in
## FOLDER or PORTAGER_SHOT_DIR:
##   overview: the whole map from high over team 0's side.
##   haul: from the front of team 1's base down the long run to the middle.
##   relay: from team 0's relay point up the climb home.
##   pod: Haul's pod and its neutral Sled from beside them.
##   high-tide: on a tide map, the middle at high water.

const FOLDER := "/srv/downloads/temp/debug/portager/maps/m10"
const MAPS: Array[String] = ["ochre_fold", "saltwake_flats", "gannet_reach"]

var folder := FOLDER
var shot_view: SubViewport
var camera: Camera3D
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
	Settings.path = "user://m10-shot.cfg"
	var requested := OS.get_cmdline_user_args()
	if requested.is_empty():
		requested = PackedStringArray(MAPS)
	for selected in requested:
		MatchSetup.current = MatchSetup.new()
		MatchSetup.current.map = selected
		MatchSetup.current.own_bots = 0
		MatchSetup.current.enemy_bots = 0
		# Haul, so the pod and its neutral Sled show.
		MatchSetup.current.haul = true
		var main: Node = load("res://scenes/main.tscn").instantiate()
		parent.add_child(main)
		await _ticks(20)
		var size := Vector2(shot_view.size) if shot_view != null else get_viewport().get_visible_rect().size
		tag = "-%d" % int(size.x)
		var game: Match = main.game
		var map: MapBuilder = main.map
		var spec := map.spec
		game.running = false
		main.hud.visible = false
		main.player.hide()
		camera = Camera3D.new()
		camera.fov = 60.0
		camera.far = 3000.0
		main.add_child(camera)
		camera.current = true
		var name := selected.replace("_", "-")
		var world := game.world_state
		if world.has_feature(MapSpec.TIDE):
			_tide(game, false)

		var half := spec.play_half
		_look(Vector3(-spec.base_x - 40.0, spec.base_ground + 220.0, -half.y + 20.0), Vector3(spec.base_x * 0.1, 0.0, 30.0))
		await _save(name + "-overview")

		var from := spec.base_place(1, 75.0, 0.0)
		var relay := spec.relay_point(0)
		_look(_eye(map, from, 2.2), _eye(map, relay, 0.0))
		await _save(name + "-haul")

		# Up the tow lane where it isn't the straight way home.
		var home := spec.flag_site(0)
		if selected == "saltwake_flats":
			home = Vector2(-385.0, SaltwakeFlats.cut_z(385.0))
		_look(_eye(map, relay, 2.2), _eye(map, home, 4.0))
		await _save(name + "-relay")

		var pod := map.pod_site()
		var side := pod + Vector2(-30.0, -signf(pod.y if pod.y != 0.0 else 1.0) * 22.0)
		_look(_eye(map, side, 3.0), _eye(map, pod, 0.5))
		await _save(name + "-pod")

		if world.has_feature(MapSpec.TIDE):
			_tide(game, true)
			_look(Vector3(-160.0, 60.0, -60.0), Vector3(20.0, 0.0, 110.0))
			await _ticks(5)
			await _save(name + "-high-tide")
		main.queue_free()
		await get_tree().process_frame
	get_tree().quit()


func _eye(map: GameMap, at: Vector2, up: float) -> Vector3:
	return Vector3(at.x, map.surface_at(at.x, at.y) + up, at.y)


func _look(eye: Vector3, target: Vector3) -> void:
	camera.look_at_from_position(eye, target)


## Steps the world to high or low water.
func _tide(game: Match, high: bool) -> void:
	var world := game.world_state
	var best := 0
	for at in range(0, 60 * 300, 60):
		var tide: int = world.sample(at).tide
		if (tide > world.sample(best).tide) == high and tide != world.sample(best).tide:
			best = at
	game.tick = best
	world.step(best)


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
	for i in 10:
		await get_tree().process_frame


func _save(file: String) -> void:
	for i in 6:
		await RenderingServer.frame_post_draw
	var view := shot_view if shot_view != null else get_viewport()
	var saved := view.get_texture().get_image().save_png(folder.path_join(file + tag + ".png"))
	print("Saved ", file, tag, " ", saved)
