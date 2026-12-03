extends SceneTree

## Checks the start countdown and overtime: the countdown holds movement, jet
## and fire for exactly its ticks and then lets go, a drill has none, a level
## CTF match goes to overtime and ends on the next capture, a level Haul match
## ends on the next haul, overtime with no score is a draw, Capture and hold
## ends at time with no overtime, the match state round-trips during the
## countdown and during overtime, and a setup saved before the 12 minute, 3
## capture default moves to it once.
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . -s tests/match_flow_test.gd

const STEP := 1.0 / 60.0
const STAND_0 := Vector3(-100.0, 0.0, 0.0)
const STAND_1 := Vector3(100.0, 0.0, 0.0)

var checks := TestWorld.Checks.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _countdown()
	await _drill()
	await _ctf_overtime()
	await _haul_overtime()
	await _overtime_draw()
	await _hold_at_time()
	_saved_setup()
	checks.finish(self)


## A CTF match in its own world with a soldier on each team. The match only
## steps when step() is called.
func _ctf_match(input_a: CommandSource, input_b: CommandSource) -> Match:
	var view := SubViewport.new()
	view.own_world_3d = true
	root.add_child(view)
	TestWorld.flat_ground(view)
	var game := Match.new(9)
	game.running = false
	game.spawns[0] = [Transform3D(Basis.IDENTITY, STAND_0 + Vector3(10.0, 0.5, 20.0))]
	game.spawns[1] = [Transform3D(Basis.IDENTITY, STAND_1 + Vector3(-10.0, 0.5, 20.0))]
	game.add_flag(0, STAND_0, STAND_0 + Vector3.UP * 2.0)
	game.add_flag(1, STAND_1, STAND_1 + Vector3.UP * 2.0)
	view.add_child(game)
	game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.2, 40.0)), input_a)
	game.add_soldier(1, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.2, -40.0)), input_b)
	return game


func step(game: Match, n := 1) -> void:
	for i in n:
		await physics_frame
		game.step(STEP)


## Puts a soldier standing still at a point.
func place(who: Soldier, at: Vector3) -> void:
	var state := who.get_state()
	state.position = at
	state.velocity = Vector3.ZERO
	state.grounded = true
	state.floor_normal = Vector3.UP
	who.set_state(state)


func _soldier(game: Match, team: int) -> Soldier:
	for who: Soldier in game.entities.values():
		if who.team == team:
			return who
	return null


## The state minus the parts a fresh match can't carry: the scripted
## sources, and whether a new flag's body has gone to sleep yet.
func _same_state(a: Dictionary, b: Dictionary) -> bool:
	var left := a.duplicate(true)
	var right := b.duplicate(true)
	for state: Dictionary in [left, right]:
		state.erase("sources")
		for team: int in state.flags:
			state.flags[team].erase("sleeping")
	return left == right


## A fresh match in its own world takes the state whole, then both step the
## same.
func _round_trip(game: Match, what: String) -> void:
	var view := SubViewport.new()
	view.own_world_3d = true
	root.add_child(view)
	TestWorld.flat_ground(view)
	var copy := Match.new(1)
	copy.running = false
	view.add_child(copy)
	var state := game.get_state()
	copy.set_state(state)
	checks.check(_same_state(copy.get_state(), state), "a fresh match takes the state whole %s" % what)
	checks.check(copy.countdown_end == game.countdown_end and copy.overtime == game.overtime and is_equal_approx(copy.time_left, game.time_left),
		"the countdown, overtime and clock come across %s" % what)
	for id: int in game.sources:
		var scripted := TestWorld.Scripted.new()
		scripted.command = game.sources[id].make_command(STEP)
		copy.sources[id] = scripted
	for i in 10:
		await physics_frame
		game.step(STEP)
		copy.step(STEP)
	var same := copy.tick == game.tick and copy.counting_down() == game.counting_down() and copy.overtime == game.overtime and is_equal_approx(copy.time_left, game.time_left)
	for id: int in game.entities:
		same = same and copy.entities[id].global_position.distance_to(game.entities[id].global_position) < 1e-4
	checks.check(same, "both step the same from there %s" % what)
	view.queue_free()


func _countdown() -> void:
	var input := TestWorld.Scripted.new()
	var game := _ctf_match(input, TestWorld.Scripted.new())
	var a := _soldier(game, 0)
	await step(game, 10)
	game.start_countdown()
	checks.check(game.countdown_end == game.tick + Match.COUNTDOWN_TICKS and Match.COUNTDOWN_TICKS == 180, "the countdown is 180 ticks, 3 s")
	var start := a.global_position
	var energy := a.energy
	var clock := game.time_left
	input.command.move = Vector2(0.0, 1.0)
	input.command.buttons = PlayerCommand.FIRE | PlayerCommand.JET | PlayerCommand.JUMP
	input.command.yaw = 0.7
	var held := true
	var ticks := 0
	while game.counting_down():
		await step(game)
		ticks += 1
		held = held and Vector2(a.global_position.x - start.x, a.global_position.z - start.z).length() < 1e-4 \
				and a.global_position.y <= start.y + 1e-4 and a.shots == 0 and game.projectiles.is_empty() and a.energy >= energy
		if ticks == 90:
			await _round_trip(game, "during the countdown")
			# The round trip stepped this match ten ticks too.
			ticks += 10
	checks.check(ticks == Match.COUNTDOWN_TICKS, "it holds for exactly its ticks (%d)" % ticks)
	checks.check(held, "nobody moves, jumps, jets or fires during it")
	checks.check(is_equal_approx(a.yaw, 0.7), "you can still look round")
	checks.check(is_equal_approx(game.time_left, clock), "the clock waits for it")
	await step(game)
	checks.check(a.velocity.length() > 0.1, "the tick after it, you move (%.2f m/s)" % a.velocity.length())
	checks.check(a.shots == 1 or not game.projectiles.is_empty(), "and fire")
	checks.check(game.time_left < clock, "and the clock runs")

	# A loadout chosen in the countdown is worn at once.
	var other := _ctf_match(TestWorld.Scripted.new(), TestWorld.Scripted.new())
	var b := _soldier(other, 0)
	other.start_countdown()
	var heavy := b.loadout.duplicate()
	heavy.armour = Loadout.Armour.HEAVY if b.loadout.armour != Loadout.Armour.HEAVY else Loadout.Armour.LIGHT
	(other.sources[b.entity_id] as TestWorld.Scripted).command.loadout = heavy.to_dict()
	await step(other, 2)
	checks.check(b.loadout.armour == heavy.armour, "a new loadout is worn at once in the countdown")


func _drill() -> void:
	TrainingDrill.selected = TrainingDrill.Kind.AIR
	change_scene_to_file("res://scenes/training_drill.tscn")
	await scene_changed
	for i in 5:
		await physics_frame
	var drill := current_scene as TrainingDrill
	checks.check(drill != null and drill.game.countdown_end == 0 and not drill.game.counting_down(), "a drill has no countdown")
	unload_current_scene()
	await process_frame


func _ctf_overtime() -> void:
	var game := _ctf_match(TestWorld.Scripted.new(), TestWorld.Scripted.new())
	var a := _soldier(game, 0)
	var over: Array[int] = []
	var started := [0]
	game.match_over.connect(func(team: int) -> void: over.append(team))
	game.overtime_started.connect(func() -> void: started[0] += 1)
	game.settings.overtime = true
	game.scores.assign([1, 1])
	game.time_left = 0.05
	await step(game, 5)
	checks.check(game.overtime and not game.over and over.is_empty() and started[0] == 1, "time out level in CTF starts overtime")
	checks.check(is_equal_approx(game.time_left, Match.OVERTIME_SECONDS - 3.0 * STEP) or absf(game.time_left - Match.OVERTIME_SECONDS) < 0.1, "overtime runs 3 minutes (%.2f left)" % game.time_left)
	await _round_trip(game, "during overtime")
	place(a, STAND_1 + Vector3(0.0, 0.0, 1.0))
	await step(game, 3)
	checks.check(game.flags[1].carrier_id == a.entity_id and not game.over, "a flag taken in overtime doesn't end it")
	place(a, STAND_0 + Vector3(0.0, 0.0, 1.0))
	await step(game, 3)
	checks.check(game.over and game.winner == 0 and over == [0] and game.scores[0] == 2, "the next capture wins it, below the capture limit")

	# With overtime off a level score is a draw at time.
	var plain := _ctf_match(TestWorld.Scripted.new(), TestWorld.Scripted.new())
	plain.settings.overtime = false
	plain.time_left = 0.05
	await step(plain, 5)
	checks.check(plain.over and plain.winner == -1 and not plain.overtime, "with overtime off a level match is a draw at time")
	# A lead at time wins straight away.
	var lead := _ctf_match(TestWorld.Scripted.new(), TestWorld.Scripted.new())
	lead.settings.overtime = true
	lead.scores.assign([0, 2])
	lead.time_left = 0.05
	await step(lead, 5)
	checks.check(lead.over and lead.winner == 1 and not lead.overtime, "a lead at time wins with no overtime")


func _haul_overtime() -> void:
	var view := SubViewport.new()
	view.own_world_3d = true
	root.add_child(view)
	TestWorld.flat_ground(view)
	var game := Match.new(4)
	game.running = false
	game.spawns[0] = [Transform3D(Basis.IDENTITY, STAND_0 + Vector3(10.0, 0.5, 20.0))]
	game.spawns[1] = [Transform3D(Basis.IDENTITY, STAND_1 + Vector3(-10.0, 0.5, 20.0))]
	game.stands[0] = STAND_0
	game.stands[1] = STAND_1
	var pod := game.add_pod(Vector3(0.0, Flag.POD_LENGTH * 0.5 + 0.1, 0.0), [STAND_0, STAND_1])
	view.add_child(game)
	var b := game.add_soldier(1, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.2, -40.0)), TestWorld.Scripted.new())
	game.settings.overtime = true
	game.time_left = 0.05
	await step(game, 5)
	checks.check(game.overtime and not game.over, "time out level in Haul starts overtime")
	place(b, Vector3(0.0, 0.2, 1.0))
	await step(game, 3)
	checks.check(pod.carrier_id == b.entity_id, "the pod is taken in overtime")
	place(b, game.drops[0] + Vector3(0.0, 0.0, 1.0))
	await step(game, 3)
	checks.check(game.over and game.winner == 1 and game.scores[1] == 1, "the next haul wins it")


func _overtime_draw() -> void:
	var game := _ctf_match(TestWorld.Scripted.new(), TestWorld.Scripted.new())
	var over: Array[int] = []
	game.match_over.connect(func(team: int) -> void: over.append(team))
	game.settings.overtime = true
	game.time_left = 0.05
	await step(game, 5)
	var started := game.tick
	while not game.over and game.tick - started < roundi(Match.OVERTIME_SECONDS * 60.0) + 60:
		game.step(STEP)
	var seconds := (game.tick - started) / 60.0
	checks.check(game.over and game.winner == -1 and over == [-1], "overtime with no score is a draw")
	checks.check(absf(seconds - Match.OVERTIME_SECONDS) < 0.2, "after 3 minutes of it (%.2f s)" % seconds)


func _hold_at_time() -> void:
	var view := SubViewport.new()
	view.own_world_3d = true
	root.add_child(view)
	TestWorld.flat_ground(view)
	var game := Match.new(6)
	game.running = false
	game.spawns[0] = [Transform3D(Basis.IDENTITY, STAND_0)]
	game.spawns[1] = [Transform3D(Basis.IDENTITY, STAND_1)]
	view.add_child(game)
	game.add_hold_point(Vector3(0.0, 0.0, 0.0))
	game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.2, 60.0)), TestWorld.Scripted.new())
	game.add_soldier(1, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.2, -60.0)), TestWorld.Scripted.new())
	game.settings.overtime = true
	game.time_left = 0.05
	await step(game, 5)
	checks.check(game.over and game.winner == -1 and not game.overtime, "Capture and hold ends at time level, with no overtime")


func _saved_setup() -> void:
	var fresh := MatchSetup.new()
	checks.check(fresh.time_limit == 720.0 and fresh.capture_limit == 3 and fresh.overtime, "a new setup is 12 minutes, 3 captures, overtime on")
	Settings.path = "user://match-flow-test.cfg"
	var file := ConfigFile.new()
	file.set_value("match", "map", "copper_steps")
	file.set_value("match", "time_limit", 1800.0)
	file.set_value("match", "capture_limit", 7)
	file.save(Settings.path)
	var first := MatchSetup.load_saved()
	checks.check(first.time_limit == 720.0 and first.capture_limit == 3 and first.map == "copper_steps",
		"an older saved setup gets the new time and capture limit and keeps its map")
	first.time_limit = 1800.0
	first.capture_limit = 7
	first.overtime = false
	first.save()
	var second := MatchSetup.load_saved()
	checks.check(second.time_limit == 1800.0 and second.capture_limit == 7 and not second.overtime,
		"after that the saved time, captures and overtime stick")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
