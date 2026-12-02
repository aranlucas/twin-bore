class_name Hud
extends Control
## Per-player overlay: depth darkness, gauges, team panel (bank, Sync, order),
## partner/ping locators, and the depot shop menu.

var rig: Rig
var game: Game
var cam: Camera2D
var font: Font
var vignette: GradientTexture2D


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = ThemeDB.fallback_font
	var g := Gradient.new()
	g.set_offset(0, 0.0)
	g.set_color(0, Color(0, 0, 0, 0))
	g.set_offset(1, 1.0)
	g.set_color(1, Color(0, 0, 0, 1))
	g.add_point(0.28, Color(0, 0, 0, 0))
	g.add_point(0.8, Color(0, 0, 0, 1))
	vignette = GradientTexture2D.new()
	vignette.gradient = g
	vignette.fill = GradientTexture2D.FILL_RADIAL
	vignette.fill_from = Vector2(0.5, 0.5)
	vignette.fill_to = Vector2(1.0, 0.5)
	vignette.width = 256
	vignette.height = 256


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	if rig == null:
		return
	var sz := size
	var depth_rows := maxf(0.0, rig.position.y / World.TILE)
	_draw_darkness(sz, depth_rows)
	_draw_locators(sz)
	_draw_gauges(depth_rows)
	_draw_team(sz)

	if rig.state == Rig.State.MENU:
		_draw_menu(sz)
	elif rig.at_depot and rig.state == Rig.State.NORMAL:
		_center_text(sz.y - 70, "DEPOT  -  press [%s] to shop" % rig.action_key, 16, Color("ffd166"))
	if rig.state == Rig.State.DOWNED:
		_panel(Rect2(sz.x * 0.5 - 190, sz.y * 0.62, 380, 64), 0.7)
		_center_text(sz.y * 0.62 + 26, "DOWN: %s  %ds" % [rig.down_reason, ceili(rig.down_timer)], 18, Color("ff6b6b"))
		_center_text(sz.y * 0.62 + 50, "%s can revive you. [%s] ping for help   [%s] call the tow" \
			% [rig.partner().label, rig.assist_key, rig.action_key], 12, Color("e0e1dd"))

	if rig.msg_t > 0.0:
		var a := clampf(rig.msg_t * 2.0, 0.0, 1.0)
		_center_text(sz.y * 0.32, rig.msg, 17, Color(1, 1, 1, a))

	if game.elapsed < 12.0 and rig.state != Rig.State.MENU and rig.state != Rig.State.DOWNED:
		var a2 := clampf((12.0 - game.elapsed) / 2.0, 0.0, 1.0)
		var y := sz.y * 0.64
		_panel(Rect2(sz.x * 0.5 - 230, y, 460, 108), a2 * 0.65)
		_center_text(y + 30, "TWIN BORE", 24, Color(1, 0.84, 0.4, a2))
		_center_text(y + 56, "Dig, haul ore to the DEPOT, upgrade your rig.", 14, Color(1, 1, 1, a2))
		_center_text(y + 76, "Stay close to LINK up: teamwork levels up your Sync perks.", 14, Color(1, 1, 1, a2))
		_center_text(y + 96, "Open the twin vaults. Bring home the Ancient Core.", 14, Color(1, 1, 1, a2))

	var help := "WASD move/dig   F blast/shop   G pass/ping (hold: recall)" if rig.prefix == "p1_" \
		else "Arrows move/dig   / blast/shop   . pass/ping (hold: recall)"
	_text(Vector2(14, sz.y - 14), help, 12, Color(1, 1, 1, 0.55))

	if game.core_recovered:
		_banner(sz, "ANCIENT CORE RECOVERED - YOU WIN!", Color("ff9e00"))
	elif game.won:
		_center_text(sz.y - 40, "$%s banked - the Core awaits below" % Game.fmt(Game.GOAL), 14, Color("ffd166"))


func _draw_darkness(sz: Vector2, depth_rows: float) -> void:
	var dark := clampf((depth_rows - 3.0) / 120.0, 0.0, 0.93)
	if dark <= 0.0:
		return
	var scale := rig.lamp()
	var r := Rect2(sz * 0.5 - sz * scale * 0.5, sz * scale)
	draw_texture_rect(vignette, r, false, Color(1, 1, 1, dark))


func _draw_gauges(depth_rows: float) -> void:
	_panel(Rect2(10, 10, 236, 142))
	_text(Vector2(22, 34), rig.label, 20, rig.body_color.lightened(0.25))
	_text(Vector2(62, 33), "Depth %d m" % int(depth_rows * World.METERS_PER_TILE), 15, Color.WHITE)
	if rig.position.y / World.TILE >= World.HEAT_ROW and not rig.heat_shield:
		_text(Vector2(170, 33), "HOT", 15, Color("ff6d00") if fmod(game.elapsed, 0.6) < 0.3 else Color("ffd166"))
	var fr := rig.fuel / rig.max_fuel()
	_bar(Rect2(22, 44, 212, 16), fr, Color("ffb703") if fr > 0.25 else Color("e63946"),
		"FUEL  %d / %d" % [int(rig.fuel), int(rig.max_fuel())], fr <= 0.25)
	var hr := rig.hull / rig.max_hull()
	_bar(Rect2(22, 66, 212, 16), hr, Color("52b788") if hr > 0.3 else Color("e63946"),
		"HULL  %d / %d" % [int(rig.hull), int(rig.max_hull())], hr <= 0.3)
	var full := rig.cargo.size() >= rig.cargo_cap()
	_text(Vector2(22, 102), "CARGO %d/%d" % [rig.cargo.size(), rig.cargo_cap()], 14,
		Color("ff6b6b") if full else Color("e0e1dd"))
	var cx := 118.0
	for i in mini(rig.cargo.size(), 16):
		var gem: Color = World.GEM_COLOR[rig.cargo[i]]
		draw_rect(Rect2(cx + (i % 8) * 14, 91 + (i / 8) * 12, 10, 10), gem)
	if rig.carrying_core:
		_text(Vector2(22, 120), "CARRYING THE CORE", 13, Color("ff9e00"))
	_text(Vector2(22, 140), "Charges: %d" % rig.charges, 14, Color("e0e1dd"))
	if rig.recall_cd > 0.0:
		_text(Vector2(118, 140), "recall %ds" % ceili(rig.recall_cd), 12, Color("c77dff"))


func _draw_team(sz: Vector2) -> void:
	var br := Rect2(sz.x - 236, 10, 226, 156)
	_panel(br)
	var x := br.position.x + 12
	_text(Vector2(x, 34), "TEAM $" + Game.fmt(game.bank), 18, Color("ffd166"))
	_bar(Rect2(x, 42, 202, 8), clampf(float(game.bank) / Game.GOAL, 0.0, 1.0), Color("ffd166"), "", false)

	# Sync level.
	var lv := game.sync_level
	var cur: int = Game.SYNC_XP[lv]
	var nxt: int = Game.SYNC_XP[mini(lv + 1, Game.SYNC_XP.size() - 1)]
	var ratio := 1.0 if lv >= Game.SYNC_XP.size() - 1 else float(game.sync_xp - cur) / float(nxt - cur)
	_text(Vector2(x, 70), "SYNC Lv%d" % lv, 15, Color("c77dff"))
	var link_s := "LINKED" if game.linked else "unlinked"
	_text(Vector2(x + 120, 70), link_s, 13, Color("80ed99") if game.linked else Color("8d99ae"))
	_bar(Rect2(x, 77, 202, 8), ratio, Color("c77dff"), "", false)
	if lv < Game.PERKS.size() - 1:
		_text(Vector2(x, 99), "Next: " + str(Game.PERKS[lv + 1][0]), 12, Color("adb5bd"))
	else:
		_text(Vector2(x, 99), "All perks unlocked", 12, Color("adb5bd"))

	# Depot order.
	var ore: int = game.contract["ore"]
	_text(Vector2(x, 121), "Order: %d/%d %s" % [int(game.contract["have"]), int(game.contract["need"]),
		World.NAMES[ore]], 13, World.GEM_COLOR[ore])
	_text(Vector2(x + 150, 121), "+$" + Game.fmt(int(game.contract["reward"])), 13, Color("ffd166"))

	# Friendly rivalry.
	var a := game.rigs[0]
	var b := game.rigs[1]
	var lead := "" if a.earned == b.earned else (a.label if a.earned > b.earned else b.label)
	_text(Vector2(x, 145), "%s $%s" % [a.label + ("*" if lead == a.label else ""), Game.fmt(a.earned)], 12, a.body_color.lightened(0.2))
	_text(Vector2(x + 104, 145), "%s $%s" % [b.label + ("*" if lead == b.label else ""), Game.fmt(b.earned)], 12, b.body_color.lightened(0.2))


## Edge-of-screen arrows pointing at the partner and their pings.
func _draw_locators(sz: Vector2) -> void:
	var p := rig.partner()
	var downed := p.state == Rig.State.DOWNED
	var txt := "%s %dm" % [p.label, int(rig.position.distance_to(p.position) / World.TILE * World.METERS_PER_TILE)]
	if downed:
		txt = "%s DOWN %ds" % [p.label, ceili(p.down_timer)]
	_edge_marker(sz, p.position, Color("ff595e") if downed else p.body_color, txt, downed)
	if game.pings.has(p.label):
		var pg: Dictionary = game.pings[p.label]
		_edge_marker(sz, pg["pos"], Color("c77dff"), "ping", true)


func _edge_marker(sz: Vector2, world_pos: Vector2, col: Color, txt: String, blink: bool) -> void:
	var center := cam.get_screen_center_position()
	var sp := (world_pos - center) * cam.zoom + sz * 0.5
	var inset := Rect2(Vector2(28, 170), sz - Vector2(56, 210))
	if Rect2(Vector2.ZERO, sz).grow(-8).has_point(sp):
		return
	var dir := (sp - sz * 0.5).normalized()
	var pt := Vector2(clampf(sp.x, inset.position.x, inset.end.x), clampf(sp.y, inset.position.y, inset.end.y))
	var c := col
	if blink and fmod(game.elapsed, 0.5) < 0.25:
		c = col.lightened(0.5)
	var perp := dir.orthogonal()
	draw_colored_polygon(PackedVector2Array([pt + dir * 14.0, pt - dir * 6.0 + perp * 9.0,
		pt - dir * 6.0 - perp * 9.0]), c)
	var tp := pt - dir * 22.0 + Vector2(-50, 5)
	_text_c(Rect2(tp, Vector2(100, 0)), txt, 12, c)


func _draw_menu(sz: Vector2) -> void:
	var items := game.menu_items(rig)
	var w := 360.0
	var h := 70.0 + items.size() * 25.0
	var r := Rect2(sz.x * 0.5 - w * 0.5, sz.y * 0.5 - h * 0.5 + 40, w, h)
	_panel(r, 0.88)
	draw_rect(r, rig.body_color, false, 2.0)
	_text(r.position + Vector2(16, 28), "DEPOT  (%s)" % rig.label, 18, Color("ffd166"))
	_text(r.position + Vector2(w - 120, 28), "$" + Game.fmt(game.bank), 16, Color("ffd166"))
	for i in items.size():
		var it: Dictionary = items[i]
		var y := r.position.y + 56 + i * 25
		var cost: int = it["cost"]
		var lock: String = it["lock"]
		var afford := cost >= 0 and cost <= game.bank and lock == ""
		if i == rig.menu_index:
			draw_rect(Rect2(r.position.x + 8, y - 18, w - 16, 24), Color(1, 1, 1, 0.12))
			_text(Vector2(r.position.x + 14, y), ">", 15, rig.body_color)
		var col := Color.WHITE if afford or (i < 2 and cost > 0) else Color("8d99ae")
		_text(Vector2(r.position.x + 30, y), str(it["label"]), 15, col)
		var cost_s := "--" if cost < 0 else ("full" if cost == 0 and i < 2 else "$" + Game.fmt(cost))
		var cost_c := Color("ffd166") if afford else Color("8d99ae")
		if lock != "":
			cost_s = "reach " + lock
			cost_c = Color("ff8fa3")
		_text(Vector2(r.position.x + w - 110, y), cost_s, 14, cost_c)
	var keys := "W/S pick   F buy   A/D leave" if rig.prefix == "p1_" else "Up/Down pick   / buy   Left/Right leave"
	_text(Vector2(r.position.x + 16, r.end.y - 8), keys, 12, Color("adb5bd"))


func _banner(sz: Vector2, s: String, col: Color) -> void:
	_panel(Rect2(0, sz.y * 0.45 - 30, sz.x, 52), 0.75)
	_center_text(sz.y * 0.45 + 4, s, 22, col)


func _panel(r: Rect2, alpha := 0.55) -> void:
	draw_rect(r, Color(0.04, 0.04, 0.07, alpha))


func _bar(r: Rect2, ratio: float, col: Color, label: String, blink: bool) -> void:
	draw_rect(r, Color(0, 0, 0, 0.6))
	var c := col
	if blink and fmod(game.elapsed, 0.6) < 0.3:
		c = col.lightened(0.4)
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(ratio, 0.0, 1.0), r.size.y)), c)
	draw_rect(r, Color(1, 1, 1, 0.25), false, 1.0)
	if label != "":
		_text(r.position + Vector2(6, r.size.y - 3), label, 12, Color.WHITE)


func _text(pos: Vector2, s: String, fs: int, col: Color) -> void:
	draw_string(font, pos + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.8 * col.a))
	draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _text_c(r: Rect2, s: String, fs: int, col: Color) -> void:
	draw_string(font, r.position + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, Color(0, 0, 0, 0.8 * col.a))
	draw_string(font, r.position, s, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, col)


func _center_text(y: float, s: String, fs: int, col: Color) -> void:
	draw_string(font, Vector2(1, y + 1), s, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, Color(0, 0, 0, 0.8 * col.a))
	draw_string(font, Vector2(0, y), s, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, col)
