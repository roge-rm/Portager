class_name MatchReplica
extends RefCounted

signal fire_feedback(soldier_id: int, weapon: int)

const SNAP_SECONDS := 4.0 / 60.0
const MAX_PREDICTION := 12
const SMOOTH_DISTANCE := 12.0
const SIGNALS := ["fired", "impacted", "damaged", "killed", "air_hit", "hit", "shield_hit",
	"flag_taken", "flag_dropped", "flag_captured", "flag_returned", "flag_passed", "carrier_stopped", "callout",
	"power_lost", "power_back", "station_entered", "resupplied", "turret_fired", "asset_destroyed", "asset_damaged",
	"mine_placed", "mine_armed", "pack_switched", "landed", "vehicle_crashed", "dray_folded", "deploy_result"]

var client: OnlineClient
var game: Match
var player: Soldier
var last_tick := 0
var round_id := 0
var remote_poses := {}
var hull_poses := {}
var flag_poses := {}
var shot_origins := {}
var elapsed := 0.0
var humans := {}
var latency := {}
var predicted_shots: Dictionary[int, Vector2i] = {}
var confirmed_shots := 0


func start(connection: OnlineClient, match_node: Match) -> void:
	client = connection
	round_id = client.round_id
	game = match_node
	game.running = false
	game.set_state(client.initial)
	player = game.soldier(client.player_id)
	confirmed_shots = player.shots
	predicted_shots.clear()
	last_tick = game.tick
	_names(client.initial)
	_freeze_flags()
	game.prepare_terrain()


func advance(command: PlayerCommand) -> void:
	if client.round_id != round_id:
		return
	if not client.latest.is_empty() and client.latest.tick > last_tick:
		_apply(client.latest)
	if game.over:
		return
	client.submit(command)
	for number: int in predicted_shots.keys():
		if client.sequence - predicted_shots[number].y > OnlineClient.HISTORY:
			predicted_shots.erase(number)
	var weapon := _predict(command)
	if weapon >= 0:
		predicted_shots[player.shots] = Vector2i(weapon, client.sequence)
		fire_feedback.emit(player.entity_id, weapon)


func _apply(state: Dictionary) -> void:
	var was_over := game.over
	var local_position := player.global_position
	var old_vehicle := player.vehicle_id
	var old_dead := player.dead
	var soldiers := {}
	var hulls := {}
	var flags := {}
	var shots := {}
	for id: int in game.entities:
		var who := game.soldier(id)
		if who != player:
			soldiers[id] = who.global_transform
	for id: int in game.fleet.hulls:
		hulls[id] = game.fleet.hulls[id].global_transform
	for team: int in game.flags:
		var flag := game.flags[team]
		if flag.mode == Flag.Mode.DROPPED or flag.mode == Flag.Mode.TOWED:
			flags[team] = flag.global_transform
	for shot in game.projectiles:
		shots[shot.id] = projectile_position(shot)
	game.set_state(state)
	confirmed_shots = player.shots
	_names(state)
	_freeze_flags()
	game.prepare_terrain()
	last_tick = game.tick
	elapsed = 0.0
	remote_poses.clear()
	hull_poses.clear()
	flag_poses.clear()
	shot_origins = shots
	for id: int in soldiers:
		var who := game.soldier(id)
		if soldiers[id].origin.distance_to(who.global_position) < SMOOTH_DISTANCE:
			remote_poses[id] = [soldiers[id], who.global_transform]
	for id: int in hulls:
		if game.fleet.hulls.has(id):
			var hull := game.fleet.hulls[id]
			if hulls[id].origin.distance_to(hull.global_position) < SMOOTH_DISTANCE:
				hull_poses[id] = [hulls[id], hull.global_transform]
	for team: int in flags:
		var flag := game.flags[team]
		if (flag.mode == Flag.Mode.DROPPED or flag.mode == Flag.Mode.TOWED) and flags[team].origin.distance_to(flag.global_position) < SMOOTH_DISTANCE:
			flag_poses[team] = [flags[team], flag.global_transform]
	var history := client.pending()
	if not game.over:
		for entry in history.slice(maxi(0, history.size() - MAX_PREDICTION)):
			_predict(PlayerCommand.from_dict(entry[1]))
		if old_vehicle == 0 and player.vehicle_id == 0 and old_dead == player.dead:
			if local_position.distance_to(player.global_position) < 1.0:
				player.global_position = player.global_position.lerp(local_position, 0.35)
	render(0.0)
	if game.over and not was_over:
		game.match_over.emit(game.winner)


func render(delta: float) -> void:
	elapsed += delta
	var weight := clampf(elapsed / SNAP_SECONDS, 0.0, 1.0)
	for id: int in remote_poses:
		var pose: Array = remote_poses[id]
		game.entities[id].global_transform = pose[0].interpolate_with(pose[1], weight)
	for id: int in hull_poses:
		var pose: Array = hull_poses[id]
		game.fleet.hulls[id].global_transform = pose[0].interpolate_with(pose[1], weight)

	for team: int in game.flags:
		var flag := game.flags[team]
		if flag.mode == Flag.Mode.CARRIED:
			var carrier := game.soldier(flag.carrier_id)
			if carrier != null:
				flag.hold_on(carrier)
		elif flag_poses.has(team):
			var pose: Array = flag_poses[team]
			flag.global_transform = pose[0].interpolate_with(pose[1], weight)


## Where to draw a shot between snapshots, a snapshot behind like the
## soldiers: on the arc through its latest snapshot that the same gravity,
## wind and drag Match._step_projectiles() uses give, and never past that
## snapshot, with the gap from where it was drawn before the snapshot closing
## over one snapshot. Only for drawing.
func projectile_position(shot: Projectile) -> Vector3:
	var weight := clampf(elapsed / SNAP_SECONDS, 0.0, 1.0)
	var first := _shot_time(shot, 0.0)
	var on_arc := _shot_on_arc(shot, first)
	var start: Vector3 = shot_origins.get(shot.id, on_arc)
	return _shot_on_arc(shot, _shot_time(shot, elapsed)) + (start - on_arc) * (1.0 - weight)


## Seconds from the latest snapshot to draw a shot at, so many seconds after
## it came: a snapshot behind, no earlier than when it was fired and no later
## than the snapshot.
func _shot_time(shot: Projectile, since: float) -> float:
	return clampf(since - SNAP_SECONDS, -shot.age, 0.0)


## A shot on its arc t seconds from the latest snapshot, with its muzzle
## offset faded for its age then.
func _shot_on_arc(shot: Projectile, t: float) -> Vector3:
	var fade := maxf(1.0 - (shot.age + t) / Projectile.OFFSET_FADE, 0.0)
	return projectile_ahead(shot, shot.position, t) + shot.muzzle_offset * fade


## A shot's position from at, t seconds on in flight, or back for a
## negative t.
func projectile_ahead(shot: Projectile, at: Vector3, t: float) -> Vector3:
	var weapon := Weapon.all[shot.weapon]
	var pull := Vector3.DOWN * weapon.gravity
	if weapon.wind > 0.0:
		pull += game.world_state.wind_at(shot.position) * weapon.wind
	var moved := shot.velocity * t + pull * (0.5 * t * t)
	if weapon.drag > 0.0:
		moved *= maxf(1.0 - 0.5 * weapon.drag * t, 0.0)
	return at + moved


func events(voice: Callable) -> void:
	if client.round_id != round_id:
		return
	while not client.messages.is_empty() and client.messages.front().tick <= last_tick:
		var batch: Dictionary = client.messages.pop_front()
		for index in batch.events.size():
			var event: Variant = batch.events[index]
			if not event is Array or event.is_empty():
				continue
			if event[0] == "chat" and event.size() == 5:
				voice.callv(event.slice(1))
			elif event[0] == "fired" and event.size() == 3:
				game.fired.emit(event[1], event[2])
				if event[1] != player.entity_id or not _confirmed_prediction(batch, index, event[2]):
					fire_feedback.emit(event[1], event[2])
			elif event[0] in SIGNALS:
				game.callv(&"emit_signal", event)


func _confirmed_prediction(batch: Dictionary, index: int, weapon: int) -> bool:
	var numbers: Variant = batch.get("shot_numbers")
	if numbers is Dictionary:
		var number: int = numbers.get(index, 0)
		var prediction: Vector2i = predicted_shots.get(number, Vector2i(-1, 0))
		predicted_shots.erase(number)
		return prediction.x == weapon
	# Older servers send shots in order without their numbers.
	for number: int in predicted_shots.keys():
		if predicted_shots[number].x == weapon and number <= confirmed_shots:
			predicted_shots.erase(number)
			return true
	return false


func _predict(command: PlayerCommand) -> int:
	if player.dead:
		return -1
	if game.counting_down():
		command = command.held()
	if player.vehicle_id == 0:
		player.simulate(command, OnlineClient.STEP, true)
		return player.use_weapon(command, OnlineClient.STEP, true)
	else:
		player.yaw = command.yaw
		player.pitch = command.pitch
		var hull: Vehicle = game.fleet.hulls.get(player.vehicle_id)
		if hull != null and hull.uses_personal_weapon(player.vehicle_seat):
			player.energy = minf(player.tuning.energy_max, player.energy + player.refill_rate() * OnlineClient.STEP)
			return player.use_weapon(command, OnlineClient.STEP, true)
	return -1


func _names(state: Dictionary) -> void:
	humans = state.get("humans", {})
	latency = state.get("latency", {})
	var bot_names: Dictionary = client.initial.get("bot_names", {})
	for id: int in game.entities:
		var who := game.soldier(id)
		who.display_name = "You" if who == player else humans.get(id, bot_names.get(id, "Bot %d" % id))


func _freeze_flags() -> void:
	for flag: Flag in game.flags.values():
		flag.freeze = true
