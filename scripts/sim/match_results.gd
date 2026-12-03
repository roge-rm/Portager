class_name MatchResults
extends RefCounted

## Assists count kill assists and captures after your pass. Passes are
## passes a teammate caught or was handed.
enum Stat { KILLS, ASSISTS, GRABS, CAPTURES, RETURNS, STOPS, REPAIRS, ESCORTS, PASSES, DEATHS }
const HEADINGS := ["Kills", "Assists", "Grabs", "Captures", "Returns", "Stops", "Repairs", "Escorts", "Passes", "Deaths"]
## The order the results board shows them in a flag match.
const CTF_COLUMNS: Array[int] = [Stat.KILLS, Stat.ASSISTS, Stat.GRABS, Stat.CAPTURES, Stat.PASSES, Stat.RETURNS, Stat.STOPS, Stat.REPAIRS, Stat.ESCORTS]
## Haul has no flag to return, and its captures are hauls.
const HAUL_COLUMNS: Array[int] = [Stat.KILLS, Stat.ASSISTS, Stat.GRABS, Stat.CAPTURES, Stat.PASSES, Stat.STOPS, Stat.REPAIRS, Stat.ESCORTS]
const ASSIST_TICKS := 8 * 60
const ESCORT_RANGE := 35.0
const MAX_FORMER := 64

## Per soldier award and callout inputs, not table columns: midairs (a splash
## weapon's direct hit on an airborne enemy), kills from past LONG_SHOT_RANGE,
## top speed on foot in m/s, the longest caught pass in metres and the
## fastest grab to capture in seconds, 0 for none.
enum Best { MIDAIRS, LONG_KILLS, TOP_SPEED, LONGEST_PASS, FASTEST_CAPTURE }
## Callouts the match sends with Match.callout.
enum Callout { MIDAIR, LONG_SHOT, SAVE, SPEED_CAP, INTERCEPT, DOUBLE }
const CALLOUT_WORDS := ["Midair", "Long shot", "Save", "Speed cap", "Intercept", "Double"]
const LONG_SHOT_RANGE := 150.0
## A return this close to the enemy's stand is a save.
const SAVE_RANGE := 40.0
const DOUBLE_TICKS := 3 * 60
## A capture this fast or faster can be a speed cap, in m/s.
const SPEED_CAP_MIN := 20.0
const TICK_RATE := 60.0
## A snapshot sends the bests that changed in this many ticks.
const BEST_WINDOW := 60
## Each snapshot also resends this many soldiers' bests, taking turns by id,
## so a client that missed the window catches up.
const REFRESH_BESTS := 2
const AWARDS := ["Top runner", "Fastest skier", "Sharpshooter", "Anchor", "Mechanic", "Playmaker"]
## A good result for each award, so they rank against each other.
const AWARD_MARKS := [1.0, 40.0, 2.0, 3.0, 3.0, 3.0]
const MAX_AWARDS := 4

var counts := {}
var former: Array[Dictionary] = []
var hits := {}
var bests := {}
## Soldier id to the tick its bests last changed, for the snapshot.
var best_ticks := {}
## Soldier id to the tick of its last kill, for a double.
var last_kill := {}
## Flag team to the tick it left its stand or site.
var runs := {}
## Flag team to where its last pass was thrown from.
var throws := {}
## The id the last snapshot's refresh stopped at. Network only, not sim state.
var _refresh_after := 0


func damage(game: Match, victim: Soldier, attacker: int, amount: float) -> void:
	if game.over or amount <= 0.0 or game.soldier(attacker) == null or attacker == victim.entity_id:
		return
	if not hits.has(victim.entity_id):
		hits[victim.entity_id] = {}
	hits[victim.entity_id][attacker] = game.tick


## Returns true for the killer's second kill within DOUBLE_TICKS.
func kill(game: Match, victim: int, killer: int) -> bool:
	add(game, victim, Stat.DEATHS)
	if killer != victim:
		add(game, killer, Stat.KILLS)
	var enemy_team := 1 - game.soldier(victim).team
	var double := false
	if game.team_of(killer) == enemy_team:
		for id: int in hits.get(victim, {}):
			if id != killer and game.tick - hits[victim][id] <= ASSIST_TICKS:
				add(game, id, Stat.ASSISTS)
		if not game.over:
			double = last_kill.has(killer) and game.tick - last_kill[killer] <= DOUBLE_TICKS
			if double:
				last_kill.erase(killer)
			else:
				last_kill[killer] = game.tick
	hits.erase(victim)
	return double


func capture(game: Match, carrier: Soldier) -> void:
	add(game, carrier.entity_id, Stat.CAPTURES)
	for mate: Soldier in game.entities.values():
		if mate != carrier and mate.team == carrier.team and not mate.dead and mate.at().distance_to(carrier.at()) <= ESCORT_RANGE:
			add(game, mate.entity_id, Stat.ESCORTS)


func add(game: Match, id: int, stat: Stat) -> void:
	if game.over or game.soldier(id) == null:
		return
	if not counts.has(id):
		counts[id] = empty_row()
	elif counts[id].size() < HEADINGS.size():
		counts[id].append(0)
	counts[id][stat] += 1


func best(id: int, index: Best) -> float:
	return bests.get(id, empty_best())[index]


func add_best(game: Match, id: int, index: Best) -> void:
	set_best(game, id, index, best(id, index) + 1)


## Keeps a higher value, or a lower one for the fastest capture.
func raise_best(game: Match, id: int, index: Best, value: float) -> void:
	var now := best(id, index)
	var better := (value < now or now == 0.0) if index == Best.FASTEST_CAPTURE else value > now
	if better:
		set_best(game, id, index, value)


func set_best(game: Match, id: int, index: Best, value: float) -> void:
	if game.over or game.soldier(id) == null:
		return
	if not bests.has(id):
		bests[id] = empty_best()
	bests[id][index] = int(value) if index <= Best.LONG_KILLS else value
	best_ticks[id] = game.tick


static func empty_best() -> Array:
	return [0, 0, 0.0, 0.0, 0.0]


## The award's result for a soldier.
func award_value(id: int, award: int) -> float:
	var row: Array = counts.get(id, empty_row())
	match award:
		0:
			return row[Stat.CAPTURES]
		1:
			return best(id, Best.TOP_SPEED)
		2:
			return best(id, Best.MIDAIRS) + best(id, Best.LONG_KILLS)
		3:
			return row[Stat.RETURNS] + row[Stat.STOPS]
		4:
			return row[Stat.REPAIRS]
		_:
			return row[Stat.PASSES] + row[Stat.ASSISTS]


## Up to MAX_AWARDS awards for these soldiers, best result first: {award,
## id, value}. Each goes to the soldier with the most, the lowest id on a
## tie, and none goes to a result of zero.
func awards(ids: Array) -> Array[Dictionary]:
	var order := ids.duplicate()
	order.sort()
	var picks: Array[Dictionary] = []
	for award in AWARDS.size():
		var top := 0.0
		var winner := 0
		for id: int in order:
			var value := award_value(id, award)
			if value > top:
				top = value
				winner = id
		if winner != 0:
			picks.append({"award": award, "id": winner, "value": top, "rank": top / AWARD_MARKS[award]})
	picks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.rank > b.rank or (a.rank == b.rank and a.award < b.award))
	return picks.slice(0, MAX_AWARDS)


static func award_text(award: int, value: float) -> String:
	return "%d m/s" % roundi(value) if award == 1 else str(roundi(value))


## The column headings, with Hauls for Captures in Haul.
static func headings(haul: bool) -> Array:
	var words := HEADINGS.duplicate()
	if haul:
		words[Stat.CAPTURES] = "Hauls"
	return words


static func empty_row() -> Array:
	var row := []
	row.resize(HEADINGS.size())
	row.fill(0)
	return row


func change_occupant(who: Soldier, at_tick := 0) -> void:
	var id := who.entity_id
	if counts.has(id):
		former.append({"name": who.display_name, "team": who.team, "counts": counts[id], "bests": bests.get(id, empty_best())})
		counts.erase(id)
		if former.size() > MAX_FORMER:
			former.pop_front()
	if bests.has(id):
		# Kept as an empty row so a snapshot clears it on clients too.
		bests[id] = empty_best()
		best_ticks[id] = at_tick
	hits.erase(id)
	last_kill.erase(id)
	for attackers: Dictionary in hits.values():
		attackers.erase(id)


## since sends only the bests changed after that tick and the next
## REFRESH_BESTS soldiers' bests, for a snapshot, or all of them when it's
## negative.
func get_state(include_hits: bool, since := -1) -> Dictionary:
	var state := {"counts": counts.duplicate(true), "former": former.duplicate(true),
		"hits": hits.duplicate(true) if include_hits else {}}
	if since < 0:
		state["bests"] = bests.duplicate(true)
	else:
		var changed := {}
		for id: int in bests:
			if best_ticks.get(id, -1) > since:
				changed[id] = bests[id].duplicate()
		for id in _refresh_ids():
			changed[id] = bests[id].duplicate()
		state["bests"] = changed
		state["bests_delta"] = true
	if include_hits:
		state["best_ticks"] = best_ticks.duplicate()
		state["last_kill"] = last_kill.duplicate()
		state["runs"] = runs.duplicate()
		state["throws"] = throws.duplicate()
	return state


## The next REFRESH_BESTS soldiers with bests after the last refresh, in id
## order, going round to the lowest after the highest.
func _refresh_ids() -> Array[int]:
	var ids: Array[int] = []
	ids.assign(bests.keys())
	ids.sort()
	var picked: Array[int] = []
	var count := mini(REFRESH_BESTS, ids.size())
	var start := ids.bsearch(_refresh_after + 1)
	for n in count:
		picked.append(ids[(start + n) % ids.size()])
	if not picked.is_empty():
		_refresh_after = picked[-1]
	return picked


func set_state(state: Dictionary) -> void:
	counts = state.get("counts", {}).duplicate(true)
	former.assign(state.get("former", []).duplicate(true))
	hits = state.get("hits", {}).duplicate(true)
	var sent: Dictionary = state.get("bests", {})
	if state.get("bests_delta", false):
		for id: int in sent:
			bests[id] = sent[id].duplicate()
	else:
		bests = sent.duplicate(true)
	best_ticks = state.get("best_ticks", {}).duplicate()
	last_kill = state.get("last_kill", {}).duplicate()
	runs = state.get("runs", {}).duplicate()
	throws = state.get("throws", {}).duplicate()
