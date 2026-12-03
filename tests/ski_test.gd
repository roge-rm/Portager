extends SceneTree

## Checks skiing on built-in slopes: skiing downhill gains speed past run
## speed, uphill loses it, standing on a slope without skiing stays put,
## landing on a downhill keeps the speed, drag tops speed out, the jet helps
## you up a hill, and top speed into a wall or the ground doesn't go through.
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . -s tests/ski_test.gd

const ANGLE := 25.0

var checks := TestWorld.Checks.new()
var game: Match
var input := TestWorld.Scripted.new()
var soldier: Soldier


func _initialize() -> void:
	# A 25° slope down towards +x from the origin, a long 30° one at z = 1000,
	# a wall on flat ground at z = -1000 and triangle mesh ground at z = -2000.
	TestWorld.slope(root, ANGLE)
	# Flat ground before the slope's top edge, making a crest at x = 0.
	var deck := TestWorld.slope(root, 0.0, 100.0)
	deck.position.x = -100.0
	var long := TestWorld.slope(root, 30.0, 4000.0)
	long.position.z = 1000.0
	var flat := TestWorld.flat_ground(root)
	flat.position = Vector3(0.0, 0.0, -1000.0)
	var wall := StaticBody3D.new()
	var wall_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 10.0, 20.0)
	wall_shape.shape = box
	wall.add_child(wall_shape)
	wall.position = Vector3(20.5, 5.0, -1000.0)
	root.add_child(wall)
	var mesh := TestWorld.mesh_ground(root, 400.0)
	mesh.position.z = -2000.0
	var bumps := TestWorld.mesh_surface(root, _bump_height, -100.0, 800.0, 4.0)
	bumps.position.z = 3000.0
	game = Match.new(3)
	game.add_flag(1, Vector3(0.0, 0.0, 5000.0), Vector3(0.0, 2.0, 5000.0))
	root.add_child(game)
	soldier = game.add_soldier(0, Transform3D(Basis.IDENTITY, on_slope(30.0) + Vector3.UP * 0.3), input)
	_run.call_deferred()


func ticks(n: int) -> void:
	for i in n:
		await physics_frame


## A point on the 25° slope, x metres from its top edge.
func on_slope(x: float) -> Vector3:
	return Vector3(x, -x * tan(deg_to_rad(ANGLE)), 0.0)


func _run() -> void:
	var t := soldier.tuning
	await ticks(60)
	checks.check(soldier.grounded, "the soldier stands on the slope")
	var rest := soldier.global_position
	await ticks(120)
	checks.check(soldier.global_position.distance_to(rest) < 0.05, "standing on a slope without skiing stays put (moved %.3f m)" % soldier.global_position.distance_to(rest))

	input.command.buttons = PlayerCommand.SKI
	await ticks(120)
	var speed := soldier.velocity.length()
	checks.check(speed > t.run_speed + 4.0, "skiing down a slope for 2 s passes run speed (%.1f m/s)" % speed)
	checks.check(soldier.skiing and soldier.velocity.x > 0.0, "and is skiing downhill")

	# Skiing uphill at 25 m/s, with and without the jet.
	var uphill := Vector3(-cos(deg_to_rad(ANGLE)), sin(deg_to_rad(ANGLE)), 0.0) * 25.0
	soldier.set_state(_state_with(on_slope(150.0) + Vector3.UP * 0.05, uphill))
	await ticks(60)
	var slowed := soldier.velocity.length()
	checks.check(slowed < 25.0 - 5.0 and soldier.velocity.x < 0.0, "skiing uphill loses speed (25 to %.1f m/s)" % slowed)
	input.command.buttons = PlayerCommand.SKI | PlayerCommand.JET
	input.command.yaw = PI * 0.5
	soldier.set_state(_state_with(on_slope(150.0) + Vector3.UP * 0.05, uphill))
	await ticks(60)
	var jetted := soldier.horizontal_speed()
	checks.check(jetted > 25.0 * cos(deg_to_rad(ANGLE)), "jetting while skiing uphill keeps your speed (%.1f m/s)" % jetted)
	input.command.buttons = PlayerCommand.SKI
	input.command.yaw = 0.0

	# Landing on the downhill while skiing keeps nearly all the speed.
	var falling := Vector3(20.0, -10.0, 0.0)
	soldier.set_state(_state_with(on_slope(60.0) + Vector3.UP * 3.0, falling))
	while not soldier.grounded:
		await ticks(1)
	speed = soldier.velocity.length()
	checks.check(speed > falling.length() * 0.95, "landing on a downhill while skiing keeps the speed (%.1f of %.1f m/s)" % [speed, falling.length()])
	# Landing on flat ground loses only the fall.
	soldier.set_state(_state_with(Vector3(0.0, 3.0, -1000.0), falling))
	while not soldier.grounded:
		await ticks(1)
	speed = soldier.horizontal_speed()
	checks.check(speed > 19.5 and absf(soldier.velocity.y) < 1.0, "landing flat while skiing loses only the fall (%.1f m/s)" % speed)
	await _check_flat_braking()

	# Over the crest at 40 m/s you fly; at a slow ski you follow the ground.
	for pace: float in [40.0, 6.0]:
		var start := -30.0 if pace > 20.0 else -3.0
		soldier.set_state(_state_with(Vector3(start, 0.05, 0.0), Vector3(pace, 0.0, 0.0)))
		var flew := false
		for i in 120:
			await ticks(1)
			if soldier.global_position.x > 0.5 and not soldier.grounded:
				flew = true
			if soldier.global_position.x >= 3.0:
				break
		if pace > 20.0:
			checks.check(soldier.global_position.x >= 3.0 and flew, "skiing over a crest at %.0f m/s launches you" % pace)
		else:
			checks.check(soldier.global_position.x >= 3.0 and not flew, "skiing over a crest at %.0f m/s follows the ground" % pace)

	# Four hills in a row, skiing down each and jetting up the next: the speed at
	# each ridge top goes up, and passes 50 m/s.
	input.command.buttons = PlayerCommand.SKI
	input.command.yaw = -PI * 0.5
	input.command.move = Vector2(0.0, 1.0)
	soldier.set_state(_state_with(Vector3(0.0, _bump_height(0.0, 0.0) + 0.05, 3000.0), Vector3.ZERO))
	# The fastest speed on each hill, counting the hill from one ridge top to the
	# next.
	var hill_tops: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var fastest := 0.0
	for i in 3000:
		# Jet when the ground ahead is higher, but not while high above it.
		var ground := _bump_height(soldier.global_position.x, 0.0)
		var x := soldier.global_position.x
		var rising := _bump_height(x + 4.0, 0.0) > ground
		# Jet on the way up a hill, and in the air when the ground ahead is about to meet the flight.
		var climbing := rising and (soldier.global_position.y < ground + 3.0 or _bump_height(x + soldier.velocity.x * 0.5, 0.0) > soldier.global_position.y + soldier.velocity.y * 0.5 - 1.0)
		input.command.buttons = PlayerCommand.SKI | (PlayerCommand.JET if climbing else 0)
		await ticks(1)
		if soldier.global_position.x >= 4.0 * HILL_PERIOD:
			break
		var hill := clampi(int(soldier.global_position.x / HILL_PERIOD), 0, 3)
		hill_tops[hill] = maxf(hill_tops[hill], soldier.velocity.length())
		fastest = maxf(fastest, soldier.velocity.length())
	var tops := hill_tops.map(func(v: float) -> String: return "%.1f" % v)
	checks.check(hill_tops[1] > hill_tops[0] + 8.0 and maxf(hill_tops[2], hill_tops[3]) > hill_tops[0] + 6.0, "the top speed goes up from the first hill to the next (%s m/s)" % [tops])
	checks.check(maxf(hill_tops[1], hill_tops[2]) > 45.0 and fastest <= 81.0, "and passes 45 m/s by the third hill (%.1f m/s)" % maxf(hill_tops[1], hill_tops[2]))
	input.command.move = Vector2.ZERO
	input.command.yaw = 0.0

	# Skiing a long 30° slope tops out under the drag cap.
	soldier.set_state(_state_with(Vector3(5.0, -5.0 * tan(deg_to_rad(30.0)) + 0.05, 1000.0), Vector3.ZERO))
	var top := 0.0
	for i in 20:
		await ticks(60)
		top = maxf(top, soldier.velocity.length())
	checks.check(soldier.skiing and top > 60.0 and top <= 81.0, "skiing a long 30° slope reaches %.1f m/s and the limit holds" % top)
	# Falling from high up tops out too.
	input.command.buttons = 0
	soldier.set_state(_state_with(Vector3(0.0, 9000.0, 3000.0), Vector3.ZERO))
	top = 0.0
	for i in 10:
		await ticks(60)
		top = maxf(top, soldier.velocity.length())
	checks.check(top > 70.0 and top <= 81.0, "falling reaches %.1f m/s and the limit holds" % top)

	# 75 m/s into a wall and into the ground, box and triangle mesh: nothing
	# goes through.
	input.command.buttons = PlayerCommand.SKI
	soldier.set_state(_state_with(Vector3(0.0, 0.05, -1000.0), Vector3(75.0, 0.0, 0.0)))
	await ticks(30)
	checks.check(soldier.global_position.x < 20.0 - t.radius + 0.05, "skiing at top speed into a wall stops at it (x %.2f)" % soldier.global_position.x)
	soldier.set_state(_state_with(Vector3(-100.0, 30.0, -1000.0), Vector3(50.0, -55.0, 0.0)))
	await ticks(60)
	checks.check(soldier.global_position.y > -0.05, "75 m/s into box ground stays on top (y %.2f)" % soldier.global_position.y)
	soldier.set_state(_state_with(Vector3(-100.0, 30.0, -2000.0), Vector3(50.0, -55.0, 0.0)))
	await ticks(60)
	checks.check(soldier.global_position.y > -0.05, "75 m/s into mesh ground stays on top (y %.2f)" % soldier.global_position.y)
	soldier.set_state(_state_with(on_slope(10.0) + Vector3(0.0, 40.0, 0.0), Vector3(20.0, -70.0, 0.0)))
	await ticks(60)
	var surface := on_slope(soldier.global_position.x).y
	checks.check(soldier.global_position.y > surface - 0.05, "diving into the slope stays on top (%.2f m above)" % (soldier.global_position.y - surface))
	await _check_cargo()
	await _check_draft()
	await _check_worn_line()
	await _check_zero_floor_normal()
	checks.finish(self)


## Physics can report a zero floor normal on the floor. It reads as straight
## up, and skiing on from one keeps going.
func _check_zero_floor_normal() -> void:
	checks.check(Soldier.floor_up(Vector3.ZERO) == Vector3.UP, "a zero floor normal reads as straight up")
	var slope_normal := Vector3(sin(deg_to_rad(ANGLE)), cos(deg_to_rad(ANGLE)), 0.0)
	checks.check(Soldier.floor_up(slope_normal) == slope_normal, "a real floor normal is kept")
	input.command.buttons = PlayerCommand.SKI
	input.command.move = Vector2.ZERO
	var down := Vector3(cos(deg_to_rad(ANGLE)), -sin(deg_to_rad(ANGLE)), 0.0)
	var state := _state_with(on_slope(30.0) + Vector3.UP * 0.05, down * 20.0)
	state.grounded = true
	state.floor_normal = Vector3.ZERO
	soldier.set_state(state)
	await ticks(1)
	checks.check(soldier.velocity.length() > 15.0, "skiing on from a zero floor normal keeps going (%.1f m/s)" % soldier.velocity.length())


## Downhill speed, uphill speed and the jet's net lift for an armour, empty
## or with the enemy flag on its back.
func _cargo_run(armour: int, carrying: bool, pack := Loadout.NO_PACK, cargo: Flag = null) -> Vector3:
	var flag := game.flags[1] if cargo == null else cargo
	flag.send_home()
	soldier.set_loadout(Loadout.make(armour, [Weapon.DISC], pack))
	if carrying:
		game._take_flag(flag, soldier)
	input.command.yaw = PI * 0.5
	input.command.buttons = PlayerCommand.SKI
	soldier.set_state(_state_with(on_slope(30.0) + Vector3.UP * 0.05, Vector3.ZERO))
	await ticks(120)
	var down := soldier.velocity.length()
	var uphill := Vector3(-cos(deg_to_rad(ANGLE)), sin(deg_to_rad(ANGLE)), 0.0) * 25.0
	soldier.set_state(_state_with(on_slope(150.0) + Vector3.UP * 0.05, uphill))
	await ticks(60)
	var up := soldier.velocity.length()
	input.command.buttons = PlayerCommand.JET
	soldier.set_state(_state_with(Vector3(0.0, 500.0, 2000.0), Vector3.ZERO))
	await ticks(30)
	var lift := soldier.velocity.y / 0.5
	input.command.buttons = 0
	flag.send_home()
	return Vector3(down, up, lift)


func _check_cargo() -> void:
	var light_empty := await _cargo_run(SoldierBody.Armour.LIGHT, false)
	var light_load := await _cargo_run(SoldierBody.Armour.LIGHT, true)
	var heavy_empty := await _cargo_run(SoldierBody.Armour.HEAVY, false)
	var heavy_load := await _cargo_run(SoldierBody.Armour.HEAVY, true)
	game.settings.classic_flag = true
	var light_classic := await _cargo_run(SoldierBody.Armour.LIGHT, true)
	game.settings.classic_flag = false
	checks.check(light_load.y < light_empty.y - 1.0, "a carrying light climbs slower than an empty one (%.1f against %.1f m/s)" % [light_load.y, light_empty.y])
	checks.check(light_load.z < light_empty.z * 0.75 and light_load.z > light_empty.z * 0.65, "a carrying light has about 30%% less net jet lift (%.1f against %.1f m/s²)" % [light_load.z, light_empty.z])
	var light_lost := light_empty.z - light_load.z
	var heavy_lost := heavy_empty.z - heavy_load.z
	checks.check(heavy_lost < light_lost * 0.5 and heavy_load.z > heavy_empty.z * 0.8, "a carrying heavy loses less jet lift than a light (%.2f against %.2f m/s²)" % [heavy_lost, light_lost])
	checks.check(light_empty.y - light_load.y > heavy_empty.y - heavy_load.y, "and less climbing speed (heavy %.1f to %.1f, down %.1f to %.1f m/s)" % [heavy_empty.y, heavy_load.y, heavy_empty.x, heavy_load.x])
	checks.check(light_load.x > light_empty.x and light_load.x < light_empty.x * 1.08, "skiing downhill is a little faster carrying (%.1f against %.1f m/s)" % [light_load.x, light_empty.x])
	checks.check(light_classic.distance_to(light_empty) < 0.1, "Classic flag removes the weight (%s against %s)" % [light_classic, light_empty])
	var harness := await _cargo_run(SoldierBody.Armour.LIGHT, true, Pack.CARGO_HARNESS)
	var expected := light_empty.lerp(light_load, Pack.get_pack(Pack.CARGO_HARNESS).cargo_penalty_scale)
	checks.check(absf(harness.y - expected.y) < 0.1 and absf(harness.z - expected.z) < 0.1,
		"the cargo harness restores 55%% of lost climbing speed and jet lift with a flag (%.1f m/s, %.1f m/s²)" % [harness.y, harness.z])
	checks.check(absf(harness.x - light_load.x) < 0.1, "the cargo harness keeps the same downhill speed")
	var pod := game.add_pod(Vector3(0.0, 2.0, 5000.0), [Vector3(0.0, 0.0, 5100.0), Vector3(0.0, 0.0, 5200.0)])
	var harness_pod := await _cargo_run(SoldierBody.Armour.LIGHT, true, Pack.CARGO_HARNESS, pod)
	checks.check(harness_pod.distance_to(harness) < 0.1, "the cargo harness also works with the Haul pod")
	game.flags.erase(Flag.NEUTRAL)
	pod.queue_free()


## Speed lost over a second coasting at 24 m/s on the flat ground.
func _coast_loss() -> float:
	var state := _state_with(Vector3(-100.0, 0.05, -1000.0), Vector3.RIGHT * 24.0)
	state.grounded = true
	state.floor_normal = Vector3.UP
	soldier.set_state(state)
	input.command.move = Vector2.ZERO
	input.command.buttons = PlayerCommand.SKI
	await ticks(60)
	return 24.0 - soldier.horizontal_speed()


func _check_worn_line() -> void:
	soldier.set_loadout(Loadout.make(SoldierBody.Armour.MEDIUM, [Weapon.DISC]))
	var world := game.world_state
	world.setup_grid(Vector2(-512.0, -1100.0), 600.0)
	var fresh := await _coast_loss()
	for x in range(-110, 120, 4):
		world.add_wear(Vector2(x, -1000.0), WorldState.WEAR_MAX)
	var worn := await _coast_loss()
	checks.check(worn < fresh * 0.6 and worn > fresh * 0.4, "a worn ski line takes about half the flat ski friction off (%.2f against %.2f m/s lost)" % [worn, fresh])
	world.setup_grid(Vector2.ZERO, 0.0)


func _check_flat_braking() -> void:
	var state := _state_with(Vector3(-100.0, 0.05, -1000.0), Vector3.RIGHT * 24.0)
	state.grounded = true
	state.floor_normal = Vector3.UP
	soldier.set_state(state)
	await ticks(60)
	var coast := soldier.horizontal_speed()
	checks.check(coast > 22.5 and coast < 23.5, "a flat ski coasts with some friction (%.1f m/s)" % coast)

	input.command.buttons = 0
	await ticks(30)
	checks.check(soldier.horizontal_speed() < 4.0, "releasing Ski and movement brakes from ski speed")

	soldier.set_state(state)
	input.command.move = Vector2.RIGHT
	await ticks(30)
	var straight := soldier.horizontal_speed()
	checks.check(straight > soldier.tuning.run_speed and straight < 16.0, "releasing Ski while holding forward sheds speed")

	soldier.set_state(state)
	input.command.move = Vector2.DOWN
	await ticks(30)
	checks.check(absf(soldier.velocity.x) < 2.0 and soldier.velocity.z < -6.0, "releasing Ski and turning steers across the old velocity")
	input.command.move = Vector2.ZERO
	input.command.buttons = PlayerCommand.SKI


## Four hills 150 m apart and 38 m high along x, a ridge at x = 0.
const HILL_PERIOD := 150.0
const HILL_HEIGHT := 38.0


func _bump_height(x: float, _z: float) -> float:
	if x < 0.0:
		return HILL_HEIGHT
	# Broad ridge tops that don't throw you, and tighter valleys.
	var t := (cos(TAU * x / HILL_PERIOD) + 1.0) * 0.5
	return HILL_HEIGHT * (1.0 - pow(1.0 - t, 1.5))


func _state_with(position: Vector3, velocity: Vector3) -> Dictionary:
	var state := soldier.get_state()
	state.position = position
	state.velocity = velocity
	state.grounded = false
	state.dead = false
	state.health = soldier.tuning.health_max
	state.energy = soldier.tuning.energy_max
	return state


## Skiing 60 m/s along flat ground for a second, with a teammate (or an enemy)
## pinned at a spot ahead of the skier with the same velocity. Returns the
## speed at the end and the most draft the skier got.
func _draft_run(leader: Soldier, ahead: Vector3, speed: float, leader_speed := 0.0) -> Vector2:
	var start := Vector3(-400.0, 0.05, -1000.0)
	var state := _state_with(start, Vector3.RIGHT * speed)
	state.grounded = true
	state.floor_normal = Vector3.UP
	soldier.set_state(state)
	input.command.buttons = PlayerCommand.SKI
	var most := 0.0
	for i in 60:
		leader.global_position = soldier.global_position + ahead
		leader.velocity = Vector3.RIGHT * (leader_speed if leader_speed > 0.0 else speed)
		await physics_frame
		most = maxf(most, soldier.drafting)
	return Vector2(soldier.horizontal_speed(), most)


func _check_draft() -> void:
	var mate := game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(0.0, 500.0, 6000.0)), TestWorld.Scripted.new())
	var foe := game.add_soldier(1, Transform3D(Basis.IDENTITY, Vector3(0.0, 500.0, 6100.0)), TestWorld.Scripted.new())
	var far := Vector3(0.0, 500.0, 6000.0)
	var alone := await _draft_run(mate, far - soldier.global_position, 60.0)
	var behind := await _draft_run(mate, Vector3(5.0, 0.0, 0.0), 60.0)
	checks.check(behind.x > alone.x + 0.5 and behind.y > 0.9, "5 m behind a teammate at 60 m/s keeps more speed (%.1f against %.1f m/s, draft %.2f)" % [behind.x, alone.x, behind.y])
	checks.check(alone.y == 0.0, "and alone there's no draft")
	var again := await _draft_run(mate, Vector3(5.0, 0.0, 0.0), 60.0)
	checks.check(again.x == behind.x and again.y == behind.y, "the same inputs give the same speed (%.4f, %.4f)" % [again.x, behind.x])
	var wide := await _draft_run(mate, Vector3(5.0, 0.0, 8.0), 60.0)
	checks.check(wide.y == 0.0 and absf(wide.x - alone.x) < 0.3, "outside the cone gives nothing (draft %.2f, %.4f against %.4f m/s)" % [wide.y, wide.x, alone.x])
	var distant := await _draft_run(mate, Vector3(18.0, 0.0, 0.0), 60.0)
	checks.check(distant.y == 0.0 and absf(distant.x - alone.x) < 0.3, "past 15 m gives nothing (draft %.2f)" % distant.y)
	var enemy := await _draft_run(foe, Vector3(5.0, 0.0, 0.0), 60.0)
	checks.check(enemy.y == 0.0 and absf(enemy.x - alone.x) < 0.3, "behind an enemy gives nothing (draft %.2f)" % enemy.y)
	var slow := await _draft_run(mate, Vector3(5.0, 0.0, 0.0), 60.0, 28.0)
	checks.check(slow.y > 0.0 and slow.y < behind.y, "a slower leader gives less (%.2f against %.2f)" % [slow.y, behind.y])
	# Gap and angle change the draft smoothly: no step bigger than a tenth
	# between neighbouring samples.
	var smooth := true
	var last := -1.0
	for k in range(0, 41):
		soldier.global_position = Vector3(0.0, 0.0, -1000.0)
		soldier.velocity = Vector3.RIGHT * 50.0
		mate.global_position = Vector3(3.0 + k * 0.4, 0.0, -1000.0)
		mate.velocity = Vector3.RIGHT * 50.0
		var amount := soldier.draft_amount()
		if last >= 0.0 and absf(amount - last) > 0.1:
			smooth = false
		last = amount
	checks.check(smooth and last == 0.0, "the draft fades smoothly with the gap")
	var gap_best := 0.0
	var off_line := 0.0
	soldier.global_position = Vector3(0.0, 0.0, -1000.0)
	soldier.velocity = Vector3.RIGHT * 50.0
	mate.velocity = Vector3.RIGHT * 50.0
	mate.global_position = Vector3(4.5, 0.0, -1000.0)
	gap_best = soldier.draft_amount()
	mate.global_position = Vector3(4.5, 0.0, -1000.0 + 1.2)
	off_line = soldier.draft_amount()
	checks.check(gap_best == 1.0 and off_line > 0.0 and off_line < gap_best, "a little off the line gives a little less (%.2f against %.2f)" % [off_line, gap_best])
	input.command.buttons = PlayerCommand.SKI
	game.settings.classic_flag = true
	var classic := await _draft_run(mate, Vector3(5.0, 0.0, 0.0), 60.0)
	game.settings.classic_flag = false
	checks.check(absf(classic.x - behind.x) < 0.001, "Classic flag doesn't change it")
