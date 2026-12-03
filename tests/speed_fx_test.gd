extends SceneTree

## The field of view setting saves, loads and resets to 90 on desktop, the
## speed widening is 0 at 30 m/s and 10 degrees at 70 and over, it never
## jumps, Speed effects off gives none, and the camera follows the setting.
## Uses its own settings file, not yours.
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . -s tests/speed_fx_test.gd

const TEST_FILE := "user://test-speed-settings.cfg"

var checks := TestWorld.Checks.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Settings.path = TEST_FILE
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_FILE))
	Settings.reset()
	var base := 75.0 if OS.has_feature("mobile") else 90.0
	checks.check(Settings.fov == base and Settings.speed_effects, "the field of view starts at %d with speed effects on" % base)
	Settings.set_value("fov", 110.0)
	Settings.set_value("speed_effects", false)
	Settings.save_file()
	Settings.reset()
	Settings.load_file()
	checks.check(Settings.fov == 110.0 and not Settings.speed_effects, "the field of view and speed effects save and load")
	Settings.reset()
	checks.check(Settings.fov == base and Settings.speed_effects, "reset puts them back")
	checks.check(Settings.FOVS[0] == 60.0 and Settings.FOVS[-1] == 110.0 and Settings.FOVS.size() == 11, "the field of view runs 60 to 110 in steps of 5")

	checks.check(SpeedFx.widening(0.0) == 0.0 and SpeedFx.widening(30.0) == 0.0, "no widening at 30 m/s or below")
	checks.check(is_equal_approx(SpeedFx.widening(70.0), 10.0) and is_equal_approx(SpeedFx.widening(120.0), 10.0), "10 degrees at 70 m/s and over")
	var rising := true
	var last := 0.0
	for k in 101:
		var now := SpeedFx.widening(30.0 + 0.4 * k)
		rising = rising and now >= last and now - last < 0.5
		last = now
	checks.check(rising, "the widening grows smoothly with speed")
	checks.check(SpeedFx.widening(70.0, false) == 0.0 and SpeedFx.streaks(70.0, false) == 0.0, "speed effects off gives no widening or streaks")
	checks.check(SpeedFx.streaks(45.0) == 0.0 and SpeedFx.streaks(70.0) == 1.0 and SpeedFx.streaks(30.0) == 0.0, "streaks start at 45 m/s")
	var eased := SpeedFx.ease_to(0.0, 10.0, 1.0 / 60.0)
	checks.check(eased > 0.0 and eased < 0.6, "easing moves a little each frame")

	TestWorld.flat_ground(root)
	var game := Match.new(3)
	game.add_flag(1, Vector3(0.0, 0.0, 500.0), Vector3(0.0, 2.0, 500.0))
	root.add_child(game)
	var player := game.add_soldier(0, Transform3D(Basis.IDENTITY, Vector3(0, 1, 0)), TestWorld.Scripted.new())
	var camera := FirstPersonCamera.new()
	camera.soldier = player
	root.add_child(camera)
	Settings.fov = 100.0
	player.velocity = Vector3(70.0, 0.0, 0.0)
	for i in 600:
		camera._process(1.0 / 60.0)
	checks.check(absf(camera.fov - 110.0) < 0.2, "the camera is 10 degrees wider than the setting at 70 m/s (%.1f)" % camera.fov)
	Settings.speed_effects = false
	for i in 600:
		camera._process(1.0 / 60.0)
	checks.check(absf(camera.fov - 100.0) < 0.2, "with speed effects off it stays at the setting (%.1f)" % camera.fov)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_FILE))
	checks.finish(self)
