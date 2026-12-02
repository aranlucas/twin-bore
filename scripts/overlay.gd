class_name Overlay
extends Node2D
## World-space co-op visuals seen on both screens: the link tether, pings,
## and vault switch beacons that glow through the rock.

var game: Game
var t := 0.0


func _ready() -> void:
	z_index = 15


func _process(dt: float) -> void:
	t += dt
	queue_redraw()


func _draw() -> void:
	if game == null or game.rigs.size() < 2:
		return
	var a := game.rigs[0]
	var b := game.rigs[1]
	var font := ThemeDB.fallback_font

	# Link tether.
	var dist := a.position.distance_to(b.position)
	if game.linked:
		var segs := 18
		var dir := (b.position - a.position)
		var perp := dir.orthogonal().normalized()
		var prev := a.position
		for i in range(1, segs + 1):
			var f := float(i) / segs
			var wob := sin(f * PI) * sin(t * 6.0 + f * 9.0) * 4.0
			var p := a.position + dir * f + perp * wob
			var c := a.body_color.lerp(b.body_color, f)
			c.a = 0.55 + 0.25 * sin(t * 4.0)
			draw_line(prev, p, c, 2.0)
			prev = p
		var mid := (a.position + b.position) * 0.5
		draw_circle(mid, 3.0 + sin(t * 6.0), Color("c77dff"))
	elif (a.state == Rig.State.DOWNED or b.state == Rig.State.DOWNED) and dist < Game.LINK_RANGE * 1.5:
		var n := int(dist / 10.0)
		for i in n:
			if i % 2 == 0:
				var p0 := a.position.lerp(b.position, float(i) / n)
				var p1 := a.position.lerp(b.position, float(i + 1) / n)
				draw_line(p0, p1, Color(1, 0.35, 0.35, 0.5), 1.5)

	# Pings.
	for key in game.pings:
		var pg: Dictionary = game.pings[key]
		var pos: Vector2 = pg["pos"]
		var col: Color = pg["color"]
		var life: float = pg["t"]
		for k in 2:
			var r := fmod(t * 40.0 + k * 20.0, 40.0)
			var c := col
			c.a = (1.0 - r / 40.0) * clampf(life, 0.0, 1.0)
			draw_arc(pos, r + 6.0, 0, TAU, 32, c, 2.0)
		draw_string(font, pos + Vector2(-80, -30), "%s: %s" % [key, pg["text"]],
			HORIZONTAL_ALIGNMENT_CENTER, 160, 13, col.lightened(0.3))

	# Vault switches glow through the rock.
	for v in game.world.vaults:
		if v["open"]:
			continue
		var occupied := 0
		for sw in v["switches"]:
			if game.switch_occupant(sw) != null:
				occupied += 1
		for sw in v["switches"]:
			var c := game.world.cell_center(sw)
			var on := game.switch_occupant(sw) != null
			var col := Color("80ed99") if on else Color("72efdd")
			col.a = 0.5 + 0.3 * sin(t * 3.0)
			draw_arc(c, 13.0 + sin(t * 3.0) * 2.0, 0, TAU, 24, col, 2.0)
			if occupied == 1 and on:
				var vc := game.world.vault_center(v)
				var line_c := Color("72efdd")
				line_c.a = 0.35
				draw_line(c, vc, line_c, 1.5)
