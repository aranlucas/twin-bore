extends SceneTree
## Headless gameplay test, driven through the real input actions:
##   godot --headless --path . --script res://tests/smoke_test.gd

var failures := 0
var game: Game
var world: World
var p1: Rig
var p2: Rig


func _initialize() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	_run()


func check(cond: bool, label: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + label)
	if not cond:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)
	await frames(2)


## Put a rig at a cell on a fresh flat strip of ground and let it settle.
func place(r: Rig, cell: Vector2i) -> void:
	for dx in range(-2, 3):
		world.set_tile(cell + Vector2i(dx, 0), World.AIR)
		world.set_tile(cell + Vector2i(dx, -1), World.AIR)
		world.set_tile(cell + Vector2i(dx, 1), World.STONE)
	r.position = world.cell_center(cell)
	r.velocity = Vector2.ZERO
	r.state = Rig.State.NORMAL


func _run() -> void:
	create_timer(60.0).timeout.connect(func() -> void:
		print("FAIL  test timed out")
		quit(2))
	await process_frame
	world = game.world
	p1 = game.rigs[0]
	p2 = game.rigs[1]
	await frames(90)
	check(p1.on_floor and p2.on_floor, "both rigs land on the surface")

	# --- core loop -------------------------------------------------------------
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
	check(world.get_tile(b) == World.AIR and p1.charges == charges0 - 1, "blast charge clears the boulder")

	place(p2, Vector2i(20, 30))
	place(p1, Vector2i(40, 30))
	await frames(20)
	var x0 := p2.position.x
	Input.action_press("p2_right")
	await frames(20)
	Input.action_release("p2_right")
	check(p2.position.x > x0 + 15.0, "P2 drives with the arrow keys")
	check(not game.linked, "rigs far apart are not linked")

	# --- assist key: hand-off, ping, recall --------------------------------------
	place(p1, Vector2i(30, 40))
	place(p2, Vector2i(31, 40))
	await frames(10)
	p1.cargo.assign([World.RUSTITE, World.BLUECAP])
	p2.cargo.clear()
	await tap("p1_assist")
	check(p1.cargo.is_empty() and p2.cargo.size() == 2, "assist next to partner hands over cargo")

	place(p2, Vector2i(10, 60))
	await frames(10)
	await tap("p2_assist")
	check(game.pings.has("P2"), "assist away from partner sends a ping")

	Input.action_press("p2_assist")
	await frames(90)
	Input.action_release("p2_assist")
	await frames(2)
	check(p2.position.distance_to(p1.position) > 200.0, "recall is locked before Sync 4")
	game.add_xp(Game.SYNC_XP[4] - game.sync_xp)
	check(game.sync_level == 4, "Sync XP levels up through the perk table")
	p2.fuel = p2.max_fuel()
	Input.action_press("p2_assist")
	await frames(90)
	Input.action_release("p2_assist")
	await frames(2)
	check(p2.position.distance_to(p1.position) < 40.0, "holding assist at Sync 4 recalls to partner")

	# --- perks ------------------------------------------------------------------
	place(p1, Vector2i(30, 50))
	place(p2, Vector2i(32, 50))
	await frames(10)
	p1.fuel = 90.0
	p2.fuel = 20.0
	await frames(60)
	check(p2.fuel > 21.0 and p1.fuel < 89.0, "Fuel Link shares fuel while linked")
	check(is_equal_approx(p1.drill_power(), p1.stat("drill") * 1.35), "Tandem Drills boosts drilling while linked")

	# --- downed & rescue ------------------------------------------------------------
	p2.cargo.assign([World.BLUECAP])
	p2.damage(999.0, "Test crash")
	await frames(2)
	check(p2.state == Rig.State.DOWNED and p2.cargo.size() == 1, "wrecked hull downs the rig, cargo kept")
	await frames(80)
	check(p2.state == Rig.State.NORMAL and p2.fuel > 0.0 and p2.cargo.size() == 1,
		"partner nearby revives the downed rig")

	place(p2, Vector2i(5, 80))
	await frames(5)
	p2.fuel = 0.05
	await frames(10)
	check(p2.state == Rig.State.DOWNED, "rig goes down far from partner")
	p2.down_timer = 0.3
	await frames(40)
	check(p2.state == Rig.State.NORMAL and p2.cargo.is_empty() and p2.at_depot,
		"downed rig is towed onto the depot pad when nobody comes, cargo lost")

	# --- hazards ------------------------------------------------------------------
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

	# --- depot: selling, contracts, depth-gated shop ------------------------------------
	p1.position = Vector2(4 * World.TILE + 16, -40)
	p1.velocity = Vector2.ZERO
	p1.state = Rig.State.NORMAL
	place(p2, Vector2i(30, 20))
	game.sync_level = 4 # no Twin Payday bonus for this check
	game.contract = {"ore": World.RUSTITE, "need": 2, "have": 0, "reward": 500}
	p1.cargo.assign([World.GLIMMER, World.RUSTITE, World.RUSTITE])
	var bank0 := game.bank
	await frames(60)
	check(p1.at_depot, "P1 is detected on the depot pad")
	check(game.bank == bank0 + 300 + 500, "ore sells and the filled order pays its reward")
	check(int(game.contract["have"]) == 0 and game.contracts_done == 1, "a new order is posted")
	check(p1.earned == 800, "earnings are tracked per player")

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

	# --- twin vault & core finale ---------------------------------------------------
	var v: Dictionary = world.vaults[0]
	var sws: Array = v["switches"]
	place(p1, sws[0] + Vector2i.UP)
	await frames(20)
	check(not v["open"], "one rig on a switch doesn't open the vault")
	world.set_tile(sws[1], World.SWITCH)
	p2.position = world.cell_center(sws[1] + Vector2i.UP)
	p2.velocity = Vector2.ZERO
	await frames(20)
	check(v["open"] and world.get_tile(Vector2i(int(v["x0"]) - 1, int(v["y0"]))) == World.AIR,
		"both rigs on the switches open the vault")

	# The vault floor stays, so a rig can drive in from the side and drill the treasure.
	var x0v: int = v["x0"]
	var y0v: int = v["y0"]
	check(world.get_tile(Vector2i(x0v, y0v + 2)) == World.VAULT, "opened vault keeps its floor")
	place(p2, Vector2i(x0v - 2, y0v + 1))
	world.set_tile(Vector2i(x0v - 2, y0v + 2), World.STONE)
	world.set_tile(Vector2i(x0v - 1, y0v + 1), World.AIR)
	p2.cargo.clear()
	await frames(10)
	Input.action_press("p2_right")
	for i in 240:
		await physics_frame
		if not p2.cargo.is_empty():
			break
	Input.action_release("p2_right")
	check(not p2.cargo.is_empty(), "rig can drive into an opened vault and drill the treasure")

	check(world.get_tile(world.core_home) == World.CORE, "the core waits in the deepest vault")
	p1.carrying_core = true
	check(is_equal_approx(p1.thrust_mult(), p1.stat("thruster") * Rig.CORE_LIFT), "core is heavy when alone")
	p1.position = Vector2(4 * World.TILE + 16, -40)
	p1.velocity = Vector2.ZERO
	await frames(60)
	check(game.core_recovered and not p1.carrying_core, "delivering the core wins the game")

	print("DONE  failures=%d" % failures)
	quit(1 if failures > 0 else 0)
