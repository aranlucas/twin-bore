class_name Depot
extends Node2D
## The surface trading post that sits on the landing pad.

const BLINK := 1.2  # seconds per beacon cycle, lit for the first half

var _beacon_on := false
var _batch := TriBatch.new()


func _ready() -> void:
	z_index = 1
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # for the MSDF font


func _process(_dt: float) -> void:
	# Only the beacon animates, so redraw just when it switches.
	var on := _beacon_lit()
	if on != _beacon_on:
		_beacon_on = on
		queue_redraw()


func _beacon_lit() -> bool:
	return fmod(Time.get_ticks_msec() / 1000.0, BLINK) < BLINK * 0.5


func _draw() -> void:
	var b := _batch
	var x0 := World.PAD_X0 * World.TILE + 8.0
	var x1 := (World.PAD_X1 + 1) * World.TILE - 8.0
	var w := x1 - x0
	# Back shed.
	b.rect(Rect2(x0, -92, w, 92), Color("8d99ae"))
	for i in range(0, int(w), 12):
		b.line(Vector2(x0 + i, -92), Vector2(x0 + i, 0), Color("7a8699"), 1.0)
	b.rect_outline(Rect2(x0, -92, w, 92), Color("495057"), 2.0)
	# Roof.
	b.convex(
		PackedVector2Array(
			[
				Vector2(x0 - 10, -92),
				Vector2(x1 + 10, -92),
				Vector2(x1 - 6, -112),
				Vector2(x0 + 6, -112)
			]
		),
		Color("9d4edd")
	)
	# Sign.
	var cx := (x0 + x1) * 0.5
	b.rect(Rect2(cx - 44, -136, 88, 22), Color("240046"))
	b.rect_outline(Rect2(cx - 44, -136, 88, 22), Color("ffd166"), 2.0)
	# Garage door.
	b.rect(Rect2(x0 + 12, -58, 52, 58), Color("343a40"))
	for i in 6:
		b.line(Vector2(x0 + 12, -52 + i * 9), Vector2(x0 + 64, -52 + i * 9), Color("495057"), 2.0)
	# Window.
	b.rect(Rect2(x1 - 54, -78, 38, 22), Color("bde0fe"))
	b.rect_outline(Rect2(x1 - 54, -78, 38, 22), Color("495057"), 2.0)
	# Fuel pump.
	b.rect(Rect2(x1 - 30, -40, 16, 40), Color("e63946"))
	b.rect(Rect2(x1 - 27, -34, 10, 8), Color("f1faee"))
	b.line(Vector2(x1 - 14, -30), Vector2(x1 - 4, -14), Color("212529"), 2.0)
	# Antenna beacon.
	b.line(Vector2(x1 - 12, -112), Vector2(x1 - 12, -150), Color("495057"), 2.0)
	b.circle(Vector2(x1 - 12, -152), 4.0, Color("ff595e") if _beacon_on else Color("6a040f"))
	b.flush(get_canvas_item())
	draw_string(
		Game.ui_font(),
		Vector2(cx - 44, -119),
		"DEPOT",
		HORIZONTAL_ALIGNMENT_CENTER,
		88,
		15,
		Color("ffd166")
	)
