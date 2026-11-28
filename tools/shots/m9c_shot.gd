extends Node

## Takes pictures of the Cairn Dray on Ochre Fold in Haul, and quits.
## It needs a screen:
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --resolution 1280x720 --path . res://tools/shots/m9c_shot.tscn
## PORTAGER_SHOT_SIZE=2400x1080 draws at that size off screen. Saves, with
## the width in each name, in FOLDER or PORTAGER_SHOT_DIR:
##   dray-pad: team 0's Dray on its pad in the base row.
##   dray-folded: both teams' Drays folded, from the front quarter.
##   dray-unfolding: team 0's halfway open.
##   dray-station: team 0's open, with its station behind the tail.
##   dray-pod: team 1's carrying the Haul pod in its bed.
##   dray-respawn: the death screen with the spawn choice and Dray marker.

const FOLDER := "/srv/downloads/temp/debug/portager/m9c"

var folder := FOLDER
var main: Node
var game: Match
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
	Settings.path = "user://m9c-shot.cfg"
	MatchSetup.current = MatchSetup.new()
	MatchSetup.current.map = "ochre_fold"
	MatchSetup.current.haul = true
	MatchSetup.current.own_bots = 1
	MatchSetup.current.enemy_bots = 0
	main = load("res://scenes/main.tscn").instantiate()
	parent.add_child(main)
	game = main.game
	await _ticks(30)
	var size := Vector2(shot_view.size) if shot_view != null else get_viewport().get_visible_rect().size
	tag = "-%d" % int(size.x)
	var player: Soldier = main.player
	var mate: Soldier = main.bots.brains[0].soldier
	game.running = false
	main.hud.visible = false
	camera = Camera3D.new()
	camera.fov = 55.0
	main.add_child(camera)
	camera.current = true

	# On its pad.
	var dray := _hull_of(0, Vehicle.Kind.DRAY)
	var other := _hull_of(1, Vehicle.Kind.DRAY)
	var pad: VehiclePad = game.fleet.pads[dray.pad_id]
	camera.look_at_from_position(pad.to_global(Vector3(-8.5, 4.6, -9.5)), pad.position + Vector3.UP * 0.8)
	await _ticks(20)
	await _save("dray-pad")

	# Both folded on level ground ahead of the base.
	var ahead: Vector3 = game.stands[1] - game.stands[0]
	var yaw := atan2(-ahead.x, -ahead.z)
	var spot := _level_spot(game.stands[0].lerp(game.stands[1], 0.3), yaw)
	print("level spot ", spot)
	player.global_position = spot + Vector3(-30.0, 0.3, 30.0)
	mate.global_position = spot + Vector3(-34.0, 0.3, 30.0)
	_park(dray, spot, yaw)
	_park(other, spot + Basis(Vector3.UP, yaw) * Vector3(5.2, 0.0, 3.0), yaw + 0.3)
	camera.fov = 45.0
	camera.look_at_from_position(dray.to_global(Vector3(-6.0, 3.2, -9.0)), dray.to_global(Vector3(2.0, 0.2, 0.5)))
	await _ticks(20)
	await _save("dray-folded")

	# Halfway open.
	_park(other, spot + Vector3(80.0, 0.0, 80.0), 0.0)
	other.position.y = main.map.surface_at(other.position.x, other.position.z) + Vehicle.ride_height(Vehicle.Kind.DRAY)
	dray.opening = true
	dray.fold = 0.5
	camera.look_at_from_position(dray.to_global(Vector3(-8.0, 4.0, 7.5)), dray.to_global(Vector3(0.0, 0.6, 0.5)))
	await _ticks(20)
	await _save("dray-unfolding")

	# Open, with its station behind the tail.
	dray.fold = 1.0
	game.fleet._open_station(dray)
	camera.look_at_from_position(dray.to_global(Vector3(-9.0, 4.5, 11.0)), dray.to_global(Vector3(0.0, 0.8, 1.5)))
	await _ticks(20)
	await _save("dray-station")

	# Team 1's carrying the pod.
	var pod: Flag = game.flags[-1]
	var bed_spot := _level_spot(spot + Basis(Vector3.UP, yaw) * Vector3(30.0, 0.0, -10.0), yaw + 0.6)
	_park(other, bed_spot, yaw + 0.6)
	pod.hook(other.entity_id)
	pod.ride_bed(other)
	_seat(other, mate, 0)
	camera.look_at_from_position(other.to_global(Vector3(-7.0, 4.2, 8.5)), other.to_global(Vector3(0.0, 0.5, 0.5)))
	await _ticks(20)
	pod.ride_bed(other)
	await _ticks(2)
	await _save("dray-pod")

	# Dead, with the spawn choice offered.
	main.hud.visible = true
	camera.current = false
	player.global_position = dray.to_global(Vector3(-7.0, 0.0, 9.0))
	player.global_position.y = main.map.surface_at(player.global_position.x, player.global_position.z) + 0.05
	player.yaw = atan2(-(dray.position - player.position).x, -(dray.position - player.position).z)
	player.pitch = -0.15
	main.input.source.yaw = player.yaw
	main.input.source.pitch = player.pitch
	await _ticks(10)
	player.die()
	player.respawn_in = 6.0
	player.spawn_hull = dray.entity_id
	await _ticks(20)
	await _save("dray-respawn")
	get_tree().quit()


## The hull on a team's pad of a kind.
func _hull_of(team: int, kind: int) -> Vehicle:
	for pad: VehiclePad in game.fleet.pads.values():
		if pad.team == team and pad.kind == kind:
			return game.fleet.hulls.get(pad.hull_id)
	return null


## The nearest spot to near where a Dray can unfold, on the ground.
func _level_spot(near: Vector3, yaw: float) -> Vector3:
	for ring in 12:
		var turns := maxi(1, ring * 6)
		for k in turns:
			var at := near + Vector3(cos(TAU * k / turns), 0.0, sin(TAU * k / turns)) * ring * 6.0
			at.y = main.map.surface_at(at.x, at.z)
			if game.fleet.level_for_dray(at + Vector3.UP * Vehicle.ride_height(Vehicle.Kind.DRAY), yaw):
				return at
	near.y = main.map.surface_at(near.x, near.z)
	return near


## Stands a hull still on the ground at a spot, facing yaw.
func _park(hull: Vehicle, at: Vector3, yaw: float) -> void:
	hull.position = at + Vector3.UP * Vehicle.ride_height(hull.kind)
	hull.yaw = yaw
	hull.rotation.y = yaw
	hull.velocity = Vector3.ZERO


## Puts a soldier in a seat.
func _seat(hull: Vehicle, who: Soldier, seat: int) -> void:
	hull.crew[seat] = who.entity_id
	who.mount(hull.entity_id, seat)
	who.position = hull.seat_eye(seat) - Vector3.UP * who.tuning.eye_height


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
	for i in 10:
		await get_tree().process_frame


func _save(file: String) -> void:
	await RenderingServer.frame_post_draw
	var view := shot_view if shot_view != null else get_viewport()
	var saved := view.get_texture().get_image().save_png(folder.path_join(file + tag + ".png"))
	print("Saved ", file, tag, " ", saved)
