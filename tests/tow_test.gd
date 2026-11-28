extends SceneTree

## Checks the tow line: a Tern Sled hooks a dropped enemy flag, the cable holds
## its length while the flag swings and stays above the ground, a hit on the
## flag or cable that adds up knocks it loose, it snags on walls and enemy
## force fields, the tow load slows the sled, the driver lets it go with Pass, a towed flag
## can't score until a teammate takes it off, its own team touching it sends
## it home, the hull being destroyed drops it, and a Morrow Ferry tow comes
## back the same after get_state() and set_state(), held to about a cable
## length up with a heavier load, and a Crawler won't hook a flag.
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . -s tests/tow_test.gd

const STAND_0 := Vector3(-100.0, 0.0, 0.0)
const STAND_1 := Vector3(100.0, 0.0, 0.0)

var checks := TestWorld.Checks.new()
var game: Match
var driver: Soldier
var mate: Soldier
var enemy: Soldier
var driver_input := TestWorld.Scripted.new()
var mate_input := TestWorld.Scripted.new()
var enemy_input := TestWorld.Scripted.new()
var bike_pad: VehiclePad
var ferry_pad: VehiclePad
var flag: Flag


func _initialize() -> void:
	TestWorld.flat_ground(root)
	game = Match.new(31)
	game.spawns[0] = [Transform3D(Basis.IDENTITY, STAND_0 + Vector3(10.0, 0.5, 20.0))]
	game.spawns[1] = [Transform3D(Basis.IDENTITY, STAND_1 + Vector3(-10.0, 0.5, 20.0))]
	game.add_flag(0, STAND_0, STAND_0 + Vector3.UP * 2.0)
	game.add_flag(1, STAND_1, STAND_1 + Vector3.UP * 2.0)
	root.add_child(game)
	bike_pad = game.fleet.add_pad(0, Vehicle.Kind.BIKE, Vector3(0, 0, 60), 0.0)
	ferry_pad = game.fleet.add_pad(0, Vehicle.Kind.TRANSPORT, Vector3(40, 0, 60), 0.0)
	driver = game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(-3, 0.05, 64)), driver_input)
	mate = game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(-60, 0.05, -60)), mate_input)
	enemy = game.add_soldier(1, Transform3D(Basis.IDENTITY, Vector3(60, 0.05, -60)), enemy_input)
	flag = game.flags[1]
	_run.call_deferred()


func ticks(count: int) -> void:
	for i in count:
		await physics_frame


func tap(input: TestWorld.Scripted, button: int) -> void:
	input.command.buttons |= button
	await ticks(2)
	input.command.buttons &= ~button
	await ticks(2)


func put(who: Soldier, at: Vector3) -> void:
	who.position = at
	who.velocity = Vector3.ZERO


func board(craft: Vehicle, who: Soldier, input: TestWorld.Scripted) -> void:
	put(who, craft.position + Vector3(Vehicle.SIZE[craft.kind].x * 0.5 + 1.2, -craft.position.y + 0.05, 1.0))
	await ticks(4)
	input.command.board_id = craft.entity_id
	await tap(input, PlayerCommand.BOARD)
	input.command.board_id = 0


## Puts the hull standing still at a spot on the ground, facing yaw.
func park(craft: Vehicle, at: Vector3, yaw := 0.0) -> void:
	craft.position = Vector3(at.x, Vehicle.ride_height(craft.kind), at.z)
	craft.velocity = Vector3.ZERO
	craft.kick = Vector3.ZERO
	craft.yaw = yaw
	craft.rotation.y = yaw


## Drops the enemy flag lying still at a spot.
func lay_flag(at: Vector3) -> void:
	if flag.mode != Flag.Mode.HOME:
		flag.send_home()
	flag.global_transform = Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(at.x, 0.25, at.z))
	flag.drop(Vector3.ZERO, Vector3.ZERO, 60.0)


## Hooks the enemy flag to the hull right behind it.
func hook_behind(craft: Vehicle) -> void:
	lay_flag(craft.position + craft.global_basis.z * (Vehicle.SIZE[craft.kind].z * 0.5 + 1.5))
	await ticks(2)


func _run() -> void:
	await ticks(4)
	var bike: Vehicle = game.fleet.hulls.get(bike_pad.hull_id)
	var ferry: Vehicle = game.fleet.hulls.get(ferry_pad.hull_id)
	checks.check(bike != null and ferry != null, "a sled and a ferry spawn")
	if bike == null or ferry == null:
		checks.finish(self)
		return
	await board(bike, driver, driver_input)
	checks.check(driver.vehicle_id == bike.entity_id and driver.vehicle_seat == 0, "the driver boards the sled")

	# The tow load takes a little off the sled's speed.
	driver_input.command.yaw = 0.0
	park(bike, Vector3(-60, 0, 40))
	driver_input.command.move = Vector2(0, 1)
	await ticks(90)
	var free_speed := Vector2(bike.velocity.x, bike.velocity.z).length()
	driver_input.command.move = Vector2.ZERO
	park(bike, Vector3(-60, 0, 40))
	await hook_behind(bike)
	driver_input.command.move = Vector2(0, 1)
	await ticks(90)
	var towing_speed := Vector2(bike.velocity.x, bike.velocity.z).length()
	driver_input.command.move = Vector2.ZERO
	checks.check(flag.mode == Flag.Mode.TOWED and towing_speed < free_speed * 0.97 and towing_speed > free_speed * 0.8, "towing slows the sled a little (%.1f against %.1f m/s)" % [towing_speed, free_speed])

	# Driving over a dropped enemy flag hooks it.
	park(bike, Vector3(0, 0, 30))
	lay_flag(Vector3(0, 0, 0))
	await ticks(30)
	checks.check(flag.mode == Flag.Mode.DROPPED, "the flag lies dropped before the sled reaches it")
	driver_input.command.move = Vector2(0, 1)
	driver_input.command.yaw = 0.0
	for i in 120:
		await physics_frame
		if flag.mode == Flag.Mode.TOWED:
			break
	checks.check(flag.mode == Flag.Mode.TOWED and flag.tow_id == bike.entity_id and game.towed_by(bike.entity_id) == flag, "driving over a dropped enemy flag hooks it")

	# The cable holds its length while the sled turns, the flag swings out to the
	# side and stays above the ground.
	var longest := 0.0
	var lowest := INF
	var widest := 0.0
	for i in 240:
		if i == 60:
			driver_input.command.yaw = PI * 0.6
		if i == 150:
			driver_input.command.yaw = -PI * 0.2
		await physics_frame
		if flag.mode != Flag.Mode.TOWED:
			break
		longest = maxf(longest, Flag.hitch(bike).distance_to(flag.global_position))
		lowest = minf(lowest, flag.global_position.y)
		widest = maxf(widest, absf(bike.to_local(flag.global_position).x))
	checks.check(flag.mode == Flag.Mode.TOWED, "the flag stays on the hook while driving")
	checks.check(longest <= Flag.TOW_LENGTH + 0.01 and longest > Flag.TOW_REST, "the cable stretches but holds its length (longest %.2f m)" % longest)
	checks.check(lowest >= 0.19, "the towed flag drags along above the ground (lowest %.2f m)" % lowest)
	checks.check(widest > 1.0, "the towed flag swings out on a turn (%.2f m to the side)" % widest)

	# An enemy blast beside it knocks it loose into a normal drop at its speed.
	var speed := flag.tow_velocity
	game.explode(flag.global_position + Vector3(2.0, 0.0, 0.0), Weapon.DISC, enemy.entity_id)
	checks.check(flag.mode == Flag.Mode.DROPPED and not flag.freeze and flag.tow_id == 0, "a blast near the towed flag knocks it loose")
	checks.check(flag.linear_velocity.distance_to(speed) < 0.01 and flag.return_in > 0.0, "it comes off with its speed as a dropped flag")
	driver_input.command.move = Vector2.ZERO
	await ticks(60)

	# Shots through the cable add up: one chaingun round leaves it on, a short
	# burst knocks it loose. A shot from the towing team does nothing.
	park(bike, Vector3(0, 0, 30))
	await ticks(100)
	await hook_behind(bike)
	checks.check(flag.mode == Flag.Mode.TOWED, "the sled hooks a flag lying behind it")
	var middle := Flag.hitch(bike).lerp(flag.global_position, 0.5)
	_shoot(driver, middle + Vector3(-6.0, 0.0, 0.0), Vector3(300.0, 0.0, 0.0))
	await ticks(3)
	checks.check(flag.mode == Flag.Mode.TOWED, "a shot from the towing team passes the cable")
	middle = Flag.hitch(bike).lerp(flag.global_position, 0.5)
	_shoot(enemy, middle + Vector3(-6.0, 0.0, 0.0), Vector3(300.0, 0.0, 0.0))
	await ticks(3)
	checks.check(flag.mode == Flag.Mode.TOWED and flag.tow_damage > 0.0, "one enemy chaingun round on the cable doesn't knock it loose")
	for k in 5:
		middle = Flag.hitch(bike).lerp(flag.global_position, 0.5)
		_shoot(enemy, middle + Vector3(-6.0, 0.0, 0.0), Vector3(300.0, 0.0, 0.0))
		await ticks(2)
		if flag.mode != Flag.Mode.TOWED:
			break
	await ticks(2)
	checks.check(flag.mode == Flag.Mode.DROPPED, "a short enemy burst on the cable knocks the flag loose")

	# The driver lets go with Pass.
	await ticks(100)
	await hook_behind(bike)
	checks.check(flag.mode == Flag.Mode.TOWED, "hooked again after the lock")
	await tap(driver_input, PlayerCommand.PASS)
	checks.check(flag.mode == Flag.Mode.DROPPED and flag.hook_lock > 0.0, "the driver's Pass drops the towed flag")

	# Towed onto our stand it doesn't score. A teammate on foot taking it off
	# the hook carries it, and scores at the stand.
	await ticks(100)
	driver_input.command.yaw = 0.0
	park(bike, STAND_0 + Vector3(0, 0, -8))
	await hook_behind(bike)
	checks.check(flag.mode == Flag.Mode.TOWED, "hooked near our stand")
	flag.global_position = STAND_0 + Vector3(0, 0.3, -4.0)
	await ticks(30)
	checks.check(flag.mode == Flag.Mode.TOWED and game.scores[0] == 0, "a towed flag at the stand can't be captured")
	put(mate, flag.global_position - Vector3(0, 0.3, 0))
	await ticks(2)
	checks.check(flag.mode == Flag.Mode.CARRIED and flag.carrier_id == mate.entity_id, "a teammate on foot takes it off the hook as a carrier")
	put(mate, STAND_0)
	await ticks(4)
	checks.check(game.scores[0] == 1 and flag.mode == Flag.Mode.HOME, "the teammate scores with it at the stand")

	# Its own team touching a towed flag sends it home.
	park(bike, Vector3(0, 0, 30))
	await ticks(4)
	await hook_behind(bike)
	checks.check(flag.mode == Flag.Mode.TOWED, "hooked out in the field")
	put(enemy, flag.global_position - Vector3(0, 0.3, 0))
	await ticks(2)
	checks.check(flag.mode == Flag.Mode.HOME, "the flag's own team touching it returns it")
	put(enemy, Vector3(60, 0.05, -60))

	# Swung into a wall it snags and drops where it was last clear.
	park(bike, Vector3(-30, 0, 30))
	await ticks(4)
	await hook_behind(bike)
	var spot := flag.global_position
	var wall := StaticBody3D.new()
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(0.5, 2.0, 4.0)
	wall_shape.shape = wall_box
	wall.add_child(wall_shape)
	wall.position = spot + Vector3(0.55, 1.0 - spot.y, 0.0)
	root.add_child(wall)
	await physics_frame
	var before := flag.global_position
	flag.tow_velocity = Vector3(60.0, 0.0, 0.0)
	await physics_frame
	checks.check(flag.mode == Flag.Mode.DROPPED and flag.global_position.distance_to(before) < 0.05, "a towed flag that hits a wall snags and drops at its last clear spot")
	wall.queue_free()
	await ticks(4)

	# The towing team's own force field lets it through, the other team's
	# snags it.
	park(bike, Vector3(-30, 0, 30))
	await ticks(4)
	await hook_behind(bike)
	spot = flag.global_position
	game.add_field(0, spot + Vector3(1.0, 0.0, 0.0), Vector3(0.4, 3.0, 4.0))
	flag.tow_velocity = Vector3(60.0, 0.0, 0.0)
	await ticks(2)
	checks.check(flag.mode == Flag.Mode.TOWED, "the towing team's own force field lets the towed flag through")
	park(bike, Vector3(-30, 0, 0))
	await ticks(4)
	await hook_behind(bike)
	spot = flag.global_position
	game.add_field(1, spot + Vector3(1.0, 0.0, 0.0), Vector3(0.4, 3.0, 4.0))
	before = flag.global_position
	flag.tow_velocity = Vector3(60.0, 0.0, 0.0)
	await ticks(2)
	checks.check(flag.mode == Flag.Mode.DROPPED and flag.global_position.distance_to(before) < 0.6, "an enemy force field snags the towed flag")

	# Destroying the hull drops it.
	await hook_behind(bike)
	checks.check(flag.mode == Flag.Mode.TOWED, "hooked before the sled is destroyed")
	game.fleet.damage(bike, 10000.0, enemy.entity_id, 1, Weapon.DISC)
	checks.check(not game.fleet.hulls.has(bike.entity_id) and flag.mode == Flag.Mode.DROPPED, "destroying the sled drops the towed flag")
	await ticks(10)

	# A ferry tow in flight comes back the same after a state round trip.
	put(mate, Vector3(-60, 0.05, -60))
	await board(ferry, mate, mate_input)
	checks.check(mate.vehicle_id == ferry.entity_id and mate.vehicle_seat == 0, "a pilot boards the ferry")
	park(ferry, Vector3(40, 0, 20))
	await ticks(100)
	await hook_behind(ferry)
	checks.check(flag.mode == Flag.Mode.TOWED and flag.tow_id == ferry.entity_id, "the ferry hooks a dropped flag")
	mate_input.command.move = Vector2(0, 1)
	mate_input.command.buttons = PlayerCommand.JET
	await ticks(60)
	var saved := game.get_state()
	var flag_saved := flag.get_state()
	await ticks(45)
	var first := flag.global_position
	var first_speed := flag.tow_velocity
	game.set_state(saved)
	checks.check(flag.mode == Flag.Mode.TOWED and flag.tow_id == ferry.entity_id and flag.tow_velocity == flag_saved.tow_velocity, "set_state() restores the tow")
	await ticks(45)
	checks.check(flag.global_position.distance_to(first) < 0.05 and flag.tow_velocity.distance_to(first_speed) < 0.05, "the tow plays out the same after a round trip (%.3f m apart)" % flag.global_position.distance_to(first))
	checks.check(flag.global_position.y > 0.3 and flag.global_position.y < VehicleFleet.tow_ceiling(ferry.kind), "the flag hangs under the flying ferry (%.1f m up)" % flag.global_position.y)
	# Towing holds it to about a cable length up however long it climbs.
	await ticks(240)
	var ceiling := VehicleFleet.tow_ceiling(ferry.kind)
	checks.check(ferry.position.y < ceiling + 0.6 and ferry.position.y > ceiling - 3.0, "a towing ferry stays about a cable length up (%.1f m, cap %.1f m)" % [ferry.position.y, ceiling])
	checks.check(VehicleFleet.tow_load(ferry) > Flag.CARGO_MASS * 2.0, "a flying hull feels the flag's weight more than a ground one")
	var ferry_heft := sqrt(Vehicle.MASS[Vehicle.Kind.TRANSPORT] / (Vehicle.MASS[Vehicle.Kind.TRANSPORT] + VehicleFleet.tow_load(ferry)))
	var sled_heft := sqrt(Vehicle.MASS[Vehicle.Kind.BIKE] / (Vehicle.MASS[Vehicle.Kind.BIKE] + Flag.CARGO_MASS))
	checks.check(ferry_heft < 0.93 and ferry_heft <= sled_heft + 0.02, "the ferry loses about as much speed to a tow as a sled (%.2f against %.2f)" % [ferry_heft, sled_heft])
	mate_input.command.move = Vector2.ZERO
	mate_input.command.buttons = PlayerCommand.PASS
	await ticks(3)
	mate_input.command.buttons = PlayerCommand.JET
	await ticks(200)
	mate_input.command.buttons = 0
	checks.check(flag.mode != Flag.Mode.TOWED and ferry.position.y > ceiling + 8.0, "once it lets go the ferry climbs past the cap (%.1f m)" % ferry.position.y)
	await _crawler()
	await _skiff()
	checks.finish(self)


## A Basalt Crawler doesn't hook a flag; it only tows Haul's pod.
func _crawler() -> void:
	var pad := game.fleet.add_pad(0, Vehicle.Kind.TANK, Vector3(-40, 0, 60), 0.0)
	await ticks(3)
	var crawler: Vehicle = game.fleet.hulls.get(pad.hull_id)
	checks.check(crawler != null, "a crawler spawns")
	if crawler == null:
		return
	if mate.vehicle_id != 0:
		await tap(mate_input, PlayerCommand.BOARD)
	await board(crawler, driver, driver_input)
	park(crawler, Vector3(-40, 0, 20))
	await hook_behind(crawler)
	checks.check(driver.vehicle_id == crawler.entity_id and flag.mode == Flag.Mode.DROPPED, "a crawler driven over a dropped flag doesn't hook it")
	checks.check(Match.can_tow(Vehicle.Kind.TANK, true) and not Match.can_tow(Vehicle.Kind.TANK, false), "a crawler can tow the pod but not a flag")


## A Shoal Skiff hooks a flag and tows it out over deep water, where the
## flag skims along the top.
func _skiff() -> void:
	var spec := MapSpec.new()
	spec.add_tide(1.0, 1.0, 60.0, 0.0, Rect2(-500.0, 150.0, 1000.0, 300.0))
	game.world_state.setup(spec.features, 31)
	var pad := game.fleet.add_pad(0, Vehicle.Kind.SKIFF, Vector3(-70, 0, 60), 0.0)
	await ticks(3)
	var skiff: Vehicle = game.fleet.hulls.get(pad.hull_id)
	checks.check(skiff != null, "a skiff spawns")
	if skiff == null:
		return
	if driver.vehicle_id != 0:
		await tap(driver_input, PlayerCommand.BOARD)
	await board(skiff, driver, driver_input)
	driver_input.command.yaw = PI
	park(skiff, Vector3(-70, 0, 110), PI)
	await hook_behind(skiff)
	checks.check(flag.mode == Flag.Mode.TOWED and flag.tow_id == skiff.entity_id, "a skiff hooks a dropped flag")
	checks.check(VehicleFleet.tow_load(skiff) == Flag.CARGO_MASS, "it feels the flag like a Sled does")
	driver_input.command.move = Vector2(0, 1)
	var lowest := INF
	for i in 220:
		await ticks(1)
		if skiff.position.z > 165.0 and flag.mode == Flag.Mode.TOWED:
			lowest = minf(lowest, flag.global_position.y)
	driver_input.command.move = Vector2.ZERO
	checks.check(skiff.position.z > 175.0 and flag.mode == Flag.Mode.TOWED, "it tows the flag out over deep water (to z %.0f)" % skiff.position.z)
	checks.check(lowest > 1.0 and lowest < 3.0, "the flag skims on the water (lowest %.2f m, water at 1 m)" % lowest)
	game.world_state.setup([], 31)


func _shoot(shooter: Soldier, from: Vector3, velocity: Vector3) -> void:
	var shot := Projectile.new()
	shot.id = game.next_id
	game.next_id += 1
	shot.weapon = Weapon.CHAINGUN
	shot.shooter = shooter.entity_id
	shot.team = shooter.team
	shot.position = from
	shot.velocity = velocity
	shot.damage = Weapon.all[Weapon.CHAINGUN].damage
	game.projectiles.append(shot)
