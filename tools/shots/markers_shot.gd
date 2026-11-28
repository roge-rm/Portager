extends Node

## Takes pictures of the waypoint icons with the HUD, and quits. It needs a
## screen:
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path . res://tools/shots/markers_shot.tscn
## markers-haul.png is Haul on Ochre Fold looking at the pod and the enemy
## drop, markers-haul-carrying.png the same with you carrying the pod,
## markers-hold.png two Capture and Hold points, markers-call.png a team call
## with acknowledgements and markers-calls-map.png every call kind on the team
## map. In FOLDER or PORTAGER_SHOT_DIR.

const FOLDER := "/srv/downloads/temp/debug/portager/markers"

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
	Settings.path = "user://markers-shot.cfg"
	await _haul()
	await _hold()
	get_tree().quit()


func _start(setup: MatchSetup) -> void:
	if main != null:
		main.queue_free()
		await _ticks(2)
	MatchSetup.current = setup
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	game = main.game
	await _ticks(30)


func _haul() -> void:
	var setup := MatchSetup.new()
	setup.map = "ochre_fold"
	setup.haul = true
	setup.own_bots = 3
	setup.enemy_bots = 0
	await _start(setup)
	var pod := game.pod()
	var player: Soldier = main.player
	var drop: Vector3 = game.drops[1]
	# Behind the pod, looking past it at their drop.
	var line := (drop - pod.home)
	line.y = 0.0
	var side := line.normalized().cross(Vector3.UP)
	var spot := pod.home - line.normalized() * 16.0 + side * 8.0
	for brain in main.bots.brains:
		_stand(brain.soldier, drop + Vector3(0.0, 0.0, 200.0), drop, 0.0)
	_stand(player, spot, drop, -0.05)
	await _ticks(4)
	game.running = false
	await _ticks(20)
	await _save("markers-haul.png")

	game.running = true
	game._take_flag(pod, player)
	_stand(player, spot, drop, -0.05)
	await _ticks(2)
	game.running = false
	main.hud._message_left = 0.0
	await _ticks(20)
	await _save("markers-haul-carrying.png")

	# A cover call by you near their drop, acknowledged by two teammates.
	game.running = true
	var mates: Array[int] = []
	for brain in main.bots.brains:
		if brain.soldier.team == player.team:
			mates.append(brain.soldier.entity_id)
	var acks := PackedInt32Array(mates.slice(0, 2))
	game.team_calls.by_team[player.team] = {Orders.Kind.COVER_EXIT: {"id": 1, "kind": Orders.Kind.COVER_EXIT,
		"by": player.entity_id, "at": drop.lerp(pod.home, 0.5) + side * 40.0, "started": game.tick, "acks": acks}}
	_stand(player, spot, drop, -0.05)
	await _ticks(2)
	game.running = false
	main.hud._message_left = 0.0
	await _ticks(20)
	await _save("markers-call.png")

	# Every kind on the team map, in a row across the middle.
	var calls := {}
	var middle := (pod.home + drop) * 0.5
	var id := 1
	for kind: int in Orders.TEAM_CALLS:
		calls[kind] = {"id": id, "kind": kind, "by": player.entity_id,
			"at": middle + Vector3(0.0, 0.0, -300.0 + 150.0 * (id - 1)), "started": game.tick, "acks": acks}
		id += 1
	game.team_calls.by_team[player.team] = calls
	main._open_team_map()
	await _ticks(20)
	await _save("markers-calls-map.png")


func _hold() -> void:
	var setup := MatchSetup.new()
	setup.hold = true
	setup.own_bots = 0
	setup.enemy_bots = 0
	await _start(setup)
	var player: Soldier = main.player
	var first: HoldPoint = game.hold_points[0]
	var second: HoldPoint = game.hold_points[1]
	first.owning_team = player.team
	# Back from the first point, with both in view.
	var across := second.position - first.position
	across.y = 0.0
	var side := across.normalized().cross(Vector3.UP)
	var middle := (first.position + second.position) * 0.5
	_stand(player, middle + side * across.length() * 0.6, middle, -0.05)
	await _ticks(4)
	game.running = false
	main.hud._message_left = 0.0
	await _ticks(20)
	await _save("markers-hold.png")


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
