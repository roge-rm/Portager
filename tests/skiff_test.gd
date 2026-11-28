extends SceneTree

## Checks the Shoal Skiff on flat ground: it rides over deep water a Sled
## stops at, its rear seat uses its own weapon and catches and passes a flag,
## a skier behind it gets a draft, wind pushes it while it's driven and not
## while it's parked, and a run on water plays out the same after
## get_state() and set_state().
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . -s tests/skiff_test.gd

const TICK := 1.0 / 60.0
## Water a metre deep over z < -30.
const WATER := Rect2(-500.0, -530.0, 1000.0, 500.0)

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


func board(craft: Vehicle, who: Soldier, input: TestWorld.Scripted) -> void:
	who.position = craft.position + Vector3(Vehicle.SIZE[craft.kind].x * 0.5 + 1.2, -craft.position.y + 0.05, 1.0)
	who.velocity = Vector3.ZERO
	await ticks(4)
	input.command.board_id = craft.entity_id
	await tap(input, PlayerCommand.BOARD)
	input.command.board_id = 0


func _features(level: float, wind: float) -> Array[Dictionary]:
	var spec := MapSpec.new()
	spec.add_tide(level, level, 60.0, 0.0, WATER)
	if wind > 0.0:
		spec.add_wind(0.0, 0.0, Vector2(wind, wind), 30.0)
	return spec.features


func _new_game(seed_value: int, features: Array[Dictionary]) -> void:
	game = Match.new(seed_value)
	game.world_state.setup(features, seed_value)
	game.add_flag(0, Vector3(-150, 0.5, 120), Vector3(-150, 0.5, 120))
	game.add_flag(1, Vector3(150, 0.5, 120), Vector3(150, 0.5, 120))
	root.add_child(game)


func _run() -> void:
	await _water_and_seats()
	await _wind_and_replay()
	checks.finish(self)


func _water_and_seats() -> void:
	_new_game(51, _features(1.0, 0.0))
	var skiff_pad := game.fleet.add_pad(0, Vehicle.Kind.SKIFF, Vector3(0, 0, 0), 0.0)
	var sled_pad := game.fleet.add_pad(0, Vehicle.Kind.BIKE, Vector3(20, 0, 0), 0.0)
	var driver_input := TestWorld.Scripted.new()
	var rear_input := TestWorld.Scripted.new()
	var sled_input := TestWorld.Scripted.new()
	var passer_input := TestWorld.Scripted.new()
	var driver := game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(-10, 0.05, 10)), driver_input)
	var rear := game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(-14, 0.05, 10)), rear_input)
	var sled_driver := game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(30, 0.05, 10)), sled_input)
	var passer := game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(-60, 0.05, 60)), passer_input)
	await ticks(4)
	var skiff: Vehicle = game.fleet.hulls.get(skiff_pad.hull_id)
	var sled: Vehicle = game.fleet.hulls.get(sled_pad.hull_id)
	checks.check(skiff != null and sled != null and skiff.hovers(), "a Skiff and a Sled spawn")
	if skiff == null or sled == null:
		return
	checks.check(Vehicle.NAMES[Vehicle.Kind.SKIFF] == "Shoal Skiff" and Vehicle.SEATS[Vehicle.Kind.SKIFF] == 2, "the Shoal Skiff has two seats")
	await board(skiff, driver, driver_input)
	await board(skiff, rear, rear_input)
	await board(sled, sled_driver, sled_input)
	checks.check(driver.vehicle_seat == 0 and rear.vehicle_seat == 1 and rear.vehicle_id == skiff.entity_id, "a driver and a rear seat board the Skiff")
	checks.check(skiff.uses_personal_weapon(1) and not skiff.uses_personal_weapon(0), "the rear seat uses its own weapon")
	checks.check(skiff.to_local(skiff.seat_eye(1)).z > 0.8, "the rear seat sits behind the driver")
	var fired := [false]
	var on_fired := func(shooter: int, _slot: int) -> void: fired[0] = fired[0] or shooter == rear.entity_id
	game.fired.connect(on_fired)
	rear_input.command.yaw = PI
	await tap(rear_input, PlayerCommand.FIRE)
	game.fired.disconnect(on_fired)
	checks.check(fired[0], "the rear seat fires from the Skiff")

	# Both drive at the water.
	driver_input.command.move = Vector2(0.0, 1.0)
	sled_input.command.move = Vector2(0.0, 1.0)
	await ticks(200)
	var over := game.world_state.water_level_at(skiff.position) + Vehicle.ride_height(Vehicle.Kind.SKIFF)
	checks.check(skiff.position.z < -70.0, "the Skiff crosses deep water (to z %.1f)" % skiff.position.z)
	checks.check(absf(skiff.position.y - over) < 0.3, "it rides on the water (%.2f m, water ride height %.2f m)" % [skiff.position.y, over])
	checks.check(sled.position.z > -33.0, "the Sled stops at the same water (at z %.1f)" % sled.position.z)
	driver_input.command.move = Vector2.ZERO
	sled_input.command.move = Vector2.ZERO
	await ticks(220)

	# A teammate's pass dropping onto the rear seat is caught there.
	var flag: Flag = game.flags[1]
	var seat := skiff.seat_eye(1)
	flag.throw(Transform3D(Basis.IDENTITY, seat + Vector3.UP * 1.5), Vector3.ZERO, Vector3.ZERO, 60.0, passer.entity_id)
	await ticks(20)
	checks.check(flag.mode == Flag.Mode.CARRIED and flag.carrier_id == rear.entity_id, "the rear seat catches a pass")
	checks.check(rear.vehicle_id == skiff.entity_id, "and stays aboard")
	rear_input.command.yaw = 0.0
	rear_input.command.pitch = 0.3
	await tap(rear_input, PlayerCommand.PASS)
	checks.check(flag.in_flight() and flag.passer_id == rear.entity_id, "the rear seat passes it on")
	# A pass that comes down on the driver's seat isn't caught there.
	await ticks(200)
	flag.send_home()
	var front := skiff.global_transform * Vector3(0.0, 0.0, -Vehicle.SIZE[Vehicle.Kind.SKIFF].z * 0.5 - 0.4)
	flag.throw(Transform3D(Basis.IDENTITY, front + Vector3.UP * 1.0), Vector3.ZERO, Vector3.ZERO, 60.0, passer.entity_id)
	await ticks(20)
	checks.check(flag.mode != Flag.Mode.CARRIED, "the driver can't catch one")
	flag.send_home()

	# A skier in the cone behind a fast Skiff gets a draft.
	var skier := game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(200, 0.05, 200)), TestWorld.Scripted.new())
	skiff.velocity = Vector3(0.0, 0.0, -40.0)
	var stern := skiff.global_transform * Vector3(0.0, 0.0, Vehicle.SIZE[Vehicle.Kind.SKIFF].z * 0.5)
	skier.global_position = Vector3(stern.x, stern.y - Vehicle.ride_height(Vehicle.Kind.SKIFF), stern.z + 4.5)
	skier.velocity = Vector3(0.0, 0.0, -32.0)
	var draft := skier.draft_from_hull(skiff)
	checks.check(draft > 0.5 and skier.draft_amount() >= draft, "a skier behind a fast Skiff gets a draft (%.2f)" % draft)
	skiff.team = 1
	checks.check(skier.draft_from_hull(skiff) == 0.0, "not behind an enemy Skiff")
	skiff.team = 0
	skiff.velocity = Vector3.ZERO
	game.queue_free()
	await process_frame


func _wind_and_replay() -> void:
	_new_game(53, _features(1.0, 12.0))
	var skiff_pad := game.fleet.add_pad(0, Vehicle.Kind.SKIFF, Vector3(0, 0, 0), 0.0)
	var sled_pad := game.fleet.add_pad(0, Vehicle.Kind.BIKE, Vector3(30, 0, 0), 0.0)
	var parked_pad := game.fleet.add_pad(0, Vehicle.Kind.SKIFF, Vector3(-40, 0, 0), 0.0)
	var input := TestWorld.Scripted.new()
	var sled_input := TestWorld.Scripted.new()
	var driver := game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(-10, 0.05, 10)), input)
	var sled_driver := game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(40, 0.05, 10)), sled_input)
	await ticks(4)
	var skiff: Vehicle = game.fleet.hulls.get(skiff_pad.hull_id)
	var sled: Vehicle = game.fleet.hulls.get(sled_pad.hull_id)
	var parked: Vehicle = game.fleet.hulls.get(parked_pad.hull_id)
	if skiff == null or sled == null or parked == null:
		checks.check(false, "the hulls spawn in the wind")
		return
	checks.check(game.world_state.wind_at(skiff.position).x > 11.0, "the wind blows along x (%.1f m/s)" % game.world_state.wind_at(skiff.position).x)
	var parked_at := parked.position
	await board(skiff, driver, input)
	await board(sled, sled_driver, sled_input)
	var skiff_x := skiff.position.x
	var sled_x := sled.position.x
	input.command.move = Vector2(0.0, 1.0)
	sled_input.command.move = Vector2(0.0, 1.0)
	await ticks(100)
	var drift := skiff.position.x - skiff_x
	checks.check(drift > 3.0 and absf(sled.position.x - sled_x) < 0.5, "wind pushes a driven Skiff sideways (%.1f m) and not a Sled (%.1f m)" % [drift, sled.position.x - sled_x])
	checks.check(parked.position.distance_to(parked_at) < 0.05, "a parked Skiff stays on its pad in the wind")
	# Out on the water in the wind, a run comes back the same.
	await ticks(60)
	var saved := game.get_state()
	await ticks(90)
	var first := skiff.position
	var first_speed := skiff.velocity
	game.set_state(saved)
	await ticks(90)
	checks.check(skiff.position.distance_to(first) < 0.001 and skiff.velocity.distance_to(first_speed) < 0.001,
		"a Skiff run on water plays out the same after a round trip (%.4f m apart)" % skiff.position.distance_to(first))
	checks.check(game.world_state.water_level_at(skiff.position) > 0.5, "the round trip was on the water")
	game.queue_free()
	await process_frame
