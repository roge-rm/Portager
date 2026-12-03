extends Node

## Picture of the death view: the camera on the body, turned to the killer,
## with the killer line low on the screen. It needs a screen:
##   DISPLAY=:0 ANDROID_ADB_SERVER_PORT=5052 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --resolution 1280x720 --path . res://tools/shots/p6_shot.tscn
## Saves in /srv/downloads/temp/debug/portager/p6 as death.png and far.png. Uses its own
## settings file.

const FOLDER := "/srv/downloads/temp/debug/portager/p6/"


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
	while game.counting_down():
		await get_tree().physics_frame
	var killer: Soldier = null
	for each: Soldier in game.entities.values():
		if each.team != player.team and not each.dead:
			killer = each
			break
	game.running = false
	await _kill(game, player, killer, 25.0, "death")
	game.respawn(player)
	killer.respawn_in = 0.0
	await _kill(game, player, killer, 110.0, "far")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	get_tree().quit()


## Puts the killer this far in front of the body and kills the player.
func _kill(game: Match, player: Soldier, killer: Soldier, metres: float, what: String) -> void:
	var forward := Vector3(sin(player.yaw), 0.0, cos(player.yaw))
	var spot := player.global_position - forward * metres
	spot.y = game._ground_height(spot.x, spot.z, 300.0) + 0.2
	killer.global_position = spot
	killer.velocity = Vector3.ZERO
	game.damage(player, 1000.0, killer.entity_id, Weapon.DISC, killer.global_position)
	# The turn takes 0.3 s and the view holds for 2 s.
	await get_tree().create_timer(1.0).timeout
	await _save(what, 2)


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
