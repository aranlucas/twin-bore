class_name Game
extends Control
## Root of the game: builds the split-screen view, the shared world, both
## rigs, and owns the team-wide systems: bank, Sync link and perks, depot shop,
## contracts, vaults and the core finale.

const GOAL := 50000
const CORE_BONUS := 25000
const START_BANK := 150
const FUEL_PRICE := 0.5
const REPAIR_PRICE := 1.0
const CHARGE_PRICE := 150
const MAX_CHARGES := 9
const SHIELD_PRICE := 2500
const SHIELD_DEPTH := 200 # rows
const LINK_RANGE := 6.0 * World.TILE
const ZOOM_DEFAULT := 1.75
const ZOOM_MIN := 1.0
const ZOOM_MAX := 2.5
const FUEL_SHARE_RATE := 4.0
const PAYDAY_BONUS := 0.2

## Sync level → perk. Each perk works only while the rigs are linked
## (except Recall, which is how you get back to your partner).
const PERK_FUEL_LINK := 1
const PERK_TANDEM := 2
const PERK_SLIPSTREAM := 3
const PERK_RECALL := 4
const PERK_PAYDAY := 5
const SYNC_XP := [0, 25, 70, 150, 260, 400]
const PERKS := [
	["", ""],
	["Fuel Link", "linked rigs share fuel"],
	["Tandem Drills", "+35% drill speed while linked"],
	["Slipstream", "thrusting costs 40% less fuel while linked"],
	["Recall", "hold assist to warp to your partner"],
	["Twin Payday", "+20% ore sales while linked"],
]

const BINDINGS := {
	"p1_left": [KEY_A], "p1_right": [KEY_D], "p1_up": [KEY_W], "p1_down": [KEY_S],
	"p1_action": [KEY_F, KEY_SPACE], "p1_assist": [KEY_G],
	"p2_left": [KEY_LEFT], "p2_right": [KEY_RIGHT], "p2_up": [KEY_UP], "p2_down": [KEY_DOWN],
	"p2_action": [KEY_SLASH, KEY_ENTER, KEY_KP_0], "p2_assist": [KEY_PERIOD, KEY_KP_1],
}

var bank := START_BANK
var won := false
var core_recovered := false
var elapsed := 0.0
var zoom := ZOOM_DEFAULT
var linked := false
var sync_xp := 0
var sync_level := 0
var deepest_row := 0
var contract := {}
var contracts_done := 0
## rig label → {pos, text, color, t}
var pings := {}

var world: World
var fx: Fx
var overlay: Overlay
var rigs: Array[Rig] = []
var cams: Array[Camera2D] = []
var huds: Array[Hud] = []

var _rng := RandomNumberGenerator.new()
var _shot_path := ""
var _frame := 0
var _shot_taken := false


func _ready() -> void:
	_setup_input()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			_shot_path = a.substr(7)
	if _shot_path != "":
		_rng.seed = 7

	var bg := ColorRect.new()
	bg.color = Color("0b0a0f")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var box := HBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 4)
	add_child(box)

	var vps: Array[SubViewport] = []
	for i in 2:
		var holder := SubViewportContainer.new()
		holder.stretch = true
		holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.add_child(holder)
		var vp := SubViewport.new()
		vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
		holder.add_child(vp)
		vps.append(vp)

	world = World.new()
	world.generate(randi() if _shot_path == "" else 7)
	vps[0].add_child(world)
	vps[1].world_2d = vps[0].world_2d # both screens look at the same world

	world.add_child(Depot.new())

	var setups := [
		{"prefix": "p1_", "label": "P1", "key": "F", "assist": "G", "color": Color("f28c28"), "col": 8},
		{"prefix": "p2_", "label": "P2", "key": "/", "assist": ".", "color": Color("2ec4b6"), "col": 10},
	]
	for i in 2:
		var s: Dictionary = setups[i]
		var r := Rig.new()
		r.prefix = s["prefix"]
		r.label = s["label"]
		r.action_key = s["key"]
		r.assist_key = s["assist"]
		r.body_color = s["color"]
		r.game = self
		r.world = world
		r.spawn_pos = Vector2(int(s["col"]) * World.TILE + 16, -40)
		r.position = r.spawn_pos
		r.tow_pos = Vector2((World.PAD_X0 + 1 + 2 * i) * World.TILE + 16, -40)
		world.add_child(r)
		rigs.append(r)

		var cam := Camera2D.new()
		cam.position_smoothing_enabled = true
		cam.position_smoothing_speed = 7.0
		cam.zoom = Vector2(zoom, zoom)
		cam.limit_left = -3 * World.TILE
		cam.limit_right = (World.W + 3) * World.TILE
		cam.limit_top = (World.SKY_LIMIT - 4) * World.TILE
		cam.limit_bottom = (World.H + 2) * World.TILE
		vps[i].add_child(cam)
		cam.position = r.position
		cam.reset_smoothing()
		cams.append(cam)

		var layer := CanvasLayer.new()
		vps[i].add_child(layer)
		var hud := Hud.new()
		hud.rig = r
		hud.game = self
		hud.cam = cam
		layer.add_child(hud)
		huds.append(hud)

	overlay = Overlay.new()
	overlay.game = self
	world.add_child(overlay)
	fx = Fx.new()
	world.add_child(fx)
	new_contract()


func _setup_input() -> void:
	for action in BINDINGS:
		if InputMap.has_action(action):
			InputMap.erase_action(action)
		InputMap.add_action(action)
		for key in BINDINGS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			get_tree().quit()
		elif event.physical_keycode == KEY_EQUAL or event.physical_keycode == KEY_KP_ADD:
			set_zoom(zoom + 0.25)
		elif event.physical_keycode == KEY_MINUS or event.physical_keycode == KEY_KP_SUBTRACT:
			set_zoom(zoom - 0.25)


func set_zoom(z: float) -> void:
	zoom = clampf(z, ZOOM_MIN, ZOOM_MAX)
	for cam in cams:
		cam.zoom = Vector2(zoom, zoom)


func partner(r: Rig) -> Rig:
	return rigs[1] if r == rigs[0] else rigs[0]


func say_all(text: String, secs := 3.0) -> void:
	for r in rigs:
		r.say(text, secs)


func perk_active(level: int, needs_link := true) -> bool:
	return sync_level >= level and (linked or not needs_link)


# --- per-frame team systems -------------------------------------------------------

func _process(dt: float) -> void:
	elapsed += dt
	for i in rigs.size():
		cams[i].position = rigs[i].position + Vector2(0, -24)
	for key in pings.keys():
		pings[key]["t"] -= dt
		if pings[key]["t"] <= 0.0:
			pings.erase(key)
	if bank >= GOAL and not won:
		won = true
		say_all("$%s banked! Now find the Ancient Core at the bottom." % fmt(GOAL), 5.0)
	if _shot_path != "":
		_shot_tick()


func _physics_process(dt: float) -> void:
	if rigs.size() < 2:
		return
	var a := rigs[0]
	var b := rigs[1]
	linked = a.state != Rig.State.DOWNED and b.state != Rig.State.DOWNED \
		and a.position.distance_to(b.position) <= LINK_RANGE

	if perk_active(PERK_FUEL_LINK):
		var ra := a.fuel / a.max_fuel()
		var rb := b.fuel / b.max_fuel()
		if absf(ra - rb) > 0.04:
			var from := a if ra > rb else b
			var to := b if ra > rb else a
			var amt := minf(FUEL_SHARE_RATE * dt, to.max_fuel() - to.fuel)
			from.fuel -= amt
			to.fuel += amt

	for r in rigs:
		var row := world.cell_of(r.position).y
		if r.state != Rig.State.DOWNED and row > deepest_row:
			_on_depth(row)

	_check_vaults()


func _on_depth(row: int) -> void:
	var old := deepest_row
	deepest_row = row
	for lv in range(1, Rig.TIER_DEPTH.size()):
		var need: int = Rig.TIER_DEPTH[lv]
		if need > 0 and old < need and row >= need:
			say_all("Depth record %d m! Mk%d parts unlocked at the depot." % [need * World.METERS_PER_TILE, lv + 1], 3.5)
	if old < SHIELD_DEPTH and row >= SHIELD_DEPTH:
		say_all("Depth record %d m! Heat shields now sold at the depot." % [SHIELD_DEPTH * World.METERS_PER_TILE], 3.5)


func _check_vaults() -> void:
	for v in world.vaults:
		if v["open"]:
			continue
		var center := world.vault_center(v)
		if not v["seen"]:
			for r in rigs:
				if r.position.distance_to(center) < 9.0 * World.TILE:
					v["seen"] = true
					say_all("Sealed vault found at %d m! Both rigs must stand on its glowing switches." % [int(v["y0"]) * World.METERS_PER_TILE], 4.0)
					break
		var on := 0
		for sw in v["switches"]:
			if switch_occupant(sw) != null:
				on += 1
		if on == 2:
			_open_vault(v)


func switch_occupant(sw: Vector2i) -> Rig:
	for r in rigs:
		if r.state != Rig.State.DOWNED and r.on_floor and world.cell_of(r.position) == sw + Vector2i.UP:
			return r
	return null


func _open_vault(v: Dictionary) -> void:
	v["open"] = true
	for c in world.vault_walls(v):
		world.set_tile(c, World.AIR)
		fx.burst(world.cell_center(c), Color("72efdd"), 6, 160.0)
	add_xp(40)
	if v["core"]:
		say_all("The CORE VAULT is open! Haul the Ancient Core to the depot - together.", 5.0)
	else:
		say_all("Vault opened! Treasure inside.  +40 sync", 3.5)


# --- sync / link -------------------------------------------------------------------

func add_xp(amount: int) -> void:
	sync_xp += amount
	while sync_level < SYNC_XP.size() - 1 and sync_xp >= int(SYNC_XP[sync_level + 1]):
		sync_level += 1
		var perk: Array = PERKS[sync_level]
		say_all("SYNC LEVEL %d - %s: %s" % [sync_level, perk[0], perk[1]], 4.5)
		for r in rigs:
			fx.burst(r.position, Color("c77dff"), 30, 200.0)


func rescue(helper: Rig, downed: Rig) -> void:
	var give := helper.fuel * 0.3
	helper.fuel -= give
	downed.revive(maxf(give, 10.0))
	helper.say("You revived %s! (gave %d fuel)  +25 sync" % [downed.label, int(give)], 3.0)
	downed.say("%s got you back up!" % helper.label, 3.0)
	fx.burst(downed.position, Color("80ed99"), 30, 180.0)
	add_xp(25)


func ping(r: Rig) -> void:
	var text := "Over here!"
	if r.state == Rig.State.DOWNED:
		text = "Help!"
	else:
		var c := world.cell_of(r.position)
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				if world.is_ore(world.get_tile(c + Vector2i(dx, dy))):
					text = "Ore here!"
		for v in world.vaults:
			if not v["open"]:
				for sw in v["switches"]:
					if (sw + Vector2i.UP) == c:
						text = "On a switch - come help!"
	pings[r.label] = {"pos": r.position, "text": text, "color": r.body_color, "t": 8.0}
	partner(r).say("%s: %s" % [r.label, text], 2.5)


# --- economy -------------------------------------------------------------------

func new_contract() -> void:
	var options: Array[int] = []
	for band in World.ORE_BANDS:
		if int(band[1]) <= deepest_row + 15:
			options.append(int(band[0]))
	var pick: int = options[maxi(0, options.size() - 1 - _rng.randi_range(0, 1))]
	var tier := pick - World.RUSTITE
	var need := maxi(2, 6 - tier)
	var reward := int(need * int(World.VALUE[pick]) * 0.8) + 150 * (tier + 1)
	contract = {"ore": pick, "need": need, "have": 0, "reward": reward}


func sell_cargo(r: Rig) -> void:
	var total := 0
	for t in r.cargo:
		total += int(World.VALUE[t])
		if t == int(contract["ore"]):
			contract["have"] = mini(int(contract["have"]) + 1, int(contract["need"]))
	var n := r.cargo.size()
	r.cargo.clear()
	var bonus := 0
	if perk_active(PERK_PAYDAY):
		bonus = int(total * PAYDAY_BONUS)
	total += bonus
	if n > 0:
		bank += total
		r.earned += total
		fx.text(r.position + Vector2(0, -34), "+$" + fmt(total), Color("ffd166"))
		r.say("Sold %d ore for $%s%s" % [n, fmt(total), " (Twin Payday!)" if bonus > 0 else ""])
	if int(contract["have"]) >= int(contract["need"]):
		var reward: int = contract["reward"]
		bank += reward
		r.earned += reward
		contracts_done += 1
		add_xp(15)
		say_all("Order filled! +$%s  +15 sync" % fmt(reward), 3.0)
		new_contract()
	if r.carrying_core:
		r.carrying_core = false
		core_recovered = true
		bank += CORE_BONUS
		add_xp(100)
		say_all("THE ANCIENT CORE IS HOME! You win!  +$%s" % fmt(CORE_BONUS), 8.0)
		for rr in rigs:
			fx.burst(rr.position, Color("ff9e00"), 60, 300.0)


func core_taken(r: Rig) -> void:
	say_all("%s has the Ancient Core! It's too heavy to lift alone - stay linked." % r.label, 5.0)


func core_lost(_r: Rig) -> void:
	world.set_tile(world.core_home, World.CORE)
	say_all("The Ancient Core slipped back down into its vault...", 4.0)


func menu_items(r: Rig) -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	items.append({"label": "Refuel  %d/%d" % [int(r.fuel), int(r.max_fuel())],
		"cost": ceili((r.max_fuel() - r.fuel) * FUEL_PRICE), "lock": ""})
	items.append({"label": "Repair hull  %d/%d" % [int(r.hull), int(r.max_hull())],
		"cost": ceili((r.max_hull() - r.hull) * REPAIR_PRICE), "lock": ""})
	for key in Rig.UPGRADE_ORDER:
		var lv: int = r.levels[key]
		var name: String = Rig.UPGRADE_LABEL[key]
		if lv >= Rig.MAX_LEVEL:
			items.append({"label": "%s  Mk%d (max)" % [name, lv + 1], "cost": -1, "lock": ""})
		else:
			var need: int = Rig.TIER_DEPTH[lv + 1]
			var lock := "" if deepest_row >= need else "%d m" % (need * World.METERS_PER_TILE)
			items.append({"label": "%s  Mk%d > Mk%d" % [name, lv + 1, lv + 2],
				"cost": int(Rig.TIER_COST[lv + 1]), "lock": lock})
	if r.heat_shield:
		items.append({"label": "Heat shield (fitted)", "cost": -1, "lock": ""})
	else:
		items.append({"label": "Heat shield", "cost": SHIELD_PRICE,
			"lock": "" if deepest_row >= SHIELD_DEPTH else "%d m" % (SHIELD_DEPTH * World.METERS_PER_TILE)})
	items.append({"label": "Blast charge  (have %d)" % r.charges, "cost": CHARGE_PRICE, "lock": ""})
	return items


func buy(r: Rig, idx: int) -> void:
	var items := menu_items(r)
	if idx < 0 or idx >= items.size():
		return
	var cost: int = items[idx]["cost"]
	var lock: String = items[idx]["lock"]
	var n_up := Rig.UPGRADE_ORDER.size()
	if lock != "":
		r.say("Reach %s to unlock this." % lock)
		return
	if idx == 0 or idx == 1:
		if cost <= 0:
			r.say("Already full.")
			return
		var spend := mini(cost, bank)
		if spend <= 0:
			r.say("The team bank is empty!")
			return
		bank -= spend
		if idx == 0:
			r.fuel = minf(r.max_fuel(), r.fuel + spend / FUEL_PRICE)
			r.say("Refueled  -$%d" % spend)
		else:
			r.hull = minf(r.max_hull(), r.hull + spend / REPAIR_PRICE)
			r.say("Repaired  -$%d" % spend)
		return
	if cost < 0:
		r.say("Already have the best.")
		return
	if bank < cost:
		r.say("Need $%s in the team bank." % fmt(cost))
		return
	if idx < 2 + n_up:
		var key: String = Rig.UPGRADE_ORDER[idx - 2]
		bank -= cost
		var old_fuel := r.max_fuel()
		var old_hull := r.max_hull()
		r.levels[key] += 1
		r.fuel += r.max_fuel() - old_fuel
		r.hull += r.max_hull() - old_hull
		r.say("%s upgraded to Mk%d!" % [Rig.UPGRADE_LABEL[key], int(r.levels[key]) + 1])
	elif idx == 2 + n_up:
		bank -= cost
		r.heat_shield = true
		r.say("Heat shield fitted. Basalt can't cook you now.")
	else:
		if r.charges >= MAX_CHARGES:
			r.say("Can't carry more charges.")
			return
		bank -= cost
		r.charges += 1
		r.say("Blast charge bought.")


func explode(center: Vector2i, owner: Rig) -> void:
	var origin := world.cell_center(center)
	fx.burst(origin, Color("ffb703"), 40, 260.0)
	fx.burst(origin, Color("fb5607"), 20, 160.0)
	var gas: Array[Vector2i] = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var c := center + Vector2i(dx, dy)
			var t := world.get_tile(c)
			if not world.is_blastable(t):
				continue
			if t == World.GAS:
				gas.append(c)
				continue
			if world.is_ore(t) and owner.cargo.size() < owner.cargo_cap():
				owner.cargo.append(t)
			world.set_tile(c, World.AIR)
			fx.burst(world.cell_center(c), World.BASE_COLOR[t], 6, 180.0)
	for r in rigs:
		if r != owner and r.position.distance_to(origin) < 56.0:
			r.damage(20.0, "Caught in %s's blast!" % owner.label)
	for c in gas:
		if world.get_tile(c) == World.GAS:
			gas_blast(c)


## Ignites a gas pocket: every connected gas cell bursts, flattening the
## 3x3 around it (ore included) and hurting nearby rigs.
func gas_blast(start: Vector2i) -> void:
	var queue: Array[Vector2i] = [start]
	var seen := {start: true}
	var centers: Array[Vector2] = []
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		centers.append(world.cell_center(c))
		fx.burst(world.cell_center(c), Color("b5e48c"), 18, 240.0)
		fx.burst(world.cell_center(c), Color("ffb703"), 10, 160.0)
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var n := c + Vector2i(dx, dy)
				var t := world.get_tile(n)
				if t == World.GAS and not seen.has(n):
					seen[n] = true
					queue.append(n)
				if world.is_blastable(t):
					world.set_tile(n, World.AIR)
	for r in rigs:
		for p in centers:
			if r.position.distance_to(p) < 60.0:
				r.damage(22.0, "Gas explosion!")
				break


static func fmt(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


# --- screenshot mode (godot --path . -- --shot=out.png) -------------------------

func _shot_tick() -> void:
	_frame += 1
	var p1 := rigs[0]
	var p2 := rigs[1]
	if _frame == 2:
		sync_xp = 80
		sync_level = 2
		deepest_row = 60
		var pocket := Vector2i(20, 70)
		for dx in range(-3, 4):
			world.set_tile(pocket + Vector2i(dx, 0), World.AIR)
		world.set_tile(pocket + Vector2i(1, 1), World.GLIMMER)
		world.set_tile(pocket + Vector2i(2, 1), World.SUNSTONE)
		p1.position = world.cell_center(pocket + Vector2i(-2, 0))
		p2.position = world.cell_center(pocket + Vector2i(2, 0))
		p1.cargo.assign([World.RUSTITE, World.BLUECAP, World.BLUECAP])
		for i in 2:
			cams[i].position = rigs[i].position
			cams[i].reset_smoothing()
	if _frame == 40:
		p1.go_down("Out of fuel!")
		p1.fuel = 0.0
	if _frame == 60:
		Input.action_press("p2_assist")
	if _frame == 62:
		Input.action_release("p2_assist")
	if _frame == 70:
		p2.position = p1.position + Vector2(40, 0) # near, rescue ring filling
	if _frame >= 100 and not _shot_taken:
		_shot_taken = true
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_shot_path)
		get_tree().quit()
