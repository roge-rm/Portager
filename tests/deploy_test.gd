extends SceneTree

const START := Vector3(0.0, 0.05, 0.0)

var checks := TestWorld.Checks.new()
var game: Match
var input := TestWorld.Scripted.new()
var player: Soldier
var result := ""


func _initialize() -> void:
	TestWorld.flat_ground(root)
	game = Match.new(21)
	root.add_child(game)
	player = game.add_soldier(0, Transform3D(Basis.IDENTITY, START), input)
	game.deploy_result.connect(func(id: int, text: String) -> void:
		if id == player.entity_id:
			result = text)
	_run.call_deferred()


func ticks(count: int) -> void:
	for i in count:
		await physics_frame


func place(at: Vector3, slot: int) -> void:
	player.revive(Transform3D(Basis.IDENTITY, at))
	var kit := player.loadout.duplicate()
	kit.pack = slot
	player.set_loadout(kit)
	await ticks(8)


func press(button: int) -> void:
	input.command.buttons = button
	await ticks(2)
	input.command.buttons = 0
	await ticks(2)


func _run() -> void:
	var generator := game.add_asset(0, BaseAsset.Kind.GENERATOR, Vector3(20, 0, 0))
	var fixed_pad := game.add_station(0, Vector3(0, 0, -3))
	await place(START, Pack.TURRET)
	await press(PlayerCommand.USE)
	checks.check(player.deploy_ready and game.assets.size() == 1, "blocked placement keeps the pack")
	await place(START + Vector3(10, 6, 0), Pack.TURRET)
	await press(PlayerCommand.USE)
	checks.check(player.deploy_ready and game.assets.size() == 1, "can't place while airborne")

	await place(START + Vector3(10, 0, 0), Pack.TURRET)
	var before := game.get_state()
	await press(PlayerCommand.USE)
	var turret_id: int = before.next_id
	var turret := game.asset(turret_id)
	checks.check(turret != null and turret.deployed and not player.deploy_ready, "pack command places a turret and consumes stock")
	if turret == null:
		checks.finish(self)
		return
	var placed := game.get_state()
	game.set_state(before)
	checks.check(game.asset(turret_id) == null and player.deploy_ready, "restore removes the turret and restores stock")
	await place(START + Vector3(10, 0, 0), Pack.SENSOR)
	await press(PlayerCommand.USE)
	var alternate := game.asset(turret_id)
	checks.check(alternate != null and alternate.kind == BaseAsset.Kind.SENSOR, "another timeline can use the same id for a sensor")
	game.set_state(placed)
	turret = game.asset(turret_id)
	checks.check(turret != alternate and turret.kind == BaseAsset.Kind.TURRET and turret.head != null, "restore rebuilds equipment when the id was reused")
	checks.check(turret != null and turret.deployed and not player.deploy_ready and placed.next_id == game.next_id, "restore recreates the turret and stock")
	await place(START + Vector3(15, 0, 0), Pack.TURRET)
	await press(PlayerCommand.DEPLOY)
	checks.check(result == "Team limit reached" and player.deploy_ready, "a solo player's second turret is blocked and the pack stays charged")
	_add_teammates(0, 3)
	var size := game.team_size(0)
	checks.check(Pack.get_pack(Pack.TURRET).deploy_limit(size) == 1 and Pack.get_pack(Pack.BARRICADE).deploy_limit(size) == 2,
		"a four-player team gets half the eight-player limits rounded up")
	_add_teammates(3, 4)
	await press(PlayerCommand.DEPLOY)
	checks.check(game.deploy_count(0, BaseAsset.Kind.TURRET) == 2, "an eight-player team can place a second turret")
	game.damage_asset(turret, 1000.0, 0, 1, START)
	await place(START + Vector3(25, 0, 0), Pack.TURRET)
	await press(PlayerCommand.USE)
	checks.check(result == "Team limit reached" and player.deploy_ready, "a repairable wreck counts towards the team limit")

	await place(START + Vector3(30, 0, 0), Pack.SENSOR)
	await press(PlayerCommand.USE)
	var enemy := game.add_soldier(1, Transform3D(Basis.IDENTITY, Vector3(35, 0.05, -25)))
	game.damage_asset(generator, 1000.0, 0, 1, START)
	await ticks(10)
	checks.check(not game.powered(0) and game.sensed[0].has(enemy.entity_id), "field sensor has its own power")
	checks.check(not game.station_working(fixed_pad) and game.asset_powered(turret), "base pad depends on the generator, field turret has its own power")

	await place(START + Vector3(35, 0, 0), Pack.STATION)
	var before_pad := game.get_state()
	await press(PlayerCommand.USE)
	var pad_id: int = before_pad.next_id + 1
	var pad: InventoryStation = game.stations.get(pad_id)
	checks.check(pad != null and game.station_working(pad), "field station has its own power")
	if pad == null:
		checks.finish(self)
		return
	var with_pad := game.get_state()
	game.set_state(before_pad)
	checks.check(not game.stations.has(pad_id) and not game.assets.has(pad.asset_id), "restore removes both parts of a placed station")
	game.set_state(with_pad)
	pad = game.stations[pad_id]
	var machine := game.asset(pad.asset_id)
	var ray := game.world_ray(machine.centre() + Vector3.UP, machine.centre(), Match.PAD_LAYER)
	checks.check(ray.get("collider") == machine, "shots can hit the station")
	player.global_position = pad.global_position + Vector3.UP * 0.05
	await ticks(4)
	checks.check(game.station_under(player) == pad and player.deploy_ready, "friendly station restocks the pack")
	game.damage_asset(machine, 1000.0, 0, 1, START)
	await ticks(2)
	checks.check(game.station_under(player) == null, "destroyed station stops serving soldiers")
	await place(pad.position + Vector3(0, 0.05, 2.8), Pack.REPAIR)
	input.command.pitch = -0.5
	checks.check(game.repair_target(player, 4.0) == machine, "repair pack can target the wreck")
	input.command.buttons = PlayerCommand.USE
	await ticks(950)
	input.command.buttons = 0
	checks.check(game.station_working(pad), "repair pack brings the deployed station back")

	await _field_gear(enemy)
	await _large_team_limits(enemy)
	await _bot_deploys()
	checks.finish(self)


func _field_gear(enemy: Soldier) -> void:
	await place(START + Vector3(50, 0, 0), Pack.TEAM_SUPPLY)
	var cache_id := game.next_id
	await press(PlayerCommand.DEPLOY)
	var cache := game.asset(cache_id)
	checks.check(cache != null and cache.kind == BaseAsset.Kind.SUPPLY_CACHE and not player.deploy_ready, "team supply pack places a cache")
	if cache == null:
		return
	var cache_foot := cache.position + Vector3.UP * 0.05
	enemy.ammo[0] = 0
	enemy.global_position = cache_foot
	await ticks(4)
	checks.check(enemy.ammo[0] == 0 and cache.cache_charges == BaseAsset.CACHE_CHARGES, "a cache supplies only teammates")
	enemy.global_position += Vector3.RIGHT * 4.0
	var ally := game.add_soldier(0, Transform3D(Basis.IDENTITY, cache_foot))
	ally.ammo.fill(0)
	await ticks(4)
	var ammo_once := ally.ammo[0]
	checks.check(ammo_once == ceili(ally.max_ammo(0) * Match.CACHE_AMMO_SHARE) and cache.cache_charges == 2, "a visit gives a partial refill and spends one charge")
	var partly_used := game.get_state()
	for i in 2:
		ally.global_position = cache_foot + Vector3.RIGHT * 4.0
		await ticks(4)
		ally.global_position = cache_foot
		await ticks(4)
	checks.check(game.asset(cache_id) == null and ally.ammo[0] == ally.max_ammo(0), "an empty cache disappears after its third refill")
	game.set_state(partly_used)
	await ticks(4)
	cache = game.asset(cache_id)
	checks.check(cache != null and cache.cache_charges == 2 and ally.ammo[0] == ammo_once, "restoring a cache keeps its charges and current visitors")

	await place(START + Vector3(60, 0, 0), Pack.JUMP_PAD)
	var jump_id := game.next_id
	await press(PlayerCommand.USE)
	var pad := game.asset(jump_id)
	checks.check(pad != null and pad.kind == BaseAsset.Kind.JUMP_PAD and not player.deploy_ready, "jump pad pack places a pad")
	if pad == null:
		return
	var pad_foot := pad.position + Vector3.UP * 0.05
	enemy.global_position = pad_foot
	await ticks(4)
	checks.check(enemy.grounded and enemy.velocity.y < 1.0, "enemy jump pad leaves you on the ground")
	enemy.global_position += Vector3.RIGHT * 4.0
	ally.revive(Transform3D(Basis.IDENTITY, pad_foot))
	await ticks(6)
	checks.check(not ally.grounded and ally.velocity.y > 16.0 and ally.velocity.z < -12.0, "a friendly jump pad launches up and in the placement direction")
	game.damage_asset(pad, 1000.0, enemy.entity_id, enemy.team, pad.position)
	await ticks(2)
	checks.check(game.asset(jump_id) == null, "a destroyed jump pad frees its team slot")

	await place(START + Vector3(70, 0, 0), Pack.BARRICADE)
	var cover_id := game.next_id
	await press(PlayerCommand.USE)
	var cover := game.asset(cover_id)
	checks.check(cover != null and cover.kind == BaseAsset.Kind.BARRICADE and not player.deploy_ready, "barricade pack places cover")
	if cover == null:
		return
	var behind := cover.position + Vector3.FORWARD
	var blast := cover.position + Vector3.BACK + Vector3.UP * 0.75
	ally.revive(Transform3D(Basis.IDENTITY, behind + Vector3.UP * 0.05))
	await ticks(2)
	checks.check(game.world_ray(blast, ally.centre(), Match.ASSET_LAYER).get("collider") == cover, "barricade blocks a direct shot")
	game.explode(blast, Weapon.DISC, enemy.entity_id)
	checks.check(ally.health == ally.tuning.health_max and cover.health < cover.max_health(), "barricade takes splash and shields the teammate behind it")
	game.damage_asset(cover, 1000.0, player.entity_id, player.team, blast)
	await ticks(2)
	checks.check(game.asset(cover_id) == null and game.world_ray(blast, ally.centre(), Match.ASSET_LAYER).is_empty(), "teammates can break a barricade to clear their own path")
	game.explode(blast, Weapon.DISC, enemy.entity_id)
	checks.check(ally.health < ally.tuning.health_max, "splash reaches the teammate once the barricade breaks")


func _add_teammates(first: int, count: int) -> void:
	for index in range(first, first + count):
		game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(-100.0 + index * 3.0, 0.05, 0.0)))


func _large_team_limits(enemy: Soldier) -> void:
	# _field_gear added one teammate to our original eight.
	_add_teammates(7, 7)
	var packs := [Pack.TURRET, Pack.SENSOR, Pack.STATION, Pack.TEAM_SUPPLY, Pack.JUMP_PAD, Pack.BARRICADE]
	var limits := []
	for slot: int in packs:
		var pack := Pack.get_pack(slot)
		limits.append(pack.deploy_limit(game.team_size(0)))
	enemy.die()
	checks.check(limits == [4, 4, 2, 4, 4, 6] and Pack.get_pack(Pack.TURRET).deploy_limit(game.team_size(enemy.team)) == 1,
		"the sixteen-player side gets double the eight-player limits and the other side counts its own roster, including dead players")
	for x in [80.0, 85.0, 90.0]:
		await place(START + Vector3(x, 0.0, 0.0), Pack.TURRET)
		await press(PlayerCommand.DEPLOY)
	checks.check(game.deploy_count(0, BaseAsset.Kind.TURRET) == 4 and result == "Team limit reached" and player.deploy_ready,
		"a sixteen-player team can place four turrets and keeps its pack on the fifth attempt")


func _bot_deploys() -> void:
	var bot_game := Match.new(22)
	root.add_child(bot_game)
	bot_game.add_flag(0, Vector3(0, 0.5, 12), Vector3(0, 0.5, 12))
	bot_game.add_flag(1, Vector3(0, 0.5, -200), Vector3(0, 0.5, -200))
	var graph := RouteGraph.new()
	var site := Vector3(10, 0, 12)
	var spawn := Vector3(10, 0.05, 24)
	var a := graph.add_point(spawn)
	var b := graph.add_point(site)
	graph.add_link(a, b, RouteGraph.Kind.RUN)
	graph.add_link(b, a, RouteGraph.Kind.RUN)
	graph.add_interest(RouteGraph.DEPLOY, 0, b)
	var director := BotDirector.new(bot_game, graph)
	var brain := director.add_bot(0, Transform3D(Basis.IDENTITY, graph.points[a]))
	bot_game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(-100, 0.05, 12)))
	director.commander(0)._lock(brain, BotBrain.Role.DEFENCE, 0, -1, Orders.Kind.SET_ROLE, 0)
	brain.dress()
	checks.check(brain.soldier.loadout.pack == Pack.TURRET, "a defence bot can start with a turret pack on a small team")
	await ticks(360)
	var near_site := false
	for asset: BaseAsset in bot_game.assets.values():
		near_site = near_site or (asset.deployed and asset.position.distance_to(site) < 1.0)
	checks.check(near_site, "a defence bot places a turret at a marked spot")
