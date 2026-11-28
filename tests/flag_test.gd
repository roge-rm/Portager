extends SceneTree

## Checks the capture the flag rules: taking the enemy flag, not your own,
## dropping it on death with the carrier's velocity, returning a dropped flag
## by touch and by timeout, capturing only while your flag is home, the
## capture limit, time up with a win and a draw, and flags round-tripping
## through get_state() and set_state() including one mid-tumble.
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . -s tests/flag_test.gd

var checks := TestWorld.Checks.new()
var game: Match
var input_a := TestWorld.Scripted.new()
var input_b := TestWorld.Scripted.new()
## Team 0's soldier and team 1's soldier.
var a: Soldier
var b: Soldier
var events: Array[String] = []

const STAND_0 := Vector3(-100.0, 0.0, 0.0)
const STAND_1 := Vector3(100.0, 0.0, 0.0)


func _initialize() -> void:
	TestWorld.flat_ground(root)
	game = Match.new(5)
	game.spawns[0] = [Transform3D(Basis.IDENTITY, STAND_0 + Vector3(10.0, 0.5, 20.0))]
	game.spawns[1] = [Transform3D(Basis.IDENTITY, STAND_1 + Vector3(-10.0, 0.5, 20.0))]
	game.add_flag(0, STAND_0, STAND_0 + Vector3.UP * 2.0)
	game.add_flag(1, STAND_1, STAND_1 + Vector3.UP * 2.0)
	root.add_child(game)
	a = game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.2, 40.0)), input_a)
	b = game.add_soldier(1, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.2, -40.0)), input_b)
	game.flag_taken.connect(func(team: int, id: int) -> void: events.append("taken %d %d" % [team, id]))
	game.flag_dropped.connect(func(team: int, id: int) -> void: events.append("dropped %d %d" % [team, id]))
	game.flag_returned.connect(func(team: int, id: int) -> void: events.append("returned %d %d" % [team, id]))
	game.flag_captured.connect(func(team: int, id: int) -> void: events.append("captured %d %d" % [team, id]))
	game.match_over.connect(func(team: int) -> void: events.append("over %d" % team))
	_run.call_deferred()


func ticks(n: int) -> void:
	for i in n:
		await physics_frame


## Puts a soldier standing still at a point, alive.
func place(who: Soldier, at: Vector3, velocity := Vector3.ZERO) -> void:
	var state := who.get_state()
	state.position = at
	state.velocity = velocity
	state.grounded = velocity == Vector3.ZERO
	state.floor_normal = Vector3.UP
	state.health = who.tuning.health_max
	state.dead = false
	state.energy = who.tuning.energy_max
	who.set_state(state)


## Everything back to the start, with both soldiers far from the flags.
func reset() -> void:
	for flag in game.flags.values():
		flag.send_home()
	game.scores.assign([0, 0])
	game.over = false
	game.winner = -1
	game.settings = MatchSettings.new()
	game.start_clock()
	place(a, Vector3(0.0, 0.2, 40.0))
	place(b, Vector3(0.0, 0.2, -40.0))
	events.clear()


func _run() -> void:
	await ticks(20)
	var flag0 := game.flags[0]
	var flag1 := game.flags[1]
	var home1 := flag1.home

	# Pick up the enemy flag.
	place(a, STAND_1 + Vector3(0.0, 0.0, 1.0))
	await ticks(3)
	checks.check(flag1.mode == Flag.Mode.CARRIED and flag1.carrier_id == a.entity_id, "touching the enemy flag picks it up")
	checks.check(events.has("taken 1 %d" % a.entity_id), "taking it sends flag_taken with the flag's team and the carrier")
	place(a, STAND_1 + Vector3(-30.0, 0.0, 0.0))
	await ticks(3)
	checks.check(flag1.global_position.distance_to(a.global_position + Vector3.UP * 1.7) < 1.0, "the flag follows its carrier")

	# A high-speed pass can brush the edge of a stand.
	reset()
	place(a, STAND_1 + Vector3(0.0, 0.0, 2.4))
	var brush := a.distance_to_body(flag1.home)
	await ticks(3)
	checks.check(brush > game.settings.flag_touch_range and flag1.carrier_id == a.entity_id,
		"the home flag can be grabbed on a wider pass than a dropped flag")

	# Your own flag at home can't be taken.
	reset()
	place(a, STAND_0 + Vector3(0.0, 0.0, 1.0))
	await ticks(5)
	checks.check(flag0.mode == Flag.Mode.HOME and events.is_empty(), "your own flag at home isn't picked up")

	# Dropped on death with the carrier's velocity.
	reset()
	place(a, Vector3(0.0, 30.0, 0.0), Vector3(20.0, 5.0, -10.0))
	flag1.global_position = a.global_position
	game._take_flag(flag1, a)
	await ticks(2)
	var speed_before := a.velocity
	game.damage(a, 1000.0, b.entity_id, Weapon.DISC, b.global_position)
	var drop_velocity := flag1.linear_velocity
	checks.check(flag1.mode == Flag.Mode.DROPPED and flag1.carrier_id == 0, "a carrier dying drops the flag")
	checks.check(events.has("dropped 1 %d" % a.entity_id), "dropping sends flag_dropped with the carrier")
	checks.check(drop_velocity.distance_to(speed_before) < 3.0, "it keeps the carrier's velocity (%s from %s)" % [drop_velocity, speed_before])
	var start_x := flag1.global_position.x
	await ticks(60)
	checks.check(flag1.global_position.x > start_x + 8.0, "it carries on moving the same way")
	await ticks(240)
	checks.check(flag1.sleeping or flag1.linear_velocity.length() < 0.5, "it tumbles to rest")
	checks.check(flag1.global_position.y < 3.0 and flag1.global_position.y > -0.5, "and lies on the ground (y %.2f)" % flag1.global_position.y)

	# Your team touching it returns it.
	var lying := flag1.global_position
	place(b, lying + Vector3(0.0, 0.0, 1.0))
	await ticks(3)
	checks.check(flag1.mode == Flag.Mode.HOME and flag1.global_position.distance_to(home1) < 0.1, "touching your dropped flag returns it to its stand")
	checks.check(events.has("returned 1 %d" % b.entity_id), "returning sends flag_returned with the soldier")

	# Back by itself after the timeout, never sooner.
	reset()
	game.respawn(a)
	place(a, Vector3(0.0, 0.2, 40.0))
	flag1.global_position = Vector3(0.0, 5.0, 0.0)
	game._take_flag(flag1, a)
	game.damage(a, 1000.0, b.entity_id, Weapon.DISC, b.global_position)
	await ticks(29 * 60)
	checks.check(flag1.mode == Flag.Mode.DROPPED, "a dropped flag is still there after 29 s")
	await ticks(2 * 60)
	checks.check(flag1.mode == Flag.Mode.HOME and events.has("returned 1 0"), "and goes home by itself after 30 s")

	# Capture only while your flag is home.
	reset()
	game._take_flag(flag1, a)
	place(a, STAND_0 + Vector3(0.0, 0.0, 1.0))
	flag0.global_position = Vector3(0.0, 3.0, 0.0)
	game._take_flag(flag0, b)
	await ticks(5)
	checks.check(game.scores[0] == 0 and flag1.mode == Flag.Mode.CARRIED, "no capture while your own flag is taken")
	game._drop_flag(flag0, b)
	await ticks(1)
	game.damage(b, 1000.0, a.entity_id, Weapon.DISC, a.global_position)
	flag0.send_home()
	await ticks(5)
	checks.check(game.scores[0] == 1 and flag1.mode == Flag.Mode.HOME, "touching your stand with your flag home scores and sends their flag home")
	checks.check(events.has("captured 0 %d" % a.entity_id), "a capture sends flag_captured with the team and carrier")

	# The capture limit ends the match.
	reset()
	game.settings.capture_limit = 2
	game.scores[0] = 1
	game._take_flag(flag1, a)
	place(a, STAND_0 + Vector3(0.0, 0.0, 1.0))
	await ticks(5)
	checks.check(game.over and game.winner == 0 and events.has("over 0"), "reaching the capture limit ends the match for that team")
	place(b, STAND_0 + Vector3(0.0, 0.0, -1.0))
	await ticks(5)
	checks.check(flag0.mode == Flag.Mode.HOME, "flags stop once it's over")

	# Time up: most captures wins, a tie is a draw.
	reset()
	game.settings.time_limit = 2.0
	game.start_clock()
	game.scores[1] = 1
	await ticks(130)
	checks.check(game.over and game.winner == 1 and events.has("over 1"), "time up with the most captures wins")
	reset()
	game.settings.time_limit = 2.0
	game.start_clock()
	game.scores.assign([2, 2])
	await ticks(130)
	checks.check(game.over and game.winner == -1 and events.has("over -1"), "time up with a tie is a draw")

	# State round trips, home, carried, and a dropped flag mid tumble.
	reset()
	place(a, Vector3(0.0, 30.0, 0.0), Vector3(15.0, 8.0, 3.0))
	game._take_flag(flag1, a)
	await ticks(10)
	game.damage(a, 1000.0, b.entity_id, Weapon.DISC, b.global_position)
	game.scores.assign([3, 1])
	game.time_left = 777.5
	await ticks(25)
	checks.check(flag1.mode == Flag.Mode.DROPPED and not flag1.sleeping, "the flag is mid tumble to save")
	var saved := game.get_state()
	await ticks(20)
	var later := game.get_state()
	game.set_state(saved)
	var back := game.get_state()
	checks.check(_same(saved.flags, back.flags) and back.scores[0] == 3 and back.scores[1] == 1 and is_equal_approx(back.time_left, saved.time_left), "set_state puts the flags, score and clock back as saved")
	await ticks(20)
	var again := game.get_state()
	checks.check(again.flags[1].position.distance_to(later.flags[1].position) < 0.5 and again.flags[1].mode == later.flags[1].mode, "a restored flag carries on as it did (%.3f m apart)" % again.flags[1].position.distance_to(later.flags[1].position))
	reset()
	game._take_flag(flag0, b)
	var carried := game.get_state()
	game._return_flag(flag0, 0)
	game.set_state(carried)
	checks.check(flag0.mode == Flag.Mode.CARRIED and flag0.carrier_id == b.entity_id, "a carried flag restores with its carrier")
	await _cargo_load()
	await _respawn_waves()
	await _passes()
	checks.finish(self)


func _cargo_load() -> void:
	reset()
	checks.check(a.cargo_load() == 0.0, "no cargo load without the flag")
	game._take_flag(game.flags[1], a)
	var medium := a.cargo_load()
	checks.check(medium > 0.0 and Flag.CARGO_MASS > 0.0, "carrying the flag loads the carrier")
	a.set_loadout(Loadout.make(SoldierBody.Armour.LIGHT, [Weapon.DISC]))
	var light := a.cargo_load()
	a.set_loadout(Loadout.make(SoldierBody.Armour.HEAVY, [Weapon.DISC]))
	var heavy := a.cargo_load()
	checks.check(light > medium and medium > heavy and heavy > 0.0, "the load is lightest on heavy armour (%.2f, %.2f, %.2f)" % [light, medium, heavy])
	game.settings.classic_flag = true
	checks.check(a.cargo_load() == 0.0, "Classic flag has no cargo load")
	game.settings.classic_flag = false
	a.set_loadout(Loadout.standard())
	reset()


func _respawn_waves() -> void:
	reset()
	var death_tick := game.tick
	checks.check(is_equal_approx(game.respawn_delay(), Match.RESPAWN_DELAY), "ordinary respawn keeps the four-second wait")
	game.settings.respawn_wave_ticks = MatchSettings.CTF_RESPAWN_WAVE_TICKS
	var near := Transform3D(Basis.IDENTITY, b.at())
	var clear := Transform3D(Basis.IDENTITY, b.at() + Vector3.RIGHT * 60.0)
	checks.check(game._pick_ctf_spawn([near, clear], 0, a.team) == clear, "reinforcements take the clear flank when one spawn is under pressure")
	# Kill at different times with both minimum waits ending before the same wave.
	game.tick = death_tick - posmod(death_tick, MatchSettings.CTF_RESPAWN_WAVE_TICKS) + 1
	var returned: Array[int] = []
	var watch := func(_id: int) -> void: returned.append(game.tick)
	game.respawned.connect(watch)
	a.die()
	await ticks(60)
	b.die()
	await ticks(MatchSettings.CTF_RESPAWN_WAVE_TICKS)
	game.respawned.disconnect(watch)
	checks.check(returned.size() == 2 and returned[0] == returned[1], "CTF deaths at different times respawn on the same wave")


## Presses Pass for one tick with a look.
func press_pass(input: TestWorld.Scripted, yaw: float, pitch: float) -> void:
	input.command.yaw = yaw
	input.command.pitch = pitch
	input.command.buttons = PlayerCommand.PASS
	await ticks(1)
	input.command.buttons = 0


func stat(who: Soldier, which: MatchResults.Stat) -> int:
	return game.results.counts.get(who.entity_id, MatchResults.empty_row())[which]


## Throwing, catching, swapping and assists, with a teammate c for a.
func _passes() -> void:
	var input_c := TestWorld.Scripted.new()
	var c := game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(60.0, 0.2, 60.0)), input_c)
	var flag1 := game.flags[1]
	var passes: Array[String] = []
	game.flag_passed.connect(func(team: int, from: int, to: int) -> void: passes.append("%d %d %d" % [team, from, to]))
	var origin := Vector3(0.0, 0.2, 0.0)

	# A pass aimed level from standing lands 25 to 40 m away, uncaught.
	reset()
	place(c, Vector3(60.0, 0.2, 60.0))
	place(a, origin)
	input_a.command = PlayerCommand.new()
	await ticks(5)
	game._take_flag(flag1, a)
	await press_pass(input_a, 0.0, 0.0)
	checks.check(flag1.mode == Flag.Mode.DROPPED and flag1.in_flight() and flag1.passer_id == a.entity_id and passes == ["1 %d 0" % a.entity_id],
		"Pass throws the carried flag")
	await ticks(4)
	checks.check(flag1.mode == Flag.Mode.DROPPED and flag1.carrier_id == 0, "the thrower can't catch it again at once")
	await ticks(int(Flag.CATCH_WINDOW * 60.0) + 30)
	var thrown := Vector2(flag1.global_position.x, flag1.global_position.z).distance_to(Vector2(origin.x, origin.z))
	checks.check(thrown >= 25.0 and thrown <= 40.0 and flag1.global_position.y < 1.5, "a level pass lands %.1f m away (y %.2f)" % [thrown, flag1.global_position.y])
	checks.check(not flag1.in_flight() and events.has("dropped 1 %d" % a.entity_id), "an uncaught pass becomes a dropped flag")
	await ticks(int((flag1.return_in + 0.2) * 60.0))
	checks.check(flag1.mode == Flag.Mode.HOME and events.has("returned 1 0"), "and goes home by itself like any dropped flag")

	# Aimed at a teammate 30 m ahead, it's caught.
	reset()
	passes.clear()
	place(a, origin)
	place(c, origin + Vector3(8.0, 0.0, -28.0))
	game._take_flag(flag1, a)
	var aim := Flag.pass_aim(a.global_position, c.global_position, a.velocity)
	await press_pass(input_a, aim.x, aim.y)
	for i in 240:
		if flag1.mode != Flag.Mode.DROPPED:
			break
		await ticks(1)
	checks.check(flag1.mode == Flag.Mode.CARRIED and flag1.carrier_id == c.entity_id, "a teammate catches a pass aimed at them")
	checks.check(stat(a, MatchResults.Stat.PASSES) == 1 and stat(c, MatchResults.Stat.GRABS) == 0 and passes.has("1 %d %d" % [a.entity_id, c.entity_id]),
		"a caught pass counts as a pass for the thrower, not a grab")

	# Thrown towards the flag's own team, their touch sends it home.
	reset()
	place(a, origin)
	place(b, origin + Vector3(0.0, 0.0, -28.0))
	place(c, Vector3(60.0, 0.2, 60.0))
	game._take_flag(flag1, a)
	aim = Flag.pass_aim(a.global_position, b.global_position, a.velocity)
	await press_pass(input_a, aim.x, aim.y)
	for i in 240:
		if flag1.mode != Flag.Mode.DROPPED:
			break
		await ticks(1)
	checks.check(flag1.mode == Flag.Mode.HOME and events.has("returned 1 %d" % b.entity_id), "the flag's own team touching a pass returns it")

	# Its own team catches a thrown flag of theirs back the same way: b
	# passes our flag towards a.
	reset()
	var flag0 := game.flags[0]
	place(b, origin)
	place(a, origin + Vector3(0.0, 0.0, -28.0))
	game._take_flag(flag0, b)
	aim = Flag.pass_aim(b.global_position, a.global_position, b.velocity)
	await press_pass(input_b, aim.x, aim.y)
	for i in 240:
		if flag0.mode != Flag.Mode.DROPPED:
			break
		await ticks(1)
	checks.check(flag0.mode == Flag.Mode.HOME and events.has("returned 0 %d" % a.entity_id), "an enemy touching their own flag in flight knocks it home")

	# After the catch window, the thrower's team takes it as a normal grab.
	reset()
	place(a, origin)
	place(c, Vector3(60.0, 0.2, 60.0))
	game._take_flag(flag1, a)
	await press_pass(input_a, 0.0, 0.0)
	await ticks(int(Flag.CATCH_WINDOW * 60.0) + 10)
	var grabs := stat(c, MatchResults.Stat.GRABS)
	place(c, flag1.global_position + Vector3(0.0, 0.2, 0.0))
	await ticks(3)
	checks.check(flag1.mode == Flag.Mode.CARRIED and flag1.carrier_id == c.entity_id and stat(c, MatchResults.Stat.GRABS) == grabs + 1,
		"a landed pass is picked up as a grab")

	# Swap at a touch: a teammate just in front gets it straight away, and a
	# capture soon after credits the passer with an assist.
	reset()
	passes.clear()
	place(a, STAND_0 + Vector3(0.0, 0.2, 8.0))
	place(c, STAND_0 + Vector3(0.5, 0.2, 6.5))
	game._take_flag(flag1, a)
	var before := stat(a, MatchResults.Stat.PASSES)
	var assists := stat(a, MatchResults.Stat.ASSISTS)
	await press_pass(input_a, 0.0, 0.0)
	checks.check(flag1.mode == Flag.Mode.CARRIED and flag1.carrier_id == c.entity_id and stat(a, MatchResults.Stat.PASSES) == before + 1
		and passes == ["1 %d %d" % [a.entity_id, c.entity_id]], "Pass next to a teammate in front hands it straight over")
	place(c, STAND_0 + Vector3(0.0, 0.2, 0.5))
	await ticks(3)
	checks.check(game.scores[0] == 1 and stat(a, MatchResults.Stat.ASSISTS) == assists + 1, "a capture after a pass credits the passer with an assist")
	var saved := game.get_state()
	checks.check(saved.flags[1].has("passer") and saved.entities[a.entity_id].has("pass_held"), "pass state is in the snapshot")
	place(c, Vector3(60.0, 0.2, 60.0))
	reset()


func _same(x: Dictionary, y: Dictionary) -> bool:
	for team in x:
		for key in x[team]:
			var p = x[team][key]
			var q = y[team][key]
			if p is Vector3 or p is Quaternion:
				if not p.is_equal_approx(q):
					return false
			elif p is float:
				if not is_equal_approx(p, q):
					return false
			elif p != q:
				return false
	return true
