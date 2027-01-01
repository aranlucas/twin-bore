# gdlint: disable=max-file-lines
# These checks play through one continuous run, from spawn to the Warden.
extends "res://tests/suite.gd"
## Headless gameplay test, driven through the real input actions:
##   godot --headless --path . --fixed-fps 66 --script res://tests/run.gd -- smoke
## Omit --fixed-fps 66 to run in real time.

const SAVE_PATH := "user://smoke_test_save.dat"

var game: Game
var world: World
var p1: Rig
var p2: Rig


func execute() -> void:
	var scene: PackedScene = load("res://main.tscn")
	game = scene.instantiate()
	# A fixed world keeps the run repeatable; `-- --seed=N` tries another one.
	game.fixed_seed = 20261201
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			game.fixed_seed = a.substr(7).to_int()
	# Never touch the player's own save.
	SaveGame.erase(SAVE_PATH)
	game.save_path = SAVE_PATH
	root.add_child(game)
	await _run()


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)
	await frames(2)


## Press and release between two physics ticks, as a display faster than the tick
## rate lets a player do: a frame passes before the rigs next read their keys.
func tap_between_ticks(action: String) -> void:
	var ticks := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = 20
	await physics_frame
	await process_frame
	await process_frame
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)
	await frames(2)
	Engine.physics_ticks_per_second = ticks


## Put a rig at a cell on a fresh flat strip of ground and let it settle.
func place(r: Rig, cell: Vector2i) -> void:
	for dx in range(-2, 3):
		# No loose boulders overhead: clearing the strip would drop them on the rig.
		if world.get_tile(cell + Vector2i(dx, -2)) == World.BOULDER:
			world.set_tile(cell + Vector2i(dx, -2), World.STONE)
		world.set_tile(cell + Vector2i(dx, 0), World.AIR)
		world.set_tile(cell + Vector2i(dx, -1), World.AIR)
		world.set_tile(cell + Vector2i(dx, 1), World.STONE)
	r.position = world.cell_center(cell)
	r.velocity = Vector2.ZERO
	r.state = Rig.State.NORMAL


## P1 sells one Glimmer ($260) on the pad while P2 holds at `row`; returns what the bank gained.
func _anchored_sale(row: int, downed := false) -> int:
	place(p2, Vector2i(30, row))
	await frames(5)
	if downed:
		p2.state = Rig.State.DOWNED
		p2.down_timer = 20.0
	var before := game.bank
	p1.cargo.assign([World.GLIMMER])
	await frames(5)
	if downed:
		p2.state = Rig.State.NORMAL
	return game.bank - before


func _run() -> void:
	await process_frame
	world = game.world
	p1 = game.rigs[0]
	p2 = game.rigs[1]
	await frames(90)
	check(p1.on_floor and p2.on_floor, "both rigs land on the surface")

	# Every part leaves the run where the next one picks it up, so their order matters.
	await _test_seams()
	await _test_interpolation()
	await _test_core_loop()
	await _test_drill_feedback()
	await _test_vein_streak()
	await _test_pause_menu()
	await _test_assist_key()
	await _test_perks()
	await _test_sync_burst()
	await _test_downed_and_rescue()
	await _test_hazards()
	await _test_depot()
	await _test_anchor_bonus()
	await _test_shop()
	await _test_vault()
	await _test_lifts_and_relics()
	await _test_falling_boulders()
	await _test_awakening()
	await _test_gate_and_hollow()
	await _test_saving()
	await _test_warden()

	SaveGame.erase(SAVE_PATH)
	game.queue_free()
	await game.tree_exited
	# The mixer runs in real time even with --fixed-fps. Keep processing frames
	# while it releases the last playbacks.
	var mixer_deadline := Time.get_ticks_msec() + 150
	while Time.get_ticks_msec() < mixer_deadline:
		OS.delay_msec(5)
		await process_frame


## Bore through depth using both sets of controls, then reload both save formats.
func _test_seams() -> void:
	var before := SaveGame.snapshot(game)
	var middle := game.seams[1]
	var back := game.seams[2]
	var pos := Vector2i(20, 8)
	place(p1, pos)
	place(p2, pos + Vector2i.RIGHT)
	for slice: World in [middle, back]:
		for x: int in [0, 1]:
			var c := pos + Vector2i(x, 0)
			slice.set_tile(c + Vector2i.UP, World.STONE)
			slice.set_tile(c, World.AIR)
			slice.set_tile(c + Vector2i.DOWN, World.STONE)
	middle.set_tile(pos, World.BLUECAP)
	await frames(6)
	await tap("p1_far")
	await frames(43)
	check(
		p1.world == middle and p1.cargo.has(World.BLUECAP) and middle.get_tile(pos) == World.AIR,
		"drilling into the middle seam recovers its ore"
	)
	check(
		p2.world == world and world.get_tile(pos) == World.AIR,
		"the front tunnel and partner stay in place"
	)
	await tap("p1_far")
	await tap("p2_far")
	await frames(20)
	check(
		p1.world == back and p2.world == middle,
		"the two players travel independently between seams"
	)
	var load_before := p1.cargo.duplicate()
	p1.cargo.resize(p1.cargo_cap())
	p1.cargo.fill(World.BLUECAP)
	check(
		game.huds[1]._partner_status() == "FULL" and game.huds[0]._partner_status() == "",
		"only P2 sees P1's full hold warning across seams"
	)
	p1.cargo.assign(load_before)
	var a := game.mine_views[0]
	var b := game.mine_views[1]
	check(
		(
			a.lens.is_current()
			and b.lens.is_current()
			and a.lens.position.z < b.lens.position.z
			and a.get_world_3d() != b.get_world_3d()
		),
		"independent perspective cameras track both cutaways"
	)
	back.set_tile(pos + Vector2i.LEFT, World.RUSTITE)
	middle.set_tile(pos + Vector2i.LEFT, World.SUNSTONE)
	await tap("p1_action")
	check(
		(
			back.get_tile(pos + Vector2i.LEFT) == World.AIR
			and middle.get_tile(pos + Vector2i.LEFT) == World.SUNSTONE
		),
		"a blast stays in its seam"
	)
	var v := world.vaults[0]
	check(
		middle.get_tile(Vector2i(v.x0, v.y0)) == World.BEDROCK,
		"the rear approach cannot bypass the twin vault"
	)
	var ledge := Vector2i(32, 12)
	back.set_tile(ledge, World.BOULDER)
	back.set_tile(ledge + Vector2i.DOWN, World.AIR)
	check(game.save_now(), "a three-seam run saves")
	SaveGame.restore(game, SaveGame.read(SAVE_PATH))
	check(
		(
			p1.world == back
			and p2.world == middle
			and middle.get_tile(pos) == World.AIR
			and back.get_tile(pos + Vector2i.LEFT) == World.AIR
		),
		"save restores both depths and the new tunnels"
	)
	check(
		game.boulders.any(func(bd: Game.Boulder) -> bool: return bd.cell == ledge and bd.seam == 2),
		"boulder resumes on the right seam"
	)
	await tap("p2_near")
	await frames(16)
	check(p2.world == world, "P2 returns to the front")
	SaveGame.write(SAVE_PATH, _single_seam_save(before))
	SaveGame.restore(game, SaveGame.read(SAVE_PATH))
	await frames(8)
	check(
		p1.world == world and p2.world == world and p1.cargo.is_empty(),
		"an original save loads on the front seam"
	)


## A v1 fixture with just the front seam and no wobbling boulders.
func _single_seam_save(run: Dictionary) -> Dictionary:
	var legacy := run.duplicate(true)
	legacy["version"] = 1
	legacy.erase("rear_grids")
	legacy["boulders"] = []
	for data: Dictionary in legacy["rigs"]:
		data.erase("seam")
	return legacy


## Rigs move at 60 Hz but are drawn every frame, between their last two ticks.
func _test_interpolation() -> void:
	check(p1.is_physics_interpolated_and_enabled(), "physics interpolation is on for the rigs")
	var start := p1.position
	p1.teleport(start + Vector2(0, -120))  # low enough to land without fall damage
	check(p1.visual_position() == p1.position, "a teleported rig is drawn at once where it lands")
	# Each sample spans one physics tick: the frame after it must draw the rig
	# part of the way from where the tick started to where it ended.
	var between := 0
	for i in 10:
		await physics_frame
		var before := p1.position
		await process_frame
		var expect := before.lerp(p1.position, Engine.get_physics_interpolation_fraction())
		if p1.position.y > before.y and p1.visual_position().is_equal_approx(expect):
			between += 1
	check(between >= 8, "a falling rig is drawn between its last two physics ticks")
	# process_frame fires before _process: the camera set during this frame
	# shows up at the start of the next one.
	var seen := p1.visual_position()
	await process_frame
	check(
		game.cams[0].position.is_equal_approx(seen + Game.CAM_LEAD),
		"the camera follows the rig as drawn"
	)
	p1.teleport(start)
	p1.velocity = Vector2.ZERO
	await frames(30)


## Drilling down and sideways, cargo, fuel, boulders and blast charges, driving.
func _test_core_loop() -> void:
	var below := world.cell_of(p1.position) + Vector2i.DOWN
	world.set_tile(below, World.SUNSTONE)
	var fuel0 := p1.fuel
	Input.action_press("p1_down")
	for i in 180:
		await physics_frame
		if world.get_tile(below) == World.AIR:
			break
	Input.action_release("p1_down")
	await frames(5)
	check(world.get_tile(below) == World.AIR, "P1 drills down through a tile")
	check(p1.cargo.size() == 1 and p1.cargo[0] == World.SUNSTONE, "ore goes into P1's cargo")
	check(p1.fuel < fuel0, "drilling burns fuel")
	check(game.linked and game.sync_xp > 0, "drilling while linked earns Sync XP")

	var side := world.cell_of(p1.position) + Vector2i.RIGHT
	world.set_tile(side, World.DIRT)
	Input.action_press("p1_right")
	for i in 180:
		await physics_frame
		if world.get_tile(side) == World.AIR:
			break
	Input.action_release("p1_right")
	check(world.get_tile(side) == World.AIR, "P1 drills sideways")

	await frames(30)
	var b := world.cell_of(p1.position) + Vector2i.RIGHT
	world.set_tile(b, World.BOULDER)
	Input.action_press("p1_right")
	await frames(60)
	Input.action_release("p1_right")
	check(world.get_tile(b) == World.BOULDER, "boulder can't be drilled")
	var charges0 := p1.charges
	await tap("p1_action")
	check(
		world.get_tile(b) == World.AIR and p1.charges == charges0 - 1,
		"blast charge clears the boulder"
	)

	place(p2, Vector2i(20, 30))
	place(p1, Vector2i(40, 30))
	await frames(20)
	var x0 := p2.position.x
	Input.action_press("p2_right")
	await frames(20)
	Input.action_release("p2_right")
	check(p2.position.x > x0 + 15.0, "P2 drives with the arrow keys")
	check(not game.linked, "rigs far apart are not linked")


## The drill loop plays only while a tile is being drilled, and shakes that player's screen.
func _test_drill_feedback() -> void:
	place(p2, Vector2i(25, 34))
	world.set_tile(Vector2i(25, 35), World.BASALT)
	await frames(10)
	Input.action_press("p2_down")
	await frames(10)
	check(
		p2.state == Rig.State.DIGGING and p2.drill_player.playing,
		"drill sound plays while drilling"
	)
	check(game.shake_amt[1] > 0.0, "drilling shakes that player's camera")
	Input.action_release("p2_down")
	for i in 240:
		await physics_frame
		if p2.state != Rig.State.DIGGING:
			break
	await frames(2)
	check(not p2.drill_player.playing, "drill sound stops after the tile breaks")


## Drills down until `cell` is open, holding P1's down key; false if it never opens.
func _drill_down_to(cell: Vector2i) -> bool:
	Input.action_press("p1_down")
	for i in 300:
		await physics_frame
		if world.get_tile(cell) == World.AIR:
			break
	Input.action_release("p1_down")
	await frames(5)
	return world.get_tile(cell) == World.AIR


## Ore drilled in a quick run builds a vein streak that pays extra when sold, and a
## full hold trades its cheapest ore for better ore instead of losing it.
func _test_vein_streak() -> void:
	place(p2, Vector2i(36, 40))
	place(p1, Vector2i(12, 40))
	await frames(10)
	p1.cargo.clear()
	p1.vein_bonus = 0
	p1.vein_streak = 0
	for row: int in [41, 42, 43]:
		world.set_tile(Vector2i(12, row), World.RUSTITE)
	world.set_tile(Vector2i(12, 44), World.STONE)
	var dug := await _drill_down_to(Vector2i(12, 43))
	check(dug and p1.cargo.size() == 3, "P1 drills a vein of three ore")
	# Rustite is $20: the 2nd ore adds 10%, the 3rd 20%.
	check(p1.vein_streak == 3 and p1.vein_bonus == 6, "ore drilled in a row builds a vein streak")

	await frames(int(Rig.VEIN_WINDOW * 60.0) + 10)
	world.set_tile(Vector2i(12, 44), World.RUSTITE)
	world.set_tile(Vector2i(12, 45), World.STONE)
	await _drill_down_to(Vector2i(12, 44))
	check(p1.vein_streak == 1 and p1.vein_bonus == 6, "a pause between ore ends the streak")

	var order := game.contract
	game.contract = Game.Contract.new(World.VOIDPEARL, 9, 0)
	p1.cargo.resize(p1.cargo_cap())
	p1.cargo.fill(World.RUSTITE)
	world.set_tile(Vector2i(12, 45), World.SUNSTONE)
	world.set_tile(Vector2i(12, 46), World.RUSTITE)
	world.set_tile(Vector2i(12, 47), World.STONE)
	await _drill_down_to(Vector2i(12, 45))
	check(
		p1.cargo.size() == p1.cargo_cap() and p1.cargo.count(World.SUNSTONE) == 1,
		"a full hold dumps its cheapest ore for better ore"
	)
	await _drill_down_to(Vector2i(12, 46))
	check(
		p1.cargo.count(World.SUNSTONE) == 1 and p1.cargo.size() == p1.cargo_cap(),
		"a full hold leaves ore no better than what it carries"
	)
	game.contract = Game.Contract.new(World.RUSTITE, 9, 0)
	p1.cargo.fill(World.RUSTITE)
	world.set_tile(Vector2i(12, 47), World.SUNSTONE)
	world.set_tile(Vector2i(12, 48), World.STONE)
	await _drill_down_to(Vector2i(12, 47))
	check(not p1.cargo.has(World.SUNSTONE), "a full hold keeps the ore the depot order wants")
	game.contract = order
	p1.cargo.clear()
	p1.vein_bonus = 0


## Esc pauses behind a menu instead of quitting, and Resume picks the game back up.
func _test_pause_menu() -> void:
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	Input.parse_input_event(esc)
	await process_frame
	await process_frame
	check(tree.paused and game.pause_menu.visible, "Esc pauses instead of quitting")
	var pos_before := p2.position
	var elapsed_before := game.elapsed
	await physics_frame
	await process_frame
	check(
		p2.position == pos_before and game.elapsed == elapsed_before,
		"the game is frozen while paused"
	)
	game.pause_menu.toggle()
	check(not tree.paused and not game.pause_menu.visible, "Resume unpauses")
	await frames(5)

	for r in game.rigs:
		var charges := r.charges
		r.charges = 1
		game.pause_menu.toggle()
		await tap_between_ticks(r.prefix + "action")
		check(not tree.paused and r.charges == 1, "%s choosing Resume sets off no charge" % r.label)
		r.charges = charges


## One key, three uses: hand over cargo, ping, and (held) recall.
func _test_assist_key() -> void:
	place(p1, Vector2i(30, 40))
	place(p2, Vector2i(31, 40))
	await frames(10)
	p1.cargo.assign([World.RUSTITE, World.BLUECAP])
	p1.vein_bonus = 10
	p2.cargo.clear()
	p2.vein_bonus = 0

	# One player releases in the menu, the other holds through Resume.
	Input.action_press("p1_assist")
	Input.action_press("p2_assist")
	await frames(5)
	check(p1.assist_armed and p2.assist_armed, "both assists start before pause")
	game.pause_menu.toggle()
	Input.action_release("p1_assist")
	await frames(2)
	game.pause_menu.toggle()
	await frames(3)
	check(p1.cargo.size() == 2 and p2.cargo.is_empty(), "release during pause keeps cargo")
	check(not p2.assist_armed and p2.assist_hold == 0.0, "resume requires a fresh assist press")
	Input.action_release("p2_assist")
	await frames(2)

	await tap("p1_assist")
	check(p1.cargo.is_empty() and p2.cargo.size() == 2, "assist next to partner hands over cargo")
	check(p1.vein_bonus == 0 and p2.vein_bonus == 10, "the vein bonus goes with the cargo")
	p2.vein_bonus = 0

	place(p2, Vector2i(10, 60))
	await frames(10)
	await tap("p2_assist")
	check(game.pings.has("P2"), "assist away from partner sends a ping")

	Input.action_press("p2_assist")
	await frames(90)
	Input.action_release("p2_assist")
	await frames(2)
	check(p2.position.distance_to(p1.position) > 200.0, "recall is locked before its Sync level")
	game.add_xp(Game.SYNC_XP[Game.PERK_RECALL] - game.sync_xp)
	check(game.sync_level == Game.PERK_RECALL, "Sync XP levels up through the perk table")
	p2.fuel = p2.max_fuel()
	Input.action_press("p2_assist")
	await frames(90)
	Input.action_release("p2_assist")
	await frames(2)
	check(
		p2.position.distance_to(p1.position) < 40.0,
		"holding assist with the Recall perk warps to the partner"
	)


func _test_perks() -> void:
	place(p1, Vector2i(30, 56))
	place(p2, Vector2i(32, 56))
	await frames(10)
	p1.fuel = 90.0
	p2.fuel = 20.0
	await frames(60)
	check(p2.fuel > 21.0 and p1.fuel < 89.0, "Fuel Link shares fuel while linked")
	check(
		is_equal_approx(p1.drill_power(), p1.stat("drill") * Game.TANDEM_BOOST),
		"Tandem Drills boosts drilling while linked"
	)


## Sync charge, tandem digs, the Sync Burst, then Long Tether and Guardian Link.
func _test_sync_burst() -> void:
	game.sync_charge = 0.0
	var xp0 := game.sync_xp
	game.last_dig.clear()
	game.note_dig(p1, false)
	check(
		game.sync_xp == xp0 + 1 and game.sync_charge > 0.0,
		"drilling while linked earns Sync XP and charge"
	)
	var charge0 := game.sync_charge
	game.note_dig(p2, false)
	check(
		(
			game.sync_xp == xp0 + 3
			and is_equal_approx(game.sync_charge - charge0, Game.CHARGE_PER_TILE * 2.0)
		),
		"drilling right after your partner is a tandem dig worth double"
	)
	check(not game.burst_ready(), "Sync Burst needs a full charge")
	game.sync_charge = Game.CHARGE_MAX
	check(game.burst_ready(), "a full charge readies the Sync Burst")
	Input.action_press("p1_assist")
	await frames(40)
	check(not game.bursting(), "one player holding assist doesn't fire the burst")
	Input.action_release("p1_assist")
	await frames(4)
	Input.action_press("p1_assist")
	Input.action_press("p2_assist")
	await frames(40)
	Input.action_release("p1_assist")
	Input.action_release("p2_assist")
	await frames(2)
	check(
		game.bursting() and game.sync_charge == 0.0,
		"both players holding assist fire the Sync Burst"
	)
	check(
		is_equal_approx(p1.drill_power(), p1.stat("drill") * Game.TANDEM_BOOST * Game.BURST_DRILL),
		"the burst doubles drill power"
	)
	p2.fuel = p1.fuel  # level tanks, so Fuel Link doesn't move any
	var fuel_b := p1.fuel
	await frames(30)
	check(is_equal_approx(p1.fuel, fuel_b), "nothing burns fuel during the burst")
	var hull_b := p1.hull
	p1.damage(20.0, "Test")
	check(is_equal_approx(hull_b - p1.hull, 10.0), "damage is halved during the burst")
	game.burst_t = 0.01
	await frames(5)
	check(not game.bursting(), "the burst runs out")
	place(p2, Vector2i(10, 56))
	await frames(10)
	game.sync_charge = 50.0
	await frames(60)
	check(game.sync_charge < 50.0, "the charge drains while the rigs are apart")

	place(p1, Vector2i(20, 56))
	place(p2, Vector2i(28, 56))
	await frames(10)
	check(not game.linked, "8 tiles apart is out of link range")
	game.add_xp(Game.SYNC_XP[Game.PERK_GUARDIAN] - game.sync_xp)
	await frames(5)
	check(game.linked, "Long Tether stretches the link")
	p1.hull = p1.max_hull()
	p2.hull = p2.max_hull()
	p2.damage(999.0, "Test crash")
	check(
		p2.state == Rig.State.NORMAL and p2.hull > 0.0 and p1.hull < p1.max_hull(),
		"Guardian Link saves a linked rig, at a cost to its partner"
	)
	place(p1, Vector2i(30, 56))
	place(p2, Vector2i(32, 56))
	await frames(10)


func _test_downed_and_rescue() -> void:
	p2.cargo.assign([World.BLUECAP])
	p2.damage(999.0, "Test crash")
	await frames(2)
	check(
		p2.state == Rig.State.DOWNED and p2.cargo.size() == 1,
		"wrecked hull downs the rig, cargo kept"
	)
	await frames(80)
	check(
		p2.state == Rig.State.NORMAL and p2.fuel > 0.0 and p2.cargo.size() == 1,
		"partner nearby revives the downed rig"
	)

	place(p2, Vector2i(5, 80))
	await frames(5)
	p2.fuel = 0.05
	await frames(10)
	check(p2.state == Rig.State.DOWNED, "rig goes down far from partner")
	check(
		(
			game.huds[0]._partner_status() == "DOWN 20s"
			and game.huds[0]._anchor_line() == ""
			and game.huds[1]._anchor_line() == ""
		),
		"P1 sees P2's tow countdown and neither rig advertises an anchor while down"
	)
	p2.down_timer = 0.3
	await frames(40)
	check(
		p2.state == Rig.State.NORMAL and p2.cargo.is_empty() and p2.at_depot,
		"downed rig is towed onto the depot pad when nobody comes, cargo lost"
	)
	check(game.huds[0]._partner_status() == "DEPOT", "the tow replaces P2's countdown with DEPOT")

	var bank_before_tows := game.bank
	game.bank = 20000
	p2.tow()
	check(game.bank == 18000, "tow fee is 10% of a large bank")
	game.bank = 500
	p2.tow()
	check(game.bank == 380, "tow fee is at least $120")
	game.bank = 50
	p2.tow()
	check(game.bank == 0, "tow fee never exceeds the bank")
	game.bank = bank_before_tows


## Gas pockets, and basalt heat with and without a heat shield.
func _test_hazards() -> void:
	place(p2, Vector2i(20, 120))
	world.set_tile(Vector2i(20, 121), World.GAS)
	world.set_tile(Vector2i(21, 122), World.GAS)
	await frames(10)
	var hull0 := p2.hull
	Input.action_press("p2_down")
	for i in 120:
		await physics_frame
		if world.get_tile(Vector2i(21, 122)) == World.AIR:
			break
	Input.action_release("p2_down")
	check(world.get_tile(Vector2i(21, 122)) == World.AIR, "gas pocket chain-explodes")
	check(p2.hull < hull0, "gas explosion damages the rig")

	place(p2, Vector2i(20, World.HEAT_ROW + 5))
	p2.hull = p2.max_hull()
	await frames(60)
	check(p2.hull < p2.max_hull(), "basalt heat drains hull without a shield")
	p2.heat_shield = true
	p2.hull = p2.max_hull()
	await frames(60)
	check(is_equal_approx(p2.hull, p2.max_hull()), "heat shield blocks the heat")


## Selling ore and filling orders on the depot pad.
func _test_depot() -> void:
	p1.position = Vector2(4 * World.TILE + 16, -40)
	p1.velocity = Vector2.ZERO
	p1.state = Rig.State.NORMAL
	place(p2, Vector2i(30, 20))
	game.sync_level = 4  # no Twin Payday bonus for this check
	game.contract = Game.Contract.new(World.RUSTITE, 2, 500)
	p1.cargo.assign([World.GLIMMER, World.RUSTITE, World.RUSTITE])
	var bank0 := game.bank
	await frames(60)
	check(p1.at_depot, "P1 is detected on the depot pad")
	check(game.bank == bank0 + 300 + 500, "ore sells and the filled order pays its reward")
	check(game.contract.have == 0 and game.contracts_done == 1, "a new order is posted")
	check(p1.earned == 800, "earnings are tracked per player")

	game.contract = Game.Contract.new(World.VOIDPEARL, 9, 0)
	var bank1 := game.bank
	p1.vein_bonus = 7
	p1.cargo.assign([World.RUSTITE])
	await frames(10)
	check(game.bank == bank1 + 27 and p1.vein_bonus == 0, "the haul's vein bonus pays out on sale")
	check(game.bank_shown < game.bank, "the team bank counts up to a sale")
	await frames(120)
	check(int(game.bank_shown) == game.bank, "the counted bank catches up")


## Ore hauled up by hand sells for more while the partner holds deep, but not by lift.
func _test_anchor_bonus() -> void:
	game.contract = Game.Contract.new(World.RUSTITE, 2, 500)
	check(await _anchored_sale(24) == 260, "no anchor bonus when the partner is shallow")
	var earned0 := p1.earned
	check(await _anchored_sale(100) == 364, "partner holding at 400 m adds +40%")
	check(
		game.anchor_hint_shown and game.huds[0]._anchor_line() == "anchor +40%",
		"the seller's screen shows the anchor bonus once the rigs split up"
	)
	check(
		game.huds[1]._anchor_line() == "P1 gets +40%",
		"the anchor's screen shows what it is holding open"
	)
	check(p1.earned == earned0 + 364, "the anchor bonus counts toward the seller's earnings")
	place(p2, Vector2i(30, 99))
	await frames(5)
	check(is_equal_approx(game.anchor_bonus(p1), 0.3), "anchor bonus counts full 100 m steps")
	check(await _anchored_sale(300) == 520, "anchor bonus is capped at +100%")
	check(await _anchored_sale(100, true) == 260, "a downed partner is no anchor")
	place(p2, Vector2i(30, 100))
	await frames(5)
	var bank_lift := game.bank
	check(not game.huds[0]._lift_prompt().contains("%"), "no lift penalty for an empty hold")
	p1.cargo.assign([World.GLIMMER])
	check(
		game.huds[0]._lift_prompt().contains("+40%"),
		"the lift quotes the current hand-haul bonus before the ride"
	)
	game.ride_lift_up(p1)
	await frames(40)  # the lift sets the rig down just above the pad
	check(game.bank == bank_lift + 260, "ore that rode a lift up sells without the anchor bonus")
	check(await _anchored_sale(100) == 364, "the next load hauled by hand earns it again")
	p1.cargo.clear()
	var bank_idle := game.bank
	await frames(5)
	check(game.bank == bank_idle, "an empty hold sells nothing, anchored or not")
	place(p2, Vector2i(30, 20))
	p2.hull = p2.max_hull()
	p2.fuel = p2.max_fuel()


## The depot menu, and a shop that unlocks with depth.
func _test_shop() -> void:
	game.bank = 50000
	game.deepest_row = 0
	await tap("p1_action")
	check(p1.state == Rig.State.MENU, "action key opens the depot menu")
	await tap("p1_down")
	await tap("p1_down")
	check(p1.menu_index == 2, "menu cursor moves to the drill upgrade")
	await tap("p1_action")
	check(p1.levels["drill"] == 1, "Mk2 drill buys at any depth")
	await tap("p1_action")
	check(p1.levels["drill"] == 1, "Mk3 drill is locked until 200 m")
	game.deepest_row = 60
	await tap("p1_action")
	check(p1.levels["drill"] == 2, "Mk3 drill unlocks after reaching depth")
	await tap("p1_left")
	check(p1.state == Rig.State.NORMAL, "left closes the menu")


## A twin vault opens for two rigs, and its treasure can be driven into.
func _test_vault() -> void:
	var v := world.vaults[0]
	var sws := v.switches
	place(p1, sws[0] + Vector2i.UP)
	await frames(20)
	check(not v.open, "one rig on a switch doesn't open the vault")
	world.set_tile(sws[1], World.SWITCH)
	p2.position = world.cell_center(sws[1] + Vector2i.UP)
	p2.velocity = Vector2.ZERO
	await frames(20)
	check(
		v.open and world.get_tile(Vector2i(v.x0 - 1, v.y0)) == World.AIR,
		"both rigs on the switches open the vault"
	)

	var lift := v.lift
	check(
		game.lifts.size() == 1 and world.get_tile(lift) == World.LIFT,
		"an opened vault becomes a lift station"
	)

	# The vault floor stays, so a rig can drive in from the side and drill the treasure.
	check(world.get_tile(Vector2i(v.x0, v.y0 + 2)) == World.VAULT, "opened vault keeps its floor")
	place(p2, Vector2i(v.x0 - 2, v.y0 + 1))
	world.set_tile(Vector2i(v.x0 - 2, v.y0 + 2), World.STONE)
	world.set_tile(Vector2i(v.x0 - 1, v.y0 + 1), World.AIR)
	p2.cargo.clear()
	await frames(10)
	Input.action_press("p2_right")
	for i in 240:
		await physics_frame
		if not p2.cargo.is_empty():
			break
	Input.action_release("p2_right")
	check(not p2.cargo.is_empty(), "rig can drive into an opened vault and drill the treasure")


## Stop on the ride tick, before the next movement update can hide stale station flags.
func _ride_until_teleport() -> void:
	var start := p1.position
	Input.action_press("p1_action")
	for i in 4:
		await physics_frame
		if p1.position.distance_to(start) > World.TILE:
			break
	Input.action_release("p1_action")


## The lift station of the vault opened above, and the relic inside it.
func _test_lifts_and_relics() -> void:
	var v := world.vaults[0]
	var lift := v.lift
	world.set_tile(lift, World.LIFT)  # the treasure check above paved over it
	var pad := world.cell_center(lift + Vector2i.UP)
	p2.arrive(pad)
	await frames(10)
	check(game.huds[0]._partner_status() == "LIFT", "P1 sees P2 waiting at the lift")
	p1.arrive(pad)
	p1.cargo.assign([World.RUSTITE])
	for i in 10:
		await physics_frame
		if p1.on_floor:
			break
	p2.arrive(p2.spawn_pos)
	check(
		not p2.at_lift and game.huds[0]._partner_status() != "LIFT",
		"resetting P2 clears the old station immediately"
	)
	check(p1.at_lift, "the lift is available on the landing tick")
	check(
		game.huds[1]._partner_status() == "LIFT" and game.huds[0]._lift_prompt().contains("[F]"),
		"P2 sees P1 at the lift and P1 sees the ride key"
	)
	await frames(1)
	await _ride_until_teleport()
	check(
		not p1.at_lift and game.huds[1]._partner_status() != "LIFT",
		"both views drop the lift prompt and status on departure"
	)
	await frames(30)
	check(
		p1.at_depot and p1.cargo.is_empty(),
		"the lift carries the rig and its cargo up to the depot"
	)
	await tap("p1_action")
	await tap("p1_up")
	check(game.menu_items(p1)[p1.menu_index].id == "lift:0", "the depot menu lists the lift")
	await _ride_until_teleport()
	check(
		not p1.at_depot and game.huds[1]._partner_status() != "DEPOT",
		"both views drop the depot status when the return ride starts"
	)
	await frames(8)
	check(
		world.cell_of(p1.position) == lift + Vector2i.UP and p1.state == Rig.State.NORMAL,
		"the depot lift rides back down to the station"
	)

	var relic_cell := Vector2i(v.x0 + 1, v.y0)
	check(
		world.get_tile(relic_cell) == World.RELIC and not game.has_relic("lens"),
		"the vault holds a relic"
	)
	world.set_tile(relic_cell + Vector2i.UP, World.AIR)
	p1.position = world.cell_center(relic_cell + Vector2i.UP)
	p1.velocity = Vector2.ZERO
	await frames(10)
	Input.action_press("p1_down")
	for i in 240:
		await physics_frame
		if world.get_tile(relic_cell) == World.AIR:
			break
	Input.action_release("p1_down")
	await frames(5)
	check(game.has_relic("lens"), "drilling the relic grants its boon to the team")
	check(
		not world.lights_in(Rect2i(v.x0 - 2, v.y0 - 2, 8, 6), true, 32).is_empty(),
		"the Prospector's Lens makes ore glint in the dark"
	)

	game.relics.append("gyro")
	place(p1, Vector2i(30, 60))
	p1.position.y -= 14.0 * World.TILE
	world.set_tile(Vector2i(30, 44), World.STONE)  # nothing loose above the drop shaft
	for dy in range(1, 16):
		world.set_tile(Vector2i(30, 60 - dy), World.AIR)
	p1.hull = p1.max_hull()
	await frames(90)
	check(
		p1.on_floor and is_equal_approx(p1.hull, p1.max_hull()),
		"Gyro Dampers cancel hard-landing damage"
	)


func _test_falling_boulders() -> void:
	game.boulders.clear()
	var bc := Vector2i(10, 140)
	world.set_tile(bc, World.BOULDER)
	world.set_tile(bc + Vector2i(0, 1), World.STONE)
	world.set_tile(bc + Vector2i(0, 2), World.AIR)
	world.set_tile(bc + Vector2i(0, 3), World.AIR)
	world.set_tile(bc + Vector2i(0, 4), World.STONE)
	game.boulders.clear()
	world.set_tile(bc + Vector2i(0, 1), World.AIR)
	await frames(10)
	check(world.get_tile(bc) == World.BOULDER, "an undermined boulder wobbles before it drops")
	await frames(110)
	check(
		world.get_tile(bc) == World.AIR and world.get_tile(bc + Vector2i(0, 3)) == World.BOULDER,
		"the boulder falls and comes to rest on the next solid ground"
	)

	place(p2, Vector2i(30, 150))
	world.set_tile(Vector2i(30, 148), World.BOULDER)
	game.boulders.clear()
	p2.hull = p2.max_hull()
	world.set_tile(Vector2i(30, 149), World.AIR)
	await frames(90)
	check(p2.hull < p2.max_hull(), "a falling boulder crushes the rig under it")
	check(
		(
			world.get_tile(Vector2i(30, 150)) == World.AIR
			and world.get_tile(Vector2i(30, 148)) == World.AIR
		),
		"a boulder that lands on a rig shatters instead of entombing it"
	)


## Lifting the Core wakes the magma; saving mid-haul; losing and delivering the Core.
func _test_awakening() -> void:
	check(world.get_tile(world.core_home) == World.CORE, "the core waits in the deepest vault")
	place(p1, Vector2i(20, 300))
	place(p2, Vector2i(40, 320))
	p1.heat_shield = true
	p1.hull = p1.max_hull()
	p2.hull = p2.max_hull()
	p1.fuel = p1.max_fuel()
	p2.fuel = p2.max_fuel()
	await frames(10)
	check(not game.magma_active, "the magma sleeps until the Core is lifted")
	p1.carrying_core = true
	game.core_taken(p1)
	check(
		(
			game.huds[1]._partner_status() == "CORE"
			and not game.huds[0]._lift_prompt().contains("[F]")
		),
		"P2 sees the Core carrier and P1 is never offered a lift with the Core"
	)
	var magma0 := game.magma_y
	await frames(30)
	check(game.magma_active and game.magma_y < magma0, "lifting the Core starts the magma rising")
	world.set_tile(world.core_home, World.AIR)  # as if it was drilled out
	check(SaveGame.write(SAVE_PATH, SaveGame.snapshot(game)), "the run saves to disk")
	check(
		p1.carrying_core and game.magma_active and world.get_tile(world.core_home) == World.AIR,
		"saving mid-haul leaves the live Core and magma alone"
	)
	var mid_haul := SaveGame.read(SAVE_PATH)
	var saved_grid: PackedByteArray = mid_haul.get("grid", PackedByteArray())
	var saved_rigs: Array = mid_haul.get("rigs", [])
	var core_i := world.core_home.y * World.W + world.core_home.x
	check(
		(
			saved_grid.size() > core_i
			and saved_grid[core_i] == World.CORE
			and saved_rigs.size() == 2
			and saved_rigs.all(func(r: Dictionary) -> bool: return not r.has("carrying_core"))
		),
		"the save puts the Core back in its vault"
	)
	game.magma_y = p2.position.y - 40.0
	await frames(20)
	check(p2.hull < p2.max_hull(), "magma burns a rig it catches")
	world.set_tile(world.core_home, World.AIR)
	p1.damage(9999.0, "Test")
	p1.down_timer = 0.1
	await frames(30)
	check(
		not game.magma_active and world.get_tile(world.core_home) == World.CORE,
		"losing the Core returns it to the vault and calls the magma off"
	)
	place(p2, Vector2i(30, 20))
	p2.hull = p2.max_hull()
	p2.fuel = p2.max_fuel()

	p1.carrying_core = true
	check(
		is_equal_approx(p1.thrust_mult(), p1.stat("thruster") * Rig.CORE_LIFT),
		"core is heavy when alone"
	)
	p1.position = Vector2(4 * World.TILE + 16, -40)
	p1.velocity = Vector2.ZERO
	await frames(60)
	check(game.core_recovered and not p1.carrying_core, "delivering the Core banks its bounty")


## The Gate, then the Hollow: its shop tier, ice and crumbling rock.
func _test_gate_and_hollow() -> void:
	check(game.gate_open() and world.gate_pads.size() == 2, "the Core wakes the Gate")
	p1.position = world.cell_center(world.gate_pads[0] + Vector2i.UP)
	p1.velocity = Vector2.ZERO
	await frames(60)
	check(game.gate_charge == 0.0 and game.level == 0, "one rig on the pads doesn't open the Gate")
	p2.position = world.cell_center(world.gate_pads[1] + Vector2i.UP)
	p2.velocity = Vector2.ZERO
	p2.state = Rig.State.NORMAL
	game.bank += 1234  # earned since the last autosave
	var bank_at_gate := game.bank
	for i in 400:
		await physics_frame
		if game.transition > 0.0:
			break
	game.save_now()  # what "Save and quit" does while the screen fades
	var kept := SaveGame.read(SAVE_PATH)
	var intact: bool = kept.get("level") == 0 and kept.get("bank") == bank_at_gate
	check(
		game.transition > 0.0 and intact,
		"quitting during the descent keeps everything up to the Gate"
	)
	for i in 400:
		await physics_frame
		if game.level == 1 and game.transition == 0.0:
			break
	check(
		game.level == 1 and world.level == 1 and world.h == int(World.LEVELS[1]["h"]),
		"both rigs on the Gate pads descend into the Hollow"
	)
	check(
		game.deepest_row >= 360 and game.lifts.is_empty() and not game.gate_open(),
		"the Hollow starts fresh, below the Crust's depth"
	)
	check(game.contract.ore == World.FROSTGLASS, "depot orders switch to the Hollow's ore")
	await frames(60)
	check(game.anchor_bonus(p1) == 0.0, "no anchor bonus on the Hollow's surface")
	check(p1.on_floor and p2.on_floor and p1.fuel > p1.max_fuel() * 0.95, "rigs arrive patched up")

	for key: String in p1.levels:
		p1.levels[key] = 4
	check(game.menu_items(p1)[2].lock != "", "Mk6 parts are locked on arrival")
	game.deepest_row = Rig.TIER_DEPTH[5]
	var mk6 := game.menu_items(p1)[2]
	check(mk6.lock == "" and mk6.cost == Rig.TIER_COST[5], "Mk6 parts unlock deeper in the Hollow")

	place(p1, Vector2i(20, 40))
	for dx in range(-2, 3):
		world.set_tile(Vector2i(20 + dx, 41), World.ICE)
	await frames(15)
	Input.action_press("p1_right")
	await frames(40)
	Input.action_release("p1_right")
	await frames(15)
	check(p1.velocity.x > 30.0, "rigs slide on ice")
	place(p1, Vector2i(20, 44))
	await frames(15)
	Input.action_press("p1_right")
	await frames(15)  # short: stay on the placed strip
	Input.action_release("p1_right")
	await frames(15)
	check(is_zero_approx(p1.velocity.x), "rigs stop dead on rock")

	place(p1, Vector2i(20, 50))
	for dx in range(-2, 3):
		world.set_tile(Vector2i(20 + dx, 51), World.CRUMBLE)
		world.set_tile(Vector2i(20 + dx, 52), World.AIR)
		world.set_tile(Vector2i(20 + dx, 53), World.STONE)
	await frames(60)
	check(
		(
			world.get_tile(Vector2i(20, 51)) == World.AIR
			and world.get_tile(Vector2i(22, 51)) == World.AIR
		),
		"crumbling rock gives way under a rig, and the collapse spreads"
	)


## A corrupt file, a full save and load in the Hollow, and the Continue prompt.
func _test_saving() -> void:
	var bad := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	bad.store_buffer(PackedByteArray([1, 2, 3]))
	bad.close()
	check(SaveGame.read(SAVE_PATH).is_empty(), "a corrupt save reads as no save")

	game.bank = 31337
	p1.levels["drill"] = 3
	p1.cargo.assign([World.FROSTGLASS])
	p1.vein_bonus = 33
	var dug := Vector2i(30, 70)
	world.set_tile(dug + Vector2i.UP, World.STONE)
	world.set_tile(dug, World.AIR)
	game.open_vault(world.vaults[0])
	place(p1, Vector2i(24, 100))
	place(p2, Vector2i(14, 100))
	p1.charges = 2
	p2.charges = 2
	var dig_cell := Vector2i(14, 101)
	p2.state = Rig.State.DIGGING
	p2.dig_cell = dig_cell
	p2.dig_from = p2.position
	p2.dig_t = 0.5
	var dig_from := p2.position
	p2.position = dig_from.lerp(world.cell_center(dig_cell), 0.5)
	var fall_cell := Vector2i(34, 120)
	world.set_tile(fall_cell + Vector2i(0, -1), World.STONE)
	world.set_tile(fall_cell + Vector2i(0, 2), World.AIR)
	world.set_tile(fall_cell + Vector2i(0, 1), World.AIR)
	world.set_tile(fall_cell + Vector2i(0, 3), World.STONE)
	world.set_tile(fall_cell, World.AIR)  # it has already dropped out of its cell
	game.boulders.clear()
	var fb := Game.Boulder.new(fall_cell, world.cell_center(fall_cell) + Vector2(0, 12), 0.0)
	fb.falling = true
	game.boulders.append(fb)
	var hollow := SaveGame.snapshot(game)
	check(SaveGame.write(SAVE_PATH, hollow), "the Hollow saves to disk")

	game.bank = 0
	p1.levels["drill"] = 0
	p1.cargo.clear()
	p1.vein_bonus = 0
	world.set_tile(dug, World.STONE)
	p2.position = Vector2(100, 100)
	p2.state = Rig.State.NORMAL
	game.boulders.clear()
	game.lifts.clear()
	SaveGame.restore(game, SaveGame.read(SAVE_PATH))
	check(
		(
			game.bank == 31337
			and p1.levels["drill"] == 3
			and p1.cargo == [World.FROSTGLASS]
			and p1.vein_bonus == 33
			and world.get_tile(dug) == World.AIR
		),
		"loading restores bank, upgrades, cargo, vein bonus and dug tunnels"
	)
	check(
		world.vaults[0].open and game.lifts.size() == 1,
		"loading restores opened vaults and their lifts"
	)
	check(
		p2.position == dig_from and p2.state == Rig.State.NORMAL,
		"a rig saved mid-dig resumes just before that tile"
	)
	check(
		world.get_tile(fall_cell) == World.BOULDER and game.boulders.size() == 1,
		"a falling boulder is put back and re-armed"
	)
	check(
		game.warden != null and game.warden.state == Warden.State.DORMANT,
		"the Warden comes back asleep"
	)

	await _test_continue_input(hollow)
	SaveGame.restore(game, hollow)
	game.bank = 4242
	p1.charges = 0
	p1.msg_t = 0.0
	check(game.save_now(), "the game saves itself")
	game.bank = 0
	check(game.offer_continue() and game.frozen(), "a save on disk offers Continue")
	await tap("p1_action")
	check(game.bank == 4242 and not game.frozen(), "Continue restores the run")
	check(p1.msg_t == 0.0, "Continue with no charges shows no out-of-charges warning")
	game.save_now()
	game.offer_continue()
	await tap("new_run")
	check(
		not FileAccess.file_exists(SAVE_PATH) and not game.frozen() and game.bank == 4242,
		"New run deletes the save and leaves the game behind the prompt alone"
	)


## Both rigs have a blast ready. Inspect the accepting tick before gravity
## can move P2 from the safe point of the interrupted dig.
func _test_continue_input(hollow: Dictionary) -> void:
	var saved_bank: int = hollow["bank"]
	for data: Dictionary in [_single_seam_save(hollow), hollow]:
		check(SaveGame.write(SAVE_PATH, data), "v%d Continue fixture saves" % data["version"])
		for r in game.rigs:
			var label := "v%d %s Continue" % [data["version"], r.label]
			var action := r.prefix + "action"
			game.bank = 0
			game.shake_amt.fill(0.0)
			check(game.offer_continue() and game.frozen(), label + " offers the run")
			Input.action_press(action)
			await frames(2)
			var restored := SaveGame.snapshot(game)
			check(
				(
					not game.frozen()
					and game.bank == saved_bank
					and game.card_title == "RUN RESUMED"
					and game.card_sub == game.continue_summary
				),
				label + " resumes the run and shows its card"
			)
			var mine_intact: bool = world.grid == data["grid"]
			if data.has("rear_grids"):
				mine_intact = mine_intact and restored["rear_grids"] == data["rear_grids"]
			check(mine_intact, label + " leaves the saved seams intact")
			var rigs_intact: bool = restored["rigs"] == hollow["rigs"]
			check(
				rigs_intact and p1.state == Rig.State.NORMAL and p2.state == Rig.State.NORMAL,
				label + " preserves both rigs' safe positions and inventory"
			)
			check(game.shake_amt == [0.0, 0.0], label + " causes no camera shake")
			var floor_cell := world.cell_of(r.position) + Vector2i.DOWN
			await physics_frame
			Input.action_release(action)
			await physics_frame
			check(
				r.charges == 2 and world.get_tile(floor_cell) == World.STONE,
				label + " does not fire while held or on release"
			)
			await tap(action)
			check(
				r.charges == 1 and world.get_tile(floor_cell) == World.AIR,
				label + " lets the next press fire one charge"
			)


## The whole fight, from its gate to the end screen.
func _test_warden() -> void:
	var wd := game.warden
	var arena_gate := world.vaults[world.vaults.size() - 1]
	check(
		wd != null and wd.state == Warden.State.DORMANT and arena_gate.arena,
		"the Warden sleeps in its hall at the bottom of the Hollow"
	)
	var gsw := arena_gate.switches
	var lifts0 := game.lifts.size()
	p1.position = world.cell_center(gsw[0] + Vector2i.UP)
	p2.position = world.cell_center(gsw[1] + Vector2i.UP)
	p1.velocity = Vector2.ZERO
	p2.velocity = Vector2.ZERO
	await frames(20)
	check(
		arena_gate.open and game.lifts.size() == lifts0 + 1,
		"both rigs open the Warden's gate, with a lift station"
	)

	var floor_row := world.arena_floor
	for r: Rig in [p1, p2]:
		r.hull = r.max_hull()
		r.fuel = r.max_fuel()
		r.state = Rig.State.NORMAL
		r.velocity = Vector2.ZERO
	p1.position = world.cell_center(Vector2i(16, floor_row - 1))
	p2.position = world.cell_center(Vector2i(31, floor_row - 1))
	await frames(10)
	check(
		wd.state == Warden.State.SHIELDED and wd.active.size() == 2,
		"entering the hall wakes the Warden"
	)

	wd.attack_t = 99.0
	wd.beams.clear()
	wd.beams.append(Warden.Beam.new(p1.position.x, 0.05, 0.35))
	await frames(20)
	check(p1.hull < p1.max_hull(), "a Warden beam hurts a rig in its column")
	p2.hull = p2.max_hull()
	wd.waves.append(Warden.Wave.new(p2.position.x - 60.0, 1.0))
	await frames(20)
	check(p2.hull < p2.max_hull(), "a shockwave hurts a rig on the floor")

	var hp0 := wd.hp
	p1.charges = 3
	p1.position = Vector2(wd.position.x, world.cell_center(Vector2i(0, floor_row - 1)).y)
	await frames(5)
	wd.attack_t = 99.0
	await tap("p1_action")
	check(is_equal_approx(wd.hp, hp0), "the shield shrugs off a blast charge")

	p1.position = world.cell_center(wd.active[0] + Vector2i.UP)
	p2.position = world.cell_center(wd.active[1] + Vector2i.UP)
	p1.velocity = Vector2.ZERO
	p2.velocity = Vector2.ZERO
	p1.hull = p1.max_hull()
	p2.hull = p2.max_hull()
	await frames(40)
	check(wd.state == Warden.State.STUNNED, "both rigs on the lit switches drop the shield")

	await frames(40)  # let it sink to the floor
	hp0 = wd.hp
	p1.position = Vector2(wd.position.x - 40.0, world.cell_center(Vector2i(0, floor_row - 1)).y)
	p1.velocity = Vector2.ZERO
	await frames(30)
	check(wd.hp < hp0, "ramming the stunned Warden grinds its health down")
	hp0 = wd.hp
	await tap("p1_action")
	check(wd.hp <= hp0 - Warden.BLAST_DAMAGE, "a blast charge hits the stunned Warden hard")

	wd.hp = 1.0
	await frames(20)
	check(
		(
			wd.phase == 1
			and wd.state == Warden.State.SHIELDED
			and is_equal_approx(wd.hp, Warden.PHASE_HP)
		),
		"breaking a shield starts the next phase"
	)

	wd.phase = Warden.PHASES - 1
	wd.state = Warden.State.STUNNED
	wd.stun_t = 5.0
	wd.hp = 1.0
	p1.position = Vector2(wd.position.x - 40.0, wd.position.y)
	var bank1 := game.bank
	for i in 400:
		await physics_frame
		p1.position = Vector2(wd.position.x - 40.0, wd.position.y)
		p1.velocity = Vector2.ZERO
		if game.warden_beaten:
			break
	check(
		wd.state == Warden.State.DEAD and game.warden_beaten,
		"the third shield breaks the Warden for good"
	)
	check(
		game.show_end and game.bank == bank1 + Game.WARDEN_BOUNTY,
		"beating the Warden pays out and shows the end screen"
	)
	check(
		not FileAccess.file_exists(SAVE_PATH) and not game.save_now(),
		"beating the Warden clears the save for good"
	)
	check(game.frozen(), "rigs hold still while the end screen is up")
	await frames(170)
	p1.charges = 1
	await tap_between_ticks("p1_action")
	await frames(5)
	check(
		not game.show_end and not game.frozen(),
		"the action key dismisses the end screen to keep digging"
	)
	check(p1.charges == 1, "dismissing the end screen sets off no charge")
