class_name SpeedStreaks
extends ColorRect

## Faint lines at the screen edges that grow with your speed. One quad and
## one shader. Hidden in menus, while dead, in a vehicle and with Speed
## effects off.

var soldier: Soldier
## Returns true while a menu or the end card covers the match.
var covered: Callable
var _amount := 0.0


func _init() -> void:
	name = "SpeedStreaks"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	material = ShaderMaterial.new()
	(material as ShaderMaterial).shader = load("res://shaders/speed_streaks.gdshader")
	visible = false


func _process(delta: float) -> void:
	var target := 0.0
	var on := Settings.speed_effects and SpeedFx.applies(soldier) and not get_tree().paused
	if on and covered.is_valid() and covered.call():
		on = false
	if on:
		target = SpeedFx.streaks(soldier.horizontal_speed())
	else:
		_amount = 0.0
	_amount = SpeedFx.ease_to(_amount, target, delta, 4.0)
	visible = _amount > 0.01
	if visible:
		(material as ShaderMaterial).set_shader_parameter("amount", _amount)
