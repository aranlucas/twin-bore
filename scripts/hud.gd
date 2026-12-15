class_name Hud
extends Control
## Per-player overlay: lamp-lit darkness, gauges, team panel (bank, Sync, order,
## relics), depth map, partner/ping locators, the depot shop, the Warden's
## health bar, title cards and the end screen.

const MAX_LIGHTS := 32
const LOW_FUEL := 0.25
const LOW_HULL := 0.3
const DARK_SHADER := """
shader_type canvas_item;
// xy = screen position, z = radius, w = strength
uniform vec4 lights[32];
uniform int count = 0;
uniform float dark = 0.0;
uniform vec2 size = vec2(640.0, 720.0);
// Screen row of the magma surface; everything near and below it is lit.
uniform float glow_y = 100000.0;

void fragment() {
	vec2 p = UV * size;
	float unlit = 1.0;
	for (int i = 0; i < count; i++) {
		float d = distance(p, lights[i].xy);
		float f = 1.0 - smoothstep(lights[i].z * 0.35, lights[i].z, d);
		unlit *= 1.0 - f * lights[i].w;
	}
	unlit *= smoothstep(0.0, 170.0, glow_y - p.y);
	COLOR = vec4(0.0, 0.0, 0.015, dark * unlit);
}
"""

var rig: Rig
var game: Game
var cam: Camera2D
var font: Font
var dark_rect: ColorRect
var dark_mat: ShaderMaterial
## Glowing tiles in view, rescanned a few times a second. Shared with the
## Overlay, which paints their coloured glow.
var tile_lights: Array[World.Light] = []
var _controls_hint: Label
var _scan_t := 0.0
## Shapes for the current layer go into one triangle batch and text is queued,
## so the HUD costs a couple of draw calls instead of one per panel, bar and
## string. _layer() paints both; call it before anything that must cover them.
var _b := TriBatch.new()
var _text_pos := PackedVector2Array()
var _text_str := PackedStringArray()
var _text_fmt := PackedInt32Array()  # font size << 2 | horizontal alignment
var _text_width := PackedFloat32Array()
var _text_color := PackedColorArray()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # for the MSDF font
	font = Game.ui_font()
	var sh := Shader.new()
	sh.code = DARK_SHADER
	dark_mat = ShaderMaterial.new()
	dark_mat.shader = sh
	dark_rect = ColorRect.new()
	dark_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	dark_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dark_rect.show_behind_parent = true
	dark_rect.material = dark_mat
	add_child(dark_rect)

	_controls_hint = Label.new()
	_controls_hint.name = "ControlsHint"
	_controls_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controls_hint.text = (
		"WASD move/dig   Q/E near/far   F blast/shop/lift   G pass/ping (hold: recall)   Esc pause"
		if rig.prefix == "p1_"
		else "Arrows move/dig   K/L near/far   / blast/shop/lift   . pass/ping (hold: recall)   Esc pause"
	)
	_controls_hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.88))
	_controls_hint.add_theme_font_override("font", font)
	_controls_hint.resize_font_to_fit = true
	_controls_hint.maximum_font_size = 12
	_controls_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_controls_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_controls_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_controls_hint)
	_controls_hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_controls_hint.offset_left = 14
	_controls_hint.offset_right = -14
	_controls_hint.offset_top = -38
	_controls_hint.offset_bottom = -4


func _process(dt: float) -> void:
	if rig == null:
		return
	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = 0.12
		_scan_lights()
	_update_darkness()
	_controls_hint.visible = not game.awaiting_choice and not game.show_end and game.fade() <= 0.0
	queue_redraw()


func to_screen(world_pos: Vector2) -> Vector2:
	return (world_pos - cam.get_screen_center_position()) * cam.zoom + size * 0.5


func darkness() -> float:
	var rows := maxf(0.0, rig.position.y / World.TILE)
	if game.world.level == 0:
		return clampf((rows - 3.0) / 120.0, 0.0, 0.93)
	return clampf(0.5 + rows / 90.0, 0.0, 0.95)  # the Hollow has no sun at all


func _scan_lights() -> void:
	var half := size / cam.zoom * 0.5 / World.TILE
	var c := cam.get_screen_center_position() / World.TILE
	var rect := Rect2i(
		floori(c.x - half.x) - 3,
		floori(c.y - half.y) - 3,
		ceili(half.x * 2.0) + 6,
		ceili(half.y * 2.0) + 6
	)
	tile_lights = rig.world.lights_in(rect, game.has_relic("lens"), MAX_LIGHTS - 5)


func _update_darkness() -> void:
	var dark := darkness()
	dark_rect.visible = dark > 0.0
	if dark <= 0.0:
		return
	var z := cam.zoom.x
	var arr := PackedVector4Array()
	var sp := to_screen(rig.visual_position())
	arr.append(Vector4(sp.x, sp.y, size.x * 0.4 * rig.lamp(), 1.0))
	var p := rig.partner()
	var pp := to_screen(p.visual_position())
	if p.world == rig.world:
		arr.append(
			Vector4(pp.x, pp.y, 150.0 * p.lamp(), 0.9 if p.state != Rig.State.DOWNED else 0.5)
		)
	if game.world.level > 0 and rig.world == game.world:
		var dp := to_screen(game.world.depot_rect().get_center() + Vector2(0, -40))
		arr.append(Vector4(dp.x, dp.y, 330.0 * z, 0.85))  # the depot's floodlights
	if rig.world == game.world and game.warden != null:
		var wp := to_screen(game.warden.visual_position())
		arr.append(Vector4(wp.x, wp.y, (320.0 if game.warden.awake() else 150.0) * z, 0.9))
	for l in tile_lights:
		var lp := to_screen(l.pos)
		arr.append(Vector4(lp.x, lp.y, l.radius * z, l.strength))
	var n := mini(arr.size(), MAX_LIGHTS)
	arr.resize(MAX_LIGHTS)
	dark_mat.set_shader_parameter("lights", arr)
	dark_mat.set_shader_parameter("count", n)
	dark_mat.set_shader_parameter("dark", dark)
	dark_mat.set_shader_parameter("size", size)
	dark_mat.set_shader_parameter(
		"glow_y",
		to_screen(Vector2(0, game.magma_visual_y())).y if game.magma_visible() else 100000.0
	)


# Painted back to front. Shapes and text queue up until _layer() paints them, so
# each panel that must cover what is already queued calls _layer() first.
func _draw() -> void:
	if rig == null:
		return
	var sz := size
	if _controls_hint.visible:
		_panel(Rect2(8, sz.y - 38, sz.x - 16, 34), .84)
	_draw_locators(sz)
	_draw_depth_map(sz)
	_draw_gauges()
	_draw_partner()
	_draw_team(sz)
	_draw_warden_bar(sz)
	_draw_prompt(sz)
	_draw_downed(sz)
	if rig.msg_t > 0.0 and not game.show_end:
		var a := clampf(rig.msg_t * 2.0, 0.0, 1.0)
		_center_text(sz.y * 0.445, rig.msg, 17, Color(1, 1, 1, a))
	_draw_card(sz)
	_draw_intro(sz)
	_draw_alerts(sz)

	if game.show_end:
		_layer()
		_draw_end(sz)
	if game.awaiting_choice:
		_layer()
		_draw_continue(sz)
	var fade := game.fade()
	if fade > 0.0:
		_layer()
		_b.rect(Rect2(Vector2.ZERO, sz), Color(0.03, 0.0, 0.06, fade))
		_center_text(sz.y * 0.5, "DESCENDING...", 22, Color(0.88, 0.67, 1.0, fade))
	_layer()


## The depot menu while it is open, else a line about what the action key does
## here: the depot, the Gate or a lift station.
func _draw_prompt(sz: Vector2) -> void:
	if rig.state == Rig.State.MENU:
		_layer()
		_draw_menu(sz)
	elif rig.world != game.world and rig.position.y < 0 and rig.on_floor:
		var key := "Q" if rig.prefix == "p1_" else "K"
		_center_text(
			sz.y - 70, "Hold [%s] to return to the front seam and depot" % key, 15, Color("ffde8a")
		)
	elif rig.at_depot and rig.state == Rig.State.NORMAL:
		_center_text(
			sz.y - 70, "DEPOT  -  press [%s] to shop" % rig.action_key, 16, Color("ffd166")
		)
	elif (
		game.gate_open()
		and rig.world == game.world
		and absf(rig.position.x - game.gate_center().x) < 200.0
		and rig.position.y < 0.0
	):
		_center_text(
			sz.y - 70,
			(
				"THE GATE  -  both rigs on the glowing pads to descend"
				if game.gate_charge <= 0.0
				else "HOLD...  %d%%" % int(game.gate_charge * 100.0)
			),
			16,
			Color("e0aaff")
		)
	elif rig.at_lift and rig.state == Rig.State.NORMAL:
		_center_text(sz.y - 70, _lift_prompt(), 16, Color("80ed99"))


## The anchor depends on where the partner stays until the sale.
func _lift_prompt() -> String:
	if rig.carrying_core:
		return "The Core can't ride the lift. Haul it up together!"
	var prompt := "LIFT  [%s] to depot" % rig.action_key
	var pct := roundi(game.anchor_bonus(rig) * 100.0)
	if pct > 0 and not rig.cargo.is_empty():
		prompt += "  ·  +%d%% anchor only by hand" % pct
	return prompt


## What happened and what to do about it, for a rig that is down.
func _draw_downed(sz: Vector2) -> void:
	if rig.state != Rig.State.DOWNED:
		return
	_layer()
	_panel(Rect2(sz.x * 0.5 - 190, sz.y * 0.62, 380, 64), 0.7)
	_center_text(
		sz.y * 0.62 + 26,
		"DOWN: %s  %ds" % [rig.down_reason, ceili(rig.down_timer)],
		18,
		Color("ff6b6b")
	)
	_center_text(
		sz.y * 0.62 + 50,
		(
			"%s can revive you. [%s] ping for help   [%s] call the tow"
			% [rig.partner().label, rig.assist_key, rig.action_key]
		),
		12,
		Color("e0e1dd")
	)


## A title card across the screen: a new level, a relic, the Warden.
func _draw_card(sz: Vector2) -> void:
	if game.card_t <= 0.0 or game.show_end or game.awaiting_choice:
		return
	var a := clampf(game.card_t, 0.0, 1.0)
	var card_y := sz.y * 0.335
	_layer()
	_panel(Rect2(0, card_y - 34, sz.x, 78), a * 0.6)
	_b.rect(Rect2(0, card_y - 34, sz.x, 2), Color(1, 0.84, 0.4, a * 0.8))
	_b.rect(Rect2(0, card_y + 42, sz.x, 2), Color(1, 0.84, 0.4, a * 0.8))
	_center_text(card_y, game.card_title, 30, Color(1, 0.84, 0.4, a))
	_center_text(card_y + 28, game.card_sub, 13, Color(1, 1, 1, a))


## How to play, over the first seconds of a run.
func _draw_intro(sz: Vector2) -> void:
	if (
		game.elapsed >= 12.0
		or game.awaiting_choice
		or rig.state == Rig.State.MENU
		or rig.state == Rig.State.DOWNED
	):
		return
	var a := clampf((12.0 - game.elapsed) / 2.0, 0.0, 1.0)
	var y := sz.y * 0.64
	_layer()
	_panel(Rect2(sz.x * 0.5 - 230, y, 460, 108), a * 0.82)
	_center_text(y + 30, "TWIN BORE", 24, Color(1, 0.84, 0.4, a))
	_center_text(y + 56, "Dig, haul ore to the DEPOT, upgrade your rig.", 14, Color(1, 1, 1, a))
	_center_text(
		y + 76, "Stay close to LINK up: teamwork levels up your Sync perks.", 14, Color(1, 1, 1, a)
	)
	_center_text(y + 96, "Find vaults and the depot on the front seam.", 14, Color(1, 1, 1, a))


## The Sync Burst countdown or call to fire it, and how close the magma is.
func _draw_alerts(sz: Vector2) -> void:
	if game.burst_ready() and rig.state == Rig.State.NORMAL:
		_center_text(
			sz.y * 0.72,
			(
				"SYNC BURST READY  -  both hold [%s] + [%s]"
				% [game.rigs[0].assist_key, game.rigs[1].assist_key]
			),
			15,
			Color("ffd166") if fmod(game.elapsed, 0.6) < 0.4 else Color("fff3b0")
		)
	elif game.bursting():
		_center_text(sz.y * 0.72, "SYNC BURST  %ds" % ceili(game.burst_t), 15, Color("ffd166"))
	if game.magma_active:
		var gap := int((game.magma_y - rig.position.y) / World.TILE * World.METERS_PER_TILE)
		var hot := gap < 60
		_center_text(
			sz.y - 96,
			"MAGMA %d m below" % maxi(gap, 0) if gap > 0 else "IN THE MAGMA!",
			18,
			Color("ff595e") if hot and fmod(game.elapsed, 0.4) < 0.2 else Color("ffb703")
		)
	elif game.won and not game.core_recovered:
		_center_text(
			sz.y - 40,
			"$%s banked - the Core awaits below" % Game.fmt(Game.GOAL),
			14,
			Color("ffd166")
		)


## The launch prompt: carry on with the saved run, or start a new one.
func _draw_continue(sz: Vector2) -> void:
	var gold := Color(1, 0.84, 0.4)
	var y := sz.y * 0.4
	_b.rect(Rect2(Vector2.ZERO, sz), Color(0.02, 0.01, 0.04, 0.55))
	_panel(Rect2(0, y - 40, sz.x, 116), 0.75)
	_b.rect(Rect2(0, y - 40, sz.x, 2), Color(gold, 0.8))
	_b.rect(Rect2(0, y + 74, sz.x, 2), Color(gold, 0.8))
	_center_text(y, "CONTINUE YOUR RUN?", 28, gold)
	_center_text(y + 28, game.continue_summary, 15, Color.WHITE)
	_center_text(
		y + 56,
		"%s or %s: continue      N: new run" % [game.rigs[0].action_key, game.rigs[1].action_key],
		13,
		Color(1, 1, 1, 0.75)
	)


func _draw_gauges() -> void:
	_panel(Rect2(10, 10, 236, 142))
	_b.rect(Rect2(10, 18, 3, 126), rig.body_color)  # this player's colour down the edge
	_text(Vector2(22, 34), rig.label, 20, rig.body_color.lightened(0.25))
	_text(Vector2(62, 33), "Depth %d m" % game.depth_m(rig.position), 15, Color.WHITE)
	if (
		rig.position.y / World.TILE >= game.world.heat_row
		and not rig.heat_shield
		and not rig.carrying_core
	):
		_text(
			Vector2(190, 33),
			"HOT",
			15,
			Color("ff6d00") if fmod(game.elapsed, 0.6) < 0.3 else Color("ffd166")
		)
	var fr := rig.fuel / rig.max_fuel()
	_bar(
		Rect2(22, 44, 212, 16),
		fr,
		Color("ffb703") if fr > LOW_FUEL else Color("e63946"),
		"FUEL  %d / %d" % [int(rig.fuel), int(rig.max_fuel())],
		fr <= LOW_FUEL
	)
	var hr := rig.hull / rig.max_hull()
	_bar(
		Rect2(22, 66, 212, 16),
		hr,
		Color("52b788") if hr > LOW_HULL else Color("e63946"),
		"HULL  %d / %d" % [int(rig.hull), int(rig.max_hull())],
		hr <= LOW_HULL
	)
	var full := rig.cargo.size() >= rig.cargo_cap()
	_text(
		Vector2(22, 102),
		"CARGO %d/%d" % [rig.cargo.size(), rig.cargo_cap()],
		14,
		Color("ff6b6b") if full else Color("e0e1dd")
	)
	var cx := 118.0
	for i in mini(rig.cargo.size(), 16):
		var gem: Color = World.GEM_COLOR[rig.cargo[i]]
		@warning_ignore("integer_division")
		var gp := Vector2(cx + (i % 8) * 14 + 5, 96 + (i / 8) * 12)
		_b.convex(
			PackedVector2Array(
				[gp + Vector2(0, -5), gp + Vector2(5, 0), gp + Vector2(0, 5), gp + Vector2(-5, 0)]
			),
			gem
		)
		_b.line(gp + Vector2(-3, -1), gp + Vector2(0, -4), gem.lightened(0.6), 1.0)
	_draw_seams()
	if rig.carrying_core:
		_text(Vector2(180, 33), "CORE", 13, Color("ff9e00"))
	_text(Vector2(22, 140), "Charges: %d" % rig.charges, 14, Color("e0e1dd"))
	_draw_haul_value()
	if rig.recall_cd > 0.0:
		_text(Vector2(100, 140), "recall %ds" % ceili(rig.recall_cd), 12, Color("c77dff"))


## What the hold would sell for right now, vein bonus included, at the right of the
## charges line. It turns gold while a vein streak is still running.
func _draw_haul_value() -> void:
	if rig.cargo.is_empty():
		return
	var value := rig.vein_bonus
	for t in rig.cargo:
		value += World.VALUE[t]
	var streaking := game.elapsed - rig.last_ore_t <= Rig.VEIN_WINDOW and rig.vein_streak >= 2
	_queue_text(
		Vector2(118, 140),
		"$" + Game.fmt(value),
		HORIZONTAL_ALIGNMENT_RIGHT,
		116,
		14,
		Color("ffd166") if streaking else Color("e0e1dd")
	)


## Keep the other rig's vital signs in sight even across seams. During a
## rescue, replace them with the time remaining and progress toward revival.
func _draw_partner() -> void:
	var p := rig.partner()
	var down := p.state == Rig.State.DOWNED
	var alert := Color("ff796b")
	var normal := Color("e0e1dd")
	_panel(Rect2(10, 157, 236, 47))
	_b.rect(Rect2(10, 164, 3, 33), p.body_color)
	_text(Vector2(22, 176), p.label, 15, p.body_color.lightened(.25))
	var location := "%s  ·  %d m" % [World.SEAM_NAMES[p.world.seam], game.depth_m(p.position)]
	_text(Vector2(51, 176), location, 13, normal)
	var status := _partner_status()
	var color := alert if down or status == "FULL" else Color("ffd166")
	if status != "":
		_queue_text(Vector2(156, 176), status, HORIZONTAL_ALIGNMENT_RIGHT, 78, 12, color)
	if down:
		var tip := "Move close to revive"
		if rig.state == Rig.State.DOWNED:
			tip = "Both rigs down"
		elif p.rescue_t > 0.0 and rig.distance_to_rig(p) < Rig.RESCUE_RANGE:
			_bar(Rect2(22, 182, 212, 16), p.rescue_t / Rig.RESCUE_TIME, Color("52b788"), "", false)
			tip = "Stay close to revive"
		_text(Vector2(22, 195), tip, 12, Color.WHITE)
		return
	var fuel := p.fuel / p.max_fuel()
	var hull := p.hull / p.max_hull()
	var ore := "Ore %d/%d" % [p.cargo.size(), p.cargo_cap()]
	_text(
		Vector2(22, 195), "Fuel %d%%" % ceili(fuel * 100), 12, alert if fuel <= LOW_FUEL else normal
	)
	_text(
		Vector2(97, 195), "Hull %d%%" % ceili(hull * 100), 12, alert if hull <= LOW_HULL else normal
	)
	_text(Vector2(170, 195), ore, 12, alert if p.cargo.size() >= p.cargo_cap() else normal)


func _partner_status() -> String:
	var p := rig.partner()
	if p.state == Rig.State.DOWNED:
		return "DOWN %ds" % ceili(p.down_timer)
	if p.carrying_core:
		return "CORE"
	if p.at_depot:
		return "DEPOT"
	if p.at_lift:
		return "LIFT"
	return "FULL" if p.cargo.size() >= p.cargo_cap() else ""


## Show both rigs' depth and the material directly in front of or behind us.
func _draw_seams() -> void:
	var near := "Q" if rig.prefix == "p1_" else "K"
	var far := "E" if rig.prefix == "p1_" else "L"
	var cell := rig.world.cell_of(rig.position)
	for slice in game.seams:
		var x := 24.0 + slice.seam * 72.0
		var active := slice == rig.world
		var color := rig.body_color if active else Color("8390a2")
		var label := World.SEAM_NAMES[slice.seam].to_upper()
		if not active and absi(slice.seam - rig.world.seam) == 1:
			var key := near if slice.seam < rig.world.seam else far
			var t := slice.get_tile(cell)
			if t == World.AIR:
				label = key + "  OPEN"
			else:
				label = key + "  " + World.NAMES[t].left(7)
				if slice.is_ore(t):
					color = World.GEM_COLOR[t]
				elif t in [World.MAGMA, World.GAS, World.BOULDER, World.BEDROCK]:
					color = Color("ff796b")
		_text(Vector2(x, 120), label, 11, color.lightened(.18))
		if rig.partner().world == slice:
			_b.rect(Rect2(x, 123, 56, 2), rig.partner().body_color)


## The shared panel: bank, Sync level and charge, the depot order, what each
## player has earned, and the relics found.
func _draw_team(sz: Vector2) -> void:
	var br := Rect2(sz.x - 236, 10, 226, 194)
	_panel(br)
	var x := br.position.x + 12
	_text(Vector2(x, 34), "TEAM $" + Game.fmt(int(game.bank_shown)), 18, Color("ffd166"))
	_bar(
		Rect2(x, 42, 202, 8),
		clampf(game.bank_shown / Game.GOAL, 0.0, 1.0),
		Color("ffd166"),
		"",
		false
	)
	_draw_sync(x)
	# Depot order.
	var order := game.contract
	_text(
		Vector2(x, 137),
		"Order: %d/%d %s" % [order.have, order.need, World.NAMES[order.ore]],
		13,
		World.GEM_COLOR[order.ore]
	)
	_text(Vector2(x + 150, 137), "+$" + Game.fmt(order.reward), 13, Color("ffd166"))
	# Friendly rivalry.
	var a := game.rigs[0]
	var b := game.rigs[1]
	var lead := game.top_earner()
	_text(
		Vector2(x, 161),
		"%s $%s" % [a.label + ("*" if lead == a else ""), Game.fmt(a.earned)],
		12,
		a.body_color.lightened(0.2)
	)
	_text(
		Vector2(x + 104, 161),
		"%s $%s" % [b.label + ("*" if lead == b else ""), Game.fmt(b.earned)],
		12,
		b.body_color.lightened(0.2)
	)
	_draw_relic_sockets(x)


## The Sync level with its XP bar and next perk, then the charge that fills
## while the rigs work linked and is spent on a Sync Burst.
func _draw_sync(x: float) -> void:
	var lv := game.sync_level
	var cur: int = Game.SYNC_XP[lv]
	var nxt: int = Game.SYNC_XP[mini(lv + 1, Game.SYNC_XP.size() - 1)]
	var ratio := (
		1.0 if lv >= Game.SYNC_XP.size() - 1 else float(game.sync_xp - cur) / float(nxt - cur)
	)
	_text(Vector2(x, 70), "SYNC Lv%d" % lv, 15, Color("c77dff"))
	var anchor_s := _anchor_line()
	if anchor_s != "":
		_text(Vector2(x + 120, 70), anchor_s, 13, Color("ffd166"))
	else:
		var link_s := "LINKED" if game.linked else "unlinked"
		_text(Vector2(x + 120, 70), link_s, 13, Color("80ed99") if game.linked else Color("8d99ae"))
	_bar(Rect2(x, 77, 202, 8), ratio, Color("c77dff"), "", false)
	if lv < Game.PERKS.size() - 1:
		_text(Vector2(x, 99), "Next: " + str(Game.PERKS[lv + 1]["name"]), 12, Color("adb5bd"))
	else:
		_text(Vector2(x, 99), "All perks unlocked", 12, Color("adb5bd"))

	var cr := Rect2(x + 46, 105, 156, 8)
	if lv < Game.PERK_BURST:
		_text(Vector2(x, 113), "Burst", 12, Color(1, 1, 1, 0.3))
		_b.rect(cr, Color(0, 0, 0, 0.4))
	elif game.bursting():
		_text(Vector2(x, 113), "BURST", 12, Color("ffd166"))
		_bar(cr, game.burst_t / Game.BURST_TIME, Color("ffd166"), "", true)
	else:
		var full := game.sync_charge >= Game.CHARGE_MAX
		_text(Vector2(x, 113), "Burst", 12, Color("ffd166") if full else Color("adb5bd"))
		_bar(
			cr,
			game.sync_charge / Game.CHARGE_MAX,
			Color("ffd166") if full else Color("9d7bd8"),
			"",
			full
		)


## Four sockets, filled as the relics are found.
func _draw_relic_sockets(x: float) -> void:
	_text(Vector2(x, 188), "Relics", 12, Color("adb5bd"))
	var i := 0
	for id: String in Game.RELICS:
		var c := Vector2(x + 62 + i * 22, 183)
		i += 1
		var has := game.has_relic(id)
		var col: Color = Game.RELICS[id]["color"] if has else Color(1, 1, 1, 0.14)
		_b.convex(
			PackedVector2Array(
				[c + Vector2(0, -8), c + Vector2(7, 0), c + Vector2(0, 8), c + Vector2(-7, 0)]
			),
			col
		)
		if has:
			_b.line(c + Vector2(-4, -2), c + Vector2(0, -6), Color.WHITE, 1.5)


## The anchor bonus as this player sees it once the rigs have split up, shown in place of
## "unlinked": the upper rig reads what its ore would sell for, the lower rig what it is
## holding open for its partner.
func _anchor_line() -> String:
	if game.linked or rig.state == Rig.State.DOWNED or rig.partner().state == Rig.State.DOWNED:
		return ""
	var p := rig.partner()
	if rig.position.y < p.position.y:
		var mine := roundi(game.anchor_bonus(rig) * 100.0)
		return "anchor +%d%%" % mine if mine > 0 else ""
	var theirs := roundi(game.anchor_bonus(p) * 100.0)
	return "%s gets +%d%%" % [p.label, theirs] if theirs > 0 else ""


## A strip down the left edge: the whole level at a glance.
func _draw_depth_map(sz: Vector2) -> void:
	var w := game.world
	var top := 224.0
	var bot := sz.y - 44.0
	var x := 16.0
	var span := bot - top
	_panel(Rect2(x - 6, top - 10, 22, span + 20), 0.45)
	_b.rect(Rect2(x, top, 10, span), Color(1, 1, 1, 0.08))
	var strata: Array = World.LEVELS[w.level]["strata"]
	for i in strata.size():
		var band: Array = strata[i]
		var from: int = band[0]
		var tile: int = band[1]
		var y0 := top + span * float(from) / w.h
		var y1 := bot
		if i < strata.size() - 1:
			var next: Array = strata[i + 1]
			var next_from: int = next[0]
			y1 = top + span * float(next_from) / w.h
		_b.rect(Rect2(x, y0, 10, y1 - y0), World.BASE_COLOR[tile].lightened(0.1))
	if w.heat_row < w.h:
		var hy := top + span * float(w.heat_row) / w.h
		_b.line(Vector2(x - 2, hy), Vector2(x + 12, hy), Color("ff6d00"), 1.0)
	for v in w.vaults:
		var vy := top + span * float(v.y0) / w.h
		var col := Color("72efdd")
		if v.open:
			col = Color("80ed99")
		elif v.core:
			col = Color("ff9e00")
		elif v.arena:
			col = Color("f43f5e")
		_b.rect(Rect2(x - 1, vy - 2, 12, 5), col if v.seen or v.open else Color(1, 1, 1, 0.3))
	if game.magma_visible():
		var my := top + span * clampf(game.magma_y / (w.h * World.TILE), 0.0, 1.0)
		_b.rect(Rect2(x, my, 10, bot - my), Color(1.0, 0.4, 0.05, 0.85))
		_b.line(Vector2(x - 3, my), Vector2(x + 13, my), Color("ffd166"), 2.0)
	_b.rect_outline(Rect2(x, top, 10, span), Color(1, 1, 1, 0.3), 1.0)
	_b.rect(Rect2(x - 3, top - 5, 16, 4), Color("ffd166"))  # the depot
	for r in game.rigs:
		var ry := top + span * clampf(r.position.y / (w.h * World.TILE), 0.0, 1.0)
		var px := x + 12.0 if r == rig else x - 2.0
		var dirx := 1.0 if r == rig else -1.0
		_b.convex(
			PackedVector2Array(
				[
					Vector2(px, ry),
					Vector2(px + 7.0 * dirx, ry - 5.0),
					Vector2(px + 7.0 * dirx, ry + 5.0)
				]
			),
			r.body_color if r.state != Rig.State.DOWNED else Color("ff595e")
		)


func _draw_warden_bar(sz: Vector2) -> void:
	var wd := game.warden
	if wd == null or not wd.awake():
		return
	var w := 300.0
	var r := Rect2(sz.x * 0.5 - w * 0.5, sz.y - 132, w, 14)
	_panel(r.grow(8), 0.6)
	_text_c(Rect2(r.position + Vector2(0, -6), Vector2(w, 0)), "THE WARDEN", 13, wd.color())
	var seg := (w - 8.0) / Warden.PHASES
	for i in Warden.PHASES:
		var sr := Rect2(r.position.x + i * (seg + 4.0), r.position.y, seg, r.size.y)
		_b.rect(sr, Color(0, 0, 0, 0.6))
		var fill := 0.0
		if i > wd.phase:
			fill = 1.0
		elif i == wd.phase:
			fill = clampf(wd.hp / Warden.PHASE_HP, 0.0, 1.0)
		_b.rect(Rect2(sr.position, Vector2(sr.size.x * fill, sr.size.y)), Warden.PHASE_COLOR[i])
		_b.rect_outline(sr, Color(1, 1, 1, 0.3), 1.0)
	var tip := (
		"shield up: hold both lit switches"
		if wd.state == Warden.State.SHIELDED
		else "STUNNED - ram it!  %ds" % ceili(wd.stun_t)
	)
	if wd.state == Warden.State.DYING:
		tip = ""
	_text_c(Rect2(r.position + Vector2(0, 30), Vector2(w, 0)), tip, 12, Color("e0e1dd"))


func _draw_end(sz: Vector2) -> void:
	var a := clampf(game.end_t / 1.2, 0.0, 1.0)
	_b.rect(Rect2(Vector2.ZERO, sz), Color(0.02, 0.02, 0.05, 0.72 * a))
	var w := minf(sz.x - 40.0, 460.0)
	var r := Rect2(sz.x * 0.5 - w * 0.5, sz.y * 0.5 - 190, w, 380)
	_panel(r, 0.9 * a, Color(1, 0.84, 0.4, a))
	var y := r.position.y
	_center_text(y + 44, "THE WARDEN IS BROKEN", 26, Color(1, 0.84, 0.4, a))
	_center_text(y + 68, "The heart of the planet is yours.", 13, Color(1, 1, 1, a))
	_center_text(y + 104, game.rank(), 20, Color(0.78, 0.49, 1.0, a))
	var st := game.stats
	var t := int(st.time)
	@warning_ignore("integer_division")
	var clock := "%d:%02d:%02d" % [t / 3600, (t / 60) % 60, t % 60]
	var rows: Array[PackedStringArray] = [
		PackedStringArray(["Time", clock]),
		PackedStringArray(
			["Deepest dig", "%s m" % Game.fmt(game.deepest_row * World.METERS_PER_TILE)]
		),
		PackedStringArray(["Team earnings", "$" + Game.fmt(st.income)]),
		PackedStringArray(["Depot orders filled", str(game.contracts_done)]),
		PackedStringArray(["Vaults opened", str(st.vaults)]),
		PackedStringArray(["Relics found", "%d / %d" % [game.relics.size(), Game.RELICS.size()]]),
		PackedStringArray(["Rescues", str(st.rescues)]),
		PackedStringArray(["Tows", str(st.tows)]),
	]
	for i in rows.size():
		var ry := y + 138 + i * 22
		_text(Vector2(r.position.x + 40, ry), rows[i][0], 14, Color(0.68, 0.71, 0.74, a))
		_text(Vector2(r.position.x + w - 170, ry), rows[i][1], 14, Color(1, 1, 1, a))
	var p1 := game.rigs[0]
	var p2 := game.rigs[1]
	var lead := game.top_earner()
	var ey := y + 138 + rows.size() * 22 + 14
	for p: Rig in [p1, p2]:
		var px: float = r.position.x + (40.0 if p == p1 else w * 0.5 + 20.0)
		var c := p.body_color.lightened(0.2)
		c.a = a
		_text(
			Vector2(px, ey),
			"%s  $%s%s" % [p.label, Game.fmt(p.earned), "  top earner" if lead == p else ""],
			14,
			c
		)
	if game.end_t > 2.5:
		_center_text(
			r.end.y - 16,
			"[%s] keep digging" % rig.action_key,
			13,
			Color(1, 1, 1, 0.5 + 0.4 * sin(game.elapsed * 4.0))
		)


## Edge-of-screen arrows pointing at the partner and their pings.
func _draw_locators(sz: Vector2) -> void:
	var p := rig.partner()
	var downed := p.state == Rig.State.DOWNED
	var txt := (
		"%s %dm" % [p.label, int(rig.distance_to_rig(p) / World.TILE * World.METERS_PER_TILE)]
	)
	if downed:
		txt = "%s DOWN %ds" % [p.label, ceili(p.down_timer)]
	if rig.world != p.world:
		var view := game.mine_views[game.rigs.find(rig)]
		var pt := to_screen(view.marker_position(p))
		var col := Color("ff595e") if downed else p.body_color
		var caption := "%s · %s" % [p.label, World.SEAM_NAMES[p.world.seam]]
		if p.world.seam < rig.world.seam:
			_b.arc(pt, 12, 0, TAU, 16, col, 2)
		_text_c(Rect2(pt + Vector2(-55, -32), Vector2(110, 18)), caption, 13, col.lightened(.25))
	_edge_marker(sz, p.visual_position(), Color("ff595e") if downed else p.body_color, txt, downed)
	if game.pings.has(p.label):
		_edge_marker(sz, game.pings[p.label].pos, Color("c77dff"), "ping", true)
	if game.gate_open():
		_edge_marker(sz, game.gate_center() + Vector2(0, -60), Color("e0aaff"), "GATE", false)


func _edge_marker(sz: Vector2, world_pos: Vector2, col: Color, txt: String, blink: bool) -> void:
	var sp := to_screen(world_pos)
	# Leave the lift decision clear when the partner is far below the station.
	var bottom := 106 if rig.at_lift else 50
	var inset := Rect2(Vector2(40, 222), sz - Vector2(68, 222 + bottom))
	if Rect2(Vector2.ZERO, sz).grow(-8).has_point(sp):
		return
	var dir := (sp - sz * 0.5).normalized()
	var pt := Vector2(
		clampf(sp.x, inset.position.x, inset.end.x), clampf(sp.y, inset.position.y, inset.end.y)
	)
	var c := col
	if blink and fmod(game.elapsed, 0.5) < 0.25:
		c = col.lightened(0.5)
	var perp := dir.orthogonal()
	_b.convex(
		PackedVector2Array(
			[pt + dir * 14.0, pt - dir * 6.0 + perp * 9.0, pt - dir * 6.0 - perp * 9.0]
		),
		c
	)
	var tp := pt - dir * 22.0 + Vector2(-50, 5)
	_text_c(Rect2(tp, Vector2(100, 0)), txt, 12, c)


func _draw_menu(sz: Vector2) -> void:
	var items := game.menu_items(rig)
	var w := 360.0
	var h := 70.0 + items.size() * 25.0
	var r := Rect2(sz.x * 0.5 - w * 0.5, sz.y * 0.5 - h * 0.5 + 40, w, h)
	_panel(r, 0.9, rig.body_color)
	_text(r.position + Vector2(16, 28), "DEPOT  (%s)" % rig.label, 18, Color("ffd166"))
	_text(
		r.position + Vector2(w - 120, 28), "$" + Game.fmt(int(game.bank_shown)), 16, Color("ffd166")
	)
	for i in items.size():
		var it := items[i]
		var id := it.id
		var y := r.position.y + 56 + i * 25
		var cost := it.cost
		var lock := it.lock
		var service := id == "fuel" or id == "hull"
		var lift := id.begins_with("lift:")
		var afford := cost >= 0 and cost <= game.bank and lock == ""
		if i == rig.menu_index:
			_b.rect(Rect2(r.position.x + 8, y - 18, w - 16, 24), Color(1, 1, 1, 0.12))
			_text(Vector2(r.position.x + 14, y), ">", 15, rig.body_color)
		var col := Color.WHITE if afford or (service and cost > 0) else Color("8d99ae")
		if lift:
			col = Color("80ed99")
		_text(Vector2(r.position.x + 30, y), it.label, 15, col)
		var cost_s := (
			"--" if cost < 0 else ("full" if cost == 0 and service else "$" + Game.fmt(cost))
		)
		var cost_c := Color("ffd166") if afford else Color("8d99ae")
		if lift:
			cost_s = "free"
			cost_c = Color("80ed99")
		if lock != "":
			cost_s = "reach " + lock
			cost_c = Color("ff8fa3")
		_text(Vector2(r.position.x + w - 110, y), cost_s, 14, cost_c)
	var keys := (
		"W/S pick   F buy   A/D leave"
		if rig.prefix == "p1_"
		else "Up/Down pick   / buy   Left/Right leave"
	)
	_text(Vector2(r.position.x + 16, r.end.y - 8), keys, 12, Color("adb5bd"))


## A dark plate with clipped corners, a lit top edge and an optional border.
func _panel(r: Rect2, alpha := 0.76, border := Color(1, 1, 1, 0.1)) -> void:
	var k := minf(6.0, minf(r.size.x, r.size.y) / 3.0)
	var a := r.position
	var b := r.end
	var pts := PackedVector2Array(
		[
			Vector2(a.x + k, a.y),
			Vector2(b.x - k, a.y),
			Vector2(b.x, a.y + k),
			Vector2(b.x, b.y - k),
			Vector2(b.x - k, b.y),
			Vector2(a.x + k, b.y),
			Vector2(a.x, b.y - k),
			Vector2(a.x, a.y + k)
		]
	)
	_b.convex(pts, Color(0.04, 0.04, 0.07, alpha))
	_b.rect(
		Rect2(a.x + k, a.y + 1, r.size.x - 2.0 * k, minf(14.0, r.size.y * 0.3)),
		Color(1, 1, 1, 0.035 * alpha)
	)
	var edge := border
	edge.a *= minf(alpha * 1.6, 1.0)
	_b.polyline(pts, edge, 2.0 if border.a > 0.5 else 1.0, true)
	_b.line(
		Vector2(a.x + k, a.y + 0.5), Vector2(b.x - k, a.y + 0.5), Color(1, 1, 1, 0.22 * alpha), 1.0
	)


func _bar(r: Rect2, ratio: float, col: Color, label: String, blink: bool) -> void:
	_b.rect(r, Color(0, 0, 0, 0.6))
	var c := col
	if blink and fmod(game.elapsed, 0.6) < 0.3:
		c = col.lightened(0.4)
	var fill := Rect2(r.position, Vector2(r.size.x * clampf(ratio, 0.0, 1.0), r.size.y))
	_b.rect(fill, c)
	_b.rect(Rect2(fill.position, Vector2(fill.size.x, fill.size.y * 0.4)), c.lightened(0.25))
	_b.rect_outline(r, Color(1, 1, 1, 0.25), 1.0)
	if label != "":
		_text(r.position + Vector2(6, r.size.y - 3), label, 12, Color.WHITE)


func _text(pos: Vector2, s: String, fs: int, col: Color) -> void:
	_queue_text(pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _text_c(r: Rect2, s: String, fs: int, col: Color) -> void:
	_queue_text(r.position, s, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, col)


func _center_text(y: float, s: String, fs: int, col: Color) -> void:
	_queue_text(Vector2(0, y), s, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, col)


## Queues `s` with its drop shadow, to be drawn by the next _layer().
func _queue_text(
	pos: Vector2, s: String, align: HorizontalAlignment, width: float, fs: int, col: Color
) -> void:
	_text_pos.append_array([pos + Vector2(1, 1), pos])
	_text_str.append_array([s, s])
	_text_fmt.append_array([fs << 2 | align, fs << 2 | align])
	_text_width.append_array([width, width])
	_text_color.append_array([Color(0, 0, 0, 0.8 * col.a), col])


## Paints the shapes, then the text, queued since the last layer.
func _layer() -> void:
	_b.flush(get_canvas_item())
	for i in _text_pos.size():
		var f := _text_fmt[i]
		draw_string(
			font,
			_text_pos[i],
			_text_str[i],
			(f & 3) as HorizontalAlignment,
			_text_width[i],
			f >> 2,
			_text_color[i]
		)
	_text_pos.clear()
	_text_str.clear()
	_text_fmt.clear()
	_text_width.clear()
	_text_color.clear()
