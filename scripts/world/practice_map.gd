class_name PracticeMap
extends MapBuilder

## The ski practice course, built from a MapSpec with no bases: a lane
## walled by banks either side, running from a steep start down to the ski
## gate, up over a crest to jet, across a flat landing to the flag and up an
## uphill runout past it. Each slope is a cliff layer across the lane.

const START_X := -120.0
const SKI_X := -65.0
const CREST_X := 37.0
const FLAG_X := 108.0
const RUNOUT_X := 198.0
const HALF_LANE := 13.0
## Far enough past the course that the cliffs' ends never show.
const REACH := 1000.0


func _init() -> void:
	super(PracticeMap.make_spec(), null, false)
	name = "PracticeMap"
	_gate(START_X + 8.0, 5.0, InkUi.CREAM)
	_gate(SKI_X, 6.0, InkUi.ORANGE)
	_gate(CREST_X, 10.0, InkUi.PINK)
	_gate(FLAG_X, 6.0, Palette.team(1))
	for x: float in [-93.0, -45.0, -18.0, 12.0, 63.0, 84.0, 124.0, 149.0, 174.0]:
		for side: float in [-1.0, 1.0]:
			var z := side * HALF_LANE
			_view(Vector3(x, ground_height(x, z) + 0.45, z), Vector3(0.65, 0.9, 0.65), Cel.material(palette.structure))


## 144 cells of 3 m, so the grid points fall where the course needs them,
## with no noise, edge mountains or bases.
static func make_spec() -> MapSpec:
	var s := MapSpec.new()
	s.key = "ski_practice"
	s.title = "Ski practice"
	s.cells = 144
	s.cell = 3.0
	s.play_half = Vector2(216.0, 216.0)
	s.mirrored = false
	s.bases = false
	s.edge_height = 0.0
	s.broad_amount = 0.0
	s.detail_amount = 0.0
	s.palette = Palette.paperback()
	# The start: 33 m down from x = -114 to -45.
	s.add_cliff(Vector2(-79.5, REACH), Vector2(-79.5, -REACH), 33.0, 69.0)
	# The crest to jet over, 12 m up from x = -30 to 37.
	s.add_cliff(Vector2(3.5, -REACH), Vector2(3.5, REACH), 12.0, 67.0)
	# The flat landing takes a fast skier, with an uphill runout past the flag.
	s.add_cliff(Vector2(161.0, -REACH), Vector2(161.0, REACH), 18.0, 74.0)
	# Banks 18 m up from 13 to 48 m off the lane's middle.
	s.add_cliff(Vector2(REACH, 30.5), Vector2(-REACH, 30.5), 18.0, 35.0)
	s.add_cliff(Vector2(-REACH, -30.5), Vector2(REACH, -30.5), 18.0, 35.0)
	return s


func spawn_transform() -> Transform3D:
	var position := Vector3(START_X, ground_height(START_X, 0.0) + 0.3, 0.0)
	return Transform3D(Basis(Vector3.UP, -PI * 0.5), position)


func flag_position() -> Vector3:
	return Vector3(FLAG_X, ground_height(FLAG_X, 0.0), 0.0)


func _gate(x: float, height: float, colour: Color) -> void:
	var ground := ground_height(x, 0.0)
	var post := Cel.material(palette.structure)
	var light := Cel.glow(colour)
	for side: float in [-1.0, 1.0]:
		var z := side * HALF_LANE
		_view(Vector3(x, ground + height * 0.5, z), Vector3(0.5, height, 0.65), post)
		_view(Vector3(x, ground + height - 0.55, z), Vector3(0.72, 0.8, 0.82), light)
	_view(Vector3(x, ground + height, 0.0), Vector3(0.22, 0.22, HALF_LANE * 2.0), light)


func _view(at: Vector3, size: Vector3, material: Material) -> void:
	var view := MeshInstance3D.new()
	view.mesh = Cel.box(size)
	view.material_override = material
	view.position = at
	add_child(view)
