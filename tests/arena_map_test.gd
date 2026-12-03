extends SceneTree

const MAPS: Array[String] = [
	"saltwake_flats", "nightline_foundry", "copper_steps",
	"caldera_relay", "gannet_reach", "white_signal", "glass_ravine", "greenfall_terraces", "beacon_wreck",
]
var checks := TestWorld.Checks.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Settings.path = "user://arena-map-test.cfg"
	for selected in MAPS:
		MatchSetup.current = MatchSetup.new()
		MatchSetup.current.map = selected
		MatchSetup.current.own_bots = 1
		MatchSetup.current.enemy_bots = 1
		MatchSetup.current.save()
		MatchSetup.current = MatchSetup.load_saved()
		var match_scene: Node = load("res://scenes/main.tscn").instantiate()
		root.add_child(match_scene)
		var map: GameMap = match_scene.map
		var game: Match = match_scene.game
		for i in 16:
			await physics_frame
		var map_index := GameMap.NAMES.find(selected)
		var correct_map := map != null and map_index >= 0 and map_index < SetupScreen.MAP_TITLES.size() and SetupScreen.MAP_TITLES[map_index] == map.title
		checks.check(MatchSetup.current.map == selected and correct_map, "%s loads from saved match setup" % selected)
		if map == null:
			match_scene.free()
			continue
		# Ten vehicles, or on a kit map as many as its pads.
		var hulls := 10
		if map is MapBuilder:
			hulls = (map as MapBuilder).spec.pad_list().filter(func(pad: Dictionary) -> bool: return pad.team >= 0).size()
		checks.check(game.flags.size() == 2 and game.fleet.hulls.size() == hulls and game.generators.size() == 2, "%s has both flags, power and all %d vehicles (%d vehicles)" % [map.title, hulls, game.fleet.hulls.size()])
		var grounded: bool = match_scene.bots.brains.size() == 2 and match_scene.player.grounded
		for brain: BotBrain in match_scene.bots.brains:
			grounded = grounded and brain.soldier.grounded
		checks.check(grounded, "%s starts the player and bots on the ground" % map.title)
		_check_routes(map)
		if map is NightlineFoundry:
			_check_reworked_base(map, game)
			var defender: BotBrain = match_scene.bots.brains[0]
			defender.role = BotBrain.Role.DEFENCE
			defender.role_slot = 0
			var flag_post: Vector3 = defender._role_goal()[1]
			defender.role_slot = 1
			var reactor_post: Vector3 = defender._role_goal()[1]
			checks.check(flag_post.distance_to(reactor_post) > 20.0 and reactor_post.distance_to(game.generator(defender.soldier.team).position) <= 5.0,
				"%s gives the second defender a separate reactor post" % map.title)
		# Flags can't be taken during the start countdown.
		while game.counting_down():
			await physics_frame
		var player: Soldier = match_scene.player
		player.global_position = game.stands[1 - player.team]
		player.velocity = Vector3.ZERO
		for i in 3:
			await physics_frame
		var grabbed := game.carried_flag(player.entity_id) != null
		player.global_position = game.stands[player.team]
		player.velocity = Vector3.ZERO
		for i in 3:
			await physics_frame
		checks.check(grabbed and game.scores[player.team] == 1, "%s awards a capture when the flag is brought home" % map.title)
		match_scene.free()
		await process_frame
	checks.finish(self)


func _check_routes(map: GameMap) -> void:
	var graph := map.route_graph
	var stands: Array[int] = []
	for team in 2:
		stands.append(graph.interest_points(RouteGraph.FLAG_STAND, team)[0])
	for team in 2:
		var own := stands[team]
		var enemy := stands[1 - team]
		var path_ok := graph.connected(own, enemy)
		for kind in [RouteGraph.SPAWN, RouteGraph.FLAG_APPROACH, RouteGraph.VEHICLE_PAD, RouteGraph.GENERATOR, RouteGraph.DEPLOY]:
			var points := graph.interest_points(kind, team)
			path_ok = path_ok and not points.is_empty()
			for point in points:
				path_ok = path_ok and graph.connected(point, own) and graph.connected(own, point)
		checks.check(path_ok, "%s team %d can reach both flags and every local objective" % [map.title, team])


func _check_reworked_base(map: GameMap, game: Match) -> void:
	var graph := map.route_graph
	var clear := true
	var exits := true
	var mirrored := true
	var clear_spawns := true
	for team in 2:
		var gen := game.generator(team)
		var centre := gen.centre()
		for end: float in [-1.0, 1.0]:
			var from := centre + Vector3.RIGHT * end * 18.0
			clear = clear and game.world_ray(from, centre, Match.WORLD_LAYER).is_empty()
		var stand := map.stand_point(team)
		var deck := stand - Vector3.UP * (GameMap.STAND_HEIGHT + 0.5)
		var roof := game.world_ray(deck + Vector3.UP * 14.0, deck + Vector3.UP * 3.0, Match.WORLD_LAYER)
		clear = clear and not roof.is_empty()
		var start := graph.interest_points(RouteGraph.FLAG_STAND, team)[0]
		exits = exits and graph.interest_points(RouteGraph.FLAG_EXIT, team).size() == 2
		for side: float in [-1.0, 1.0]:
			var inner := 12.0
			var outer := 19.0
			var a := graph.nearest(Vector3(deck.x, deck.y, side * inner))
			var b := graph.nearest(Vector3(deck.x, map.surface_at(deck.x, side * outer), side * outer))
			exits = exits and graph.link_between(start, a) != null and graph.link_between(a, b) != null
			var z := side * 27.0
			var y := map.surface_at(deck.x, z)
			var surface := game.world_ray(Vector3(deck.x, y + 1, z), Vector3(deck.x, y - 1, z), Match.WORLD_LAYER)
			exits = exits and not surface.is_empty() and absf(surface.position.y - y) < 0.08
	var lime_reinforcements := map.ctf_respawn_points(0, 16)
	var blue_reinforcements := map.ctf_respawn_points(1, 16)
	for row in 16:
		var lime := map.spawn_point(0, row).origin
		var blue := map.spawn_point(1, row).origin
		mirrored = mirrored and is_equal_approx(lime.x, -blue.x) and is_equal_approx(lime.z, blue.z)
		var left := lime_reinforcements[row].origin
		var right := blue_reinforcements[row].origin
		mirrored = mirrored and is_equal_approx(left.x, -right.x) and is_equal_approx(left.z, right.z)
		for at: Vector3 in [left, right]:
			clear_spawns = clear_spawns and not map.blocked_at(at.x, at.z) and map.terrain.normal_at(at.x, at.z).y > 0.7
	checks.check(clear_spawns, "%s has 16 open respawn spots on each side" % map.title)
	checks.check(mirrored, "%s mirrors all 16 starts across the map" % map.title)
	checks.check(clear and game.fields.is_empty(), "%s separates the reactor with two firing angles and the intended flag cover" % map.title)
	checks.check(exits, "%s has two connected flag exits with walkable surfaces" % map.title)
	var brain: BotBrain = game.bots.brains[0]
	var runner := brain.soldier
	var old_at := runner.global_position
	var stolen: Flag = game.flags[1 - runner.team]
	runner.global_position = game.stands[stolen.team]
	game._take_flag(stolen, runner)
	brain.goal = BotBrain.Goal.TAKE_FLAG
	var breakout := brain._role_goal()
	checks.check(breakout[0] == BotBrain.Goal.BREAKOUT and graph.interest_points(RouteGraph.FLAG_EXIT, stolen.team).any(
		func(id: int) -> bool: return graph.points[id] == breakout[1]), "%s's runner heads to a mapped exit after grabbing" % map.title)
	brain.goal = BotBrain.Goal.BREAKOUT
	brain.goal_target = breakout[1]
	brain.goal_started = game.tick
	runner.global_position = breakout[1]
	checks.check(brain._role_goal()[0] == BotBrain.Goal.CAPTURE, "%s's runner turns for home after reaching the exit" % map.title)
	stolen.send_home()
	runner.global_position = old_at
