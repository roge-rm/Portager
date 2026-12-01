class_name ResultsBoard
extends Control

signal closed

const SCROLL_STEP := 25
const PAD_SCROLL_DELAY := 0.3
const PAD_SCROLL_INTERVAL := 0.07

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
var _live_score: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = MenuKit.theme()
	var column := MenuKit.screen(self, "Scoreboard" if live else "Match results")
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	if live:
		_live_score = MenuKit.heading("", 26)
		_live_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(_live_score)
	rows = MenuKit.rows(column)
	scroll = rows.get_parent().get_parent()
	scroll.focus_mode = FOCUS_ALL
	scroll.gui_input.connect(_scroll_input)
	scroll.focus_exited.connect(set_process.bind(false))
	var footer := MenuKit.button_row(column)
	back = MenuKit.button("Back", closed.emit, 22, true)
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
	MenuKit.scroll_to_top(rows)
	show()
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
	if live:
		_live_score.text = "%s %d  :  %d %s" % [Soldier.TEAM_NAMES[0], game.scores[0], game.scores[1], Soldier.TEAM_NAMES[1]]
	var offset := scroll.scroll_vertical
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	for team in 2:
		var team_name := Soldier.TEAM_NAMES[team]
		var heading := MenuKit.heading(team_name if live else "%s · %d" % [team_name, roster[team][0]], 26)
		rows.add_child(heading)
		_add_row("Player", MatchResults.headings(game.haul()), true, "Ping (ms)" if live and replica != null else "")
		for entry in roster[team][1]:
			_add_row(entry[0], entry[1], false, entry[2])
	scroll.set_deferred("scroll_vertical", offset)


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


func _add_row(label: String, cells: Array, header := false, ping := "") -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", MenuKit.pxi(4))
	rows.add_child(row)
	var name_cell := _cell(label, header)
	name_cell.size_flags_stretch_ratio = 2.75
	name_cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(name_cell)
	for index in columns:
		row.add_child(_cell(str(cells[index]) if index < cells.size() else "—", header))
	if not ping.is_empty():
		row.add_child(_cell(ping, header))


func _cell(words: String, header: bool) -> Label:
	var cell := MenuKit.ink_label(words, 11 if live and header else 15, InkUi.Face.BLACK if header else InkUi.Face.SERIF)
	cell.size_flags_horizontal = SIZE_EXPAND_FILL
	cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return cell
