extends SceneTree

## Builds the route graph of every kit map that keeps baked routes from
## scratch and saves its links to the spec's routes file under res://maps/.
## Run it with tools/bake-routes.sh, or name maps after -- to bake only those.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	MapBuilder.use_baked_routes = false
	var names := OS.get_cmdline_user_args()
	if names.is_empty():
		names = PackedStringArray(GameMap.NAMES)
	var ok := true
	for map_name in names:
		var made := GameMap.make(map_name)
		var map := made as MapBuilder
		if map == null or map.spec.routes_file == "":
			made.free()
			continue
		var saved := RouteBake.save(map.spec.routes_file, map.route_key, map.route_graph, map.route_first_link, map.route_end_link)
		print("baked %d links to %s: %s" % [map.route_end_link - map.route_first_link, map.spec.routes_file, "ok" if saved else "FAILED"])
		ok = ok and saved
		map.free()
	quit(0 if ok else 1)
