class_name DrillMap
extends MapBuilder

## The training drills' grounds, built from a MapSpec with no bases. The
## range and repair bay sit in a flat square with banks round it, the flag
## run is a lane down a slope with the flag and the way out at its foot, and
## Jet landing drops off a high ridge into a lit lane. Each slope and bank is
## a cliff layer.

const FLAG_X := -6.0
const EXIT_X := 35.0
const LANE_HALF_WIDTH := 9.0
const TARGET_Z := -42.0
const GENERATOR := Vector3.ZERO
const ATTACKER := Vector3(15.0, 0.0, 4.0)
const LANDING_LIP := -36.0
const LANDING_START := -26.0
const LANDING_END := 78.0
## Cargo run: the flag at the top of the slope, then the way out at EXIT_X.
const CARGO_X := -66.0
## Pass and catch: you stand at PASS_START and your teammate at PASS_MATE.
const PASS_START := Vector2(0.0, 18.0)
const PASS_MATE := Vector2(0.0, -14.0)
## Tow pickup: the sled, the dropped flag and the marker to bring it to.
const TOW_SLED := Vector2(-18.0, 18.0)
const TOW_FLAG := Vector2(-16.0, -10.0)
const TOW_MARKER := Vector2(18.0, 16.0)
const TOW_MARKER_RADIUS := 5.0
## Far enough past the ground that the cliffs' ends never show.
const REACH := 1000.0

var start := Transform3D.IDENTITY


## dress is "cargo" on the flag run's slope, or "pass" or "tow" on the range's
## flat square, and empty for the other drills.
func _init(flag_run: bool, repair: bool, landing := false, dress := "") -> void:
	super(DrillMap.make_spec(flag_run, landing), null, false)
	name = "DrillMap"
	if dress == "pass":
		start = pose(PASS_START)
		_pad(PASS_START, Palette.team(0))
		_pad(PASS_MATE, Palette.team(0))
	elif dress == "tow":
		start = pose(TOW_SLED + Vector2(2.6, 0.0))
		_build_tow_ground()
	elif flag_run:
		start = pose(Vector2(-72.0, 0.0), -PI * 0.5)
		_build_flag_lane(dress == "cargo")
	elif repair:
		start = pose(Vector2(0.0, 14.0))
		_build_repair_bay()
	elif landing:
		start = pose(Vector2(-78.0, 0.0), -PI * 0.5)
		_build_landing_lane()
	else:
		start = pose(Vector2(0.0, 6.0))
		_build_range()


## 64 cells of 3 m with the floor at 0, no noise and no edge mountains.
static func make_spec(flag_run: bool, landing: bool) -> MapSpec:
	var s := MapSpec.new()
	s.key = "drill"
	s.title = "Drill"
	s.cells = 64
	s.cell = 3.0
	s.play_half = Vector2(96.0, 96.0)
	s.mirrored = false
	s.bases = false
	s.edge_height = 0.0
	s.broad_amount = 0.0
	s.detail_amount = 0.0
	s.palette = Palette.paperback()
	if flag_run:
		# 28 m down from x = -72 to -15, banks 11 m up from 9 to 41 m off the
		# lane and a 14 m rise past the way out.
		s.add_cliff(Vector2(-43.5, REACH), Vector2(-43.5, -REACH), 28.0, 57.0)
		_banks(s, 25.0, 32.0, 11.0)
		s.add_cliff(Vector2(70.0, -REACH), Vector2(70.0, REACH), 14.0, 40.0)
	elif landing:
		# 20 m down from x = -78 to -39, then the 38 m ridge lip at -36.
		s.add_cliff(Vector2(-58.5, REACH), Vector2(-58.5, -REACH), 20.0, 39.0)
		s.add_cliff(Vector2(LANDING_LIP + 1.5, REACH), Vector2(LANDING_LIP + 1.5, -REACH), 38.0, 3.0)
		_banks(s, 25.0, 32.0, 11.0)
	else:
		# A flat square 58 m across with banks 22 m up to 77 m out each way,
		# twice that in the corners where two meet.
		_banks(s, 53.0, 48.0, 22.0)
		s.add_cliff(Vector2(53.0, -REACH), Vector2(53.0, REACH), 22.0, 48.0)
		s.add_cliff(Vector2(-53.0, REACH), Vector2(-53.0, -REACH), 22.0, 48.0)
	return s


## Banks either side of the middle in z, centred off it and width wide.
static func _banks(s: MapSpec, off: float, width: float, height: float) -> void:
	s.add_cliff(Vector2(REACH, off), Vector2(-REACH, off), height, width)
	s.add_cliff(Vector2(-REACH, -off), Vector2(REACH, -off), height, width)


func pose(at: Vector2, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, terrain.height_at(at.x, at.y) + 0.3, at.y))


func _build_flag_lane(cargo := false) -> void:
	var post := Cel.material(palette.structure)
	for x: float in [-66.0, -53.0, -40.0, -27.0, -14.0, 7.0, 19.0]:
		for side: float in [-1.0, 1.0]:
			var at := pose(Vector2(x, side * LANE_HALF_WIDTH)).origin
			_view(at + Vector3.UP * 0.25, Vector3(0.3, 1.1, 0.9), post)
	_gate(CARGO_X if cargo else FLAG_X, Palette.team(1))
	_gate(EXIT_X, Palette.team(0))


func _gate(x: float, colour: Color) -> void:
	var frame := Cel.material(palette.structure)
	var light := Cel.glow(colour)
	for side: float in [-1.0, 1.0]:
		_view(Vector3(x, 2.0, side * LANE_HALF_WIDTH), Vector3(0.7, 4.0, 0.7), frame)
		_view(Vector3(x, 3.8, side * LANE_HALF_WIDTH), Vector3(0.9, 0.45, 0.9), light)
	_view(Vector3(x, 4.2, 0.0), Vector3(0.34, 0.24, LANE_HALF_WIDTH * 2.0), light)


## A flat glowing square on the ground, 4 m across.
func _pad(at: Vector2, colour: Color) -> void:
	var light := Cel.glow(colour)
	for side: float in [-1.0, 1.0]:
		_view(Vector3(at.x, 0.05, at.y + side * 2.0), Vector3(4.0, 0.1, 0.24), light)
		_view(Vector3(at.x + side * 2.0, 0.05, at.y), Vector3(0.24, 0.1, 4.0), light)


func _build_tow_ground() -> void:
	var light := Cel.glow(Palette.team(0))
	var r := TOW_MARKER_RADIUS
	for side: float in [-1.0, 1.0]:
		_view(Vector3(TOW_MARKER.x, 0.05, TOW_MARKER.y + side * r), Vector3(r * 2.0, 0.1, 0.5), light)
		_view(Vector3(TOW_MARKER.x + side * r, 0.05, TOW_MARKER.y), Vector3(0.5, 0.1, r * 2.0), light)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			_view(Vector3(TOW_MARKER.x + x * r, 1.2, TOW_MARKER.y + z * r), Vector3(0.5, 2.4, 0.5), light)
	_pad(TOW_FLAG, Palette.team(1))


func _build_range() -> void:
	var frame := Cel.material(palette.structure)
	var light := Cel.glow(InkUi.AMBER)
	for x: float in [-23.0, 0.0, 23.0]:
		var ground := terrain.height_at(x, TARGET_Z)
		_view(Vector3(x, ground + 1.5, TARGET_Z), Vector3(0.9, 3.0, 1.3), frame)
		_view(Vector3(x, ground + 3.0, TARGET_Z), Vector3(1.15, 0.35, 1.5), light)
	_view(Vector3(0.0, 0.05, 4.0), Vector3(10.0, 0.12, 0.28), Cel.glow(Palette.team(0)))


func _build_landing_lane() -> void:
	var edge := Cel.glow(InkUi.AMBER)
	for side: float in [-1.0, 1.0]:
		for x: float in [-69.0, -57.0, -45.0, LANDING_LIP]:
			var post := pose(Vector2(x, side * LANE_HALF_WIDTH)).origin
			_view(post + Vector3.UP * 0.35, Vector3(0.4, 1.3, 0.7), edge)
	var light := Cel.glow(Palette.team(0))
	var length := LANDING_END - LANDING_START
	for side: float in [-1.0, 1.0]:
		_view(Vector3(LANDING_START + length * 0.5, 0.05, side * LANE_HALF_WIDTH), Vector3(length, 0.1, 0.28), light)
	for x: float in [LANDING_START, LANDING_END]:
		_view(Vector3(x, 0.05, 0.0), Vector3(0.28, 0.1, LANE_HALF_WIDTH * 2.0), light)


func _build_repair_bay() -> void:
	var wall := Cel.material(palette.structure)
	var light := Cel.glow(Palette.team(0))
	_box(self, Vector3(0.85, 3.6, 10.0), Transform3D(Basis.IDENTITY, Vector3(3.1, 1.8, 0.0)), wall)
	_box(self, Vector3(7.6, 3.6, 0.85), Transform3D(Basis.IDENTITY, Vector3(-0.3, 1.8, -5.0)), wall)
	_view(Vector3(3.1, 3.65, 0.0), Vector3(0.8, 0.12, 9.9), light)
	for x: float in [-2.4, 2.4]:
		_view(Vector3(x, 0.07, 6.2), Vector3(0.32, 0.14, 1.5), light)


func _view(at: Vector3, size: Vector3, material: Material) -> void:
	var view := MeshInstance3D.new()
	view.position = at
	view.mesh = Cel.box(size)
	view.material_override = material
	add_child(view)
