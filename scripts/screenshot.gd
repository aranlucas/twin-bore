class_name Screenshot
extends RefCounted
## Screenshot mode: stages a scene, lets it settle and saves the window as a PNG.
##   godot --path . --fixed-fps 60 -- --shot=out.png [--scene=NAME] [--tiers=A,B]
## Scenes: dig (default), pause (dig behind the pause menu), sync, surface, seams, haul,
## magma, gate, arrival, hollow, boss, stun, end, vein (P1 drilling a run of ore
## while P2's hold is counted out on the depot pad), and upgrades /
## upgrades-fly / upgrades-shaft: a close-up of both rigs (in the open,
## thrusting, or boxed into one tile with P2 drilling down), with every part
## at the levels given by --tiers=A,B (default 0,5).

const STAGE_FRAME := 2  # the scene is set up once the game has drawn a frame
const SHOT_FRAME := 110  # and photographed once particles and cameras have settled

var game: Game
var path := ""
var scene := "dig"
## Upgrade level of every part, per rig, in the "upgrades" scenes.
var tiers: Array[int] = [0, 5]

var _frame := 0
var _taken := false


## The screenshot the command line asks for, or null if it doesn't ask for one.
static func from_args(p_game: Game) -> Screenshot:
	var shot := Screenshot.new()
	shot.game = p_game
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot.path = a.trim_prefix("--shot=")
		elif a.begins_with("--scene="):
			shot.scene = a.trim_prefix("--scene=")
		elif a.begins_with("--tiers="):
			var parts := a.trim_prefix("--tiers=").split(",")
			shot.tiers = [parts[0].to_int(), parts[parts.size() - 1].to_int()]
	return shot if shot.path != "" else null


## Called by the game once a frame: stages the scene, plays the few inputs some
## scenes need, then saves the picture and quits.
func tick() -> void:
	_frame += 1
	var p1 := game.rigs[0]
	var p2 := game.rigs[1]
	if _frame == STAGE_FRAME:
		_stage()
	if scene == "dig" or scene == "pause":
		if _frame == 40:
			p1.go_down("Out of fuel!")
			p1.fuel = 0.0
		if _frame == 60:
			Input.action_press("p2_assist")
		if _frame == 62:
			Input.action_release("p2_assist")
		if _frame == 70:
			p2.position = p1.position + Vector2(40, 0)  # near, rescue ring filling
	if scene == "vein":
		if _frame == 30:
			Input.action_press("p1_down")
		if _frame == 60:
			p2.cargo.assign(
				(
					[World.RUSTITE, World.RUSTITE, World.BLUECAP, World.BLUECAP, World.SUNSTONE]
					+ [World.SUNSTONE, World.GLIMMER, World.BLUECAP]
				)
			)
			p2.vein_bonus = 64
	if scene == "upgrades-shaft" and _frame == 100:
		Input.action_press("p2_down")
	if scene == "upgrades-fly" and _frame == 96:
		Input.action_press("p1_up")
		Input.action_press("p2_up")
	if _frame >= SHOT_FRAME and not _taken:
		_taken = true
		if scene == "pause":
			game.pause_menu.toggle()  # pausing stops these ticks, so shoot this frame
		await RenderingServer.frame_post_draw
		game.get_viewport().get_texture().get_image().save_png(path)
		var tree := game.get_tree()
		game.queue_free()
		tree.create_timer(0.15).timeout.connect(tree.quit)


func _stage() -> void:
	game.elapsed = 20.0  # past the opening title card
	game.card_t = 0.0
	game.sync_xp = 80
	game.sync_level = 2
	game.deepest_row = 60
	if scene in ["dig", "pause", "sync"] or scene.begins_with("upgrades"):
		_stage_pocket()
		return
	match scene:
		"haul":
			_stage_haul()
		"vein":
			_stage_vein()
		"seams":
			_stage_seams()
		"surface":
			_stage_surface()
		"magma":
			_stage_magma()
		"gate":
			_stage_gate()
		"arrival", "hollow", "boss", "stun", "end":
			_stage_hollow_scene()
	for r in game.rigs:
		r.velocity = Vector2.ZERO
	_snap_cameras()


func _snap_cameras() -> void:
	for i in game.rigs.size():
		game.cams[i].position = game.rigs[i].position
		game.cams[i].reset_smoothing()


## Opens a two-high tunnel, `half` tiles to either side of `c`.
func _dig_room(c: Vector2i, half: int) -> void:
	for dx in range(-half, half + 1):
		game.world.set_tile(c + Vector2i(dx, 0), World.AIR)
		game.world.set_tile(c + Vector2i(dx, -1), World.AIR)


## P1 above a column of ore, ready to drill a vein; P2 parked on the depot pad.
func _stage_vein() -> void:
	var world := game.world
	var p1 := game.rigs[0]
	var c := Vector2i(16, 24)
	_dig_room(c, 2)
	var column: Array[int] = [World.BLUECAP, World.BLUECAP, World.SUNSTONE, World.BLUECAP]
	column.append_array([World.SUNSTONE, World.GLIMMER, World.SUNSTONE, World.STONE])
	for i in column.size():
		world.set_tile(c + Vector2i(0, i + 1), column[i])
	p1.position = world.cell_center(c)
	p1.levels["drill"] = 3
	game.anchor_hint_shown = true
	game.rigs[1].position = Vector2(4 * World.TILE + 16, -20)


func _stage_seams() -> void:
	var cell := Vector2i(20, 34)
	for slice in game.seams:
		var width := 4 - slice.seam
		for x in range(-width, width + 1):
			for y in range(-width, 1):
				slice.set_tile(cell + Vector2i(x, y), World.AIR)
			slice.set_tile(cell + Vector2i(x, 1), World.STONE)
		slice.set_tile(cell + Vector2i(width + 1, 0), World.BLUECAP)
		slice.set_tile(cell + Vector2i(-width - 1, 0), World.RUSTITE)
	game.rigs[0].position = game.world.cell_center(cell + Vector2i.LEFT)
	game.rigs[1].position = game.world.cell_center(cell + Vector2i.RIGHT)
	game.rigs[1].world = game.seams[1]


## P2 weighs a lift ride against the anchor P1 is holding in another seam.
func _stage_haul() -> void:
	var p1 := game.rigs[0]
	var p2 := game.rigs[1]
	var v := game.world.vaults[0]
	game.open_vault(v)
	p2.position = game.world.cell_center(v.lift + Vector2i.UP)
	p2.cargo.assign([World.GLIMMER, World.RUSTITE, World.BLUECAP])
	p1.world = game.seams[1]
	var c := Vector2i(20, 100)
	for dx in range(-2, 3):
		var cell := c + Vector2i(dx, 0)
		p1.world.set_tile(cell, World.AIR)
		p1.world.set_tile(cell + Vector2i.UP, World.AIR)
		p1.world.set_tile(cell + Vector2i.DOWN, World.STONE)
	p1.position = p1.world.cell_center(c)
	p1.cargo.resize(p1.cargo_cap())
	p1.cargo.fill(World.BLUECAP)
	p1.fuel = 22.0
	p1.hull = 30.0
	game.deepest_row = c.y
	for r in game.rigs:
		r.msg_t = 0.0


func _stage_surface() -> void:
	game.elapsed = 0.0  # with the opening title card
	game.rigs[0].position = Vector2(9 * World.TILE, -40)
	game.rigs[1].position = Vector2(13 * World.TILE, -40)


## Hauling the Core up a shaft with the magma close behind.
func _stage_magma() -> void:
	var p1 := game.rigs[0]
	var p2 := game.rigs[1]
	game.deepest_row = 300
	game.relics.assign(["lens", "lucky"])
	var c := Vector2i(22, 300)
	for dy in range(-6, 1):
		_dig_room(c + Vector2i(0, dy), 2)
	p1.position = game.world.cell_center(c + Vector2i(-1, -1))
	p2.position = game.world.cell_center(c + Vector2i(1, -3))
	p1.carrying_core = true
	p1.heat_shield = true
	p2.heat_shield = true
	game.core_taken(p1)
	game.magma_y = (c.y + 7.5) * World.TILE
	game.card_t = 0.0


## The Gate awake, with one rig on its pad and the other not quite there.
func _stage_gate() -> void:
	var pads := game.world.gate_pads
	game.core_recovered = true
	game.relics.assign(["lens", "lucky", "gyro"])
	game.rigs[0].position = game.world.cell_center(pads[0] + Vector2i.UP)
	game.rigs[1].position = game.world.cell_center(pads[1] + Vector2i.UP) + Vector2(-70, 0)


## Everything set in the Hollow: both rigs at Mk5 with every relic.
func _stage_hollow_scene() -> void:
	game.core_recovered = true
	game.relics.assign(["lens", "lucky", "gyro", "coil"])
	for r in game.rigs:
		for key: String in r.levels:
			r.levels[key] = 4
	game.load_level(1)
	game.card_t = 0.0
	match scene:
		"arrival":
			game.rigs[0].position = Vector2(9 * World.TILE, -40)
			game.rigs[1].position = Vector2(13 * World.TILE, -40)
		"hollow":
			_stage_hollow_cave()
		_:
			_stage_warden()


## A cave showing the Hollow's own tiles: ice, crumbling rock, its ores and crystals.
func _stage_hollow_cave() -> void:
	var world := game.world
	var c := Vector2i(20, 64)
	_dig_room(c, 4)
	_dig_room(c + Vector2i(0, -2), 4)
	world.set_tile(c + Vector2i(-4, 1), World.ICE)
	world.set_tile(c + Vector2i(-3, 1), World.ICE)
	world.set_tile(c + Vector2i(3, 1), World.CRUMBLE)
	world.set_tile(c + Vector2i(4, 1), World.CRUMBLE)
	world.set_tile(c + Vector2i(5, 0), World.STARMETAL)
	world.set_tile(c + Vector2i(5, -1), World.LUMEN)
	world.set_tile(c + Vector2i(-5, -1), World.FROSTGLASS)
	world.set_tile(c + Vector2i(0, 1), World.VOIDPEARL)
	game.rigs[0].position = world.cell_center(c + Vector2i(-2, 0))
	game.rigs[1].position = world.cell_center(c + Vector2i(2, 0))


## The Warden's hall: the fight under way ("boss"), the Warden stunned in the
## middle of everything it can throw ("stun"), or beaten ("end").
func _stage_warden() -> void:
	var world := game.world
	var warden := game.warden
	var p1 := game.rigs[0]
	var p2 := game.rigs[1]
	var hall := world.arena_rect
	var floor_row := world.arena_floor
	p1.position = world.cell_center(Vector2i(hall.position.x + 9, floor_row - 1))
	p2.position = world.cell_center(Vector2i(hall.end.x - 10, floor_row - 1))
	warden.wake()
	game.card_t = 0.0
	if scene == "stun":
		game.sync_level = 8
		game.sync_xp = 1150
		warden.phase = 1
		warden.stun()
		warden.hp = Warden.PHASE_HP * 0.45
		warden.position.y = warden.floor_y - Warden.RADIUS - 6.0
		p1.position = Vector2(warden.position.x - 52.0, p1.position.y)
		p2.position = Vector2(warden.position.x + 150.0, p2.position.y)
		# A beam about to fire, one firing, and a shockwave; the last two have
		# already hit both rigs, so they are only there to be seen.
		warden.beams.append(Warden.Beam.new(p2.position.x, 5.0, 0.35))
		var spent := Warden.Beam.new(p2.position.x - 96.0, 0.0, 60.0)
		spent.hit.assign(game.rigs)
		warden.beams.append(spent)
		var wave := Warden.Wave.new(p2.position.x + 70.0, 0.0)
		wave.hit.assign(game.rigs)
		warden.waves.append(wave)
		game.burst_t = Game.BURST_TIME
	if scene == "end":
		warden.phase = Warden.PHASES
		warden.state = Warden.State.DEAD
		game.elapsed = 2520.0
		game.stats.income = 412350
		game.stats.rescues = 7
		game.stats.tows = 3
		game.stats.vaults = 5
		game.stats.time = 2520.0
		game.contracts_done = 14
		p1.earned = 201200
		p2.earned = 211150
		game.warden_defeated()
		game.end_t = 3.0


## Both rigs in a small tunnel 70 rows down: the "dig" and "sync" scenes, and
## the backdrop of the upgrade close-ups.
func _stage_pocket() -> void:
	var world := game.world
	var p1 := game.rigs[0]
	var p2 := game.rigs[1]
	for r in game.rigs:
		r.velocity = Vector2.ZERO
	if scene == "sync":
		game.sync_level = 4
		game.sync_xp = 260
		game.sync_charge = Game.CHARGE_MAX
		game.tandem_streak = 6
	var pocket := Vector2i(20, 70)
	for dx in range(-3, 4):
		world.set_tile(pocket + Vector2i(dx, 0), World.AIR)
	world.set_tile(pocket + Vector2i(1, 1), World.GLIMMER)
	world.set_tile(pocket + Vector2i(2, 1), World.SUNSTONE)
	p1.position = world.cell_center(pocket + Vector2i(-2, 0))
	p2.position = world.cell_center(pocket + Vector2i(2, 0))
	p1.cargo.assign([World.RUSTITE, World.BLUECAP, World.BLUECAP])
	if scene.begins_with("upgrades"):
		_stage_close_up(pocket)
	_snap_cameras()


## Zooms right in on both rigs, with every part at the levels asked for.
func _stage_close_up(pocket: Vector2i) -> void:
	var world := game.world
	for dx in range(-3, 4):
		if scene == "upgrades-shaft":
			# One tile of air each, walled in, so the rigs can only drill down.
			world.set_tile(pocket + Vector2i(dx, 0), World.AIR if absi(dx) == 1 else World.STONE)
			continue
		for dy: int in [-2, -1]:
			world.set_tile(pocket + Vector2i(dx, dy), World.AIR)
	for i in game.rigs.size():
		var r := game.rigs[i]
		for key: String in r.levels:
			r.levels[key] = clampi(tiers[i], 0, Rig.MAX_LEVEL)
		r.fuel = r.max_fuel()
		r.hull = r.max_hull()
		r.cargo.assign([World.RUSTITE, World.BLUECAP, World.SUNSTONE, World.GLIMMER, World.VERDITE])
		r.position = world.cell_center(pocket + Vector2i(-1 + i * 2, 0))
		if scene == "upgrades-fly" and i == 1:
			r.facing = -1
		game.cams[i].zoom = Vector2(5.0, 5.0)
