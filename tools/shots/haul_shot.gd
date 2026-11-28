extends Node

## Takes three pictures of Haul on Ochre Fold with the HUD, and quits. It
## needs a screen:
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path . res://tools/shots/haul_shot.tscn
## haul-pod.png is the pod at its site, haul-carrier.png a teammate carrying
## it and haul-drop.png the enemy drop with you carrying it. In FOLDER or
## PORTAGER_SHOT_DIR.

const FOLDER := "/srv/downloads/temp/debug/portager/m6"

var folder := FOLDER
var main: Node
var game: Match


func _ready() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	var chosen := OS.get_environment("PORTAGER_SHOT_DIR")
	if not chosen.is_empty():
		folder = chosen
	DirAccess.make_dir_recursive_absolute(folder)
	Settings.path = "user://haul-shot.cfg"
	MatchSetup.current = MatchSetup.new()
	MatchSetup.current.map = "ochre_fold"
	MatchSetup.current.haul = true
	MatchSetup.current.own_bots = 1
	MatchSetup.current.enemy_bots = 0
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	game = main.game
	var pod := game.pod()
	var player: Soldier = main.player
	var mate: Soldier = main.bots.brains[0].soldier
	await _ticks(30)

	# The pod at its site, from 15 m off on our side.
	_stand(player, pod.home + Vector3(-13.0, 0.0, -7.0), pod.home, -0.12)
	await _ticks(30)
	await _save("haul-pod.png")

	# A teammate carrying it across the ridge.
	var from := pod.home + Vector3(30.0, 0.0, 30.0)
	_stand(mate, from + Vector3(10.0, 0.0, 2.0), from + Vector3(10.0, 0.0, 60.0), 0.0)
	game._take_flag(pod, mate)
	_stand(player, from, mate.global_position, -0.05)
	await _ticks(4)
	game.running = false
	await _ticks(20)
	await _save("haul-carrier.png")

	# Carrying it up to their drop.
	game.running = true
	var drop: Vector3 = game.drops[1]
	var away := Vector3(drop.x - main.map.base_x(1), 0.0, drop.z).normalized()
	_stand(mate, drop + Vector3(0.0, 0.0, 200.0), drop, 0.0)
	game._take_flag(pod, player)
	_stand(player, drop + away.rotated(Vector3.UP, 0.4) * 24.0, drop, -0.1)
	await _ticks(2)
	game.running = false
	await _ticks(20)
	# Clears the pickup message so it doesn't cover the drop.
	main.hud._message_left = 0.0
	await _ticks(2)
	await _save("haul-drop.png")
	get_tree().quit()


## Puts a soldier on the ground at a spot, looking at another.
func _stand(who: Soldier, at: Vector3, look_at: Vector3, pitch: float) -> void:
	var ground := Vector3(at.x, main.map.surface_at(at.x, at.z) + 0.3, at.z)
	who.global_position = ground
	who.velocity = Vector3.ZERO
	var to := look_at - ground
	who.yaw = atan2(-to.x, -to.z)
	who.pitch = pitch
	if who == main.player:
		main.input.source.yaw = who.yaw
		main.input.source.pitch = pitch


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
	for i in 10:
		await get_tree().process_frame


func _save(file: String) -> void:
	await RenderingServer.frame_post_draw
	var saved := get_viewport().get_texture().get_image().save_png(folder.path_join(file))
	print("Saved ", file, " ", saved)
