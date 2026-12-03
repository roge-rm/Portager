class_name ResultsBoard
extends Control

signal closed

const SCROLL_STEP := 25
const PAD_SCROLL_DELAY := 0.3
const PAD_SCROLL_INTERVAL := 0.07
const LIVE_HEADINGS := ["K", "A", "Grb", "Cap", "Ret", "Stop", "Fix", "Esc", "Pass", "D"]

var game: Match
var viewer: Soldier
var live := false
var replica: MatchReplica
var rows: VBoxContainer
var back: Button
var scroll: ScrollContainer
var columns: Array[int]
var _pad_device := 0
var _pad_direction := 0
var _pad_repeat_left := 0.0
var _shown_rows: Array = []
var team_rows: Array[VBoxContainer] = []
## The awards above the table, one framed cell each.
var awards_strip: HBoxContainer
## Records this match set, as Profile.RECORDS keys, and the profile with their
## values. Shown in a line under the awards.
var records: Array[String] = []
var profile: Profile
var record_line: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = MenuKit.theme()
	var column := MenuKit.screen(self, "Scoreboard" if live else "Match results")
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	if live:
		var teams := HBoxContainer.new()
		teams.size_flags_vertical = SIZE_EXPAND_FILL
		teams.add_theme_constant_override("separation", MenuKit.pxi(16))
		column.add_child(teams)
		for team in 2:
			var list := VBoxContainer.new()
			list.size_flags_horizontal = SIZE_EXPAND_FILL
			list.add_theme_constant_override("separation", MenuKit.pxi(1))
			teams.add_child(list)
			team_rows.append(list)
	else:
		awards_strip = HBoxContainer.new()
		awards_strip.name = "Awards"
		awards_strip.add_theme_constant_override("separation", MenuKit.pxi(6))
		column.add_child(awards_strip)
		record_line = MenuKit.ink_label("", 14, InkUi.Face.SERIF_BOLD, InkUi.RUST)
		record_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		record_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(record_line)
		rows = MenuKit.rows(column)
		scroll = rows.get_parent().get_parent()
		scroll.focus_mode = FOCUS_ALL
		scroll.gui_input.connect(_scroll_input)
		scroll.focus_exited.connect(set_process.bind(false))
	var footer := MenuKit.button_row(column)
	back = MenuKit.button("Back", closed.emit, 16 if live else 22, true)
	footer.add_child(back)
	hide()
	set_process(false)


func open() -> void:
	if not game.hold_points.is_empty():
		columns.assign([MatchResults.Stat.KILLS, MatchResults.Stat.ASSISTS, MatchResults.Stat.REPAIRS])
	else:
		columns.assign(MatchResults.HAUL_COLUMNS if game.haul() else MatchResults.CTF_COLUMNS)
	if live:
		columns.insert(1, MatchResults.Stat.DEATHS)
	refresh()
	_show_awards()
	show()
	if live:
		back.grab_focus()
	else:
		MenuKit.scroll_to_top(rows)
		scroll.grab_focus()


func refresh() -> void:
	var roster := []
	for team in 2:
		var entries := []
		for who: Soldier in game.entities.values():
			if who.team != team:
				continue
			var label := "You" if who == viewer else who.display_name
			var ping := ""
			if live and replica != null:
				ping = "Bot" if not replica.humans.has(who.entity_id) else "—"
				if replica.latency.has(who.entity_id):
					ping = str(replica.latency[who.entity_id])
			var stats: Array = game.results.counts.get(who.entity_id, MatchResults.empty_row())
			entries.append([label, stats.duplicate(), ping])
		if live:
			entries.sort_custom(_higher_rank)
		else:
			for entry in game.results.former:
				if entry.team == team:
					entries.append(["%s (previous)" % entry.name, entry.counts.duplicate(), ""])
		roster.append([game.scores[team], entries])
	if _shown_rows == roster:
		return
	_shown_rows = roster
	var offset := scroll.scroll_vertical if scroll != null else 0
	if not live:
		_clear_rows(rows)
	var headings := MatchResults.headings(game.haul())
	var short := LIVE_HEADINGS.duplicate()
	if game.haul():
		short[MatchResults.Stat.CAPTURES] = "Haul"
	for team in 2:
		var list := team_rows[team] if live else rows
		if live:
			_clear_rows(list)
		var heading := MenuKit.heading("%s · %d" % [Soldier.TEAM_NAMES[team], roster[team][0]], 17 if live else 26)
		if live:
			heading.add_theme_color_override("font_color", Palette.team(team).darkened(0.55))
		list.add_child(heading)
		_add_row(list, "Player", short if live else headings, true, "Ping" if live and replica != null else "", headings)
		for entry in roster[team][1]:
			_add_row(list, entry[0], entry[1], false, entry[2])
	if scroll != null:
		scroll.set_deferred("scroll_vertical", offset)


## Up to four awards from the soldiers in the match: the award, who and the
## result, in ink on cream with an ink frame.
func _show_awards() -> void:
	if awards_strip == null:
		return
	_show_records()
	_clear_rows(awards_strip)
	var picks := game.results.awards(game.entities.keys().filter(func(id: int) -> bool: return game.soldier(id) != null))
	awards_strip.visible = not picks.is_empty()
	for pick in picks:
		var who := game.soldier(pick.id)
		var frame := PanelContainer.new()
		frame.size_flags_horizontal = SIZE_EXPAND_FILL
		frame.size_flags_stretch_ratio = 1.0
		frame.custom_minimum_size.x = 0.0
		var edge := StyleBoxFlat.new()
		edge.bg_color = InkUi.CREAM
		edge.border_color = InkUi.INK
		edge.set_border_width_all(MenuKit.pxi(2))
		edge.set_content_margin_all(MenuKit.px(4))
		frame.add_theme_stylebox_override("panel", edge)
		awards_strip.add_child(frame)
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 0)
		frame.add_child(cell)
		var lines := [[MatchResults.AWARDS[pick.award], 12, InkUi.Face.BLACK],
			["You" if who == viewer else who.display_name, 13, InkUi.Face.SERIF_BOLD],
			[MatchResults.award_text(pick.award, pick.value), 13, InkUi.Face.SERIF]]
		for line in lines:
			var label := MenuKit.ink_label(line[0], line[1], line[2])
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			label.clip_text = true
			label.custom_minimum_size.x = 0.0
			cell.add_child(label)


## A "Record" tag with each record this match set and its value.
func _show_records() -> void:
	var parts: Array[String] = []
	if profile != null:
		for key in records:
			parts.append("%s %s" % [Profile.RECORD_TITLES[Profile.RECORDS.find(key)], Profile.describe(key, profile.records[key].value)])
	record_line.text = "Record: " + " · ".join(parts) if not parts.is_empty() else ""
	record_line.visible = not parts.is_empty()


func _clear_rows(list: Container) -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()


func _higher_rank(a: Array, b: Array) -> bool:
	for stat: int in [MatchResults.Stat.CAPTURES, MatchResults.Stat.KILLS, MatchResults.Stat.ASSISTS]:
		if a[1][stat] != b[1][stat]:
			return a[1][stat] > b[1][stat]
	return a[0] < b[0]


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


func _add_row(list: VBoxContainer, label: String, cells: Array, header := false, ping := "", headings: Array = []) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", MenuKit.pxi(2 if live else 4))
	list.add_child(row)
	var name_cell := _cell(label, header)
	name_cell.size_flags_stretch_ratio = 2.75
	name_cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(name_cell)
	for index in columns:
		var cell := _cell(str(cells[index]) if index < cells.size() else "—", header)
		if live and header:
			cell.mouse_filter = MOUSE_FILTER_PASS
			cell.tooltip_text = headings[index]
		row.add_child(cell)
	if not ping.is_empty():
		var ping_cell := _cell(ping, header)
		if header:
			ping_cell.mouse_filter = MOUSE_FILTER_PASS
			ping_cell.tooltip_text = "Ping (ms)"
		row.add_child(ping_cell)


func _cell(words: String, header: bool) -> Label:
	var cell := MenuKit.ink_label(words, 10 if live else 15, InkUi.Face.BLACK if header else InkUi.Face.SERIF)
	cell.size_flags_horizontal = SIZE_EXPAND_FILL
	cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return cell
