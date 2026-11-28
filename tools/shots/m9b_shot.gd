extends Node

## Takes pictures of the Shoal Skiff on Gannet Reach at high tide, and quits.
## It needs a screen:
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --resolution 1280x720 --path . res://tools/shots/m9b_shot.tscn
## PORTAGER_SHOT_SIZE=2400x1080 draws at that size off screen. Saves, with
## the width in each name, in FOLDER or PORTAGER_SHOT_DIR:
##   skiff-pad: team 0's Skiff on its pad in the base row.
##   skiff-model: the Skiff close up from the front quarter, both teams.
##   skiff-water: the Skiff with a crew crossing the flooded creek.
##   skiff-towing: the same towing their flag over the water.
##   skiff-seat: the view from the rear seat on the water, with the HUD.

const FOLDER := "/srv/downloads/temp/debug/portager/m9b"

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
	Settings.path = "user://m9b-shot.cfg"
	MatchSetup.current = MatchSetup.new()
	MatchSetup.current.map = "gannet_reach"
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
	var map: GameMap = main.map
	game.running = false
	# Move the clock to high water.
	var world := game.world_state
	var high := 0
	for at in range(0, 60 * 240, 60):
		if world.sample(at).tide > world.sample(high).tide:
			high = at
	game.tick = high
	world.step(high)
	player.global_position = Vector3(-560.0, map.surface_at(-560.0, -60.0) + 0.3, -60.0)
	mate.global_position = Vector3(-560.0, map.surface_at(-560.0, -40.0) + 0.3, -40.0)
	main.hud.visible = false
	camera = Camera3D.new()
	camera.fov = 55.0
	main.add_child(camera)
	camera.current = true

	# On its pad.
	var skiff := _hull_of(0, Vehicle.Kind.SKIFF)
	var pad: VehiclePad = game.fleet.pads[skiff.pad_id]
	camera.look_at_from_position(pad.to_global(Vector3(-7.5, 4.2, -8.5)), pad.position + Vector3.UP * 0.6)
	await _ticks(20)
	await _save("skiff-pad")

	# Close up, with team 1's next to it.
	var other := _hull_of(1, Vehicle.Kind.SKIFF)
	var spot := Vector3(-300.0, 0.0, 10.0)
	spot.y = map.surface_at(spot.x, spot.z)
	_park(skiff, spot, -0.5)
	_park(other, spot + Vector3(4.4, 0.0, 3.2), -0.2)
	camera.fov = 45.0
	camera.look_at_from_position(skiff.to_global(Vector3(-4.0, 2.4, -6.5)), skiff.to_global(Vector3(1.6, 0.0, 0.8)))
	await _ticks(20)
	await _save("skiff-model")
	_park(other, Vector3(-560.0, map.surface_at(-560.0, 30.0), 30.0), 0.0)

	# Crossing the flooded creek, driven with a rear seat.
	var level := world.tide_cm * 0.01
	var creek := Vector3(-6.0, level, 140.0)
	print("creek ground %.1f m, water %.1f m" % [map.surface_at(creek.x, creek.z), level])
	_park(skiff, creek, -PI * 0.5 - 0.35)
	skiff.position.y = maxf(level, map.surface_at(creek.x, creek.z)) + Vehicle.ride_height(Vehicle.Kind.SKIFF)
	skiff.velocity = Basis(Vector3.UP, skiff.yaw) * Vector3(0.0, 0.0, -32.0)
	_seat(skiff, mate, 0)
	_seat(skiff, player, 1)
	camera.fov = 55.0
	camera.look_at_from_position(skiff.to_global(Vector3(-9.0, 4.0, 9.0)), skiff.to_global(Vector3(0.0, 0.4, -1.5)))
	await _ticks(20)
	await _save("skiff-water")

	# Towing their flag over the water.
	var flag: Flag = game.flags[1]
	flag.global_transform = Transform3D(Basis.IDENTITY, skiff.to_global(Vector3(0.0, -0.3, 10.0)))
	flag.hook(skiff.entity_id)
	var hitch := Flag.hitch(skiff)
	var tail := skiff.to_global(Vector3(1.5, 0.0, 9.0))
	tail.y = level + 0.6
	var dir := (hitch - tail).normalized()
	var side := dir.cross(Vector3.FORWARD).normalized()
	flag.global_transform = Transform3D(Basis(side, dir, side.cross(dir)), tail)
	camera.look_at_from_position(skiff.to_global(Vector3(-11.0, 5.0, 4.0)), skiff.to_global(Vector3(0.0, 0.0, 4.5)))
	await _ticks(20)
	await _save("skiff-towing")
	flag.send_home()

	# From the rear seat, looking back over the water.
	main.hud.visible = true
	camera.current = false
	player.yaw = skiff.yaw + PI * 0.8
	player.pitch = -0.1
	main.input.source.yaw = player.yaw
	main.input.source.pitch = player.pitch
	await _ticks(20)
	await _save("skiff-seat")
	get_tree().quit()


## The hull on a team's pad of a kind.
func _hull_of(team: int, kind: int) -> Vehicle:
	for pad: VehiclePad in game.fleet.pads.values():
		if pad.team == team and pad.kind == kind:
			return game.fleet.hulls.get(pad.hull_id)
	return null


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
