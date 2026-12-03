class_name QuickMatch
extends RefCounted

## What the Quick match stop starts: capture the flag on a small or medium
## arena you haven't played lately, 5 against 5 with Normal bots, 12 minutes
## and 3 captures. Haul and Capture and Hold join the pick once you've played
## them. The pick depends only on the recent maps and modes in the settings
## file, so a given saved state always gives the same match. It never reads
## or changes your saved Match setup.

## Arenas with the bases under 450 m apart.
const MAPS: Array[String] = [
	"nightline_foundry", "white_signal", "glass_ravine", "gannet_reach",
	"copper_steps", "greenfall_terraces", "saltwake_flats",
]
const OWN_BOTS := 4
const ENEMY_BOTS := 5


## The maps still in the pick: all but the last RECENT_MAPS played.
static func candidates(recent: Array[String]) -> Array[String]:
	var found: Array[String] = []
	for map_name in MAPS:
		if map_name not in recent:
			found.append(map_name)
	return found


## The modes in the pick: CTF, and each other one you've played.
static func modes(played: Array[int]) -> Array[int]:
	var found: Array[int] = [MatchSettings.Mode.CTF]
	for mode in [MatchSettings.Mode.HAUL, MatchSettings.Mode.HOLD]:
		if mode in played:
			found.append(mode)
	return found


## The match for the saved recent maps and modes played, with a random match
## seed left for the start.
static func make(recent: Array[String] = Settings.recent_maps, played: Array[int] = Settings.modes_played) -> MatchSetup:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("|".join(recent) + "/" + ",".join(played.map(str)))
	var maps := candidates(recent)
	var made := MatchSetup.new()
	made.map = maps[rng.randi_range(0, maps.size() - 1)]
	var picks := modes(played)
	made.mode = picks[rng.randi_range(0, picks.size() - 1)]
	made.team = 0
	made.own_bots = OWN_BOTS
	made.enemy_bots = ENEMY_BOTS
	made.own_skill = BotDirector.NORMAL
	made.enemy_skill = BotDirector.NORMAL
	made.time_limit = 720.0
	made.capture_limit = 3
	made.overtime = true
	made.seed = MatchSetup.RANDOM_SEED
	made.quick = true
	return made
