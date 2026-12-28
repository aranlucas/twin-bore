class_name Rig
extends Node2D
## One player's drilling rig. Uses its own grid collision (AABB vs tiles)
## instead of the physics engine, so digging can snap cleanly to cells.

enum State { NORMAL, DIGGING, MENU, DOWNED }

const HALF_W := 13.0  # the collision box is 26 px square, a little smaller than a tile
const HALF_H := 13.0
const GRAVITY := 900.0
const MAX_FALL := 900.0
const MOVE_SPEED := 170.0
const THRUST := 1700.0
const MAX_RISE := 240.0
const SAFE_IMPACT := 480.0  # px/s: landing any harder than this damages the hull
const DIG_BASE := 0.3  # seconds to drill hardness 1.0 at drill power 1.0
const EPS := 0.01  # gap left between the box and a tile it has just hit
# Acceleration toward the wanted speed, px/s²: treads on rock, on ice, and in the air.
const ROCK_GRIP := 900.0
const ICE_GRIP := 130.0
const AIR_GRIP := 500.0
# Fuel per second: always, plus more while driving, thrusting or drilling.
const IDLE_BURN := 0.5
const DRIVE_BURN := 0.8
const THRUST_BURN := 2.2
const DIG_BURN := 1.6

const DOWN_TIME := 20.0  # seconds a downed rig waits for rescue before the tow
const TOW_FEE_MIN := 120
const TOW_FEE_BANK_DIVISOR := 10  # a tow costs a tenth of the team bank, or the minimum
const RESCUE_RANGE := 72.0
const RESCUE_TIME := 1.0
const HANDOFF_RANGE := 60.0
const RECALL_HOLD := 1.2
const RECALL_COST := 15.0
const RECALL_COOLDOWN := 20.0
const HEAT_RATE := 2.0  # hull per second in the heat zone without a shield
const CORE_LIFT := 0.55  # thrust multiplier while hauling the core alone
## Vein streaks: ore drilled within VEIN_WINDOW seconds of the last ore builds a
## streak, and every ore after the first adds VEIN_STEP of its value (up to
## VEIN_MAX_STEPS steps) to the haul's vein bonus, paid when the haul is sold.
const VEIN_WINDOW := 2.5
const VEIN_STEP := 0.1
const VEIN_MAX_STEPS := 5

## Price of the next tier of any part (index = new level).
const TIER_COST: Array[int] = [0, 250, 1000, 3500, 10000, 30000]
## Deepest team row needed before each tier can be bought (index = new level).
## Rows count through both levels, so Mk6 unlocks 30 rows into the Hollow.
const TIER_DEPTH: Array[int] = [0, 0, 50, 150, 250, 390]
const MAX_LEVEL := 5
const UPGRADE_ORDER: Array[String] = ["drill", "tank", "cargo", "hull", "thruster", "lamp"]
const UPGRADE_LABEL: Dictionary[String, String] = {
	"drill": "Drill",
	"tank": "Fuel tank",
	"cargo": "Cargo bay",
	"hull": "Hull plating",
	"thruster": "Thrusters",
	"lamp": "Lamp"
}
## What each part gives at every level, Mk1 to Mk6. Drill, thruster and lamp are
## multipliers; tank and hull are capacities, cargo a number of ore slots.
const UPGRADE_VALUES: Dictionary[String, Array] = {
	"drill": [1.0, 1.5, 2.2, 3.2, 4.6, 6.4],
	"tank": [100.0, 150.0, 220.0, 320.0, 460.0, 640.0],
	"cargo": [8.0, 14.0, 22.0, 32.0, 46.0, 64.0],
	"hull": [100.0, 150.0, 220.0, 320.0, 460.0, 640.0],
	"thruster": [1.0, 1.2, 1.4, 1.65, 1.9, 2.15],
	"lamp": [1.0, 1.3, 1.65, 2.0, 2.5, 3.1],
}

var prefix := "p1_"
var label := "P1"
var action_key := "F"
var assist_key := "G"
var body_color := Color("f28c28")
var game: Game
var world: World:
	set(value):
		world = value
		visibility_layer = 2 << world.seam
var spawn_pos := Vector2.ZERO
var tow_pos := Vector2.ZERO  # on the depot pad: plates can't be dug out from under it

var velocity := Vector2.ZERO
var on_floor := false
var blocked_side := 0  # -1 or 1 while a wall stops the rig on that side
var facing := 1  # 1 right, -1 left
var state := State.NORMAL
## Upgrade level of each part, from 0 (Mk1) to MAX_LEVEL (Mk6).
var levels: Dictionary[String, int] = {
	"drill": 0, "tank": 0, "cargo": 0, "hull": 0, "thruster": 0, "lamp": 0
}
var fuel := 100.0
var hull := 100.0
var cargo: Array[int] = []
var charges := 2
var heat_shield := false
var carrying_core := false
var lift_freight := false  ## this cargo rode a lift up, so it sells without the anchor bonus
var earned := 0  # what this player's sales have brought the team
var vein_bonus := 0  ## cash the vein streaks of this haul add when it sells; lost with the cargo
var vein_streak := 0  ## ore drilled in a row, each within VEIN_WINDOW of the last
var last_ore_t := -99.0  ## game.elapsed when this rig last drilled ore
# Movement and lift rides can both change the tile underfoot in one tick.
var at_depot: bool:
	get:
		return (
			on_floor
			and world.seam == 0
			and world.cell_of(position).y == -1
			and world.depot_rect().grow_individual(-4, 0, -4, 0).has_point(Vector2(position.x, -16))
		)
var at_lift: bool:
	get:
		return on_floor and world.get_tile(world.cell_of(position) + Vector2i.DOWN) == World.LIFT
var ram_t := 0.0  # >0 while grinding against the stunned Warden
var thrusting := false
var menu_index := 0

var dig_seam := 0  ## Destination of a bore, including front-to-back moves.
var dig_cell := Vector2i.ZERO
var dig_dir := Vector2i.DOWN
var dig_from := Vector2.ZERO  # where the rig stood when it started on the tile
var dig_t := 0.0  # progress through the tile being drilled, 0 to 1
var down_timer := 0.0  # seconds until the tow comes for a downed rig
var down_reason := ""
var rescue_t := 0.0  # seconds the partner has spent close enough to revive
var assist_hold := 0.0  # seconds the assist key has been held
var assist_armed := false  # the assist key is down and hasn't done anything yet
var recall_cd := 0.0
var anim := 0.0  # seconds alive, for animation
var msg := ""
var msg_t := 0.0
var drill_player: AudioStreamPlayer  # the drill's loop, on this player's bus
var _boulder_hint_t := 0.0
var _heat_hint_t := 0.0
var _clank_t := 0.0  # cooldown on the clank of drilling at undiggable rock
var _batch := TriBatch.new()

## Where this node stood at the start of the current physics tick. With
## physics interpolation on it is drawn between there and `position`.
var _prev_pos := Vector2.ZERO


## What the part named `key` is worth at its current upgrade level.
func stat(key: String) -> float:
	var v: float = UPGRADE_VALUES[key][levels[key]]
	return v


func max_fuel() -> float:
	return stat("tank")


func max_hull() -> float:
	return stat("hull")


func cargo_cap() -> int:
	return int(stat("cargo"))


func lamp() -> float:
	return stat("lamp")


func drill_power() -> float:
	return (
		stat("drill")
		* (Game.TANDEM_BOOST if game.perk_active(Game.PERK_TANDEM) else 1.0)
		* (Game.COIL_BOOST if game.has_relic("coil") else 1.0)
		* (Game.BURST_DRILL if game.bursting() else 1.0)
	)


## Thrust multiplier: the thrusters' level, cut while hauling the Core unlinked.
func thrust_mult() -> float:
	var m := stat("thruster")
	if carrying_core and not game.linked:
		m *= CORE_LIFT
	return m


func partner() -> Rig:
	return game.partner(self)


## Shows a line of text in the middle of this player's screen.
func say(text: String, secs := 2.5) -> void:
	msg = text
	msg_t = secs


func _ready() -> void:
	z_index = 5
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # for the MSDF font
	drill_player = AudioStreamPlayer.new()
	drill_player.stream = game.sfx.drill
	drill_player.bus = game.sfx.bus_for(label)
	drill_player.volume_db = -10.0
	add_child(drill_player)


## Where this node is drawn this frame: between its last two physics ticks.
## Anything drawn on it from outside (camera, tether, lights) should use this,
## not `position`, which runs up to one tick ahead of what's on screen.
func visual_position() -> Vector2:
	if not is_physics_interpolated_and_enabled():
		return position
	return _prev_pos.lerp(position, Engine.get_physics_interpolation_fraction())


## Moves there in one step, without sliding through the space between.
func teleport(to: Vector2) -> void:
	on_floor = false
	position = to
	_prev_pos = to
	reset_physics_interpolation()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		# A release in the menu mustn't become a handoff or ping on resume.
		assist_armed = false
		assist_hold = 0.0


func _physics_process(dt: float) -> void:
	_prev_pos = position
	anim += dt
	msg_t = maxf(msg_t - dt, 0.0)
	recall_cd = maxf(recall_cd - dt, 0.0)
	_boulder_hint_t = maxf(_boulder_hint_t - dt, 0.0)
	_heat_hint_t = maxf(_heat_hint_t - dt, 0.0)
	ram_t = maxf(ram_t - dt, 0.0)
	_clank_t = maxf(_clank_t - dt, 0.0)
	if game.frozen():
		velocity = Vector2.ZERO
		thrusting = false
		_sync_drill_sound()
		queue_redraw()
		return
	match state:
		State.DOWNED:
			_process_downed(dt)
		State.DIGGING:
			_heat(dt)
			if state == State.DIGGING:
				_process_dig(dt)
		State.MENU:
			_process_menu()
		_:
			_heat(dt)
			if state == State.NORMAL:
				_process_normal(dt)
	_sync_drill_sound()
	queue_redraw()


## The drill loop plays while the rig is actually grinding through a tile.
func _sync_drill_sound() -> void:
	var drilling := (
		state == State.DIGGING
		and not game.frozen()
		and game.seams[dig_seam].get_tile(dig_cell) != World.AIR
	)
	if drilling != drill_player.playing:
		if drilling:
			drill_player.play()
		else:
			drill_player.stop()


# --- movement ----------------------------------------------------------------


func _process_normal(dt: float) -> void:
	var ix := Input.get_axis(prefix + "left", prefix + "right")
	var dir := int(signf(ix))
	if dir != 0:
		facing = dir
	var floor_t := (
		world.get_tile(world.cell_of(position) + Vector2i.DOWN) if on_floor else World.AIR
	)
	_drive(ix, floor_t, dt)
	if state != State.NORMAL:
		return  # a hard landing finished the hull

	if not at_depot:
		var burn := IDLE_BURN
		if absf(velocity.x) > 5.0:
			burn += DRIVE_BURN
		if thrusting:
			burn += (
				THRUST_BURN
				* (Game.SLIPSTREAM_BURN if game.perk_active(Game.PERK_SLIPSTREAM) else 1.0)
			)
		_burn(burn * dt)
		if state != State.NORMAL:
			return

	if at_depot:
		if not cargo.is_empty() or carrying_core:
			game.sell_cargo(self)
		if Input.is_action_just_pressed(prefix + "action"):
			state = State.MENU
			menu_index = 0
			velocity = Vector2.ZERO
			return
	elif Input.is_action_just_pressed(prefix + "action"):
		if at_lift:
			game.ride_lift_up(self)
			return
		_use_charge()

	_process_assist(dt)
	if state != State.NORMAL:
		return

	var dz := int(Input.get_axis(prefix + "near", prefix + "far"))
	if dz != 0 and dir == 0 and (on_floor or position.y < 0):
		var dest := world.seam + dz
		if dest >= 0 and dest < World.SEAMS:
			_try_dig(Vector2i.ZERO, dest)
	elif on_floor:
		if Input.is_action_pressed(prefix + "down") and dir == 0:
			_try_dig(Vector2i.DOWN)
		elif dir != 0 and blocked_side == dir:
			_try_dig(Vector2i(dir, 0))


## One tick of driving and flying: steer with `ix` (-1..1), thrust, fall, then
## take the knock of a hard landing and start any crumbling rock underfoot
## breaking up. `floor_t` is the tile the rig stood on at the start of the tick.
func _drive(ix: float, floor_t: int, dt: float) -> void:
	var grip := AIR_GRIP
	if on_floor:
		grip = ICE_GRIP if floor_t == World.ICE else ROCK_GRIP
	velocity.x = move_toward(velocity.x, ix * MOVE_SPEED, grip * dt)
	thrusting = Input.is_action_pressed(prefix + "up") and fuel > 0.0
	velocity.y += GRAVITY * dt
	if thrusting:
		velocity.y -= THRUST * thrust_mult() * dt
	velocity.y = clampf(velocity.y, -MAX_RISE * maxf(thrust_mult(), 0.5), MAX_FALL)

	var was_floor := on_floor
	var impact := velocity.y
	_move_x(velocity.x * dt)
	_move_y(velocity.y * dt)
	if on_floor and not was_floor and impact > SAFE_IMPACT:
		world.fx.burst(position + Vector2(0, HALF_H), Color("8d99ae"), 8, 120.0)
		game.shake_rig(self, minf((impact - SAFE_IMPACT) / 40.0, 9.0))
		game.sfx.play("break", label, 0.55)
		if not game.has_relic("gyro"):
			damage((impact - SAFE_IMPACT) * 0.09, "Hard landing!")
			if state != State.NORMAL:
				return
	if on_floor:
		var under := world.cell_of(position).y + 1
		for cx in range(
			floori((position.x - HALF_W) / World.TILE),
			floori((position.x + HALF_W) / World.TILE) + 1
		):
			game.crumble(Vector2i(cx, under), world.seam)


## Moves sideways until the box meets a solid tile, noting which side was blocked.
func _move_x(dx: float) -> void:
	blocked_side = 0
	if dx == 0.0:
		return
	position.x += dx
	var y0 := floori((position.y - HALF_H) / World.TILE)
	var y1 := floori((position.y + HALF_H) / World.TILE)
	if dx > 0.0:
		var cx := floori((position.x + HALF_W) / World.TILE)
		for cy in range(y0, y1 + 1):
			if world.is_solid_cell(Vector2i(cx, cy)):
				position.x = cx * World.TILE - HALF_W - EPS
				velocity.x = 0.0
				blocked_side = 1
				return
	else:
		var cx := floori((position.x - HALF_W) / World.TILE)
		for cy in range(y0, y1 + 1):
			if world.is_solid_cell(Vector2i(cx, cy)):
				position.x = (cx + 1) * World.TILE + HALF_W + EPS
				velocity.x = 0.0
				blocked_side = -1
				return


## Moves up or down until the box meets a solid tile, noting a landing.
func _move_y(dy: float) -> void:
	on_floor = false
	if dy == 0.0:
		return
	position.y += dy
	var x0 := floori((position.x - HALF_W) / World.TILE)
	var x1 := floori((position.x + HALF_W) / World.TILE)
	if dy > 0.0:
		var cy := floori((position.y + HALF_H) / World.TILE)
		for cx in range(x0, x1 + 1):
			if world.is_solid_cell(Vector2i(cx, cy)):
				position.y = cy * World.TILE - HALF_H - EPS
				velocity.y = 0.0
				on_floor = true
				return
	else:
		var cy := floori((position.y - HALF_H) / World.TILE)
		for cx in range(x0, x1 + 1):
			if world.is_solid_cell(Vector2i(cx, cy)):
				position.y = (cy + 1) * World.TILE + HALF_H + EPS
				velocity.y = 0.0
				return


# --- assist key: hand off / ping / recall ------------------------------------------


func _process_assist(dt: float) -> void:
	# Tap: pass cargo to a partner in reach, else ping. Hold together with the
	# partner on a full charge: Sync Burst. Hold alone: recall.
	var key := prefix + "assist"
	if Input.is_action_just_pressed(key):
		assist_armed = true
		assist_hold = 0.0
	if not assist_armed:
		return
	if Input.is_action_pressed(key):
		assist_hold += dt
		var p := partner()
		if (
			game.burst_ready()
			and assist_hold >= Game.BURST_HOLD
			and p.assist_armed
			and p.assist_hold >= Game.BURST_HOLD
		):
			game.sync_burst()
		elif assist_hold >= RECALL_HOLD:
			assist_armed = false
			_try_recall()
	else:
		assist_armed = false
		if not _try_handoff():
			game.ping(self)


## Passes the Core and as much cargo as fits to a partner within reach. False
## when the partner is out of reach, so the tap becomes a ping.
func _try_handoff() -> bool:
	var p := partner()
	if p.state == State.DOWNED or distance_to_rig(p) > HANDOFF_RANGE:
		return false
	var moved := 0
	if carrying_core and not p.carrying_core:
		carrying_core = false
		p.carrying_core = true
		moved += 1
	var held := cargo.size()
	var ore_moved := 0
	while not cargo.is_empty() and p.cargo.size() < p.cargo_cap():
		p.cargo.append(cargo.pop_back())
		ore_moved += 1
	var passed_bonus := vein_share(ore_moved, held)
	vein_bonus -= passed_bonus
	p.vein_bonus += passed_bonus
	moved += ore_moved
	if moved == 0:
		say("Nothing to pass" if cargo.is_empty() else "%s's cargo is full" % p.label, 1.5)
		return true
	say("Passed %d to %s" % [moved, p.label], 1.5)
	p.say("%s passed you %d" % [label, moved], 1.5)
	p.world.fx.text(p.position + Vector2(0, -28), "+%d" % moved, body_color.lightened(0.3))
	game.add_xp(3)
	return true


func _try_recall() -> void:
	if not game.perk_active(Game.PERK_RECALL, false):
		say("Recall unlocks at Sync level %d" % Game.PERK_RECALL, 2.0)
		return
	if carrying_core:
		say("The Core is too unstable to warp. Haul it by hand!", 2.0)
		return
	if recall_cd > 0.0:
		say("Recall recharging (%ds)" % ceili(recall_cd), 1.5)
		return
	if fuel <= RECALL_COST:
		say("Not enough fuel to recall", 1.5)
		return
	var p := partner()
	world.fx.burst(position, Color("c77dff"), 24, 200.0)
	fuel -= RECALL_COST
	world = p.world
	teleport(p.position + Vector2(0, -4))
	velocity = Vector2.ZERO
	recall_cd = RECALL_COOLDOWN
	world.fx.burst(position, Color("c77dff"), 24, 200.0)
	say("Warped to %s" % p.label, 1.5)


# --- digging -----------------------------------------------------------------


func distance_to_rig(other: Rig) -> float:
	var dz := (world.seam - other.world.seam) * World.TILE
	return sqrt(position.distance_squared_to(other.position) + dz * dz)


func visual_seam() -> float:
	if state == State.DIGGING:
		return lerpf(world.seam, dig_seam, dig_t)
	return world.seam


## Starts drilling the next tile in `dir`, if it can be drilled.
func _try_dig(dir: Vector2i, dest := -1) -> void:
	dig_seam = world.seam if dest == -1 else dest
	var target := world.cell_of(position) + dir
	var t := game.seams[dig_seam].get_tile(target)
	var travel := dir == Vector2i.ZERO and t == World.AIR
	if not travel and not world.is_diggable(t):
		if t != World.AIR and _clank_t <= 0.0:
			_clank_t = 0.45
			game.sfx.play("clank", label, randf_range(0.9, 1.1), -6.0)
			world.fx.spark(position + Vector2(dir) * 15.0, Vector2(dir), 4)
			game.shake_rig(self, 1.5)
		if t == World.BOULDER and _boulder_hint_t <= 0.0:
			if dir == Vector2i.ZERO:
				say("Boulder in the next seam. Drill around it.")
			else:
				say("Boulder! Press %s to set a blast charge." % action_key)
			_boulder_hint_t = 4.0
		return
	state = State.DIGGING
	dig_cell = target
	dig_dir = dir
	dig_from = position
	dig_t = 0.0
	velocity = Vector2.ZERO


## Grinds through the tile, sliding the rig from where it started into the cell.
func _process_dig(dt: float) -> void:
	var t := game.seams[dig_seam].get_tile(dig_cell)
	if dig_seam != world.seam and t == World.AIR:
		dig_t += dt * MOVE_SPEED / World.TILE
		position = dig_from.lerp(world.cell_center(dig_cell), minf(1.0, dig_t))
		_burn(DRIVE_BURN * dt)
		if state == State.DIGGING and dig_t >= 1.0:
			world = game.seams[dig_seam]
			state = State.NORMAL
		return
	if not world.is_diggable(t):  # partner (or a blast) got there first
		state = State.NORMAL
		return
	dig_t += dt * drill_power() / (DIG_BASE * world.hardness(t))
	_burn(DIG_BURN * dt)
	if state != State.DIGGING:
		return
	var target := world.cell_center(dig_cell)
	position = dig_from.lerp(target, clampf(dig_t, 0.0, 1.0))
	var hard := world.hardness(t)
	var contact := position + Vector2(dig_dir) * 15.0
	if randf() < 0.6:
		world.fx.burst(contact, World.BASE_COLOR[t], 1, 90.0)
	if world.is_ore(t) and randf() < 0.3:
		world.fx.sparkle(world.cell_center(dig_cell), World.GEM_COLOR[t])
	if hard >= 2.5 and randf() < 0.4:
		world.fx.spark(contact, Vector2(dig_dir))
	game.shake_rig(self, 0.8 + hard * 0.4)
	drill_player.pitch_scale = clampf(1.35 - hard * 0.12, 0.6, 1.4) + sin(anim * 31.0) * 0.03
	if dig_t >= 1.0:
		_finish_dig(t, target)


## The tile gives way: collect it, or take what it does to you.
func _finish_dig(t: int, target: Vector2) -> void:
	world = game.seams[dig_seam]
	world.set_tile(dig_cell, World.AIR)
	position = target
	velocity = Vector2.ZERO
	state = State.NORMAL
	game.tile_broken(self, dig_cell, t)
	game.note_dig(self, world.is_ore(t))
	if world.is_ore(t):
		_collect_ore(t, target)
	elif t == World.RELIC:
		game.relic_found(self, dig_cell)
	elif t == World.CORE:
		carrying_core = true
		game.core_taken(self)
	elif t == World.MAGMA:
		damage(28.0, "Magma burn!")
	elif t == World.GAS:
		game.gas_blast(dig_cell, world)


## Ore goes into the hold (or swaps out cheaper ore when it is full) and extends
## the vein streak: each ore in a row chimes a step higher and pays a little more.
func _collect_ore(t: int, target: Vector2) -> void:
	vein_streak = vein_streak + 1 if game.elapsed - last_ore_t <= VEIN_WINDOW else 1
	last_ore_t = game.elapsed
	var step := mini(vein_streak - 1, VEIN_MAX_STEPS)
	var kept := _stow(t)
	if kept == 0:
		return
	var bonus := roundi(World.VALUE[t] * kept * VEIN_STEP * step)
	vein_bonus += bonus
	# A whole tone higher for each ore in the streak, so a vein plays a rising run.
	game.sfx.play("ore", label, pow(2.0, step / 6.0), -4.0)
	world.fx.burst(target, World.GEM_COLOR[t], 6 + step * 2, 110.0 + step * 15.0)
	var text := "+%s%s" % [World.NAMES[t], " x2" if kept == 2 else ""]
	if step == 0:
		world.fx.text(target + Vector2(0, -20), text, World.GEM_COLOR[t])
		return
	var gold := Color("ffd166")
	world.fx.text(
		target + Vector2(0, -20),
		"%s  VEIN x%d +$%s" % [text, vein_streak, Game.fmt(bonus)],
		World.GEM_COLOR[t].lerp(gold, 0.6)
	)
	if vein_streak == VEIN_MAX_STEPS + 1:
		world.fx.ring(target, gold, 56.0)
		game.shake_rig(self, 4.0)
		say("Rich vein! Every ore in this run pays +%d%%." % roundi(VEIN_STEP * step * 100.0), 2.0)


## Puts ore `t` in the hold and returns how many went in: 2 for a Lucky Vein
## double, 0 when the hold is full of ore at least as good (or ore the order needs).
func _stow(t: int) -> int:
	if cargo.size() < cargo_cap():
		cargo.append(t)
		if game.has_relic("lucky") and randf() < Game.LUCKY_CHANCE and cargo.size() < cargo_cap():
			cargo.append(t)
			return 2
		return 1
	# Ore the depot order still wants is worth more than its price, so it stays.
	var order_open := game.contract.have < game.contract.need
	var cheapest := -1
	for i in cargo.size():
		if order_open and cargo[i] == game.contract.ore:
			continue
		if cheapest < 0 or World.VALUE[cargo[i]] < World.VALUE[cargo[cheapest]]:
			cheapest = i
	if cheapest < 0 or World.VALUE[t] <= World.VALUE[cargo[cheapest]]:
		say("Cargo full! Head back to the depot.")
		return 0
	var dropped := cargo[cheapest]
	cargo[cheapest] = t
	say("Hold full: dumped a %s for the %s." % [World.NAMES[dropped], World.NAMES[t]], 2.0)
	return 1


## The vein bonus that goes with `n` of this rig's `of` ore when they change hands.
func vein_share(n: int, of: int) -> int:
	if of <= 0:
		return 0
	@warning_ignore("integer_division")
	return vein_bonus * mini(n, of) / of


# --- depot menu ----------------------------------------------------------------


func _process_menu() -> void:
	velocity = Vector2.ZERO
	var n := game.menu_items(self).size()
	if Input.is_action_just_pressed(prefix + "up"):
		menu_index = (menu_index - 1 + n) % n
	if Input.is_action_just_pressed(prefix + "down"):
		menu_index = (menu_index + 1) % n
	if Input.is_action_just_pressed(prefix + "action"):
		game.buy(self, menu_index)
	if (
		Input.is_action_just_pressed(prefix + "left")
		or Input.is_action_just_pressed(prefix + "right")
	):
		state = State.NORMAL


# --- resources, damage, downed & rescue ------------------------------------------


## Uses fuel; an empty tank downs the rig. Nothing burns fuel during a Sync Burst.
func _burn(amount: float) -> void:
	if game.bursting():
		return
	fuel = maxf(fuel - amount, 0.0)
	if fuel <= 0.0:
		go_down("Out of fuel!")


## Basalt heat: below the heat line, the hull drains without a heat shield.
func _heat(dt: float) -> void:
	if heat_shield or world.cell_of(position).y < World.HEAT_ROW:
		return
	hull -= HEAT_RATE * dt * (0.5 if game.linked else 1.0)
	if _heat_hint_t <= 0.0:
		say("Overheating! A heat shield from the depot stops this.", 2.5)
		_heat_hint_t = 6.0
	if hull <= 0.0:
		_hull_gone("Overheated!")


## Continuous damage (magma), without the floating numbers.
func scorch(amount: float, reason: String) -> void:
	if state == State.DOWNED:
		return
	hull -= amount
	if hull <= 0.0:
		_hull_gone(reason)


## The hull is spent: the rig goes down, unless Guardian Link steps in.
func _hull_gone(reason: String) -> void:
	if game.guardian_save(self):
		return
	hull = 0.0
	go_down(reason)


## Dropped into a freshly loaded level: patched up and ready.
func arrive(pos: Vector2) -> void:
	world = game.world
	teleport(pos)
	velocity = Vector2.ZERO
	state = State.NORMAL
	carrying_core = false
	fuel = max_fuel()
	hull = max_hull()
	rescue_t = 0.0


## A hit to the hull, shown as a floating number. Halved during a Sync Burst.
func damage(amount: float, reason: String) -> void:
	if state == State.DOWNED:
		return
	if game.bursting():
		amount *= Game.BURST_ARMOR
	hull -= amount
	world.fx.text(position + Vector2(0, -24), "-%d hull" % int(ceilf(amount)), Color("ff6b6b"))
	if hull <= 0.0:
		_hull_gone(reason)
	else:
		say(reason, 1.5)


## Out of fuel or hull: the rig waits where it is for a rescue or the tow.
func go_down(reason: String) -> void:
	if state == State.DOWNED:
		return
	state = State.DOWNED
	assist_armed = false
	down_reason = reason
	down_timer = DOWN_TIME
	rescue_t = 0.0
	velocity = Vector2.ZERO
	thrusting = false
	say("%s Waiting for %s... (%s = call the tow)" % [reason, partner().label, action_key], 3.5)
	partner().say("%s is DOWN! Get next to them to revive." % label, 3.5)
	world.fx.burst(position, Color("ffb703"), 30, 220.0)


func _process_downed(dt: float) -> void:
	velocity.x = 0.0
	velocity.y = minf(velocity.y + GRAVITY * dt, MAX_FALL)
	_move_y(velocity.y * dt)
	# Nobody can reach a rig that the magma has swallowed: the tow comes fast.
	down_timer -= dt * (6.0 if game.magma_active and position.y > game.magma_y else 1.0)
	var p := partner()
	if p.state != State.DOWNED and distance_to_rig(p) < RESCUE_RANGE:
		rescue_t += dt
		if rescue_t >= RESCUE_TIME:
			game.rescue(p, self)
			return
	else:
		rescue_t = maxf(rescue_t - dt * 2.0, 0.0)
	if Input.is_action_just_pressed(prefix + "assist"):
		game.ping(self)
	if down_timer <= 0.0 or Input.is_action_just_pressed(prefix + "action"):
		tow()


## Back on its tracks after a rescue, with at least `fuel_amount` in the tank.
func revive(fuel_amount: float) -> void:
	state = State.NORMAL
	rescue_t = 0.0
	fuel = maxf(fuel, fuel_amount)
	hull = maxf(hull, max_hull() * 0.3)


## Hauled back onto the depot pad for a fee, without its cargo or the Core.
func tow() -> void:
	var lost := cargo.size()
	cargo.clear()
	vein_bonus = 0
	if carrying_core:
		carrying_core = false
		game.core_lost(self)
	world = game.world
	teleport(tow_pos)
	velocity = Vector2.ZERO
	state = State.NORMAL
	@warning_ignore("integer_division")
	var fee := mini(game.bank, maxi(TOW_FEE_MIN, game.bank / TOW_FEE_BANK_DIVISOR))
	game.bank -= fee
	game.stats.tows += 1
	fuel = maxf(fuel, max_fuel() * 0.4)
	hull = maxf(hull, max_hull() * 0.5)
	say("Towed to the depot. Fee $%d%s" % [fee, ", cargo lost." if lost > 0 else "."], 3.0)


func _use_charge() -> void:
	if charges <= 0:
		say("No blast charges. Buy some at the depot.")
		return
	charges -= 1
	game.explode(world.cell_of(position), self)


# --- drawing -------------------------------------------------------------------


func _draw() -> void:
	_draw_auras()
	_draw_smoke()
	_draw_downed_markers()
	_batch.flush(get_canvas_item())
	_draw_tag()


## The glow of a Sync Burst, and of the Core while this rig carries it.
func _draw_auras() -> void:
	var b := _batch
	if game.bursting():
		var aura := 0.5 + 0.3 * sin(anim * 14.0)
		b.arc(
			Vector2.ZERO, 24.0 + sin(anim * 9.0) * 2.0, 0, TAU, 24, Color(1.0, 0.82, 0.4, aura), 3.0
		)
		b.circle(Vector2.ZERO, 22.0, Color(1.0, 0.82, 0.4, 0.14))
	if carrying_core:
		var glow := 0.25 + 0.1 * sin(anim * 5.0)
		b.circle(Vector2.ZERO, 30.0, Color(1.0, 0.62, 0.0, glow * 0.5))
		b.circle(Vector2.ZERO, 22.0, Color(1.0, 0.75, 0.2, glow))


func _draw_smoke() -> void:
	if state == State.DOWNED or hull >= max_hull() * 0.3:
		return
	var b := _batch
	var f := float(facing)
	for i in 2:
		var sp := Vector2(
			sin(anim * 3.0 + i * 2.0) * 4.0 - 3 * f, -18.0 - fmod(anim * 26.0 + i * 11.0, 22.0)
		)
		b.circle(sp, 3.5, Color(0.2, 0.2, 0.2, 0.45))


## A downed rig: heavier smoke, a blinking beacon, and a ring that fills while
## the partner revives it.
func _draw_downed_markers() -> void:
	if state != State.DOWNED:
		return
	var b := _batch
	for i in 3:
		var p := Vector2(sin(anim * 2.0 + i) * 6.0, -14.0 - fmod(anim * 22.0 + i * 9.0, 26.0))
		b.circle(p, 5.0, Color(0.25, 0.25, 0.25, 0.6))
	if fmod(anim, 0.8) < 0.4:
		b.circle(Vector2(0, -13), 3.5, Color("ff595e"))
	if rescue_t > 0.0:
		b.arc(
			Vector2.ZERO,
			22.0,
			-PI / 2,
			-PI / 2 + TAU * rescue_t / RESCUE_TIME,
			24,
			Color("80ed99"),
			3.0
		)


## The player's name over the rig; a downed rig also counts down to its tow.
func _draw_tag() -> void:
	var downed := state == State.DOWNED
	var font := Game.ui_font()
	var tag := label if not downed else "%s  %ds" % [label, ceili(down_timer)]
	draw_string(
		font, Vector2(-29, -23), tag, HORIZONTAL_ALIGNMENT_CENTER, 60, 12, Color(0, 0, 0, 0.7)
	)
	draw_string(
		font,
		Vector2(-30, -24),
		tag,
		HORIZONTAL_ALIGNMENT_CENTER,
		60,
		12,
		body_color.lightened(0.35) if not downed else Color("ff6b6b")
	)
