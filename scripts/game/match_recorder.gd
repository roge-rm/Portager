class_name MatchRecorder
extends RefCounted

## Watches the match you're playing and adds it to your profile when it ends.
## Local and online matches count; drills, ski practice and bot runs don't
## use it.

var profile: Profile
## Records set by this match, as Profile.RECORDS keys.
var new_records: Array[String] = []
var _game: Match
var _player: Soldier
var _longest_kill := 0.0
var _done := false
## The tick you joined at, for the time played.
var _joined := 0


func _init(game: Match, player: Soldier) -> void:
	_game = game
	_player = player
	_joined = game.tick
	game.killed.connect(_on_killed)


## Your kills of the other team by a weapon, for the longest kill record.
func _on_killed(victim_id: int, killer_id: int, weapon: int) -> void:
	var killer := _game.soldier(killer_id)
	var victim := _game.soldier(victim_id)
	if _player == null or killer_id != _player.entity_id or killer == null or victim == null or killer.team == victim.team:
		return
	if weapon < 0 or weapon == Weapon.MINE:
		return
	_longest_kill = maxf(_longest_kill, killer.global_position.distance_to(victim.global_position))


## Seconds you played in this match, from your join or the end of the
## countdown, whichever is later.
func played_seconds() -> float:
	return maxi(_game.tick - maxi(_joined, _game.countdown_end), 0) / MatchResults.TICK_RATE


## Adds the finished match to the profile, once. Returns the records set.
func finish(winner: int, map_title: String) -> Array[String]:
	if _done or _player == null:
		return new_records
	_done = true
	var results := _game.results
	var row: Array = results.counts.get(_player.entity_id, MatchResults.empty_row())
	var flags: int = row[MatchResults.Stat.CAPTURES]
	var id := _player.entity_id
	var stats := {
		"won": winner == _player.team,
		"captures": 0 if _game.haul() else flags,
		"hauls": flags if _game.haul() else 0,
		"kills": row[MatchResults.Stat.KILLS],
		"passes": row[MatchResults.Stat.PASSES],
		"midairs": results.best(id, MatchResults.Best.MIDAIRS),
		"seconds": played_seconds(),
		"top_speed": results.best(id, MatchResults.Best.TOP_SPEED),
		"fastest_capture": results.best(id, MatchResults.Best.FASTEST_CAPTURE),
		"longest_pass": results.best(id, MatchResults.Best.LONGEST_PASS),
		"longest_kill": _longest_kill,
	}
	profile = Profile.load_file()
	new_records = profile.add_match(stats, map_title, Time.get_date_string_from_system())
	return new_records
