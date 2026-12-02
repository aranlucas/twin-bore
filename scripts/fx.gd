class_name Fx
extends Node2D
## Lightweight debris particles, shock rings and floating text, drawn in world space.
##
## Particles live in parallel packed arrays rather than one Dictionary each:
## a burst can add hundreds per frame, and packed arrays avoid both the
## per-particle allocations and the lookups by key in the update loop.

const MAX_PARTS := 700
const GRAVITY := Vector2(0, 500)
const TEXT_LIFE := 1.4
const TEXT_RISE := Vector2(0, -28)
const RING_LIFE := 0.45

var _pos := PackedVector2Array()
var _vel := PackedVector2Array()
var _life := PackedFloat32Array()
var _max_life := PackedFloat32Array()
var _size := PackedFloat32Array()
var _color := PackedColorArray()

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


func _ready() -> void:
	z_index = 20


func burst(pos: Vector2, color: Color, n: int, speed := 120.0) -> void:
	for i in n:
		var v := (
			Vector2.from_angle(randf() * TAU) * randf_range(speed * 0.3, speed) + Vector2(0, -40)
		)
		var life := randf_range(0.3, 0.8)
		_pos.append(pos)
		_vel.append(v)
		_life.append(life)
		_max_life.append(life)
		_color.append(color)
		_size.append(randf_range(2.0, 4.5))
	var extra := _pos.size() - MAX_PARTS
	if extra > 0:  # drop the oldest
		_pos = _pos.slice(extra)
		_vel = _vel.slice(extra)
		_life = _life.slice(extra)
		_max_life = _max_life.slice(extra)
		_color = _color.slice(extra)
		_size = _size.slice(extra)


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
	var busy := not (_pos.is_empty() and _text_pos.is_empty() and _ring_pos.is_empty())
	if busy:
		_step_parts(dt)
		_step_texts(dt)
		_step_rings(dt)
	if busy or _drawn:
		queue_redraw()


## Moves the particles and drops the dead ones, compacting in place.
func _step_parts(dt: float) -> void:
	var keep := 0
	var fall := GRAVITY * dt
	for i in _pos.size():
		var life := _life[i] - dt
		if life <= 0.0:
			continue
		var v := _vel[i] + fall
		_vel[keep] = v
		_pos[keep] = _pos[i] + v * dt
		_life[keep] = life
		_max_life[keep] = _max_life[i]
		_color[keep] = _color[i]
		_size[keep] = _size[i]
		keep += 1
	if keep != _pos.size():
		_pos.resize(keep)
		_vel.resize(keep)
		_life.resize(keep)
		_max_life.resize(keep)
		_color.resize(keep)
		_size.resize(keep)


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
	_drawn = not (_pos.is_empty() and _text_pos.is_empty() and _ring_pos.is_empty())
	# Rings are few but long; a native arc each is cheaper than building
	# their outlines in script.
	for i in _ring_pos.size():
		var f := 1.0 - _ring_life[i] / RING_LIFE
		var c := _ring_color[i]
		c.a = (1.0 - f) * 0.8
		draw_arc(
			_ring_pos[i], _ring_radius[i] * (0.15 + 0.85 * f), 0, TAU, 32, c, 4.0 * (1.0 - f) + 1.0
		)
	# Plain rects batch natively, so particles stay on draw_rect().
	for i in _pos.size():
		var s := _size[i] * clampf(_life[i] / _max_life[i] * 1.6, 0.3, 1.0)
		var c := _color[i]
		var corner := _pos[i] - Vector2(s, s) * 0.5
		draw_rect(Rect2(corner, Vector2(s, s)), c)
		draw_rect(Rect2(corner, Vector2(s, 1)), c.lightened(0.4))
	var font := ThemeDB.fallback_font
	for i in _text_pos.size():
		var c := _text_color[i]
		c.a = clampf(_text_life[i], 0.0, 1.0)
		var pos := _text_pos[i] - Vector2(80, 0)
		var s := _text_str[i]
		draw_string(
			font, pos + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_CENTER, 160, 14, Color(0, 0, 0, c.a)
		)
		draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_CENTER, 160, 14, c)
