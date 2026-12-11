class_name Overlay
extends Node2D
## World-space visuals seen on both screens: cracks in tiles being drilled,
## the link tether, pings, vault switch beacons, lift pads, falling boulders,
## the rising magma, and a soft additive glow around everything that shines.

## Motes repeat every MOTE_SPAN pixels of world; MOTES of them per block.
const MOTE_SPAN := 512.0
const MOTES := 26

var game: Game
var t := 0.0
var glow: Node2D
var glow_tex: GradientTexture2D
var cracks: Node2D
var _batch := TriBatch.new()
var _crack_batch := TriBatch.new()


func _ready() -> void:
	z_index = 15
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # for the MSDF font
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.4, Color(1, 1, 1, 0.35))
	glow_tex = GradientTexture2D.new()
	glow_tex.gradient = g
	glow_tex.fill = GradientTexture2D.FILL_RADIAL
	glow_tex.fill_from = Vector2(0.5, 0.5)
	glow_tex.fill_to = Vector2(1.0, 0.5)
	glow_tex.width = 64
	glow_tex.height = 64
	glow = Node2D.new()
	glow.z_as_relative = false
	glow.z_index = 3  # over the tiles, under the rigs
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = mat
	glow.draw.connect(_draw_glow)
	add_child(glow)
	cracks = Node2D.new()
	cracks.z_as_relative = false
	cracks.z_index = 4  # on the tiles, under the rigs drilling into them
	cracks.draw.connect(_draw_cracks_layer)
	add_child(cracks)


func _process(dt: float) -> void:
	t += dt
	queue_redraw()
	glow.queue_redraw()
	cracks.queue_redraw()


## Soft light around every glowing tile either player can see.
func _draw_glow() -> void:
	var seen := {}
	for hud in game.huds:
		for l in hud.tile_lights:
			var pos := l.pos
			if seen.has(pos):
				continue
			seen[pos] = true
			var col := World.GEM_COLOR[l.tile] if l.tile != World.MAGMA else Color("ff7b00")
			var pulse := 0.85 + 0.15 * sin(t * 3.0 + pos.x * 0.05 + pos.y * 0.03)
			col.a = 0.5 * l.strength * pulse
			var r := l.radius * 0.8
			glow.draw_texture_rect(
				glow_tex, Rect2(pos - Vector2(r, r), Vector2(r, r) * 2.0), false, col
			)
	if game.warden != null and game.warden.awake():
		var wc := game.warden.color()
		wc.a = 0.35
		glow.draw_texture_rect(
			glow_tex,
			Rect2(game.warden.visual_position() - Vector2(150, 150), Vector2(300, 300)),
			false,
			wc
		)


# Everything goes into one batch in painting order; a helper that draws text
# flushes the batch first so the text lands on top of what came before it.
func _draw() -> void:
	if game == null or game.rigs.size() < 2:
		return
	_draw_tether()
	_draw_pings()
	_draw_boulders()
	_draw_lifts()
	_draw_gate_pads()
	_draw_motes()
	_draw_magma()
	_draw_vault_switches()
	_batch.flush(get_canvas_item())


func _draw_cracks_layer() -> void:
	if game == null:
		return
	for r in game.rigs:
		if r.state == Rig.State.DIGGING:
			_draw_cracks(r.dig_cell, clampf(r.dig_t, 0.0, 1.0), r.dig_dir)
	_crack_batch.flush(cracks.get_canvas_item())


## Cracks spreading through a tile as it is drilled, `f` of the way through.
## Seeded by the cell, so each tile cracks the same way every frame.
func _draw_cracks(cell: Vector2i, f: float, dir: Vector2i) -> void:
	var bt := _crack_batch
	var rect := Rect2(Vector2(cell) * World.TILE, Vector2(World.TILE, World.TILE))
	bt.rect(rect, Color(0, 0, 0, 0.4 * f))
	var rng := RandomNumberGenerator.new()
	rng.seed = cell.x * 73856093 + cell.y * 19349663
	var origin := rect.get_center() - Vector2(dir) * 15.0
	var steps := 6
	for i in 7:
		var a := Vector2(dir).angle() + rng.randf_range(-1.4, 1.4)
		var shown := f * steps * rng.randf_range(0.8, 1.3)
		var p := origin
		for k in steps:
			var step := (
				Vector2.from_angle(a + rng.randf_range(-0.7, 0.7)) * rng.randf_range(3.5, 6.5)
			)
			var nxt := (p + step).clamp(rect.position + Vector2(1, 1), rect.end - Vector2(1, 1))
			if k < shown:
				bt.line(p + Vector2(0.6, 0.6), nxt + Vector2(0.6, 0.6), Color(1, 1, 1, 0.18), 1.0)
				bt.line(p, nxt, Color(0.05, 0.03, 0.02, 0.95), 1.6)
			p = nxt
	var pulse := 0.25 + 0.25 * sin(t * 24.0)
	bt.rect_outline(rect.grow(-0.5), Color(1, 0.95, 0.8, pulse), 1.5)


## The link between the rigs as drawn this frame, or a faint dashed line to a
## downed partner who is still close.
func _draw_tether() -> void:
	var a := game.rigs[0]
	var b := game.rigs[1]
	var bt := _batch
	var pa := a.visual_position()
	var pb := b.visual_position()
	var dist := pa.distance_to(pb)
	if game.linked:
		var hot := game.bursting()
		var primed := game.burst_ready()
		var width := 2.0 + 2.0 * game.sync_charge / Game.CHARGE_MAX + (2.0 if hot else 0.0)
		var segs := 18
		var dir := pb - pa
		var perp := dir.orthogonal().normalized()
		var prev := pa
		for i in range(1, segs + 1):
			var f := float(i) / segs
			var wob := sin(f * PI) * sin(t * 6.0 + f * 9.0) * 4.0
			var p := pa + dir * f + perp * wob
			var c := a.body_color.lerp(b.body_color, f)
			if hot or (primed and fmod(t, 0.5) < 0.25):
				c = Color("ffd166")
			c.a = 0.55 + 0.25 * sin(t * 4.0)
			bt.line(prev, p, c, width)
			prev = p
		var mid := (pa + pb) * 0.5
		bt.circle(
			mid,
			3.0 + sin(t * 6.0) + (3.0 if primed or hot else 0.0),
			Color("ffd166") if primed or hot else Color("c77dff")
		)
	elif (
		(a.state == Rig.State.DOWNED or b.state == Rig.State.DOWNED)
		and dist < game.link_range() * 1.5
	):
		var n := int(dist / 10.0)
		for i in n:
			if i % 2 == 0:
				var p0 := pa.lerp(pb, float(i) / n)
				var p1 := pa.lerp(pb, float(i + 1) / n)
				bt.line(p0, p1, Color(1, 0.35, 0.35, 0.5), 1.5)


func _draw_pings() -> void:
	var font := Game.ui_font()
	var bt := _batch
	for key: String in game.pings:
		var pg := game.pings[key]
		var pos := pg.pos
		var col := pg.color
		var life := pg.t
		for k in 2:
			var r := fmod(t * 40.0 + k * 20.0, 40.0)
			var c := col
			c.a = (1.0 - r / 40.0) * clampf(life, 0.0, 1.0)
			bt.arc(pos, r + 6.0, 0, TAU, 32, c, 2.0)
		bt.flush(get_canvas_item())
		draw_string(
			font,
			pos + Vector2(-80, -30),
			"%s: %s" % [key, pg.text],
			HORIZONTAL_ALIGNMENT_CENTER,
			160,
			13,
			col.lightened(0.3)
		)


## Undermined boulders: they wobble on their perch, then drop.
func _draw_boulders() -> void:
	var bt := _batch
	var frac := (
		Engine.get_physics_interpolation_fraction()
		if is_physics_interpolated_and_enabled()
		else 1.0
	)
	for bd in game.boulders:
		var bp := bd.prev_pos.lerp(bd.pos, frac)
		if not bd.falling:
			var wob := sin(t * 40.0) * 2.0
			bt.arc(bp + Vector2(wob, 0), 15.0, 0, TAU, 20, Color(1, 0.85, 0.4, 0.7), 2.0)
		else:
			bt.circle(bp, 14.0, Color("2a2522"))
			bt.circle(bp, 12.5, Color("9a928a"))
			bt.circle(bp + Vector2(-3, -4), 6.0, Color("b5ada5"))
			bt.circle(bp + Vector2(4, 5), 5.0, Color("7d766f"))


func _draw_lifts() -> void:
	var font := Game.ui_font()
	var bt := _batch
	for lift in game.lifts:
		var lc := game.world.cell_center(lift.cell)
		for k in 3:
			var yy := lc.y - 22.0 - fmod(t * 30.0 + k * 14.0, 42.0)
			var la := 1.0 - (lc.y - 22.0 - yy) / 42.0
			bt.polyline(
				PackedVector2Array(
					[Vector2(lc.x - 7, yy + 5), Vector2(lc.x, yy), Vector2(lc.x + 7, yy + 5)]
				),
				Color(0.5, 0.93, 0.6, la * 0.8),
				2.0
			)
		bt.flush(get_canvas_item())
		draw_string(
			font,
			lc + Vector2(-50, -70),
			"LIFT",
			HORIZONTAL_ALIGNMENT_CENTER,
			100,
			11,
			Color(0.5, 0.93, 0.6, 0.8)
		)


func _draw_gate_pads() -> void:
	if not game.gate_open():
		return
	var bt := _batch
	for p in game.world.gate_pads:
		var pc := game.world.cell_center(p)
		var on := game.switch_occupant(p) != null
		var pcol := Color("80ed99") if on else Color("c77dff")
		pcol.a = 0.55 + 0.3 * sin(t * 4.0)
		bt.arc(pc, 14.0 + sin(t * 4.0) * 2.0, 0, TAU, 24, pcol, 2.5)
		bt.rect(Rect2(pc.x - 12, pc.y - 16 - 60, 24, 60), Color(pcol, 0.12))


## Vault switches glow through the rock.
func _draw_vault_switches() -> void:
	var bt := _batch
	for v in game.world.vaults:
		if v.open:
			continue
		var occupied := game.switches_held(v.switches)
		for sw in v.switches:
			var c := game.world.cell_center(sw)
			var on := game.switch_occupant(sw) != null
			var col := Color("80ed99") if on else Color("72efdd")
			col.a = 0.5 + 0.3 * sin(t * 3.0)
			bt.arc(c, 13.0 + sin(t * 3.0) * 2.0, 0, TAU, 24, col, 2.0)
			if occupied == 1 and on:
				var vc := v.center
				var line_c := Color("72efdd")
				line_c.a = 0.35
				bt.line(c, vc, line_c, 1.5)


## The awakened magma: a glowing sea that climbs the shaft.
func _draw_magma() -> void:
	if not game.magma_visible():
		return
	var y := game.magma_visual_y()
	var x0 := -3.0 * World.TILE
	var x1 := (World.W + 3.0) * World.TILE
	var bottom := (game.world.h + 4.0) * World.TILE
	var bt := _batch
	for i in 6:
		bt.rect(
			Rect2(x0, y - 20.0 - i * 22.0, x1 - x0, 22.0), Color(1.0, 0.45, 0.05, 0.16 - i * 0.025)
		)
	var crest := PackedVector2Array()
	var step := 16.0
	var x := x0
	while x <= x1:
		var wy := y + sin(x * 0.03 + t * 3.0) * 4.0 + sin(x * 0.011 - t * 1.7) * 5.0
		crest.append(Vector2(x, wy))
		x += step
	# The body as a strip of quads hanging from the wavy crest.
	var body := PackedVector2Array()
	body.resize((crest.size() - 1) * 6)
	for i in crest.size() - 1:
		var a := crest[i]
		var b := crest[i + 1]
		var k := i * 6
		body[k] = a
		body[k + 1] = b
		body[k + 2] = Vector2(b.x, bottom)
		body[k + 3] = a
		body[k + 4] = Vector2(b.x, bottom)
		body[k + 5] = Vector2(a.x, bottom)
	bt.triangles(body, Color(0.86, 0.24, 0.02, 0.93))
	bt.polyline(crest, Color("ffd166"), 4.0)
	for i in crest.size():
		crest[i] += Vector2(0, 9)
	bt.polyline(crest, Color(1.0, 0.6, 0.1, 0.8), 5.0)
	bt.flush(get_canvas_item())
	var dot := TriBatch.dot()
	for i in 40:
		var bx := x0 + fposmod(i * 131.7 + t * (8.0 + i % 5), x1 - x0)
		var by := y + 30.0 + fposmod(i * 71.3, 600.0)
		var r := 3.0 + (i % 4)
		draw_texture_rect(
			dot, Rect2(bx - r, by - r, r * 2.0, r * 2.0), false, Color(1.0, 0.75, 0.2, 0.5)
		)


## Dust drifting through the tunnels (glowing spores in the Hollow). The motes
## repeat every MOTE_SPAN pixels of world, so only the blocks in view are drawn.
func _draw_motes() -> void:
	var w := game.world
	var spores := w.level > 0
	var blocks := {}
	for i in game.cams.size():
		var half := game.huds[i].size / game.cams[i].zoom * 0.5
		var c := game.cams[i].get_screen_center_position()
		for by in range(floori((c.y - half.y) / MOTE_SPAN), floori((c.y + half.y) / MOTE_SPAN) + 1):
			for bx in range(
				floori((c.x - half.x) / MOTE_SPAN), floori((c.x + half.x) / MOTE_SPAN) + 1
			):
				blocks[Vector2i(bx, by)] = true
	# Motes are plain rects and dot sprites, which batch natively.
	_batch.flush(get_canvas_item())
	var dot := TriBatch.dot()
	for block: Vector2i in blocks:
		var origin := Vector2(block) * MOTE_SPAN
		for i in MOTES:
			var k := float(i * 37 + block.x * 11 + block.y * 23)
			var drift := Vector2(sin(k * 0.7) * 5.0, -6.0 - fposmod(k * 1.3, 7.0))
			var p := (
				origin
				+ Vector2(
					fposmod(k * 97.31 + t * drift.x + sin(t * 0.6 + k) * 9.0, MOTE_SPAN),
					fposmod(k * 53.77 + t * drift.y, MOTE_SPAN)
				)
			)
			if p.y < 0.0 and not spores:
				continue
			if w.get_tile(w.cell_of(p)) != World.AIR:
				continue
			var a := 0.2 + 0.2 * sin(t * 1.3 + k)
			if spores:
				var r := 1.2 + fposmod(k, 1.2)
				draw_texture_rect(
					dot,
					Rect2(p.x - r, p.y - r, r * 2.0, r * 2.0),
					false,
					Color(0.55, 1.0, 0.9, a + 0.15)
				)
			else:
				draw_rect(
					Rect2(p, Vector2(2, 2) if i % 3 == 0 else Vector2(1, 1)),
					Color(1.0, 0.92, 0.75, a)
				)
