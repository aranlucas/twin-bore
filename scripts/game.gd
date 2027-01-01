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
const ZOOM_STEP := 0.25
const CAM_LEAD := Vector2(0, -24)  # the cameras look a little above their rig
const SHAKE_RANGE := 640.0  # px: a blast further off than this isn't felt
const LEVEL_FADE := 1.3  # seconds to fade out for a level change, and again to fade in
const FUEL_SHARE_RATE := 4.0
const PAYDAY_BONUS := 0.2
const TANDEM_BOOST := 1.35  # drill power with the Tandem Drills perk
const SLIPSTREAM_BURN := 0.6  # share of thrust fuel still burned with Slipstream
const COIL_BOOST := 1.3  # drill power with the Overdrive Coil
const LUCKY_CHANCE := 0.25  # odds that the Lucky Vein doubles an ore
const ANCHOR_STEP_M := 100  # ore sells for more per this much depth the partner is holding at
const ANCHOR_PER_STEP := 0.1
const ANCHOR_MAX := 1.0
const WARDEN_BOUNTY := 50000
const BOULDER_DELAY := 0.55  # seconds an undermined boulder wobbles before it drops
const BOULDER_DAMAGE := 25.0
const BOULDER_MAX_FALL := 700.0  # px/s
const CRUMBLE_DELAY := 0.45
const MAGMA_SPEED := 62.0  # px/s the awakened magma climbs at first
const MAGMA_ACCEL := 0.35
const MAGMA_MAX := 105.0
const MAGMA_TOP_ROW := 8  # it never floods the surface
const MAGMA_HEAD_START := 16.0  # rows below the bottom of the level where it starts
const MAGMA_DAMAGE := 50.0  # hull per second while submerged
const MAGMA_ASLEEP := 1.0e9  # magma_y while nothing is rising: far below any level
const GATE_HOLD := 1.6  # seconds both rigs must stand on the Gate pads
const AUTOSAVE_EVERY := 30.0  # seconds
const TALLY_TICKS := 10  # most coin pops a sale plays, however big the hold
const TALLY_GAP := 0.07  # seconds between coin pops
const BANK_COUNT_RATE := 4.0  # the shown bank closes this share of the gap per second

## Team-wide boons found inside vaults, by id. Saves store the ids.
const RELICS: Dictionary[String, Dictionary] = {
	"lens":
	{
		"name": "Prospector's Lens",
		"effect": "ore glints through the dark",
		"color": Color("4cc9f0"),
	},
	"lucky":
	{
		"name": "Lucky Vein",
		"effect": "one ore in four comes up double",
		"color": Color("80ed99"),
	},
	"gyro":
	{
		"name": "Gyro Dampers",
		"effect": "hard landings no longer hurt",
		"color": Color("ffd166"),
	},
	"coil": {"name": "Overdrive Coil", "effect": "+30% drill power", "color": Color("b388ff")},
}

## The Sync level that unlocks each perk. A perk works only while the rigs are
## linked (except Recall, which is how you get back to your partner).
const PERK_FUEL_LINK := 1
const PERK_BURST := 2
const PERK_TANDEM := 3
const PERK_SLIPSTREAM := 4
const PERK_RECALL := 5
const PERK_PAYDAY := 6
const PERK_TETHER := 7
const PERK_GUARDIAN := 8
## Total Sync XP needed for each Sync level; the index is the level.
const SYNC_XP: Array[int] = [0, 25, 60, 120, 220, 360, 560, 820, 1150]
## What each Sync level unlocks, as announced to the players; the index is the level.
const PERKS: Array[Dictionary] = [
	{"name": "", "effect": ""},
	{"name": "Fuel Link", "effect": "linked rigs share fuel"},
	{
		"name": "Sync Burst",
		"effect": "fill the charge together, then both hold assist for 8s of overdrive",
	},
	{"name": "Tandem Drills", "effect": "+35% drill speed while linked"},
	{"name": "Slipstream", "effect": "thrusting costs 40% less fuel while linked"},
	{"name": "Recall", "effect": "hold assist to warp to your partner"},
	{"name": "Twin Payday", "effect": "+20% ore sales while linked"},
	{"name": "Long Tether", "effect": "the link reaches half again as far"},
	{"name": "Guardian Link", "effect": "a linked rig about to go down is saved, once every 90s"},
]
const CHARGE_MAX := 100.0
const CHARGE_PER_TILE := 0.8  # Sync charge per tile drilled while linked (ore: CHARGE_PER_ORE)
const CHARGE_PER_ORE := 2.5
const CHARGE_IDLE := 0.25  # per second, just for staying linked
const CHARGE_DECAY := 1.5  # per second while apart
const BURST_TIME := 8.0
const BURST_DRILL := 2.0  # drill power during a burst
const BURST_ARMOR := 0.5  # share of each hit that still lands during a burst
const BURST_HOLD := 0.4  # seconds both players hold assist to fire it
const TANDEM_WINDOW := 1.5  # drill within this long of your partner for a tandem bonus
const GUARDIAN_COOLDOWN := 90.0
const GUARDIAN_SAVE := 0.3  # share of its hull the saved rig is left with
const GUARDIAN_COST := 0.15  # share of its hull the partner pays
const TETHER_BONUS := 1.5

## What tells the two players apart: the prefix of their input actions, their
## on-screen name, the keys named in prompts, their colour and starting column.
const PLAYERS: Array[Dictionary] = [
	{
		"prefix": "p1_",
		"label": "P1",
		"key": "F",
		"assist": "G",
		"color": Color("f28c28"),
		"col": 8,
	},
	{
		"prefix": "p2_",
		"label": "P2",
		"key": "/",
		"assist": ".",
		"color": Color("2ec4b6"),
		"col": 10,
	},
]
const BINDINGS: Dictionary[String, Array] = {
	"p1_near": [KEY_Q],
	"p1_far": [KEY_E],
	"p1_left": [KEY_A],
	"p1_right": [KEY_D],
	"p1_up": [KEY_W],
	"p1_down": [KEY_S],
	"p1_action": [KEY_F, KEY_SPACE],
	"p1_assist": [KEY_G],
	"p2_near": [KEY_K, KEY_KP_4],
	"p2_far": [KEY_L, KEY_KP_6],
	"p2_left": [KEY_LEFT],
	"p2_right": [KEY_RIGHT],
	"p2_up": [KEY_UP],
	"p2_down": [KEY_DOWN],
	"p2_action": [KEY_SLASH, KEY_ENTER, KEY_KP_0],
	"p2_assist": [KEY_PERIOD, KEY_KP_1],
	"new_run": [KEY_N],
}

static var _font: Font

var bank := START_BANK
## The bank as the HUD shows it: counts up to `bank` after a sale, drops at once on a purchase.
var bank_shown := float(START_BANK)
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
var crumbling: Dictionary[Vector3i, float] = {}
var magma_active := false
var magma_y := MAGMA_ASLEEP
var magma_speed := MAGMA_SPEED
var gate_charge := 0.0
## 0 = idle. Runs 0→2 during a level change; the level swaps at 1.
var transition := 0.0
var card_title := ""
var card_sub := ""
var card_t := 0.0  # seconds the title card has left
var warden: Warden
var warden_beaten := false
var show_end := false
var end_t := 0.0  # seconds the end screen has been up
var stats := Stats.new()
var shake_amt: Array[float] = [0.0, 0.0]  # screen shake, per player
var elapsed := 0.0  # seconds played; saved, so a continued run carries on from it
var zoom := ZOOM_DEFAULT
var linked := false
var sync_xp := 0
var sync_level := 0
var sync_charge := 0.0
var burst_t := 0.0  # seconds of Sync Burst left
var guardian_cd := 0.0
var tandem_streak := 0  # tandem digs in a row
var anchor_hint_shown := false
## rig label → game time of its last finished tile
var last_dig: Dictionary[String, float] = {}
var deepest_row := 0
var contract: Contract
var contracts_done := 0
## rig label → that rig's latest ping
var pings: Dictionary[String, Ping] = {}

var world: World
var sfx: Sfx
var pause_menu: PauseMenu
var seams: Array[World] = []
var mine_views: Array[MineView] = []
var rigs: Array[Rig] = []
var cams: Array[Camera2D] = []
var huds: Array[Hud] = []

var _magma_prev_y := MAGMA_ASLEEP  # magma_y at the start of the physics tick
var _rng := RandomNumberGenerator.new()
var _shot: Screenshot  # set only in screenshot mode
var _swapped := false  # the level change in progress has loaded its level
var _pending_save: Dictionary = {}
var _autosave_t := 0.0
var _tallies: Array[Tally] = []


## A lift stop: rides between the depot and an opened vault.
class Lift:
	var cell: Vector2i  ## the pad tile
	var name: String

	func _init(p_cell: Vector2i, p_name: String) -> void:
		cell = p_cell
		name = p_name


## An undermined boulder: it wobbles on its perch, then drops.
class Boulder:
	var seam: int
	var cell: Vector2i
	var pos: Vector2
	var prev_pos: Vector2  ## pos at the start of the physics tick, for drawing
	var t: float  ## wobble time left
	var vy := 0.0
	var falling := false
	var hit: Array[Rig] = []  ## rigs it already crushed on the way down

	func _init(p_cell: Vector2i, p_pos: Vector2, delay: float, layer := 0) -> void:
		seam = layer
		cell = p_cell
		pos = p_pos
		prev_pos = p_pos
		t = delay


## A marker one player drops for the other.
class Ping:
	var pos: Vector2
	var text: String
	var color: Color
	var seam := 0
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


## A sale being counted out on the depot pad: one coin pop per group of ore,
## each a little higher, then the total.
class Tally:
	var rig: Rig
	var pops: Array[int] = []  ## dollars per pop, in order
	var colors: Array[Color] = []
	var total: int
	var t := 0.0  ## seconds until the next pop
	var i := 0  ## pops played

	func _init(p_rig: Rig, p_total: int) -> void:
		rig = p_rig
		total = p_total


## Totals for the end screen.
class Stats:
	var income := 0
	var rescues := 0
	var tows := 0
	var vaults := 0
	var time := 0.0


## Crisp, scalable UI font (MSDF) so text stays sharp when zoomed or scaled.
## Whatever draws with it needs linear texture filtering.
static func ui_font() -> Font:
	if _font == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(
			["Avenir Next", "Helvetica Neue", "Segoe UI", "Arial", "sans-serif"]
		)
		f.font_weight = 600
		f.multichannel_signed_distance_field = true
		f.msdf_pixel_range = 16
		f.msdf_size = 48
		_font = f
	return _font


func _ready() -> void:
	_setup_input()
	_parse_args()
	sfx = Sfx.new()  # before the rigs, which take their drill sound from it
	add_child(sfx)
	seed_val = fixed_seed if fixed_seed >= 0 else randi()

	var views := _build_split_screen()
	world = World.new()
	world.generate(seed_val, 0)
	seams.append(world)
	world.tile_cleared.connect(_on_tile_cleared.bind(world))
	views[0].add_child(world)
	views[1].world_2d = views[0].world_2d  # both screens look at the same world

	for layer in range(1, World.SEAMS):
		var slice := World.new()
		slice.seam = layer
		world.add_child(slice)
		seams.append(slice)
		slice.tile_cleared.connect(_on_tile_cleared.bind(slice))
	generate_seams()
	for i in PLAYERS.size():
		_add_player(i, views[i])
	# Bit zero is shared. The next three bits select the active seam's effects.
	for slice in seams:
		slice.overlay = Overlay.new()
		slice.overlay.game = self
		slice.overlay.slice = slice
		slice.overlay.visibility_layer = 2 << slice.seam
		slice.add_child(slice.overlay)
		slice.fx = Fx.new()
		slice.fx.visibility_layer = 2 << slice.seam
		slice.add_child(slice.fx)
	pause_menu = PauseMenu.new()
	pause_menu.game = self
	add_child(pause_menu)

	_apply_cam_limits()
	new_contract()
	show_card("THE CRUST", "Dig down. Bring home the Ancient Core.", 5.0)
	offer_continue()


func generate_seams() -> void:
	for slice in seams:
		if slice != world:
			slice.generate(level_seed(level) + slice.seam * 104729, level)
			slice.seal_chambers(world)


func gate_center() -> Vector2:
	return Vector2((World.GATE_X0 + World.GATE_X1 + 1) * World.TILE * 0.5, 0)


## Reads the switches given after `--` on the command line: --seed=N replays a
## world, and --shot=FILE takes a staged screenshot (see Screenshot).
func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed=") and fixed_seed < 0:
			fixed_seed = a.trim_prefix("--seed=").to_int()
	_shot = Screenshot.from_args(self)
	if _shot != null:
		# A screenshot always shows the same world, and leaves the save alone.
		_rng.seed = 7
		fixed_seed = 7
		save_path = ""


## Two viewports side by side, one per player.
func _build_split_screen() -> Array[SubViewport]:
	var bg := ColorRect.new()
	bg.color = Color("0b0a0f")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var box := HBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 4)
	add_child(box)

	var views: Array[SubViewport] = []
	for i in PLAYERS.size():
		var holder := SubViewportContainer.new()
		holder.stretch = true
		holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.add_child(holder)
		var view := SubViewport.new()
		view.own_world_3d = true
		view.msaa_3d = Viewport.MSAA_2X
		view.canvas_item_default_texture_filter = (
			Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
		)
		holder.add_child(view)
		views.append(view)
	return views


## Player `i`'s rig in the world, and the camera and HUD of their half of the screen.
func _add_player(i: int, view: SubViewport) -> void:
	var setup := PLAYERS[i]
	var r := Rig.new()
	r.prefix = setup["prefix"]
	r.label = setup["label"]
	r.action_key = setup["key"]
	r.assist_key = setup["assist"]
	r.body_color = setup["color"]
	r.game = self
	r.world = world
	var col: int = setup["col"]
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
	view.add_child(cam)
	cam.position = r.position
	cam.reset_smoothing()
	cams.append(cam)

	var mine := MineView.new()
	mine.game = self
	mine.rig = r
	mine.tracker = cam
	view.add_child(mine)
	mine_views.append(mine)

	var layer := CanvasLayer.new()
	view.add_child(layer)
	var hud := Hud.new()
	hud.rig = r
	hud.game = self
	hud.cam = cam
	layer.add_child(hud)
	huds.append(hud)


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
	# Esc and P open the pause menu (PauseMenu), which saves before quitting.
	match key.physical_keycode:
		KEY_EQUAL, KEY_KP_ADD:
			set_zoom(zoom + ZOOM_STEP)
		KEY_MINUS, KEY_KP_SUBTRACT:
			set_zoom(zoom - ZOOM_STEP)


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
		SaveGame.restore(self, _pending_save)
		_pending_save = {}
		# The rigs poll the same actions later this physics tick. Keep them
		# frozen until it ends so Continue can't also fire a charge or call a tow.
		set_deferred(&"awaiting_choice", false)
	elif Input.is_action_just_pressed("new_run"):
		# A fresh run is already waiting behind the prompt.
		awaiting_choice = false
		_pending_save = {}
		SaveGame.erase(save_path)


func set_zoom(z: float) -> void:
	zoom = clampf(z, ZOOM_MIN, ZOOM_MAX)
	for cam in cams:
		cam.zoom = Vector2(zoom, zoom)


## The other player's rig.
func partner(r: Rig) -> Rig:
	return rigs[1] if r == rigs[0] else rigs[0]


## The rig that has earned more for the team, or null while they are level.
func top_earner() -> Rig:
	if rigs[0].earned == rigs[1].earned:
		return null
	return rigs[0] if rigs[0].earned > rigs[1].earned else rigs[1]


func say_all(text: String, secs := 3.0) -> void:
	for r in rigs:
		r.say(text, secs)


## True once the team's Sync level has unlocked `perk` and, for every perk but
## Recall, the rigs are linked right now.
func perk_active(perk: int, needs_link := true) -> bool:
	return sync_level >= perk and (linked or not needs_link)


func has_relic(id: String) -> bool:
	return relics.has(id)


## Rigs hold still during a level change, while the end screen is up and
## while the Continue prompt waits for an answer.
func frozen() -> bool:
	return transition > 0.0 or show_end or awaiting_choice


## Shows a title card across both screens.
func show_card(title: String, sub: String, secs := 4.0) -> void:
	card_title = title
	card_sub = sub
	card_t = secs


## Screen shake for whichever players are near `pos`.
func shake(pos: Vector2, power: float) -> void:
	for i in rigs.size():
		var d := rigs[i].position.distance_to(pos)
		if d < SHAKE_RANGE:
			shake_amt[i] = maxf(shake_amt[i], power * (1.0 - d / SHAKE_RANGE))


## Screen shake on `r`'s own screen only, for what its drill and tracks feel.
func shake_rig(r: Rig, power: float) -> void:
	var i := rigs.find(r)
	if i >= 0:
		shake_amt[i] = maxf(shake_amt[i], power)


## Black-out amount for the level change, 0..1..0.
func fade() -> float:
	return clampf(1.0 - absf(transition - 1.0), 0.0, 1.0) if transition > 0.0 else 0.0


## Depth of a world position in metres, counted through the levels above this one.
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
	_follow_rigs(dt)
	_update_transition(dt)
	_age_pings(dt)
	_update_tallies(dt)
	_count_bank(dt)
	_check_goal()
	if _shot != null:
		await _shot.tick()


## Keeps each camera on its rig as drawn this frame, shaking if something blew up.
func _follow_rigs(dt: float) -> void:
	for i in rigs.size():
		cams[i].position = rigs[i].visual_position() + CAM_LEAD
		cams[i].offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake_amt[i]
		shake_amt[i] = move_toward(shake_amt[i], 0.0, dt * 28.0)


## Runs the level change: fade out, swap the level behind the black, fade in.
func _update_transition(dt: float) -> void:
	if transition <= 0.0:
		return
	transition += dt / LEVEL_FADE
	if transition >= 1.0 and not _swapped:
		_swapped = true
		load_level(level + 1)
	if transition >= 2.0:
		transition = 0.0


## The end screen stays up until someone dismisses it to keep digging.
func _update_end_screen(dt: float) -> void:
	if not show_end:
		return
	end_t += dt
	if (
		end_t > 2.5
		and (Input.is_action_just_pressed("p1_action") or Input.is_action_just_pressed("p2_action"))
	):
		# Like Continue: the rigs stay frozen until this tick ends.
		set_deferred(&"show_end", false)


func _age_pings(dt: float) -> void:
	for key: String in pings.keys():
		var pg := pings[key]
		pg.t -= dt
		if pg.t <= 0.0:
			pings.erase(key)


## Announces the banking goal the first time the team reaches it.
func _check_goal() -> void:
	if bank < GOAL or won:
		return
	won = true
	if level == 0 and not core_recovered:
		say_all("$%s banked! Now find the Ancient Core at the bottom." % fmt(GOAL), 5.0)
	else:
		say_all("$%s banked!" % fmt(GOAL), 4.0)


func _physics_process(dt: float) -> void:
	if rigs.size() < 2:
		return
	if awaiting_choice:
		_process_choice()  # on the physics tick, like the rigs read their keys
		return
	_update_end_screen(dt)
	_update_link(dt)
	_share_fuel(dt)
	for r in rigs:
		var row := world.row_offset + world.cell_of(r.position).y
		if r.state != Rig.State.DOWNED and row > deepest_row:
			_on_depth(row)

	_check_vaults()
	_update_boulders(dt)
	_update_crumbling(dt)
	_update_magma(dt)
	_update_gate(dt)


## Works out whether the rigs are linked, and runs what depends on it: the
## burst timer, and the Sync charge that builds while linked and drains apart.
func _update_link(dt: float) -> void:
	var a := rigs[0]
	var b := rigs[1]
	linked = (
		a.state != Rig.State.DOWNED
		and b.state != Rig.State.DOWNED
		and a.distance_to_rig(b) <= link_range()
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


## Fuel Link: fuel flows from the fuller tank to the emptier one.
func _share_fuel(dt: float) -> void:
	if not perk_active(PERK_FUEL_LINK):
		return
	var a := rigs[0]
	var b := rigs[1]
	var a_full := a.fuel / a.max_fuel()
	var b_full := b.fuel / b.max_fuel()
	if absf(a_full - b_full) <= 0.04:  # close enough: don't trickle back and forth
		return
	var from := a if a_full > b_full else b
	var to := b if a_full > b_full else a
	var amt := minf(FUEL_SHARE_RATE * dt, to.max_fuel() - to.fuel)
	from.fuel -= amt
	to.fuel += amt


## The team has a new deepest row: announce whatever that unlocks at the depot.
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


## Announces a vault when a rig first comes near, and opens it while both of
## its switches are held.
func _check_vaults() -> void:
	for v in world.vaults:
		if v.open:
			continue
		if not v.seen:
			for r in rigs:
				if r.world == world and r.position.distance_to(v.center) < 9.0 * World.TILE:
					v.seen = true
					say_all(
						(
							"Sealed vault found at %d m! Both rigs must stand on its glowing switches."
							% [v.y0 * World.METERS_PER_TILE]
						),
						4.0
					)
					break
		if switches_held(v.switches) == 2:
			open_vault(v)


## The rig standing on switch tile `sw`, or null.
func switch_occupant(sw: Vector2i) -> Rig:
	for r in rigs:
		if (
			r.state != Rig.State.DOWNED
			and r.on_floor
			and r.world == world
			and world.cell_of(r.position) == sw + Vector2i.UP
		):
			return r
	return null


## How many of these switch tiles have a rig standing on them.
func switches_held(switches: Array[Vector2i]) -> int:
	var held := 0
	for sw in switches:
		if switch_occupant(sw) != null:
			held += 1
	return held


## Both switches are held: the walls go, and the vault becomes a lift station.
func open_vault(v: World.Vault) -> void:
	v.open = true
	for c in world.vault_walls(v):
		world.set_tile(c, World.AIR)
		world.fx.burst(world.cell_center(c), Color("72efdd"), 6, 160.0)
	world.set_tile(v.lift, World.LIFT)
	world.set_tile(v.lift + Vector2i.UP, World.AIR)
	add_lift(v)
	world.fx.ring(v.center, Color("72efdd"), 150.0)
	shake(v.center, 6.0)
	stats.vaults += 1
	add_xp(40)
	if v.core:
		say_all("The CORE VAULT is open! Haul the Ancient Core to the depot - together.", 5.0)
	elif v.arena:
		say_all("The gate grinds open. Something below is waiting.  Lift station online.", 5.0)
	else:
		say_all("Vault opened! Treasure, a relic, and a lift station to the depot.  +40 sync", 4.5)


## An opened vault's lift station joins the depot's list of stops.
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


## Adds to the Sync charge, announcing the moment it fills.
func add_charge(amount: float) -> void:
	if sync_level < PERK_BURST or burst_t > 0.0:
		return
	var was_full := sync_charge >= CHARGE_MAX
	sync_charge = minf(sync_charge + amount, CHARGE_MAX)
	if sync_charge >= CHARGE_MAX and not was_full:
		say_all("SYNC BURST READY - both hold your assist key!", 3.5)
		for r in rigs:
			r.world.fx.ring(r.position, Color("ffd166"), 60.0)


## Both players held assist together with a full charge: 8 seconds where both
## drills run at double speed, nothing burns fuel and hits land at half strength.
func sync_burst() -> void:
	burst_t = BURST_TIME
	sync_charge = 0.0
	for r in rigs:
		r.assist_armed = false
		r.world.fx.ring(r.position, Color("ffd166"), 140.0)
		r.world.fx.burst(r.position, Color("ffd166"), 30, 260.0)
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
		r.world.fx.text(r.position + Vector2(0, -44), "TANDEM x%d" % tandem_streak, Color("e0aaff"))


## Guardian Link: the partner's hull takes the hit that would have downed `r`.
func guardian_save(r: Rig) -> bool:
	var p := partner(r)
	if not perk_active(PERK_GUARDIAN) or guardian_cd > 0.0 or p.state == Rig.State.DOWNED:
		return false
	guardian_cd = GUARDIAN_COOLDOWN
	r.hull = r.max_hull() * GUARDIAN_SAVE
	p.hull = maxf(1.0, p.hull - p.max_hull() * GUARDIAN_COST)
	r.world.fx.ring(r.position, Color("80ed99"), 90.0)
	r.world.fx.burst(r.position, Color("80ed99"), 24, 220.0)
	r.say("Guardian Link! %s took the hit for you." % p.label, 3.0)
	p.say("Guardian Link: you shielded %s." % r.label, 3.0)
	return true


## Awards Sync XP, announcing each new Sync level and its perk.
func add_xp(amount: int) -> void:
	sync_xp += amount
	while sync_level < SYNC_XP.size() - 1 and sync_xp >= SYNC_XP[sync_level + 1]:
		sync_level += 1
		var perk := PERKS[sync_level]
		say_all("SYNC LEVEL %d - %s: %s" % [sync_level, perk["name"], perk["effect"]], 4.5)
		for r in rigs:
			r.world.fx.burst(r.position, Color("c77dff"), 30, 200.0)
		sfx.play("level")


## `helper` gets `downed` back on its tracks and gives it some of its own fuel.
func rescue(helper: Rig, downed: Rig) -> void:
	var give := helper.fuel * 0.3
	helper.fuel -= give
	downed.revive(maxf(give, 10.0))
	helper.say("You revived %s! (gave %d fuel)  +25 sync" % [downed.label, int(give)], 3.0)
	downed.say("%s got you back up!" % helper.label, 3.0)
	downed.world.fx.burst(downed.position, Color("80ed99"), 30, 180.0)
	downed.world.fx.ring(downed.position, Color("80ed99"), 70.0)
	sfx.play("revive")
	stats.rescues += 1
	add_xp(25)


## Drops a marker at `r` for its partner, worded for what `r` is doing: down,
## standing on a vault switch, next to ore, or none of those.
func ping(r: Rig) -> void:
	var text := "Over here!"
	if r.state == Rig.State.DOWNED:
		text = "Help!"
	else:
		var c := world.cell_of(r.position)
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				if world.is_ore(r.world.get_tile(c + Vector2i(dx, dy))):
					text = "Ore here!"
		for v in world.vaults:
			if not v.open:
				for sw in v.switches:
					if r.world == world and (sw + Vector2i.UP) == c:
						text = "On a switch - come help!"
	pings[r.label] = Ping.new(r.position, text, r.body_color)
	pings[r.label].seam = r.world.seam
	partner(r).say("%s: %s" % [r.label, text], 2.5)


# --- economy -------------------------------------------------------------------


## Posts a new depot order, for one of the two deepest ores the team could have
## reached by now. Deeper ores pay a bigger bonus.
func new_contract() -> void:
	var options: Array[int] = []
	var bands := world.ore_bands()
	for band: Array in bands:
		var ore: int = band[0]
		var top_row: int = band[1]
		if top_row <= deepest_row - world.row_offset + 15:
			options.append(ore)
	if options.is_empty():
		options.append(bands[0][0])
	var pick := options[maxi(0, options.size() - 1 - _rng.randi_range(0, 1))]
	# How far down the list of ores this one is; the Hollow's follow the Crust's six.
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


## A rig on the depot pad sells everything it carries: its ore goes into the
## bank and counts toward the order, and the Core, if it has it, comes home.
func sell_cargo(r: Rig) -> void:
	var total := 0
	var tally_cargo: Array[int] = []
	tally_cargo.assign(r.cargo)
	for t in r.cargo:
		total += World.VALUE[t]
		if t == contract.ore:
			contract.have = mini(contract.have + 1, contract.need)
	var n := r.cargo.size()
	r.cargo.clear()
	var vein := r.vein_bonus
	r.vein_bonus = 0
	var bonus := int(total * PAYDAY_BONUS) if perk_active(PERK_PAYDAY) else 0
	# Only ore hauled up by hand earns the anchor bonus: a lift ride risks nothing.
	var by_lift := r.lift_freight
	r.lift_freight = false
	var anchor := anchor_bonus(r) if n > 0 and not by_lift else 0.0
	var anchor_pct := roundi(anchor * 100.0)
	total += bonus + int(total * anchor) + vein
	if n > 0:
		_pay(r, total)
		_start_tally(r, tally_cargo, total)
		var note := _sale_note(r, anchor_pct, bonus, by_lift)
		if vein > 0:
			note += "  vein +$%s" % fmt(vein)
		r.say("Sold %d ore for $%s%s" % [n, fmt(total), note])
		if anchor_pct > 0:
			partner(r).say("%s sold on your anchor: +%d%%" % [r.label, anchor_pct], 2.5)
		_teach_anchor_once(r)
	if contract.have >= contract.need:
		_fill_contract(r)
	if r.carrying_core:
		_deliver_core(r)


## Counts a sale out on the pad: the hold's ore split into at most TALLY_TICKS
## pops, the bonuses landing on the last one, then the total.
func _start_tally(r: Rig, sold: Array[int], total: int) -> void:
	var tally := Tally.new(r, total)
	var n := sold.size()
	var groups := mini(n, TALLY_TICKS)
	var paid := 0
	for g in groups:
		var from := floori(float(g * n) / groups)
		var amount := 0
		for k in range(from, floori(float((g + 1) * n) / groups)):
			amount += World.VALUE[sold[k]]
		tally.pops.append(amount)
		tally.colors.append(World.GEM_COLOR[sold[from]])
		paid += amount
	tally.pops[groups - 1] += total - paid
	_tallies.append(tally)


func _update_tallies(dt: float) -> void:
	for k in range(_tallies.size() - 1, -1, -1):
		var tally := _tallies[k]
		tally.t -= dt
		if tally.t > 0.0:
			continue
		var r := tally.rig
		var fx := r.world.fx
		if tally.i < tally.pops.size():
			# Fanned left to right and stepped in height, so the pops read as a count.
			var along := float(tally.i) / maxf(tally.pops.size() - 1, 1.0)
			var spread := Vector2(lerpf(-48.0, 48.0, along), -26.0 - (tally.i % 2) * 14.0)
			fx.text(r.position + spread, "+$" + fmt(tally.pops[tally.i]), tally.colors[tally.i])
			fx.sparkle(r.position + spread * 0.5, tally.colors[tally.i], 2)
			sfx.play("coin", r.label, pow(2.0, tally.i / 12.0), -8.0)
			tally.i += 1
			tally.t = TALLY_GAP
			continue
		var gold := Color("ffd166")
		fx.text(r.position + Vector2(0, -70), "+$" + fmt(tally.total), gold)
		fx.ring(r.position, gold, 40.0 + minf(tally.total / 40.0, 90.0))
		fx.burst(r.position, gold, 10 + mini(floori(tally.total / 100.0), 20), 180.0)
		sfx.play("coin", r.label, pow(2.0, tally.pops.size() / 12.0), 0.0)
		shake_rig(r, minf(2.0 + tally.total / 400.0, 6.0))
		_tallies.remove_at(k)


## Lets the shown bank catch up with the real one: quickly, but you see it climb.
func _count_bank(dt: float) -> void:
	if bank_shown >= bank:
		bank_shown = bank
		return
	var gap := bank - bank_shown
	bank_shown = minf(bank, bank_shown + maxf(gap * BANK_COUNT_RATE, 60.0) * dt)


## What a sale's message adds after the price: the anchor bonus, Twin Payday, or why a
## lift load missed out on the anchor.
func _sale_note(r: Rig, anchor_pct: int, payday_bonus: int, by_lift: bool) -> String:
	if anchor_pct > 0:
		return " (Anchor +%d%%!)" % anchor_pct
	if payday_bonus > 0:
		return " (Twin Payday!)"
	if by_lift and anchor_bonus(r) > 0.0:
		return " (no anchor bonus by lift)"
	return ""


## Explains the anchor bonus once, at the first sale after the team has been deep
## enough to use it.
func _teach_anchor_once(r: Rig) -> void:
	var been_deep := deepest_row * World.METERS_PER_TILE >= ANCHOR_STEP_M
	if not been_deep or anchor_hint_shown or r.carrying_core:
		return
	anchor_hint_shown = true
	show_card(
		"ANCHOR BONUS",
		(
			"Haul ore up by hand while your partner holds deep: +%d%% per %d m they're at."
			% [roundi(ANCHOR_PER_STEP * 100.0), ANCHOR_STEP_M]
		),
		6.0
	)


## Banks money that `r` earned, and counts it toward that player's own tally.
func _pay(r: Rig, amount: int) -> void:
	bank += amount
	stats.income += amount
	r.earned += amount


func _fill_contract(r: Rig) -> void:
	_pay(r, contract.reward)
	contracts_done += 1
	add_xp(15)
	say_all("Order filled! +$%s  +15 sync" % fmt(contract.reward), 3.0)
	new_contract()


## The Core is home: its bounty is the team's (no one player earned it), the
## magma drains away and the Gate wakes.
func _deliver_core(r: Rig) -> void:
	r.carrying_core = false
	core_recovered = true
	bank += CORE_BONUS
	stats.income += CORE_BONUS
	magma_active = false
	add_xp(100)
	say_all(
		"THE ANCIENT CORE IS HOME!  +$%s   It hums... and the old Gate answers." % fmt(CORE_BONUS),
		8.0
	)
	show_card("THE GATE IS AWAKE", "Both rigs: stand on its pads to descend into the Hollow.", 7.0)
	for rr in rigs:
		rr.world.fx.burst(rr.position, Color("ff9e00"), 60, 300.0)
	r.world.fx.ring(r.position, Color("ff9e00"), 220.0)


## Lifting the Core wakes the planet: magma starts climbing the shaft.
func core_taken(r: Rig) -> void:
	say_all("%s has the Ancient Core! It's too heavy to lift alone - stay linked." % r.label, 5.0)
	if not magma_active:
		magma_active = true
		magma_y = (world.h + MAGMA_HEAD_START) * World.TILE
		magma_speed = MAGMA_SPEED
		show_card("THE PLANET WAKES", "Magma is rising. Get the Core to the surface!", 5.0)
		shake(r.position, 14.0)


## The rig carrying the Core was towed: it sinks back into its vault and the
## magma drains away, so the team can try again.
func core_lost(_r: Rig) -> void:
	world.set_tile(world.core_home, World.CORE)
	magma_active = false
	say_all("The Ancient Core slipped back into its vault... and the magma sinks away.", 4.5)


## The depot shop as `r` sees it: services, upgrades, the heat shield, blast
## charges, and a ride down to every lift station.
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
			items.append(
				MenuItem.new(
					"up:" + key,
					"%s  Mk%d > Mk%d" % [part, lv + 1, lv + 2],
					Rig.TIER_COST[lv + 1],
					_depth_lock(Rig.TIER_DEPTH[lv + 1])
				)
			)
	if r.heat_shield:
		items.append(MenuItem.new("shield", "Heat shield (fitted)", -1))
	else:
		items.append(MenuItem.new("shield", "Heat shield", SHIELD_PRICE, _depth_lock(SHIELD_DEPTH)))
	items.append(MenuItem.new("charge", "Blast charge  (have %d)" % r.charges, CHARGE_PRICE))
	for i in lifts.size():
		items.append(MenuItem.new("lift:%d" % i, "Ride the lift down to %s" % lifts[i].name, 0))
	return items


## "" once the team has dug `row` rows deep, else the depth it still has to reach.
func _depth_lock(row: int) -> String:
	return "" if deepest_row >= row else "%d m" % (row * World.METERS_PER_TILE)


## `r` picks line `idx` of its depot menu.
func buy(r: Rig, idx: int) -> void:
	var items := menu_items(r)
	if idx < 0 or idx >= items.size():
		return
	var it := items[idx]
	if it.lock != "":
		r.say("Reach %s to unlock this." % it.lock)
	elif it.id.begins_with("lift:"):
		ride_lift_down(r, int(it.id.trim_prefix("lift:")))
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
		var key := id.trim_prefix("up:")
		bank -= cost
		var old_fuel := r.max_fuel()
		var old_hull := r.max_hull()
		r.levels[key] += 1
		r.fuel += r.max_fuel() - old_fuel
		r.hull += r.max_hull() - old_hull
		r.say("%s upgraded to Mk%d!" % [Rig.UPGRADE_LABEL[key], r.levels[key] + 1])
		r.world.fx.ring(r.position, r.body_color, 60.0)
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


## From the depot menu: down to lift station `idx`.
func ride_lift_down(r: Rig, idx: int) -> void:
	if idx < 0 or idx >= lifts.size():
		return
	var cell := lifts[idx].cell
	r.world.fx.burst(r.position, Color("80ed99"), 20, 180.0)
	if world.get_tile(cell + Vector2i.UP) != World.AIR:
		world.set_tile(cell + Vector2i.UP, World.AIR)  # the cage shoves fallen rock aside
	r.teleport(world.cell_center(cell + Vector2i.UP))
	r.velocity = Vector2.ZERO
	r.state = Rig.State.NORMAL
	r.say("Lift: down to %s" % lifts[idx].name, 2.0)
	r.world.fx.ring(r.position, Color("80ed99"), 60.0)


## From a lift pad: up to the depot.
func ride_lift_up(r: Rig) -> void:
	if r.carrying_core:
		r.say("The Core is too unstable for the lift. Haul it up by hand!", 2.5)
		return
	r.world.fx.burst(r.position, Color("80ed99"), 20, 180.0)
	r.lift_freight = not r.cargo.is_empty()
	r.teleport(r.tow_pos)
	r.velocity = Vector2.ZERO
	r.say("Lift: up to the depot", 2.0)
	r.world.fx.ring(r.position, Color("80ed99"), 60.0)


## `r` drilled out the relic at `cell`: the whole team gets its boon.
func relic_found(r: Rig, cell: Vector2i) -> void:
	var id: String = world.relics.get(cell, "")
	world.relics.erase(cell)
	if id == "" or relics.has(id):
		return
	relics.append(id)
	var info := RELICS[id]
	var relic_name: String = info["name"]
	var effect: String = info["effect"]
	var col: Color = info["color"]
	add_xp(30)
	say_all("RELIC - %s: %s  +30 sync" % [relic_name, effect], 5.0)
	show_card(relic_name.to_upper(), "%s found a relic: %s." % [r.label, effect], 4.0)
	r.world.fx.ring(r.position, col, 120.0)
	for rr in rigs:
		rr.world.fx.burst(rr.position, col, 30, 220.0)


# --- falling boulders & crumbling rock ----------------------------------------------


## A boulder with the tile under it gone starts to wobble.
func _on_tile_cleared(c: Vector2i, slice: World) -> void:
	var up := c + Vector2i.UP
	if slice.get_tile(up) != World.BOULDER:
		return
	for b in boulders:
		if b.seam == slice.seam and b.cell == up and not b.falling:
			return
	boulders.append(Boulder.new(up, world.cell_center(up), BOULDER_DELAY, slice.seam))


func _update_boulders(dt: float) -> void:
	var i := 0
	while i < boulders.size():
		var b := boulders[i]
		var done := _drop_boulder(b, dt) if b.falling else _wobble_boulder(b, dt)
		if done:
			boulders.remove_at(i)
		else:
			i += 1


## Counts down an undermined boulder's wobble, then lets it go. True when the
## boulder needs no more watching.
func _wobble_boulder(b: Boulder, dt: float) -> bool:
	var slice := seams[b.seam]
	b.t -= dt
	if b.t > 0.0:
		return false
	if (
		slice.get_tile(b.cell) != World.BOULDER
		or slice.get_tile(b.cell + Vector2i.DOWN) != World.AIR
	):
		return true  # blasted away, or something slid in under it
	b.falling = true
	slice.set_tile(b.cell, World.AIR)
	return false


## Moves a falling boulder one tick, crushing any rig in its way. True once it
## has landed.
func _drop_boulder(b: Boulder, dt: float) -> bool:
	var slice := seams[b.seam]
	b.prev_pos = b.pos
	b.vy = minf(b.vy + Rig.GRAVITY * dt, BOULDER_MAX_FALL)
	b.pos.y += b.vy * dt
	var pos := b.pos
	for r in rigs:
		if (
			r.world == slice
			and not b.hit.has(r)
			and absf(r.position.x - pos.x) < 24.0
			and absf(r.position.y - pos.y) < 26.0
		):
			b.hit.append(r)
			r.damage(BOULDER_DAMAGE, "Crushed by a boulder!")
			shake(pos, 8.0)
	var cell := slice.cell_of(pos)
	if not slice.is_solid_cell(cell + Vector2i.DOWN) or pos.y < slice.cell_center(cell).y:
		return false
	# It shatters rather than bury a rig or block a lift pad.
	var shatters := slice.get_tile(cell + Vector2i.DOWN) == World.LIFT
	for r in rigs:
		if r.world == slice and slice.cell_of(r.position) == cell:
			shatters = true
	slice.fx.burst(slice.cell_center(cell), Color("9a928a"), 14, 200.0)
	shake(pos, 5.0)
	if not shatters and slice.get_tile(cell) == World.AIR:
		slice.set_tile(cell, World.BOULDER)
	return true


## A rig's weight starts crumbling rock breaking up; the collapse spreads
## through every touching crumbling tile.
func crumble(c: Vector2i, seam := 0, delay := CRUMBLE_DELAY) -> void:
	var key := Vector3i(c.x, c.y, seam)
	if seams[seam].get_tile(c) == World.CRUMBLE and not crumbling.has(key):
		crumbling[key] = delay


func _update_crumbling(dt: float) -> void:
	for key: Vector3i in crumbling.keys():
		crumbling[key] -= dt
		if crumbling[key] > 0.0:
			continue
		crumbling.erase(key)
		var slice := seams[key.z]
		var c := Vector2i(key.x, key.y)
		if slice.get_tile(c) != World.CRUMBLE:
			continue
		slice.set_tile(c, World.AIR)
		slice.fx.burst(slice.cell_center(c), World.BASE_COLOR[World.CRUMBLE], 10, 150.0)
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			crumble(c + d, key.z, 0.12)


# --- the awakening: rising magma ----------------------------------------------------


## Raises the magma while the Core is out of its vault, burning any rig it
## reaches. Asleep, it sinks out of sight below the level.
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
				r.world.fx.burst(r.position, Color("ffb703"), 2, 160.0)


## The magma surface as drawn this frame, between its last two physics ticks.
func magma_visual_y() -> float:
	# A jump (a level reset, the drain after the Core comes home) shows at once.
	if not is_physics_interpolated_and_enabled() or absf(magma_y - _magma_prev_y) > 200.0:
		return magma_y
	return lerpf(_magma_prev_y, magma_y, Engine.get_physics_interpolation_fraction())


func magma_visible() -> bool:
	return magma_y < (world.h + 3.0) * World.TILE


# --- the Gate & level change ----------------------------------------------------------


## The Gate works once the Core is home, and only on the Crust.
func gate_open() -> bool:
	return level == 0 and core_recovered and transition == 0.0


## Charges the Gate while both rigs stand on its pads; fully charged, they descend.
func _update_gate(dt: float) -> void:
	if not gate_open():
		gate_charge = 0.0
		return
	var both_on := switches_held(world.gate_pads) == 2
	gate_charge = clampf(gate_charge + (dt if both_on else -dt * 2.0) / GATE_HOLD, 0.0, 1.0)
	if both_on and randf() < 0.4:
		world.fx.burst(
			gate_center() + Vector2(randf_range(-40, 40), randf_range(-70, 0)),
			Color("c77dff"),
			1,
			80.0
		)
	if gate_charge >= 1.0:
		descend()


## Starts the level change down to the next level.
func descend() -> void:
	if transition > 0.0 or level >= World.LEVELS.size() - 1:
		return
	save_now()  # saving is off until the change is over, and a player may quit before then
	transition = 0.001
	_swapped = false
	for r in rigs:
		r.world.fx.burst(r.position, Color("c77dff"), 40, 260.0)
	shake(gate_center(), 12.0)


## Swaps the world for level `lvl` and drops both rigs in at its surface.
func load_level(lvl: int) -> void:
	level = lvl
	world.generate(level_seed(lvl), lvl)
	generate_seams()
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
	magma_y = MAGMA_ASLEEP
	magma_speed = MAGMA_SPEED
	gate_charge = 0.0
	_apply_cam_limits()
	if warden != null:
		warden.queue_free()
		warden = null
	if world.has_arena():
		warden = Warden.new()
		warden.game = self
		world.add_child(warden)


## Puts the cameras on their rigs at once, after a jump they shouldn't glide across.
func snap_cameras() -> void:
	for i in rigs.size():
		cams[i].position = rigs[i].position + CAM_LEAD
		cams[i].reset_smoothing()


## The run is won: pay the bounty and bring up the end screen.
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
		r.world.fx.burst(r.position, Color("ffd166"), 60, 300.0)


## Final-screen title, by how fast the run was.
func rank() -> String:
	var mins := stats.time / 60.0
	if mins < 45.0:
		return "LEGENDARY TWIN BORE"
	if mins < 80.0:
		return "MASTER DRILLERS"
	return "DEEP DELVERS"


## Feedback when a rig drills through a tile: a flash, flying chunks, glints
## for ore, a shake of that player's screen and a crunch.
func tile_broken(r: Rig, cell: Vector2i, t: int) -> void:
	var center := world.cell_center(cell)
	var base := World.BASE_COLOR[t]
	r.world.fx.flash(Rect2(Vector2(cell) * World.TILE, Vector2(World.TILE, World.TILE)))
	r.world.fx.chunks(center, base, 7)
	r.world.fx.burst(center, base.lightened(0.2), 8, 150.0)
	if world.is_ore(t):
		r.world.fx.sparkle(center, World.GEM_COLOR[t], 6)
	shake_rig(r, 2.5 + world.hardness(t) * 0.6)
	sfx.play("break", r.label, randf_range(0.9, 1.15) - world.hardness(t) * 0.05, -3.0)


## A blast charge: clears the 3x3 around `center`, scoops its ore into `by`'s
## cargo, hurts the partner if they are close and sets off any gas it touches.
func explode(center: Vector2i, by: Rig) -> void:
	var slice := by.world
	var origin := slice.cell_center(center)
	slice.fx.burst(origin, Color("ffb703"), 40, 260.0)
	slice.fx.burst(origin, Color("fb5607"), 20, 160.0)
	slice.fx.ring(origin, Color("ffd166"), 64.0)
	shake(origin, 9.0)
	sfx.play("boom", by.label)
	if warden != null and slice == world:
		warden.blast_hit(origin, by)
	var gas: Array[Vector2i] = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var c := center + Vector2i(dx, dy)
			var t := slice.get_tile(c)
			if not slice.is_blastable(t):
				continue
			if t == World.GAS:
				gas.append(c)
				continue
			if slice.is_ore(t) and by.cargo.size() < by.cargo_cap():
				by.cargo.append(t)
			slice.set_tile(c, World.AIR)
			slice.fx.burst(slice.cell_center(c), World.BASE_COLOR[t], 6, 180.0)
	for r in rigs:
		if r.world == slice and r != by and r.position.distance_to(origin) < 56.0:
			r.damage(20.0, "Caught in %s's blast!" % by.label)
	for c in gas:
		if slice.get_tile(c) == World.GAS:
			gas_blast(c, slice)


## Ignites a gas pocket: every connected gas cell bursts, flattening the
## 3x3 around it (ore included) and hurting nearby rigs.
func gas_blast(start: Vector2i, slice: World) -> void:
	sfx.play("boom", "", 0.8)
	var queue: Array[Vector2i] = [start]
	var seen := {start: true}
	var centers: Array[Vector2] = []
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		centers.append(slice.cell_center(c))
		slice.fx.burst(slice.cell_center(c), Color("b5e48c"), 18, 240.0)
		slice.fx.burst(slice.cell_center(c), Color("ffb703"), 10, 160.0)
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var n := c + Vector2i(dx, dy)
				var t := slice.get_tile(n)
				if t == World.GAS and not seen.has(n):
					seen[n] = true
					queue.append(n)
				if slice.is_blastable(t):
					slice.set_tile(n, World.AIR)
	shake(slice.cell_center(start), 11.0)
	slice.fx.ring(slice.cell_center(start), Color("b5e48c"), 80.0)
	for r in rigs:
		for p in centers:
			if r.world == slice and r.position.distance_to(p) < 60.0:
				r.damage(22.0, "Gas explosion!")
				break


## An amount with thousands separators: 1234567 → "1,234,567".
static func fmt(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
