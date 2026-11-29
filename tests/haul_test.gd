extends SceneTree

## Checks Haul: the pod starts at its site, either team picks it up, bringing
## it to the other team's drop scores and it comes back after the delay,
## your own drop does nothing, a dropped pod goes back after its timer, it
## can be passed, caught and towed, the limits end the match, it round-trips
## through get_state() and set_state(), a neutral Sled pad either team can
## take, a Crawler towing the pod, and Ochre Fold's sites and the fallback
## sites on a map without them.
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . -s tests/haul_test.gd

const DROP_0 := Vector3(-100.0, 0.5, 0.0)
const DROP_1 := Vector3(100.0, 0.5, 0.0)
const SITE := Vector3(0.0, Flag.POD_LENGTH * 0.5 + 0.1, 0.0)

var checks := TestWorld.Checks.new()
var game: Match
var input_a := TestWorld.Scripted.new()
var input_b := TestWorld.Scripted.new()
var input_c := TestWorld.Scripted.new()
var driver_input := TestWorld.Scripted.new()
## Team 0's a and c, team 1's b, and team 1's sled driver.
var a: Soldier
var b: Soldier
var c: Soldier
var driver: Soldier
var pod: Flag
var events: Array[String] = []


func _initialize() -> void:
	TestWorld.flat_ground(root)
	game = Match.new(7)
	game.spawns[0] = [Transform3D(Basis.IDENTITY, DROP_0 + Vector3(10.0, 0.0, 20.0))]
	game.spawns[1] = [Transform3D(Basis.IDENTITY, DROP_1 + Vector3(-10.0, 0.0, 20.0))]
	game.stands[0] = DROP_0
	game.stands[1] = DROP_1
	pod = game.add_pod(SITE, [DROP_0, DROP_1])
	root.add_child(game)
	game.fleet.add_pad(1, Vehicle.Kind.BIKE, Vector3(0, 0, 80), 0.0)
	a = game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.2, 40.0)), input_a)
	b = game.add_soldier(1, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.2, -40.0)), input_b)
	c = game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(30.0, 0.2, 40.0)), input_c)
	driver = game.add_soldier(1, Transform3D(Basis.IDENTITY, Vector3(-30.0, 0.2, 80.0)), driver_input)
	game.flag_taken.connect(func(team: int, id: int) -> void: events.append("taken %d %d" % [team, id]))
	game.flag_dropped.connect(func(team: int, id: int) -> void: events.append("dropped %d %d" % [team, id]))
	game.flag_returned.connect(func(team: int, id: int) -> void: events.append("returned %d %d" % [team, id]))
	game.flag_captured.connect(func(team: int, id: int) -> void: events.append("captured %d %d" % [team, id]))
	game.match_over.connect(func(team: int) -> void: events.append("over %d" % team))
	_run.call_deferred()


func ticks(n: int) -> void:
	for i in n:
		await physics_frame


func place(who: Soldier, at: Vector3) -> void:
	var state := who.get_state()
	state.position = at
	state.velocity = Vector3.ZERO
	state.grounded = true
	state.floor_normal = Vector3.UP
	state.health = who.tuning.health_max
	state.dead = false
	state.energy = who.tuning.energy_max
	who.set_state(state)


func reset() -> void:
	pod.send_home()
	game.scores.assign([0, 0])
	game.over = false
	game.winner = -1
	game.settings = MatchSettings.new()
	game.start_clock()
	place(a, Vector3(0.0, 0.2, 40.0))
	place(b, Vector3(0.0, 0.2, -40.0))
	place(c, Vector3(30.0, 0.2, 40.0))
	place(driver, Vector3(-30.0, 0.2, 80.0))
	events.clear()


func _run() -> void:
	await ticks(20)
	checks.check(game.haul() and game.cargo_for(0) == pod and game.cargo_for(1) == pod, "a Haul match has one pod both teams go for")
	checks.check(pod.mode == Flag.Mode.HOME and pod.global_position.is_equal_approx(SITE), "the pod starts at its site")
	checks.check(game.score_point(0) == DROP_1 and game.score_point(1) == DROP_0, "each team scores at the other team's drop")

	# Either team picks it up.
	place(b, SITE + Vector3(0.0, -SITE.y + 0.2, 1.0))
	await ticks(5)
	checks.check(pod.mode == Flag.Mode.CARRIED and pod.carrier_id == b.entity_id and events.has("taken -1 %d" % b.entity_id), "team 1 picks up the pod")
	checks.check(b.cargo_load() > 0.0, "the pod weighs on its carrier")
	reset()
	place(a, SITE + Vector3(0.0, -SITE.y + 0.2, 1.0))
	await ticks(5)
	checks.check(pod.mode == Flag.Mode.CARRIED and pod.carrier_id == a.entity_id, "team 0 picks up the pod")

	# Your own drop does nothing.
	place(a, DROP_0 + Vector3(0.0, -0.3, 0.5))
	await ticks(10)
	checks.check(pod.mode == Flag.Mode.CARRIED and game.scores == [0, 0], "bringing it to your own drop does nothing")

	# The enemy drop scores, and the pod comes back after the delay.
	place(a, DROP_1 + Vector3(0.0, -0.3, 0.5))
	await ticks(5)
	checks.check(game.scores == [1, 0] and events.has("captured 0 %d" % a.entity_id), "bringing it to the enemy drop scores")
	checks.check(pod.mode == Flag.Mode.GONE and not pod.visible and game.carried_flag(a.entity_id) == null, "the pod is gone after a haul")
	checks.check(game.results.counts.get(a.entity_id, MatchResults.empty_row())[MatchResults.Stat.CAPTURES] == 1, "a haul counts in the Hauls column")
	place(b, SITE + Vector3(0.0, -SITE.y + 0.2, 1.0))
	await ticks(int((game.settings.pod_respawn_time - 1.0) * 60.0))
	checks.check(pod.mode == Flag.Mode.GONE, "nobody can take it while it's gone")
	await ticks(90)
	checks.check(pod.mode == Flag.Mode.CARRIED and pod.carrier_id == b.entity_id, "it comes back after %.0f s and can be taken" % game.settings.pod_respawn_time)

	# A dropped pod lies there, anyone can pick it up, and it goes back.
	reset()
	place(b, Vector3(20.0, 0.2, 0.0))
	game._take_flag(pod, b)
	game.damage(b, 1000.0, a.entity_id, 0, b.global_position)
	await ticks(60)
	var lying := pod.global_position
	checks.check(pod.mode == Flag.Mode.DROPPED and lying.distance_to(Vector3(20.0, 0.0, 0.0)) < 6.0, "a carrier's death drops the pod where it was")
	checks.check(game.results.counts.get(a.entity_id, MatchResults.empty_row())[MatchResults.Stat.STOPS] == 1, "killing the enemy carrier counts as a stop")
	place(c, Vector3(lying.x, 0.2, lying.z + 0.8))
	await ticks(5)
	checks.check(pod.mode == Flag.Mode.CARRIED and pod.carrier_id == c.entity_id, "touching a dropped pod picks it up, there's no return")
	reset()
	pod.global_transform = Transform3D(Basis.IDENTITY, Vector3(40.0, 0.5, -20.0))
	pod.drop(Vector3.ZERO, Vector3.ZERO, game.settings.flag_return_time)
	await ticks(int((game.settings.flag_return_time - 1.0) * 60.0))
	checks.check(pod.mode == Flag.Mode.DROPPED, "a dropped pod stays put for a while")
	await ticks(90)
	checks.check(pod.mode == Flag.Mode.HOME and pod.global_position.is_equal_approx(SITE) and events.has("returned -1 0"), "and goes back to its site after %.0f s" % game.settings.flag_return_time)

	await _passes()
	await _tow()
	await _neutral_pad()
	await _limits()
	await _state()
	await _sites()
	_rotation()
	checks.finish(self)


func _rotation() -> void:
	var mixed := ServerRotation.new("ochre_fold:haul,copper_steps:hold,white_signal,nowhere:haul,test:sprint", "ochre_fold", "haul")
	checks.check(mixed.entries == [{"map": "ochre_fold", "mode": "haul"}, {"map": "copper_steps", "mode": "hold"}, {"map": "white_signal", "mode": "haul"}],
		"a server rotation mixes in Haul and takes MODE for entries without one")
	var cased := ServerRotation.new("white_signal:Haul", "ochre_fold", "ctf")
	checks.check(cased.entries == [{"map": "white_signal", "mode": "haul"}], "a rotation mode is lowercased")
	checks.check("dray_folded" in MatchReplica.SIGNALS and "deploy_result" in MatchReplica.SIGNALS, "online clients get the Dray fold and deploy messages")
	var plain := ServerRotation.new("", "copper_steps", "haul")
	checks.check(plain.current() == {"map": "copper_steps", "mode": "haul"} and plain.entries.size() == GameMap.NAMES.size() - 1, "a blank rotation runs every map in Haul")
	plain.align("white_signal", "haul")
	checks.check(plain.current().map == "white_signal", "align finds a map and mode")
	var listed := ServerDirectory.status({"name": "A", "map": "Ochre Fold", "mode": "haul", "port": 27300, "players": 0, "slots": 16})
	checks.check(listed.get("mode") == "haul", "the server list takes Haul servers")


func _passes() -> void:
	reset()
	place(a, Vector3(0.0, 0.2, 40.0))
	place(c, Vector3(6.0, 0.2, 12.0))
	game._take_flag(pod, a)
	var aim := Flag.pass_aim(a.global_position, c.global_position, a.velocity)
	input_a.command.yaw = aim.x
	input_a.command.pitch = aim.y
	input_a.command.buttons = PlayerCommand.PASS
	await ticks(1)
	input_a.command.buttons = 0
	checks.check(pod.in_flight() and pod.passer_id == a.entity_id, "the pod carrier can pass it")
	var caught := false
	for i in 200:
		await physics_frame
		if pod.mode == Flag.Mode.CARRIED:
			caught = pod.carrier_id == c.entity_id
			break
	checks.check(caught and game.results.counts.get(a.entity_id, MatchResults.empty_row())[MatchResults.Stat.PASSES] == 1, "a teammate catches the pass")
	input_a.command = PlayerCommand.new()

	# An enemy touching a pass in flight takes it, with no pass credited.
	reset()
	place(a, Vector3(0.0, 0.2, 40.0))
	game._take_flag(pod, a)
	await ticks(2)
	var passes_before: int = game.results.counts.get(a.entity_id, MatchResults.empty_row())[MatchResults.Stat.PASSES]
	game.pass_flag(a)
	var landing := Flag.fall_point(pod.global_position, pod.linear_velocity, 1.0)
	place(b, Vector3(landing.x, 0.2, landing.z))
	var taken := false
	for i in 200:
		await physics_frame
		if pod.mode == Flag.Mode.CARRIED:
			taken = pod.carrier_id == b.entity_id
			break
	checks.check(taken and game.results.counts.get(a.entity_id, MatchResults.empty_row())[MatchResults.Stat.PASSES] == passes_before, "an enemy where a pass comes down takes it")


func _tow() -> void:
	reset()
	var bike: Vehicle = null
	for hull: Vehicle in game.fleet.hulls.values():
		bike = hull
	checks.check(bike != null, "the sled spawns")
	if bike == null:
		return
	place(driver, bike.position + Vector3(Vehicle.SIZE[bike.kind].x * 0.5 + 1.2, -bike.position.y + 0.05, 1.0))
	await ticks(4)
	driver_input.command.board_id = bike.entity_id
	driver_input.command.buttons = PlayerCommand.BOARD
	await ticks(2)
	driver_input.command.buttons = 0
	driver_input.command.board_id = 0
	await ticks(2)
	checks.check(driver.vehicle_id == bike.entity_id, "the driver boards the sled")
	var behind := bike.position + bike.global_basis.z * (Vehicle.SIZE[bike.kind].z * 0.5 + 1.5)
	pod.global_transform = Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(behind.x, 0.5, behind.z))
	pod.drop(Vector3.ZERO, Vector3.ZERO, 60.0)
	await ticks(3)
	checks.check(pod.mode == Flag.Mode.TOWED and pod.tow_id == bike.entity_id, "a sled of either team hooks a dropped pod")
	# A towed pod at the drop doesn't score until a soldier takes it off.
	pod.global_transform = Transform3D(Basis.IDENTITY, DROP_0 + Vector3(0.0, 1.5, 0.0))
	pod.tow_velocity = Vector3.ZERO
	bike.position = Vector3(DROP_0.x + 6.0, bike.position.y, DROP_0.z)
	bike.velocity = Vector3.ZERO
	await ticks(2)
	checks.check(pod.mode == Flag.Mode.TOWED and game.scores == [0, 0], "a towed pod at the drop doesn't score")
	place(b, Vector3(pod.global_position.x, 0.2, pod.global_position.z + 0.5))
	await ticks(3)
	var taken_off := pod.mode == Flag.Mode.CARRIED and pod.carrier_id == b.entity_id
	place(b, DROP_0 + Vector3(0.0, -0.3, 0.5))
	await ticks(3)
	checks.check((taken_off or events.has("taken -1 %d" % b.entity_id)) and game.scores == [0, 1], "a teammate takes it off the hook and scores with it at the drop")
	driver_input.command.buttons = PlayerCommand.BOARD
	await ticks(2)
	driver_input.command.buttons = 0
	await ticks(30)


## Haul's neutral Sled pad needs no power and either team can take its hull,
## and a Crawler hooks the pod with almost no slowdown.
func _neutral_pad() -> void:
	reset()
	var pad := game.fleet.add_pad(-1, Vehicle.Kind.BIKE, Vector3(0, 0, -80), 0.0)
	await ticks(3)
	var sled: Vehicle = game.fleet.hulls.get(pad.hull_id)
	checks.check(sled != null and sled.team == -1, "a neutral pad makes a neutral sled without a generator")
	if sled == null:
		return
	place(driver, sled.position + Vector3(Vehicle.SIZE[sled.kind].x * 0.5 + 1.2, -sled.position.y + 0.05, 1.0))
	await ticks(2)
	checks.check(game.fleet.nearby(driver) == sled, "team 1 can board the neutral sled")
	driver_input.command.board_id = sled.entity_id
	driver_input.command.buttons = PlayerCommand.BOARD
	await ticks(2)
	driver_input.command.buttons = 0
	driver_input.command.board_id = 0
	await ticks(2)
	checks.check(driver.vehicle_id == sled.entity_id and sled.team == 1, "boarding it makes it team 1's")
	place(a, sled.position + Vector3(-Vehicle.SIZE[sled.kind].x * 0.5 - 1.2, -sled.position.y + 0.05, 1.0))
	await ticks(2)
	checks.check(game.fleet.nearby(a) == null, "team 0 can't get in while team 1 drives it")
	driver_input.command.buttons = PlayerCommand.BOARD
	await ticks(2)
	driver_input.command.buttons = 0
	await ticks(4)
	place(a, sled.position + Vector3(-Vehicle.SIZE[sled.kind].x * 0.5 - 1.2, -sled.position.y + 0.05, 1.0))
	input_a.command.board_id = sled.entity_id
	input_a.command.buttons = PlayerCommand.BOARD
	await ticks(2)
	input_a.command.buttons = 0
	input_a.command.board_id = 0
	await ticks(2)
	checks.check(driver.vehicle_id == 0 and a.vehicle_id == sled.entity_id and sled.team == 0, "once it's empty team 0 takes it")
	var state := game.get_state()
	game.set_state(state)
	checks.check(sled.team == 0 and game.fleet.hulls.get(sled.entity_id) == sled, "its team comes back through set_state()")
	input_a.command.buttons = PlayerCommand.BOARD
	await ticks(2)
	input_a.command.buttons = 0
	await ticks(2)

	var tank_pad := game.fleet.add_pad(0, Vehicle.Kind.TANK, Vector3(40, 0, -80), 0.0)
	await ticks(3)
	var crawler: Vehicle = game.fleet.hulls.get(tank_pad.hull_id)
	place(c, crawler.position + Vector3(Vehicle.SIZE[crawler.kind].x * 0.5 + 1.2, -crawler.position.y + 0.05, 1.0))
	await ticks(2)
	input_c.command.board_id = crawler.entity_id
	input_c.command.buttons = PlayerCommand.BOARD
	await ticks(2)
	input_c.command.buttons = 0
	input_c.command.board_id = 0
	await ticks(2)
	var behind := crawler.position + crawler.global_basis.z * (Vehicle.SIZE[crawler.kind].z * 0.5 + 1.5)
	pod.global_transform = Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(behind.x, 0.5, behind.z))
	pod.drop(Vector3.ZERO, Vector3.ZERO, 60.0)
	await ticks(3)
	checks.check(c.vehicle_id == crawler.entity_id and pod.mode == Flag.Mode.TOWED and pod.tow_id == crawler.entity_id, "a crawler hooks the pod")
	var heft := sqrt(Vehicle.MASS[crawler.kind] / (Vehicle.MASS[crawler.kind] + VehicleFleet.tow_load(crawler)))
	checks.check(heft > 0.99, "the pod barely slows the crawler (%.3f of its speed)" % heft)
	input_c.command.buttons = PlayerCommand.BOARD
	await ticks(2)
	input_c.command.buttons = 0
	await ticks(4)
	game.fleet.damage(sled, 10000.0, 0, -1, Weapon.DISC)
	game.fleet.damage(crawler, 10000.0, 0, -1, Weapon.DISC)
	game.fleet.pads.erase(pad.entity_id)
	game.fleet.pads.erase(tank_pad.entity_id)
	pad.free()
	tank_pad.free()
	await ticks(2)


func _limits() -> void:
	reset()
	game.settings.capture_limit = 2
	game.scores.assign([1, 0])
	place(a, DROP_1 + Vector3(0.0, -0.3, 0.5))
	game._take_flag(pod, a)
	await ticks(3)
	checks.check(game.over and game.winner == 0 and events.has("over 0"), "reaching the haul limit ends the match")
	reset()
	game.scores.assign([0, 2])
	game.time_left = 0.05
	await ticks(5)
	checks.check(game.over and game.winner == 1, "time up with the most hauls wins")
	reset()


func _state() -> void:
	reset()
	place(a, Vector3(50.0, 0.2, 50.0))
	game._take_flag(pod, a)
	place(a, DROP_1 + Vector3(0.0, -0.3, 0.5))
	await ticks(3)
	var saved := game.get_state()
	saved.entities = {}
	saved.fleet = {}
	var holder := Node3D.new()
	root.add_child(holder)
	var copy := Match.new(7)
	holder.add_child(copy)
	copy.set_state(saved)
	var copied := copy.pod()
	checks.check(copy.haul() and copied != null and copied.mode == Flag.Mode.GONE and is_equal_approx(copied.return_in, pod.return_in)
		and copied.home.is_equal_approx(SITE) and copy.drops == game.drops, "the pod and drops round-trip through the state")
	holder.free()
	reset()


func _sites() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var fold := OchreFold.new()
	holder.add_child(fold)
	var haul := ArenaMatch.make(holder, fold, 5, 3, 1, 8, false, false, false, true)
	haul.running = false
	var site: Vector2 = fold.spec.site_points(RouteGraph.POD, -1)[0]
	var drop0: Vector2 = fold.spec.site_points(RouteGraph.DROP, 0)[0]
	var at := haul.pod().home
	var neutral: Array[VehiclePad] = []
	for pad: VehiclePad in haul.fleet.pads.values():
		if pad.neutral():
			neutral.append(pad)
	checks.check(neutral.size() == 1 and neutral[0].kind == Vehicle.Kind.BIKE and Vector2(neutral[0].position.x, neutral[0].position.z).distance_to(site) < 30.0, "Ochre Fold's Haul has a neutral Sled pad by the pod")
	checks.check(haul.haul() and haul.flags.size() == 1 and Vector2(at.x, at.z).is_equal_approx(site), "Ochre Fold puts the pod at its pod site")
	checks.check(Vector2(haul.drops[0].x, haul.drops[0].z).is_equal_approx(drop0) and absf(haul.drops[0].y - fold.surface_at(drop0.x, drop0.y) - 0.5) < 0.01, "and the drops at its drop sites")
	checks.check(haul.settings.capture_limit == 3 and haul.settings.respawn_wave_ticks == MatchSettings.CTF_RESPAWN_WAVE_TICKS, "Haul keeps the score limit and respawn waves of CTF")
	holder.free()
	await ticks(2)
	holder = Node3D.new()
	root.add_child(holder)
	var bare := MapBuilder.new(_bare_spec())
	holder.add_child(bare)
	checks.check(bare.spec.site_points(RouteGraph.POD, -1).is_empty() and bare.spec.site_points(RouteGraph.DROP, 0).is_empty(), "the bare map has no pod or drop sites of its own")
	var fallback := ArenaMatch.make(holder, bare, 5, 3, 1, 8, false, false, false, true)
	fallback.running = false
	var middle := fallback.pod().home
	var by_pod := false
	for pad: VehiclePad in fallback.fleet.pads.values():
		by_pod = by_pod or (pad.neutral() and Vector2(pad.position.x, pad.position.z).length() < 30.0)
	checks.check(by_pod, "a map without sites also gets a neutral Sled pad by the pod")
	checks.check(Vector2(middle.x, middle.z).is_zero_approx() and absf(middle.y - bare.surface_at(0.0, 0.0) - Flag.POD_LENGTH * 0.5 - 0.1) < 0.01, "without sites the pod sits on the ground in the middle")
	checks.check(fallback.drops[0] == bare.stand_point(0) and fallback.drops[1] == bare.stand_point(1), "and the drops are at the flag stands")
	holder.free()
	await ticks(2)


## A small kit map with no sites, lanes or props: flat ground between two
## bases.
static func _bare_spec() -> MapSpec:
	var s := MapSpec.new()
	s.key = "bare_test"
	s.title = "Bare test"
	s.seed = 3
	s.cells = 144
	s.cell = 4.0
	s.play_half = Vector2(260.0, 170.0)
	s.wall = 270.0
	s.edge_height = 30.0
	s.edge_rise = 30.0
	s.base_x = 150.0
	s.base_ground = 4.0
	s.broad_amount = 1.0
	s.detail_amount = 0.3
	s.palette = Palette.paperback()
	return s
