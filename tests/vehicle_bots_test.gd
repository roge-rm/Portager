extends SceneTree

var checks := TestWorld.Checks.new()
var game: Match
var director: BotDirector
var ferry_pad: VehiclePad
var wing_pad: VehiclePad
var floor: StaticBody3D


func _initialize() -> void:
	_run.call_deferred()


func _setup() -> void:
	floor = TestWorld.flat_ground(root)
	game = Match.new(27)
	root.add_child(game)
	game.add_flag(0, Vector3(-105, 0.5, 0), Vector3(-105, 0.5, 0))
	game.add_flag(1, Vector3(155, 0.5, 0), Vector3(155, 0.5, 0))
	wing_pad = game.fleet.add_pad(0, Vehicle.Kind.GUNSHIP, Vector3(-153, 0, -18), -PI * 0.5)
	ferry_pad = game.fleet.add_pad(0, Vehicle.Kind.TRANSPORT, Vector3(-153, 0, 21), -PI * 0.5)
	var graph := RouteGraph.new()
	for x in range(-160, 161, 20):
		for z in range(-40, 41, 20):
			graph.add_point(Vector3(x, 0.05, z))
	graph.auto_link(31.0, func(_x: float, _z: float) -> float: return 0.0, func(_x: float, _z: float) -> bool: return false)
	director = BotDirector.new(game, graph)
	for k in 8:
		var at := Vector3(-178.0 - (k % 3) * 3.0, 0.05, 14.0 + k * 3.0 if k < 4 else -12.0 - k * 3.0)
		director.add_bot(0, Transform3D(Basis.IDENTITY, at))


func _run() -> void:
	await _check_player_board_order()
	await _check_tow()
	await _check_skiff_tow()
	await _check_skiff_carry()
	await _check_haul_tow()
	await _check_haul_strike()
	await _check_dray_park()
	await _check_dray_haul()
	await _check_crew_reservations()
	_setup()
	# Three crew at once from eight bots, over the usual quarter.
	BotVehicles.crew_share = 0.5
	var crew_ready := false
	var rider_id := 0
	var runner_reserved := false
	for i in 60 * 45:
		await physics_frame
		for brain: BotBrain in director.brains:
			if brain.is_flag_runner() and director.vehicle_orders.jobs.has(brain.soldier.entity_id):
				runner_reserved = true
		var ferry: Vehicle = game.fleet.hulls.get(ferry_pad.hull_id)
		var wing: Vehicle = game.fleet.hulls.get(wing_pad.hull_id)
		if ferry != null and wing != null and wing.crew[0] != 0 and ferry.crew[0] != 0 and ferry.crew[1] != 0:
			crew_ready = true
			rider_id = ferry.crew[1]
			break
	checks.check(crew_ready, "bots board a gunship and crew a transport with a passenger")
	checks.check(not runner_reserved, "the flag runner has no vehicle boarding job")
	if not crew_ready:
		checks.finish(self)
		return
	var wing: Vehicle = game.fleet.hulls[wing_pad.hull_id]
	var ferry: Vehicle = game.fleet.hulls[ferry_pad.hull_id]
	var original_range := wing.position.distance_to(game.stands[0])
	var escape := TestWorld.Scripted.new()
	escape.command.yaw = PI
	escape.command.move.y = 1.0
	escape.command.buttons = PlayerCommand.SKI
	var enemy := game.add_soldier(1, Transform3D(Basis.IDENTITY, Vector3(7.0, 0.05, -75.0)), escape)
	enemy.velocity = Vector3(0, 0, 25)
	game._take_flag(game.flags[0], enemy)
	var closest := INF
	var furthest := original_range
	var altitude := 0.0
	var delivered := false
	var fired := false
	var drop := director.vehicle_orders.mission_objective(ferry, director.commander(0))
	game.fired.connect(func(_id: int, weapon: int) -> void:
		if weapon == Weapon.TURRET:
			set_meta("wing_fired", true))
	game.hit.connect(func(_attacker: int, victim: int, weapon: int) -> void:
		if victim == enemy.entity_id and weapon == Weapon.TURRET and game.carried_flag(victim) != null and enemy.velocity.length() >= 18.0:
			set_meta("wing_hit_carrier", true))
	for i in 60 * 35:
		await physics_frame
		closest = minf(closest, wing.position.distance_to(enemy.position))
		furthest = maxf(furthest, wing.position.distance_to(game.stands[0]))
		altitude = maxf(altitude, ferry.position.y)
		var rider := game.soldier(rider_id)
		delivered = delivered or (rider.vehicle_id == 0 and rider.position.distance_to(drop) < 30.0)
		fired = has_meta("wing_fired")
		if delivered and has_meta("wing_hit_carrier"):
			break
	checks.check(closest < 90.0 and furthest > original_range + 10.0 and fired, "the gunship follows and fires on the enemy carrier (closest %.1f m, advanced %.1f m, fired %s)" % [closest, furthest - original_range, fired])
	checks.check(has_meta("wing_hit_carrier"), "the gunship lands a hit while the carrier is skiing at speed")
	checks.check(delivered and altitude > 12.0, "a bot flies the transport and unloads its passenger near the enemy base (height %.1f m)" % altitude)
	await physics_frame
	checks.check(not director.vehicle_orders.foot_support(rider_id).is_empty(), "an unloaded passenger has a time-limited task on foot")
	var wing_pilot := game.soldier(wing.crew[0])
	if wing_pilot != null:
		var boss := director.commander(0)
		boss._lock(director.brain_of(wing_pilot.entity_id), BotBrain.Role.DEFENCE, 0, -1, Orders.Kind.SET_ROLE, 0)
		for i in 60 * 12:
			await physics_frame
			if wing_pilot.vehicle_id == 0:
				break
	checks.check(wing_pilot != null and wing_pilot.vehicle_id == 0 and wing.crew[0] == 0, "a gunship pilot lands and exits for an order on foot")
	await _ochre_fold()
	checks.finish(self)


## The commander calls a tow for their dropped flag: a bot drives a sled
## over it, tows it home and a teammate takes it off the hook.
func _check_tow() -> void:
	floor = TestWorld.flat_ground(root)
	game = Match.new(41)
	root.add_child(game)
	game.add_flag(0, Vector3(-105, 0.5, 0), Vector3(-105, 0.5, 0))
	game.add_flag(1, Vector3(155, 0.5, 0), Vector3(155, 0.5, 0))
	var sled_pad := game.fleet.add_pad(0, Vehicle.Kind.BIKE, Vector3(-140, 0, 30), PI * 0.5)
	var graph := RouteGraph.new()
	for x in range(-160, 161, 20):
		for z in range(-40, 41, 20):
			graph.add_point(Vector3(x, 0.05, z))
	graph.auto_link(31.0, func(_x: float, _z: float) -> float: return 0.0, func(_x: float, _z: float) -> bool: return false)
	director = BotDirector.new(game, graph)
	for k in 6:
		director.add_bot(0, Transform3D(Basis.IDENTITY, Vector3(-150.0 - k * 3.0, 0.05, 20.0 + k * 3.0)))
	await physics_frame
	var flag: Flag = game.flags[1]
	flag.global_transform = Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(60, 0.25, 30))
	flag.drop(Vector3.ZERO, Vector3.ZERO, 90.0)
	var called := false
	var towed_by_bot := false
	var nearer_home := false
	var taken_off := false
	for i in 60 * 50:
		await physics_frame
		called = called or director.commander(0).tow_call().is_finite()
		if flag.mode == Flag.Mode.TOWED:
			var sled: Vehicle = game.fleet.hulls.get(flag.tow_id)
			towed_by_bot = towed_by_bot or (sled != null and sled.pad_id == sled_pad.entity_id and director.brain_of(sled.crew[0]) != null)
			nearer_home = nearer_home or flag.global_position.distance_to(game.stands[0]) < 40.0
		elif towed_by_bot and (game.scores[0] > 0 or (flag.mode == Flag.Mode.CARRIED and game.team_of(flag.carrier_id) == 0)):
			taken_off = true
			break
	checks.check(called, "the commander calls a tow for their dropped flag")
	checks.check(towed_by_bot, "a bot drives the sled over their flag and hooks it")
	checks.check(nearer_home, "the bot tows it back towards our stand")
	checks.check(taken_off, "a teammate takes it off the hook")
	game.free()
	floor.free()


## Flat ground with flags, a route lattice and six team 0 bots at their base,
## with deep water across x from -70 to 10.
func _skiff_setup(seed_value: int) -> void:
	floor = TestWorld.flat_ground(root)
	game = Match.new(seed_value)
	var spec := MapSpec.new()
	spec.add_tide(1.2, 1.2, 60.0, 0.0, Rect2(-70.0, -500.0, 80.0, 1000.0))
	game.world_state.setup(spec.features, seed_value)
	root.add_child(game)
	game.add_flag(0, Vector3(-105, 0.5, 0), Vector3(-105, 0.5, 0))
	game.add_flag(1, Vector3(155, 0.5, 0), Vector3(155, 0.5, 0))
	var graph := RouteGraph.new()
	for x in range(-160, 161, 20):
		for z in range(-40, 41, 20):
			graph.add_point(Vector3(x, 0.05, z))
	graph.auto_link(31.0, func(_x: float, _z: float) -> float: return 0.0, func(_x: float, _z: float) -> bool: return false)
	director = BotDirector.new(game, graph)
	for k in 6:
		director.add_bot(0, Transform3D(Basis.IDENTITY, Vector3(-150.0 - k * 3.0, 0.05, 20.0 + k * 3.0)))


## Their flag lies across deep water: the commander sends the Skiff, not
## the Sled, which can't cross, and a bot tows it back over the water.
func _check_skiff_tow() -> void:
	_skiff_setup(45)
	var sled_pad := game.fleet.add_pad(0, Vehicle.Kind.BIKE, Vector3(-135, 0, 30), PI * 0.5)
	var skiff_pad := game.fleet.add_pad(0, Vehicle.Kind.SKIFF, Vector3(-135, 0, -10), PI * 0.5)
	await physics_frame
	var flag: Flag = game.flags[1]
	flag.global_transform = Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(50, 0.25, 20))
	flag.drop(Vector3.ZERO, Vector3.ZERO, 90.0)
	var sent := false
	var sled_sent := false
	var crewed := 0
	var towed := false
	var back_over := false
	for i in 60 * 50:
		await physics_frame
		for hull: Vehicle in game.fleet.hulls.values():
			if director.vehicle_orders.mission_kind(hull) == "tow":
				sent = sent or hull.pad_id == skiff_pad.entity_id
				sled_sent = sled_sent or hull.pad_id == sled_pad.entity_id
			if hull.pad_id == skiff_pad.entity_id:
				crewed = maxi(crewed, hull.crew.size() - hull.crew.count(0))
		if flag.mode == Flag.Mode.TOWED:
			var skiff: Vehicle = game.fleet.hulls.get(flag.tow_id)
			towed = towed or (skiff != null and skiff.pad_id == skiff_pad.entity_id and director.brain_of(skiff.crew[0]) != null)
			back_over = towed and flag.global_position.x < -75.0
			if back_over:
				break
	checks.check(sent and not sled_sent, "with water in the way the commander sends the Skiff to tow, not the Sled")
	checks.check(crewed >= 1, "bots crew the Skiff (%d aboard at most)" % crewed)
	checks.check(towed, "a bot drives the Skiff over the water and hooks their flag")
	checks.check(back_over, "and tows it back across the water")
	game.free()
	floor.free()


## A bot in a Skiff's rear seat holding a caught flag: the bot driver runs it
## home and the catcher gets out near the stand and scores on foot.
func _check_skiff_carry() -> void:
	_skiff_setup(49)
	var pad := game.fleet.add_pad(0, Vehicle.Kind.SKIFF, Vector3(40, 0, 30), PI * 0.5)
	await physics_frame
	await physics_frame
	var skiff: Vehicle = game.fleet.hulls.get(pad.hull_id)
	if skiff == null:
		checks.check(false, "the Skiff spawns")
		return
	var brains := director.brains
	var driver := brains[0].soldier
	var rear := brains[1].soldier
	for seat in 2:
		var who := driver if seat == 0 else rear
		skiff.crew[seat] = who.entity_id
		who.mount(skiff.entity_id, seat)
	game._catch_flag(game.flags[1], rear)
	var got_out := false
	var scored := false
	for i in 60 * 40:
		await physics_frame
		got_out = got_out or (rear.vehicle_id == 0 and game.carried_flag(rear.entity_id) != null and rear.at().distance_to(game.stands[0]) < 40.0)
		if game.scores[0] > 0:
			scored = true
			break
	checks.check(got_out, "the bot driver takes the caught flag home and the catcher gets out near the stand")
	checks.check(scored, "the catcher scores with it on foot")
	game.free()
	floor.free()


## A Haul match on flat ground with team 0's bots at their base, and the pod
## at rest in the middle.
func _haul_setup(seed_value: int) -> Flag:
	floor = TestWorld.flat_ground(root)
	game = Match.new(seed_value)
	game.stands[0] = Vector3(-105, 0.5, 0)
	game.stands[1] = Vector3(155, 0.5, 0)
	var pod := game.add_pod(Vector3(20, Flag.POD_LENGTH * 0.5 + 0.1, 0), [game.stands[0], game.stands[1]])
	root.add_child(game)
	var graph := RouteGraph.new()
	for x in range(-160, 161, 20):
		for z in range(-40, 41, 20):
			graph.add_point(Vector3(x, 0.05, z))
	graph.auto_link(31.0, func(_x: float, _z: float) -> float: return 0.0, func(_x: float, _z: float) -> bool: return false)
	director = BotDirector.new(game, graph)
	for k in 6:
		director.add_bot(0, Transform3D(Basis.IDENTITY, Vector3(-150.0 - k * 3.0, 0.05, 20.0 + k * 3.0)))
	return pod


## In Haul, a bot takes the neutral Sled to tow the loose pod.
func _check_haul_tow() -> void:
	var pod := _haul_setup(43)
	var pad := game.fleet.add_pad(-1, Vehicle.Kind.BIKE, Vector3(-90, 0, 30), 0.0)
	await physics_frame
	pod.global_transform = Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(40, 0.5, 30))
	pod.drop(Vector3.ZERO, Vector3.ZERO, 90.0)
	var taken := false
	var towed := false
	for i in 60 * 50:
		await physics_frame
		var sled: Vehicle = game.fleet.hulls.get(pad.hull_id)
		if sled != null and sled.crew[0] != 0 and director.brain_of(sled.crew[0]) != null:
			taken = taken or sled.team == 0
		if pod.mode == Flag.Mode.TOWED:
			var hull: Vehicle = game.fleet.hulls.get(pod.tow_id)
			towed = hull != null and hull.pad_id == pad.entity_id and hull.team == 0
			if towed:
				break
	checks.check(taken, "a bot boards the neutral sled in Haul and it becomes its team's")
	checks.check(towed, "the bot tows the loose pod with it")
	game.free()
	floor.free()


## The commander sends a crew to park the Dray partway up the lane, and it
## unfolds there into a station the team can spawn at.
func _check_dray_park() -> void:
	floor = TestWorld.flat_ground(root)
	game = Match.new(51)
	root.add_child(game)
	game.add_flag(0, Vector3(-105, 0.5, 0), Vector3(-105, 0.5, 0))
	game.add_flag(1, Vector3(155, 0.5, 0), Vector3(155, 0.5, 0))
	var graph := RouteGraph.new()
	for x in range(-160, 161, 20):
		for z in range(-40, 41, 20):
			graph.add_point(Vector3(x, 0.05, z))
	graph.auto_link(31.0, func(_x: float, _z: float) -> float: return 0.0, func(_x: float, _z: float) -> bool: return false)
	director = BotDirector.new(game, graph)
	for k in 6:
		director.add_bot(0, Transform3D(Basis.IDENTITY, Vector3(-150.0 - k * 3.0, 0.05, 20.0 + k * 3.0)))
	var pad := game.fleet.add_pad(0, Vehicle.Kind.DRAY, Vector3(-135, 0, 30), -PI * 0.5)
	await physics_frame
	var sent := false
	var opened := false
	var far := 0.0
	for i in 60 * 60:
		await physics_frame
		var dray: Vehicle = game.fleet.hulls.get(pad.hull_id)
		if dray == null:
			continue
		sent = sent or director.vehicle_orders.mission_kind(dray) == "park"
		if dray.open():
			opened = true
			far = Vector2(dray.position.x - pad.position.x, dray.position.z - pad.position.z).length()
			break
	checks.check(sent, "the commander sends the Dray on a park mission")
	checks.check(opened and far > 40.0, "bots drive the Dray forward and unfold it (%.0f m out)" % far)
	checks.check(opened and game.spawn_drays(0).size() == 1, "the parked Dray is a team spawn point")
	game.free()
	floor.free()


## In Haul, a bot crew loads the pod at its site into the Dray's bed.
func _check_dray_haul() -> void:
	var pod := _haul_setup(53)
	var pad := game.fleet.add_pad(0, Vehicle.Kind.DRAY, Vector3(-135, 0, 30), -PI * 0.5)
	await physics_frame
	var sent := false
	var loaded := false
	for i in 60 * 60:
		await physics_frame
		var dray: Vehicle = game.fleet.hulls.get(pad.hull_id)
		if dray == null:
			continue
		sent = sent or director.vehicle_orders.mission_kind(dray) == "tow"
		if pod.mode == Flag.Mode.TOWED and pod.tow_id == dray.entity_id:
			loaded = true
			break
	checks.check(sent, "in Haul the commander sends the Dray for the pod")
	checks.check(loaded, "a bot crew loads the pod into the Dray's bed")
	game.free()
	floor.free()


## In Haul, the commander sends the Kite with a tail gunner at an enemy
## carrying the pod, and it drops a bomb near them.
func _check_haul_strike() -> void:
	var pod := _haul_setup(47)
	var pad := game.fleet.add_pad(0, Vehicle.Kind.BOMBER, Vector3(-140, 0, 30), -PI * 0.5)
	var carrier := game.add_soldier(1, Transform3D(Basis.IDENTITY, Vector3(10, 0.05, 0)), TestWorld.Scripted.new())
	await physics_frame
	game._take_flag(pod, carrier)
	var orders := director.vehicle_orders
	orders._assign(game)
	var kite: Vehicle = game.fleet.hulls.get(pad.hull_id)
	var mission: Dictionary = orders.missions.get(kite.entity_id, {}) if kite != null else {}
	var seats := []
	for job: Dictionary in orders.jobs.values():
		if kite != null and job.hull == kite.entity_id:
			seats.append(job.seat)
	seats.sort()
	checks.check(mission.get("kind", "") == "strike" and mission.get("target", 0) == carrier.entity_id, "the commander sends the Kite at the enemy pod carrier")
	checks.check(seats == [0, 1], "a pilot and a tail gunner are picked for it")
	var bombed := INF
	var gunner := false
	game.fired.connect(func(shooter: int, slot: int) -> void:
		if kite != null and game.fleet.hulls.has(kite.entity_id) and shooter == kite.crew[0] and slot == Weapon.MORTAR:
			var shot: Projectile = game.projectiles.back()
			set_meta("bomb_id", shot.id))
	for i in 60 * 60:
		await physics_frame
		if kite == null or not game.fleet.hulls.has(kite.entity_id):
			break
		gunner = gunner or (kite.crew[1] != 0 and director.brain_of(kite.crew[1]) != null)
		for shot: Projectile in game.projectiles:
			if shot.id == get_meta("bomb_id", -1):
				bombed = minf(bombed, Vector2(shot.position.x, shot.position.z).distance_to(Vector2(carrier.position.x, carrier.position.z)))
		if bombed < 12.0:
			break
	checks.check(gunner, "a bot rides in the Kite's tail gunner seat")
	checks.check(bombed < 20.0, "the Kite drops a bomb near the pod carrier (%.1f m)" % bombed)
	game.free()
	floor.free()


func _check_player_board_order() -> void:
	_setup()
	await physics_frame
	await physics_frame
	var hull: Vehicle = game.fleet.hulls[wing_pad.hull_id]
	var input := TestWorld.Scripted.new()
	var driver := game.add_soldier(0, Transform3D(Basis.IDENTITY, hull.position + Vector3(2.0, 0.0, 0.0)), input)
	input.command.buttons = PlayerCommand.BOARD
	await physics_frame
	await physics_frame
	input.command.buttons = 0
	checks.check(hull.crew[0] == driver.entity_id, "the player takes the pilot seat")
	var order := PlayerCommand.new()
	order.order = Orders.Kind.BOARD_MY_VEHICLE
	game._apply_order(driver.entity_id, order)
	var jobs := director.vehicle_orders.jobs
	var invited := 0
	for id: int in jobs:
		if director.vehicle_orders.has_invitation(id):
			invited = id
			break
	checks.check(invited != 0, "Board my vehicle sends a teammate to the passenger seat")
	for i in 60 * 15:
		await physics_frame
		if invited != 0 and hull.crew[1] == invited:
			break
	checks.check(invited != 0 and hull.crew[1] == invited, "the ordered bot walks over and boards the player's vehicle")
	for i in 60:
		await physics_frame
	checks.check(invited != 0 and hull.crew[1] == invited, "the bot stays aboard while the player pilots")
	game.free()
	floor.free()
	await physics_frame


func _check_crew_reservations() -> void:
	_setup()
	var orders := director.vehicle_orders
	var runner: BotBrain
	for i in 20:
		await physics_frame
		for brain: BotBrain in director.brains:
			if brain.is_flag_runner():
				runner = brain
				break
		if runner != null and game.fleet.hulls.has(ferry_pad.hull_id):
			break
	var ferry: Vehicle = game.fleet.hulls.get(ferry_pad.hull_id)
	checks.check(ferry != null and orders.mission_kind(ferry).is_empty(), "an idle flag runner does not call a ferry")
	if runner != null:
		runner.attacking = true
		orders._assign(game)
	var has_delivery := ferry != null and orders.mission_kind(ferry) == "deliver"
	checks.check(has_delivery, "a ferry reserves a pilot and passenger for the flag runner")
	if has_delivery:
		var before := orders.get_state()
		orders.set_state(before)
		checks.check(orders.get_state() == before, "crew missions and reservations round-trip in bot state")
		checks.check(orders.ferry_departure(ferry) == BotVehicles.Departure.WAIT, "the ferry waits for its assigned crew at the pad")
		var human := game.add_soldier(0, Transform3D(Basis.IDENTITY, ferry.position))
		ferry.crew[0] = human.entity_id
		human.mount(ferry.entity_id, 0)
		await physics_frame
		await physics_frame
		var stranded := false
		for job: Dictionary in orders.jobs.values():
			stranded = stranded or job.hull == ferry.entity_id
		checks.check(not stranded and ferry.crew[0] == human.entity_id, "a human pilot cancels the bot reservations without losing the seat")
	var enemy := game.add_soldier(1, Transform3D(Basis.IDENTITY, Vector3(-40.0, 0.05, 0.0)))
	var boss := director.commander(0)
	boss.known[enemy.entity_id] = {"position": enemy.position, "velocity": Vector3.ZERO, "tick": game.tick}
	if runner != null:
		runner.attacking = false
	orders._assign(game)
	var wing: Vehicle = game.fleet.hulls.get(wing_pad.hull_id)
	checks.check(wing != null and orders.mission_kind(wing).is_empty(), "a nearby attacker does not pull a bot off the ground to patrol")
	if wing == null:
		game.free()
		floor.free()
		return
	for brain: BotBrain in director.brains:
		if not brain.is_flag_runner() and brain.soldier.vehicle_id == 0 and not orders.jobs.has(brain.soldier.entity_id):
			brain.role = BotBrain.Role.LIGHT_DEFENCE
			brain.soldier.position = wing.position + Vector3(0, 0, 6)
			break
	for brain: BotBrain in director.brains:
		if brain.soldier.position.distance_to(wing.position) > 10.0:
			brain.soldier.position.x -= 25.0
	game._take_flag(game.flags[0], enemy)
	orders._assign(game)
	orders.update()
	boss.known.erase(enemy.entity_id)
	var boards_to_intercept := false
	var pilot: BotBrain
	for brain: BotBrain in director.brains:
		if orders.is_intercept_job(brain.soldier.entity_id):
			boards_to_intercept = boards_to_intercept or brain._choose_goal()[0] == BotBrain.Goal.VEHICLE
			if orders.jobs[brain.soldier.entity_id].seat == 0:
				pilot = brain
	checks.check(boards_to_intercept, "a reserved gunship crew boards while its flag is out")
	if pilot != null:
		checks.check(orders.jobs[pilot.soldier.entity_id].until == game.tick + BotVehicles.INTERCEPT_BOARD_TICKS, "an interception reserves the close pilot for only a few seconds")
		for i in BotVehicles.INTERCEPT_BOARD_TICKS:
			await physics_frame
			if pilot.soldier.vehicle_id == wing.entity_id:
				break
		var boarded := pilot.soldier.vehicle_id == wing.entity_id
		checks.check(boarded, "the close interceptor boards before its reservation expires")
		if boarded:
			wing.position.y += 25.0
			orders._assign(game)
			game._return_flag(game.flags[0], 0)
			for brain: BotBrain in director.brains:
				if brain.is_flag_runner():
					brain.attacking = false
					brain.goal = BotBrain.Goal.DEFEND
			orders._assign(game)
			checks.check(orders.mission_kind(wing) == "hold", "an airborne interceptor waits briefly for the next assignment")
			game.tick += BotVehicles.COVER_WAIT_TICKS
			orders._assign(game)
			orders.rider_command(pilot)
			checks.check(orders.ferry.trips.get(wing.entity_id, {}).get("returning", false), "a gunship heads for a safe landing when its target is gone")
	for brain: BotBrain in director.brains:
		if brain.soldier.vehicle_id == 0:
			_check_support_expiry(brain)
			break
	game.free()
	floor.free()


func _check_support_expiry(brain: BotBrain) -> void:
	var orders := director.vehicle_orders
	var id := brain.soldier.entity_id
	var drop := Vector3(92.0, 0.05, 32.0)
	brain.role = BotBrain.Role.MIDFIELD
	brain.goal = BotBrain.Goal.NONE
	orders.delivered[id] = {"hull": 0, "target": 0, "objective": drop, "until": game.tick + 1}
	brain.think()
	checks.check(brain.goal_target == drop, "a delivered bot can cover the landing objective while its runner is away")
	game.tick += 1
	orders._update_delivered(game)
	brain.think()
	checks.check(brain.goal_target != drop, "a delivered bot resumes its role when landing support expires")


func _ochre_fold() -> void:
	game.free()
	floor.free()
	var map := OchreFold.new()
	root.add_child(map)
	game = Match.new(27)
	game.terrain = map.terrain
	for team in 2:
		game.spawns[team] = map.spawn_points(team)
		game.add_flag(team, map.stand_point(team), map.flag_rest(team))
		map.add_vehicle_pads(game, team)
	root.add_child(game)
	director = BotDirector.new(game, map.route_graph)
	for team in 2:
		for k in 8:
			director.add_bot(team, map.spawn_point(team, k))
	game.prepare_terrain()
	var pilots := [false, false]
	for i in 60 * 45:
		await physics_frame
		for craft: Vehicle in game.fleet.hulls.values():
			if craft.crew[0] != 0 and craft.flies() and craft.position.y > game.fleet.pads[craft.pad_id].position.y + 8.0:
				pilots[craft.team] = true
		if pilots[0] and pilots[1]:
			break
	checks.check(pilots[0] and pilots[1], "bots on both teams reach and fly their vehicles from the usual Ochre Fold spawns (%s)" % str(pilots))
