class_name HowToPlay
extends Control

## A short how to play: the controls for one input scheme, picked by tabs and
## starting on the one in use, then the flag rules and skiing.

signal closed

enum Scheme { TOUCH, KEYBOARD, GAMEPAD }

const TABS: Array[String] = ["Touch", "Keyboard", "Gamepad"]
const CONTROLS: Array[String] = [
	"Drag on the left side to move and on the right side to look.\nHold JUMP to ski and JET to fly. With Touch scheme set to Stick and button, double-tap and hold the stick, or push it past its ring, to jet too. One thumb can slide between JUMP, JET and FIRE.\nWith Touch scheme set to Two thumbs, the stick does all your moving: push it past its ring to jet and flick it up to jump, and you ski by yourself. Hold your right thumb still for a moment to fire while you aim. With the disc, grenade launcher, mortar, flak launcher or smoke projector, FIRE shoots when you let go. Swipe along the strip above FIRE to change weapon.\nDrag from FIRE to aim while firing. The button with your weapon's name changes weapon.\nPACK uses your pack. PLACE sets down field equipment on level ground. GREN throws a hand grenade and MINE places a mine.\nWith the flag, PASS throws it where you aim, or hands it to a teammate right in front of you. Driving a Sled, Ferry or Skiff with a flag on its tow line, RELEASE lets it go. In a Skiff's rear seat, PASS throws a flag you caught.\nStep onto a friendly station, or tap LOADOUT while dead, to change your loadout.\nTap BOARD beside a friendly vehicle, or EXIT to leave it. In a Cairn Dray, PACK reads DEPLOY or FOLD. While dead, SPAWN picks your base or an open Dray. Drag to steer, use the stick to drive and UP or DOWN to fly.\nORDERS opens bot orders and team calls, II pauses.\nTurn on Gyro aim in Settings to aim by turning the phone.\nAim assist slows your aim over an enemy and turns it gently toward them.",
	"WASD to move, the mouse to look, left click to fire.\nHold space to jump and ski, right click or shift to jet.\n1 to 4 pick a weapon, Q or the wheel changes weapon.\nE uses your pack. E or G places field equipment on level ground. F throws a hand grenade, C places a mine.\nX passes the flag: thrown where you aim, or handed to a teammate right in front of you. Driving a tow, X lets the flag go. In a Skiff's rear seat, X passes a flag you caught.\nI or B changes your loadout on a friendly station or while dead.\nR boards or exits a vehicle. E or G unfolds and folds a Cairn Dray you drive. While dead, E picks your respawn: base or an open Dray. Look to steer, use movement keys to drive, and hold right click or Shift to climb or Space to descend in the air.\nV then a number picks a bot order or team call, Esc pauses.",
	"Left stick to move, right stick to look.\nRight trigger fires, left trigger jets. Tap the left bumper or A to jump. Hold either to ski.\nY or right shoulder changes weapon. Y resets Ski Practice.\nX uses your pack or places its field equipment on level ground. D-pad left throws a hand grenade, D-pad right places a mine. D-pad down passes the flag, lets go of a tow, and passes from a Skiff's rear seat.\nClick the left stick to change your loadout on a friendly inventory pad or while dead. Hold Select (Back or −) for Scores.\nB boards or exits a vehicle. X unfolds and folds a Cairn Dray you drive, and while dead picks your respawn: base or an open Dray. Look to steer, use the left stick to drive and hold the jet or jump button to climb or descend in the air.\nD-pad up opens bot orders and team calls. Click the right stick for the team map. Start (+) pauses.\nA confirms and B goes back in menus. Choose Xbox or Nintendo under Gamepad layout in Settings.\nAim assist slows your aim over an enemy and turns it gently toward them.",
]
const RULES := "Take the other team's flag from their base and bring it to your flag stand. You can only score while your own flag is home.\nTouch your own flag when it's dropped to send it home, or it goes home by itself after 30 s.\nAfter at least four seconds, you respawn with the next team wave. Waves are eight seconds apart. If Loadout is open, you respawn when you close it.\nAt your base, the diamond marks the inventory pad. The cross marks the refill pad, which restocks ammo and heals you.\nHold your pack control in the air to brake with the Airbrake pack. The Cargo harness helps you ski and jet uphill with a flag or pod.\nWalk up to a friendly supply cache for ammo or step onto a friendly jump pad to launch. Barricades give you cover until they break.\nThe first team to the capture limit wins, or the one with most captures when time runs out.\nHold the ski control going downhill: you slide with no friction and pick up speed. Jet over the next rise to keep it. Jet energy comes back when you stop jetting.\nThe flag has weight. Carrying it speeds you up downhill and slows you uphill and under jet, and heavy armour feels it least. Classic flag in match setup turns it off.\nSki close behind a fast teammate to draft: you get less drag.\nA Tern Sled, Morrow Ferry or Shoal Skiff hooks a dropped flag it drives over and tows it on a line. Hits on the line or the flag knock it loose, and a flag on a hook can't score until someone takes it off.\nHaul: one pod waits in midfield and either team can take it. Carry it to the other team's drop to score. Passing, weight and tow lines all apply, and the pod comes back a short while after a haul.\nThe Shoal Skiff rides over tide water and its rear seat catches passes. The Cairn Dray is slow and holds two. Parked, it unfolds into a station and a respawn point, and it can carry the pod."

const FONTS := "Big Shoulders Display, copyright 2019 The Big Shoulders Project Authors (https://github.com/xotypeco/big_shoulders).\nIBM Plex Serif, copyright 2017 IBM Corp. with Reserved Font Name \"Plex\".\nBoth are licensed under the SIL Open Font License, Version 1.1:"
const LICENCE_FILE := "res://art/fonts/IBMPlexSerif-OFL.txt"

var scheme := Scheme.KEYBOARD
var _tabs: Array[MenuKit.CoverButton] = []
var _controls: Label


func _init() -> void:
	name = "HowToPlay"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = MenuKit.theme()
	var box := MenuKit.screen(self, "How to play")
	var tabs := MenuKit.button_row(box)
	for k in TABS.size():
		var tab := MenuKit.button(TABS[k], show_scheme.bind(k), 22)
		tab.toggle_mode = true
		tabs.add_child(tab)
		_tabs.append(tab)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	box.add_child(scroll)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", MenuKit.pxi(10))
	scroll.add_child(text)
	_controls = _paragraph(text, "")
	_paragraph(text, RULES)
	# The fonts' licence has to travel with them.
	text.add_child(MenuKit.ink_label("Fonts", 14, InkUi.Face.ITALIC, InkUi.RUST))
	_paragraph(text, FONTS)
	var licence := _paragraph(text, _licence_text())
	licence.add_theme_font_size_override("font_size", MenuKit.pxi(10))
	var buttons := MenuKit.button_row(box)
	buttons.add_child(MenuKit.button("Back", close, MenuKit.BUTTON_SIZE, true))
	show_scheme(scheme)


func _paragraph(parent: Control, words: String) -> Label:
	var label := MenuKit.ink_label(words, 14)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label


## The licence from its file, without the copyright line at its top.
static func _licence_text() -> String:
	var whole := FileAccess.get_file_as_string(LICENCE_FILE)
	var start := whole.find("This Font Software")
	return whole.substr(maxi(start, 0)).strip_edges()


func show_scheme(which: int) -> void:
	scheme = which as Scheme
	_controls.text = CONTROLS[which]
	for k in _tabs.size():
		_tabs[k].set_pressed_no_signal(k == which)


## Opens on the scheme for a LocalInput.Device.
func open(device: int) -> void:
	match device:
		LocalInput.Device.TOUCH:
			show_scheme(Scheme.TOUCH)
		LocalInput.Device.GAMEPAD:
			show_scheme(Scheme.GAMEPAD)
		_:
			show_scheme(Scheme.KEYBOARD)
	visible = true
	_tabs[scheme].grab_focus()


func close() -> void:
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		Sound.click(true)
		close()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and visible:
		close()
