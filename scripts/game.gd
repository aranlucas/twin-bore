# gdlint: disable=max-public-methods, max-file-lines
# Game is the hub the rigs, HUDs and tests talk to, so it keeps a wide API.
class_name Game
extends Control
## Root of the game: builds the split-screen view, the shared world, both
## rigs, and owns the team-wide systems: bank, Sync link and perks, depot shop,
## contracts, vaults, relics, lifts, the Core's awakening, the Gate down to the
## Hollow, and the Warden finale.

const GOAL := 50000
const CORE_BONUS := 25000
const START_BANK := 150
const FUEL_PRICE := 0.5
const REPAIR_PRICE := 1.0
const CHARGE_PRICE := 150
const MAX_CHARGES := 9
const SHIELD_PRICE := 2500
const SHIELD_DEPTH := 200  # rows
const LINK_RANGE := 6.0 * World.TILE
const ZOOM_DEFAULT := 1.75
const ZOOM_MIN := 1.0
const ZOOM_MAX := 2.5
const FUEL_SHARE_RATE := 4.0
const PAYDAY_BONUS := 0.2
const ANCHOR_STEP_M := 100  # ore sells for more per this much depth the partner is holding at
const ANCHOR_PER_STEP := 0.1
const ANCHOR_MAX := 1.0
const WARDEN_BOUNTY := 50000
const BOULDER_DELAY := 0.55  # seconds an undermined boulder wobbles before it drops
const BOULDER_DAMAGE := 25.0
const CRUMBLE_DELAY := 0.45
const MAGMA_SPEED := 62.0  # px/s the awakened magma climbs at first
const MAGMA_ACCEL := 0.35
const MAGMA_MAX := 105.0
const MAGMA_TOP_ROW := 8  # it never floods the surface
const MAGMA_HEAD_START := 16.0  # rows below the bottom of the level where it starts
const MAGMA_DAMAGE := 50.0  # hull per second while submerged
const GATE_HOLD := 1.6  # seconds both rigs must stand on the Gate pads
const AUTOSAVE_EVERY := 30.0  # seconds

## Team-wide boons found inside vaults: id → [name, effect, colour].
const RELICS: Dictionary[String, Array] = {
	"lens": ["Prospector's Lens", "ore glints through the dark", Color("4cc9f0")],
	"lucky": ["Lucky Vein", "one ore in four comes up double", Color("80ed99")],
	"gyro": ["Gyro Dampers", "hard landings no longer hurt", Color("ffd166")],
	"coil": ["Overdrive Coil", "+30% drill power", Color("b388ff")],
}

## Sync level → perk. Each perk works only while the rigs are linked
## (except Recall, which is how you get back to your partner).
const PERK_FUEL_LINK := 1
const PERK_BURST := 2
const PERK_TANDEM := 3
const PERK_SLIPSTREAM := 4
const PERK_RECALL := 5
const PERK_PAYDAY := 6
const PERK_TETHER := 7
const PERK_GUARDIAN := 8
const SYNC_XP: Array[int] = [0, 25, 60, 120, 220, 360, 560, 820, 1150]
const PERKS: Array[Array] = [
	["", ""],
	["Fuel Link", "linked rigs share fuel"],
	["Sync Burst", "fill the charge together, then both hold assist for 8s of overdrive"],
	["Tandem Drills", "+35% drill speed while linked"],
	["Slipstream", "thrusting costs 40% less fuel while linked"],
	["Recall", "hold assist to warp to your partner"],
	["Twin Payday", "+20% ore sales while linked"],
	["Long Tether", "the link reaches half again as far"],
	["Guardian Link", "a linked rig about to go down is saved, once every 90s"],
]
const CHARGE_MAX := 100.0
const CHARGE_PER_TILE := 0.8  # Sync charge per tile drilled while linked (ore: CHARGE_PER_ORE)
const CHARGE_PER_ORE := 2.5
const CHARGE_IDLE := 0.25  # per second, just for staying linked
const CHARGE_DECAY := 1.5  # per second while apart
const BURST_TIME := 8.0
const BURST_HOLD := 0.4  # seconds both players hold assist to fire it
const TANDEM_WINDOW := 1.5  # drill within this long of your partner for a tandem bonus
const GUARDIAN_COOLDOWN := 90.0
const TETHER_BONUS := 1.5

const BINDINGS: Dictionary[String, Array] = {
	"p1_left": [KEY_A],
	"p1_right": [KEY_D],
	"p1_up": [KEY_W],
	"p1_down": [KEY_S],
	"p1_action": [KEY_F, KEY_SPACE],
	"p1_assist": [KEY_G],
	"p2_left": [KEY_LEFT],
	"p2_right": [KEY_RIGHT],
	"p2_up": [KEY_UP],
	"p2_down": [KEY_DOWN],
	"p2_action": [KEY_SLASH, KEY_ENTER, KEY_KP_0],
	"p2_assist": [KEY_PERIOD, KEY_KP_1],
	"new_run": [KEY_N],
}

var bank := START_BANK
var won := false
var core_recovered := false
var level := 0
var seed_val := 0
## Set before the game enters the tree (or pass `-- --seed=N`) to replay a world.
var fixed_seed := -1
## Where the run is saved. Set to "" before the game enters the tree to turn
## saving and loading off (tests, the benchmark and screenshot runs).
var save_path := SaveGame.PATH
## True while the launch prompt asks whether to continue the saved run.
var awaiting_choice := false
## The saved run the prompt offers, in one line.
var continue_summary := ""
var relics: Array[String] = []
## Lift stops on this level, shallowest first.
var lifts: Array[Lift] = []
var boulders: Array[Boulder] = []
## cell → seconds until that crumbling rock gives way
var crumbling: Dictionary[Vector2i, float] = {}
var magma_active := false
var magma_y := 1.0e9
var magma_speed := MAGMA_SPEED
var gate_charge := 0.0
## 0 = idle. Runs 0→2 during a level change; the level swaps at 1.
var transition := 0.0
var card_title := ""
var card_sub := ""
var card_t := 0.0
var warden: Warden
var warden_beaten := false
var show_end := false
var end_t := 0.0
var stats := Stats.new()
var shake_amt: Array[float] = [0.0, 0.0]
var elapsed := 0.0
var zoom := ZOOM_DEFAULT
var linked := false
var sync_xp := 0
var sync_level := 0
var sync_charge := 0.0
var burst_t := 0.0
var guardian_cd := 0.0
var tandem_streak := 0
var anchor_hint_shown := false
## rig label → game time of its last finished tile
var last_dig: Dictionary[String, float] = {}
var deepest_row := 0
var contract: Contract
var contracts_done := 0
## rig label → that rig's latest ping
var pings: Dictionary[String, Ping] = {}

var world: World
var fx: Fx
var overlay: Overlay
var gate: Gate
var rigs: Array[Rig] = []
var cams: Array[Camera2D] = []
var huds: Array[Hud] = []

var _magma_prev_y := 1.0e9  # magma_y at the start of the physics tick
var _rng := RandomNumberGenerator.new()
var _shot_path := ""
var _frame := 0
var _shot_taken := false
var _shot_scene := "dig"
## Upgrade level of every part, per rig, in the "upgrades" scenes.
var _shot_tiers: Array[int] = [0, 5]
var _swapped := false
var _pending_save: Dictionary = {}
var _autosave_t := 0.0


## A lift stop: rides between the depot and an opened vault.
class Lift:
	var cell: Vector2i  ## the pad tile
	var name: String

	func _init(p_cell: Vector2i, p_name: String) -> void:
		cell = p_cell
		name = p_name


## An undermined boulder: it wobbles on its perch, then drops.
class Boulder:
	var cell: Vector2i
	var pos: Vector2
	var prev_pos: Vector2  ## pos at the start of the physics tick, for drawing
	var t: float  ## wobble time left
	var vy := 0.0
	var falling := false
	var hit: Array[Rig] = []  ## rigs it already crushed on the way down

	func _init(p_cell: Vector2i, p_pos: Vector2, delay: float) -> void:
		cell = p_cell
		pos = p_pos
		prev_pos = p_pos
		t = delay


## A marker one player drops for the other.
class Ping:
	var pos: Vector2
	var text: String
	var color: Color
	var t := 8.0  ## seconds left

	func _init(p_pos: Vector2, p_text: String, p_color: Color) -> void:
		pos = p_pos
		text = p_text
		color = p_color


## The depot's standing order: deliver `need` of `ore` for a bonus.
class Contract:
	var ore: int
	var need: int
	var have := 0
	var reward: int

	func _init(p_ore: int, p_need: int, p_reward: int) -> void:
		ore = p_ore
		need = p_need
		reward = p_reward


## One line of the depot shop.
class MenuItem:
	var id: String
	var label: String
	var cost: int  ## -1: not for sale
	var lock: String  ## the depth that unlocks it, or "" when on sale

	func _init(p_id: String, p_label: String, p_cost: int, p_lock := "") -> void:
		id = p_id
		label = p_label
		cost = p_cost
		lock = p_lock


## Totals for the end screen.
class Stats:
	var income := 0
	var rescues := 0
	var tows := 0
	var vaults := 0
	var time := 0.0


func _ready() -> void:
	_setup_input()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			_shot_path = a.substr(7)
		elif a.begins_with("--scene="):
			_shot_scene = a.substr(8)
		elif a.begins_with("--tiers="):
			var parts := a.substr(8).split(",")
			_shot_tiers = [parts[0].to_int(), parts[parts.size() - 1].to_int()]
		elif a.begins_with("--seed=") and fixed_seed < 0:
			fixed_seed = a.substr(7).to_int()
	if _shot_path != "":
		_rng.seed = 7
		fixed_seed = 7
		save_path = ""
	seed_val = fixed_seed if fixed_seed >= 0 else randi()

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
	world.generate(seed_val, 0)
	world.tile_cleared.connect(_on_tile_cleared)
	vps[0].add_child(world)
	vps[1].world_2d = vps[0].world_2d  # both screens look at the same world

	world.add_child(Depot.new())
	gate = Gate.new()
	gate.game = self
	world.add_child(gate)

	var setups: Array[Dictionary] = [
		{
			"prefix": "p1_",
			"label": "P1",
			"key": "F",
			"assist": "G",
			"color": Color("f28c28"),
			"col": 8
		},
		{
			"prefix": "p2_",
			"label": "P2",
			"key": "/",
			"assist": ".",
			"color": Color("2ec4b6"),
			"col": 10
		},
	]
	for i in 2:
		var s := setups[i]
		var r := Rig.new()
		r.prefix = s["prefix"]
		r.label = s["label"]
		r.action_key = s["key"]
		r.assist_key = s["assist"]
		r.body_color = s["color"]
		r.game = self
		r.world = world
		var col: int = s["col"]
		r.spawn_pos = Vector2(col * World.TILE + 16, -40)
		r.teleport(r.spawn_pos)
		r.tow_pos = Vector2((World.PAD_X0 + 1 + 2 * i) * World.TILE + 16, -40)
		world.add_child(r)
		rigs.append(r)

		var cam := Camera2D.new()
		# Moved every frame from _process to follow the rig as drawn, so the
		# engine mustn't interpolate it a second time.
		cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		cam.position_smoothing_enabled = true
		cam.position_smoothing_speed = 7.0
		cam.zoom = Vector2(zoom, zoom)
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
	_apply_cam_limits()
	new_contract()
	show_card("THE CRUST", "Dig down. Bring home the Ancient Core.", 5.0)
	offer_continue()


func _setup_input() -> void:
	for action: String in BINDINGS:
		if InputMap.has_action(action):
			InputMap.erase_action(action)
		InputMap.add_action(action)
		for key: Key in BINDINGS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_ESCAPE:
			save_now()
			get_tree().quit()
		KEY_EQUAL, KEY_KP_ADD:
			set_zoom(zoom + 0.25)
		KEY_MINUS, KEY_KP_SUBTRACT:
			set_zoom(zoom - 0.25)


func _notification(what: int) -> void:
	# Closing the window, or a browser tab losing focus (closing a tab gives
	# no warning, so this is the web build's last chance).
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		save_now()


# --- saving -------------------------------------------------------------------------


## Saves the run, unless there's nothing worth saving right now: during a level
## change, while the Continue prompt is up, or once the Warden is beaten.
func save_now() -> bool:
	if (
		save_path == ""
		or world == null
		or rigs.size() < 2
		or awaiting_choice
		or transition > 0.0
		or warden_beaten
	):
		return false
	_autosave_t = 0.0
	return SaveGame.write(save_path, SaveGame.snapshot(self))


## Holds the game behind the Continue / New run prompt if a run is saved.
func offer_continue() -> bool:
	var data := SaveGame.read(save_path)
	if data.is_empty():
		return false
	_pending_save = data
	continue_summary = SaveGame.summary(data)
	awaiting_choice = true
	return true


func _process_choice() -> void:
	if Input.is_action_just_pressed("p1_action") or Input.is_action_just_pressed("p2_action"):
		awaiting_choice = false
		SaveGame.restore(self, _pending_save)
		_pending_save = {}
	elif Input.is_action_just_pressed("new_run"):
		# A fresh run is already waiting behind the prompt.
		awaiting_choice = false
		_pending_save = {}
		SaveGame.erase(save_path)


func set_zoom(z: float) -> void:
	zoom = clampf(z, ZOOM_MIN, ZOOM_MAX)
	for cam in cams:
		cam.zoom = Vector2(zoom, zoom)


func partner(r: Rig) -> Rig:
	return rigs[1] if r == rigs[0] else rigs[0]


func say_all(text: String, secs := 3.0) -> void:
	for r in rigs:
		r.say(text, secs)


func perk_active(perk: int, needs_link := true) -> bool:
	return sync_level >= perk and (linked or not needs_link)


func has_relic(id: String) -> bool:
	return relics.has(id)


## Rigs hold still during a level change, while the end screen is up and
## while the Continue prompt waits for an answer.
func frozen() -> bool:
	return transition > 0.0 or show_end or awaiting_choice


func show_card(title: String, sub: String, secs := 4.0) -> void:
	card_title = title
	card_sub = sub
	card_t = secs


## Screen shake for whichever players are near `pos`.
func shake(pos: Vector2, power: float) -> void:
	for i in rigs.size():
		var d := rigs[i].position.distance_to(pos)
		if d < 640.0:
			shake_amt[i] = maxf(shake_amt[i], power * (1.0 - d / 640.0))


## Black-out amount for the level change, 0..1..0.
func fade() -> float:
	return clampf(1.0 - absf(transition - 1.0), 0.0, 1.0) if transition > 0.0 else 0.0


func depth_m(p: Vector2) -> int:
	return int((world.row_offset + maxf(0.0, p.y / World.TILE)) * World.METERS_PER_TILE)


func _apply_cam_limits() -> void:
	for cam in cams:
		cam.limit_left = -3 * World.TILE
		cam.limit_right = (World.W + 3) * World.TILE
		cam.limit_top = (world.sky_limit - 4) * World.TILE
		cam.limit_bottom = (world.h + 2) * World.TILE


# --- per-frame team systems -------------------------------------------------------


func _process(dt: float) -> void:
	if awaiting_choice:
		return
	elapsed += dt
	_autosave_t += dt
	if _autosave_t >= AUTOSAVE_EVERY:
		save_now()
	card_t = maxf(card_t - dt, 0.0)
	for i in rigs.size():
		cams[i].position = rigs[i].visual_position() + Vector2(0, -24)
		cams[i].offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake_amt[i]
		shake_amt[i] = move_toward(shake_amt[i], 0.0, dt * 28.0)
	if transition > 0.0:
		transition += dt / 1.3
		if transition >= 1.0 and not _swapped:
			_swapped = true
			_load_level(level + 1)
		if transition >= 2.0:
			transition = 0.0
	if show_end:
		end_t += dt
		if (
			end_t > 2.5
			and (
				Input.is_action_just_pressed("p1_action")
				or Input.is_action_just_pressed("p2_action")
			)
		):
			show_end = false
	for key: String in pings.keys():
		var pg := pings[key]
		pg.t -= dt
		if pg.t <= 0.0:
			pings.erase(key)
	if bank >= GOAL and not won:
		won = true
		if level == 0 and not core_recovered:
			say_all("$%s banked! Now find the Ancient Core at the bottom." % fmt(GOAL), 5.0)
		else:
			say_all("$%s banked!" % fmt(GOAL), 4.0)
	if _shot_path != "":
		await _shot_tick()


func _physics_process(dt: float) -> void:
	if rigs.size() < 2:
		return
	if awaiting_choice:
		_process_choice()  # on the physics tick, like the rigs read their keys
		return
	var a := rigs[0]
	var b := rigs[1]
	linked = (
		a.state != Rig.State.DOWNED
		and b.state != Rig.State.DOWNED
		and a.position.distance_to(b.position) <= link_range()
	)
	guardian_cd = maxf(guardian_cd - dt, 0.0)
	if burst_t > 0.0:
		burst_t -= dt
		if burst_t <= 0.0:
			say_all("Sync Burst spent. Work together to charge the next one.", 2.5)
	elif linked:
		add_charge(CHARGE_IDLE * dt)
	else:
		sync_charge = maxf(sync_charge - CHARGE_DECAY * dt, 0.0)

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
		var row := world.row_offset + world.cell_of(r.position).y
		if r.state != Rig.State.DOWNED and row > deepest_row:
			_on_depth(row)

	_check_vaults()
	_update_boulders(dt)
	_update_crumbling(dt)
	_update_magma(dt)
	_update_gate(dt)


func _on_depth(row: int) -> void:
	var old := deepest_row
	deepest_row = row
	for lv in range(1, Rig.TIER_DEPTH.size()):
		var need: int = Rig.TIER_DEPTH[lv]
		if need > 0 and old < need and row >= need:
			say_all(
				(
					"Depth record %d m! Mk%d parts unlocked at the depot."
					% [need * World.METERS_PER_TILE, lv + 1]
				),
				3.5
			)
	if level == 0 and old < SHIELD_DEPTH and row >= SHIELD_DEPTH:
		say_all(
			(
				"Depth record %d m! Heat shields now sold at the depot."
				% [SHIELD_DEPTH * World.METERS_PER_TILE]
			),
			3.5
		)


func _check_vaults() -> void:
	for v in world.vaults:
		if v.open:
			continue
		if not v.seen:
			for r in rigs:
				if r.position.distance_to(v.center) < 9.0 * World.TILE:
					v.seen = true
					say_all(
						(
							"Sealed vault found at %d m! Both rigs must stand on its glowing switches."
							% [v.y0 * World.METERS_PER_TILE]
						),
						4.0
					)
					break
		var on := 0
		for sw in v.switches:
			if switch_occupant(sw) != null:
				on += 1
		if on == 2:
			_open_vault(v)


func switch_occupant(sw: Vector2i) -> Rig:
	for r in rigs:
		if (
			r.state != Rig.State.DOWNED
			and r.on_floor
			and world.cell_of(r.position) == sw + Vector2i.UP
		):
			return r
	return null


func _open_vault(v: World.Vault) -> void:
	v.open = true
	for c in world.vault_walls(v):
		world.set_tile(c, World.AIR)
		fx.burst(world.cell_center(c), Color("72efdd"), 6, 160.0)
	world.set_tile(v.lift, World.LIFT)
	world.set_tile(v.lift + Vector2i.UP, World.AIR)
	add_lift(v)
	fx.ring(v.center, Color("72efdd"), 150.0)
	shake(v.center, 6.0)
	stats.vaults += 1
	add_xp(40)
	if v.core:
		say_all("The CORE VAULT is open! Haul the Ancient Core to the depot - together.", 5.0)
	elif v.arena:
		say_all("The gate grinds open. Something below is waiting.  Lift station online.", 5.0)
	else:
		say_all("Vault opened! Treasure, a relic, and a lift station to the depot.  +40 sync", 4.5)


func add_lift(v: World.Vault) -> void:
	lifts.append(Lift.new(v.lift, "%d m" % [(world.row_offset + v.lift.y) * World.METERS_PER_TILE]))
	lifts.sort_custom(func(a: Lift, b: Lift) -> bool: return a.cell.y < b.cell.y)


# --- sync / link -------------------------------------------------------------------


func link_range() -> float:
	return LINK_RANGE * (TETHER_BONUS if sync_level >= PERK_TETHER else 1.0)


func bursting() -> bool:
	return burst_t > 0.0


func burst_ready() -> bool:
	return sync_level >= PERK_BURST and linked and sync_charge >= CHARGE_MAX and burst_t <= 0.0


func add_charge(amount: float) -> void:
	if sync_level < PERK_BURST or burst_t > 0.0:
		return
	var was_full := sync_charge >= CHARGE_MAX
	sync_charge = minf(sync_charge + amount, CHARGE_MAX)
	if sync_charge >= CHARGE_MAX and not was_full:
		say_all("SYNC BURST READY - both hold your assist key!", 3.5)
		for r in rigs:
			fx.ring(r.position, Color("ffd166"), 60.0)


## Both players held assist together with a full charge: 8 seconds where both
## drills run at double speed, nothing burns fuel and hits land at half strength.
func sync_burst() -> void:
	burst_t = BURST_TIME
	sync_charge = 0.0
	for r in rigs:
		r.assist_armed = false
		fx.ring(r.position, Color("ffd166"), 140.0)
		fx.burst(r.position, Color("ffd166"), 30, 260.0)
	shake((rigs[0].position + rigs[1].position) * 0.5, 8.0)
	say_all("SYNC BURST! Double drill speed, free fuel, half damage.", 3.0)
	add_xp(10)


## Every finished tile reports here. Linked digging earns Sync XP and charge,
## doubled when the partner also finished a tile moments ago.
func note_dig(r: Rig, ore: bool) -> void:
	var partner_dug: float = last_dig.get(partner(r).label, -99.0)
	var tandem := linked and elapsed - partner_dug <= TANDEM_WINDOW
	last_dig[r.label] = elapsed
	if not linked:
		tandem_streak = 0
		return
	var mult := 2 if tandem else 1
	add_xp((3 if ore else 1) * mult)
	add_charge((CHARGE_PER_ORE if ore else CHARGE_PER_TILE) * mult)
	if not tandem:
		tandem_streak = 0
		return
	tandem_streak += 1
	if tandem_streak == 2 or tandem_streak % 6 == 0:
		fx.text(r.position + Vector2(0, -44), "TANDEM x%d" % tandem_streak, Color("e0aaff"))


## Guardian Link: the partner's hull takes the hit that would have downed `r`.
func guardian_save(r: Rig) -> bool:
	var p := partner(r)
	if not perk_active(PERK_GUARDIAN) or guardian_cd > 0.0 or p.state == Rig.State.DOWNED:
		return false
	guardian_cd = GUARDIAN_COOLDOWN
	r.hull = r.max_hull() * 0.3
	p.hull = maxf(1.0, p.hull - p.max_hull() * 0.15)
	fx.ring(r.position, Color("80ed99"), 90.0)
	fx.burst(r.position, Color("80ed99"), 24, 220.0)
	r.say("Guardian Link! %s took the hit for you." % p.label, 3.0)
	p.say("Guardian Link: you shielded %s." % r.label, 3.0)
	return true


func add_xp(amount: int) -> void:
	sync_xp += amount
	while sync_level < SYNC_XP.size() - 1 and sync_xp >= SYNC_XP[sync_level + 1]:
		sync_level += 1
		var perk := PERKS[sync_level]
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
	fx.ring(downed.position, Color("80ed99"), 70.0)
	stats.rescues += 1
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
			if not v.open:
				for sw in v.switches:
					if (sw + Vector2i.UP) == c:
						text = "On a switch - come help!"
	pings[r.label] = Ping.new(r.position, text, r.body_color)
	partner(r).say("%s: %s" % [r.label, text], 2.5)


# --- economy -------------------------------------------------------------------


func new_contract() -> void:
	var options: Array[int] = []
	var bands := world.ore_bands()
	for band: Array in bands:
		var top: int = band[1]
		if top <= deepest_row - world.row_offset + 15:
			options.append(band[0])
	if options.is_empty():
		options.append(bands[0][0])
	var pick := options[maxi(0, options.size() - 1 - _rng.randi_range(0, 1))]
	var tier := pick - World.RUSTITE if level == 0 else 6 + pick - World.FROSTGLASS
	var need := maxi(2, 6 - tier) if level == 0 else 4
	var reward := int(need * World.VALUE[pick] * 0.8) + 150 * (tier + 1)
	contract = Contract.new(pick, need, reward)


## The share added to `seller`'s ore sales because their partner is holding deep: the
## payoff for splitting up. Depth counts from the surface of the current level, so two rigs
## standing together never earn it.
func anchor_bonus(seller: Rig) -> float:
	var p := partner(seller)
	if p.state == Rig.State.DOWNED:
		return 0.0
	var held_m := int(maxf(0.0, p.position.y / World.TILE) * World.METERS_PER_TILE)
	@warning_ignore("integer_division")
	var steps := held_m / ANCHOR_STEP_M
	return minf(steps * ANCHOR_PER_STEP, ANCHOR_MAX)


func sell_cargo(r: Rig) -> void:
	var total := 0
	for t in r.cargo:
		total += World.VALUE[t]
		if t == contract.ore:
			contract.have = mini(contract.have + 1, contract.need)
	var n := r.cargo.size()
	r.cargo.clear()
	var bonus := 0
	if perk_active(PERK_PAYDAY):
		bonus = int(total * PAYDAY_BONUS)
	# Only ore hauled up by hand earns the anchor bonus: a lift ride risks nothing.
	var by_lift := r.lift_freight
	r.lift_freight = false
	var anchor := anchor_bonus(r) if n > 0 and not by_lift else 0.0
	var anchor_pct := roundi(anchor * 100.0)
	total += bonus + int(total * anchor)
	if n > 0:
		bank += total
		stats.income += total
		r.earned += total
		fx.text(r.position + Vector2(0, -34), "+$" + fmt(total), Color("ffd166"))
		var note := ""
		if anchor_pct > 0:
			note = " (Anchor +%d%%!)" % anchor_pct
		elif bonus > 0:
			note = " (Twin Payday!)"
		elif by_lift and anchor_bonus(r) > 0.0:
			note = " (no anchor bonus by lift)"
		r.say("Sold %d ore for $%s%s" % [n, fmt(total), note])
		if anchor_pct > 0:
			partner(r).say("%s sold on your anchor: +%d%%" % [r.label, anchor_pct], 2.5)
		# Teach it once, at the first sale after the team has been deep enough to use it.
		var been_deep := deepest_row * World.METERS_PER_TILE >= ANCHOR_STEP_M
		if been_deep and not anchor_hint_shown and not r.carrying_core:
			anchor_hint_shown = true
			show_card(
				"ANCHOR BONUS",
				(
					"Haul ore up by hand while your partner holds deep: +%d%% per %d m they're at."
					% [roundi(ANCHOR_PER_STEP * 100.0), ANCHOR_STEP_M]
				),
				6.0
			)
	if contract.have >= contract.need:
		var reward := contract.reward
		bank += reward
		stats.income += reward
		r.earned += reward
		contracts_done += 1
		add_xp(15)
		say_all("Order filled! +$%s  +15 sync" % fmt(reward), 3.0)
		new_contract()
	if r.carrying_core:
		r.carrying_core = false
		core_recovered = true
		bank += CORE_BONUS
		stats.income += CORE_BONUS
		magma_active = false
		add_xp(100)
		say_all(
			(
				"THE ANCIENT CORE IS HOME!  +$%s   It hums... and the old Gate answers."
				% fmt(CORE_BONUS)
			),
			8.0
		)
		show_card(
			"THE GATE IS AWAKE", "Both rigs: stand on its pads to descend into the Hollow.", 7.0
		)
		for rr in rigs:
			fx.burst(rr.position, Color("ff9e00"), 60, 300.0)
		fx.ring(r.position, Color("ff9e00"), 220.0)


## Lifting the Core wakes the planet: magma starts climbing the shaft.
func core_taken(r: Rig) -> void:
	say_all("%s has the Ancient Core! It's too heavy to lift alone - stay linked." % r.label, 5.0)
	if not magma_active:
		magma_active = true
		magma_y = (world.h + MAGMA_HEAD_START) * World.TILE
		magma_speed = MAGMA_SPEED
		show_card("THE PLANET WAKES", "Magma is rising. Get the Core to the surface!", 5.0)
		shake(r.position, 14.0)


func core_lost(_r: Rig) -> void:
	world.set_tile(world.core_home, World.CORE)
	magma_active = false
	say_all("The Ancient Core slipped back into its vault... and the magma sinks away.", 4.5)


func menu_items(r: Rig) -> Array[MenuItem]:
	var items: Array[MenuItem] = []
	items.append(
		MenuItem.new(
			"fuel",
			"Refuel  %d/%d" % [int(r.fuel), int(r.max_fuel())],
			ceili((r.max_fuel() - r.fuel) * FUEL_PRICE)
		)
	)
	items.append(
		MenuItem.new(
			"hull",
			"Repair hull  %d/%d" % [int(r.hull), int(r.max_hull())],
			ceili((r.max_hull() - r.hull) * REPAIR_PRICE)
		)
	)
	for key in Rig.UPGRADE_ORDER:
		var lv := r.levels[key]
		var part := Rig.UPGRADE_LABEL[key]
		if lv >= Rig.MAX_LEVEL:
			items.append(MenuItem.new("up:" + key, "%s  Mk%d (max)" % [part, lv + 1], -1))
		else:
			var need := Rig.TIER_DEPTH[lv + 1]
			var lock := "" if deepest_row >= need else "%d m" % (need * World.METERS_PER_TILE)
			items.append(
				MenuItem.new(
					"up:" + key,
					"%s  Mk%d > Mk%d" % [part, lv + 1, lv + 2],
					Rig.TIER_COST[lv + 1],
					lock
				)
			)
	if r.heat_shield:
		items.append(MenuItem.new("shield", "Heat shield (fitted)", -1))
	else:
		items.append(
			MenuItem.new(
				"shield",
				"Heat shield",
				SHIELD_PRICE,
				(
					""
					if deepest_row >= SHIELD_DEPTH
					else "%d m" % (SHIELD_DEPTH * World.METERS_PER_TILE)
				)
			)
		)
	items.append(MenuItem.new("charge", "Blast charge  (have %d)" % r.charges, CHARGE_PRICE))
	for i in lifts.size():
		items.append(MenuItem.new("lift:%d" % i, "Ride the lift down to %s" % lifts[i].name, 0))
	return items


func buy(r: Rig, idx: int) -> void:
	var items := menu_items(r)
	if idx < 0 or idx >= items.size():
		return
	var it := items[idx]
	if it.lock != "":
		r.say("Reach %s to unlock this." % it.lock)
	elif it.id.begins_with("lift:"):
		ride_lift_down(r, int(it.id.substr(5)))
	elif it.id == "fuel" or it.id == "hull":
		_buy_service(r, it.id, it.cost)
	elif it.cost < 0:
		r.say("Already have the best.")
	elif bank < it.cost:
		r.say("Need $%s in the team bank." % fmt(it.cost))
	else:
		_buy_part(r, it.id, it.cost)


## Refuel or repair with whatever the bank can cover.
func _buy_service(r: Rig, id: String, cost: int) -> void:
	if cost <= 0:
		r.say("Already full.")
		return
	var spend := mini(cost, bank)
	if spend <= 0:
		r.say("The team bank is empty!")
		return
	bank -= spend
	if id == "fuel":
		r.fuel = minf(r.max_fuel(), r.fuel + spend / FUEL_PRICE)
		r.say("Refueled  -$%d" % spend)
	else:
		r.hull = minf(r.max_hull(), r.hull + spend / REPAIR_PRICE)
		r.say("Repaired  -$%d" % spend)


## An upgrade, the heat shield or a blast charge; the bank already covers `cost`.
func _buy_part(r: Rig, id: String, cost: int) -> void:
	if id.begins_with("up:"):
		var key := id.substr(3)
		bank -= cost
		var old_fuel := r.max_fuel()
		var old_hull := r.max_hull()
		r.levels[key] += 1
		r.fuel += r.max_fuel() - old_fuel
		r.hull += r.max_hull() - old_hull
		r.say("%s upgraded to Mk%d!" % [Rig.UPGRADE_LABEL[key], r.levels[key] + 1])
		fx.ring(r.position, r.body_color, 60.0)
	elif id == "shield":
		bank -= cost
		r.heat_shield = true
		r.say("Heat shield fitted. Basalt can't cook you now.")
	elif r.charges >= MAX_CHARGES:
		r.say("Can't carry more charges.")
	else:
		bank -= cost
		r.charges += 1
		r.say("Blast charge bought.")


# --- lifts & relics ---------------------------------------------------------------


func ride_lift_down(r: Rig, idx: int) -> void:
	if idx < 0 or idx >= lifts.size():
		return
	var cell := lifts[idx].cell
	fx.burst(r.position, Color("80ed99"), 20, 180.0)
	if world.get_tile(cell + Vector2i.UP) != World.AIR:
		world.set_tile(cell + Vector2i.UP, World.AIR)  # the cage shoves fallen rock aside
	r.teleport(world.cell_center(cell + Vector2i.UP))
	r.velocity = Vector2.ZERO
	r.state = Rig.State.NORMAL
	r.say("Lift: down to %s" % lifts[idx].name, 2.0)
	fx.ring(r.position, Color("80ed99"), 60.0)


func ride_lift_up(r: Rig) -> void:
	if r.carrying_core:
		r.say("The Core is too unstable for the lift. Haul it up by hand!", 2.5)
		return
	fx.burst(r.position, Color("80ed99"), 20, 180.0)
	r.lift_freight = not r.cargo.is_empty()
	r.teleport(r.tow_pos)
	r.velocity = Vector2.ZERO
	r.say("Lift: up to the depot", 2.0)
	fx.ring(r.position, Color("80ed99"), 60.0)


func relic_found(r: Rig, cell: Vector2i) -> void:
	var id: String = world.relics.get(cell, "")
	world.relics.erase(cell)
	if id == "" or relics.has(id):
		return
	relics.append(id)
	var info := RELICS[id]
	var relic_name: String = info[0]
	var effect: String = info[1]
	var col: Color = info[2]
	add_xp(30)
	say_all("RELIC - %s: %s  +30 sync" % [relic_name, effect], 5.0)
	show_card(relic_name.to_upper(), "%s found a relic: %s." % [r.label, effect], 4.0)
	fx.ring(r.position, col, 120.0)
	for rr in rigs:
		fx.burst(rr.position, col, 30, 220.0)


# --- falling boulders & crumbling rock ----------------------------------------------


func _on_tile_cleared(c: Vector2i) -> void:
	var up := c + Vector2i.UP
	if world.get_tile(up) != World.BOULDER:
		return
	for b in boulders:
		if b.cell == up and not b.falling:
			return
	boulders.append(Boulder.new(up, world.cell_center(up), BOULDER_DELAY))


func _update_boulders(dt: float) -> void:
	var i := 0
	while i < boulders.size():
		var b := boulders[i]
		var done := false
		if not b.falling:
			b.t -= dt
			if b.t <= 0.0:
				if (
					world.get_tile(b.cell) != World.BOULDER
					or world.get_tile(b.cell + Vector2i.DOWN) != World.AIR
				):
					done = true  # blasted away, or something slid in under it
				else:
					b.falling = true
					world.set_tile(b.cell, World.AIR)
		else:
			b.prev_pos = b.pos
			b.vy = minf(b.vy + Rig.GRAVITY * dt, 700.0)
			b.pos.y += b.vy * dt
			var pos := b.pos
			for r in rigs:
				if (
					not b.hit.has(r)
					and absf(r.position.x - pos.x) < 24.0
					and absf(r.position.y - pos.y) < 26.0
				):
					b.hit.append(r)
					r.damage(BOULDER_DAMAGE, "Crushed by a boulder!")
					shake(pos, 8.0)
			var cell := world.cell_of(pos)
			if world.is_solid_cell(cell + Vector2i.DOWN) and pos.y >= world.cell_center(cell).y:
				done = true
				# It shatters rather than bury a rig or block a lift pad.
				var on_rig := world.get_tile(cell + Vector2i.DOWN) == World.LIFT
				for r in rigs:
					if world.cell_of(r.position) == cell:
						on_rig = true
				fx.burst(world.cell_center(cell), Color("9a928a"), 14, 200.0)
				shake(pos, 5.0)
				if not on_rig and world.get_tile(cell) == World.AIR:
					world.set_tile(cell, World.BOULDER)
		if done:
			boulders.remove_at(i)
		else:
			i += 1


## A rig's weight starts crumbling rock breaking up; the collapse spreads
## through every touching crumbling tile.
func crumble(c: Vector2i, delay := CRUMBLE_DELAY) -> void:
	if world.get_tile(c) == World.CRUMBLE and not crumbling.has(c):
		crumbling[c] = delay


func _update_crumbling(dt: float) -> void:
	for c: Vector2i in crumbling.keys():
		crumbling[c] -= dt
		if crumbling[c] > 0.0:
			continue
		crumbling.erase(c)
		if world.get_tile(c) != World.CRUMBLE:
			continue
		world.set_tile(c, World.AIR)
		fx.burst(world.cell_center(c), World.BASE_COLOR[World.CRUMBLE], 10, 150.0)
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			crumble(c + d, 0.12)


# --- the awakening: rising magma ----------------------------------------------------


func _update_magma(dt: float) -> void:
	_magma_prev_y = magma_y
	var bottom := (world.h + 3.0) * World.TILE
	if not magma_active:
		magma_y = minf(magma_y + 1400.0 * dt, bottom + 1.0)
		return
	magma_speed = minf(magma_speed + MAGMA_ACCEL * dt, MAGMA_MAX)
	magma_y = maxf(magma_y - magma_speed * dt, MAGMA_TOP_ROW * World.TILE)
	for r in rigs:
		if r.state != Rig.State.DOWNED and r.position.y + 8.0 > magma_y:
			r.scorch(MAGMA_DAMAGE * dt, "Swallowed by the magma!")
			if randf() < 0.3:
				fx.burst(r.position, Color("ffb703"), 2, 160.0)


## The magma surface as drawn this frame, between its last two physics ticks.
func magma_visual_y() -> float:
	# A jump (a level reset, the drain after the Core comes home) shows at once.
	if not is_physics_interpolated_and_enabled() or absf(magma_y - _magma_prev_y) > 200.0:
		return magma_y
	return lerpf(_magma_prev_y, magma_y, Engine.get_physics_interpolation_fraction())


func magma_visible() -> bool:
	return magma_y < (world.h + 3.0) * World.TILE


# --- the Gate & level change ----------------------------------------------------------


func gate_open() -> bool:
	return level == 0 and core_recovered and transition == 0.0


func _update_gate(dt: float) -> void:
	if not gate_open():
		gate_charge = 0.0
		return
	var on := 0
	for p in world.gate_pads:
		if switch_occupant(p) != null:
			on += 1
	gate_charge = clampf(gate_charge + (dt if on == 2 else -dt * 2.0) / GATE_HOLD, 0.0, 1.0)
	if on == 2 and randf() < 0.4:
		fx.burst(
			gate.center() + Vector2(randf_range(-40, 40), randf_range(-70, 0)),
			Color("c77dff"),
			1,
			80.0
		)
	if gate_charge >= 1.0:
		descend()


func descend() -> void:
	if transition > 0.0 or level >= World.LEVELS.size() - 1:
		return
	transition = 0.001
	_swapped = false
	for r in rigs:
		fx.burst(r.position, Color("c77dff"), 40, 260.0)
	shake(gate.center(), 12.0)


func _load_level(lvl: int) -> void:
	level = lvl
	world.generate(level_seed(lvl), lvl)
	reset_level_state()
	deepest_row = maxi(deepest_row, world.row_offset)
	for r in rigs:
		r.arrive(r.spawn_pos)
	snap_cameras()
	new_contract()
	if lvl == 1:
		show_card("THE HOLLOW", "A buried world under the Crust. Something guards its heart.", 6.0)
		say_all("The Gate seals behind you. New ore, new parts: Mk6 unlocks deeper down.", 6.0)


## Each level's world comes from the run's seed, so a save can rebuild it.
func level_seed(lvl: int) -> int:
	return seed_val + lvl * 7919


## Clears what belongs to the level just left (or the moment just saved): lifts,
## boulders, crumbling rock, pings, magma, the Gate's charge and the Warden.
func reset_level_state() -> void:
	lifts.clear()
	boulders.clear()
	crumbling.clear()
	pings.clear()
	magma_active = false
	magma_y = 1.0e9
	magma_speed = MAGMA_SPEED
	gate_charge = 0.0
	gate.visible = level == 0
	_apply_cam_limits()
	if warden != null:
		warden.queue_free()
		warden = null
	if world.has_arena():
		warden = Warden.new()
		warden.game = self
		world.add_child(warden)


func snap_cameras() -> void:
	for i in rigs.size():
		cams[i].position = rigs[i].position + Vector2(0, -24)
		cams[i].reset_smoothing()


func warden_defeated() -> void:
	if warden_beaten:
		return
	warden_beaten = true
	SaveGame.erase(save_path)  # the run is over; the next launch starts fresh
	bank += WARDEN_BOUNTY
	stats.income += WARDEN_BOUNTY
	stats.time = elapsed
	add_xp(200)
	show_end = true
	end_t = 0.0
	for r in rigs:
		fx.burst(r.position, Color("ffd166"), 60, 300.0)


## Final-screen title, by how fast the run was.
func rank() -> String:
	var mins := stats.time / 60.0
	if mins < 45.0:
		return "LEGENDARY TWIN BORE"
	if mins < 80.0:
		return "MASTER DRILLERS"
	return "DEEP DELVERS"


func explode(center: Vector2i, by: Rig) -> void:
	var origin := world.cell_center(center)
	fx.burst(origin, Color("ffb703"), 40, 260.0)
	fx.burst(origin, Color("fb5607"), 20, 160.0)
	fx.ring(origin, Color("ffd166"), 64.0)
	shake(origin, 9.0)
	if warden != null:
		warden.blast_hit(origin, by)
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
			if world.is_ore(t) and by.cargo.size() < by.cargo_cap():
				by.cargo.append(t)
			world.set_tile(c, World.AIR)
			fx.burst(world.cell_center(c), World.BASE_COLOR[t], 6, 180.0)
	for r in rigs:
		if r != by and r.position.distance_to(origin) < 56.0:
			r.damage(20.0, "Caught in %s's blast!" % by.label)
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
	shake(world.cell_center(start), 11.0)
	fx.ring(world.cell_center(start), Color("b5e48c"), 80.0)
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


# --- screenshot mode (godot --path . -- --shot=out.png [--scene=NAME]) --------------
# Scenes: dig (default), sync, surface, magma, gate, arrival, hollow, boss, stun, end,
# and upgrades / upgrades-fly / upgrades-shaft: a close-up of both rigs (in the open,
# thrusting, or boxed into one tile with P2 drilling down), with every part at the
# levels given by --tiers=A,B (default 0,5).


func _shot_tick() -> void:
	_frame += 1
	var p1 := rigs[0]
	var p2 := rigs[1]
	if _frame == 2:
		_shot_stage(p1, p2)
	if _shot_scene == "dig":
		if _frame == 40:
			p1.go_down("Out of fuel!")
			p1.fuel = 0.0
		if _frame == 60:
			Input.action_press("p2_assist")
		if _frame == 62:
			Input.action_release("p2_assist")
		if _frame == 70:
			p2.position = p1.position + Vector2(40, 0)  # near, rescue ring filling
	if _shot_scene == "upgrades-shaft" and _frame == 100:
		Input.action_press("p2_down")
	if _shot_scene == "upgrades-fly" and _frame == 96:
		Input.action_press("p1_up")
		Input.action_press("p2_up")
	if _frame >= 110 and not _shot_taken:
		_shot_taken = true
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_shot_path)
		get_tree().quit()


func _shot_room(c: Vector2i, half: int) -> void:
	for dx in range(-half, half + 1):
		world.set_tile(c + Vector2i(dx, 0), World.AIR)
		world.set_tile(c + Vector2i(dx, -1), World.AIR)


func _shot_stage(p1: Rig, p2: Rig) -> void:
	elapsed = 20.0
	card_t = 0.0
	sync_xp = 80
	sync_level = 2
	deepest_row = 60
	match _shot_scene:
		"surface":
			elapsed = 0.0
			p1.position = Vector2(9 * World.TILE, -40)
			p2.position = Vector2(13 * World.TILE, -40)
		"magma":
			deepest_row = 300
			relics.assign(["lens", "lucky"])
			var c := Vector2i(22, 300)
			for dy in range(-6, 1):
				_shot_room(c + Vector2i(0, dy), 2)
			p1.position = world.cell_center(c + Vector2i(-1, -1))
			p2.position = world.cell_center(c + Vector2i(1, -3))
			p1.carrying_core = true
			p1.heat_shield = true
			p2.heat_shield = true
			core_taken(p1)
			magma_y = (c.y + 7.5) * World.TILE
			card_t = 0.0
		"gate":
			core_recovered = true
			relics.assign(["lens", "lucky", "gyro"])
			p1.position = world.cell_center(world.gate_pads[0] + Vector2i.UP)
			p2.position = world.cell_center(world.gate_pads[1] + Vector2i.UP) + Vector2(-70, 0)
		"arrival", "hollow", "boss", "stun", "end":
			core_recovered = true
			relics.assign(["lens", "lucky", "gyro", "coil"])
			for r in rigs:
				for key: String in r.levels:
					r.levels[key] = 4
			_load_level(1)
			card_t = 0.0
			if _shot_scene == "arrival":
				p1.position = Vector2(9 * World.TILE, -40)
				p2.position = Vector2(13 * World.TILE, -40)
			elif _shot_scene == "hollow":
				var c := Vector2i(20, 64)
				_shot_room(c, 4)
				_shot_room(c + Vector2i(0, -2), 4)
				world.set_tile(c + Vector2i(-4, 1), World.ICE)
				world.set_tile(c + Vector2i(-3, 1), World.ICE)
				world.set_tile(c + Vector2i(3, 1), World.CRUMBLE)
				world.set_tile(c + Vector2i(4, 1), World.CRUMBLE)
				world.set_tile(c + Vector2i(5, 0), World.STARMETAL)
				world.set_tile(c + Vector2i(5, -1), World.LUMEN)
				world.set_tile(c + Vector2i(-5, -1), World.FROSTGLASS)
				world.set_tile(c + Vector2i(0, 1), World.VOIDPEARL)
				p1.position = world.cell_center(c + Vector2i(-2, 0))
				p2.position = world.cell_center(c + Vector2i(2, 0))
			else:
				var r := world.arena_rect
				var floor_row := world.arena_floor
				p1.position = world.cell_center(Vector2i(r.position.x + 9, floor_row - 1))
				p2.position = world.cell_center(Vector2i(r.end.x - 10, floor_row - 1))
				warden.wake()
				card_t = 0.0
				if _shot_scene == "stun":
					sync_level = 8
					sync_xp = 1150
					warden.phase = 1
					warden._stun()
					warden.hp = Warden.PHASE_HP * 0.45
					warden.position.y = warden.floor_y - Warden.RADIUS - 6.0
					p1.position = Vector2(warden.position.x - 52.0, p1.position.y)
					p2.position = Vector2(warden.position.x + 150.0, p2.position.y)
					warden.beams.append(Warden.Beam.new(p2.position.x, 5.0, 0.35))
					var spent := Warden.Beam.new(p2.position.x - 96.0, 0.0, 60.0)
					spent.hit.assign(rigs)
					warden.beams.append(spent)
					var wave := Warden.Wave.new(p2.position.x + 70.0, 0.0)
					wave.hit.assign(rigs)
					warden.waves.append(wave)
					burst_t = BURST_TIME
				if _shot_scene == "end":
					warden.phase = Warden.PHASES
					warden.state = Warden.S.DEAD
					elapsed = 2520.0
					stats.income = 412350
					stats.rescues = 7
					stats.tows = 3
					stats.vaults = 5
					stats.time = 2520.0
					contracts_done = 14
					p1.earned = 201200
					p2.earned = 211150
					warden_defeated()
					end_t = 3.0
	var close_up := _shot_scene.begins_with("upgrades")
	var pocket_scene := _shot_scene == "dig" or _shot_scene == "sync" or close_up
	for i in 2:
		rigs[i].velocity = Vector2.ZERO
		if pocket_scene:
			break
		cams[i].position = rigs[i].position
		cams[i].reset_smoothing()
	if not pocket_scene:
		return
	if _shot_scene == "sync":
		sync_level = 4
		sync_xp = 260
		sync_charge = CHARGE_MAX
		tandem_streak = 6
	var pocket := Vector2i(20, 70)
	for dx in range(-3, 4):
		world.set_tile(pocket + Vector2i(dx, 0), World.AIR)
	world.set_tile(pocket + Vector2i(1, 1), World.GLIMMER)
	world.set_tile(pocket + Vector2i(2, 1), World.SUNSTONE)
	p1.position = world.cell_center(pocket + Vector2i(-2, 0))
	p2.position = world.cell_center(pocket + Vector2i(2, 0))
	p1.cargo.assign([World.RUSTITE, World.BLUECAP, World.BLUECAP])
	if close_up:
		for dx in range(-3, 4):
			if _shot_scene == "upgrades-shaft":
				world.set_tile(
					pocket + Vector2i(dx, 0), World.AIR if absi(dx) == 1 else World.STONE
				)
				continue
			for dy: int in [-2, -1]:
				world.set_tile(pocket + Vector2i(dx, dy), World.AIR)
		for i in 2:
			var r := rigs[i]
			var tier := _shot_tiers[i]
			for key: String in r.levels:
				r.levels[key] = clampi(tier, 0, Rig.MAX_LEVEL)
			r.fuel = r.max_fuel()
			r.hull = r.max_hull()
			r.cargo.assign(
				[World.RUSTITE, World.BLUECAP, World.SUNSTONE, World.GLIMMER, World.VERDITE]
			)
			r.position = world.cell_center(pocket + Vector2i(-1 + i * 2, 0))
			if _shot_scene == "upgrades-fly" and i == 1:
				r.facing = -1
			cams[i].zoom = Vector2(5.0, 5.0)
	for i in 2:
		cams[i].position = rigs[i].position
		cams[i].reset_smoothing()
