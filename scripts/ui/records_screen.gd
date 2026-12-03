class_name RecordsScreen
extends Control

## Your lifetime totals and personal records, off the cover. The list scrolls
## with up and down, a drag or the wheel.

signal closed

const SCROLL_STEP := 25
const PAD_SCROLL_DELAY := 0.3
const PAD_SCROLL_INTERVAL := 0.07

var back: MenuKit.CoverButton
var rows: VBoxContainer
var scroll: ScrollContainer
var _pad_device := 0
var _pad_direction := 0
var _pad_repeat_left := 0.0


func _init() -> void:
	name = "RecordsScreen"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = MenuKit.theme()
	var column := MenuKit.screen(self, "Records")
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	rows = MenuKit.rows(column)
	scroll = rows.get_parent().get_parent()
	scroll.focus_mode = FOCUS_ALL
	scroll.gui_input.connect(_scroll_input)
	scroll.focus_exited.connect(set_process.bind(false))
	var bottom := MenuKit.button_row(column)
	back = MenuKit.button("Back", close, MenuKit.BUTTON_SIZE, true)
	bottom.add_child(back)
	set_process(false)
	hide()


## Shows the screen with the saved profile.
func open() -> void:
	refresh(Profile.load_file())
	show()
	MenuKit.scroll_to_top(rows)
	scroll.grab_focus()


func refresh(profile: Profile) -> void:
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	rows.add_child(_heading("Lifetime"))
	var totals := GridContainer.new()
	totals.columns = 4
	totals.add_theme_constant_override("h_separation", MenuKit.pxi(12))
	totals.add_theme_constant_override("v_separation", MenuKit.pxi(4))
	rows.add_child(totals)
	for k in Profile.TOTALS.size():
		var key := Profile.TOTALS[k]
		totals.add_child(_cell(Profile.TOTAL_TITLES[k], InkUi.Face.SERIF, 1.6))
		var value := _cell(Profile.describe_total(key, profile.totals[key]), InkUi.Face.SERIF_BOLD, 0.8)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		totals.add_child(value)
	rows.add_child(_heading("Personal records"))
	var table := GridContainer.new()
	table.columns = 4
	table.add_theme_constant_override("h_separation", MenuKit.pxi(12))
	table.add_theme_constant_override("v_separation", MenuKit.pxi(4))
	rows.add_child(table)
	for words in ["Record", "Best", "Map", "Date"]:
		table.add_child(_cell(words, InkUi.Face.BLACK, 1.6 if words == "Record" else 1.0))
	for k in Profile.RECORDS.size():
		var key := Profile.RECORDS[k]
		table.add_child(_cell(Profile.RECORD_TITLES[k], InkUi.Face.SERIF, 1.6))
		if profile.records.has(key):
			var record: Dictionary = profile.records[key]
			table.add_child(_cell(Profile.describe(key, record.value), InkUi.Face.SERIF_BOLD, 1.0))
			table.add_child(_cell(record.map, InkUi.Face.SERIF, 1.0))
			table.add_child(_cell(record.date, InkUi.Face.SERIF, 1.0))
		else:
			table.add_child(_cell("None yet", InkUi.Face.ITALIC, 1.0))
			table.add_child(_cell("", InkUi.Face.SERIF, 1.0))
			table.add_child(_cell("", InkUi.Face.SERIF, 1.0))


func _heading(words: String) -> Label:
	var label := MenuKit.heading(words, 24)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return label


func _cell(words: String, face: InkUi.Face, weight: float) -> Label:
	var cell := MenuKit.ink_label(words, 16, face)
	cell.size_flags_horizontal = SIZE_EXPAND_FILL
	cell.size_flags_stretch_ratio = weight
	cell.custom_minimum_size.x = 0.0
	cell.clip_text = true
	cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return cell


func close() -> void:
	hide()
	closed.emit()


func _scroll_input(event: InputEvent) -> void:
	var direction := int(event.is_action_pressed("ui_down", true)) - int(event.is_action_pressed("ui_up", true))
	if direction != 0:
		scroll.scroll_vertical += direction * MenuKit.pxi(SCROLL_STEP)
		scroll.accept_event()
		# A held D-pad button does not echo like a key.
		if event is InputEventJoypadButton and event.button_index in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN]:
			_pad_device = event.device
			_pad_direction = direction
			_pad_repeat_left = PAD_SCROLL_DELAY
			set_process(true)


func _process(delta: float) -> void:
	var button := JOY_BUTTON_DPAD_DOWN if _pad_direction > 0 else JOY_BUTTON_DPAD_UP
	if not is_visible_in_tree() or not Input.is_joy_button_pressed(_pad_device, button):
		set_process(false)
		return
	_pad_repeat_left -= delta
	if _pad_repeat_left <= 0.0:
		scroll.scroll_vertical += _pad_direction * MenuKit.pxi(SCROLL_STEP)
		_pad_repeat_left = PAD_SCROLL_INTERVAL


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		Sound.click(true)
		close()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and visible:
		close()
