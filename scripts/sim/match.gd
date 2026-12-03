class_name Match
extends Node3D

## Owns the match state. Entities live under it with stable integer ids and
## only change in step(), once per physics tick, from their commands. The HUD
## and camera only read it, and hear about hits and kills from its signals.

## Physics layers. The world is on 1, living soldiers on 2 and base assets
## on 3 (bit 4). Dead soldiers leave layer 2, so shots and other soldiers pass
## through them. Sight lines only check the world, so assets don't block them.
## Team 0's force fields are on layer 4 (bit 8) and team 1's on 5 (bit 16), see
## field_layer(): soldiers and dropped flags collide with the other team's.
## Shots, blasts, mines and line checks pass through every field.
const WORLD_LAYER := 1
const SOLDIER_LAYER := 2
const ASSET_LAYER := 4
const FIELD_LAYER := 8
# Shots can hit low equipment that soldiers can walk over.
const PAD_LAYER := 32
# Barricades also stop splash damage.
const COVER_LAYER := 128
const DEPLOY_DISTANCE := 3.0
const DEPLOY_SPACING := 3.5
const DEPLOY_SPEED := 8.0
const CACHE_RANGE := 1.6
const CACHE_AMMO_SHARE := 0.4
const JUMP_PAD_LIFT := 22.0
const JUMP_PAD_FORWARD := 14.0

## Seconds from death to respawning.
const RESPAWN_DELAY := 4.0
## Mines: most out per soldier, seconds to arm, how close an enemy sets one
## off and how close a blast sets one off, in metres.
const MINE_LIMIT := 3
const MINE_ARM_TIME := 2.0
const MINE_TRIGGER := 2.5
const MINE_SPLASH_TRIGGER := 2.0
## Half angle in radians around where you look that a repair pack reaches.
const REPAIR_CONE := 0.9
## Ticks at the start of a match when everyone can look and change loadout
## but can't move, fire or score.
const COUNTDOWN_TICKS := 3 * 60
## How long overtime runs before it's a draw, in seconds.
const OVERTIME_SECONDS := 180.0

signal fired(soldier_id: int, weapon: int)
## A soldier took damage. from is where it came from: the blast or the shooter.
signal damaged(victim_id: int, attacker_id: int, amount: float, from: Vector3)
## Downward speed into the floor, in m/s, before fall damage.
signal landed(soldier_id: int, speed: float)
signal vehicle_crashed(driver_id: int, at: Vector3, loss: float)
## A soldier hurt an enemy with a weapon or vehicle impact.
signal hit(attacker_id: int, victim_id: int, weapon: int)
## A slow projectile struck an enemy who was already airborne.
signal air_hit(attacker_id: int, victim_id: int)
signal killed(victim_id: int, killer_id: int, weapon: int)
## An enemy killed a carrier and made them drop the flag.
signal carrier_stopped(carrier_id: int, killer_id: int)
## A projectile hit something or blew up. normal is the surface's.
signal impacted(weapon: int, position: Vector3, normal: Vector3)
signal respawned(soldier_id: int)
## A thrown mine stuck where it landed, and later armed.
signal mine_placed(mine_id: int, at: Vector3)
signal mine_armed(mine_id: int, at: Vector3)
## A soldier's pack went on or off: a shield or jammer switched, or a repair
## pack starting or stopping.
signal pack_switched(soldier_id: int, on: bool)
signal deploy_result(soldier_id: int, text: String)
## A Cairn Dray started to unfold (opening) or fold up.
signal dray_folded(hull_id: int, opening: bool)
## A shield pack stopped some damage, taken from energy instead.
signal shield_hit(victim_id: int, amount: float, from: Vector3)
## Flag events. team is the flag's team, and soldier_id who took, dropped or
## returned it, or 0 when it went home by itself.
signal flag_taken(team: int, soldier_id: int)
signal flag_dropped(team: int, soldier_id: int)
signal flag_returned(team: int, soldier_id: int)
## A carrier passed team's flag: thrown with to_id 0, or caught or handed
## over to to_id.
signal flag_passed(team: int, from_id: int, to_id: int)
## team is the team that scored, soldier_id the carrier.
signal flag_captured(team: int, soldier_id: int)
## winner is a team, or -1 for a draw.
signal match_over(winner: int)
## Time ran out with the scores level, so the next score wins.
signal overtime_started
## A soldier stepped onto one of its team's inventory stations, and a station
## put a loadout on a soldier or restocked it.
signal station_entered(station_id: int, soldier_id: int)
signal station_used(station_id: int, soldier_id: int)
signal resupplied(soldier_id: int)
## A base asset took damage, was destroyed, or came back after a repair.
## attacker_id is 0 if it isn't known.
signal asset_damaged(asset_id: int, attacker_id: int, amount: float, from: Vector3)
signal asset_destroyed(asset_id: int, attacker_id: int, at: Vector3)
signal asset_repaired(asset_id: int, soldier_id: int)
## A team's generator went down or came back.
signal power_lost(team: int)
## A turret fired a shot, added to projectiles before this.
signal turret_fired(asset_id: int)
signal power_back(team: int)
## A soldier gave its team's bots an order (Orders.Kind) in its command this
## tick, sent before it moves.
signal ordered(soldier_id: int, order: int, arg: int)
## A soldier made a play worth a callout (MatchResults.Callout). amount is
## the range in metres for a long shot and the speed in m/s for a speed cap.
signal callout(soldier_id: int, kind: int, amount: float)

var rng := RandomNumberGenerator.new()
var seed_value := 0
var tick := 0
var running := true
## Entity id to node. Each entity has entity_id, simulate(), get_state() and
## set_state().
var entities: Dictionary[int, Node] = {}
## Entity id to the CommandSource that drives it.
var sources: Dictionary[int, CommandSource] = {}
var next_id := 1
## Shots in flight, oldest first.
var projectiles: Array[Projectile] = []
const SMOKE_RADIUS := 9.0
const SMOKE_TIME := 7.0
var smoke_clouds: Array[Dictionary] = []
## Mines stuck to the world, oldest first.
var mines: Array[Mine] = []
## Team to the places its soldiers respawn. Set from the map.
var spawns: Dictionary[int, Array] = {}
var settings := MatchSettings.new()
## Team to its flag, and to the spot on its stand a carrier touches to score.
var flags: Dictionary[int, Flag] = {}
var stands: Dictionary[int, Vector3] = {}
## Haul: each team's drop site. The other team scores by bringing the pod
## there.
var drops: Dictionary[int, Vector3] = {}
## Inventory stations by id.
var stations: Dictionary[int, InventoryStation] = {}
## Base assets (generators, turrets and sensors) by id.
var assets: Dictionary[int, BaseAsset] = {}
var field_gear: Dictionary[int, BaseAsset] = {}
## Each team's generator (the lowest id if it has more than one), by team.
var generators: Dictionary[int, BaseAsset] = {}
## Force fields over the ways into the generator rooms, by id.
var fields: Dictionary[int, ForceField] = {}
## Per team, the ids of living enemy soldiers its working sensors see, in id
## order, made at the end of each tick from where everyone is.
var sensed: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
var scores: Array[int] = [0, 0]
var time_left := 0.0
var over := false
## The last tick of the start countdown, or 0 for none. Ticks up to and
## including it are held (see counting_down()).
var countdown_end := 0
## Time ran out level: time_left counts down the overtime and the next score
## wins.
var overtime := false
## The winning team, or -1 for a draw, once the match is over.
var winner := -1
## The map's chunked ground, if it has one. Its collision is kept under the
## soldiers and flags each tick, and shots and sight lines are checked
## against its heights everywhere.
var terrain: Terrain
## The match's bots, if it has any. They work out their commands for the tick
## before anything moves.
var bots: BotDirector
var fleet := VehicleFleet.new(self)


const WAYPOINT_TICKS := 30 * 60
const WAYPOINT_RANGE := 12.0

var arena: GameMap
var hold_points: Array[HoldPoint] = []
var neutral_station: InventoryStation
var neutral_supply_at := Vector3.INF
var results := MatchResults.new()
var waypoints := {}
var remote_orders := {}
var team_calls := TeamCalls.new()
## Tide, wind, visibility and ski wear, synced in the snapshot.
var world_state := WorldState.new()


func _init(match_seed := 1) -> void:
	seed_value = match_seed
	rng.seed = match_seed
	time_left = settings.time_limit
	name = "Match"


func _physics_process(delta: float) -> void:
	if running:
		step(delta)


func step(delta: float) -> void:
	if Prof.on:
		_profiled_step(delta)
		return
	tick += 1
	var holding := tick <= countdown_end
	world_state.step(tick)
	var ids := entities.keys()
	ids.sort()
	if terrain != null:
		_keep_terrain_collision(ids)
	_step_waypoints()
	if bots != null and not holding:
		bots.run_bots(delta)
	for id: int in ids:
		var source: CommandSource = sources.get(id)
		var command := source.make_command(delta) if source != null else PlayerCommand.new()
		if holding:
			command = command.held()
		_apply_order(id, command)
		_move_soldier(entities[id], command, delta)
	if holding:
		_wear_chosen_loadouts(ids)
	_step_wear(ids)
	_step_fleet(delta)
	_step_stations(delta, ids)
	_step_turrets(delta)
	_step_projectiles(delta)
	_step_mines(delta)
	_step_field_gear(ids)
	if not holding:
		_step_objectives(delta)
	_step_fields()
	_step_sensors()
	_step_top_speed(ids)


## step() with each part timed for Prof. Does the same in the same order.
func _profiled_step(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	tick += 1
	var holding := tick <= countdown_end
	world_state.step(tick)
	var ids := entities.keys()
	ids.sort()
	var t := Time.get_ticks_usec()
	if terrain != null:
		_keep_terrain_collision(ids)
	Prof.add("terrain_collision", Time.get_ticks_usec() - t)
	t = Time.get_ticks_usec()
	_step_waypoints()
	if bots != null and not holding:
		bots.run_bots(delta)
	Prof.add("bots", Time.get_ticks_usec() - t)
	for id: int in ids:
		var source: CommandSource = sources.get(id)
		t = Time.get_ticks_usec()
		var command := source.make_command(delta) if source != null else PlayerCommand.new()
		Prof.add("bots" if source is BotBrain else "other_sources", Time.get_ticks_usec() - t)
		if holding:
			command = command.held()
		_apply_order(id, command)
		t = Time.get_ticks_usec()
		_move_soldier(entities[id], command, delta)
		Prof.add("soldier_sim", Time.get_ticks_usec() - t)
	if holding:
		_wear_chosen_loadouts(ids)
	_step_wear(ids)
	t = Time.get_ticks_usec()
	_step_fleet(delta)
	Prof.add("vehicles", Time.get_ticks_usec() - t)
	_step_stations(delta, ids)
	t = Time.get_ticks_usec()
	_step_turrets(delta)
	Prof.add("turrets", Time.get_ticks_usec() - t)
	t = Time.get_ticks_usec()
	_step_projectiles(delta)
	Prof.add("projectiles", Time.get_ticks_usec() - t)
	Prof.count("projectiles_live", projectiles.size())
	_step_mines(delta)
	_step_field_gear(ids)
	t = Time.get_ticks_usec()
	if not holding:
		_step_objectives(delta)
	Prof.add("flags", Time.get_ticks_usec() - t)
	_step_fields()
	_step_sensors()
	_step_top_speed(ids)
	Prof.add("tick", Time.get_ticks_usec() - t0)


## Holds everyone still for COUNTDOWN_TICKS from now.
func start_countdown() -> void:
	countdown_end = tick + COUNTDOWN_TICKS


## True while the next tick is still in the start countdown.
func counting_down() -> bool:
	return tick < countdown_end


## Ticks of the start countdown still to run.
func countdown_left() -> int:
	return maxi(countdown_end - tick, 0)


## In the countdown a new loadout is worn at once, wherever you stand.
func _wear_chosen_loadouts(ids: Array) -> void:
	for id: int in ids:
		var who := soldier(id)
		if who != null and not who.dead and who.vehicle_id == 0 and not who.next_loadout.equals(who.loadout):
			who.set_loadout(who.next_loadout)


func _apply_order(id: int, command: PlayerCommand) -> void:
	if command.order == Orders.Kind.NONE:
		return
	if command.order in Orders.TEAM_CALLS or command.order == Orders.Kind.ACK_CALL:
		team_calls.apply(self, soldier(id), command)
		return
	if command.order != Orders.Kind.WAYPOINT:
		ordered.emit(id, command.order, command.order_arg)
		return
	var sender := soldier(id)
	var recipient := soldier(command.order_arg)
	var point := command.order_point
	if over or arena == null or sender == null or sender.dead or recipient == null or recipient.dead:
		return
	if recipient == sender or recipient.team != sender.team or not point.is_finite() or not arena.tactical_bounds().has_point(point):
		return
	if carried_flag(recipient.entity_id) != null:
		return
	var target := Vector3(point.x, arena.surface_at(point.x, point.y), point.y)
	waypoints[recipient.entity_id] = {"by": id, "at": target, "until": tick + WAYPOINT_TICKS}


func _step_waypoints() -> void:
	if not team_calls.by_team.is_empty():
		team_calls.expire(tick, over)
	for id: int in waypoints.keys():
		var order: Dictionary = waypoints[id]
		var who := soldier(id)
		if over or who == null or who.dead or tick >= order.until or who.at().distance_to(order.at) <= WAYPOINT_RANGE or carried_flag(id) != null:
			waypoints.erase(id)


func tactical_orders(team: int) -> Dictionary:
	if bots == null:
		return remote_orders.get(team, {})
	var commander := bots.commander(team)
	return commander.order_locks if commander != null else {}


func tactical_soldier_visible(viewer: Soldier, who: Soldier) -> bool:
	return not who.dead and (who.team == viewer.team or (who.entity_id in sensed[viewer.team] and not who.jamming()))


func tactical_flag_visible(viewer: Soldier, flag: Flag) -> bool:
	if flag.mode == Flag.Mode.GONE:
		return false
	if flag.mode != Flag.Mode.CARRIED:
		return true
	var carrier := soldier(flag.carrier_id)
	return carrier != null and (carrier.team == viewer.team or not carrier.jamming())


func change_occupant(who: Soldier) -> void:
	results.change_occupant(who, tick)
	team_calls.change_occupant(who)
	waypoints.erase(who.entity_id)
	for id: int in waypoints.keys():
		if waypoints[id].by == who.entity_id:
			waypoints.erase(id)


func _move_soldier(who: Soldier, command: PlayerCommand, delta: float) -> void:
	if fleet.pads.is_empty():
		who.simulate(command, delta)
	else:
		fleet.command(who, command, delta)


## Each living soldier's top speed on foot, after the tick so a capture can
## compare against the speeds before it.
func _step_top_speed(ids: Array) -> void:
	if over:
		return
	for id: int in ids:
		var who := entities[id] as Soldier
		if who == null or who.dead or who.vehicle_id != 0:
			continue
		results.raise_best(self, id, MatchResults.Best.TOP_SPEED, who.velocity.length())


func _callout(id: int, kind: MatchResults.Callout, amount := 0.0) -> void:
	if not over and soldier(id) != null:
		callout.emit(id, kind, amount)


## Skiers on the open ground wear the cells under them, each on its own tick
## of WorldState.MARK_TICKS. Rock is too steep to wear.
func _step_wear(ids: Array) -> void:
	if terrain == null or world_state.side == 0:
		return
	for id: int in ids:
		if (tick + id) % WorldState.MARK_TICKS != 0:
			continue
		var who := entities[id] as Soldier
		if who == null or who.dead or who.vehicle_id != 0 or not who.skiing or not who.grounded:
			continue
		if who.floor_normal.y < Soldier.WEAR_STEEPEST or who.horizontal_speed() < who.tuning.wear_min_speed:
			continue
		var at := who.global_position
		if absf(at.y - terrain.height_at(at.x, at.z)) > 0.5:
			continue
		world_state.add_wear(Vector2(at.x, at.z), WorldState.MARK)


func _step_fleet(delta: float) -> void:
	if not fleet.pads.is_empty():
		fleet.step(delta)


## Makes the terrain collision under everything now, before the first tick,
## so the match doesn't start with a hitch.
func prepare_terrain() -> void:
	if terrain != null:
		var ids := entities.keys()
		ids.sort()
		_keep_terrain_collision(ids, false)


## Collision under every soldier, living or dead, and every flag.
func _keep_terrain_collision(ids: Array, next_tick := true) -> void:
	var points := PackedVector3Array()
	var speeds := PackedFloat32Array()
	for id: int in ids:
		var body := entities[id] as Node3D
		if body is Soldier:
			points.append(body.global_position)
			speeds.append((body as Soldier).velocity.length())
	for team: int in flags:
		points.append(flags[team].global_position)
		# A frozen flag reports the jump it was moved by as a speed.
		speeds.append(0.0 if flags[team].freeze else flags[team].linear_velocity.length())
	for hull: Vehicle in fleet.hulls.values():
		if not hull.empty() or hull.velocity.length_squared() > 0.1:
			points.append(hull.position)
			speeds.append(hull.velocity.length())
	terrain.keep_collision_near(points, speeds, next_tick)


## The first thing in the world on the segment from a to b, from the physics
## world and the terrain's heights, as intersect_ray() gives it. The terrain
## has no collider.
func world_ray(a: Vector3, b: Vector3, mask: int, exclude: Array[RID] = []) -> Dictionary:
	var t := Time.get_ticks_usec() if Prof.on else 0
	var query := PhysicsRayQueryParameters3D.create(a, b, mask, exclude)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if Prof.on:
		Prof.count("intersect_ray")
		Prof.add("ray_physics", Time.get_ticks_usec() - t)
		t = Time.get_ticks_usec()
	if terrain != null and mask & WORLD_LAYER:
		var ground := terrain.raycast(a, b)
		if Prof.on:
			Prof.count("terrain_raycast")
			Prof.add("ray_terrain", Time.get_ticks_usec() - t)
		if not ground.is_empty() and (hit.is_empty() or a.distance_squared_to(ground.position) < a.distance_squared_to(hit.position)):
			ground["collider"] = null
			return ground
	return hit


## True if nothing in the world is between a and b.
func line_clear(a: Vector3, b: Vector3) -> bool:
	return world_ray(a, b, WORLD_LAYER).is_empty()


## Puts a team's flag on its stand. stand is the spot a capturing carrier has to
## touch, and the flag rests above it.
func add_flag(team: int, stand: Vector3, rest: Vector3) -> Flag:
	var flag := Flag.new()
	flag.entity_id = next_id
	next_id += 1
	flag.team = team
	flag.home = rest
	flag.position = rest
	add_child(flag)
	flags[team] = flag
	stands[team] = stand
	return flag


## Puts Haul's neutral pod at its site, `rest` being its middle, and a drop
## site for each team.
func add_pod(rest: Vector3, team_drops: Array[Vector3]) -> Flag:
	var pod := Flag.new()
	pod.entity_id = next_id
	next_id += 1
	pod.team = Flag.NEUTRAL
	pod.home = rest
	pod.position = rest
	add_child(pod)
	flags[Flag.NEUTRAL] = pod
	for team in team_drops.size():
		drops[team] = team_drops[team]
		_add_drop_look(team, team_drops[team])
	return pod


## A drop's look, no part of the sim: a pad in the team's colour round the
## spot a carrier touches, a short glowing post and its name.
func _add_drop_look(team: int, at: Vector3) -> void:
	var look := Node3D.new()
	look.name = "Drop%d" % team
	look.position = at + Vector3.DOWN * 0.5
	add_child(look)
	var pad := CylinderMesh.new()
	pad.top_radius = settings.stand_touch_range + 0.6
	pad.bottom_radius = pad.top_radius + 0.3
	pad.height = 0.2
	pad.radial_segments = 16
	var base := MeshInstance3D.new()
	base.mesh = pad
	base.position.y = 0.1
	base.material_override = Cel.material(Palette.team(team))
	look.add_child(base)
	var post := CylinderMesh.new()
	post.top_radius = 0.2
	post.bottom_radius = 0.35
	post.height = 5.0
	post.radial_segments = 6
	var glow := MeshInstance3D.new()
	glow.mesh = post
	glow.position.y = 2.7
	glow.material_override = Cel.glow(Palette.team(team))
	look.add_child(glow)


## True in a Haul match.
func haul() -> bool:
	return flags.has(Flag.NEUTRAL)


## Haul's pod, or null.
func pod() -> Flag:
	return flags.get(Flag.NEUTRAL)


## The flag a team tries to carry: the pod in Haul, else the other team's.
func cargo_for(team: int) -> Flag:
	return flags.get(Flag.NEUTRAL, flags.get(1 - team))


## Where a team's carrier goes to score: the other team's drop in Haul, else
## its own stand. INF if there's none.
func score_point(team: int) -> Vector3:
	if haul():
		return drops.get(1 - team, Vector3.INF)
	return stands.get(team, Vector3.INF)


## Puts an inventory station for a team with its pad's foot at a point. An
## open Cairn Dray's has its hull_id.
func add_station(team: int, at: Vector3, asset_id := 0, control_index := -1, hull_id := 0, mode := InventoryStation.Mode.COMBINED) -> InventoryStation:
	var station := InventoryStation.new()
	station.entity_id = next_id
	next_id += 1
	station.team = team
	station.mode = mode
	station.asset_id = asset_id
	station.control_index = control_index
	station.hull_id = hull_id
	station.position = at
	add_child(station)
	stations[station.entity_id] = station
	if team == InventoryStation.NEUTRAL:
		neutral_station = station
		neutral_supply_at = at
	return station


func remove_station(id: int) -> void:
	var station: InventoryStation = stations.get(id)
	if station == null:
		return
	stations.erase(id)
	remove_child(station)
	station.queue_free()


## The working station a soldier is standing on, or null. Stations are off
## while their team has no power.
func station_under(who: Soldier) -> InventoryStation:
	for station: InventoryStation in stations.values():
		if station.mode != InventoryStation.Mode.REFILL and station.team == who.team and station.holds(who) and station_working(station):
			return station
	return null


## Puts a base asset of a kind (BaseAsset.Kind) for a team with its foot at a
## point, facing a yaw in radians.
func add_asset(team: int, kind: BaseAsset.Kind, at: Vector3, facing := 0.0, deployed := false) -> BaseAsset:
	var made := BaseAsset.make(kind, team)
	made.entity_id = next_id
	next_id += 1
	made.position = at
	made.facing = facing
	if deployed:
		made.aim_yaw = facing
	made.deployed = deployed
	add_child(made)
	_track_asset(made)
	if kind == BaseAsset.Kind.GENERATOR and not generators.has(team):
		generators[team] = made
	return made


func _track_asset(machine: BaseAsset) -> void:
	assets[machine.entity_id] = machine
	match machine.kind:
		BaseAsset.Kind.SUPPLY_CACHE, BaseAsset.Kind.JUMP_PAD, BaseAsset.Kind.BARRICADE:
			field_gear[machine.entity_id] = machine


func _remove_asset(machine: BaseAsset) -> void:
	assets.erase(machine.entity_id)
	field_gear.erase(machine.entity_id)
	remove_child(machine)
	machine.queue_free()


func asset_powered(machine: BaseAsset) -> bool:
	return machine.deployed or powered(machine.team)


func station_working(station: InventoryStation) -> bool:
	if station.team == InventoryStation.NEUTRAL:
		return station.control_index < 0 or station_team(station) >= 0
	if station.hull_id != 0:
		# A Dray carries its own power, like a deployed station.
		var hull: Vehicle = fleet.hulls.get(station.hull_id)
		return hull != null and hull.open()
	if station.asset_id == 0:
		return powered(station.team)
	var machine := asset(station.asset_id)
	return machine != null and not machine.destroyed


func station_team(station: InventoryStation) -> int:
	if station.control_index < 0:
		return station.team
	if station.control_index >= hold_points.size():
		return InventoryStation.NEUTRAL
	var point := hold_points[station.control_index]
	return InventoryStation.NEUTRAL if point.contested else point.owning_team


func deploy_count(team: int, kind: BaseAsset.Kind) -> int:
	var count := 0
	for machine: BaseAsset in assets.values():
		if machine.deployed and machine.team == team and machine.kind == kind:
			count += 1
	return count


## Bots and players waiting to respawn still occupy team slots.
func team_size(team: int) -> int:
	var roster_size := 0
	for who: Soldier in entities.values():
		if who.team == team:
			roster_size += 1
	return roster_size


func deploy_clear(at: Vector3) -> bool:
	for stand: Vector3 in stands.values():
		if stand.distance_to(at) < DEPLOY_SPACING:
			return false
	for machine: BaseAsset in assets.values():
		if machine.position.distance_to(at) < DEPLOY_SPACING:
			return false
	for station: InventoryStation in stations.values():
		if station.asset_id == 0 and station.position.distance_to(at) < DEPLOY_SPACING:
			return false
	return true


func deploy(who: Soldier, pack: Pack) -> void:
	if not who.deploy_ready:
		deploy_result.emit(who.entity_id, "Pack empty")
		return
	if deploy_count(who.team, pack.deploy_kind) >= pack.deploy_limit(team_size(who.team)):
		deploy_result.emit(who.entity_id, "Team limit reached")
		return
	var at := _deploy_ground(who, pack.deploy_kind)
	if at == Vector3.INF:
		deploy_result.emit(who.entity_id, "Stand on clear, level ground to deploy")
		return
	var machine := add_asset(who.team, pack.deploy_kind, at, who.yaw, true)
	if machine.kind == BaseAsset.Kind.STATION:
		add_station(who.team, at, machine.entity_id)
	who.deploy_ready = false
	deploy_result.emit(who.entity_id, "%s deployed" % BaseAsset.NAMES[machine.kind])


func launch_from_pad(who: Soldier) -> void:
	for id: int in field_gear:
		var machine := field_gear[id]
		if machine.kind != BaseAsset.Kind.JUMP_PAD or machine.destroyed or machine.team != who.team:
			continue
		var offset := who.position - machine.position
		if absf(offset.y) > 0.4 or Vector2(offset.x, offset.z).length_squared() > machine.radius() ** 2:
			continue
		var forward := BaseAsset.direction(machine.facing, 0.0)
		who.velocity += forward * maxf(JUMP_PAD_FORWARD - who.velocity.dot(forward), 0.0)
		who.velocity.y = maxf(who.velocity.y, JUMP_PAD_LIFT)
		who.grounded = false
		who.skiing = false
		return


func _step_field_gear(ids: Array) -> void:
	for id: int in field_gear.keys():
		var machine := field_gear[id]
		if not machine.destroyed and machine.kind == BaseAsset.Kind.SUPPLY_CACHE:
			_supply_cache(machine, ids)
		if machine.destroyed or (machine.kind == BaseAsset.Kind.SUPPLY_CACHE and machine.cache_charges == 0):
			_remove_asset(machine)


func _supply_cache(machine: BaseAsset, ids: Array) -> void:
	var visitors: Array[int] = []
	for id: int in ids:
		var who := soldier(id)
		if who.team != machine.team or who.dead or who.vehicle_id != 0 or not who.grounded:
			continue
		if who.position.distance_squared_to(machine.position) > CACHE_RANGE ** 2:
			continue
		if not world_ray(machine.centre(), who.centre(), WORLD_LAYER | COVER_LAYER).is_empty():
			continue
		visitors.append(id)
		if machine.cache_visitors.has(id):
			continue
		var supplied := false
		for slot in who.weapons.size():
			var full := who.max_ammo(slot)
			var rounds := mini(full - who.ammo[slot], ceili(full * CACHE_AMMO_SHARE))
			if rounds > 0:
				who.ammo[slot] += rounds
				supplied = true
		if supplied:
			machine.cache_charges -= 1
			resupplied.emit(id)
			if machine.cache_charges == 0:
				break
	machine.cache_visitors = visitors


func _deploy_ground(who: Soldier, kind: BaseAsset.Kind) -> Vector3:
	if not who.grounded or who.horizontal_speed() > DEPLOY_SPEED:
		return Vector3.INF
	var ahead := BaseAsset.direction(who.yaw, 0.0)
	var at := who.position + ahead * DEPLOY_DISTANCE
	var ground := world_ray(at + Vector3.UP * 1.4, at + Vector3.DOWN * 1.4, WORLD_LAYER)
	if ground.is_empty() or ground.normal.y < 0.94:
		return Vector3.INF
	at = ground.position
	if not deploy_clear(at) or not line_clear(who.eye_transform().origin, at + Vector3.UP * 0.25):
		return Vector3.INF
	var barricade := kind == BaseAsset.Kind.BARRICADE
	var rotation := Basis(Vector3.UP, who.yaw) if barricade else Basis.IDENTITY
	var radius := BaseAsset.RADIUS[kind]
	var offsets: Array[Vector3] = [Vector3.FORWARD * radius, Vector3.BACK * radius, Vector3.LEFT * radius, Vector3.RIGHT * radius]
	if barricade:
		var half := BaseAsset.BARRICADE_SIZE * 0.5
		offsets = [
			Vector3(-half.x, 0.0, -half.z), Vector3(-half.x, 0.0, half.z),
			Vector3(half.x, 0.0, -half.z), Vector3(half.x, 0.0, half.z),
		]
	for offset in offsets:
		var rim := at + rotation * offset
		var support := world_ray(rim + Vector3.UP * 0.45, rim + Vector3.DOWN * 0.45, WORLD_LAYER)
		if support.is_empty() or support.normal.y < 0.94:
			return Vector3.INF
	var height := maxf(BaseAsset.HEIGHT[kind], 0.9)
	var query := PhysicsShapeQueryParameters3D.new()
	var clearance := 0.45
	if barricade:
		var box := BoxShape3D.new()
		box.size = BaseAsset.BARRICADE_SIZE
		query.shape = box
		clearance = 0.08
	else:
		var cylinder := CylinderShape3D.new()
		cylinder.radius = radius
		cylinder.height = height
		query.shape = cylinder
	query.transform = Transform3D(rotation, at + Vector3.UP * (clearance + height * 0.5))
	query.collision_mask = WORLD_LAYER | SOLDIER_LAYER | ASSET_LAYER | Vehicle.HULL_LAYER | enemy_fields(who.team) | field_layer(who.team)
	if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
		return Vector3.INF
	return at


## The physics layer bit a team's force fields are on.
static func field_layer(team: int) -> int:
	return FIELD_LAYER << team


## The layers that block a team's soldiers and shots besides the world: the
## other team's force fields. None for -1, a team not known.
static func enemy_fields(team: int) -> int:
	return field_layer(1 - team) if team == 0 or team == 1 else 0


## Puts a force field for a team with its box's middle at a point, on while
## the team has power.
func add_field(team: int, at: Vector3, size: Vector3) -> ForceField:
	var made := ForceField.new()
	made.entity_id = next_id
	next_id += 1
	made.team = team
	made.position = at
	made.size = size
	made.on = powered(team)
	add_child(made)
	fields[made.entity_id] = made
	return made


## Each force field on while its team has power and off without. A change
## takes effect in the next tick's physics.
func _step_fields() -> void:
	for id: int in fields:
		var field := fields[id]
		var want := powered(field.team)
		if field.on != want:
			field.set_on(want)
			if not want:
				_wake_flags_on(field)



## Wakes dropped flags resting on a field that just went off so they fall.
func _wake_flags_on(field: ForceField) -> void:
	for team: int in flags:
		var each := flags[team]
		if each.mode == Flag.Mode.DROPPED and field.touches(each.global_position, 3.0):
			each.sleeping = false


func asset(id: int) -> BaseAsset:
	return assets.get(id)


## The team's generator, or null if it has none.
func generator(team: int) -> BaseAsset:
	return generators.get(team)


## True while the team's generator isn't destroyed, or if it has none.
func powered(team: int) -> bool:
	var made := generator(team)
	return made == null or not made.destroyed


## Takes health off an asset and destroys it at 0. Teams can clear their own
## barricades.
## team is the attacker's team, used when the attacker is gone.
func damage_asset(target: BaseAsset, amount: float, attacker_id: int, team: int, from: Vector3) -> void:
	if target.destroyed or amount <= 0.0:
		return
	var attacker := soldier(attacker_id)
	if attacker != null:
		team = attacker.team
	if team == target.team and target.kind != BaseAsset.Kind.BARRICADE:
		return
	target.health = maxf(target.health - amount, 0.0)
	asset_damaged.emit(target.entity_id, attacker_id, amount, from)
	if target.health <= 0.0:
		target.destroyed = true
		asset_destroyed.emit(target.entity_id, attacker_id, target.centre())
		if target.kind == BaseAsset.Kind.GENERATOR:
			power_lost.emit(target.team)


## The team of a soldier or asset by its entity id, or -1.
func team_of(id: int) -> int:
	var who := soldier(id)
	if who != null:
		return who.team
	var machine := asset(id)
	return machine.team if machine != null else -1


## Each working turret with power turns towards the nearest enemy it can see
## within range, leading it, and fires once its aim is close. It looks round
## every LOOK_TICKS ticks, each turret on its own tick, with up to LOOK_RAYS
## rays, and keeps its target between looks while it's alive and in range.
func _step_turrets(delta: float) -> void:
	if assets.is_empty():
		return
	var w := Weapon.all[Weapon.TURRET]
	var ids := assets.keys()
	ids.sort()
	for id: int in ids:
		var turret := assets[id]
		if turret.kind != BaseAsset.Kind.TURRET:
			continue
		if turret.destroyed or not asset_powered(turret):
			turret.target_id = 0
			continue
		turret.cooldown = maxf(turret.cooldown - delta, 0.0)
		var pivot := turret.pivot()
		if (tick + id) % BaseAsset.LOOK_TICKS == 0:
			turret.target_id = _turret_target(turret, pivot)
		var target := soldier(turret.target_id)
		if target != null and (target.dead or target.centre().distance_to(pivot) > BaseAsset.TURRET_RANGE or not turret.guards(target.centre())):
			target = null
		if target == null:
			turret.target_id = 0
			turret.turn_towards(turret.facing, 0.0, BaseAsset.TURN_RATE * delta)
			continue
		var fall := target.tuning.gravity if not target.grounded and not target.jetting else 0.0
		var to := BotCombat.lead(pivot, Vector3.ZERO, target.centre(), target.velocity, fall, w) - pivot
		var want_yaw := atan2(-to.x, -to.z)
		var want_pitch := clampf(atan2(to.y, Vector2(to.x, to.z).length()), BaseAsset.PITCH_MIN, BaseAsset.PITCH_MAX)
		turret.turn_towards(want_yaw, want_pitch, BaseAsset.TURN_RATE * delta)
		var error := BaseAsset.direction(turret.aim_yaw, turret.aim_pitch).angle_to(BaseAsset.direction(want_yaw, want_pitch))
		if turret.cooldown <= 0.0 and error < BaseAsset.FIRE_CONE:
			_turret_fire(turret, pivot, w)


## The nearest living enemy it guards (BaseAsset.guards()) within a turret's range with a clear line from its
## swivel point, trying the nearest LOOK_RAYS, or 0. Walls and ground block
## the line.
func _turret_target(turret: BaseAsset, pivot: Vector3) -> int:
	var near: Array = []
	var ids := entities.keys()
	ids.sort()
	for id: int in ids:
		var other := soldier(id)
		if other == null or other.dead or other.team == turret.team or not turret.guards(other.centre()):
			continue
		var distance := other.centre().distance_to(pivot)
		if distance <= BaseAsset.TURRET_RANGE:
			near.append([distance, id])
	near.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0] or (x[0] == y[0] and x[1] < y[1]))
	var blocks := WORLD_LAYER
	for k in mini(near.size(), BaseAsset.LOOK_RAYS):
		var id: int = near[k][1]
		if Prof.on:
			Prof.count("ray_by_turret")
		var at := soldier(id).centre()
		if not smoke_blocks(pivot, at) and world_ray(pivot, at, blocks).is_empty():
			return id
	return 0


## A turret's shot along its aim from its swivel point, with the turret's id
## as the shooter and its team.
func _turret_fire(turret: BaseAsset, pivot: Vector3, w: Weapon) -> void:
	var dir := BaseAsset.direction(turret.aim_yaw, turret.aim_pitch)
	var shot := Projectile.new()
	shot.id = next_id
	next_id += 1
	shot.weapon = w.slot
	shot.shooter = turret.entity_id
	shot.team = turret.team
	shot.position = pivot
	shot.velocity = dir * w.speed
	shot.damage = BaseAsset.TURRET_DAMAGE
	shot.muzzle_offset = dir * BaseAsset.BARREL
	projectiles.append(shot)
	turret.cooldown = BaseAsset.TURRET_FIRE_INTERVAL
	turret_fired.emit(turret.entity_id)


## Fills sensed: each team's working sensors with power see living enemies
## within SENSOR_RANGE of their top, except ones with a jammer on.
func _step_sensors() -> void:
	sensed[0] = PackedInt32Array()
	sensed[1] = PackedInt32Array()
	if assets.is_empty():
		return
	var tops: Array = [[], []]
	var asset_ids := assets.keys()
	asset_ids.sort()
	for id: int in asset_ids:
		var sensor := assets[id]
		if sensor.kind == BaseAsset.Kind.SENSOR and not sensor.destroyed and (sensor.team == 0 or sensor.team == 1) and asset_powered(sensor):
			tops[sensor.team].append(sensor.global_position + Vector3.UP * sensor.height())
	if tops[0].is_empty() and tops[1].is_empty():
		return
	var ids := entities.keys()
	ids.sort()
	for id: int in ids:
		var other := soldier(id)
		if other == null or other.dead or other.jamming() or (other.team != 0 and other.team != 1):
			continue
		var team := 1 - other.team
		for top: Vector3 in tops[team]:
			if top.distance_to(other.centre()) <= BaseAsset.SENSOR_RANGE:
				sensed[team].append(id)
				break


## Puts health back on an asset. A destroyed one works again once it's full.
func repair_asset(target: BaseAsset, amount: float, by: int) -> void:
	target.health = minf(target.health + amount, target.max_health())
	if target.destroyed and target.health >= target.max_health():
		target.destroyed = false
		results.add(self, by, MatchResults.Stat.REPAIRS)
		asset_repaired.emit(target.entity_id, by)
		if target.kind == BaseAsset.Kind.GENERATOR:
			power_back.emit(target.team)


## Each pad counts down its cooldowns and serves the soldiers on it.
## Unpowered pads forget who's on them so they can serve again when power is back.
func _step_stations(delta: float, ids: Array) -> void:
	if stations.is_empty():
		return
	var station_ids := stations.keys()
	station_ids.sort()
	for station_id: int in station_ids:
		var station := stations[station_id]
		var waiting := station.cooldowns.keys()
		waiting.sort()
		for id: int in waiting:
			station.cooldowns[id] -= delta
			if station.cooldowns[id] <= 0.0:
				station.cooldowns.erase(id)
		if not station_working(station):
			station.on.clear()
			continue
		var allowed_team := station_team(station)
		var now: Array[int] = []
		for id: int in ids:
			var who := soldier(id)
			if who != null and (allowed_team == InventoryStation.NEUTRAL or allowed_team == who.team) and station.holds(who):
				now.append(id)
		for id in now:
			var who := soldier(id)
			var entered := not station.on.has(id)
			if station.team == InventoryStation.NEUTRAL:
				if entered and not station.cooldowns.has(id):
					_refill_ammo(station, who)
				continue
			if station.mode == InventoryStation.Mode.REFILL:
				who.health = minf(who.tuning.health_max, who.health + InventoryStation.BASE_HEAL_PER_SECOND * delta)
				if entered and not station.cooldowns.has(id):
					_refill_supplies(station, who)
				continue
			if entered:
				station_entered.emit(station_id, id)
			var changed := not who.next_loadout.equals(who.loadout)
			if station.mode == InventoryStation.Mode.INVENTORY:
				if changed:
					who.set_loadout(who.next_loadout, true)
					station_used.emit(station_id, id)
				continue
			if changed or (entered and not station.cooldowns.has(id)):
				if changed:
					# During the cooldown a change keeps what was left, so
					# swapping loadouts can't refill.
					who.set_loadout(who.next_loadout, station.cooldowns.has(id))
				else:
					who.restock()
				station.cooldowns[id] = InventoryStation.COOLDOWN
				station_used.emit(station_id, id)
			if station.asset_id == 0 and station.hull_id == 0:
				who.health = minf(who.tuning.health_max, who.health + InventoryStation.BASE_HEAL_PER_SECOND * delta)
		station.on = now


## Restocks a base refill pad's supplies and gives the same feedback as a
## midfield ammo pad.
func _refill_supplies(station: InventoryStation, who: Soldier) -> void:
	var needs_stock := not who.deploy_ready or who.grenades < Pack.scaled(who.loadout.grenades, who.loadout.pack) \
		or who.mines < Pack.scaled(who.loadout.mines, who.loadout.pack)
	for slot in who.weapons.size():
		if who.ammo[slot] < who.max_ammo(slot):
			needs_stock = true
			break
	if needs_stock:
		who.restock()
		station.cooldowns[who.entity_id] = InventoryStation.COOLDOWN
		resupplied.emit(who.entity_id)
		station_used.emit(station.entity_id, who.entity_id)


func _refill_ammo(station: InventoryStation, who: Soldier) -> void:
	var refilled := false
	for slot in who.weapons.size():
		var full := who.max_ammo(slot)
		if who.ammo[slot] < full:
			who.ammo[slot] = full
			refilled = true
	if refilled:
		station.cooldowns[who.entity_id] = InventoryStation.AMMO_COOLDOWN
		resupplied.emit(who.entity_id)
		station_used.emit(station.entity_id, who.entity_id)


## Starts the match clock again with the time limit in the settings.
func start_clock() -> void:
	time_left = settings.time_limit
	overtime = false


func carried_flag(soldier_id: int) -> Flag:
	for team in flags:
		var flag := flags[team]
		if flag.mode == Flag.Mode.CARRIED and flag.carrier_id == soldier_id:
			return flag
	return null


func _touching(who: Soldier, point: Vector3, reach: float) -> bool:
	return not who.dead and who.vehicle_id == 0 and who.distance_to_body(point) <= reach


## True for a soldier in a Shoal Skiff's rear seat, who can catch and pass
## a flag without getting out.
func catches_aboard(who: Soldier) -> bool:
	if who.vehicle_id == 0 or who.vehicle_seat < 1:
		return false
	var hull: Vehicle = fleet.hulls.get(who.vehicle_id)
	return hull != null and hull.kind == Vehicle.Kind.SKIFF


func _at_capture_stand(who: Soldier) -> bool:
	return stands.has(who.team) and _touching(who, stands[who.team], settings.stand_touch_range)


## A carrier at its stand is waiting for its own flag before it can score.
func awaiting_flag_return(who: Soldier) -> bool:
	var own: Flag = flags.get(who.team)
	return not over and own != null and own.mode != Flag.Mode.HOME and _at_capture_stand(who) and carried_flag(who.entity_id) != null


func add_hold_point(at: Vector3) -> void:
	var point := HoldPoint.new()
	point.arena = arena
	point.letter = String.chr(65 + hold_points.size())
	point.position = at
	point.spot = at
	add_child(point)
	hold_points.append(point)


func _step_objectives(delta: float) -> void:
	if hold_points.is_empty():
		_step_flags(delta)
		return
	if over:
		return
	for point in hold_points:
		var sides := 0
		for who: Soldier in entities.values():
			if who.dead or who.vehicle_id != 0:
				continue
			if HoldPoint.contains(who.at(), point.spot):
				sides |= 1 << who.team
				if sides == 3:
					break
		var scored := point.advance(delta, sides)
		if scored >= 0:
			scores[scored] += 1
	_step_clock(delta)


func _step_flags(delta: float) -> void:
	if over or flags.is_empty():
		return
	var ids := entities.keys()
	ids.sort()
	var teams := flags.keys()
	teams.sort()
	for team: int in teams:
		var flag := flags[team]
		match flag.mode:
			Flag.Mode.CARRIED:
				var carrier := soldier(flag.carrier_id)
				if carrier == null or carrier.dead:
					_drop_flag(flag, carrier)
				else:
					flag.hold_on(carrier)
			Flag.Mode.TOWED:
				_step_tow(flag, delta)
			Flag.Mode.GONE:
				flag.return_in -= delta
				if flag.return_in <= 0.0:
					flag.send_home()
				continue
			Flag.Mode.DROPPED:
				flag.return_in -= delta
				flag.hook_lock = maxf(flag.hook_lock - delta, 0.0)
				if flag.passer_id != 0:
					flag.flight_age += delta
					if flag.flight_age >= Flag.CATCH_WINDOW:
						# Nobody caught it, so it's a dropped flag from here.
						var by := flag.passer_id
						flag.passer_id = 0
						flag_dropped.emit(flag.team, by)
				if flag.return_in <= 0.0 or flag.global_position.y < -200.0:
					_return_flag(flag, 0)
		if flag.mode == Flag.Mode.CARRIED:
			continue
		# Touching it: enemies take it, its own team sends it home if it's lying
		# about or towed. A pass in flight reaches further and its thrower waits
		# a moment. An enemy taking a towed flag lifts it off the hook. Anyone
		# takes the pod, and only the thrower's team catches a pass of it.
		var flying := flag.in_flight()
		var catchers := team_of(flag.passer_id) if flag.is_pod() else -2
		var reach := settings.flag_home_touch_range if flag.mode == Flag.Mode.HOME else settings.flag_touch_range
		if flying:
			reach = maxf(reach, Flag.CATCH_RANGE)
		elif in_bed(flag):
			# Up in a Dray's bed it's taken from beside the cart.
			reach += Flag.BED_REACH
		for id: int in ids:
			var who := soldier(id)
			if who == null:
				continue
			# A Skiff's rear seat only catches passes.
			if flying and not who.dead and catches_aboard(who) and id != flag.passer_id and who.team != flag.team \
					and (catchers == -2 or who.team == catchers) and who.distance_to_body(flag.global_position) <= reach:
				_catch_flag(flag, who)
				break
			if not _touching(who, flag.global_position, reach):
				continue
			if flying and id == flag.passer_id and flag.flight_age < Flag.RECATCH_LOCK:
				continue
			if who.team != flag.team:
				if flying and id != flag.passer_id and (catchers == -2 or who.team == catchers):
					_catch_flag(flag, who)
				else:
					_take_flag(flag, who)
				break
			elif flag.mode == Flag.Mode.DROPPED or flag.mode == Flag.Mode.TOWED:
				_return_flag(flag, who.entity_id)
				break
		if flag.mode == Flag.Mode.DROPPED or (flag.mode == Flag.Mode.HOME and flag.is_pod()):
			_try_hook(flag)
	# A carrier touching its own stand scores if its own flag is home. The
	# pod's carrier scores at the other team's drop.
	for team: int in teams:
		var flag := flags[team]
		if flag.mode != Flag.Mode.CARRIED:
			continue
		var carrier := soldier(flag.carrier_id)
		if flag.is_pod():
			var drop: Vector3 = drops.get(1 - carrier.team, Vector3.INF)
			if drop.is_finite() and _touching(carrier, drop, settings.stand_touch_range):
				_capture(flag, carrier)
				if over:
					return
			continue
		var own: Flag = flags.get(carrier.team)
		if own == null or own.mode != Flag.Mode.HOME:
			continue
		if _at_capture_stand(carrier):
			_capture(flag, carrier)
			if over:
				return
	_step_clock(delta)


func _step_clock(delta: float) -> void:
	time_left = maxf(time_left - delta, 0.0)
	if time_left > 0.0:
		return
	if overtime:
		_end(-1)
	elif scores[0] == scores[1] and settings.overtime and hold_points.is_empty():
		overtime = true
		time_left = OVERTIME_SECONDS
		overtime_started.emit()
	else:
		_end(-1 if scores[0] == scores[1] else (0 if scores[0] > scores[1] else 1))


func _take_flag(flag: Flag, who: Soldier) -> void:
	if flag.mode == Flag.Mode.HOME:
		results.runs[flag.team] = tick
	elif flag.in_flight() and team_of(flag.passer_id) != who.team:
		_callout(who.entity_id, MatchResults.Callout.INTERCEPT)
	flag.tow_id = 0
	flag.tow_velocity = Vector3.ZERO
	flag.mode = Flag.Mode.CARRIED
	flag.carrier_id = who.entity_id
	flag.return_in = 0.0
	flag.passer_id = 0
	flag.flight_age = 0.0
	flag.hold_on(who)
	results.add(self, who.entity_id, MatchResults.Stat.GRABS)
	flag_taken.emit(flag.team, who.entity_id)


## Pass pressed by a carrier. Next to a teammate (within Flag.SWAP_RANGE and
## in front) it goes straight to the nearest one, otherwise it's thrown where
## the carrier looks.
func pass_flag(who: Soldier) -> void:
	var flag := carried_flag(who.entity_id)
	if over or flag == null or who.dead or (who.vehicle_id != 0 and not catches_aboard(who)):
		return
	var mate := _swap_mate(who) if who.vehicle_id == 0 else null
	if mate != null:
		flag.carrier_id = mate.entity_id
		flag.hold_on(mate)
		_credit_pass(flag, who.entity_id, mate.entity_id)
		return
	var basis := Basis(Vector3.UP, who.yaw)
	var where := Transform3D(basis, who.global_position + Vector3.UP * Flag.RELEASE_HEIGHT)
	var velocity := Flag.pass_velocity(who.yaw, who.pitch, who.velocity)
	# End over end, the same every time.
	flag.throw(where, velocity, basis * Vector3(-4.0, 0.0, 0.0), settings.flag_return_time, who.entity_id)
	results.throws[flag.team] = where.origin
	flag_passed.emit(flag.team, who.entity_id, 0)


func _swap_mate(who: Soldier) -> Soldier:
	var ahead := Basis(Vector3.UP, who.yaw) * Vector3.FORWARD
	var best: Soldier = null
	var best_distance := Flag.SWAP_RANGE
	var ids := entities.keys()
	ids.sort()
	for id: int in ids:
		var mate := soldier(id)
		if mate == null or mate == who or mate.team != who.team or mate.dead or mate.vehicle_id != 0:
			continue
		var to := mate.global_position - who.global_position
		var distance := to.length()
		if distance <= best_distance and Vector3(to.x, 0.0, to.z).dot(ahead) > 0.0:
			best = mate
			best_distance = distance
	return best


## A teammate caught a pass in flight.
func _catch_flag(flag: Flag, who: Soldier) -> void:
	var by := flag.passer_id
	flag.mode = Flag.Mode.CARRIED
	flag.carrier_id = who.entity_id
	flag.return_in = 0.0
	flag.passer_id = 0
	flag.flight_age = 0.0
	flag.freeze = true
	flag.hold_on(who)
	if results.throws.has(flag.team):
		results.raise_best(self, by, MatchResults.Best.LONGEST_PASS, who.global_position.distance_to(results.throws[flag.team]))
	_credit_pass(flag, by, who.entity_id)


func _credit_pass(flag: Flag, by: int, to: int) -> void:
	results.add(self, by, MatchResults.Stat.PASSES)
	flag.assist_by = by
	flag.assist_to = to
	flag.assist_until = tick + Flag.ASSIST_TICKS
	flag_passed.emit(flag.team, by, to)


## The carrier lets go where it is, with its velocity.
func _drop_flag(flag: Flag, carrier: Soldier) -> void:
	var by := flag.carrier_id
	var spin := Vector3(rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0))
	flag.drop(carrier.velocity if carrier != null else Vector3.ZERO, spin, settings.flag_return_time)
	flag_dropped.emit(flag.team, by)


func _towing() -> bool:
	for team: int in flags:
		if flags[team].mode == Flag.Mode.TOWED:
			return true
	return false


## True if a hull kind can hook a flag, or Haul's pod if pod. A Cairn Dray
## carries the pod in its bed.
static func can_tow(kind: int, pod: bool) -> bool:
	return kind in [Vehicle.Kind.BIKE, Vehicle.Kind.TRANSPORT, Vehicle.Kind.SKIFF] or (pod and kind in [Vehicle.Kind.TANK, Vehicle.Kind.DRAY])


## True for a flag riding in a Cairn Dray's bed.
func in_bed(flag: Flag) -> bool:
	if flag.mode != Flag.Mode.TOWED:
		return false
	var hull: Vehicle = fleet.hulls.get(flag.tow_id)
	return hull != null and hull.kind == Vehicle.Kind.DRAY


## The flag a hull is towing, or null.
func towed_by(hull_id: int) -> Flag:
	for team: int in flags:
		var flag := flags[team]
		if flag.mode == Flag.Mode.TOWED and flag.tow_id == hull_id:
			return flag
	return null


## The driver of an enemy Tern Sled, Morrow Ferry or Shoal Skiff that comes
## within Flag.HOOK_RANGE of a dropped flag hooks it, a pass in flight
## included. A Basalt Crawler hooks Haul's pod but not a flag, and a folded
## Cairn Dray loads the pod into its bed, from its site too. A carrier can't
## board, so a carrier puts it on the hook by passing to a hull.
func _try_hook(flag: Flag) -> void:
	if flag.hook_lock > 0.0 or fleet.hulls.is_empty():
		return
	var at := flag.global_position
	var ids := fleet.hulls.keys()
	ids.sort()
	for id: int in ids:
		var hull: Vehicle = fleet.hulls[id]
		if not Match.can_tow(hull.kind, flag.is_pod()):
			continue
		if hull.team == flag.team or hull.crew[0] == 0 or towed_by(id) != null or hull.parked():
			continue
		if flag.mode == Flag.Mode.HOME and hull.kind != Vehicle.Kind.DRAY:
			continue
		# A pass thrown from a Skiff's rear seat doesn't go on its own hook.
		if flag.passer_id != 0 and hull.crew.has(flag.passer_id):
			continue
		if hull.distance_to_body(at) <= Flag.HOOK_RANGE:
			if flag.mode == Flag.Mode.HOME:
				results.runs[flag.team] = tick
			flag.hook(id)
			flag_taken.emit(flag.team, hull.crew[0])
			return


## Swings a towed flag behind its hull. It comes off if the hull is gone or
## has no driver, though in a Dray's bed it stays put with nobody aboard.
func _step_tow(flag: Flag, delta: float) -> void:
	var hull: Vehicle = fleet.hulls.get(flag.tow_id)
	if hull == null or (hull.crew[0] == 0 and hull.kind != Vehicle.Kind.DRAY):
		_unhook(flag)
		return
	flag.tow_damage = maxf(flag.tow_damage - Flag.KNOCK_DRAIN * delta, 0.0)
	if hull.kind == Vehicle.Kind.DRAY:
		flag.ride_bed(hull)
		return
	var hitch := Flag.hitch(hull)
	var was := flag.global_transform
	var ground := _ground_height.bind(maxf(hitch.y, was.origin.y) + 4.0)
	if hull.hovers():
		# Behind a Skiff it skims over the water.
		ground = func(x: float, z: float) -> float: return maxf(_ground_height(x, z, maxf(hitch.y, was.origin.y) + 4.0), world_state.water_level_at(Vector3(x, 0.0, z)))
	flag.swing(hitch, hull.velocity, ground, delta)
	if _tow_snagged(was.origin, flag.global_position, hull.team):
		# Caught on something: it comes off where it last was clear.
		flag.global_transform = was
		flag.tow_velocity = Vector3.ZERO
		_unhook(flag)
		return
	if flag.global_position.y < -200.0:
		_return_flag(flag, 0)


## True if a towed flag moving from a to b runs into a wall or base asset, or
## into a force field the towing hull's team can't pass. Ground-like surfaces
## don't count, as the swing keeps it on the ground. One ray, no terrain test.
func _tow_snagged(a: Vector3, b: Vector3, towing_team: int) -> bool:
	for id: int in fields:
		var field := fields[id]
		if field.on and field.team != towing_team and field.touches(b, 0.3):
			return true
	if a.distance_squared_to(b) < 0.000001:
		return false
	var query := PhysicsRayQueryParameters3D.create(a, b, WORLD_LAYER | ASSET_LAYER)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and (hit.normal as Vector3).y < 0.7


## Ground height for a towed flag: the terrain's, or a ray down from above.
func _ground_height(x: float, z: float, above: float) -> float:
	if terrain != null:
		return terrain.height_at(x, z)
	var hit := world_ray(Vector3(x, above, z), Vector3(x, above - 300.0, z), WORLD_LAYER)
	return hit.position.y if not hit.is_empty() else -INF


## Lets a hull's towed flag go, if it has one: the driver let go, the hull
## crashed or was destroyed.
func release_tow(hull_id: int) -> void:
	var flag := towed_by(hull_id)
	if flag != null:
		_unhook(flag)


## A towed flag comes off its hook as a normal dropped flag with the speed it
## had.
func _unhook(flag: Flag) -> void:
	var hull: Vehicle = fleet.hulls.get(flag.tow_id)
	var by := hull.crew[0] if hull != null else 0
	var velocity := flag.tow_velocity
	if hull != null and hull.kind == Vehicle.Kind.DRAY:
		# Knocked out of a Dray's bed it tips out over a side.
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		velocity += hull.global_basis * Vector3(side * Flag.BED_TIP.x, Flag.BED_TIP.y, 0.0)
	var spin := Vector3(rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0))
	flag.drop(velocity, spin, settings.flag_return_time)
	flag.hook_lock = Flag.HOOK_LOCK
	flag_dropped.emit(flag.team, by)


## Hits a towed flag whose middle or cable is within reach of the segment from
## a to b, for a shot or blast from shooter_team. A shot does amount, a blast
## its splash at the distance from weapon_slot. It comes loose once the damage
## adds up past Flag.KNOCK_DAMAGE. Returns the point on the segment that hit,
## or INF.
func _hit_tow(a: Vector3, b: Vector3, reach: float, shooter_team: int, amount: float, weapon_slot := -1) -> Vector3:
	var teams := flags.keys()
	teams.sort()
	for team: int in teams:
		var flag := flags[team]
		if flag.mode != Flag.Mode.TOWED:
			continue
		var hull: Vehicle = fleet.hulls.get(flag.tow_id)
		if hull == null or hull.team == shooter_team:
			continue
		var centre := flag.global_position
		var on_shot := Geometry3D.get_closest_point_to_segment(centre, a, b) if a != b else a
		var gap := on_shot.distance_to(centre) - (Flag.BED_HIT if hull.kind == Vehicle.Kind.DRAY else Flag.CARGO_HIT)
		if gap > reach:
			var hitch := Flag.hitch(hull)
			if a == b:
				on_shot = a
				gap = Geometry3D.get_closest_point_to_segment(a, hitch, centre).distance_to(a) - Flag.CABLE_HIT
			else:
				var pair := Geometry3D.get_closest_points_between_segments(a, b, hitch, centre)
				on_shot = pair[0]
				gap = pair[0].distance_to(pair[1]) - Flag.CABLE_HIT
		if gap <= reach:
			var dealt := amount if weapon_slot < 0 else Weapon.all[weapon_slot].splash_damage_at(maxf(gap, 0.0))
			flag.tow_damage += dealt
			if flag.tow_damage >= Flag.KNOCK_DAMAGE:
				_unhook(flag)
			return on_shot
	return Vector3.INF


func _return_flag(flag: Flag, by: int) -> void:
	if by != 0:
		var enemy_stand: Vector3 = stands.get(1 - flag.team, Vector3.INF) if flag.team != Flag.NEUTRAL else Vector3.INF
		if flag.in_flight():
			_callout(by, MatchResults.Callout.INTERCEPT)
		elif enemy_stand.is_finite() and flag.global_position.distance_to(enemy_stand) <= MatchResults.SAVE_RANGE:
			_callout(by, MatchResults.Callout.SAVE)
	flag.send_home()
	results.add(self, by, MatchResults.Stat.RETURNS)
	flag_returned.emit(flag.team, by)


func _capture(flag: Flag, carrier: Soldier) -> void:
	var assist := flag.assist_by if flag.assist_to == carrier.entity_id and tick <= flag.assist_until else 0
	var id := carrier.entity_id
	var speed := carrier.velocity.length() if carrier.vehicle_id == 0 else 0.0
	if speed >= MatchResults.SPEED_CAP_MIN and speed >= results.best(id, MatchResults.Best.TOP_SPEED):
		_callout(id, MatchResults.Callout.SPEED_CAP, speed)
	if results.runs.has(flag.team):
		results.raise_best(self, id, MatchResults.Best.FASTEST_CAPTURE, (tick - results.runs[flag.team]) / MatchResults.TICK_RATE)
		results.runs.erase(flag.team)
	if flag.is_pod():
		flag.take_away(settings.pod_respawn_time)
	else:
		flag.send_home()
	scores[carrier.team] += 1
	results.capture(self, carrier)
	if assist != 0 and assist != carrier.entity_id:
		results.add(self, assist, MatchResults.Stat.ASSISTS)
	flag_captured.emit(carrier.team, carrier.entity_id)
	if overtime or scores[carrier.team] >= settings.capture_limit:
		_end(carrier.team)


func _end(team: int) -> void:
	over = true
	winner = team
	match_over.emit(team)


## Adds a soldier in a loadout, by default medium with the disc launcher and
## chaingun.
func add_soldier(team: int, spawn: Transform3D, source: CommandSource = null, loadout: Loadout = null) -> Soldier:
	var soldier := Soldier.new()
	if loadout != null:
		soldier.set_loadout(loadout)
	soldier.entity_id = next_id
	next_id += 1
	soldier.team = team
	soldier.game = self
	soldier.name = "Soldier%d" % soldier.entity_id
	soldier.display_name = "Soldier %d" % soldier.entity_id
	# The match sits at the world origin, so its space is the world's.
	soldier.position = spawn.origin
	soldier.yaw = spawn.basis.get_euler().y
	soldier.rotation.y = soldier.yaw
	add_child(soldier)
	entities[soldier.entity_id] = soldier
	if source == null:
		source = CommandSource.new()
	source.yaw = soldier.yaw
	sources[soldier.entity_id] = source
	return soldier


func soldier(id: int) -> Soldier:
	return entities.get(id) as Soldier


## Fires one shot of the soldier's current weapon from its eye, with spread
## from the match's random numbers and some of its velocity.
func fire(shooter: Soldier) -> void:
	var weapon := Weapon.all[shooter.weapon_slot()]
	var eye := shooter.eye_transform()
	for pellet in weapon.pellets:
		var dir := -eye.basis.z
		if weapon.spread > 0.0 and (weapon.pellets == 1 or pellet > 0):
			# An even spread over the cone's disc.
			var angle := rng.randf() * TAU
			var off := sqrt(rng.randf()) * tan(weapon.spread)
			dir = (dir + (eye.basis.x * cos(angle) + eye.basis.y * sin(angle)) * off).normalized()
		_launch(shooter, weapon, dir, eye.basis * Soldier.MUZZLE, shooter.shots + 1)
	fired.emit(shooter.entity_id, weapon.slot)


## Throws a hand grenade or a mine (Weapon.HAND_GRENADE or Weapon.MINE) from
## the soldier's eye where it's looking, from the left hand.
func throw(shooter: Soldier, slot: int) -> void:
	var eye := shooter.eye_transform()
	_launch(shooter, Weapon.all[slot], -eye.basis.z, eye.basis * Soldier.THROW_HAND)
	fired.emit(shooter.entity_id, slot)


func _launch(shooter: Soldier, weapon: Weapon, dir: Vector3, muzzle_offset: Vector3, personal_shot := 0) -> void:
	var eye := shooter.eye_transform()
	var shot := Projectile.new()
	shot.id = next_id
	next_id += 1
	shot.weapon = weapon.slot
	shot.shooter = shooter.entity_id
	shot.personal_shot = personal_shot
	shot.vehicle_id = shooter.vehicle_id
	shot.team = shooter.team
	shot.position = eye.origin
	shot.velocity = dir * weapon.speed + shooter.velocity * weapon.inherit
	shot.damage = weapon.damage_with(shooter.energy, shooter.tuning.energy_max)
	shot.bounces_left = weapon.bounces
	shot.muzzle_offset = muzzle_offset
	projectiles.append(shot)


func smoke_blocks(from: Vector3, to: Vector3) -> bool:
	for cloud in smoke_clouds:
		var centre: Vector3 = cloud.position
		var closest := Geometry3D.get_closest_point_to_segment(centre, from, to)
		if centre.distance_squared_to(closest) < SMOKE_RADIUS * SMOKE_RADIUS:
			return true
	return false


func _flak_near_air_target(shot: Projectile, to: Vector3) -> bool:
	if shot.age < 0.13:
		return false
	for other: Soldier in entities.values():
		if other.dead or other.team == shot.team or other.grounded or other.vehicle_id != 0:
			continue
		var centre := other.centre()
		var at := Geometry3D.get_closest_point_to_segment(centre, shot.position, to)
		if at.distance_squared_to(centre) < 3.5 * 3.5 and line_clear(at, centre):
			return true
	for hull: Vehicle in fleet.hulls.values():
		if hull.team == shot.team or hull.empty() or not hull.flies():
			continue
		var centre := hull.global_position
		var at := Geometry3D.get_closest_point_to_segment(centre, shot.position, to)
		if at.distance_squared_to(centre) < 4.5 * 4.5 and centre.y - fleet.ground_at(centre) > 3.0 and line_clear(at, centre):
			return true
	return false


## Moves every shot along its path for one tick, with a ray cast over the
## whole step so even the fastest can't pass through anything. A shot with
## bounces left glances off the world, and one with a fuse blows up where it
## is when the fuse runs out.
func _step_projectiles(delta: float) -> void:
	for index in range(smoke_clouds.size() - 1, -1, -1):
		smoke_clouds[index].left -= delta
		if smoke_clouds[index].left <= 0.0:
			smoke_clouds.remove_at(index)
	if projectiles.is_empty():
		return
	var kept: Array[Projectile] = []
	var blowing := world_state.wind_dm != Vector2i.ZERO
	for shot in projectiles:
		var weapon := Weapon.all[shot.weapon]
		shot.velocity += Vector3.DOWN * weapon.gravity * delta
		if weapon.wind > 0.0 and blowing:
			shot.velocity += world_state.wind_at(shot.position) * weapon.wind * delta
		if weapon.drag > 0.0:
			shot.velocity *= maxf(1.0 - weapon.drag * delta, 0.0)
		var to := shot.position + shot.velocity * delta
		var exclude: Array[RID] = []
		var owner_body := soldier(shot.shooter)
		if owner_body != null:
			exclude.append(owner_body.get_rid())
		elif assets.has(shot.shooter):
			exclude.append(assets[shot.shooter].get_rid())
		if Prof.on:
			Prof.count("ray_by_projectile")
		# A thrown mine passes through soldiers and sticks to the world or
		# an asset.
		var is_mine := shot.weapon == Weapon.MINE
		var own_hull: Vehicle = fleet.hulls.get(shot.vehicle_id)
		if own_hull != null:
			exclude.append(own_hull.get_rid())
		var mask := WORLD_LAYER | ASSET_LAYER | PAD_LAYER | Vehicle.HULL_LAYER
		var hit := world_ray(shot.position, to, mask if is_mine else mask | SOLDIER_LAYER, exclude)
		shot.age += delta
		if not is_mine and _towing():
			var struck := _hit_tow(shot.position, to if hit.is_empty() else hit.position, 0.0, shot.team, shot.damage)
			if struck.is_finite():
				_impact(shot, struck, -shot.velocity.normalized(), null)
				continue
		if is_mine:
			if not hit.is_empty():
				_place_mine(shot, hit.position, hit.normal)
			elif shot.age < weapon.lifetime:
				shot.position = to
				kept.append(shot)
		elif not hit.is_empty():
			var victim := hit.collider as Soldier
			var machine := hit.collider as BaseAsset
			var hull := hit.collider as Vehicle
			var normal: Vector3 = hit.normal
			# Grenades bounce off the world and go off on a soldier or asset.
			if victim == null and machine == null and hull == null and shot.bounces_left != 0:
				# The rest of the tick's move is dropped, which is under 2 cm at
				# grenade speeds after a bounce.
				shot.position = hit.position + normal * 0.05
				shot.velocity = shot.velocity.bounce(normal) * weapon.bounce_keep
				if shot.bounces_left > 0:
					shot.bounces_left -= 1
				if weapon.fuse > 0.0 and shot.age >= weapon.fuse:
					_impact(shot, shot.position, normal, null)
				else:
					kept.append(shot)
			else:
				_impact(shot, hit.position + normal * 0.05, normal, victim, machine, hull)
		elif (weapon.fuse > 0.0 and shot.age >= weapon.fuse) or (shot.weapon == Weapon.FLAK_LAUNCHER and _flak_near_air_target(shot, to)):
			_impact(shot, to, Vector3.UP, null)
		elif shot.age >= weapon.lifetime:
			pass
		else:
			shot.position = to
			kept.append(shot)
	projectiles = kept


func _impact(shot: Projectile, at: Vector3, normal: Vector3, victim: Soldier, machine: BaseAsset = null, hull: Vehicle = null) -> void:
	var weapon := Weapon.all[shot.weapon]
	shot.position = at
	impacted.emit(weapon.slot, at, normal)
	if weapon.slot == Weapon.SMOKE_PROJECTOR:
		if smoke_clouds.size() >= 20:
			smoke_clouds.pop_front()
		smoke_clouds.append({"id": shot.id, "position": at + normal * 0.55, "left": SMOKE_TIME})
		return
	if weapon.falloff_start > 0.0:
		shot.damage *= lerpf(1.0, 0.2, clampf(inverse_lerp(weapon.falloff_start, weapon.lifetime, shot.age), 0.0, 1.0))
	# A shot with no direct damage, like a grenade, just blows up on the
	# soldier it hits.
	var direct := victim if victim != null and shot.damage > 0.0 else null
	if direct != null:
		var attacker := soldier(shot.shooter)
		# Read the stance before the hit can lift the target off the ground.
		var slow_shot := weapon.slot == Weapon.DISC or weapon.slot == Weapon.PLASMA or weapon.slot == Weapon.BLASTER
		var airborne := slow_shot and attacker != null and attacker.team != direct.team and not direct.dead and not direct.grounded and direct.vehicle_id == 0
		var push := shot.velocity.normalized() * weapon.hit_impulse
		if weapon.splash_radius > 0.0:
			push = (direct.centre() - at).normalized() * weapon.splash_impulse
		if weapon.slot != Weapon.IMPULSE_LAUNCHER or direct.team != shot.team:
			direct.push(push)
		var from := at
		if attacker != null:
			from = attacker.global_position
		elif assets.has(shot.shooter):
			from = assets[shot.shooter].pivot()
		damage(direct, shot.damage, shot.shooter, weapon.slot, from)
		if airborne:
			air_hit.emit(shot.shooter, direct.entity_id)
			if weapon.splash_radius > 0.0:
				results.add_best(self, shot.shooter, MatchResults.Best.MIDAIRS)
				if direct.dead and weapon.slot == Weapon.DISC:
					_callout(shot.shooter, MatchResults.Callout.MIDAIR)
	var direct_asset := machine if machine != null and shot.damage > 0.0 else null
	if direct_asset != null:
		damage_asset(direct_asset, shot.damage, shot.shooter, shot.team, at)
	var direct_hull := hull if hull != null and shot.damage > 0.0 else null
	if direct_hull != null:
		direct_hull.push(shot.velocity.normalized() * maxf(weapon.hit_impulse, weapon.splash_impulse))
		fleet.damage(direct_hull, shot.damage * weapon.hull_damage_scale, shot.shooter, shot.team, weapon.slot)
	if weapon.splash_radius > 0.0:
		explode(at, weapon.slot, shot.shooter, direct, -1, direct_asset, shot.team, direct_hull)


## A blast from a weapon at a point: splash damage and a push on every living
## soldier in range that the blast can see, less for those further away, and
## splash damage on every enemy asset in range it can see. asset_team is the
## attacker's team for assets when the attacker is gone, if attacker_team
## isn't given.
func explode(at: Vector3, weapon_slot: int, attacker_id: int, skip: Soldier = null, attacker_team := -1, skip_asset: BaseAsset = null, asset_team := -1, skip_hull: Vehicle = null) -> void:
	var weapon := Weapon.all[weapon_slot]
	# With the attacker gone, its team still takes no damage, as in damage().
	var orphan_team := attacker_team if soldier(attacker_id) == null else -1
	var blocks := WORLD_LAYER | COVER_LAYER
	var ids := entities.keys()
	ids.sort()
	for id: int in ids:
		var target := soldier(id)
		if target == null or target == skip or target.dead or target.vehicle_id != 0:
			continue
		var distance := target.distance_to_body(at)
		if distance > weapon.splash_radius:
			continue
		# Walls and ground between the blast and the soldier block it.
		if Prof.on:
			Prof.count("ray_by_blast")
		if not world_ray(at, target.centre(), blocks).is_empty():
			continue
		var away := target.centre() - at
		away = away.normalized() if away.length() > 0.01 else Vector3.UP
		var flak_share := 0.3 if weapon_slot == Weapon.FLAK_LAUNCHER and target.grounded else 1.0
		target.push(away * weapon.splash_impulse_at(distance) * flak_share)
		if target.team == orphan_team:
			continue
		damage(target, weapon.splash_damage_at(distance) * flak_share, attacker_id, weapon_slot, at)
	if not assets.is_empty():
		var team := asset_team if attacker_team < 0 else attacker_team
		var asset_ids := assets.keys()
		asset_ids.sort()
		for id: int in asset_ids:
			var target := assets[id]
			if target == skip_asset or target.destroyed:
				continue
			var distance := target.distance_to_body(at)
			if distance > weapon.splash_radius or not world_ray(at, target.centre(), blocks, [target.get_rid()]).is_empty():
				continue
			damage_asset(target, weapon.splash_damage_at(distance), attacker_id, team, at)
	var vehicle_team := team_of(attacker_id)
	if vehicle_team < 0:
		vehicle_team = asset_team if attacker_team < 0 else attacker_team
	var hull_ids := fleet.hulls.keys()
	hull_ids.sort()
	for id: int in hull_ids:
		var hull: Vehicle = fleet.hulls.get(id)
		if hull == null or hull == skip_hull:
			continue
		var distance := hull.distance_to_body(at)
		if distance > weapon.splash_radius or not world_ray(at, hull.position, blocks).is_empty():
			continue
		hull.push((hull.position - at).normalized() * weapon.splash_impulse_at(distance))
		fleet.damage(hull, weapon.splash_damage_at(distance), attacker_id, vehicle_team, weapon_slot)
	if weapon.splash_radius > 0.0 and _towing():
		_hit_tow(at, at, weapon.splash_radius, vehicle_team, 0.0, weapon_slot)
	_set_off_mines_near(at)


## A thrown mine sticks where it landed. A soldier's oldest mine goes off if
## this one is past MINE_LIMIT.
func _place_mine(shot: Projectile, at: Vector3, normal: Vector3) -> void:
	var own: Array[Mine] = []
	for other in mines:
		if other.owner_id == shot.shooter:
			own.append(other)
	var mine := Mine.new()
	mine.id = shot.id
	mine.owner_id = shot.shooter
	mine.team = shot.team
	mine.normal = normal
	mine.position = at + normal * 0.05
	mine.arm_in = MINE_ARM_TIME
	mines.append(mine)
	mine_placed.emit(mine.id, mine.position)
	for k in own.size() - MINE_LIMIT + 1:
		if mines.has(own[k]):
			_blow_mine(own[k])


## Arms mines, and sets off armed ones with a living enemy close by.
func _step_mines(delta: float) -> void:
	if mines.is_empty():
		return
	var ids := entities.keys()
	ids.sort()
	for mine in mines.duplicate():
		if not mines.has(mine):
			continue
		mine.age += delta
		if not mine.armed():
			mine.arm_in = maxf(mine.arm_in - delta, 0.0)
			if mine.armed():
				mine_armed.emit(mine.id, mine.position)
			continue
		for id: int in ids:
			var who := soldier(id)
			if who != null and not who.dead and who.team != mine.team and who.distance_to_body(mine.position) <= MINE_TRIGGER:
				_blow_mine(mine)
				break


## Every mine close to a blast goes off too, armed or not.
func _set_off_mines_near(at: Vector3) -> void:
	for mine in mines.duplicate():
		if mines.has(mine) and mine.position.distance_to(at) <= MINE_SPLASH_TRIGGER:
			_blow_mine(mine)


## Takes a mine out and blows it up, which can set off others near it.
func _blow_mine(mine: Mine) -> void:
	mines.erase(mine)
	var at := mine.position + mine.normal * 0.1
	impacted.emit(Weapon.MINE, at, mine.normal)
	explode(at, Weapon.MINE, mine.owner_id, null, mine.team)


## Takes health off a soldier, less for your own shots and none from your
## teammates', and kills it at zero. A shield takes what it can from energy
## first and goes off when energy runs out.
func damage(victim: Soldier, amount: float, attacker_id: int, weapon_slot: int, from: Vector3) -> void:
	if victim.dead or amount <= 0.0:
		return
	var attacker := soldier(attacker_id)
	if attacker_id == victim.entity_id:
		if weapon_slot >= 0:
			amount *= Weapon.all[weapon_slot].self_damage_share
	elif team_of(attacker_id) == victim.team:
		return
	if victim.shielded():
		var per_point := victim.pack().energy_per_point
		var stopped := minf(amount, victim.energy / per_point)
		victim.energy = maxf(victim.energy - stopped * per_point, 0.0)
		amount -= stopped
		if stopped > 0.0:
			shield_hit.emit(victim.entity_id, stopped, from)
		if victim.energy <= 0.0:
			victim.switch_pack(false)
	victim.health = maxf(victim.health - amount, 0.0)
	if attacker != null and attacker.team != victim.team:
		hit.emit(attacker_id, victim.entity_id, weapon_slot)
	results.damage(self, victim, attacker_id, amount)
	damaged.emit(victim.entity_id, attacker_id, amount, from)
	if victim.health <= 0.0:
		var hull: Vehicle = fleet.hulls.get(victim.vehicle_id)
		if hull != null and not fleet.eject(hull, victim, true):
			victim.mount(0, -1)
		victim.die()
		var held := carried_flag(victim.entity_id)
		if held != null:
			_drop_flag(held, victim)
		var double := results.kill(self, victim.entity_id, attacker_id)
		killed.emit(victim.entity_id, attacker_id, weapon_slot)
		if attacker != null and attacker.team != victim.team:
			var reach := attacker.global_position.distance_to(victim.global_position)
			if reach > MatchResults.LONG_SHOT_RANGE and weapon_slot >= 0 and weapon_slot != Weapon.MINE:
				results.add_best(self, attacker_id, MatchResults.Best.LONG_KILLS)
				_callout(attacker_id, MatchResults.Callout.LONG_SHOT, reach)
			if double:
				_callout(attacker_id, MatchResults.Callout.DOUBLE)
		if held != null and team_of(attacker_id) == (1 - victim.team if held.is_pod() else held.team):
			results.add(self, attacker_id, MatchResults.Stat.STOPS)
			carrier_stopped.emit(victim.entity_id, attacker_id)


## The nearest hurt living teammate a soldier is looking towards, within
## reach metres of its eye and not behind a wall, else the nearest damaged or
## destroyed asset of its team like that, or null.
func repair_target(healer: Soldier, reach: float) -> Node3D:
	var eye := healer.eye_transform()
	var ahead := -eye.basis.z
	var best: Soldier = null
	var best_distance := reach
	var ids := entities.keys()
	ids.sort()
	for id: int in ids:
		var other := soldier(id)
		if other == null or other == healer or other.dead or other.vehicle_id != 0 or other.team != healer.team or other.health >= other.tuning.health_max:
			continue
		var distance := other.distance_to_body(eye.origin)
		if distance > best_distance:
			continue
		var to := other.centre() - eye.origin
		# In front: within about 50° of where you look, or touching.
		if distance > 0.3 and ahead.angle_to(to) > REPAIR_CONE:
			continue
		if not line_clear(eye.origin, other.centre()):
			continue
		best = other
		best_distance = distance
	if best != null:
		return best
	var best_asset: BaseAsset = null
	best_distance = reach
	var asset_ids := assets.keys()
	asset_ids.sort()
	for id: int in asset_ids:
		var machine := assets[id]
		if machine.team != healer.team or machine.health >= machine.max_health():
			continue
		var distance := machine.distance_to_body(eye.origin)
		if distance > best_distance:
			continue
		if distance > 0.3 and ahead.angle_to(machine.centre() - eye.origin) > REPAIR_CONE:
			continue
		if not line_clear(eye.origin, machine.centre()):
			continue
		best_asset = machine
		best_distance = distance
	return best_asset


func respawn_delay() -> float:
	var wave := settings.respawn_wave_ticks
	if wave <= 0:
		return RESPAWN_DELAY
	var earliest := tick + roundi(RESPAWN_DELAY * 60.0)
	return RESPAWN_DELAY + posmod(-earliest, wave) / 60.0


func ready_to_respawn(seconds_left: float, delta: float) -> bool:
	var wave := settings.respawn_wave_ticks
	if wave <= 0:
		return seconds_left <= 0.0
	return tick % wave == 0 and seconds_left < delta * 0.5


## Puts a dead soldier back at the open Cairn Dray they picked, or else at
## one of its team's spawn points, picked with the match's random numbers.
func respawn(target: Soldier) -> void:
	var points: Array = spawns.get(target.team, [])
	var where := Transform3D(Basis.IDENTITY, target.global_position)
	var dray := spawn_dray(target.team, target.spawn_hull)
	var beside := _dray_spawn(dray, target) if dray != null else Vector3.INF
	if beside.is_finite():
		where = Transform3D(Basis(Vector3.UP, dray.yaw), beside)
	elif not points.is_empty():
		var first := rng.randi_range(0, points.size() - 1)
		where = points[first]
		if settings.respawn_wave_ticks > 0:
			where = _pick_ctf_spawn(points, first, target.team)
	target.revive(where)
	var source: CommandSource = sources.get(target.entity_id)
	if source != null:
		source.yaw = target.yaw
		source.pitch = 0.0
	results.hits.erase(target.entity_id)
	respawned.emit(target.entity_id)


## A team's open Cairn Dray by hull id, or null if it isn't one.
func spawn_dray(team: int, hull_id: int) -> Vehicle:
	if hull_id == 0:
		return null
	var hull: Vehicle = fleet.hulls.get(hull_id)
	return hull if hull != null and hull.team == team and hull.open() else null


## The open Cairn Drays a team can respawn at, lowest id first.
func spawn_drays(team: int) -> Array[Vehicle]:
	var found: Array[Vehicle] = []
	var ids := fleet.hulls.keys()
	ids.sort()
	for id: int in ids:
		var hull: Vehicle = fleet.hulls[id]
		if hull.team == team and hull.open():
			found.append(hull)
	return found


## A clear spot for a soldier's feet beside an open Dray, or INF.
func _dray_spawn(hull: Vehicle, who: Soldier) -> Vector3:
	var half := Vehicle.SIZE[hull.kind] * 0.5
	var side := half.x + 1.3
	var shape := CapsuleShape3D.new()
	shape.radius = who.tuning.radius
	shape.height = who.tuning.height
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = WORLD_LAYER | ASSET_LAYER | SOLDIER_LAYER | Vehicle.HULL_LAYER | enemy_fields(who.team)
	query.exclude = [who.get_rid()]
	for offset: Vector3 in [Vector3(side, 0, 0.8), Vector3(-side, 0, 0.8), Vector3(side, 0, -1.2), Vector3(-side, 0, -1.2), Vector3(side, 0, half.z + 1.0), Vector3(-side, 0, half.z + 1.0)]:
		var at := hull.global_transform * offset
		at.y = fleet.ground_at(at + Vector3.UP * 2.0) + 0.05
		query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * (who.tuning.height * 0.5 + 0.05))
		if get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			return at
	return Vector3.INF


## Start at a random point. If both flanks are under fire, take the farthest.
func _pick_ctf_spawn(points: Array, first: int, team: int) -> Transform3D:
	var best: Transform3D = points[first]
	var safest := -1.0
	for slot in points.size():
		var point: Transform3D = points[(first + slot) % points.size()]
		var closest := INF
		var occupied := false
		for who: Soldier in entities.values():
			if who.dead:
				continue
			var distance := who.at().distance_squared_to(point.origin)
			if who.team == team:
				occupied = occupied or distance < 3.0 * 3.0
			else:
				closest = minf(closest, distance)
		if occupied:
			continue
		if closest >= 38.0 * 38.0:
			return point
		if closest > safest:
			best = point
			safest = closest
	return best


## The whole match. world_delta puts only what changed lately in the world
## state, for a snapshot (see WorldState.snapshot()).
func get_state(include_sources := true, world_delta := false) -> Dictionary:
	var states := {}
	for id: int in entities:
		states[id] = entities[id].get_state()
	var shots := []
	for shot in projectiles:
		shots.append(shot.get_state())
	var source_states := {}
	if include_sources:
		for id: int in sources:
			# The director saves its brains along with the shared bot state.
			if bots != null and sources[id] is BotBrain:
				continue
			var source_state := sources[id].get_state()
			if not source_state.is_empty():
				source_states[id] = source_state
	var flag_states := {}
	for team in flags:
		flag_states[team] = flags[team].get_state()
	var station_states := {}
	for id: int in stations:
		station_states[id] = stations[id].get_state()
	var asset_states := {}
	for id: int in assets:
		asset_states[id] = assets[id].get_state()
	var field_states := {}
	for id: int in fields:
		field_states[id] = fields[id].get_state()
	# Once the match is over every snapshot has all the bests, for the awards
	# and records a client reads then.
	var best_since := tick - MatchResults.BEST_WINDOW if world_delta and not over else -1
	var state := {
		"scores": scores.duplicate(),
		"hold_points": hold_points.map(func(point: HoldPoint) -> Dictionary: return point.get_state()),
		"results": results.get_state(include_sources, best_since),
		"waypoints": waypoints.duplicate(true),
		"team_calls": team_calls.get_state() if include_sources else {},
		"sensed": sensed.duplicate(),
		"time_left": time_left,
		"over": over,
		"winner": winner,
		"countdown_end": countdown_end,
		"overtime": overtime,
		"stands": stands.duplicate(),
		"drops": drops.duplicate(),
		"flags": flag_states,
		"stations": station_states,
		"assets": asset_states,
		"fields": field_states,
		"fleet": fleet.get_state(),
		"tick": tick,
		"seed": seed_value,
		"rng_state": rng.state,
		"next_id": next_id,
		"entities": states,
		"projectiles": shots,
		"smoke_clouds": smoke_clouds.duplicate(true),
		"mines": mines.map(func(mine: Mine) -> Dictionary: return mine.get_state()),
		"sources": source_states,
	}
	var world := world_state.snapshot() if world_delta else world_state.get_state()
	if not world.is_empty():
		state["world"] = world
	if include_sources:
		if terrain != null:
			state["terrain_collision"] = terrain.collision_state()
		if bots != null:
			state["bots"] = bots.get_state()
	return state


## Puts the match back to a state from get_state(), making any soldiers it's
## missing. Entities not in the state are left alone.
func set_state(state: Dictionary) -> void:
	tick = state.tick
	seed_value = state.seed
	rng.seed = seed_value
	rng.state = state.rng_state
	next_id = state.next_id
	for id: int in state.entities:
		var entity_state: Dictionary = state.entities[id]
		if not entities.has(id) and entity_state.kind == "soldier":
			var made := Soldier.new()
			made.name = "Soldier%d" % id
			made.display_name = "Soldier %d" % id
			made.team = entity_state.team
			made.game = self
			add_child(made)
			entities[id] = made
			sources[id] = CommandSource.new()
		entities[id].set_state(entity_state)
	results.set_state(state.get("results", {}))
	waypoints = state.get("waypoints", {}).duplicate(true)
	team_calls.set_state(state.get("team_calls", {}))
	remote_orders = state.get("tactical_orders", {})
	sensed.assign(state.get("sensed", [PackedInt32Array(), PackedInt32Array()]))
	scores.assign(state.scores)
	time_left = state.time_left
	over = state.over
	winner = state.winner
	countdown_end = state.get("countdown_end", 0)
	overtime = state.get("overtime", false)
	for team: int in state.stands:
		stands[team] = state.stands[team]
	var drop_states: Dictionary = state.get("drops", {})
	for team: int in drop_states:
		drops[team] = drop_states[team]
	for team: int in state.flags:
		var flag_state: Dictionary = state.flags[team]
		if not flags.has(team):
			if team == Flag.NEUTRAL:
				var known: Array[Vector3] = []
				for drop_team in drop_states.size():
					known.append(drop_states.get(drop_team, Vector3.ZERO))
				add_pod(flag_state.home, known)
			else:
				add_flag(team, stands[team], flag_state.home)
			flags[team].entity_id = flag_state.id
		flags[team].set_state(flag_state)
	var point_states: Array = state.get("hold_points", [])
	while hold_points.size() > point_states.size():
		var removed: HoldPoint = hold_points.pop_back()
		remove_child(removed)
		removed.queue_free()
	for index in point_states.size():
		if index == hold_points.size():
			add_hold_point(point_states[index].position)
		hold_points[index].set_state(point_states[index])
	neutral_station = null
	neutral_supply_at = Vector3.INF
	var station_states: Dictionary = state.get("stations", {})
	for id: int in stations.keys():
		var station := stations[id]
		var saved: Dictionary = station_states.get(id, {})
		var dynamic := station.asset_id != 0 or station.hull_id != 0 or station.team == InventoryStation.NEUTRAL
		var changed: bool = not saved.is_empty() and (station.team != saved.team or station.mode != saved.get("mode", InventoryStation.Mode.COMBINED))
		if changed or (dynamic and saved.is_empty()):
			remove_child(station)
			station.queue_free()
			stations.erase(id)
	for id: int in station_states:
		if not stations.has(id):
			var made := InventoryStation.new()
			made.entity_id = id
			made.team = station_states[id].team
			made.mode = station_states[id].get("mode", InventoryStation.Mode.COMBINED)
			made.position = station_states[id].position
			add_child(made)
			stations[id] = made
		stations[id].set_state(station_states[id])
		if stations[id].team == InventoryStation.NEUTRAL:
			neutral_station = stations[id]
			neutral_supply_at = station_states[id].position
	var asset_states: Dictionary = state.get("assets", {})
	for id: int in assets.keys():
		var machine := assets[id]
		var saved: Dictionary = asset_states.get(id, {})
		if machine.deployed and (saved.is_empty() or machine.kind != saved.asset or machine.team != saved.team):
			_remove_asset(machine)
	for id: int in asset_states:
		if not assets.has(id):
			var made := BaseAsset.make(asset_states[id].asset, asset_states[id].team)
			made.entity_id = id
			made.position = asset_states[id].position
			made.facing = asset_states[id].facing
			made.deployed = asset_states[id].get("deployed", false)
			add_child(made)
			_track_asset(made)
		assets[id].set_state(asset_states[id])
	generators.clear()
	var generator_ids := assets.keys()
	generator_ids.sort()
	for id: int in generator_ids:
		if assets[id].kind == BaseAsset.Kind.GENERATOR and not generators.has(assets[id].team):
			generators[assets[id].team] = assets[id]
	var field_states: Dictionary = state.get("fields", {})
	for id: int in field_states:
		if not fields.has(id):
			var made := ForceField.new()
			made.entity_id = id
			made.team = field_states[id].team
			made.position = field_states[id].position
			made.size = field_states[id].size
			made.on = field_states[id].on
			add_child(made)
			fields[id] = made
		fields[id].set_state(field_states[id])
	var source_states: Dictionary = state.get("sources", {})
	for id: int in source_states:
		if sources.has(id):
			sources[id].set_state(source_states[id])
	projectiles.clear()
	for shot_state: Dictionary in state.get("projectiles", []):
		projectiles.append(Projectile.from_state(shot_state))
	smoke_clouds.assign(state.get("smoke_clouds", []).duplicate(true))
	mines.clear()
	for mine_state: Dictionary in state.get("mines", []):
		mines.append(Mine.from_state(mine_state))
	fleet.set_state(state.get("fleet", {}))
	world_state.set_state(state.get("world", {}), tick)
	if terrain != null and state.has("terrain_collision"):
		terrain.set_collision_state(state.terrain_collision)
	if bots != null and state.has("bots"):
		bots.set_state(state.bots)
	next_id = state.next_id
	if is_inside_tree():
		_step_sensors()
