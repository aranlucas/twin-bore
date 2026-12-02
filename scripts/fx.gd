class_name Fx
extends Node2D
## Lightweight debris particles, shock rings and floating text, drawn in world space.

const MAX_PARTS := 700

var parts: Array[Dictionary] = []
var texts: Array[Dictionary] = []
var rings: Array[Dictionary] = []


func _ready() -> void:
	z_index = 20


func burst(pos: Vector2, color: Color, n: int, speed := 120.0) -> void:
	for i in n:
		var v := Vector2.from_angle(randf() * TAU) * randf_range(speed * 0.3, speed) + Vector2(0, -40)
		var life := randf_range(0.3, 0.8)
		parts.append({"p": pos, "v": v, "life": life, "max": life, "c": color, "s": randf_range(2.0, 4.5)})
	if parts.size() > MAX_PARTS:
		parts = parts.slice(parts.size() - MAX_PARTS)


func text(pos: Vector2, s: String, color: Color) -> void:
	texts.append({"p": pos, "s": s, "c": color, "life": 1.4})


## An expanding shock ring.
func ring(pos: Vector2, color: Color, radius: float) -> void:
	rings.append({"p": pos, "c": color, "r": radius, "life": 0.45})


func _process(dt: float) -> void:
	for p in parts:
		p["v"] += Vector2(0, 500) * dt
		p["p"] += p["v"] * dt
		p["life"] -= dt
	for t in texts:
		t["p"] += Vector2(0, -28) * dt
		t["life"] -= dt
	for r in rings:
		r["life"] -= dt
	parts = parts.filter(func(p: Dictionary) -> bool: return p["life"] > 0.0)
	texts = texts.filter(func(t: Dictionary) -> bool: return t["life"] > 0.0)
	rings = rings.filter(func(r: Dictionary) -> bool: return r["life"] > 0.0)
	queue_redraw()


func _draw() -> void:
	for r in rings:
		var f := 1.0 - float(r["life"]) / 0.45
		var c: Color = r["c"]
		c.a = (1.0 - f) * 0.8
		draw_arc(r["p"], float(r["r"]) * (0.15 + 0.85 * f), 0, TAU, 32, c, 4.0 * (1.0 - f) + 1.0)
	for p in parts:
		var s: float = float(p["s"]) * clampf(float(p["life"]) / float(p["max"]) * 1.6, 0.3, 1.0)
		var c: Color = p["c"]
		draw_rect(Rect2(p["p"] - Vector2(s, s) * 0.5, Vector2(s, s)), c)
		draw_rect(Rect2(p["p"] - Vector2(s, s) * 0.5, Vector2(s, 1)), c.lightened(0.4))
	var font := ThemeDB.fallback_font
	for t in texts:
		var c: Color = t["c"]
		c.a = clampf(t["life"], 0.0, 1.0)
		var pos: Vector2 = t["p"] - Vector2(80, 0)
		draw_string(font, pos + Vector2(1, 1), t["s"], HORIZONTAL_ALIGNMENT_CENTER, 160, 14, Color(0, 0, 0, c.a))
		draw_string(font, pos, t["s"], HORIZONTAL_ALIGNMENT_CENTER, 160, 14, c)
