class_name Hints
extends RefCounted

## First-time hints: the first time something comes up in a match, one line
## for the HUD's feed that says what to do, using the names of your own
## controls. Each shows once and is saved in the settings file. update() is
## called by the HUD, which has no hints in drills or ski practice since they
## have no HUD.

const KEYS: Array[String] = ["grab", "board", "energy", "death", "tide", "storm", "wind", "cache", "pad", "station", "draft"]
## Seconds a hint stays in the feed, and the least gap between two hints.
const SHOW_TIME := 12.0
const GAP := 3.0
## Seconds between looks at the match.
const LOOK_EVERY := 0.25
## Energy share that counts as low.
const LOW_ENERGY := 0.2
## Metres from a cache, jump pad or station that counts as near.
const NEAR := 12.0

## Control names by device (LocalInput.Device): keyboard, gamepad, touch.
const CONTROLS := {
	"pass": ["X", "D-pad down", "PASS"],
	"board": ["R", "B", "BOARD"],
	"jet": ["right click", "left trigger", "JET"],
	"loadout": ["I", "left stick", "LOADOUT"],
}

var _since_look := 0.0
var _since_hint := GAP


## What a control is called on a device. The gamepad's face buttons follow
## the Xbox or Nintendo layout in Settings.
static func control(action: String, device: int) -> String:
	var named: String = CONTROLS[action][clampi(device, 0, 2)]
	if device == LocalInput.Device.GAMEPAD and Settings.pad_layout == Settings.PadLayout.NINTENDO:
		named = {"B": "A", "A": "B", "X": "Y", "Y": "X"}.get(named, named)
	return named


## "Press X" on a keyboard or gamepad, "Tap PASS" on touch.
static func press(action: String, device: int) -> String:
	if action == "loadout" and device == LocalInput.Device.GAMEPAD:
		return "Click the left stick"
	return ("Tap %s" if device == LocalInput.Device.TOUCH else "Press %s") % control(action, device)


## The words for a hint, for a device. pod says the grab was the pod.
static func words(key: String, device: int, pod := false) -> String:
	match key:
		"grab":
			return "Carry it to %s. %s to pass it." % ["the enemy drop" if pod else "your stand", press("pass", device)]
		"board":
			return "%s to get in." % press("board", device)
		"energy":
			if device == LocalInput.Device.TOUCH and Settings.touch_scheme == Settings.TWO_THUMBS:
				return "Low energy. Keep the stick inside its ring to refill."
			return "Low energy. Let go of %s to refill." % control("jet", device)
		"death":
			return "%s to change loadout before you respawn." % press("loadout", device)
		"tide":
			return "The tide is up. Deep water slows you."
		"storm":
			return "A storm is coming. You'll see less far."
		"wind":
			return "Wind pushes your jet and bends shots."
		"cache":
			return "Walk up to a supply cache for ammo."
		"pad":
			return "Step onto a jump pad to launch."
		"station":
			return "Step onto a station to change loadout."
		"draft":
			return "Ski close behind a teammate to draft."
	return ""


## True if hints are on and this one hasn't shown.
static func due(key: String) -> bool:
	return Settings.show_hints and key not in Settings.hints_shown


## Looks at the match every LOOK_EVERY seconds and returns the words of a
## hint that has just come up, or "". It's marked shown and saved. At most
## one hint in GAP seconds, and none during the countdown or after the end.
func update(delta: float, game: Match, soldier: Soldier, device: int) -> String:
	if not Settings.show_hints or game == null or soldier == null or game.over or game.counting_down():
		return ""
	_since_hint += delta
	_since_look += delta
	if _since_look < LOOK_EVERY:
		return ""
	_since_look = 0.0
	if _since_hint < GAP:
		return ""
	for key in KEYS:
		if not due(key) or not _came_up(key, game, soldier):
			continue
		_since_hint = 0.0
		Settings.mark_hint(key)
		return words(key, device, key == "grab" and _carrying_pod(game, soldier))
	return ""


func _carrying_pod(game: Match, soldier: Soldier) -> bool:
	var flag := game.carried_flag(soldier.entity_id)
	return flag != null and flag.team == Flag.NEUTRAL


func _came_up(key: String, game: Match, soldier: Soldier) -> bool:
	var world := game.world_state
	match key:
		"death":
			return soldier.dead
		"grab":
			return not soldier.dead and game.carried_flag(soldier.entity_id) != null
		"board":
			var hull := game.fleet.nearby(soldier)
			return hull != null and hull.team == soldier.team
		"energy":
			return not soldier.dead and soldier.energy < soldier.tuning.energy_max * LOW_ENERGY
		"tide":
			return world.has_feature(MapSpec.TIDE) and world.tide_cm != WorldState.DRY_CM
		"storm":
			return world.has_feature(MapSpec.STORM) and world.storm_in(30.0) >= 0.0
		"wind":
			return world.has_feature(MapSpec.WIND) and world.wind_dm != Vector2i.ZERO
		"cache":
			return _near_asset(game, soldier, BaseAsset.Kind.SUPPLY_CACHE)
		"pad":
			return _near_asset(game, soldier, BaseAsset.Kind.JUMP_PAD)
		"station":
			if _near_asset(game, soldier, BaseAsset.Kind.STATION):
				return true
			for station: InventoryStation in game.stations.values():
				if station.team == soldier.team and station.mode != InventoryStation.Mode.REFILL and not soldier.dead \
						and station.global_position.distance_to(soldier.global_position) < NEAR:
					return true
			return false
		"draft":
			return not soldier.dead and soldier.draft_amount() > 0.05
	return false


func _near_asset(game: Match, soldier: Soldier, kind: BaseAsset.Kind) -> bool:
	if soldier.dead:
		return false
	for machine: BaseAsset in game.assets.values():
		if machine.kind == kind and machine.team == soldier.team and not machine.destroyed \
				and machine.global_position.distance_to(soldier.global_position) < NEAR:
			return true
	return false
