class_name Depot
extends Node2D
## The surface trading post that sits on the landing pad.


func _ready() -> void:
	z_index = 1


func _process(_dt: float) -> void:
	queue_redraw() # for the blinking beacon


func _draw() -> void:
	var x0 := World.PAD_X0 * World.TILE + 8.0
	var x1 := (World.PAD_X1 + 1) * World.TILE - 8.0
	var w := x1 - x0
	# Back shed.
	draw_rect(Rect2(x0, -92, w, 92), Color("8d99ae"))
	for i in range(0, int(w), 12):
		draw_line(Vector2(x0 + i, -92), Vector2(x0 + i, 0), Color("7a8699"), 1.0)
	draw_rect(Rect2(x0, -92, w, 92), Color("495057"), false, 2.0)
	# Roof.
	draw_colored_polygon(PackedVector2Array([Vector2(x0 - 10, -92), Vector2(x1 + 10, -92),
		Vector2(x1 - 6, -112), Vector2(x0 + 6, -112)]), Color("9d4edd"))
	# Sign.
	var cx := (x0 + x1) * 0.5
	draw_rect(Rect2(cx - 44, -136, 88, 22), Color("240046"))
	draw_rect(Rect2(cx - 44, -136, 88, 22), Color("ffd166"), false, 2.0)
	draw_string(ThemeDB.fallback_font, Vector2(cx - 44, -119), "DEPOT", HORIZONTAL_ALIGNMENT_CENTER, 88, 15, Color("ffd166"))
	# Garage door.
	draw_rect(Rect2(x0 + 12, -58, 52, 58), Color("343a40"))
	for i in 6:
		draw_line(Vector2(x0 + 12, -52 + i * 9), Vector2(x0 + 64, -52 + i * 9), Color("495057"), 2.0)
	# Window.
	draw_rect(Rect2(x1 - 54, -78, 38, 22), Color("bde0fe"))
	draw_rect(Rect2(x1 - 54, -78, 38, 22), Color("495057"), false, 2.0)
	# Fuel pump.
	draw_rect(Rect2(x1 - 30, -40, 16, 40), Color("e63946"))
	draw_rect(Rect2(x1 - 27, -34, 10, 8), Color("f1faee"))
	draw_line(Vector2(x1 - 14, -30), Vector2(x1 - 4, -14), Color("212529"), 2.0)
	# Antenna beacon.
	draw_line(Vector2(x1 - 12, -112), Vector2(x1 - 12, -150), Color("495057"), 2.0)
	var on := fmod(Time.get_ticks_msec() / 1000.0, 1.2) < 0.6
	draw_circle(Vector2(x1 - 12, -152), 4.0, Color("ff595e") if on else Color("6a040f"))
