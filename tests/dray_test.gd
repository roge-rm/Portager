extends SceneTree

## Checks the Cairn Dray: two seats and 600 hull, it won't unfold moving, on
## a slope or by a stand, it can't drive while unfolded, open it's a working
## station without base power and a spawn point you can pick, it doesn't go
## home while it's left open, it folds up and drives again, destroyed its
## station goes and respawns fall back to the base. With Haul's pod it loads
## it from its site into the bed, can't unfold loaded, a soldier takes it off
## from beside the cart, a hit knocks it out, and a run with it plays out the
## same after get_state() and set_state().
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . -s tests/dray_test.gd

const STAND_0 := Vector3(-300.0, 0.5, 0.0)
const STAND_1 := Vector3(300.0, 0.5, 0.0)
const BASE_SPAWN := Vector3(-280.0, 0.05, 30.0)
const SITE := Vector3(0.0, Flag.POD_LENGTH * 0.5 + 0.1, -60.0)

var checks := TestWorld.Checks.new()
var game: Match
var floor: StaticBody3D


func _initialize() -> void:
	floor = TestWorld.flat_ground(root)
	_run.call_deferred()


func ticks(count: int) -> void:
	for i in count:
		await physics_frame


func tap(input: TestWorld.Scripted, button: int) -> void:
	input.command.buttons |= button
	await ticks(2)
	input.command.buttons &= ~button
	await ticks(2)


func board(hull: Vehicle, who: Soldier, input: TestWorld.Scripted) -> void:
	who.position = hull.global_transform * Vector3(Vehicle.SIZE[hull.kind].x * 0.5 + 1.2, 0.0, 0.0)
	who.position.y = 0.05
	who.velocity = Vector3.ZERO
	await ticks(4)
	input.command.board_id = hull.entity_id
	await tap(input, PlayerCommand.BOARD)
	input.command.board_id = 0


func stop(input: TestWorld.Scripted, hull: Vehicle) -> void:
	input.command.move = Vector2.ZERO
	for i in 400:
		if hull.velocity.length() < 0.05:
			break
		await physics_frame


func _new_game(seed_value: int) -> void:
	game = Match.new(seed_value)
	game.spawns[0] = [Transform3D(Basis.IDENTITY, BASE_SPAWN)]
	game.spawns[1] = [Transform3D(Basis.IDENTITY, -BASE_SPAWN)]
	game.stands[0] = STAND_0
	game.stands[1] = STAND_1
	root.add_child(game)


func _run() -> void:
	await _station_and_spawn()
	await _slope()
	await _pod_bed()
	checks.finish(self)


func _station_and_spawn() -> void:
	_new_game(61)
	game.add_asset(0, BaseAsset.Kind.GENERATOR, Vector3(-320, 0, 40))
	var pad := game.fleet.add_pad(0, Vehicle.Kind.DRAY, Vector3(0, 0, 0), 0.0)
	var driver_input := TestWorld.Scripted.new()
	var gunner_input := TestWorld.Scripted.new()
	var mate_input := TestWorld.Scripted.new()
	var other_input := TestWorld.Scripted.new()
	var driver := game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(-10, 0.05, 10)), driver_input)
	var gunner := game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(-14, 0.05, 10)), gunner_input)
	var mate := game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(-30, 0.05, 30)), mate_input)
	var other := game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(-34, 0.05, 30)), other_input)
	var enemy := game.add_soldier(1, Transform3D(Basis.IDENTITY, Vector3(200, 0.05, 200)), TestWorld.Scripted.new())
	var notes: Array[String] = []
	game.deploy_result.connect(func(id: int, text: String) -> void: if id == driver.entity_id: notes.append(text))
	await ticks(4)
	var dray: Vehicle = game.fleet.hulls.get(pad.hull_id)
	checks.check(dray != null, "a Dray spawns on its pad")
	if dray == null:
		return
	checks.check(Vehicle.NAMES[Vehicle.Kind.DRAY] == "Cairn Dray" and Vehicle.SEATS[Vehicle.Kind.DRAY] == 2 and dray.health == 600.0, "the Cairn Dray has two seats and 600 hull")
	checks.check(Vehicle.SPEED[Vehicle.Kind.DRAY] < Vehicle.SPEED[Vehicle.Kind.TANK], "it's slower than the Crawler")
	await board(dray, driver, driver_input)
	await board(dray, gunner, gunner_input)
	checks.check(driver.vehicle_seat == 0 and gunner.vehicle_seat == 1 and dray.uses_personal_weapon(1), "a driver and a gunner with their own weapon board")

	# Moving, it won't unfold.
	driver_input.command.move = Vector2(0.0, 1.0)
	await ticks(150)
	checks.check(dray.velocity.length() > 5.0, "it drives (%.1f m/s)" % dray.velocity.length())
	await tap(driver_input, PlayerCommand.USE)
	checks.check(not dray.parked() and notes.has("Stop to unfold"), "it won't unfold while it's moving")
	await stop(driver_input, dray)
	# Next to a stand it won't either.
	var parked_at := dray.position
	dray.position = STAND_1 + Vector3(-20.0, dray.position.y - STAND_1.y, 0.0)
	checks.check(not game.fleet.park_problem(dray).is_empty(), "it won't unfold by a flag stand")
	dray.position = parked_at
	await tap(driver_input, PlayerCommand.DEPLOY)
	checks.check(dray.opening and dray.parked() and not dray.open(), "stopped on level ground, Deploy starts it unfolding")
	driver_input.command.move = Vector2(0.0, 1.0)
	await ticks(60)
	checks.check(dray.position.distance_to(parked_at) < 0.1, "it can't drive while it unfolds")
	driver_input.command.move = Vector2.ZERO
	await ticks(int(Vehicle.UNFOLD_TIME * 60.0))
	var station: InventoryStation = game.stations.get(dray.station_id)
	checks.check(dray.open() and station != null and station.hull_id == dray.entity_id, "after %.0f s it's open with a station" % Vehicle.UNFOLD_TIME)
	if station == null:
		return
	var tail := dray.to_local(station.global_position)
	checks.check(tail.z > Vehicle.SIZE[Vehicle.Kind.DRAY].z * 0.5 and absf(station.global_position.y) < 0.05, "its station pad is on the ground behind its tail")

	# A teammate on its pad gets a loadout, even with the base's power out.
	var generator := game.generator(0)
	generator.destroyed = true
	generator.health = 0.0
	checks.check(not game.powered(0) and game.station_working(station), "it works with the base's power out")
	other.position = station.global_position + Vector3.UP * 0.05
	other.velocity = Vector3.ZERO
	await ticks(4)
	checks.check(game.station_under(other) == station, "a teammate on its pad is on a working station")
	generator.destroyed = false
	generator.health = generator.max_health()

	# Respawning: one picks the Dray and one the base.
	var drays := game.spawn_drays(0)
	checks.check(drays.size() == 1 and drays[0] == dray and game.spawn_drays(1).is_empty(), "it's an open spawn point for its team only")
	mate_input.command.spawn = dray.entity_id
	await ticks(2)
	mate_input.command.spawn = -1
	checks.check(mate.spawn_hull == dray.entity_id, "a command picks the Dray to respawn at")
	game.damage(mate, 1000.0, enemy.entity_id, Weapon.DISC, mate.global_position)
	game.damage(other, 1000.0, enemy.entity_id, Weapon.DISC, other.global_position)
	_pending_spawn_pick(mate, dray)
	await ticks(int(Match.RESPAWN_DELAY * 60.0) + 10)
	checks.check(not mate.dead and mate.global_position.distance_to(dray.global_position) < 6.0, "it respawns beside the Dray (%.1f m off)" % mate.global_position.distance_to(dray.global_position))
	checks.check(not other.dead and other.global_position.distance_to(BASE_SPAWN) < 1.0, "one with no pick respawns at the base")
	mate.position = Vector3(-30, 0.05, 30)
	other.position = Vector3(-34, 0.05, 30)

	# Left open and empty, far from its pad, it stays out.
	await tap(driver_input, PlayerCommand.BOARD)
	await tap(gunner_input, PlayerCommand.BOARD)
	checks.check(dray.empty(), "the crew gets out")
	await ticks(int(VehicleFleet.RETURN_AFTER * 60.0) + 30)
	checks.check(game.fleet.hulls.has(dray.entity_id) and dray.open(), "an open Dray left empty isn't sent home")

	# Folding it closes the station at once, then it drives again.
	await board(dray, driver, driver_input)
	var station_id := station.entity_id
	await tap(driver_input, PlayerCommand.USE)
	checks.check(not dray.opening and dray.station_id == 0 and not game.stations.has(station_id), "Use folds it and its station goes")
	await ticks(int(Vehicle.FOLD_TIME * 60.0) + 4)
	checks.check(dray.fold == 0.0 and not dray.parked(), "after %.1f s it's folded" % Vehicle.FOLD_TIME)
	var folded_at := dray.position
	driver_input.command.move = Vector2(0.0, 1.0)
	await ticks(60)
	checks.check(dray.position.distance_to(folded_at) > 1.0, "folded, it drives again")
	await stop(driver_input, dray)

	# Unfolded again, a round trip through the state plays the same.
	await tap(driver_input, PlayerCommand.USE)
	await ticks(60)
	var saved := game.get_state()
	await ticks(200)
	var first_fold := dray.fold
	var first_station := dray.station_id
	game.set_state(saved)
	await ticks(200)
	checks.check(absf(dray.fold - first_fold) < 0.0001 and dray.station_id == first_station and game.stations.has(first_station), "unfolding plays out the same after a round trip (fold %.3f)" % dray.fold)

	# Destroyed, its station goes and a pick of it respawns at the base.
	await tap(driver_input, PlayerCommand.BOARD)
	mate_input.command.spawn = dray.entity_id
	await ticks(2)
	mate_input.command.spawn = -1
	var dray_id := dray.entity_id
	var dray_station := dray.station_id
	game.fleet.damage(dray, 700.0, enemy.entity_id, 1, Weapon.DISC)
	checks.check(not game.fleet.hulls.has(dray_id) and not game.stations.has(dray_station), "destroyed, the Dray and its station are gone")
	game.damage(mate, 1000.0, enemy.entity_id, Weapon.DISC, mate.global_position)
	await ticks(int(Match.RESPAWN_DELAY * 60.0) + 10)
	checks.check(not mate.dead and mate.global_position.distance_to(BASE_SPAWN) < 1.0, "a pick of a lost Dray respawns at the base")
	checks.check(pad.remaining > 0.0 and pad.remaining <= Vehicle.RESPAWN[Vehicle.Kind.DRAY], "its pad makes a new one after %.0f s" % Vehicle.RESPAWN[Vehicle.Kind.DRAY])
	game.queue_free()
	await process_frame


## Online the soldier's spawn_hull only changes when a snapshot comes, so
## the local input keeps its pick while dead, cycles on from it and the HUD
## shows it. The match here never runs the commands, as a server not heard
## from yet.
func _pending_spawn_pick(mate: Soldier, dray: Vehicle) -> void:
	var input := LocalInput.new()
	input.soldier = mate
	var hud := Hud.new(false)
	hud.soldier = mate
	hud.game = game
	hud.input = input
	input.cycle_spawn()
	var sent := input.make_command(1.0 / 60.0)
	checks.check(sent.spawn == 0 and input.spawn_choice() == 0 and mate.spawn_hull == dray.entity_id and hud.spawn_label().contains("Base"), "a pick not yet in a snapshot is sent and shown (%s)" % hud.spawn_label())
	input.cycle_spawn()
	checks.check(input.make_command(1.0 / 60.0).spawn == dray.entity_id and input.spawn_choice() == dray.entity_id and hud.spawn_label().contains("Dray"), "a second pick cycles on from the first, not from the soldier's")
	mate.spawn_hull = 0
	checks.check(input.make_command(1.0 / 60.0).spawn == dray.entity_id and input.spawn_choice() == dray.entity_id, "a snapshot with only the first pick keeps the second")
	mate.dead = false
	checks.check(input.make_command(1.0 / 60.0).spawn == -1 and input.spawn_choice() == 0, "alive again, the pick is dropped for the soldier's own")
	mate.dead = true
	mate.spawn_hull = dray.entity_id
	hud.free()
	input.free()


func _slope() -> void:
	floor.queue_free()
	await process_frame
	var hill := TestWorld.slope(root, 25.0)
	var gentle := TestWorld.slope(root, 8.0)
	gentle.position = Vector3(0.0, 0.0, 400.0)
	await physics_frame
	_new_game(63)
	await ticks(2)
	var on_hill := Vector3(60.0, -tan(deg_to_rad(25.0)) * 60.0 + 1.0, 0.0)
	var on_gentle := Vector3(60.0, -tan(deg_to_rad(8.0)) * 60.0 + 1.0, 400.0)
	checks.check(not game.fleet.level_for_dray(on_hill, 0.0), "a 25° slope is too steep to unfold on")
	checks.check(game.fleet.level_for_dray(on_gentle, 0.0), "across an 8° slope is level enough")
	game.queue_free()
	hill.queue_free()
	gentle.queue_free()
	await process_frame
	floor = TestWorld.flat_ground(root)
	await physics_frame


func _pod_bed() -> void:
	_new_game(65)
	var pod := game.add_pod(SITE, [STAND_0, STAND_1])
	game.start_clock()
	var pad := game.fleet.add_pad(0, Vehicle.Kind.DRAY, Vector3(0, 0, 0), 0.0)
	var driver_input := TestWorld.Scripted.new()
	var mate_input := TestWorld.Scripted.new()
	var driver := game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(-10, 0.05, 10)), driver_input)
	var mate := game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(-30, 0.05, 30)), mate_input)
	await ticks(4)
	var dray: Vehicle = game.fleet.hulls.get(pad.hull_id)
	if dray == null:
		checks.check(false, "a Dray spawns for Haul")
		return
	await board(dray, driver, driver_input)
	# Straight ahead (-z) is the pod's site.
	driver_input.command.move = Vector2(0.0, 1.0)
	for i in 600:
		if pod.mode == Flag.Mode.TOWED:
			break
		await physics_frame
	checks.check(pod.mode == Flag.Mode.TOWED and pod.tow_id == dray.entity_id and game.in_bed(pod), "driving onto the pod's site loads it into the bed")
	await ticks(40)
	var bed := dray.global_transform * Flag.BED_AT
	checks.check(pod.global_position.distance_to(bed) < 0.01, "it rides in the bed (%.2f m off)" % pod.global_position.distance_to(bed))
	await stop(driver_input, dray)
	await tap(driver_input, PlayerCommand.USE)
	checks.check(not dray.parked(), "it won't unfold with the pod in the bed")

	# A round trip through the state while it's loaded and driving.
	driver_input.command.move = Vector2(0.3, 1.0)
	await ticks(30)
	var saved := game.get_state()
	await ticks(120)
	var first := dray.position
	var first_pod := pod.global_position
	game.set_state(saved)
	await ticks(120)
	checks.check(dray.position.distance_to(first) < 0.001 and pod.global_position.distance_to(first_pod) < 0.001, "a run with the pod in the bed plays out the same after a round trip (%.4f m)" % pod.global_position.distance_to(first_pod))
	await stop(driver_input, dray)

	# A soldier by the cart's side takes it off.
	mate.position = dray.global_transform * Vector3(Vehicle.SIZE[Vehicle.Kind.DRAY].x * 0.5 + mate.tuning.radius + 0.1, 0.0, Flag.BED_AT.z)
	mate.position.y = 0.05
	mate.velocity = Vector3.ZERO
	await ticks(4)
	checks.check(pod.mode == Flag.Mode.CARRIED and pod.carrier_id == mate.entity_id, "a soldier beside the cart takes the pod out of the bed")

	# Loaded again, an enemy hit on the cart's side knocks it out.
	pod.send_home()
	mate.position = Vector3(-60, 0.05, 60)
	await tap(driver_input, PlayerCommand.BOARD)
	driver.position = Vector3(-70, 0.05, 60)
	await ticks(2)
	pod.hook(dray.entity_id)
	await ticks(2)
	var side := dray.global_transform * Vector3(Vehicle.SIZE[Vehicle.Kind.DRAY].x * 0.5, 0.0, Flag.BED_AT.z)
	var from := side + dray.global_basis.x * 30.0
	checks.check(pod.mode == Flag.Mode.TOWED and pod.global_position.distance_to(dray.global_transform * Flag.BED_AT) < 0.01, "the pod stays in an empty Dray's bed")
	game._hit_tow(from, side, 0.0, 1, 12.0)
	checks.check(pod.mode == Flag.Mode.TOWED, "one light hit doesn't knock it out")
	game._hit_tow(from, side, 0.0, 0, 50.0)
	checks.check(pod.mode == Flag.Mode.TOWED, "its own team's shots don't")
	game._hit_tow(from, side, 0.0, 1, 30.0)
	checks.check(pod.mode == Flag.Mode.DROPPED and pod.hook_lock > 0.0, "more hits on the cart's side knock it out of the bed")
	await ticks(90)
	var out := dray.to_local(pod.global_position)
	checks.check(absf(out.x) > Vehicle.SIZE[Vehicle.Kind.DRAY].x * 0.5 and pod.mode == Flag.Mode.DROPPED, "it tips out over a side (%.1f m out)" % out.x)
	game.queue_free()
	await process_frame
