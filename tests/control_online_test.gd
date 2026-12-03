extends SceneTree

var checks := TestWorld.Checks.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var udp := PacketPeerUDP.new()
	var tcp := TCPServer.new()
	if udp.bind(0, "127.0.0.1") != OK or tcp.listen(0, "127.0.0.1") != OK:
		checks.check(false, "the loopback ports are available")
		checks.finish(self)
		return
	var native_port := udp.get_local_port()
	var web_port := tcp.get_local_port()
	udp.close()
	tcp.stop()
	OS.set_environment("PORTAGER_GAME_PORT", str(native_port))
	OS.set_environment("PORTAGER_WS_PORT", str(web_port))
	OS.set_environment("PORTAGER_DISCOVERY", "0")
	OS.set_environment("PORTAGER_TEAM_SIZE", "1")
	OS.set_environment("PORTAGER_MODE", "hold")
	var map_name := "copper_steps" if OS.get_cmdline_user_args().has("new-arena") else "nightline_foundry"
	OS.set_environment("PORTAGER_MAP", map_name)
	OS.set_environment("PORTAGER_MIDFIELD_RESUPPLY", "1")
	OS.set_environment("PORTAGER_STATUS_DIR", "")
	var server: Node = load("res://scenes/server.tscn").instantiate()
	root.add_child(server)
	var native := OnlineClient.new()
	var web := OnlineClient.new()
	for client in [native, web]:
		root.add_child(client)
		client.ready_to_play.connect(client.arena_ready)
	checks.check(native.start("127.0.0.1", native_port, false) == OK
		and web.start("ws://127.0.0.1:%d" % web_port, 0, true) == OK,
		"both transports open for the Capture and Hold server")
	for index in 650:
		if not native.latest.is_empty() and not web.latest.is_empty():
			break
		await physics_frame
	if native.latest.is_empty() or web.latest.is_empty():
		checks.check(false, "both clients receive Capture and Hold snapshots")
		_finish(server, native, web)
		return
	Settings.path = "user://control-online-test.cfg"
	OnlineClient.active = native
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	checks.check(server.map_name == map_name and scene.map.title == server.map.title,
		"the host and client use the requested Capture and Hold arena")
	checks.check(scene.game.hold_points.size() == 3
		and (scene.game.neutral_station != null) == GameMap.RESUPPLY_ARENAS.has(map_name),
		"the normal client scene builds the host objectives and the map’s optional resupply pad")
	var original: Match = server.game
	var point := original.hold_points[1]
	var lime := original.soldier(native.player_id)
	var blue := original.soldier(web.player_id)
	var landings: Array[float] = []
	var hard_speed := Soldier.FALL_SAFE_SPEED + 1.0
	scene.game.landed.connect(func(id: int, speed: float) -> void:
		if id == lime.entity_id:
			landings.append(speed))
	original.landed.emit(lime.entity_id, Soldier.FALL_SAFE_SPEED)
	original.landed.emit(lime.entity_id, hard_speed)
	original.vehicle_crashed.emit(lime.entity_id, lime.position, 17.5)
	for index in 90:
		if scene.hud._hull_damage == 17.5:
			break
		await physics_frame
	checks.check(landings == [hard_speed] and scene.hud._hull_damage == 17.5, "the host relays hard landings and the actual hull loss to the client")
	checks.check(native.initial.hold_points.size() == 3 and native.initial.flags.is_empty(),
		"the welcome includes the right objectives")
	# The round starts with a countdown that holds fire; wait it out on both
	# ends.
	checks.check(original.countdown_end == Match.COUNTDOWN_TICKS, "the server starts the round with the countdown")
	for index in 300:
		if not original.counting_down() and not scene.game.counting_down():
			break
		await physics_frame
	var feedback: Array[int] = []
	var confirmed: Array[int] = []
	scene.replica.fire_feedback.connect(func(id: int, weapon: int) -> void:
		if id == lime.entity_id:
			feedback.append(weapon))
	scene.game.fired.connect(func(id: int, weapon: int) -> void:
		if id == lime.entity_id:
			confirmed.append(weapon))
	var shot := PlayerCommand.new()
	shot.buttons = PlayerCommand.FIRE
	var weapon := lime.weapon_slot()
	var shot_count := lime.shots
	var projectiles: int = scene.game.projectiles.size()
	scene.replica.advance(shot)
	checks.check(feedback == [weapon] and confirmed.is_empty() and lime.shots == shot_count
		and scene.game.projectiles.size() == projectiles,
		"the local trigger gives feedback before the host fires, with no local projectile")
	for tick in 90:
		await physics_frame
		if not confirmed.is_empty():
			break
	checks.check(lime.shots == shot_count + 1 and confirmed == [weapon] and feedback == [weapon],
		"the host fires once and its confirmation does not replay the feedback")
	for tick in 180:
		if scene.replica.latency.has(lime.entity_id) and scene.replica.latency.has(blue.entity_id):
			break
		await physics_frame
	checks.check(scene.replica.latency.get(lime.entity_id, -1) >= 0 and scene.replica.latency.get(blue.entity_id, -1) >= 0,
		"the host reports native and WebSocket pings to the client")
	scene._open_scoreboard()
	var board: ResultsBoard = scene.scoreboard
	checks.check(board.visible and board._shown_rows[lime.team][1][0][2] == str(scene.replica.latency.get(lime.entity_id, -1)),
		"the live scoreboard shows the player's ping")
	scene._close_scoreboard()
	lime.die()
	for tick in 60:
		if scene.player.dead:
			break
		await physics_frame
	scene.open_loadout()
	for tick in 240:
		if lime.respawn_ready:
			break
		await physics_frame
	checks.check(lime.dead and lime.respawn_ready and scene.loadout_screen.visible,
		"the host keeps the player dead when the loadout screen is open past the timer")
	scene.loadout_screen.pick_slot(2)
	scene.loadout_screen.set_weapon(0, Weapon.SMOKE_PROJECTOR)
	scene.loadout_screen.set_pack(Pack.TEAM_SUPPLY)
	var wanted := Settings.loadout(2)
	scene.loadout_screen.close()
	for tick in 60:
		if not lime.dead:
			break
		await physics_frame
	checks.check(not lime.dead and lime.loadout.equals(wanted), "the host respawns in the final loadout when the screen closes")
	for tick in 60:
		if not scene.player.dead and scene.player.weapon_slot() == Weapon.SMOKE_PROJECTOR:
			break
		await physics_frame
	var smoke := PlayerCommand.new()
	smoke.buttons = PlayerCommand.FIRE
	smoke.pitch = -0.55
	scene.replica.advance(smoke)
	for tick in 120:
		if not scene.game.smoke_clouds.is_empty() and not web.latest.get("smoke_clouds", []).is_empty():
			break
		await physics_frame
	checks.check(not scene.game.smoke_clouds.is_empty() and not web.latest.get("smoke_clouds", []).is_empty(),
		"both transports receive the smoke cloud from a newly equipped weapon")
	var cache := original.add_asset(lime.team, BaseAsset.Kind.SUPPLY_CACHE, point.position + Vector3.UP * 5.0, 0.4, true)
	cache.cache_charges = 2
	var cache_id := cache.entity_id
	var replica_cache: BaseAsset
	for tick in 90:
		await physics_frame
		replica_cache = scene.game.asset(cache_id)
		if replica_cache != null and web.latest.get("assets", {}).has(cache_id):
			break
	checks.check(replica_cache != null and replica_cache.kind == BaseAsset.Kind.SUPPLY_CACHE and replica_cache.cache_charges == 2
		and web.latest.get("assets", {}).get(cache_id, {}).get("cache_charges") == 2,
		"both transports receive the supply cache and its remaining refills")
	var tag_with_cache: String = scene.hud._pack_tag(scene.player.pack())
	var destruction: Array[Vector3] = []
	var cache_centre := cache.centre()
	scene.game.asset_destroyed.connect(func(id: int, _by: int, at: Vector3) -> void:
		if id == cache_id:
			destruction.append(at))
	original.damage_asset(cache, cache.health, blue.entity_id, blue.team, cache.position)
	for tick in 90:
		await physics_frame
		if not destruction.is_empty() and scene.game.asset(cache_id) == null and not web.latest.get("assets", {}).has(cache_id):
			break
	checks.check(scene.game.asset(cache_id) == null and not web.latest.get("assets", {}).has(cache_id),
		"both transports remove a destroyed supply cache")
	checks.check(tag_with_cache == "SUPPLY 1/1" and scene.hud._pack_tag(scene.player.pack()) == "SUPPLY 0/1",
		"the online HUD counts a friendly device while it exists on the host")
	checks.check(destruction == [cache_centre], "the destruction sound has a position after the cache is gone")
	# The Pass action goes from the client's input to the host's soldier.
	var pass_seen := false
	var press := InputEventAction.new()
	press.action = &"pass"
	press.pressed = true
	Input.parse_input_event(press)
	var release := press.duplicate() as InputEventAction
	release.pressed = false
	Input.parse_input_event(release)
	for index in 120:
		await physics_frame
		if lime.pass_held:
			pass_seen = true
			break
	checks.check(pass_seen, "the Pass action reaches the host's sim (held off %s, dead %s)" % [scene.input.held_off, lime.dead])
	lime.position = point.position + Vector3.UP * 0.2
	blue.position = point.position + Vector3(2.0, 0.2, 0.0)
	for index in 90:
		if native.latest.hold_points[1].contested and web.latest.hold_points[1].contested:
			break
		await physics_frame
	checks.check(native.latest.hold_points[1].contested and web.latest.hold_points[1].contested,
		"both clients see the point contested")
	blue.position = server.map.spawn_point(blue.team, 0).origin
	point.progress = HoldPoint.CAPTURE_SECONDS - 0.2
	point.challenger = lime.team
	for index in 90:
		if native.latest.hold_points[1].owning_team == lime.team and web.latest.hold_points[1].owning_team == lime.team:
			break
		await physics_frame
	checks.check(native.latest.hold_points[1].owning_team == lime.team and web.latest.hold_points[1].owning_team == lime.team,
		"both clients see the host capture the point")
	point.held_seconds = HoldPoint.SCORE_SECONDS - 0.2
	original.time_left = 0.5
	for index in 120:
		if native.latest.over and web.latest.over and scene.game.over:
			break
		await physics_frame
	checks.check(native.latest.over and web.latest.over and native.latest.scores == web.latest.scores
		and native.latest.scores[lime.team] == 1 and native.latest.winner == lime.team and web.latest.winner == lime.team,
		"both clients see the same winning score at time up")
	checks.check(scene.game.over and scene.game.winner == lime.team and scene.game.scores == native.latest.scores,
		"the online match scene ends with the host's result")
	scene.queue_free()
	_finish(server, native, web)


func _finish(server: Node, native: OnlineClient, web: OnlineClient) -> void:
	native.stop()
	web.stop()
	server.queue_free()
	await process_frame
	checks.finish(self)
