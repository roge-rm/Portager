extends SceneTree

## Checks callouts and awards: each callout fires on its own play (a midair
## disc kill, a kill past 150 m, a return near the enemy stand, a speed cap,
## an intercepted pass and a double kill) and not on a near miss, the new
## match stats round-trip through state and a snapshot delta, a client that
## missed the delta or an occupant change catches up from the refresh, the banner
## queue keeps 2 seconds between banners and drops ones over 4 seconds old,
## the HUD gives your team's callouts a feed line and only yours a banner,
## and awards go to the most, the lowest id on a tie, skip zeros and stop at
## four.
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . -s tests/callouts_test.gd

const STEP := 1.0 / 60.0
const STAND_0 := Vector3(-100.0, 0.0, 0.0)
const STAND_1 := Vector3(100.0, 0.0, 0.0)
const C := MatchResults.Callout

var checks := TestWorld.Checks.new()
var heard: Array[Array] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := _match()
	game.callout.connect(func(id: int, kind: int, amount: float) -> void: heard.append([id, kind, amount]))
	await physics_frame
	var people: Array[Soldier] = []
	for who: Node in game.entities.values():
		if who is Soldier:
			people.append(who)
	var a := people[0]
	var b := people[1]
	var c := people[2]
	var d := people[3]
	_midair(game, a, b)
	_long_shot(game, a, b)
	_double(game, a, b, c)
	_save_and_intercept(game, a, b)
	_speed_cap(game, a, d)
	_round_trip(game, a, d)
	_queue()
	_hud(game, a, d, b)
	_awards()
	checks.check(MatchProtocol.VERSION == 15, "protocol is 15")
	checks.check("callout" in MatchReplica.SIGNALS, "online clients replay callouts")
	checks.finish(self)


## A CTF match with a and d on team 0 and b and c on team 1. It only steps
## when the test says.
func _match() -> Match:
	var view := SubViewport.new()
	view.own_world_3d = true
	root.add_child(view)
	TestWorld.flat_ground(view)
	var game := Match.new(5)
	game.running = false
	game.spawns[0] = [Transform3D(Basis.IDENTITY, STAND_0 + Vector3(10.0, 0.5, 20.0))]
	game.spawns[1] = [Transform3D(Basis.IDENTITY, STAND_1 + Vector3(-10.0, 0.5, 20.0))]
	game.add_flag(0, STAND_0, STAND_0 + Vector3.UP * 2.0)
	game.add_flag(1, STAND_1, STAND_1 + Vector3.UP * 2.0)
	view.add_child(game)
	game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.2, 40.0)), TestWorld.Scripted.new())
	game.add_soldier(1, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.2, -40.0)), TestWorld.Scripted.new())
	game.add_soldier(1, Transform3D(Basis.IDENTITY, Vector3(5.0, 0.2, -40.0)), TestWorld.Scripted.new())
	game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(5.0, 0.2, 40.0)), TestWorld.Scripted.new())
	return game


func _revive(who: Soldier, at: Vector3) -> void:
	who.dead = false
	who.health = who.tuning.health_max
	who.global_position = at
	who.velocity = Vector3.ZERO
	who.grounded = true


## The callouts heard since the last call, as [id, kind].
func _take() -> Array:
	var got := heard.map(func(entry: Array) -> Array: return [entry[0], entry[1]])
	heard.clear()
	return got


func _shot(game: Match, from: Soldier, weapon: int, damage: float) -> Projectile:
	var shot := Projectile.new()
	shot.id = 900
	shot.weapon = weapon
	shot.shooter = from.entity_id
	shot.team = from.team
	shot.damage = damage
	shot.velocity = Vector3(0.0, 0.0, -60.0)
	shot.position = from.global_position
	return shot


func _midair(game: Match, a: Soldier, b: Soldier) -> void:
	_revive(a, Vector3(0.0, 0.2, 0.0))
	_revive(b, Vector3(0.0, 8.0, -20.0))
	b.grounded = false
	b.health = 1.0
	game._impact(_shot(game, a, Weapon.DISC, 50.0), b.centre(), Vector3.UP, b)
	checks.check(b.dead and _take() == [[a.entity_id, C.MIDAIR]], "a disc killing an airborne enemy is a midair callout")
	checks.check(game.results.best(a.entity_id, MatchResults.Best.MIDAIRS) == 1, "and counts a midair")
	# A hit on the ground, and an airborne hit that doesn't kill, are no callout.
	game.tick += 1000
	_revive(b, Vector3(0.0, 0.2, -20.0))
	b.health = 1.0
	game._impact(_shot(game, a, Weapon.DISC, 50.0), b.centre(), Vector3.UP, b)
	_revive(b, Vector3(0.0, 8.0, -20.0))
	b.grounded = false
	game._impact(_shot(game, a, Weapon.DISC, 5.0), b.centre(), Vector3.UP, b)
	var got := _take()
	checks.check(got.is_empty() and game.results.best(a.entity_id, MatchResults.Best.MIDAIRS) == 2, "a grounded kill isn't a midair, an airborne hit still counts one")
	game.tick += 1000


func _long_shot(game: Match, a: Soldier, b: Soldier) -> void:
	_revive(a, Vector3(0.0, 0.2, 0.0))
	_revive(b, Vector3(0.0, 0.2, -170.0))
	game.damage(b, 1000.0, a.entity_id, Weapon.SNIPER, a.global_position)
	var got := heard.duplicate()
	checks.check(_take() == [[a.entity_id, C.LONG_SHOT]] and absf(got[0][2] - 170.0) < 1.0, "a kill from 170 m is a long shot")
	checks.check(game.results.best(a.entity_id, MatchResults.Best.LONG_KILLS) == 1, "and counts a long kill")
	game.tick += 1000
	_revive(b, Vector3(0.0, 0.2, -120.0))
	game.damage(b, 1000.0, a.entity_id, Weapon.SNIPER, a.global_position)
	game.tick += 1000
	_revive(b, Vector3(0.0, 0.2, -170.0))
	game.damage(b, 1000.0, a.entity_id, Weapon.MINE, a.global_position)
	checks.check(_take().is_empty(), "a kill from 120 m or a far mine isn't")
	game.tick += 1000


func _double(game: Match, a: Soldier, b: Soldier, c: Soldier) -> void:
	_revive(b, Vector3(0.0, 0.2, -20.0))
	_revive(c, Vector3(5.0, 0.2, -20.0))
	game.damage(b, 1000.0, a.entity_id, Weapon.CHAINGUN, a.global_position)
	game.tick += 170
	game.damage(c, 1000.0, a.entity_id, Weapon.CHAINGUN, a.global_position)
	checks.check(_take() == [[a.entity_id, C.DOUBLE]], "two kills within 3 seconds is a double")
	game.tick += 10
	_revive(b, Vector3(0.0, 0.2, -20.0))
	game.damage(b, 1000.0, a.entity_id, Weapon.CHAINGUN, a.global_position)
	game.tick += 200
	_revive(c, Vector3(5.0, 0.2, -20.0))
	game.damage(c, 1000.0, a.entity_id, Weapon.CHAINGUN, a.global_position)
	checks.check(_take().is_empty(), "a third kill right after isn't another, nor two over 3 seconds apart")
	game.tick += 1000


func _save_and_intercept(game: Match, a: Soldier, b: Soldier) -> void:
	var ours := game.flags[0]
	_revive(b, STAND_1 + Vector3(0.0, 0.2, 30.0))
	game._take_flag(ours, b)
	game._drop_flag(ours, b)
	ours.global_position = STAND_1 + Vector3(0.0, 0.5, 30.0)
	game._return_flag(ours, a.entity_id)
	checks.check(_take() == [[a.entity_id, C.SAVE]], "a return 30 m from the enemy stand is a save")
	game._take_flag(ours, b)
	b.global_position = Vector3(0.0, 0.2, 0.0)
	game._drop_flag(ours, b)
	ours.global_position = Vector3(0.0, 0.5, 0.0)
	game._return_flag(ours, a.entity_id)
	checks.check(_take().is_empty(), "a return in midfield isn't")
	game._take_flag(ours, b)
	game.pass_flag(b)
	checks.check(ours.in_flight(), "the carrier threw a pass")
	game._return_flag(ours, a.entity_id)
	checks.check(_take() == [[a.entity_id, C.INTERCEPT]], "touching an enemy pass in flight is an intercept")
	game.tick += 1000


func _speed_cap(game: Match, a: Soldier, d: Soldier) -> void:
	var theirs := game.flags[1]
	_revive(a, STAND_1 + Vector3(0.0, 0.2, 1.0))
	var start := game.tick
	game._take_flag(theirs, a)
	checks.check(game.results.runs.get(1) == start, "a grab from the stand starts the run")
	# A pass to a teammate 25 m away.
	_revive(d, a.global_position + Vector3(0.0, 0.0, -25.0))
	a.yaw = 0.0
	a.pitch = 0.3
	game.pass_flag(a)
	game._catch_flag(theirs, d)
	var length := game.results.best(a.entity_id, MatchResults.Best.LONGEST_PASS)
	checks.check(theirs.carrier_id == d.entity_id and length > 20.0 and length < 30.0, "a caught pass records its length (%.1f m)" % length)
	game.tick += 600
	game.results.raise_best(game, d.entity_id, MatchResults.Best.TOP_SPEED, 25.0)
	d.velocity = Vector3(30.0, 0.0, 0.0)
	game._capture(theirs, d)
	var got := heard.duplicate()
	checks.check(_take() == [[d.entity_id, C.SPEED_CAP]] and is_equal_approx(got[0][2], 30.0), "a capture above your top speed is a speed cap")
	checks.check(is_equal_approx(game.results.best(d.entity_id, MatchResults.Best.FASTEST_CAPTURE), 10.0), "grab to capture is 10 s")
	# Slower than your top speed: no callout, and a slower run keeps the best.
	_revive(d, STAND_1 + Vector3(0.0, 0.2, 1.0))
	game._take_flag(theirs, d)
	game.tick += 900
	d.velocity = Vector3(22.0, 0.0, 0.0)
	game._capture(theirs, d)
	checks.check(_take().is_empty() and is_equal_approx(game.results.best(d.entity_id, MatchResults.Best.FASTEST_CAPTURE), 10.0), "a slower capture isn't, and keeps the fastest")
	game._step_top_speed([a.entity_id, d.entity_id])
	checks.check(is_equal_approx(game.results.best(d.entity_id, MatchResults.Best.TOP_SPEED), 25.0), "top speed keeps the highest")
	d.velocity = Vector3(0.0, 0.0, 41.0)
	game._step_top_speed([a.entity_id, d.entity_id])
	checks.check(is_equal_approx(game.results.best(d.entity_id, MatchResults.Best.TOP_SPEED), 41.0), "and rises with a faster tick")


func _round_trip(game: Match, a: Soldier, d: Soldier) -> void:
	var full := game.results.get_state(true)
	var copy := MatchResults.new()
	copy.set_state(full)
	checks.check(copy.bests == game.results.bests and copy.last_kill == game.results.last_kill and copy.throws == game.results.throws
		and copy.runs == game.results.runs and copy.best_ticks == game.results.best_ticks, "the new stats round-trip through state")
	# A client holding an old copy takes what changed lately, plus a few
	# others' bests in turn.
	var client := MatchResults.new()
	client.set_state(game.results.get_state(false))
	game.tick += 1000
	game.results.raise_best(game, a.entity_id, MatchResults.Best.TOP_SPEED, 55.0)
	var snapshot: Dictionary = game.get_state(false, true).results
	checks.check(snapshot.bests.has(a.entity_id) and snapshot.bests.size() <= 1 + MatchResults.REFRESH_BESTS and snapshot.get("bests_delta", false),
		"a snapshot sends the bests that changed and a few more")
	client.set_state(snapshot)
	checks.check(client.bests == game.results.bests, "and the client ends up with them all")
	checks.check(not game.get_state(false, false).results.has("bests_delta"), "a full state sends them all")
	# A client that misses every snapshot in the window still catches up.
	var late := MatchResults.new()
	late.set_state(game.results.get_state(false))
	game.tick += 10
	game.results.raise_best(game, d.entity_id, MatchResults.Best.TOP_SPEED, 47.0)
	game.results.add_best(game, a.entity_id, MatchResults.Best.MIDAIRS)
	game.tick += MatchResults.BEST_WINDOW * 3
	_catch_up(game, late)
	checks.check(late.bests == game.results.bests, "a client that missed the window gets the bests from the refresh")
	# A new occupant starts empty on the client too, even one that missed it.
	game.tick += 1000
	game.change_occupant(d)
	client.set_state(game.get_state(false, true).results)
	checks.check(client.bests[d.entity_id] == MatchResults.empty_best() and game.results.former[-1].bests[MatchResults.Best.TOP_SPEED] == 47.0, "a new occupant's bests start empty, the old ones go with them")
	checks.check(late.bests[d.entity_id][MatchResults.Best.TOP_SPEED] == 47.0, "a client that misses the change still has the old ones")
	game.tick += MatchResults.BEST_WINDOW * 3
	_catch_up(game, late)
	checks.check(late.bests[d.entity_id] == MatchResults.empty_best() and late.bests == game.results.bests, "until the refresh clears them")
	# Once the match is over each snapshot has every best.
	game.over = true
	var final: Dictionary = game.get_state(false, true).results
	game.over = false
	checks.check(not final.has("bests_delta") and final.bests == game.results.bests, "a snapshot after the match ends has all the bests")


## Sends snapshots outside the window until every soldier with bests has had
## a refresh.
func _catch_up(game: Match, client: MatchResults) -> void:
	for n in ceili(game.results.bests.size() / float(MatchResults.REFRESH_BESTS)):
		game.tick += 4
		client.set_state(game.get_state(false, true).results)


func _queue() -> void:
	var queue := CalloutQueue.new()
	queue.push("One", 0.0)
	queue.push("Two", 0.1)
	queue.push("Three", 0.2)
	checks.check(queue.update(0.0) and queue.words == "One", "the first banner shows")
	checks.check(not queue.update(1.9) and queue.words == "", "one at a time, with 2 seconds between them")
	checks.check(queue.update(2.0) and queue.words == "Two", "the next shows 2 seconds later")
	checks.check(queue.update(4.0) and queue.words == "Three", "a banner 3.8 s old still shows")
	queue.push("Old", 4.5)
	queue.push("Older", 4.6)
	checks.check(not queue.update(8.7) and queue.words == "" and queue.waiting.is_empty(), "banners waiting over 4 seconds are dropped")
	checks.check(queue.alpha(10.0) == 0.0, "nothing shows when the queue is empty")


func _hud(game: Match, a: Soldier, d: Soldier, b: Soldier) -> void:
	var hud := Hud.new()
	hud.soldier = a
	hud.watch(game)
	game.callout.emit(d.entity_id, C.DOUBLE, 0.0)
	checks.check(hud.feed_text().back() == d.display_name + " double kill" and hud.callouts.waiting.is_empty(), "a teammate's callout is a feed line with no banner")
	game.callout.emit(b.entity_id, C.MIDAIR, 0.0)
	checks.check(hud.feed_text().size() == 1, "an enemy's callout shows nothing")
	game.callout.emit(a.entity_id, C.LONG_SHOT, 182.4)
	checks.check(hud.feed_text().back() == "You long shot, 182 m" and hud.callouts.waiting.size() == 1 and hud.callouts.waiting[0].words == "Long shot", "your callout is a feed line and a banner")
	hud.free()


func _awards() -> void:
	var results := MatchResults.new()
	var none := results.awards([1, 2, 3])
	checks.check(none.is_empty(), "no awards with no results")
	# 3 and 5 tie on captures: the earlier id gets it.
	for id in [3, 5, 7]:
		results.counts[id] = MatchResults.empty_row()
		results.bests[id] = MatchResults.empty_best()
	results.counts[5][MatchResults.Stat.CAPTURES] = 2
	results.counts[3][MatchResults.Stat.CAPTURES] = 2
	results.counts[7][MatchResults.Stat.REPAIRS] = 1
	var picks := results.awards([7, 5, 3])
	checks.check(picks.size() == 2 and picks[0].award == 0 and picks[0].id == 3 and picks[0].value == 2.0, "a tie goes to the earliest id")
	checks.check(picks[1].award == 4 and picks[1].id == 7, "awards with zero are skipped")
	results.bests[5][MatchResults.Best.TOP_SPEED] = 60.0
	results.bests[7][MatchResults.Best.MIDAIRS] = 3
	results.counts[7][MatchResults.Stat.RETURNS] = 2
	results.counts[5][MatchResults.Stat.PASSES] = 1
	picks = results.awards([3, 5, 7])
	var names := picks.map(func(pick: Dictionary) -> String: return MatchResults.AWARDS[pick.award])
	checks.check(picks.size() == 4 and names == ["Top runner", "Fastest skier", "Sharpshooter", "Anchor"], "at most four, best result first (%s)" % [names])
	checks.check(MatchResults.award_text(1, 59.6) == "60 m/s" and MatchResults.award_text(0, 2.0) == "2", "award numbers read plainly")
