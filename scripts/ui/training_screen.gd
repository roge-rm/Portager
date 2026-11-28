class_name TrainingScreen
extends Control

## Training off the cover: Drills, Ski practice and Bot ladder, each a big
## button with a live readout of how far along you are beside it.

signal closed
signal drills_pressed
signal practice_pressed
signal ladder_pressed

var drills_button: MenuKit.CoverButton
var practice_button: MenuKit.CoverButton
var ladder_button: MenuKit.CoverButton
var buttons: Array[MenuKit.CoverButton] = []
var _readouts: Array[Label] = []


func _init() -> void:
	name = "TrainingScreen"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = MenuKit.theme()
	var column := MenuKit.screen(self, "Training")
	var rows := MenuKit.rows(column, 5)
	rows.add_theme_constant_override("separation", MenuKit.pxi(12))
	drills_button = _row(rows, "Drills", drills_pressed.emit)
	practice_button = _row(rows, "Ski practice", practice_pressed.emit)
	ladder_button = _row(rows, "Bot ladder", ladder_pressed.emit)
	# Up and down go round the list.
	for k in buttons.size():
		buttons[k].focus_neighbor_top = buttons[k].get_path_to(buttons[k - 1])
		buttons[k].focus_neighbor_bottom = buttons[k].get_path_to(buttons[(k + 1) % buttons.size()])
	var bottom := MenuKit.button_row(column)
	bottom.add_child(MenuKit.button("Back", close, MenuKit.BUTTON_SIZE, true))
	hide()


func _row(rows: Control, words: String, pressed: Callable) -> MenuKit.CoverButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", MenuKit.pxi(16))
	rows.add_child(row)
	var button := MenuKit.button(words, pressed, 30)
	button.centre_words = false
	button.custom_minimum_size.x = MenuKit.px(230)
	row.add_child(button)
	var readout := MenuKit.ink_label("", 15, InkUi.Face.ITALIC, InkUi.RUST)
	readout.size_flags_horizontal = SIZE_EXPAND_FILL
	readout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(readout)
	buttons.append(button)
	_readouts.append(readout)
	return button


## Shows the screen with focus on one of its buttons, Drills by default.
func open(focus: MenuKit.CoverButton = null) -> void:
	_readouts[0].text = " · ".join(DrillsScreen.TITLES)
	var best := _best_ticks()
	_readouts[1].text = "Best %.2f s" % (float(best) / Engine.physics_ticks_per_second) if best > 0 else "No best time yet"
	var cleared := BotLadder.completed() + 1
	_readouts[2].text = "%d of %d rounds cleared" % [cleared, LadderScreen.TITLES.size()]
	show()
	(focus if focus != null else drills_button).grab_focus()


func close() -> void:
	hide()
	closed.emit()


static func _best_ticks() -> int:
	var file := ConfigFile.new()
	if file.load(Settings.path) != OK:
		return 0
	return maxi(0, int(file.get_value("practice", "best_ticks", 0)))


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		Sound.click(true)
		close()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and visible:
		close()
