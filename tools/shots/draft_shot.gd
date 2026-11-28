extends Node

## Takes two pictures of drafting on Ochre Fold with the HUD, and quits. It
## needs a screen:
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path . res://tools/shots/draft_shot.tscn
## draft-close.png is you 5 m behind a teammate skiing at 50 m/s, and
## draft-gap.png 11 m behind and a little to the side. In FOLDER or
## PORTAGER_SHOT_DIR.

const FOLDER := "/srv/downloads/temp/debug/portager/m7"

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
	Settings.path = "user://draft-shot.cfg"
	MatchSetup.current = MatchSetup.new()
	MatchSetup.current.map = "ochre_fold"
	MatchSetup.current.own_bots = 1
	MatchSetup.current.enemy_bots = 0
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	game = main.game
	var player: Soldier = main.player
	var mate: Soldier = main.bots.brains[0].soldier
	await _ticks(30)

	var start := Vector3(main.map.base_x(0), 0.0, 0.0)
	var heading := Vector3(main.map.base_x(1) - start.x, 0.0, 0.0).normalized()
	await _skiers(player, mate, start + heading * 40.0, heading, 5.0, 0.0)
	await _save("draft-close.png")

	game.running = true
	await _skiers(player, mate, start + heading * 40.0, heading, 11.0, 2.5)
	await _save("draft-gap.png")
	get_tree().quit()


## Puts the mate ahead and the player behind it, both flying along heading at
## 50 m/s, runs a few ticks and holds the match.
func _skiers(player: Soldier, mate: Soldier, at: Vector3, heading: Vector3, gap: float, side: float) -> void:
	var across := heading.cross(Vector3.UP)
	_fly(mate, at + heading * gap, heading)
	_fly(player, at + across * side, heading)
	main.input.source.yaw = player.yaw
	main.input.source.pitch = -0.05
	for i in 3:
		_fly(mate, mate.global_position, heading)
		_fly(player, player.global_position, heading)
		await get_tree().physics_frame
	game.running = false
	await _ticks(10)


func _fly(who: Soldier, at: Vector3, heading: Vector3) -> void:
	var ground: float = main.map.surface_at(at.x, at.z)
	who.global_position = Vector3(at.x, maxf(at.y, ground + 3.0), at.z)
	who.velocity = heading * 50.0
	who.grounded = false
	who.yaw = atan2(-heading.x, -heading.z)
	who.pitch = -0.05


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
	for i in 10:
		await get_tree().process_frame


func _save(file: String) -> void:
	await RenderingServer.frame_post_draw
	var saved := get_viewport().get_texture().get_image().save_png(folder.path_join(file))
	print("Saved ", file, " ", saved)
