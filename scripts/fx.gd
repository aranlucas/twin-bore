class_name Fx
extends Node2D
## Lightweight particles (debris, chunks, sparks, glints), tile-break flashes,
## shock rings and floating text, drawn in world space.
##
## Particles live in parallel packed arrays rather than one Dictionary each:
## a burst can add hundreds per frame, and packed arrays avoid both the
## per-particle allocations and the lookups by key in the update loop.

enum Kind { DEBRIS, SPARK, GLINT }

const MAX_PARTS := 900
const GRAVITY := 500.0  # px/s² for debris; sparks and glints carry their own
const FLASH_LIFE := 0.14
const TEXT_LIFE := 1.4
const TEXT_RISE := Vector2(0, -28)
const TEXT_WIDTH := 260.0  # px a floating label is centred in; anything longer is clipped
const RING_LIFE := 0.45

var _pos := PackedVector2Array()
var _vel := PackedVector2Array()
var _life := PackedFloat32Array()
var _max_life := PackedFloat32Array()
var _size := PackedFloat32Array()
var _color := PackedColorArray()
var _kind := PackedByteArray()
var _grav := PackedFloat32Array()

var _flash_pos := PackedVector2Array()
var _flash_size := PackedVector2Array()
var _flash_life := PackedFloat32Array()
var _flash_color := PackedColorArray()

var _text_pos := PackedVector2Array()
var _text_life := PackedFloat32Array()
var _text_str := PackedStringArray()
var _text_color := PackedColorArray()

var _ring_pos := PackedVector2Array()
var _ring_life := PackedFloat32Array()
var _ring_radius := PackedFloat32Array()
var _ring_color := PackedColorArray()

## True while the last drawn frame still showed something, so one more redraw
## clears it once everything has faded.
var _drawn := false
var _batch := TriBatch.new()


func _ready() -> void:
	z_index = 20
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # for the MSDF font


func burst(pos: Vector2, color: Color, n: int, speed := 120.0) -> void:
	for i in n:
		var v := (
			Vector2.from_angle(randf() * TAU) * randf_range(speed * 0.3, speed) + Vector2(0, -40)
		)
		_add(pos, v, randf_range(0.3, 0.8), color, randf_range(2.0, 4.5))
	_cap()


## Bigger tumbling rock chunks for when a tile breaks.
func chunks(pos: Vector2, color: Color, n: int) -> void:
	for i in n:
		var v := Vector2.from_angle(randf() * TAU) * randf_range(60.0, 170.0) + Vector2(0, -90)
		var at := pos + Vector2(randf_range(-10, 10), randf_range(-10, 10))
		_add(at, v, randf_range(0.5, 0.9), color.darkened(randf() * 0.3), randf_range(4.0, 7.0))
	_cap()


## Hot streaks flying off hard rock and metal.
func spark(pos: Vector2, dir: Vector2, n := 2) -> void:
	for i in n:
		var v := (-dir).rotated(randf_range(-1.1, 1.1)) * randf_range(120.0, 260.0)
		_add(pos, v, randf_range(0.12, 0.3), Color("ffe8a3"), 1.5, Kind.SPARK, 200.0)
	_cap()


## Twinkling glints in an ore's colour.
func sparkle(pos: Vector2, color: Color, n := 1) -> void:
	for i in n:
		var v := Vector2.from_angle(randf() * TAU) * randf_range(20.0, 70.0)
		var at := pos + Vector2(randf_range(-8, 8), randf_range(-8, 8))
		_add(at, v, randf_range(0.3, 0.6), color.lightened(0.3), 3.0, Kind.GLINT, -20.0)
	_cap()


## A brief fill over a tile that just broke.
func flash(cell_rect: Rect2, color := Color.WHITE) -> void:
	_flash_pos.append(cell_rect.position)
	_flash_size.append(cell_rect.size)
	_flash_color.append(color)
	_flash_life.append(FLASH_LIFE)


func _add(
	pos: Vector2,
	v: Vector2,
	life: float,
	color: Color,
	size: float,
	kind := Kind.DEBRIS,
	grav := GRAVITY
) -> void:
	_pos.append(pos)
	_vel.append(v)
	_life.append(life)
	_max_life.append(life)
	_color.append(color)
	_size.append(size)
	_kind.append(kind)
	_grav.append(grav)


## Drops the oldest particles past MAX_PARTS.
func _cap() -> void:
	var extra := _pos.size() - MAX_PARTS
	if extra > 0:
		_pos = _pos.slice(extra)
		_vel = _vel.slice(extra)
		_life = _life.slice(extra)
		_max_life = _max_life.slice(extra)
		_color = _color.slice(extra)
		_size = _size.slice(extra)
		_kind = _kind.slice(extra)
		_grav = _grav.slice(extra)


func text(pos: Vector2, s: String, color: Color) -> void:
	_text_pos.append(pos)
	_text_str.append(s)
	_text_color.append(color)
	_text_life.append(TEXT_LIFE)


## An expanding shock ring.
func ring(pos: Vector2, color: Color, radius: float) -> void:
	_ring_pos.append(pos)
	_ring_color.append(color)
	_ring_radius.append(radius)
	_ring_life.append(RING_LIFE)


func _process(dt: float) -> void:
	var busy := _busy()
	if busy:
		_step_parts(dt)
		_step_flashes(dt)
		_step_texts(dt)
		_step_rings(dt)
	if busy or _drawn:
		queue_redraw()


func _busy() -> bool:
	return not (
		_pos.is_empty() and _flash_pos.is_empty() and _text_pos.is_empty() and _ring_pos.is_empty()
	)


## Moves the particles and drops the dead ones, compacting in place.
func _step_parts(dt: float) -> void:
	var keep := 0
	for i in _pos.size():
		var life := _life[i] - dt
		if life <= 0.0:
			continue
		var v := _vel[i] + Vector2(0, _grav[i] * dt)
		_vel[keep] = v
		_pos[keep] = _pos[i] + v * dt
		_life[keep] = life
		_max_life[keep] = _max_life[i]
		_color[keep] = _color[i]
		_size[keep] = _size[i]
		_kind[keep] = _kind[i]
		_grav[keep] = _grav[i]
		keep += 1
	if keep != _pos.size():
		_pos.resize(keep)
		_vel.resize(keep)
		_life.resize(keep)
		_max_life.resize(keep)
		_color.resize(keep)
		_size.resize(keep)
		_kind.resize(keep)
		_grav.resize(keep)


func _step_flashes(dt: float) -> void:
	var keep := 0
	for i in _flash_pos.size():
		var life := _flash_life[i] - dt
		if life <= 0.0:
			continue
		_flash_pos[keep] = _flash_pos[i]
		_flash_size[keep] = _flash_size[i]
		_flash_life[keep] = life
		_flash_color[keep] = _flash_color[i]
		keep += 1
	if keep != _flash_pos.size():
		_flash_pos.resize(keep)
		_flash_size.resize(keep)
		_flash_life.resize(keep)
		_flash_color.resize(keep)


func _step_texts(dt: float) -> void:
	var keep := 0
	var rise := TEXT_RISE * dt
	for i in _text_pos.size():
		var life := _text_life[i] - dt
		if life <= 0.0:
			continue
		_text_pos[keep] = _text_pos[i] + rise
		_text_life[keep] = life
		_text_str[keep] = _text_str[i]
		_text_color[keep] = _text_color[i]
		keep += 1
	if keep != _text_pos.size():
		_text_pos.resize(keep)
		_text_life.resize(keep)
		_text_str.resize(keep)
		_text_color.resize(keep)


func _step_rings(dt: float) -> void:
	var keep := 0
	for i in _ring_pos.size():
		var life := _ring_life[i] - dt
		if life <= 0.0:
			continue
		_ring_pos[keep] = _ring_pos[i]
		_ring_life[keep] = life
		_ring_radius[keep] = _ring_radius[i]
		_ring_color[keep] = _ring_color[i]
		keep += 1
	if keep != _ring_pos.size():
		_ring_pos.resize(keep)
		_ring_life.resize(keep)
		_ring_radius.resize(keep)
		_ring_color.resize(keep)


func _draw() -> void:
	_drawn = _busy()
	for i in _flash_pos.size():
		var fc := _flash_color[i]
		fc.a = clampf(_flash_life[i] / FLASH_LIFE, 0.0, 1.0) * 0.85
		draw_rect(Rect2(_flash_pos[i], _flash_size[i]), fc)
	# Rings are few but long; a native arc each is cheaper than building
	# their outlines in script.
	for i in _ring_pos.size():
		var f := 1.0 - _ring_life[i] / RING_LIFE
		var c := _ring_color[i]
		c.a = (1.0 - f) * 0.8
		draw_arc(
			_ring_pos[i], _ring_radius[i] * (0.15 + 0.85 * f), 0, TAU, 32, c, 4.0 * (1.0 - f) + 1.0
		)
	# Plain rects batch natively, so debris stays on draw_rect(); the lines of
	# sparks and glints go into one TriBatch on top.
	for i in _pos.size():
		var c := _color[i]
		match _kind[i]:
			Kind.SPARK:
				_batch.line(_pos[i], _pos[i] - _vel[i] * 0.03, c, _size[i])
			Kind.GLINT:
				c.a = clampf(_life[i] * 3.0, 0.0, 1.0)
				var k := _size[i] * (0.6 + 0.4 * sin(_life[i] * 40.0))
				_batch.line(_pos[i] - Vector2(k, 0), _pos[i] + Vector2(k, 0), c, 1.5)
				_batch.line(_pos[i] - Vector2(0, k), _pos[i] + Vector2(0, k), c, 1.5)
			_:
				var s := _size[i] * clampf(_life[i] / _max_life[i] * 1.6, 0.3, 1.0)
				var corner := _pos[i] - Vector2(s, s) * 0.5
				draw_rect(Rect2(corner, Vector2(s, s)), c)
				draw_rect(Rect2(corner, Vector2(s, 1)), c.lightened(0.4))
	_batch.flush(get_canvas_item())
	var font := Game.ui_font()
	for i in _text_pos.size():
		var c := _text_color[i]
		c.a = clampf(_text_life[i], 0.0, 1.0)
		var pos := _text_pos[i] - Vector2(TEXT_WIDTH * 0.5, 0)
		var s := _text_str[i]
		draw_string(
			font,
			pos + Vector2(1, 1),
			s,
			HORIZONTAL_ALIGNMENT_CENTER,
			TEXT_WIDTH,
			14,
			Color(0, 0, 0, c.a)
		)
		draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_CENTER, TEXT_WIDTH, 14, c)
