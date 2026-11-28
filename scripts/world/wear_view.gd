class_name WearView
extends Node

## Draws the match's worn ski lines on the ground. Keeps one byte per wear
## cell in a small texture the ground shader reads, updating cells as they're
## written and walking the worn ones a few at a time to catch their fading.
## The texture goes up at most every UPLOAD_SECONDS, and nothing in the
## terrain's meshes changes.

## Worn cells looked at again each frame, to follow their fading.
const SWEEP_PER_FRAME := 200
const UPLOAD_SECONDS := 0.2

var world: WorldState
var material: ShaderMaterial
var texture: ImageTexture
var pixels := PackedByteArray()
## Cells drawn with some wear, and 1 per cell that's in that list.
var live := PackedInt32Array()
var in_live := PackedByteArray()
var _sweep := 0
var _dirty := false
var _since_upload := 0.0
var _side := 0


func _init(world_state: WorldState, ground: ShaderMaterial) -> void:
	name = "WearView"
	world = world_state
	material = ground


func _process(delta: float) -> void:
	if world == null or material == null:
		return
	if world.side != _side:
		_make(world.side)
	if _side == 0:
		return
	if world.touched_all:
		world.touched_all = false
		world.touched.clear()
		_redo_all()
	elif not world.touched.is_empty():
		for index in world.touched:
			_draw_cell(index)
		world.touched.clear()
	_sweep_live()
	_since_upload += delta
	if _dirty and _since_upload >= UPLOAD_SECONDS:
		upload()


## Puts the drawn wear on the texture now.
func upload() -> void:
	_since_upload = 0.0
	_dirty = false
	if _side == 0:
		return
	var image := Image.create_from_data(_side, _side, false, Image.FORMAT_L8, pixels)
	if texture == null:
		texture = ImageTexture.create_from_image(image)
		material.set_shader_parameter("wear_map", texture)
	else:
		texture.update(image)


func _make(side: int) -> void:
	_side = side
	pixels = PackedByteArray()
	pixels.resize(side * side)
	in_live = PackedByteArray()
	in_live.resize(side * side)
	live = PackedInt32Array()
	texture = null
	if side == 0:
		material.set_shader_parameter("wear_map", null)
		return
	var metres := side * WorldState.WEAR_CELL
	material.set_shader_parameter("wear_rect", Vector4(world.origin.x, world.origin.y, 1.0 / metres, 1.0 / metres))
	world.touched_all = true
	_dirty = true


func _redo_all() -> void:
	live.clear()
	in_live.fill(0)
	pixels.fill(0)
	for index in world.wear.size():
		if world.wear[index] != 0:
			_draw_cell(index)
	_dirty = true


func _draw_cell(index: int) -> void:
	if index < 0 or index >= pixels.size():
		return
	var value := world.cell_wear(index)
	if pixels[index] != value:
		pixels[index] = value
		_dirty = true
	if value > 0 and in_live[index] == 0:
		in_live[index] = 1
		live.append(index)


## Looks at a few worn cells, dropping those that have faded out.
func _sweep_live() -> void:
	var count := mini(SWEEP_PER_FRAME, live.size())
	for n in count:
		if live.is_empty():
			return
		if _sweep >= live.size():
			_sweep = 0
		var index := live[_sweep]
		var value := world.cell_wear(index)
		if pixels[index] != value:
			pixels[index] = value
			_dirty = true
		if value == 0:
			in_live[index] = 0
			live[_sweep] = live[live.size() - 1]
			live.resize(live.size() - 1)
		else:
			_sweep += 1
