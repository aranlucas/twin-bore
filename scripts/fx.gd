class_name Fx
extends Node2D
## Lightweight debris particles and floating text, drawn in world space.

const MAX_PARTS := 600

var parts: Array[Dictionary] = []
var texts: Array[Dictionary] = []


func _ready() -> void:
	z_index = 20


func burst(pos: Vector2, color: Color, n: int, speed := 120.0) -> void:
	for i in n:
		var v := Vector2.from_angle(randf() * TAU) * randf_range(speed * 0.3, speed) + Vector2(0, -40)
		parts.append({"p": pos, "v": v, "life": randf_range(0.3, 0.8), "c": color, "s": randf_range(2.0, 4.0)})
	if parts.size() > MAX_PARTS:
		parts = parts.slice(parts.size() - MAX_PARTS)


func text(pos: Vector2, s: String, color: Color) -> void:
	texts.append({"p": pos, "s": s, "c": color, "life": 1.4})


func _process(dt: float) -> void:
	for p in parts:
		p["v"] += Vector2(0, 500) * dt
		p["p"] += p["v"] * dt
		p["life"] -= dt
	for t in texts:
		t["p"] += Vector2(0, -28) * dt
		t["life"] -= dt
	parts = parts.filter(func(p: Dictionary) -> bool: return p["life"] > 0.0)
	texts = texts.filter(func(t: Dictionary) -> bool: return t["life"] > 0.0)
	queue_redraw()


func _draw() -> void:
	for p in parts:
		var s: float = p["s"]
		draw_rect(Rect2(p["p"] - Vector2(s, s) * 0.5, Vector2(s, s)), p["c"])
	var font := ThemeDB.fallback_font
	for t in texts:
		var c: Color = t["c"]
		c.a = clampf(t["life"], 0.0, 1.0)
		var pos: Vector2 = t["p"] - Vector2(60, 0)
		draw_string(font, pos + Vector2(1, 1), t["s"], HORIZONTAL_ALIGNMENT_CENTER, 120, 14, Color(0, 0, 0, c.a))
		draw_string(font, pos, t["s"], HORIZONTAL_ALIGNMENT_CENTER, 120, 14, c)
