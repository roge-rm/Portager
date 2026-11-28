class_name VehicleFleet
extends RefCounted

const BOARD_REACH := 3.0
const RETURN_AFTER := 30.0
const SHOT_INHERIT := 0.38
## Closing speed in m/s below which a bump does no damage.
const IMPACT_SPEED := 8.0
## A ram is survivable at full health even in light armour.
const MAX_RAM_DAMAGE := 70.0
## A shove can briefly separate the soldier from the hull as it passes.
const RAM_REPEAT_TICKS := 18
## How much more a towed flag weighs on an aircraft than on a ground hull,
## and the share of it a Crawler feels towing Haul's pod.
const AIR_TOW_LOAD := 6.0
const CRAWLER_TOW_LOAD := 0.1
## The share of the pod's weight a Dray feels with it in the bed.
const DRAY_BED_LOAD := 0.25
## A Dray won't unfold within this many metres of a flag stand or pod drop.
const DRAY_STAND_CLEAR := 40.0
## Where a Dray's station pad goes: this far behind its tail, in metres.
const DRAY_PAD_GAP := 1.5

var game: Match
var pads: Dictionary[int, VehiclePad] = {}
var hulls: Dictionary[int, Vehicle] = {}
var _commands: Dictionary[int, PlayerCommand] = {}


func _init(match_node: Match) -> void:
	game = match_node


func add_pad(team: int, kind: Vehicle.Kind, at: Vector3, yaw: float) -> VehiclePad:
	var pad := _make_pad(game.next_id, team, kind, at, yaw)
	game.next_id += 1
	return pad


func _make_pad(id: int, team: int, kind: Vehicle.Kind, at: Vector3, yaw: float) -> VehiclePad:
	var pad := VehiclePad.new()
	pad.entity_id = id
	pad.team = team
	pad.kind = kind
	pad.position = at
	pad.yaw = yaw
	game.add_child(pad)
	pads[id] = pad
	return pad


func _make_hull(id: int, pad: VehiclePad, at: Vector3) -> Vehicle:
	var hull := Vehicle.new()
	hull.entity_id = id
	hull.pad_id = pad.entity_id
	hull.kind = pad.kind
	hull.team = pad.team
	hull.health = Vehicle.MAX_HEALTH[pad.kind]
	hull.yaw = pad.yaw
	hull.gun_yaw = pad.yaw
	hull.position = at
	hull.crew.resize(Vehicle.SEATS[pad.kind])
	hull.crew.fill(0)
	game.add_child(hull)
	hulls[id] = hull
	pad.hull_id = id
	return hull


## The usable hull closest to the soldier, or its requested hull for a bot.
## Used for the prompt as well as the boarding command during the tick.
func nearby(who: Soldier, requested := 0) -> Vehicle:
	if who.dead or who.vehicle_id != 0 or game.carried_flag(who.entity_id) != null:
		return null
	var best: Vehicle = null
	var best_distance := BOARD_REACH
	for hull: Vehicle in hulls.values():
		if requested != 0 and hull.entity_id != requested:
			continue
		if not can_board(hull, who.team) or hull.open_seat() < 0 or hull.velocity.length() > Vehicle.BOARD_SPEED:
			continue
		var at := who.centre()
		var distance := hull.distance_to_body(at)
		if distance <= best_distance and game.line_clear(at, hull.seat_eye(0)):
			if distance < best_distance or best == null or hull.entity_id < best.entity_id:
				best = hull
				best_distance = distance
	return best


## True if someone on team can get in: a hull of their own team, or an empty
## one from a neutral pad.
func can_board(hull: Vehicle, team: int) -> bool:
	if hull.team == team:
		return true
	var pad: VehiclePad = pads.get(hull.pad_id)
	return pad != null and pad.neutral() and hull.empty()


## Handles boarding before walking and keeps commands for crew until the
## hulls have moved. Every foot soldier still simulates in entity order.
func command(who: Soldier, input: PlayerCommand, delta: float) -> void:
	var pressed := input.has(PlayerCommand.BOARD) and not who.board_held
	who.board_held = input.has(PlayerCommand.BOARD)
	var hull: Vehicle = hulls.get(who.vehicle_id)
	if hull == null and pressed and not game.over:
		hull = nearby(who, input.board_id)
		if hull != null:
			var seat := hull.open_seat()
			hull.set_team(who.team)
			hull.crew[seat] = who.entity_id
			hull.unattended = 0.0
			who.mount(hull.entity_id, seat)
	elif hull != null and (pressed or who.dead):
		if eject(hull, who, who.dead):
			hull = null
		elif who.dead:
			who.mount(0, -1)
			hull = null
	if hull == null:
		who.simulate(input, delta)
	else:
		_commands[who.entity_id] = input


func step(delta: float) -> void:
	var ids := hulls.keys()
	ids.sort()
	var crashed_pairs: Dictionary[Vector2i, bool] = {}
	for id: int in ids:
		var hull: Vehicle = hulls.get(id)
		if hull == null:
			continue
		var pad := pads[hull.pad_id]
		if hull.position.y < -200.0:
			damage(hull, hull.health, 0, -1, Weapon.DISC)
			continue
		if hull.step_fold(delta):
			_open_station(hull)
		if hull.empty() and hull.velocity.length_squared() < 0.001 and hull.kick.length_squared() < 0.001 and hull.position.distance_to(pad.position) < 4.0:
			# A parked Skiff still rises and settles with the tide.
			if not hull.hovers() or absf(floor_at(hull, hull.position) + Vehicle.ride_height(hull.kind) - hull.position.y) < 0.02:
				continue
		var pilot: PlayerCommand = _commands.get(hull.crew[0])
		var probe := hull.position
		if not hull.flies() and pilot != null and pilot.move.length_squared() > 0.01:
			var to := Basis(Vector3.UP, hull.yaw) * Vector3(pilot.move.x, 0.0, -pilot.move.y)
			probe += to.normalized() * Vehicle.SIZE[hull.kind].z * 0.49
		var floor_y := maxf(floor_at(hull, hull.position), floor_at(hull, probe)) if probe != hull.position else floor_at(hull, probe)
		var start := hull.global_position
		var towed := game.towed_by(id)
		var load := 0.0
		if not game.settings.classic_flag:
			load = tow_load(hull) if towed != null else (Flag.CARGO_MASS if _carries_flag(hull) else 0.0)
		var ceiling := tow_ceiling(hull.kind) if towed != null and hull.flies() else Vehicle.ALTITUDE_LIMIT
		var wind := game.world_state.wind_at(hull.position) if hull.flies() or hull.hovers() else Vector3.ZERO
		var wall := Vector3.ZERO if hull.flies() or hull.hovers() else _deep_water_ahead(hull, pilot)
		var incoming := hull.drive(pilot, floor_y, delta, load, wind, wall, ceiling)
		if not game.over:
			if pilot != null and incoming.length_squared() > IMPACT_SPEED * IMPACT_SPEED:
				_ram_soldiers(hull, start, incoming)
			_crash(hull, incoming, crashed_pairs)
		if not hulls.has(id):
			continue
		for seat in hull.crew.size():
			var rider := game.soldier(hull.crew[seat])
			if rider == null:
				continue
			var input: PlayerCommand = _commands.get(rider.entity_id)
			_sync_rider(hull, rider, seat)
			if input == null:
				continue
			# A Dray's driver unfolds and folds it with Use or Deploy.
			if seat == 0 and hull.kind == Vehicle.Kind.DRAY:
				var want := input.has(PlayerCommand.USE) or input.has(PlayerCommand.DEPLOY)
				if want and not rider.use_held and not game.over:
					toggle_fold(hull, rider)
				rider.use_held = want
			# The driver lets a towed flag go with Pass, and a Skiff's rear seat
			# passes a flag it caught.
			var pressed := input.has(PlayerCommand.PASS) and not rider.pass_held
			rider.pass_held = input.has(PlayerCommand.PASS)
			if pressed and seat == 0:
				game.release_tow(hull.entity_id)
			elif pressed:
				game.pass_flag(rider)
			rider.simulate_rider(input, delta, hull.uses_personal_weapon(seat))
			if seat == hull.weapon_seat() and Vehicle.WEAPONS[hull.kind] >= 0:
				hull.aim(input, delta)
				if input.has(PlayerCommand.FIRE) and hull.cooldown <= 0.0:
					_fire(hull, rider)
		if hull.empty() and hull.position.distance_to(pad.position) > 8.0 and not hull.parked():
			hull.unattended += delta
			if hull.unattended >= RETURN_AFTER:
				_remove_hull(hull)
	_commands.clear()
	for pad: VehiclePad in pads.values():
		if pad.hull_id != 0 or not game.powered(pad.team):
			continue
		pad.remaining = maxf(0.0, pad.remaining - delta)
		if pad.remaining <= 0.0:
			_spawn(pad)


## How high an aircraft's middle can go over the ground while it tows: its
## hitch a cable length up.
static func tow_ceiling(kind: int) -> float:
	return Flag.TOW_LENGTH + Vehicle.SIZE[kind].y * 0.5


## True if someone aboard carries a flag or the pod, a Skiff's rear seat
## after a catch.
func _carries_flag(hull: Vehicle) -> bool:
	for seat in range(1, hull.crew.size()):
		if hull.crew[seat] != 0 and game.carried_flag(hull.crew[seat]) != null:
			return true
	return false


## The extra mass in kg a towed flag or pod puts on a hull.
static func tow_load(hull: Vehicle) -> float:
	if hull.flies():
		return Flag.CARGO_MASS * AIR_TOW_LOAD
	if hull.kind == Vehicle.Kind.DRAY:
		return Flag.CARGO_MASS * DRAY_BED_LOAD
	return Flag.CARGO_MASS * (CRAWLER_TOW_LOAD if hull.kind == Vehicle.Kind.TANK else 1.0)


## A Dray's driver pressed Use: it starts to unfold if it can, or folds up
## if it's open or opening.
func toggle_fold(hull: Vehicle, driver: Soldier) -> void:
	if hull.opening:
		hull.opening = false
		_close_station(hull)
		game.dray_folded.emit(hull.entity_id, false)
		return
	var problem := park_problem(hull)
	if problem.is_empty():
		hull.opening = true
		game.dray_folded.emit(hull.entity_id, true)
	else:
		game.deploy_result.emit(driver.entity_id, problem)


## Why a Dray can't unfold where it is, or empty if it can: it has to be
## stopped on fairly level dry ground, with nothing in its bed and clear of
## the flag stands and pod drops.
func park_problem(hull: Vehicle) -> String:
	if Vector2(hull.velocity.x, hull.velocity.z).length() > Vehicle.PARK_SPEED:
		return "Stop to unfold"
	if game.towed_by(hull.entity_id) != null:
		return "Unload the bed to unfold"
	var here := Vector2(hull.position.x, hull.position.z)
	for spot: Vector3 in game.stands.values() + game.drops.values():
		if here.distance_to(Vector2(spot.x, spot.z)) < DRAY_STAND_CLEAR:
			return "Too close to a stand to unfold"
	if not level_for_dray(hull.position, hull.yaw):
		return "Find level ground to unfold"
	return ""


## True if a Dray at a spot and yaw sits on fairly level dry ground with
## room for its station pad behind it.
func level_for_dray(at: Vector3, yaw: float) -> bool:
	var size := Vehicle.SIZE[Vehicle.Kind.DRAY]
	var basis := Basis(Vector3.UP, yaw)
	var top := at + Vector3.UP * 4.0
	var middle := game.world_ray(top, top + Vector3.DOWN * 160.0, Match.WORLD_LAYER)
	if middle.is_empty() or (middle.normal as Vector3).y < Vehicle.PARK_NORMAL:
		return false
	var low: float = middle.position.y
	var high: float = middle.position.y
	var tail := size.z * 0.5 + DRAY_PAD_GAP
	for corner: Vector3 in [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(-0.5, 0, 0.5), Vector3(0.5, 0, 0.5), Vector3(0, 0, tail / size.z)]:
		var y := ground_at(top + basis * (corner * size))
		low = minf(low, y)
		high = maxf(high, y)
	if high - low > Vehicle.PARK_STEP:
		return false
	return game.world_state.water_level_at(at) < low + 0.1


## Where an open Dray's station pad sits: on the ground behind its tail.
func dray_pad_spot(hull: Vehicle) -> Vector3:
	var at := hull.global_transform * Vector3(0.0, 0.0, Vehicle.SIZE[hull.kind].z * 0.5 + DRAY_PAD_GAP)
	at.y = ground_at(at + Vector3.UP * 2.0)
	return at


func _open_station(hull: Vehicle) -> void:
	if hull.station_id == 0:
		hull.station_id = game.add_station(hull.team, dray_pad_spot(hull), 0, -1, hull.entity_id).entity_id


func _close_station(hull: Vehicle) -> void:
	if hull.station_id != 0:
		game.remove_station(hull.station_id)
		hull.station_id = 0


## The flat way a ground vehicle is heading, by its speed or else its
## driver's push, if water ahead is deeper than Vehicle.FORD_DEPTH and no
## shallower than under it, so it can always back out. Zero otherwise.
func _deep_water_ahead(hull: Vehicle, pilot: PlayerCommand) -> Vector3:
	var world := game.world_state
	if world.tide_cm == WorldState.DRY_CM:
		return Vector3.ZERO
	var way := Vector3(hull.velocity.x, 0.0, hull.velocity.z)
	if way.length_squared() < 0.25:
		if pilot == null or pilot.move.length_squared() < 0.01:
			return Vector3.ZERO
		way = Basis(Vector3.UP, hull.yaw) * Vector3(pilot.move.x, 0.0, -pilot.move.y)
	way = way.normalized()
	var ahead := hull.position + way * (Vehicle.SIZE[hull.kind].z * 0.5 + 2.0)
	var level := world.water_level_at(ahead)
	var deep := level - ground_at(ahead)
	if deep <= Vehicle.FORD_DEPTH:
		return Vector3.ZERO
	var here := world.water_level_at(hull.position) - ground_at(hull.position)
	return way if deep >= here - 0.05 else Vector3.ZERO


## What a hull rides on at a spot: the ground, or for the Skiff the water
## if it's higher.
func floor_at(hull: Vehicle, at: Vector3) -> float:
	var ground := ground_at(at)
	if hull.hovers():
		return maxf(ground, game.world_state.water_level_at(at))
	return ground


func ground_at(at: Vector3) -> float:
	var hit := game.world_ray(at + Vector3.UP * 2.0, at + Vector3.DOWN * 155.0, Match.WORLD_LAYER)
	return hit.position.y if not hit.is_empty() else at.y - 155.0


## Sweep the hull's travelled segment against foot soldiers' body extents.
## The hull still slides past a soldier instead of stopping on their collider.
func _ram_soldiers(hull: Vehicle, start: Vector3, incoming: Vector3) -> void:
	var motion := hull.global_position - start
	if motion.length_squared() < 0.0001:
		return
	var basis := hull.global_basis
	var local_motion := basis.transposed() * motion
	var half := Vehicle.SIZE[hull.kind] * 0.5
	var reach := half.length() + motion.length() + 1.5
	var reach_sq := reach * reach
	var driver := hull.crew[0]
	var weight := sqrt(Vehicle.MASS[hull.kind] / Vehicle.MASS[Vehicle.Kind.GUNSHIP])
	for id: int in game.entities:
		var victim := game.entities[id] as Soldier
		if victim.dead or victim.team == hull.team or victim.vehicle_id != 0 or game.tick < hull.ram_until.get(id, 0):
			continue
		var target := victim.centre()
		if start.distance_squared_to(target) > reach_sq:
			continue
		var end := hull.to_local(target)
		var before := end + local_motion
		var extent := half + Vector3(victim.tuning.radius, victim.tuning.height * 0.5, victim.tuning.radius)
		var box := AABB(-extent, extent * 2.0)
		if box.has_point(before):
			continue
		var contact: Variant = box.intersects_segment(before, end)
		if contact == null:
			continue
		var surface: Vector3 = contact / extent
		var axis := surface.abs().max_axis_index()
		var outward := Vector3.ZERO
		outward[axis] = signf(surface[axis])
		var normal := basis * outward
		var speed := (incoming - victim.velocity).dot(normal)
		if speed <= IMPACT_SPEED or motion.dot(normal) <= 0.0:
			continue
		var contact_center := target - basis * (contact as Vector3)
		if not game.world_ray(contact_center, target, hull.collision_mask, [hull.get_rid()]).is_empty():
			continue
		var amount := minf(MAX_RAM_DAMAGE, (speed - IMPACT_SPEED) * 3.0 * weight)
		hull.ram_until[id] = game.tick + RAM_REPEAT_TICKS
		victim.push(normal * amount * 0.12 * victim.tuning.mass)
		game.damage(victim, amount, driver, Weapon.VEHICLE_IMPACT, contact_center)


func _crash(hull: Vehicle, incoming: Vector3, pairs: Dictionary[Vector2i, bool]) -> void:
	# drive() skips move_and_slide() when stationary, so its contacts can be old.
	if incoming.length_squared() <= 0.0004:
		return
	var wall_speed := 0.0
	for i in hull.get_slide_collision_count():
		var contact := hull.get_slide_collision(i)
		var normal := contact.get_normal()
		hull.velocity -= normal * minf(0.0, hull.velocity.dot(normal))
		var other := contact.get_collider() as Vehicle
		if other == null:
			wall_speed = maxf(wall_speed, -incoming.dot(normal))
			continue
		if not hulls.has(other.entity_id):
			continue
		var speed := (other.velocity - incoming).dot(normal)
		if speed <= IMPACT_SPEED:
			continue
		var pair := Vector2i(mini(hull.entity_id, other.entity_id), maxi(hull.entity_id, other.entity_id))
		if pairs.has(pair):
			continue
		pairs[pair] = true
		var own_mass := Vehicle.MASS[hull.kind]
		var other_mass := Vehicle.MASS[other.kind]
		# The normal points towards this hull. Stop the other one driving back
		# into the same impact on its turn, while preserving sideways motion.
		other.velocity -= normal * maxf(0.0, other.velocity.dot(normal))
		var enemy := hull.team != other.team
		var driver := hull.crew[0] if enemy else 0
		var other_driver := other.crew[0] if enemy else 0
		_crash_damage(other, speed * own_mass / (own_mass + other_mass), driver)
		_crash_damage(hull, speed * other_mass / (own_mass + other_mass), other_driver)
		if not hulls.has(hull.entity_id):
			return
	_crash_damage(hull, wall_speed, 0)


func _crash_damage(hull: Vehicle, speed: float, driver: int) -> void:
	if speed <= IMPACT_SPEED:
		return
	var severity := (speed - IMPACT_SPEED) / 32.0
	var amount := Vehicle.MAX_HEALTH[hull.kind] * 0.55 * severity * severity
	damage(hull, amount, driver, -1, Weapon.VEHICLE_IMPACT)


func _spawn(pad: VehiclePad) -> void:
	var size := Vehicle.SIZE[pad.kind]
	var basis := Basis(Vector3.UP, pad.yaw)
	var floor_y := maxf(pad.position.y, ground_at(pad.position))
	if pad.kind == Vehicle.Kind.SKIFF:
		floor_y = maxf(floor_y, game.world_state.water_level_at(pad.position))
	for side: float in [-1, 1]:
		for end: float in [-1, 1]:
			var corner := pad.position + basis * Vector3(side * size.x * 0.49, 0, end * size.z * 0.49)
			floor_y = maxf(floor_y, ground_at(corner))
	var at := Vector3(pad.position.x, floor_y + Vehicle.ride_height(pad.kind), pad.position.z)
	var box := BoxShape3D.new()
	box.size = size
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = Transform3D(basis, at)
	query.collision_mask = Match.WORLD_LAYER | Match.SOLDIER_LAYER | Match.ASSET_LAYER | Vehicle.HULL_LAYER
	if game.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
		_make_hull(game.next_id, pad, at)
		game.next_id += 1


func _sync_rider(hull: Vehicle, who: Soldier, seat: int) -> void:
	who.position = hull.seat_eye(seat) - Vector3.UP * who.tuning.eye_height
	who.velocity = hull.velocity


func _fire(hull: Vehicle, shooter: Soldier) -> void:
	var slot := Vehicle.WEAPONS[hull.kind]
	var weapon := Weapon.all[slot]
	var drop := hull.kind == Vehicle.Kind.BOMBER
	var direction := Vector3.DOWN if drop else BaseAsset.direction(hull.gun_yaw, hull.gun_pitch)
	var start := hull.to_global(Vehicle.MUZZLE[hull.kind])
	var muzzle := start + direction * (0.3 if drop else 1.45)
	# A turret pointing through a wall cannot fire from the far side.
	if not game.line_clear(start, muzzle):
		return
	var shot := Projectile.new()
	shot.id = game.next_id
	game.next_id += 1
	shot.weapon = slot
	shot.shooter = shooter.entity_id
	shot.vehicle_id = hull.entity_id
	shot.team = shooter.team
	shot.position = muzzle
	shot.velocity = direction * weapon.speed + hull.velocity * SHOT_INHERIT
	if drop:
		shot.velocity = Vector3(hull.velocity.x * 0.72, minf(0.0, hull.velocity.y) - 5.0, hull.velocity.z * 0.72)
	shot.damage = weapon.damage
	shot.bounces_left = weapon.bounces
	game.projectiles.append(shot)
	hull.cooldown = 2.2 if drop else (1.35 if hull.kind == Vehicle.Kind.TANK else 0.38)
	game.fired.emit(shooter.entity_id, slot)


func damage(hull: Vehicle, amount: float, attacker: int, attacker_team: int, slot: int) -> void:
	if amount <= 0.0 or (attacker_team >= 0 and hull.team == attacker_team) or not hulls.has(hull.entity_id):
		return
	var loss := minf(hull.health, amount)
	hull.health -= loss
	if slot == Weapon.VEHICLE_IMPACT and loss > 0.0:
		game.release_tow(hull.entity_id)
		game.vehicle_crashed.emit(hull.crew[0], hull.global_position, loss)
	if hull.health > 0.0:
		return
	var at := hull.position
	for id in hull.crew.duplicate():
		var rider := game.soldier(id)
		if rider != null:
			var escaped := eject(hull, rider, true)
			if not escaped:
				rider.mount(0, -1)
			game.damage(rider, 45.0 if escaped else 1000.0, attacker, slot, at)
	_remove_hull(hull)
	game.impacted.emit(Weapon.MORTAR, at, Vector3.UP)


func eject(hull: Vehicle, who: Soldier, forced := false) -> bool:
	var at := _exit_point(hull, who)
	if at == Vector3.INF:
		if forced:
			hull.crew[who.vehicle_seat] = 0
		return false
	var airborne := hull.flies() and at.y - ground_at(at) > 4.0
	hull.crew[who.vehicle_seat] = 0
	who.mount(0, -1)
	who.position = at
	who.velocity = (hull.velocity * 0.65).limit_length(36.0)
	if airborne or forced:
		who.velocity.y = maxf(who.velocity.y, 9.0)
	return true


func _exit_point(hull: Vehicle, who: Soldier) -> Vector3:
	var shape := CapsuleShape3D.new()
	shape.radius = who.tuning.radius
	shape.height = who.tuning.height
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = Match.WORLD_LAYER | Match.ASSET_LAYER | Match.SOLDIER_LAYER | Vehicle.HULL_LAYER | Match.enemy_fields(who.team)
	var half := Vehicle.SIZE[hull.kind] * 0.5
	var side := half.x + who.tuning.radius + 0.55
	for offset in [Vector3(side, 0, 0), Vector3(-side, 0, 0), Vector3(0, 0, half.z + 1.0), Vector3(0, half.y + 0.45, 0)]:
		var at := hull.to_global(offset)
		var ray_end := at + Vector3.UP * who.tuning.height * 0.5
		query.transform.origin = ray_end
		var blocks := game.world_ray(hull.seat_eye(who.vehicle_seat), ray_end, query.collision_mask, [hull.get_rid(), who.get_rid()])
		if blocks.is_empty() and game.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			return at
	return Vector3.INF


func _remove_hull(hull: Vehicle) -> void:
	game.release_tow(hull.entity_id)
	_close_station(hull)
	var pad := pads[hull.pad_id]
	pad.hull_id = 0
	pad.remaining = Vehicle.RESPAWN[pad.kind]
	hulls.erase(hull.entity_id)
	game.remove_child(hull)
	hull.queue_free()


func get_state() -> Dictionary:
	var pad_states := {}
	for id in pads:
		pad_states[id] = pads[id].get_state()
	var hull_states := {}
	for id in hulls:
		hull_states[id] = hulls[id].get_state()
	return {"pads": pad_states, "hulls": hull_states}


func set_state(state: Dictionary) -> void:
	_commands.clear()
	var pad_states: Dictionary = state.get("pads", {})
	var hull_states: Dictionary = state.get("hulls", {})
	for id in hulls.keys():
		var hull := hulls[id]
		var saved: Dictionary = hull_states.get(id, {})
		if saved.is_empty() or saved.pad != hull.pad_id:
			game.remove_child(hull)
			hull.queue_free()
			hulls.erase(id)
	for id in pads.keys():
		if not pad_states.has(id):
			game.remove_child(pads[id])
			pads[id].queue_free()
			pads.erase(id)
	for id: int in pad_states:
		var saved: Dictionary = pad_states[id]
		if not pads.has(id):
			_make_pad(id, saved.team, saved.kind, saved.position, saved.yaw)
		pads[id].set_state(saved)
	for id: int in hull_states:
		var saved: Dictionary = hull_states[id]
		if not hulls.has(id):
			_make_hull(id, pads[saved.pad], saved.position)
		hulls[id].set_state(saved)
