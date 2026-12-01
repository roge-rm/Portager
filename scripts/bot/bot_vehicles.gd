class_name BotVehicles
extends RefCounted

## The commander assigns crews on the main thread. A bot on foot still
## routes and steers itself, using the assigned hull's last position.
const ASSIGN_TICKS := 30
const BOARD_TICKS := 45 * 60
const TAKEOFF_WAIT := 7 * 60
const FOOT_SUPPORT_TICKS := 18 * 60
const COVER_WAIT_TICKS := 12 * 60
const INTERCEPT_BOARD_TICKS := 4 * 60
const INTERCEPT_PAD_REACH := 20.0
## How far from the sled pad a bot can be to crew a tow, in metres, and how
## far short of our stand a towing driver stops to let a teammate take it.
const TOW_PAD_REACH := 150.0
const TOW_STOP := 9.0
## How far from the Kite's pad a crew can be for a Haul strike, in metres,
## and how far ahead of a moving target in seconds it aims.
const STRIKE_PAD_REACH := 120.0
const STRIKE_LEAD := 2.0
## Samples along the way to a tow, looking for water a Sled can't cross.
const WET_SAMPLES := 12
## How far from the Dray's pad a crew can be to take it forward, in metres,
## the share of the way along a lane from our flag approach to theirs where
## it parks, how close to its spot it stops, and how far round its spot it
## looks for level ground.
const DRAY_PAD_REACH := 160.0
const DRAY_LANE_SHARE := 0.3
const DRAY_STOP := 6.0
const DRAY_SEARCH := 36.0
## Enemies this close to an open Dray send DRAY_GUARDS bots on foot to it.
const DRAY_GUARD_RANGE := 60.0
const DRAY_GUARDS := 2
## Share of the living bots that can crew vehicles at once.
static var crew_share := 0.25

## Roles that crew first, then by distance to the pad. Chasers only take
## intercepts and strikes, and defence at the stand doesn't crew.
const CREW_ORDER: Array[int] = [BotBrain.Role.MIDFIELD, BotBrain.Role.LIGHT_DEFENCE, BotBrain.Role.CHASE, BotBrain.Role.OFFENCE]

enum Departure { WAIT, LAUNCH, ABORT }

var director: BotDirector
var ferry := BotFerry.new()
var combat := BotCombatVehicles.new()
var jobs: Dictionary = {}
var positions: Dictionary[int, Vector3] = {}
var missions: Dictionary = {}
var delivered: Dictionary = {}
var _board_now: Dictionary[int, int] = {}
var boarded_since: Dictionary[int, int] = {}


func _init(owner: BotDirector) -> void:
	director = owner


## Sends the nearest available bot to a free passenger seat.
func invite_rider(boss: TeamCommander, driver: Soldier) -> int:
	var hull: Vehicle = boss.game.fleet.hulls.get(driver.vehicle_id)
	if hull == null or hull.crew[0] != driver.entity_id or hull.open_seat() < 1:
		return 0
	var reserved: Array[int] = []
	for job: Dictionary in jobs.values():
		if job.hull == hull.entity_id and job.has("driver"):
			reserved.append(job.seat)
	var seat := hull.open_seat()
	while seat < hull.crew.size() and (hull.crew[seat] != 0 or seat in reserved):
		seat += 1
	if seat >= hull.crew.size():
		return 0
	var best := 0
	var best_priority := 2
	var distance := INF
	for brain: BotBrain in boss.brains():
		var who := brain.soldier
		var id := who.entity_id
		if who.dead or who.vehicle_id != 0 or boss.game.carried_flag(id) != null or boss._has_vehicle_work(id):
			continue
		if boss.order_locks.has(id) or boss.game.waypoints.has(id) or boss.repairers.has(id) or boss.raiders.has(id):
			continue
		var priority := int(brain.role in [BotBrain.Role.DEFENCE, BotBrain.Role.CHASE] or brain.is_flag_runner())
		var next := who.at().distance_squared_to(hull.position)
		if priority < best_priority or (priority == best_priority and next < distance):
			best = id
			best_priority = priority
			distance = next
	if best != 0:
		jobs[best] = {"hull": hull.entity_id, "seat": seat, "until": boss.game.tick + BOARD_TICKS, "driver": driver.entity_id}
	return best


func has_invitation(id: int) -> bool:
	return jobs.get(id, {}).has("driver")


func update() -> void:
	var game := director.game
	if game.fleet.pads.is_empty():
		return
	_update_delivered(game)
	if not jobs.is_empty():
		_prune_jobs(game)
	if game.tick % ASSIGN_TICKS == 1:
		_assign(game)
	positions.clear()
	_board_now.clear()
	for id: int in jobs:
		var job: Dictionary = jobs[id]
		var hull: Vehicle = game.fleet.hulls[job.hull]
		if job.has("driver") and hull.crew[job.seat] == id:
			continue
		positions[id] = hull.position
		if hull.open_seat() == int(job.get("seat", hull.open_seat())):
			_board_now[id] = hull.entity_id


func _prune_jobs(game: Match) -> void:
	for id: int in jobs.keys():
		var job: Dictionary = jobs[id]
		var brain := director.brain_of(id)
		var hull: Vehicle = game.fleet.hulls.get(job.hull)
		var boss := director.commander(brain.soldier.team) if brain != null else null
		if job.has("driver"):
			if boss == null or hull == null or hull.crew[0] != job.driver or hull.team != boss.team or brain.soldier.dead \
					or not boss.is_person(job.driver) \
					or boss.order_locks.has(id) or game.waypoints.has(id) or boss.repairers.has(id):
				jobs.erase(id)
			elif hull.crew[job.seat] != id and (hull.crew[job.seat] != 0 or brain.soldier.vehicle_id != 0 \
					or game.tick >= job.until or game.carried_flag(id) != null):
				jobs.erase(id)
			continue
		if boss == null or not _available_at_pad(game, hull) or game.tick >= job.until or not _crew_candidate(boss, brain, mission_kind(hull)):
			jobs.erase(id)
			continue
		var seat: int = job.get("seat", hull.open_seat())
		if hull.crew[seat] != 0 or (hull.crew[0] != 0 and boss.is_person(hull.crew[0])):
			jobs.erase(id)


func _assign(game: Match) -> void:
	ferry.prune(game)
	combat.prune(game)
	for id in boarded_since.keys():
		if not game.fleet.hulls.has(id) or game.fleet.hulls[id].empty():
			boarded_since.erase(id)
	for id: int in missions.keys():
		var hull: Vehicle = game.fleet.hulls.get(id)
		if hull == null:
			_cancel_mission(id)
			continue
		# A hull from a neutral pad has no team until it's boarded.
		var team: int = missions[id].get("team", hull.team)
		var boss := director.commander(team)
		if boss == null or (hull.team >= 0 and hull.team != team) or (hull.empty() and not _has_pilot_reservation(id)) or (hull.crew[0] != 0 and boss.is_person(hull.crew[0])):
			_cancel_mission(id)
		elif hull.kind == Vehicle.Kind.TRANSPORT and _near_pad(game, hull):
			var runner := game.soldier(missions[id].target)
			var enemy_flag: Flag = game.flags.get(1 - hull.team)
			if runner == null or runner.dead or enemy_flag == null or enemy_flag.mode == Flag.Mode.CARRIED:
				_cancel_mission(id)
		elif mission_kind(hull) == "tow":
			var flag := game.cargo_for(hull.team)
			var hooked := flag != null and flag.mode == Flag.Mode.TOWED and flag.tow_id == id
			# A Dray loads the pod from its site too.
			var loads := flag != null and flag.mode == Flag.Mode.HOME and flag.is_pod() and hull.kind == Vehicle.Kind.DRAY
			if flag == null or not (hooked or loads or flag.mode == Flag.Mode.DROPPED):
				_cancel_mission(id)
		elif hull.kind == Vehicle.Kind.GUNSHIP:
			var target := _gunship_target(boss, _attacking_runner(boss))
			var mission: Dictionary = missions[id]
			if target != null:
				var intercept := target.team != hull.team
				if intercept and mission.kind != "intercept" and hull.crew[0] == 0:
					_cancel_mission(id)
					continue
				mission.target = target.entity_id
				mission.kind = "intercept" if intercept else "cover"
				if hull.crew[0] != 0:
					mission.hold_until = game.tick + COVER_WAIT_TICKS
			elif _near_pad(game, hull):
				_cancel_mission(id)
			else:
				mission.target = 0
				mission.kind = "hold" if game.tick < int(mission.get("hold_until", 0)) else "return"
		elif hull.kind == Vehicle.Kind.TANK:
			var threats := boss.threats(145.0)
			if threats.is_empty():
				_cancel_mission(id)
			else:
				missions[id].target = threats[0][0]
				missions[id].objective = threats[0][1]
		elif hull.kind == Vehicle.Kind.BOMBER and missions[id].kind == "strike":
			var strike := _strike(boss)
			if strike.is_empty():
				_cancel_mission(id)
			else:
				missions[id].objective = strike.at
				missions[id].target = strike.target
		elif hull.kind == Vehicle.Kind.BOMBER:
			var target_id: int = missions[id].target
			var turret := game.asset(target_id if target_id != 0 else boss._flag_turret())
			if turret == null or turret.destroyed or not game.powered(turret.team):
				_cancel_mission(id)
	for team in 2:
		var boss := director.commander(team)
		if boss != null and game.stands.has(team) and game.stands.has(1 - team):
			_assign_team(boss)


func _assign_team(boss: TeamCommander) -> void:
	var crew := boss.brains()
	var living := 0
	var reserved := 0
	for brain: BotBrain in crew:
		if brain.soldier.dead:
			continue
		living += 1
		if brain.soldier.vehicle_id != 0 or jobs.has(brain.soldier.entity_id):
			reserved += 1
	# Leave most of the living bots on foot and don't crew at all while the
	# team is down to its runner and a defender.
	var budget := floori(living * crew_share) - reserved if living >= 3 else 0
	var runner := _attacking_runner(boss)
	var target := _gunship_target(boss, runner)
	var carrier := boss.vehicle_carrier()
	if carrier != null and budget > 0:
		budget -= _start_mission(boss, Vehicle.Kind.GUNSHIP, "intercept", carrier.at(), carrier.entity_id, 1, 1, INTERCEPT_PAD_REACH)
	# The commander calls a tow for their loose flag: a sled goes to hook it,
	# or a Skiff with a rear seat when there's deep water on the way.
	var tow := boss.tow_call()
	if tow.is_finite() and budget > 0 and not _towing(boss.team):
		var crewed := 0
		var skiff := _at_pad(boss.game, boss.team, Vehicle.Kind.SKIFF)
		if skiff != null and _wet_between(boss.game, skiff.position, tow):
			crewed = _start_mission(boss, Vehicle.Kind.SKIFF, "tow", tow, 0, 1, mini(2, budget), TOW_PAD_REACH)
		if crewed == 0:
			crewed = _start_mission(boss, Vehicle.Kind.BIKE, "tow", tow, 0, 1, 1, TOW_PAD_REACH)
		if crewed == 0:
			crewed = _start_mission(boss, Vehicle.Kind.SKIFF, "tow", tow, 0, 1, mini(2, budget), TOW_PAD_REACH)
		# A Crawler can hook Haul's pod when no Sled is free.
		if crewed == 0 and boss.game.haul():
			crewed = _start_mission(boss, Vehicle.Kind.TANK, "tow", tow, 0, 1, 1, TOW_PAD_REACH)
		budget -= crewed
	# The Cairn Dray carries Haul's pod, or else goes forward to park on a
	# lane as a station and spawn point.
	if budget > 0 and not _has_mission(boss.team, "park"):
		var pod := boss.game.pod()
		var crewed := 0
		if pod != null and _at_pad(boss.game, boss.team, Vehicle.Kind.DRAY) != null and (pod.mode == Flag.Mode.HOME or (pod.mode == Flag.Mode.DROPPED and pod.passer_id == 0)) and not _towing(boss.team):
			crewed = _start_mission(boss, Vehicle.Kind.DRAY, "tow", pod.at(), 0, 1, mini(2, budget), DRAY_PAD_REACH)
		elif living >= 4 and boss.game.spawn_drays(boss.team).is_empty() and _at_pad(boss.game, boss.team, Vehicle.Kind.DRAY) != null:
			var spot := dray_spot(boss)
			if spot.is_finite():
				crewed = _start_mission(boss, Vehicle.Kind.DRAY, "park", spot, 0, 1, mini(2, budget), DRAY_PAD_REACH)
		budget -= crewed
	_guard_drays(boss)
	# In Haul the Kite bombs an enemy pod carrier or tow cable.
	if boss.game.haul() and budget > 0 and not _striking(boss.team):
		var strike := _strike(boss)
		if not strike.is_empty():
			budget -= _start_mission(boss, Vehicle.Kind.BOMBER, "strike", strike.at, strike.target, 1, 2, STRIKE_PAD_REACH)

	var enemy_flag: Flag = boss.game.flags.get(1 - boss.team)
	if runner != null and budget >= 2 and living >= 5 and enemy_flag != null and enemy_flag.mode != Flag.Mode.CARRIED:
		var approach := boss.vehicle_destination(Vehicle.Kind.TRANSPORT)
		if boss.lanes != null and boss.lanes.in_lanes(runner.at()):
			var lane := boss.lanes.lane_of(runner.at())
			var lane_end := boss.lanes.approach(1 - boss.team, lane)
			approach.z = lane_end.z
		budget -= _start_mission(boss, Vehicle.Kind.TRANSPORT, "deliver", approach, runner.entity_id, 2, 2, 265.0)

	if target != null and target.team == boss.team and budget > 0:
		budget -= _start_mission(boss, Vehicle.Kind.GUNSHIP, "cover", target.at(), target.entity_id, 1, 1, 265.0)
	if budget <= 0:
		return
	var threats := boss.threats(145.0)
	if not threats.is_empty():
		var contact: Array = threats[0]
		var crewed := _start_mission(boss, Vehicle.Kind.TANK, "support", contact[1], contact[0], 1, 1, 95.0)
		# Where a Skiff stands in for the Crawler it goes with a rear gunner.
		if crewed == 0:
			crewed = _start_mission(boss, Vehicle.Kind.SKIFF, "support", contact[1], contact[0], 1, mini(2, budget), 95.0)
		budget -= crewed
	if budget <= 0 or runner == null or enemy_flag == null or enemy_flag.mode != Flag.Mode.HOME:
		return
	var turret := boss.game.asset(boss._flag_turret())
	if turret != null and not turret.destroyed:
		budget -= _start_mission(boss, Vehicle.Kind.BOMBER, "support", turret.pivot(), turret.entity_id, 1, 2, 95.0)
	if budget > 0 and _start_mission(boss, Vehicle.Kind.BIKE, "support", boss.vehicle_destination(Vehicle.Kind.BIKE), runner.entity_id, 1, 1, 70.0) == 0:
		_start_mission(boss, Vehicle.Kind.SKIFF, "support", boss.vehicle_destination(Vehicle.Kind.SKIFF), runner.entity_id, 1, mini(2, budget), 70.0)


## Where a team's Dray parks: DRAY_LANE_SHARE of the way along the middle
## lane, or the nearest spot round it the Dray can unfold on. INF if none.
func dray_spot(boss: TeamCommander) -> Vector3:
	var game := boss.game
	var home: Vector3 = game.stands[boss.team]
	var away: Vector3 = game.stands[1 - boss.team]
	if boss.lanes != null and boss.lanes.count > 0:
		var lane := boss.lanes.count / 2
		home = boss.lanes.approach(boss.team, lane)
		away = boss.lanes.approach(1 - boss.team, lane)
	var centre := home.lerp(away, DRAY_LANE_SHARE)
	var yaw := atan2(-(away - home).x, -(away - home).z)
	for ring in range(0, int(DRAY_SEARCH / 6.0) + 1):
		var turns := maxi(1, ring * 6)
		for k in turns:
			var at := centre + Vector3(cos(TAU * k / turns), 0.0, sin(TAU * k / turns)) * ring * 6.0
			at.y = game.fleet.ground_at(Vector3(at.x, maxf(home.y, away.y) + 80.0, at.z)) + Vehicle.ride_height(Vehicle.Kind.DRAY)
			if game.fleet.level_for_dray(at, yaw):
				return at
	return Vector3.INF


## Sends a couple of bots on foot to an open Dray that enemies are near.
func _guard_drays(boss: TeamCommander) -> void:
	var game := boss.game
	for hull in game.spawn_drays(boss.team):
		var near := Vector3.INF
		var ids := boss.known.keys()
		ids.sort()
		for id: int in ids:
			var at: Vector3 = boss.known_position(id)
			if at.distance_to(hull.position) < DRAY_GUARD_RANGE and (not near.is_finite() or at.distance_to(hull.position) < near.distance_to(hull.position)):
				near = at
		if not near.is_finite():
			continue
		var guards: Array[BotBrain] = []
		for brain: BotBrain in boss.brains():
			var who := brain.soldier
			if who.dead or who.vehicle_id != 0 or brain.role != BotBrain.Role.MIDFIELD or jobs.has(who.entity_id) or game.carried_flag(who.entity_id) != null:
				continue
			if delivered.has(who.entity_id) and int(delivered[who.entity_id].target) == hull.entity_id:
				guards.append(brain)
				continue
			if delivered.has(who.entity_id) or who.at().distance_to(hull.position) > DRAY_PAD_REACH:
				continue
			guards.append(brain)
		guards.sort_custom(func(a: BotBrain, b: BotBrain) -> bool:
			var da := a.soldier.at().distance_squared_to(hull.position)
			var db := b.soldier.at().distance_squared_to(hull.position)
			return da < db or (da == db and a.soldier.entity_id < b.soldier.entity_id))
		for k in mini(DRAY_GUARDS, guards.size()):
			delivered[guards[k].soldier.entity_id] = {"hull": 0, "target": hull.entity_id, "objective": near, "until": game.tick + FOOT_SUPPORT_TICKS}


## True if the straight way between two spots crosses water deeper than a
## ground hull can ford right now.
func _wet_between(game: Match, from: Vector3, to: Vector3) -> bool:
	if game.world_state.tide_cm == WorldState.DRY_CM:
		return false
	for k in range(1, WET_SAMPLES):
		var at := from.lerp(to, float(k) / WET_SAMPLES)
		at.y = game.fleet.ground_at(Vector3(at.x, maxf(from.y, to.y) + 40.0, at.z))
		if game.world_state.water_depth_at(at) > Vehicle.FORD_DEPTH:
			return true
	return false


## The soldier in a Skiff's rear seat carrying a caught flag, or null.
func _rear_carrier(game: Match, hull: Vehicle) -> Soldier:
	if hull.kind != Vehicle.Kind.SKIFF:
		return null
	for seat in range(1, hull.crew.size()):
		if hull.crew[seat] != 0 and game.carried_flag(hull.crew[seat]) != null:
			return game.soldier(hull.crew[seat])
	return null


func _towing(team: int) -> bool:
	return _has_mission(team, "tow")


func _striking(team: int) -> bool:
	return _has_mission(team, "strike")


func _has_mission(team: int, kind: String) -> bool:
	var ids := missions.keys()
	ids.sort()
	for id: int in ids:
		var hull: Vehicle = director.game.fleet.hulls.get(id)
		if hull != null and int(missions[id].get("team", hull.team)) == team and missions[id].kind == kind:
			return true
	return false


## In Haul, where a Kite should bomb and what at: an enemy carrying the pod,
## a little ahead of them, or the middle of an enemy tow cable. Empty if
## there's neither.
func _strike(boss: TeamCommander) -> Dictionary:
	var game := boss.game
	var pod := game.pod()
	if pod == null:
		return {}
	if pod.mode == Flag.Mode.CARRIED:
		var carrier := game.soldier(pod.carrier_id)
		if carrier == null or carrier.team == boss.team or carrier.dead:
			return {}
		return {"at": carrier.at() + BotCombatVehicles.flat(carrier.vel()) * STRIKE_LEAD, "target": carrier.entity_id}
	if pod.mode == Flag.Mode.TOWED:
		var hull: Vehicle = game.fleet.hulls.get(pod.tow_id)
		if hull == null or hull.team == boss.team:
			return {}
		var cable := (Flag.hitch(hull) + pod.global_position) * 0.5
		cable.y = pod.global_position.y
		return {"at": cable + BotCombatVehicles.flat(hull.velocity) * STRIKE_LEAD, "target": hull.entity_id}
	return {}


func _attacking_runner(boss: TeamCommander) -> Soldier:
	if not boss.game.stands.has(boss.team) or not boss.game.stands.has(1 - boss.team):
		return null
	var forward := signf(boss.game.stands[1 - boss.team].x - boss.game.stands[boss.team].x)
	for brain: BotBrain in boss.brains():
		var runner := brain.soldier
		if not brain.is_flag_runner() or runner.dead or runner.vehicle_id != 0:
			continue
		if brain.attacking or brain.goal == BotBrain.Goal.TAKE_FLAG or (brain.goal == BotBrain.Goal.RALLY and runner.vel().x * forward > 3.0):
			return runner
	return null


func _gunship_target(boss: TeamCommander, runner: Soldier) -> Soldier:
	var carrier := boss.vehicle_carrier()
	if carrier != null:
		return carrier
	var flag := boss.game.cargo_for(boss.team)
	if flag != null and flag.mode == Flag.Mode.CARRIED and boss.game.team_of(flag.carrier_id) == boss.team:
		return boss.game.soldier(flag.carrier_id)
	return runner


## A free hull of a kind on one of the team's pads, or on a neutral pad.
func _at_pad(game: Match, team: int, kind: Vehicle.Kind) -> Vehicle:
	for pad: VehiclePad in game.fleet.pads.values():
		if (pad.team != team and not pad.neutral()) or pad.kind != kind:
			continue
		var hull: Vehicle = game.fleet.hulls.get(pad.hull_id)
		if _available_at_pad(game, hull) and hull.empty() and game.fleet.can_board(hull, team) and not missions.has(hull.entity_id):
			return hull
	return null


func _near_pad(game: Match, hull: Vehicle) -> bool:
	if hull == null:
		return false
	var pad: VehiclePad = game.fleet.pads.get(hull.pad_id)
	return pad != null and hull.position.distance_squared_to(pad.position) < 64.0


func _available_at_pad(game: Match, hull: Vehicle) -> bool:
	return _near_pad(game, hull) and hull.open_seat() >= 0


func _has_reservation(hull_id: int) -> bool:
	for job: Dictionary in jobs.values():
		if job.hull == hull_id:
			return true
	return false


func _has_pilot_reservation(hull_id: int) -> bool:
	for job: Dictionary in jobs.values():
		if job.hull == hull_id and int(job.get("seat", 0)) == 0:
			return true
	return false


func _cancel_mission(hull_id: int) -> void:
	missions.erase(hull_id)
	for id: int in jobs.keys():
		if jobs[id].hull == hull_id and not has_invitation(id):
			jobs.erase(id)


func _crew_candidate(boss: TeamCommander, brain: BotBrain, job_kind: String) -> bool:
	var who := brain.soldier
	var id := who.entity_id
	var regular_crew := brain.role in [BotBrain.Role.OFFENCE, BotBrain.Role.MIDFIELD, BotBrain.Role.LIGHT_DEFENCE]
	var intercept_crew := job_kind == "intercept" and brain.role in [BotBrain.Role.LIGHT_DEFENCE, BotBrain.Role.CHASE]
	# Chasers go after an enemy pod carrier, so they can bomb them too.
	var strike_crew := job_kind == "strike" and brain.role == BotBrain.Role.CHASE
	return (
		(regular_crew or intercept_crew or strike_crew) and not who.dead and who.vehicle_id == 0 and not brain.is_flag_runner()
		and not boss.order_locks.has(id) and not boss.game.waypoints.has(id)
		and not delivered.has(id) and boss.game.carried_flag(id) == null
	)


func _start_mission(boss: TeamCommander, kind: Vehicle.Kind, job_kind: String, objective: Vector3, target: int, minimum: int, want: int, reach: float) -> int:
	var hull := _at_pad(boss.game, boss.team, kind)
	if hull == null or not objective.is_finite():
		return 0
	var crew: Array[BotBrain] = []
	for brain: BotBrain in boss.brains():
		if jobs.has(brain.soldier.entity_id) or not _crew_candidate(boss, brain, job_kind):
			continue
		if brain.soldier.at().distance_squared_to(hull.position) < reach * reach:
			crew.append(brain)
	# Midfield and light defence crew first, so the attack keeps its bots.
	crew.sort_custom(func(a: BotBrain, b: BotBrain) -> bool:
		var ra := CREW_ORDER.find(a.role)
		var rb := CREW_ORDER.find(b.role)
		if ra != rb:
			return ra < rb
		var da := a.soldier.at().distance_squared_to(hull.position)
		var db := b.soldier.at().distance_squared_to(hull.position)
		return da < db or (da == db and a.soldier.entity_id < b.soldier.entity_id))
	var count := mini(want, crew.size())
	if count < minimum:
		return 0
	var deadline := boss.game.tick + (INTERCEPT_BOARD_TICKS if job_kind == "intercept" else BOARD_TICKS)
	missions[hull.entity_id] = {"kind": job_kind, "objective": objective, "target": target, "deadline": deadline, "team": boss.team}
	for seat in count:
		jobs[crew[seat].soldier.entity_id] = {"hull": hull.entity_id, "until": deadline, "seat": seat}
	return count


func mission_kind(hull: Vehicle) -> String:
	return missions.get(hull.entity_id, {}).get("kind", "")


func mission_objective(hull: Vehicle, boss: TeamCommander) -> Vector3:
	var mission: Dictionary = missions.get(hull.entity_id, {})
	if hull.kind == Vehicle.Kind.GUNSHIP:
		var focus := _live_gunship_target(hull, boss)
		if focus != null:
			if focus.team == hull.team:
				var home: Vector3 = boss.game.stands[hull.team]
				return focus.at() + BotCombatVehicles.flat(home - focus.at()).limit_length(70.0)
			return focus.at()
		return boss.vehicle_destination(hull.kind)
	return mission.get("objective", boss.vehicle_destination(hull.kind))


func _live_gunship_target(hull: Vehicle, boss: TeamCommander) -> Soldier:
	var carrier := boss.vehicle_carrier()
	if carrier != null and not carrier.dead:
		return carrier
	var mission: Dictionary = missions.get(hull.entity_id, {})
	var target := boss.game.soldier(mission.get("target", 0))
	return target if target != null and not target.dead and target.team == hull.team else null


func ferry_departure(hull: Vehicle) -> Departure:
	var game := director.game
	if not _near_pad(game, hull):
		return Departure.LAUNCH
	var mission: Dictionary = missions.get(hull.entity_id, {})
	var has_passenger := hull.crew.count(0) < hull.crew.size() - 1
	if mission.is_empty():
		return Departure.ABORT
	var boarded: int = boarded_since.get(hull.entity_id, game.tick)
	var deadline := mini(mission.deadline, boarded + TAKEOFF_WAIT)
	if game.tick < deadline and _has_reservation(hull.entity_id):
		return Departure.WAIT
	return Departure.LAUNCH if has_passenger else Departure.ABORT


## True while a Kite on its pad waits a little for its tail gunner.
func _waiting_for_gunner(hull: Vehicle) -> bool:
	var game := director.game
	if hull.kind != Vehicle.Kind.BOMBER or not _near_pad(game, hull) or not _has_reservation(hull.entity_id):
		return false
	if not boarded_since.has(hull.entity_id):
		boarded_since[hull.entity_id] = game.tick
	return game.tick < boarded_since[hull.entity_id] + TAKEOFF_WAIT


func board_target(id: int) -> Vector3:
	return positions.get(id, Vector3.INF)


func is_intercept_job(id: int) -> bool:
	var job: Dictionary = jobs.get(id, {})
	return not job.is_empty() and missions.get(job.hull, {}).get("kind", "") == "intercept"


## True for a bot picked to crew a Kite strike on Haul's pod.
func is_strike_job(id: int) -> bool:
	var job: Dictionary = jobs.get(id, {})
	return not job.is_empty() and missions.get(job.hull, {}).get("kind", "") == "strike"


func foot_support(id: int) -> Dictionary:
	var job: Dictionary = delivered.get(id, {})
	return job if not job.is_empty() and job.hull == 0 else {}


func _update_delivered(game: Match) -> void:
	for id: int in delivered.keys():
		var job: Dictionary = delivered[id]
		var who := game.soldier(id)
		if who == null or who.dead or game.tick >= job.until:
			delivered.erase(id)
		elif job.hull != 0:
			if who.vehicle_id == 0 and game.fleet.hulls.has(job.hull):
				job.hull = 0
			else:
				delivered.erase(id)


func request_board(brain: BotBrain, command: PlayerCommand) -> void:
	if brain.goal != BotBrain.Goal.VEHICLE:
		return
	var id := brain.soldier.entity_id
	if brain.combat.fighting(brain) and not is_intercept_job(id) and not has_invitation(id):
		return
	var at := board_target(id)
	if at.distance_squared_to(brain.soldier.at()) <= 39.0 and _board_now.has(id) and brain.game.tick % 10 == 0:
		command.buttons |= PlayerCommand.BOARD
		command.board_id = _board_now[id]


func rider_command(brain: BotBrain) -> PlayerCommand:
	var who := brain.soldier
	var game := brain.game
	var hull: Vehicle = game.fleet.hulls.get(who.vehicle_id)
	var command := PlayerCommand.new()
	command.yaw = who.yaw
	command.pitch = who.pitch
	if hull == null:
		return command
	var boss := director.commander(who.team)
	var foot_order := boss.order_locks.has(who.entity_id) or game.waypoints.has(who.entity_id)
	if who.vehicle_seat > 0 and not foot_order and has_invitation(who.entity_id) and _rear_carrier(game, hull) == null:
		_fire_passenger(hull, who, command, boss, _target(boss, hull.seat_eye(who.vehicle_seat), 95.0))
		return command
	if hull.kind == Vehicle.Kind.TRANSPORT and who.vehicle_seat == 0:
		_ferry_pilot(hull, command, boss, foot_order)
		return command
	if hull.kind == Vehicle.Kind.TRANSPORT:
		var unplanned := mission_kind(hull).is_empty() or hull.crew[0] == 0
		var unload := ferry.passenger_exit(game, hull)
		if unload or ((unplanned or foot_order) and ferry.ready_to_exit(game, hull)):
			_exit(command, game.tick)
			if unload and not unplanned and not foot_order and command.has(PlayerCommand.BOARD):
				var trip: Dictionary = ferry.trips[hull.entity_id]
				if not trip.returning:
					var mission: Dictionary = missions[hull.entity_id]
					delivered[who.entity_id] = {"hull": hull.entity_id, "target": mission.target, "objective": mission.objective, "until": game.tick + FOOT_SUPPORT_TICKS}
			return command
	# A Skiff whose rear seat caught a pass runs it home, and the catcher gets
	# out short of the stand to take it in on foot.
	if _rear_carrier(game, hull) != null:
		if who.vehicle_seat == 0:
			_carry_home_pilot(hull, command, boss)
		elif game.carried_flag(who.entity_id) != null:
			var home := BotCombatVehicles.flat(game.score_point(hull.team) - hull.position)
			if hull.crew[0] == 0 or (home.length() < TOW_STOP + 8.0 and hull.velocity.length() <= Vehicle.BOARD_SPEED):
				_exit(command, game.tick)
		return command
	if foot_order and hull.kind != Vehicle.Kind.TRANSPORT:
		command.yaw = hull.yaw
		if who.vehicle_seat == 0 and hull.flies() and hull.position.y - game.fleet.ground_at(hull.position) > 3.5:
			command.buttons |= PlayerCommand.JUMP
		elif who.vehicle_seat > 0 or hull.velocity.length() <= Vehicle.BOARD_SPEED:
			_exit(command, game.tick)
		return command
	if mission_kind(hull) == "tow" and who.vehicle_seat == 0:
		_tow_pilot(hull, command, boss)
		return command
	if hull.kind == Vehicle.Kind.DRAY and _dray_rider(hull, who, command, boss):
		return command
	if mission_kind(hull).is_empty() and hull.kind in [Vehicle.Kind.TANK, Vehicle.Kind.BOMBER, Vehicle.Kind.DRAY]:
		if who.vehicle_seat == 0 and hull.flies():
			ferry.pilot(hull, command, boss, Vector3.INF, true)
		elif who.vehicle_seat > 0 or hull.velocity.length() <= Vehicle.BOARD_SPEED:
			_exit(command, game.tick)
		return command
	var enemy: Soldier
	var objective: Vector3
	if hull.kind == Vehicle.Kind.GUNSHIP:
		var target := _live_gunship_target(hull, boss)
		var holding := mission_kind(hull) == "hold"
		if target == null and not holding:
			if who.vehicle_seat == 0:
				ferry.pilot(hull, command, boss, Vector3.INF, true)
			elif ferry.passenger_exit(game, hull) or (hull.crew[0] == 0 and ferry.ready_to_exit(game, hull)):
				_exit(command, game.tick)
			return command
		ferry.trips.erase(hull.entity_id)
		enemy = target if target == boss.vehicle_carrier() else null
		objective = mission_objective(hull, boss)
	else:
		objective = mission_objective(hull, boss)
	if objective == Vector3.INF:
		return command
	var from := hull.seat_eye(who.vehicle_seat)
	if enemy == null and mission_kind(hull) != "hold":
		enemy = _target(boss, from, 105.0)
	if who.vehicle_seat == 0 and _waiting_for_gunner(hull):
		command.yaw = hull.yaw
		return command
	if who.vehicle_seat == 0:
		combat.pilot(hull, command, boss, enemy, objective)
	elif hull.kind != Vehicle.Kind.TRANSPORT and hull.crew[0] == 0:
		_exit(command, game.tick)
	if who.vehicle_seat > 0:
		_fire_passenger(hull, who, command, boss, enemy)
	return command


func _fire_passenger(hull: Vehicle, who: Soldier, command: PlayerCommand, boss: TeamCommander, enemy: Soldier) -> void:
	if enemy == null:
		return
	var from := hull.seat_eye(who.vehicle_seat)
	if hull.kind == Vehicle.Kind.GUNSHIP:
		from = hull.to_global(Vehicle.MUZZLE[hull.kind])
		var aim := BotCombatVehicles.lead(from, enemy, Weapon.TURRET, hull.velocity)
		BotCombatVehicles.point_at(command, aim)
		if from.distance_squared_to(enemy.centre()) <= 95.0 * 95.0:
			BotCombatVehicles.fire_if_aligned(hull, command, boss, enemy, from, aim)
	elif from.distance_squared_to(enemy.centre()) <= 95.0 * 95.0 and director.take_ray() and boss.game.line_clear(from, enemy.centre()):
		BotCombatVehicles.point_at(command, BotCombatVehicles.lead(from, enemy, who.weapon_slot(), hull.velocity, false))
		command.buttons |= PlayerCommand.FIRE


func _ferry_pilot(hull: Vehicle, command: PlayerCommand, boss: TeamCommander, foot_order: bool) -> void:
	var game := boss.game
	var objective := mission_objective(hull, boss)
	var returning := foot_order or mission_kind(hull).is_empty() or objective == Vector3.INF
	if _near_pad(game, hull) and not returning:
		if not boarded_since.has(hull.entity_id):
			boarded_since[hull.entity_id] = game.tick
		match ferry_departure(hull):
			Departure.WAIT:
				command.yaw = hull.yaw
				return
			Departure.ABORT:
				returning = true
	ferry.pilot(hull, command, boss, objective, returning)


## Drives over their flag to hook it, then takes it home and waits short of
## our stand for a teammate on foot to take it off the hook.
func _tow_pilot(hull: Vehicle, command: PlayerCommand, boss: TeamCommander) -> void:
	var game := boss.game
	var flag := game.cargo_for(hull.team)
	if flag == null:
		return
	if flag.mode == Flag.Mode.TOWED and flag.tow_id == hull.entity_id:
		var to := BotCombatVehicles.flat(game.score_point(hull.team) - hull.position)
		BotCombatVehicles.course(hull, command, to, to.length() - TOW_STOP, 0.9)
		if to.length() <= TOW_STOP:
			command.move = Vector2.ZERO
		return
	var to := BotCombatVehicles.flat(flag.at() - hull.position)
	# Aimed past it so it doesn't brake short, and slower close in to turn tight.
	BotCombatVehicles.course(hull, command, to, to.length() + 20.0, 0.6 if to.length() < 30.0 else 1.0)


## A Dray's crew on its errands: true if it set the command. Parking, the
## driver stops at the spot and unfolds, then both get out to hold round it.
## Carrying the pod, the bed rider gets out by our drop to take it in.
func _dray_rider(hull: Vehicle, who: Soldier, command: PlayerCommand, boss: TeamCommander) -> bool:
	var game := boss.game
	if hull.parked():
		if hull.open():
			command.yaw = hull.yaw
			_exit(command, game.tick)
			if command.has(PlayerCommand.BOARD) and mission_kind(hull) == "park":
				delivered[who.entity_id] = {"hull": hull.entity_id, "target": hull.entity_id, "objective": hull.position, "until": game.tick + FOOT_SUPPORT_TICKS}
			return true
		# The gunner keeps shooting while it unfolds.
		if who.vehicle_seat == 0:
			command.yaw = hull.yaw
			return true
		return false
	if mission_kind(hull) == "tow" and who.vehicle_seat > 0:
		var pod := game.towed_by(hull.entity_id)
		if pod != null:
			var drop := BotCombatVehicles.flat(game.score_point(hull.team) - hull.position)
			if hull.crew[0] == 0 or (drop.length() < TOW_STOP + 8.0 and hull.velocity.length() <= Vehicle.BOARD_SPEED):
				_exit(command, game.tick)
				return true
		return false
	if mission_kind(hull) != "park" or who.vehicle_seat != 0:
		return false
	var mission: Dictionary = missions[hull.entity_id]
	var to := BotCombatVehicles.flat(mission.objective - hull.position)
	if to.length() > DRAY_STOP:
		BotCombatVehicles.course(hull, command, to, to.length(), 1.0 if to.length() > 30.0 else 0.5)
		return true
	command.yaw = hull.yaw
	command.move = Vector2.ZERO
	if Vector2(hull.velocity.x, hull.velocity.z).length() <= Vehicle.PARK_SPEED and game.tick % 8 == 0:
		if game.fleet.park_problem(hull).is_empty():
			command.buttons |= PlayerCommand.USE
		else:
			# Not level enough here after all: try the next spot round it.
			mission.objective = dray_spot(boss) if mission.get("retry", 0) == 0 else mission.objective + Vector3(DRAY_STOP * 2.0, 0.0, 0.0)
			mission.retry = int(mission.get("retry", 0)) + 1
			if mission.retry > 4:
				_cancel_mission(hull.entity_id)
	return true


## Drives a Skiff with a caught flag in its rear seat to stop short of where
## our carrier scores.
func _carry_home_pilot(hull: Vehicle, command: PlayerCommand, boss: TeamCommander) -> void:
	var home := boss.game.score_point(hull.team)
	if not home.is_finite():
		return
	var to := BotCombatVehicles.flat(home - hull.position)
	BotCombatVehicles.course(hull, command, to, to.length() - TOW_STOP, 0.9)
	if to.length() <= TOW_STOP:
		command.move = Vector2.ZERO


func _target(boss: TeamCommander, from: Vector3, reach: float) -> Soldier:
	var best: Soldier
	for id: int in boss.known:
		var other := boss.game.soldier(id)
		if other == null or other.dead:
			continue
		var distance := from.distance_to(other.at())
		if distance < reach:
			best = other
			reach = distance
	return best


func _exit(command: PlayerCommand, tick: int) -> void:
	if tick % 8 == 0:
		command.buttons |= PlayerCommand.BOARD


func get_state() -> Dictionary:
	return {
		"jobs": jobs.duplicate(true), "missions": missions.duplicate(true),
		"delivered": delivered.duplicate(true),
		"ferry_trips": ferry.trips.duplicate(true), "boarded_since": boarded_since.duplicate(),
		"ground_progress": combat.ground_progress.duplicate(), "combat_probes": combat.probes.duplicate(true),
		"bombing": combat.bombing.duplicate(true), "tank_sight": combat.tank_sight.duplicate(true),
	}


func set_state(state: Dictionary) -> void:
	jobs = state.get("jobs", {}).duplicate(true)
	missions = state.get("missions", {}).duplicate(true)
	delivered = state.get("delivered", {}).duplicate(true)
	ferry.trips = state.get("ferry_trips", {}).duplicate(true)
	boarded_since.assign(state.get("boarded_since", {}))
	combat.ground_progress = state.get("ground_progress", {}).duplicate()
	combat.probes = state.get("combat_probes", {}).duplicate(true)
	combat.bombing = state.get("bombing", {}).duplicate(true)
	combat.tank_sight = state.get("tank_sight", {}).duplicate(true)
	positions.clear()
	_board_now.clear()
