extends Node

## Takes pictures of the Two thumbs touch layout over the main scene, at a
## 20:9 phone size, and of the settings screen with it picked, then quits.
## It needs a screen:
##   DISPLAY=:0 ANDROID_ADB_SERVER_PORT=5052 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path . res://tools/shots/two_thumbs_shot.tscn
## The pictures are in /srv/downloads/temp/debug/portager/touch-two-thumbs.

const FOLDER := "/srv/downloads/temp/debug/portager/touch-two-thumbs"


func _ready() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	get_window().size = Vector2i(1200, 540)
	await get_tree().process_frame
	await get_tree().process_frame
	GameMap.chosen = "test"
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	# Only in memory, so your settings file stays as it was.
	Settings.set_value("touch_scheme", Settings.TWO_THUMBS)
	main.input.set_device(LocalInput.Device.TOUCH)
	main.touch.queue_redraw()
	DirAccess.make_dir_recursive_absolute(FOLDER)
	await _save("layout.png")
	Settings.touch_scheme = 0
	main.touch.queue_redraw()
	await _save("layout-old.png")
	Settings.set_value("touch_scheme", Settings.TWO_THUMBS)
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	var screen := SettingsScreen.new()
	layer.add_child(screen)
	await get_tree().process_frame
	for row in screen.find_children("*", "HBoxContainer", true, false):
		if row.has_meta("step") and (row.get_child(0) as Label).text == "Touch scheme":
			var scroll := row.get_parent()
			while scroll != null and not scroll is ScrollContainer:
				scroll = scroll.get_parent()
			if scroll != null:
				(scroll as ScrollContainer).scroll_vertical = int(row.position.y)
	await _save("settings.png")
	get_tree().quit()


func _save(file: String) -> void:
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(FOLDER + "/" + file)
