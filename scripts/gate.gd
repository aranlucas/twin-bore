class_name Gate
extends Node2D
## The old Gate on the Crust's surface. Dead stone until the Ancient Core is
## brought home; then both rigs stand on its pads to descend into the Hollow.

var game: Game
var t := 0.0
var _was_open := false
var _batch := TriBatch.new()


func _ready() -> void:
	z_index = 1
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # for the MSDF font
	visibility_changed.connect(func() -> void: set_process(is_visible_in_tree()))


func _process(dt: float) -> void:
	t += dt
	# Closed, the Gate is dead stone: redraw only when it changes state.
	var open := game != null and game.gate_open()
	if open or open != _was_open:
		_was_open = open
		queue_redraw()


func center() -> Vector2:
	return Vector2((World.GATE_X0 + World.GATE_X1 + 1) * 0.5 * World.TILE, 0.0)


func _draw() -> void:
	var c := center()
	var open := game != null and game.gate_open()
	var charge := game.gate_charge if game != null else 0.0
	var stone := Color("4a4458")
	var edge := Color("2c2838")
	var rune := Color("c77dff") if open else Color("5d5670")
	var b := _batch
	# Twin pylons.
	for sx: float in [-1.0, 1.0]:
		var x: float = c.x + sx * 78.0
		var pylon := PackedVector2Array(
			[Vector2(x - 12, 0), Vector2(x - 9, -118), Vector2(x + 9, -118), Vector2(x + 12, 0)]
		)
		b.convex(pylon, stone)
		b.polyline(pylon, edge, 2.0)
		for i in 5:
			var glow := rune
			if open:
				glow = rune.lightened(0.3 + 0.3 * sin(t * 4.0 + i))
			b.rect(Rect2(x - 3, -24 - i * 20, 6, 10), glow)
	# The arch.
	b.arc(c + Vector2(0, -112), 80.0, PI, TAU, 28, stone, 16.0)
	b.arc(c + Vector2(0, -112), 88.0, PI, TAU, 28, edge, 2.0)
	b.arc(c + Vector2(0, -112), 72.0, PI, TAU, 28, edge, 2.0)
	b.circle(c + Vector2(0, -192), 9.0, edge)
	b.circle(c + Vector2(0, -192), 6.0, Color("ff9e00") if open else Color("3a3446"))
	if not open:
		b.flush(get_canvas_item())
		draw_string(
			Game.ui_font(),
			c + Vector2(-90, -54),
			"a dead gate",
			HORIZONTAL_ALIGNMENT_CENTER,
			180,
			12,
			Color(1, 1, 1, 0.35)
		)
		return
	# The portal: swirling rings that tighten as the rigs charge it.
	var portal := c + Vector2(0, -92)
	for i in 7:
		var r := 64.0 - i * 8.0 + sin(t * 2.0 + i) * 2.0
		var col := Color("7b2cbf").lerp(Color("e0aaff"), i / 6.0)
		col.a = 0.16 + 0.06 * i + 0.3 * charge
		b.xform = Transform2D(0.0, Vector2(1.0, 1.25), 0.0, portal)
		b.arc(Vector2.ZERO, r, t * (1.0 + i * 0.3), t * (1.0 + i * 0.3) + PI * 1.5, 24, col, 5.0)
	b.xform = Transform2D(0.0, Vector2(1.0, 1.25), 0.0, portal)
	b.circle(Vector2.ZERO, 16.0 + 30.0 * charge, Color(0.9, 0.75, 1.0, 0.25 + 0.5 * charge))
	b.xform = Transform2D.IDENTITY
	b.flush(get_canvas_item())
