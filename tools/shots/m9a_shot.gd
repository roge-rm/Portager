extends Node

## Takes pictures of the M9a vehicle lineup on Ochre Fold in Haul, and quits.
## It needs a screen:
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --resolution 1280x720 --path . res://tools/shots/m9a_shot.tscn
## PORTAGER_SHOT_SIZE=2400x1080 draws at that size off screen. Saves, with
## the width in each name, in FOLDER or PORTAGER_SHOT_DIR:
##   kite-gunner: the Kite in flight with a pilot and a tail gunner, from outside.
##   kite-seat: the view from the tail gunner seat with the HUD.
##   kite-mark: piloting the Kite, with the bomb mark on the ground ahead.
##   kite-reload: the same while the next bomb loads.
##   pads-base: team 0's pads from above, the Sled nearest the stand.
##   pads-relay: the forward Sled pad at team 0's relay point.
##   pads-pod: the neutral Sled pad beside the pod.

const FOLDER := "/srv/downloads/temp/debug/portager/m9a"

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
	Settings.path = "user://m9a-shot.cfg"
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

	var kite := _hull_of(0, Vehicle.Kind.BOMBER)
	var map: GameMap = main.map
	var over := Vector3(-430.0, 0.0, 120.0)
	var ground := map.surface_at(over.x, over.z)
	kite.position = Vector3(over.x, ground + 34.0, over.z)
	kite.yaw = -PI * 0.5
	kite.rotation.y = kite.yaw
	kite.velocity = Basis(Vector3.UP, kite.yaw) * Vector3(0.0, 0.0, -30.0)
	_seat(kite, mate, 0)
	_seat(kite, player, 1)
	game.running = false
	await _ticks(4)

	# From outside, off the Kite's tail and to one side.
	camera = Camera3D.new()
	camera.fov = 60.0
	main.add_child(camera)
	var tail := kite.to_global(Vector3(-4.5, 2.2, 7.5))
	camera.look_at_from_position(tail, kite.to_global(Vector3(0.0, 0.3, 0.5)))
	camera.current = true
	main.hud.visible = false
	await _ticks(20)
	await _save("kite-gunner")

	# The tail gunner's own view, looking back.
	main.hud.visible = true
	camera.current = false
	player.yaw = kite.yaw + PI
	player.pitch = -0.15
	main.input.source.yaw = player.yaw
	main.input.source.pitch = player.pitch
	await _ticks(20)
	await _save("kite-seat")

	# Piloting it, lower and faster: the bomb mark ahead on the ground.
	_seat(kite, null, 1)
	_seat(kite, mate, -1)
	mate.global_position = Vector3(-560.0, map.surface_at(-560.0, 40.0) + 0.3, 40.0)
	kite.position.y = ground + 24.0
	kite.velocity = Basis(Vector3.UP, kite.yaw) * Vector3(0.0, 0.0, -46.0)
	_seat(kite, player, 0)
	player.yaw = kite.yaw
	player.pitch = -0.55
	main.input.source.yaw = player.yaw
	main.input.source.pitch = player.pitch
	kite.cooldown = 0.0
	await _ticks(20)
	await _save("kite-mark")
	kite.cooldown = 1.5
	await _ticks(6)
	await _save("kite-reload")
	_seat(kite, player, -1)
	player.global_position = Vector3(-560.0, map.surface_at(-560.0, 0.0) + 0.3, 0.0)

	# The pads from above.
	main.hud.visible = false
	camera.current = true
	var stand := map.stand_point(0)
	camera.fov = 55.0
	camera.look_at_from_position(stand + Vector3(-30.0, 62.0, 48.0), stand + Vector3(-34.0, 0.0, 0.0))
	await _ticks(20)
	await _save("pads-base")
	var relay := (map as MapBuilder).spec.relay_point(0)
	var relay_at := Vector3(relay.x, map.surface_at(relay.x, relay.y), relay.y)
	camera.look_at_from_position(relay_at + Vector3(-16.0, 9.0, 12.0), relay_at)
	await _ticks(20)
	await _save("pads-relay")
	var pod := game.pod()
	var neutral: VehiclePad
	for pad: VehiclePad in game.fleet.pads.values():
		if pad.neutral():
			neutral = pad
	var middle := (pod.home + neutral.position) * 0.5
	camera.look_at_from_position(middle + Vector3(-24.0, 11.0, 4.0), middle)
	await _ticks(20)
	await _save("pads-pod")
	get_tree().quit()


## The hull on a team's pad of a kind.
func _hull_of(team: int, kind: int) -> Vehicle:
	for pad: VehiclePad in game.fleet.pads.values():
		if pad.team == team and pad.kind == kind:
			return game.fleet.hulls.get(pad.hull_id)
	return null


## Puts a soldier in a seat, or takes them out with seat -1. A null soldier
## empties the seat.
func _seat(hull: Vehicle, who: Soldier, seat: int) -> void:
	if who == null:
		hull.crew[seat] = 0
		return
	if seat < 0:
		hull.crew[who.vehicle_seat] = 0
		who.mount(0, -1)
		return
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
