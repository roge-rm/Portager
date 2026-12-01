extends Node

## Takes candidate pictures for the README from a bot match, and quits. A
## camera follows whatever is going on: flag and pod carriers, vehicles with
## a driver, soldiers firing at an enemy, fast skiers and turrets firing. It
## needs a screen:
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path . res://tools/shots/readme_shots.tscn
## PORTAGER_SHOT_MAP picks the map (or "title" for the menu's trail map),
## PORTAGER_SHOT_HAUL=1 plays Haul, PORTAGER_SHOT_SECONDS is how long to play
## in match seconds (240), PORTAGER_SHOT_SPEED the time scale (2) and
## PORTAGER_SHOT_SEED the match seed. PORTAGER_SHOT_FRAMES=type saves a run of
## frames of the first moment of that type instead, for a clip
## (PORTAGER_SHOT_COUNT frames). PORTAGER_SHOT_ONLY=type,type keeps to those
## types, PORTAGER_SHOT_AFTER skips that many match seconds first and
## PORTAGER_SHOT_STORM=1 skips to just before the first storm.
## PORTAGER_SHOT_TOUCH=1 takes first-person pictures with the touch controls.
## PORTAGER_SHOT_STAGE=skiff puts a crewed Shoal Skiff on the water near high
## tide, and =ski has two skiers jet down from the first base along worn ski
## lines (with PORTAGER_SHOT_FRAMES=skilines, as a clip).
## Saves <map>-<type>-<tick>.png in FOLDER or PORTAGER_SHOT_DIR.
## The README's pictures and gameplay.gif came from these runs.

const FOLDER := "/srv/downloads/temp/debug/portager/readme-shots"
## Ticks between two pictures of the same type, and the most of each type.
const GAP := 300
const MOST := 12

var folder := FOLDER
var map_name := "ochre_fold"
var main: Node
var game: Match
var rig := Camera3D.new()
var rng := RandomNumberGenerator.new()
var fired_at := {}
var turret_at := {}
var last := {}
var counts := {}
var clip_type := ""
var only: PackedStringArray = []


func _ready() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	var chosen := OS.get_environment("PORTAGER_SHOT_DIR")
	if not chosen.is_empty():
		folder = chosen
	DirAccess.make_dir_recursive_absolute(folder)
	if not OS.get_environment("PORTAGER_SHOT_MAP").is_empty():
		map_name = OS.get_environment("PORTAGER_SHOT_MAP")
	clip_type = OS.get_environment("PORTAGER_SHOT_FRAMES")
	Settings.path = "user://readme-shot.cfg"
	if map_name == "title":
		await _title()
		get_tree().quit()
		return
	var seconds := float(_env("PORTAGER_SHOT_SECONDS", "240"))
	var speed := float(_env("PORTAGER_SHOT_SPEED", "2"))
	MatchSetup.current = MatchSetup.new()
	MatchSetup.current.map = map_name
	MatchSetup.current.haul = _env("PORTAGER_SHOT_HAUL", "0") == "1"
	MatchSetup.current.seed = int(_env("PORTAGER_SHOT_SEED", "7"))
	MatchSetup.current.own_bots = 7
	MatchSetup.current.enemy_bots = 8
	rng.seed = MatchSetup.current.seed
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	game = main.game
	add_child(rig)
	rig.far = 1500.0
	rig.fov = 62.0
	game.fired.connect(func(id: int, _w: int) -> void: fired_at[id] = game.tick)
	game.turret_fired.connect(func(id: int) -> void: turret_at[id] = game.tick)
	await _ticks(10)
	if _env("PORTAGER_SHOT_STAGE", "") != "":
		main.hud.hide()
		main.touch.hide()
		rig.make_current()
		if _env("PORTAGER_SHOT_STAGE", "") == "skiff":
			await _skiff()
		else:
			await _ski()
		get_tree().quit()
		return
	var touch_mode := _env("PORTAGER_SHOT_TOUCH", "0") == "1"
	if touch_mode:
		main.input.set_device(LocalInput.Device.TOUCH)
	else:
		main.hud.hide()
		main.touch.hide()
		rig.make_current()
	Engine.time_scale = speed
	if not _env("PORTAGER_SHOT_ONLY", "").is_empty():
		only = _env("PORTAGER_SHOT_ONLY", "").split(",")
	if _env("PORTAGER_SHOT_STORM", "0") == "1":
		# Skips ahead to a little before the thick of the first storm.
		var world := game.world_state
		var at := 0
		while world.sample(at).sight > 400 and at < 60 * 1200:
			at += 30
		game.tick = maxi(at - 60 * 20, 0)
	var after := game.tick + int(float(_env("PORTAGER_SHOT_AFTER", "0")) * 60.0)
	if after > game.tick:
		Engine.time_scale = 3.0
		while game.tick < after:
			await get_tree().physics_frame
		Engine.time_scale = speed
	var end_tick := game.tick + int(seconds * 60.0)
	while game.tick < end_tick and not game.over:
		await get_tree().physics_frame
		if game.tick % 15 != 0 or not game.running:
			continue
		if touch_mode:
			if game.tick > 60 * 50 and game.tick % 240 == 0:
				await _touch_look()
			continue
		if await _look() and not clip_type.is_empty():
			break
	Engine.time_scale = 1.0
	get_tree().quit()


func _env(key: String, fallback: String) -> String:
	var value := OS.get_environment(key)
	return fallback if value.is_empty() else value


## Looks for something going on and takes its picture. True when it took one.
func _look() -> bool:
	var moments: Array[Dictionary] = []
	for flag: Flag in game.flags.values():
		if flag.mode == Flag.Mode.CARRIED:
			var who := game.soldier(flag.carrier_id)
			if who != null and who.vehicle_id == 0 and who.global_position.distance_to(flag.home) > 40.0:
				moments.append({"type": "pod" if flag.team == Flag.NEUTRAL else "carrier", "who": who, "other": _enemy_near(who, 90.0)})
	for hull: Vehicle in game.fleet.hulls.values():
		if hull.crew.size() > 0 and hull.crew[0] != 0 and hull.velocity.length() > 5.0:
			moments.append({"type": Vehicle.NAMES[hull.kind].to_lower().replace(" ", "-"), "who": hull, "other": _enemy_near(hull, 120.0)})
	for id: int in turret_at:
		if game.tick - turret_at[id] < 15:
			var turret := game.asset(id)
			if turret != null and not turret.destroyed:
				moments.append({"type": "turret", "who": turret, "other": null})
	for node: Node in game.entities.values():
		var who := node as Soldier
		if who == null or who.dead or who.vehicle_id != 0 or who == main.player:
			continue
		if game.tick - int(fired_at.get(who.entity_id, -999)) < 20:
			var other := _enemy_near(who, 40.0, true)
			if other != null:
				moments.append({"type": "jetfight" if not who.grounded else "fight", "who": who, "other": other})
		if who.skiing and who.horizontal_speed() > 24.0:
			moments.append({"type": "skijet" if who.jetting else "ski", "who": who, "other": null})
	moments.shuffle()
	for moment in moments:
		var type: String = moment.type
		if not clip_type.is_empty() and type != clip_type:
			continue
		if not only.is_empty() and not type in only:
			continue
		if game.tick - int(last.get(type, -GAP)) < GAP or int(counts.get(type, 0)) >= MOST:
			continue
		if _frame(moment):
			last[type] = game.tick
			counts[type] = int(counts.get(type, 0)) + 1
			if not clip_type.is_empty():
				await _clip(moment)
			else:
				await _save(moment)
			return true
	return false


## Puts you on the ground 20 m or so from an enemy who's near another
## soldier, looking at them, and takes a picture with the touch controls.
func _touch_look() -> void:
	var player: Soldier = main.player
	for node: Node in game.entities.values():
		var who := node as Soldier
		if who == null or who.dead or who.team == player.team or who.vehicle_id != 0 or not who.grounded:
			continue
		var mate := _enemy_near(who, 30.0)
		if mate == null:
			continue
		var from := (mate.global_position - who.global_position)
		from.y = 0.0
		from = from.normalized().rotated(Vector3.UP, rng.randf_range(-0.6, 0.6))
		var at := who.global_position + from * 15.0
		at.y = main.map.surface_at(at.x, at.z) + 0.1
		var eye := at + Vector3.UP * 1.7
		if not game.world_ray(eye, who.global_position + Vector3.UP, Match.WORLD_LAYER).is_empty():
			continue
		player.global_position = at
		player.velocity = Vector3.ZERO
		var to := who.global_position + Vector3.UP * 1.0 - eye
		player.yaw = atan2(-to.x, -to.z)
		player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		main.input.source.yaw = player.yaw
		main.input.source.pitch = player.pitch
		await _ticks(2)
		await _save({"type": "touch", "who": who, "other": mate})
		return


class PilotScript:
	extends CommandSource
	var buttons := 0
	var throttle := 0.0
	var steer := 0.0

	func make_command(delta: float) -> PlayerCommand:
		yaw += steer * delta
		var command := PlayerCommand.new()
		command.yaw = yaw
		command.pitch = pitch
		command.move.y = throttle
		command.buttons = buttons
		return command


## A Shoal Skiff with a driver and gunner out on the water near high tide.
func _skiff() -> void:
	var world := game.world_state
	var high := 0
	for at in range(0, 60 * 300, 30):
		if world.sample(at).tide > world.sample(high).tide:
			high = at
	game.tick = high - 60 * 15
	await _ticks(2)
	var hull: Vehicle = null
	for each: Vehicle in game.fleet.hulls.values():
		if each.kind == Vehicle.Kind.SKIFF and each.team == 0:
			hull = each
	var level := world.water_level_at(hull.global_position)
	var bounds: Rect2 = main.map.tactical_bounds()
	var best := Vector3.INF
	var step := 6.0
	var x := bounds.position.x
	while x < bounds.end.x:
		var z := bounds.position.y
		while z < bounds.end.y:
			# Deep water with deep water all round it.
			var deep := true
			for d: Vector2 in [Vector2.ZERO, Vector2(30, 0), Vector2(-30, 0), Vector2(0, 30), Vector2(0, -30)]:
				if level - main.map.height_at(x + d.x, z + d.y) < 1.2:
					deep = false
			var spot := Vector3(x, level, z)
			if deep and (best == Vector3.INF or spot.distance_to(hull.global_position) < best.distance_to(hull.global_position)):
				best = spot
			z += step
		x += step
	print("Skiff at ", hull.global_position, " water ", level, " best ", best)
	if best == Vector3.INF:
		push_error("No water deep enough")
		return
	hull.global_position = best + Vector3.UP * 0.6
	hull.velocity = Vector3.ZERO
	var driver := _pilot(hull)
	await _ticks(3)
	var gunner := _pilot(hull)
	await _ticks(3)
	driver.buttons = 0
	gunner.buttons = 0
	driver.throttle = 1.0
	driver.steer = 0.25
	for k in 8:
		await _ticks(70)
		gunner.yaw = hull.yaw + 0.6
		gunner.pitch = 0.1
		gunner.buttons = PlayerCommand.FIRE
		var moment := {"type": "skiff-water", "who": hull, "other": null}
		if _frame(moment):
			await _save(moment)


## Two skiers jetting down from the first base along lines worn the way a
## match wears them.
func _ski() -> void:
	var world := game.world_state
	var base := Vector3(main.map.base_x(0), 0.0, 0.0)
	var heading := Vector3(-base.x, 0.0, 0.0).normalized().rotated(Vector3.UP, float(_env("PORTAGER_SHOT_TURN", "0.15")))
	var start := base + heading * 60.0 + Vector3(0.0, 0.0, float(_env("PORTAGER_SHOT_SIDE", "25")))
	var flat := Vector2(heading.x, heading.z)
	for k in 7:
		var from := Vector2(start.x, start.z) + flat * -40.0 + Vector2(-flat.y, flat.x) * (k - 3) * 9.0
		var along := 0.0
		while along < 500.0:
			var at := from + flat * along + Vector2(-flat.y, flat.x) * sin(along / 60.0 + k * 1.7) * 10.0
			world.add_wear(at, WorldState.MARK * [20, 6, 12, 30, 8, 14, 4][k])
			along += 3.0
	var skiers: Array[PilotScript] = []
	var bodies: Array[Soldier] = []
	for k in 2:
		var source := PilotScript.new()
		source.yaw = atan2(-heading.x, -heading.z)
		source.throttle = 1.0
		source.buttons = PlayerCommand.SKI | PlayerCommand.JET
		var at := start - heading * (k * 9.0) + Vector3(-heading.z, 0.0, heading.x) * (k * 4.0)
		at.y = main.map.surface_at(at.x, at.z) + 0.2
		bodies.append(game.add_soldier(0, Transform3D(Basis(Vector3.UP, source.yaw), at), source))
		skiers.append(source)
	if clip_type == "skilines":
		var dir := folder.path_join("%s-skilines" % map_name)
		DirAccess.make_dir_recursive_absolute(dir)
		var lead := bodies[0]
		await _ticks(20)
		for n in int(_env("PORTAGER_SHOT_COUNT", "120")):
			if n % 12 == 0:
				for k in 2:
					skiers[k].buttons = PlayerCommand.SKI | (PlayerCommand.JET if (n / 12 + k) % 3 != 2 else 0)
					skiers[k].steer = sin(n / 12 * 0.9 + k) * 0.4
			var ahead := Vector3(lead.velocity.x, 0.0, lead.velocity.z).normalized()
			var cam := lead.global_position - ahead * 7.0 + ahead.cross(Vector3.UP) * 3.0 + Vector3.UP * 3.2
			cam.y = maxf(cam.y, main.map.surface_at(cam.x, cam.z) + 1.5)
			rig.global_position = cam if n == 0 else rig.global_position.lerp(cam, 0.25)
			rig.look_at(lead.global_position + ahead * 10.0)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(dir.path_join("%04d.png" % n))
			await get_tree().physics_frame
			await get_tree().physics_frame
		print("Saved clip ", dir)
		return
	for n in 10:
		await _ticks(25)
		for k in 2:
			# Jets in bursts, the way you would to keep speed.
			skiers[k].buttons = PlayerCommand.SKI | (PlayerCommand.JET if (n + k) % 3 != 2 else 0)
			skiers[k].steer = sin(n * 0.9 + k) * 0.4
		var lead := bodies[0]
		var ahead := Vector3(lead.velocity.x, 0.0, lead.velocity.z).normalized()
		var right := ahead.cross(Vector3.UP)
		var cam := lead.global_position - ahead * 7.0 + right * 3.0 + Vector3.UP * 3.2
		cam.y = maxf(cam.y, main.map.surface_at(cam.x, cam.z) + 1.5)
		rig.look_at_from_position(cam, lead.global_position + ahead * 10.0)
		await _save({"type": "skilines", "who": lead, "other": null})


func _pilot(hull: Vehicle) -> PilotScript:
	var pilot := PilotScript.new()
	pilot.yaw = hull.yaw
	pilot.buttons = PlayerCommand.BOARD
	var at := hull.to_global(Vector3(Vehicle.SIZE[hull.kind].x * 0.5 + 1.0, 0, 0))
	game.add_soldier(hull.team, Transform3D(Basis(Vector3.UP, hull.yaw), at), pilot)
	return pilot


## The nearest living enemy soldier within reach, or with ahead only one in
## front of who and in sight.
func _enemy_near(who: Node3D, reach: float, ahead := false) -> Soldier:
	var team: int = who.team
	var best: Soldier = null
	var best_d := reach
	for node: Node in game.entities.values():
		var other := node as Soldier
		if other == null or other.dead or other.team == team or other == main.player:
			continue
		var d := other.global_position.distance_to(who.global_position)
		if d < 12.0 or d > best_d:
			continue
		if ahead:
			var to := other.global_position - who.global_position
			var facing := Vector3(-sin(who.yaw), 0.0, -cos(who.yaw))
			if Vector3(to.x, 0.0, to.z).normalized().dot(facing) < 0.75:
				continue
			if not game.line_clear(who.global_position + Vector3.UP * 1.5, other.global_position + Vector3.UP * 1.0):
				continue
		best = other
		best_d = d
	return best


## Puts the camera behind and beside the moment's subject, looking past it at
## the enemy when there is one. False when no clear view.
func _frame(moment: Dictionary) -> bool:
	var who: Node3D = moment.who
	var other: Node3D = moment.other
	var at := who.global_position
	var size := Vector3(0.8, 1.8, 0.8)
	var vel := Vector3.ZERO
	if who is Vehicle:
		size = Vehicle.SIZE[(who as Vehicle).kind]
		vel = (who as Vehicle).velocity
	elif who is Soldier:
		vel = (who as Soldier).velocity
	var middle := at + Vector3.UP * size.y * 0.5
	var ahead := Vector3(vel.x, 0.0, vel.z)
	if other != null:
		ahead = other.global_position - at
		ahead.y = 0.0
	if ahead.length() < 0.5:
		var yaw: float = who.get("yaw") if who.get("yaw") != null else who.rotation.y
		ahead = Vector3(-sin(yaw), 0.0, -cos(yaw))
	ahead = ahead.normalized()
	var right := ahead.cross(Vector3.UP).normalized()
	var reach := maxf(size.z, size.x)
	for attempt in 4:
		var side := rng.randf_range(0.5, 1.2) * (1.0 if rng.randf() < 0.5 else -1.0)
		var back := rng.randf_range(1.8, 3.0) + reach * 1.0
		var up := rng.randf_range(0.3, 1.2) + size.y * 0.5
		if who is Vehicle and (who as Vehicle).flies():
			# From a little below, so the sky is behind it.
			up = -rng.randf_range(0.5, 2.0)
		var cam := middle - ahead * back + right * side * (reach * 0.7 + 1.0) + Vector3.UP * up
		if moment.type in ["carrier", "pod"]:
			# Ahead and to one side, so the flag on their back doesn't hide them.
			cam = middle + ahead.rotated(Vector3.UP, side * 0.9) * (back + 2.0) + Vector3.UP * up
		if moment.type in ["ski", "skijet"]:
			cam = middle + right * side * 5.0 - ahead * 6.0 + Vector3.UP * 3.0
		if moment.type == "turret":
			cam = middle - ahead * 5.0 + right * side * 3.0 + Vector3.UP * 1.5
		var ground: float = main.map.surface_at(cam.x, cam.z)
		cam.y = maxf(cam.y, ground + 1.0)
		var look := middle + ahead * 6.0
		if other != null:
			look = middle.lerp(other.global_position + Vector3.UP, 0.3)
		if moment.type in ["carrier", "pod"]:
			look = middle
		if moment.type in ["ski", "skijet"]:
			look = middle + ahead * 4.0 + Vector3.DOWN * 0.8
		if not game.world_ray(cam, middle, Match.WORLD_LAYER).is_empty():
			continue
		if not game.world_ray(cam + Vector3.UP * 0.5, cam + Vector3.DOWN * 1.0, Match.WORLD_LAYER).is_empty():
			continue
		rig.look_at_from_position(cam, look)
		return true
	return false


func _save(moment: Dictionary) -> void:
	game.running = false
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var file := "%s-%s-%05d.png" % [map_name, moment.type, game.tick]
	var saved := get_viewport().get_texture().get_image().save_png(folder.path_join(file))
	var other: Node3D = moment.other
	var who: Node3D = moment.who
	var world := game.world_state
	print("Saved %s %d team %d other %s sight %d tide %d" % [file, saved, who.team, "%.0f m" % other.global_position.distance_to(who.global_position) if other != null else "-", world.sight, world.tide_cm])
	game.running = true


## A run of frames that keeps the camera on the moment's subject from the same
## side, for the README's clip. Frames go in a folder named after the moment.
func _clip(moment: Dictionary) -> void:
	var who: Node3D = moment.who
	var name := "%s-%s-%05d" % [map_name, moment.type, game.tick]
	var dir := folder.path_join(name)
	DirAccess.make_dir_recursive_absolute(dir)
	var offset := rig.global_position - who.global_position
	var aim := -rig.global_basis.z * 10.0
	Engine.time_scale = 1.0
	for n in int(_env("PORTAGER_SHOT_COUNT", "150")):
		# The offset turns with the subject's heading so it stays behind.
		var at := who.global_position
		var cam := at + offset
		var ground: float = main.map.surface_at(cam.x, cam.z)
		cam.y = maxf(cam.y, ground + 1.0)
		rig.global_position = rig.global_position.lerp(cam, 0.3)
		rig.look_at(at + Vector3.UP * 1.0 + aim * 0.4)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir.path_join("%04d.png" % n))
		await get_tree().physics_frame
		await get_tree().physics_frame
	print("Saved clip ", dir)


## The menu's first screen with its trail map.
func _title() -> void:
	ProjectSettings.set_setting("application/config/version", _env("PORTAGER_SHOT_VERSION", "0.19.0"))
	var menu: Node = load("res://scenes/menu.tscn").instantiate()
	add_child(menu)
	for i in 120:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(folder.path_join("title.png"))
	print("Saved title.png ", get_viewport().get_texture().get_size())


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
