extends Node

## Pictures of the maps remade in M11, White Signal, Glass Ravine, Copper
## Steps and Caldera Relay, set up for Haul, and quits. It needs a screen:
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --resolution 1280x720 --path . res://tools/shots/m11_shot.tscn
## Name maps after -- to take only those. PORTAGER_SHOT_SIZE=2400x1080 draws
## at that size off screen. Saves, with the map and width in each name, in
## FOLDER or PORTAGER_SHOT_DIR:
##   overview: the whole map from high over team 0's side.
##   haul: from the front of team 1's base down the tow lane to the middle.
##   relay: from team 0's relay point up the climb home.
##   pod: Haul's pod and its neutral Sled from beside them.
##   landmark: the map's own landmark (tunnel, span, steps, plug).
##   feature: a storm at its thickest or a strong wind with streaks on.

const FOLDER := "/srv/downloads/temp/debug/portager/maps/m11"
const MAPS: Array[String] = ["white_signal", "glass_ravine", "copper_steps", "caldera_relay"]
## Each map's tow lane, for the haul and relay views.
const TOW := {
	"white_signal": "south snowfield",
	"glass_ravine": "south ledge",
	"copper_steps": "south ledge",
	"caldera_relay": "crater floor",
}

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
	Settings.path = "user://m11-shot.cfg"
	Settings.set_value("wind_streaks", true)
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
		_calm(game)

		var half := spec.play_half
		_look(Vector3(-spec.base_x - 40.0, spec.base_ground + 220.0, -half.y + 20.0), Vector3(spec.base_x * 0.1, 0.0, 30.0))
		await _save(name + "-overview")

		# Down the tow lane from team 1's end towards the middle.
		var tow := _lane(spec, TOW[selected])
		var top := tow[tow.size() - 2]
		var down := tow[tow.size() / 2 - 1]
		_look(_eye(map, top, 8.0), _eye(map, down, 0.0))
		await _save(name + "-haul")

		# From the relay up the climb home: along the tow lane, or straight up
		# the headwall to the flag where the relay is off the lane.
		var relay := spec.relay_point(0)
		var home := spec.flag_site(0)
		if selected != "glass_ravine":
			home = tow[1]
		# A little back from the relay, clear of the forward Sled on a large map.
		var back := relay + (relay - home).normalized() * 14.0
		_look(_eye(map, back, 5.0), _eye(map, home, 4.0))
		await _save(name + "-relay")

		var pod := map.pod_site()
		var side := pod + Vector2(-30.0, -signf(pod.y if pod.y != 0.0 else 1.0) * 22.0)
		_look(_eye(map, side, 3.0), _eye(map, pod, 0.5))
		await _save(name + "-pod")

		match selected:
			"white_signal":
				_look(_eye(map, Vector2(-150.0, -38.0), 14.0), _eye(map, Vector2(-40.0, 0.0), 4.0))
			"glass_ravine":
				_look(_eye(map, Vector2(-150.0, 8.0), 6.0), Vector3(0.0, GlassRavine.SPAN_DECK, 0.0))
			"copper_steps":
				_look(_eye(map, Vector2(-30.0, -70.0), 30.0), _eye(map, Vector2(-280.0, 20.0), 0.0))
			"caldera_relay":
				_look(_eye(map, Vector2(-250.0, 160.0), 12.0), _eye(map, Vector2(0.0, 0.0), 20.0))
		await _save(name + "-landmark")

		if world.has_feature(MapSpec.STORM):
			_storm(game)
			_look(_eye(map, spec.base_place(0, 40.0, 30.0), 4.0), _eye(map, spec.base_place(0, 300.0, 0.0), 2.0))
			await _ticks(5)
			await _save(name + "-feature")
		elif world.has_feature(MapSpec.WIND):
			_wind(game)
			_look(_eye(map, spec.base_place(0, 40.0, 0.0), 3.0), _eye(map, spec.base_place(0, 300.0, 0.0), 0.0))
			# Long enough in real time for the streaks to start round the camera.
			await get_tree().create_timer(FeatureView.STREAK_LIFE * 1.5).timeout
			await _save(name + "-feature")
		main.queue_free()
		await get_tree().process_frame
	get_tree().quit()


func _lane(spec: MapSpec, lane_title: String) -> PackedVector2Array:
	for lane in spec.lanes:
		if lane.title == lane_title:
			return lane.path
	return PackedVector2Array()


func _eye(map: GameMap, at: Vector2, up: float) -> Vector3:
	return Vector3(at.x, map.surface_at(at.x, at.y) + up, at.y)


func _look(eye: Vector3, target: Vector3) -> void:
	camera.look_at_from_position(eye, target)


## Steps the world to a clear, calm moment.
func _calm(game: Match) -> void:
	var world := game.world_state
	for at in range(0, 60 * 600, 60):
		var moment := world.sample(at)
		if moment.sight >= WorldState.CLEAR_SIGHT and Vector2(moment.wind).length() < 50:
			game.tick = at
			world.step(at)
			return


## Steps the world to the thickest of the first storm.
func _storm(game: Match) -> void:
	var world := game.world_state
	var best := 0
	for at in range(0, 60 * 900, 30):
		if world.sample(at).sight < world.sample(best).sight:
			best = at
	game.tick = best
	world.step(best)


## Steps the world to its strongest wind.
func _wind(game: Match) -> void:
	var world := game.world_state
	var best := 0
	for at in range(0, 60 * 600, 30):
		if Vector2(world.sample(at).wind).length() > Vector2(world.sample(best).wind).length():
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
