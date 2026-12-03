class_name Profile
extends RefCounted

## Your lifetime totals and personal records, kept in user://profile.cfg
## apart from the settings. Only matches you play in count. A file that
## can't be read is reset with a warning.

const SAVE_PATH := "user://profile.cfg"
## Tests point this somewhere else so they don't touch your profile.
static var path := SAVE_PATH

## Lifetime totals. seconds is time in matches.
const TOTALS: Array[String] = ["matches", "wins", "captures", "hauls", "kills", "passes", "midairs", "seconds"]
const TOTAL_TITLES: Array[String] = ["Matches", "Wins", "Captures", "Hauls", "Kills", "Passes", "Midairs", "Hours played"]
## Personal records. All go up, except the fastest capture, which goes down.
const RECORDS: Array[String] = ["top_speed", "fastest_capture", "longest_pass", "longest_kill", "most_captures"]
const RECORD_TITLES: Array[String] = ["Top speed", "Fastest capture", "Longest pass", "Longest kill", "Most captures"]

var totals := {}
## Record key to {value, map, date}. A key is missing until it's set.
var records := {}


func _init() -> void:
	for key in TOTALS:
		totals[key] = 0.0


## The saved profile, or an empty one if there's none or it's unreadable.
static func load_file() -> Profile:
	var profile := Profile.new()
	if not FileAccess.file_exists(path):
		return profile
	var file := ConfigFile.new()
	if file.load(path) != OK:
		push_warning("Profile %s can't be read, starting a new one" % path)
		profile.save()
		return profile
	for key in TOTALS:
		var value: Variant = file.get_value("totals", key, 0)
		if (value is int or value is float) and is_finite(value):
			profile.totals[key] = maxf(float(value), 0.0)
	for key in RECORDS:
		var value: Variant = file.get_value(key, "value", 0)
		if (value is int or value is float) and is_finite(value) and value > 0:
			profile.records[key] = {"value": float(value), "map": str(file.get_value(key, "map", "")), "date": str(file.get_value(key, "date", ""))}
	return profile


func save() -> void:
	var file := ConfigFile.new()
	for key in TOTALS:
		file.set_value("totals", key, totals[key])
	for key in records:
		file.set_value(key, "value", records[key].value)
		file.set_value(key, "map", records[key].map)
		file.set_value(key, "date", records[key].date)
	if file.save(path) != OK:
		push_warning("Could not save the profile to %s" % path)


## Adds a finished match and saves. stats has captures, hauls, kills, passes,
## midairs, seconds, won (bool), top_speed, fastest_capture, longest_pass and
## longest_kill (0 for none). Returns the keys of the records it set.
func add_match(stats: Dictionary, map_title: String, date: String) -> Array[String]:
	totals["matches"] += 1.0
	totals["wins"] += 1.0 if stats.get("won", false) else 0.0
	for key in ["captures", "hauls", "kills", "passes", "midairs", "seconds"]:
		totals[key] += maxf(float(stats.get(key, 0)), 0.0)
	var values := {
		"top_speed": float(stats.get("top_speed", 0.0)),
		"fastest_capture": float(stats.get("fastest_capture", 0.0)),
		"longest_pass": float(stats.get("longest_pass", 0.0)),
		"longest_kill": float(stats.get("longest_kill", 0.0)),
		"most_captures": float(stats.get("captures", 0)) + float(stats.get("hauls", 0)),
	}
	var set: Array[String] = []
	for key in RECORDS:
		var value: float = values[key]
		if not is_finite(value) or value <= 0.0:
			continue
		var now: float = records[key].value if records.has(key) else 0.0
		var better := value < now if key == "fastest_capture" and now > 0.0 else value > now
		if better:
			records[key] = {"value": value, "map": map_title, "date": date}
			set.append(key)
	save()
	return set


## A record's value with its unit.
static func describe(key: String, value: float) -> String:
	match key:
		"top_speed":
			return "%d m/s" % roundi(value)
		"fastest_capture":
			return "%.1f s" % value
		"longest_pass", "longest_kill":
			return "%d m" % roundi(value)
	return str(roundi(value))


## A lifetime total as shown: hours to one place, the rest whole.
static func describe_total(key: String, value: float) -> String:
	if key == "seconds":
		return "%.1f" % (value / 3600.0)
	return str(roundi(value))
