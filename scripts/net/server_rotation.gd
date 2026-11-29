class_name ServerRotation
extends RefCounted

## The maps and modes a dedicated server goes through. Each entry is
## {"map": GameMap name, "mode": "ctf", "hold" or "haul"}.

var entries: Array[Dictionary] = []
var index := 0


func _init(setting: String, initial: String, mode: String) -> void:
	if mode not in MatchSettings.MODE_KEYS:
		mode = "ctf"
	if setting.strip_edges().to_lower() == "off":
		return
	if setting.strip_edges().is_empty():
		entries.append({"map": initial, "mode": mode})
		for map_name in GameMap.NAMES:
			if map_name != initial and map_name != "test":
				entries.append({"map": map_name, "mode": mode})
		return
	for item in setting.split(",", false):
		var parts := item.strip_edges().split(":")
		if parts.size() > 2 or parts[0] not in GameMap.NAMES:
			continue
		var entry := {"map": parts[0], "mode": parts[1].strip_edges().to_lower() if parts.size() == 2 else mode}
		if entry.mode in MatchSettings.MODE_KEYS and entry not in entries:
			entries.append(entry)


func current() -> Dictionary:
	return entries[index] if not entries.is_empty() else {}


func advance() -> Dictionary:
	if not entries.is_empty():
		index = (index + 1) % entries.size()
	return current()


func align(map_name: String, mode: String) -> void:
	var found := entries.find({"map": map_name, "mode": mode})
	if found != -1:
		index = found
