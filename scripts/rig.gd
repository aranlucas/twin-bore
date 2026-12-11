# gdlint: disable=max-file-lines
# The rig's procedural art, one look per upgrade level, lives with its logic.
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

## Price of the next tier of any part (index = new level).
const TIER_COST: Array[int] = [0, 250, 1000, 3500, 10000, 30000]
## Deepest team row needed before each tier can be bought (index = new level).
## Rows count through both levels, so Mk6 unlocks 30 rows into the Hollow.
const TIER_DEPTH: Array[int] = [0, 0, 50, 150, 250, 390]
const MAX_LEVEL := 5
## Accent colour of a part at each upgrade level, Mk1 to Mk6: steel, bronze, gold,
## cyan, violet, white. Every upgraded part wears its own level's colour.
const TIER_TINT: Array[Color] = [
	Color("adb5bd"),
	Color("cd9a5b"),
	Color("ffd166"),
	Color("7ae7ff"),
	Color("c59bff"),
	Color("fff3d6"),
]
## Thruster flame, three colours (outer, middle, core) per row, hotter every two
## thruster levels.
const FLAME: Array[Color] = [
	Color(1.0, 0.45, 0.1, 0.55),
	Color("ff9f1c"),
	Color("fff3b0"),
	Color(1.0, 0.8, 0.25, 0.55),
	Color("ffe066"),
	Color("ffffff"),
	Color(0.3, 0.7, 1.0, 0.55),
	Color("7ae7ff"),
	Color("f1fbff"),
]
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
var world: World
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
var at_depot := false
var at_lift := false
var ram_t := 0.0  # >0 while grinding against the stunned Warden
var thrusting := false
var menu_index := 0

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
	position = to
	_prev_pos = to
	reset_physics_interpolation()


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
	var drilling := state == State.DIGGING and not game.frozen()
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

	at_depot = (
		on_floor
		and world.cell_of(position).y == -1
		and world.depot_rect().grow_individual(-4, 0, -4, 0).has_point(Vector2(position.x, -16))
	)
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

	at_lift = on_floor and floor_t == World.LIFT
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

	if on_floor:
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
		game.fx.burst(position + Vector2(0, HALF_H), Color("8d99ae"), 8, 120.0)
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
			game.crumble(Vector2i(cx, under))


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
	if p.state == State.DOWNED or p.position.distance_to(position) > HANDOFF_RANGE:
		return false
	var moved := 0
	if carrying_core and not p.carrying_core:
		carrying_core = false
		p.carrying_core = true
		moved += 1
	while not cargo.is_empty() and p.cargo.size() < p.cargo_cap():
		p.cargo.append(cargo.pop_back())
		moved += 1
	if moved == 0:
		say("Nothing to pass" if cargo.is_empty() else "%s's cargo is full" % p.label, 1.5)
		return true
	say("Passed %d to %s" % [moved, p.label], 1.5)
	p.say("%s passed you %d" % [label, moved], 1.5)
	game.fx.text(p.position + Vector2(0, -28), "+%d" % moved, body_color.lightened(0.3))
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
	game.fx.burst(position, Color("c77dff"), 24, 200.0)
	fuel -= RECALL_COST
	teleport(p.position + Vector2(0, -4))
	velocity = Vector2.ZERO
	recall_cd = RECALL_COOLDOWN
	game.fx.burst(position, Color("c77dff"), 24, 200.0)
	say("Warped to %s" % p.label, 1.5)


# --- digging -----------------------------------------------------------------


## Starts drilling the next tile in `dir`, if it can be drilled.
func _try_dig(dir: Vector2i) -> void:
	var target := world.cell_of(position) + dir
	var t := world.get_tile(target)
	if not world.is_diggable(t):
		if t != World.AIR and _clank_t <= 0.0:
			_clank_t = 0.45
			game.sfx.play("clank", label, randf_range(0.9, 1.1), -6.0)
			game.fx.spark(position + Vector2(dir) * 15.0, Vector2(dir), 4)
			game.shake_rig(self, 1.5)
		if t == World.BOULDER and _boulder_hint_t <= 0.0:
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
	var t := world.get_tile(dig_cell)
	if t == World.AIR:  # partner (or a blast) got there first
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
		game.fx.burst(contact, World.BASE_COLOR[t], 1, 90.0)
	if world.is_ore(t) and randf() < 0.3:
		game.fx.sparkle(world.cell_center(dig_cell), World.GEM_COLOR[t])
	if hard >= 2.5 and randf() < 0.4:
		game.fx.spark(contact, Vector2(dig_dir))
	game.shake_rig(self, 0.8 + hard * 0.4)
	drill_player.pitch_scale = clampf(1.35 - hard * 0.12, 0.6, 1.4) + sin(anim * 31.0) * 0.03
	if dig_t >= 1.0:
		_finish_dig(t, target)


## The tile gives way: collect it, or take what it does to you.
func _finish_dig(t: int, target: Vector2) -> void:
	world.set_tile(dig_cell, World.AIR)
	position = target
	velocity = Vector2.ZERO
	state = State.NORMAL
	game.tile_broken(self, dig_cell, t)
	game.note_dig(self, world.is_ore(t))
	if world.is_ore(t):
		if cargo.size() < cargo_cap():
			cargo.append(t)
			var double := (
				game.has_relic("lucky")
				and randf() < Game.LUCKY_CHANCE
				and cargo.size() < cargo_cap()
			)
			if double:
				cargo.append(t)
			game.sfx.play("ore", label, randf_range(0.95, 1.08), -4.0)
			game.fx.text(
				target + Vector2(0, -20),
				"+%s%s" % [World.NAMES[t], " x2" if double else ""],
				World.GEM_COLOR[t]
			)
			game.fx.burst(target, World.GEM_COLOR[t], 6, 110.0)
		else:
			say("Cargo full! Head back to the depot.")
	elif t == World.RELIC:
		game.relic_found(self, dig_cell)
	elif t == World.CORE:
		carrying_core = true
		game.core_taken(self)
	elif t == World.MAGMA:
		damage(28.0, "Magma burn!")
	elif t == World.GAS:
		game.gas_blast(dig_cell)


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
	game.fx.text(position + Vector2(0, -24), "-%d hull" % int(ceilf(amount)), Color("ff6b6b"))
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
	game.fx.burst(position, Color("ffb703"), 30, 220.0)


func _process_downed(dt: float) -> void:
	velocity.x = 0.0
	velocity.y = minf(velocity.y + GRAVITY * dt, MAX_FALL)
	_move_y(velocity.y * dt)
	# Nobody can reach a rig that the magma has swallowed: the tow comes fast.
	down_timer -= dt * (6.0 if game.magma_active and position.y > game.magma_y else 1.0)
	var p := partner()
	if p.state != State.DOWNED and p.position.distance_to(position) < RESCUE_RANGE:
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
	if carrying_core:
		carrying_core = false
		game.core_lost(self)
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


# The rig is painted back to front into one batch: glows, the lamp beam and the
# flames behind it, then the machine from its tracks up, then smoke and the
# markers of a downed rig on top. The order of the calls below is that order.
func _draw() -> void:
	var shake := Vector2.ZERO
	if state == State.DIGGING or ram_t > 0.0:
		shake = Vector2(randf_range(-1, 1), randf_range(-1, 1))
	_batch.xform = Transform2D(0.0, shake)
	var downed := state == State.DOWNED
	var body := body_color if not downed else body_color.darkened(0.6)
	var edge := body.darkened(0.45).darkened(0.3)

	_draw_auras()
	_draw_lamp_beam()
	_draw_flames()
	_draw_fitted_drill()
	_draw_tracks()
	_draw_nozzles()
	_draw_tank()
	_draw_chassis(body, edge)
	_draw_hopper()
	_draw_exhaust()
	_draw_cab(body, edge)
	_draw_plating(edge)
	_draw_lamps()
	_draw_antenna()
	_draw_heat_shield()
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


## A beam that fades out along its length, with a brighter core. Better lamps
## throw a longer, wider, whiter beam.
func _draw_lamp_beam() -> void:
	if state == State.DOWNED:
		return
	var b := _batch
	var f := float(facing)
	var lamp_lvl: int = levels["lamp"]
	var lamp_pos := _lamp_mount()
	var lamp_col := _lamp_color()
	var reach := 56.0 + 16.0 * lamp_lvl
	var far := Color(lamp_col, 0.0)
	# (length, spread, opacity) for the wide beam, then its core.
	for k: Vector3 in [
		Vector3(1.0, 0.36 + 0.02 * lamp_lvl, 0.13 + 0.012 * lamp_lvl),
		Vector3(0.7, 0.16, 0.16 + 0.012 * lamp_lvl),
	]:
		var r2 := reach * k.x
		var spread := r2 * k.y
		var near := Color(lamp_col, k.z)
		b.convex_shaded(
			PackedVector2Array(
				[
					lamp_pos + Vector2(0, -2),
					lamp_pos + Vector2(r2 * f, -spread),
					lamp_pos + Vector2(r2 * f, spread),
					lamp_pos + Vector2(0, 2)
				]
			),
			PackedColorArray([near, far, far, near])
		)


## Thruster flames grow with each level, and burn from orange through yellow to blue.
func _draw_flames() -> void:
	if not thrusting or state != State.NORMAL:
		return
	var b := _batch
	var thr: int = levels["thruster"]
	var flame_row := _flame_row()
	var fl := 8.0 + sin(anim * 45.0) * 3.0 + 2.0 * thr
	var fw := 4.0 + 0.5 * thr
	for sx: float in [-7.0, 7.0]:
		b.convex(
			PackedVector2Array(
				[Vector2(sx - fw - 1, 12), Vector2(sx + fw + 1, 12), Vector2(sx, 12 + fl + 5)]
			),
			FLAME[flame_row]
		)
		b.convex(
			PackedVector2Array(
				[Vector2(sx - fw, 12), Vector2(sx + fw, 12), Vector2(sx, 12 + fl + 2)]
			),
			FLAME[flame_row + 1]
		)
		b.convex(
			PackedVector2Array(
				[Vector2(sx - fw * 0.5, 12), Vector2(sx + fw * 0.5, 12), Vector2(sx, 12 + fl * 0.6)]
			),
			FLAME[flame_row + 2]
		)


## The drill points down while this rig drills down, or is about to, and
## forward the rest of the time. It spins fast while it is cutting.
func _draw_fitted_drill() -> void:
	var f := float(facing)
	var busy := state == State.DIGGING or ram_t > 0.0
	var spin := fmod(anim * (12.0 if busy else 2.0), 1.0)
	var drilling_down := (
		(state == State.DIGGING and dig_dir == Vector2i.DOWN)
		or (state == State.NORMAL and Input.is_action_pressed(prefix + "down"))
	)
	if drilling_down:
		_draw_drill(Vector2(0, 12), Vector2.DOWN, spin)
	else:
		_draw_drill(Vector2(12 * f, 1), Vector2(f, 0), spin)


## Tracks: a belt slung round a drive sprocket, an idler and two road wheels.
func _draw_tracks() -> void:
	var b := _batch
	var belt := PackedVector2Array(
		[
			Vector2(-13, 7),
			Vector2(-10, 4),
			Vector2(10, 4),
			Vector2(13, 7),
			Vector2(13, 10),
			Vector2(10, 13),
			Vector2(-10, 13),
			Vector2(-13, 10)
		]
	)
	b.convex(belt, Color("1b1b2f"))
	b.polyline(belt, Color("495057"), 1.0, true)
	var roll := position.x / 5.0
	for i in 4:
		var big := i == 0 or i == 3
		var wc := Vector2(-9.5 + i * 6.33, 8.2 if big else 9.6)
		var wr := 3.0 if big else 2.3
		b.circle(wc, wr, Color("8d99ae"))
		b.circle(wc, wr * 0.45, Color("495057"))
		b.line(wc, wc + Vector2.from_angle(roll + i) * (wr - 0.3), Color("343a40"), 1.0)
	for i in 6:
		var lx := -11.0 + fposmod(i * 3.7 + position.x * 0.5, 20.0)
		b.line(Vector2(lx, 13), Vector2(lx + 2, 13), Color("6c757d"), 1.0)
		b.line(Vector2(-lx - 2, 4), Vector2(-lx, 4), Color("6c757d"), 1.0)


## Thruster nozzles flare wider with each level; from Mk4 a pilot light stays lit.
func _draw_nozzles() -> void:
	var b := _batch
	var downed := state == State.DOWNED
	var thr: int = levels["thruster"]
	var flame_row := _flame_row()
	var steel := Color("868e96") if not downed else Color("3a3d40")
	var bell := 2.0 + 0.5 * thr
	for sx: float in [-7.0, 7.0]:
		b.convex(
			PackedVector2Array(
				[
					Vector2(sx - 1.5, 8),
					Vector2(sx + 1.5, 8),
					Vector2(sx + bell, 13),
					Vector2(sx - bell, 13)
				]
			),
			steel
		)
		b.line(Vector2(sx - bell, 12.5), Vector2(sx + bell, 12.5), _tint("thruster"), 1.5)
		if thr >= 3 and not downed and not thrusting:
			b.circle(Vector2(sx, 11.0), 1.3, FLAME[flame_row + 1])


## Fuel tank on the back: an upright cylinder with a domed cap in its level's
## colour. It gets taller each level, gains a second strap and a sight glass at
## Mk3, and a reserve canister slung underneath at Mk4.
func _draw_tank() -> void:
	var b := _batch
	var downed := state == State.DOWNED
	var tank_lvl: int = levels["tank"]
	var tank_h := 7.0 + 1.2 * tank_lvl
	var tank_w := 4.0 + 0.5 * (tank_lvl >> 1)
	var tank := _box(-12.0 - tank_w, -12.0, 4.0 - tank_h, tank_h)
	var tank_col := Color("7d8590") if not downed else Color("3a3d40")
	if tank_lvl >= 3:
		b.rect(_box(-17, -12, 4.5, 3), tank_col.darkened(0.25))
		b.rect(_box(-17, -16, 4.5, 3), _tint("tank"))
	b.circle(Vector2(tank.get_center().x, tank.position.y + 0.5), tank_w * 0.5, _tint("tank"))
	b.rect(
		Rect2(tank.get_center().x - 1.0, tank.position.y - tank_w * 0.5 - 1.0, 2, 1.5),
		Color("343a40")
	)
	b.rect(tank, tank_col)
	b.rect(Rect2(tank.position, Vector2(tank_w, 1.5)), _tint("tank"))
	b.rect(
		Rect2(tank.position.x + 0.5, tank.position.y + 1.5, 1, tank_h - 1.5),
		tank_col.lightened(0.3)
	)
	b.rect(Rect2(tank.end.x - 1.0, tank.position.y + 1.5, 1, tank_h - 1.5), tank_col.darkened(0.35))
	var straps := 2 if tank_lvl >= 2 else 1
	for i in straps:
		var strap_y := tank.position.y + tank_h * (i + 1.0) / (straps + 1.0)
		b.rect(Rect2(tank.position.x - 0.5, strap_y, tank_w + 1.0, 1), Color("343a40"))
	if tank_lvl >= 2 and not downed:
		var sight := tank_h - 4.5
		var gx := tank.get_center().x - 0.75
		b.rect(Rect2(gx, 3.0 - sight, 1.5, sight), Color("212529"))
		var full := sight * clampf(fuel / max_fuel(), 0.0, 1.0)
		b.rect(Rect2(gx, 3.0 - full, 1.5, full), Color("ffb703"))


## Chassis: a low body with a sloped nose and the drill's gearbox on the front.
func _draw_chassis(body: Color, edge: Color) -> void:
	var b := _batch
	var f := float(facing)
	var downed := state == State.DOWNED
	var dark := body.darkened(0.45)
	var lite := body.lightened(0.3)
	var chassis := _chassis_outline()
	b.convex(chassis, body.darkened(0.2))
	b.rect(Rect2(-13, 2, 26, 3), dark)
	b.polyline(chassis, edge, 1.5)
	b.line(Vector2(-12 * f, -1.5), Vector2(9.5 * f, -1.5), lite, 1.0)
	for i in 3:
		b.rect(_box(-11.5 + i * 2.0, -10.5 + i * 2.0, 0, 2), edge)  # engine vents
	b.rect(_box(8, 13, -3, 8), Color("495057") if not downed else Color("2b2d30"))
	b.rect(_box(8, 13, -3, 1.5), Color("868e96") if not downed else Color("3a3d40"))
	b.rect(_box(10, 11.5, 0.5, 1.5), Color("212529"))


## Cargo bay: a hopper behind the cab that gets taller each level and shows its ore.
func _draw_hopper() -> void:
	var b := _batch
	var downed := state == State.DOWNED
	var bay: int = levels["cargo"]
	var bay_h := 4.0 + bay
	var hopper := _box(-12, -4, -2.0 - bay_h, bay_h)
	var heaped := mini(3, ceili(3.0 * cargo.size() / cargo_cap()))
	for i in heaped:
		var ore: Color = World.GEM_COLOR[cargo[cargo.size() - 1 - i % cargo.size()]]
		b.rect(
			Rect2(hopper.position.x + 0.5 + i * 2.5, hopper.position.y - 2.0 + i % 2, 2.5, 3),
			ore if not downed else ore.darkened(0.6)
		)
	b.rect(hopper, Color("3d4248") if not downed else Color("222426"))
	for i in range(1, 3):
		b.line(
			hopper.position + Vector2(i * 2.7, 1.5),
			hopper.position + Vector2(i * 2.7, bay_h),
			Color("212529"),
			1.0
		)
	b.rect(Rect2(hopper.position, Vector2(8, 1.5)), _tint("cargo"))


## Exhaust stack between the hopper and the cab.
func _draw_exhaust() -> void:
	var b := _batch
	var downed := state == State.DOWNED
	b.rect(_box(-4, -2, -16, 14), Color("495057") if not downed else Color("2b2d30"))
	b.rect(_box(-4.5, -1.5, -17, 2), Color("343a40"))


## Cab with a raked windscreen.
func _draw_cab(body: Color, edge: Color) -> void:
	var b := _batch
	var downed := state == State.DOWNED
	var lite := body.lightened(0.3)
	var cab := _cab_outline()
	b.convex(cab, body)
	b.convex(
		_shape([Vector2(-1.5, -11.5), Vector2(0, -13), Vector2(6, -13), Vector2(6.8, -11.5)]), lite
	)
	b.polyline(cab, edge, 1.5)
	var glass := _shape(
		[Vector2(0.5, -10.5), Vector2(5.6, -10.5), Vector2(8.2, -5.5), Vector2(0.5, -5.5)]
	)
	b.convex(glass, Color("bde0fe") if not downed else Color("2b2b2b"))
	if not downed:
		b.convex(
			_shape([Vector2(0.5, -7), Vector2(7.4, -7), Vector2(8.2, -5.5), Vector2(0.5, -5.5)]),
			Color("7fb2d9")
		)
		b.rect(_box(1, 3.5, -10, 1.5), Color.WHITE)
	b.polyline(glass, edge, 1.0, true)


## Hull plating: a riveted belt at Mk2, an armoured cab at Mk3, a side panel at
## Mk4, a track skirt at Mk5 and a glowing trim at Mk6.
func _draw_plating(edge: Color) -> void:
	var b := _batch
	var f := float(facing)
	var downed := state == State.DOWNED
	var hull_lvl: int = levels["hull"]
	var plate := Color("ced4da").lerp(TIER_TINT[hull_lvl], 0.55)
	if downed:
		plate = plate.darkened(0.6)
	if hull_lvl >= 1:
		b.line(Vector2(-13 * f, -1.5), Vector2(8 * f, -1.5), plate, 2.0)
		for i in 5:
			b.rect(_box(-11.5 + i * 4.5, -10.5 + i * 4.5, -2, 1), edge)
	if hull_lvl >= 2:
		b.rect(_box(-3, 7, -14.5, 2), plate)
		b.rect(_box(-3, -1, -12.5, 10.5), plate.darkened(0.12))
	if hull_lvl >= 3:
		var panel := _box(-9, 2, 0.5, 2.5)
		b.rect(panel, plate.darkened(0.08))
		b.rect_outline(panel, plate.darkened(0.5), 1.0)
		for px: float in [1.0, 9.0]:
			b.rect(Rect2(panel.position + Vector2(px, 0.8), Vector2(1, 1)), edge)
	if hull_lvl >= 4:
		b.rect(Rect2(-13, 4, 26, 2.5), plate.darkened(0.25))
		for i in 4:
			b.line(Vector2(-9 + i * 6, 4), Vector2(-9 + i * 6, 6.5), plate.darkened(0.55), 1.0)
	if hull_lvl >= 5 and not downed:
		var trim := Color(TIER_TINT[5], 0.7 + 0.25 * sin(anim * 4.0))
		b.polyline(_cab_outline(), trim, 1.0)
		b.polyline(_chassis_outline(), trim, 1.0)


## Lamps: a bigger lens each level, a roof spotlight at Mk3 and a light bar at Mk5.
func _draw_lamps() -> void:
	var b := _batch
	var f := float(facing)
	var downed := state == State.DOWNED
	var lamp_lvl: int = levels["lamp"]
	var lamp_pos := _lamp_mount()
	var lamp_col := _lamp_color()
	var lens := lamp_col if not downed else Color("3a3d40")
	if lamp_lvl >= 4:
		b.rect(_box(-1, 4, -15.5, 2.5), Color("212529"))
		b.rect(_box(-0.5, 3.5, -15, 1.5), lens)
	var mounts: Array[Vector2] = [lamp_pos]
	if lamp_lvl >= 2:
		mounts.append(Vector2(6.5 * f, -14.5))
	for m in mounts:
		b.rect(Rect2(m - Vector2(2.5, 2.5), Vector2(5, 5)), Color("212529"))
		if lamp_lvl >= 1:
			b.rect_outline(Rect2(m - Vector2(2.5, 2.5), Vector2(5, 5)), _tint("lamp"), 1.0)
		b.circle(m + Vector2(0.5 * f, 0), 1.3 + 0.12 * lamp_lvl, lens)
		if not downed:
			b.circle(m + Vector2(0.5 * f, 0), 3.0 + 0.2 * lamp_lvl, Color(lamp_col, 0.08))


## Antenna: its tip shows the link.
func _draw_antenna() -> void:
	var b := _batch
	var f := float(facing)
	var downed := state == State.DOWNED
	b.line(Vector2(2 * f, -13), Vector2(3 * f, -20), Color("adb5bd"), 1.0)
	var tip := Color("80ed99") if game.linked else Color("8d99ae")
	if downed:
		tip = Color("ff595e")
	b.circle(Vector2(3 * f, -20), 1.8, tip)


func _draw_heat_shield() -> void:
	if not heat_shield:
		return
	var b := _batch
	b.polyline(
		_shape(
			[
				Vector2(-3, -2),
				Vector2(-3, -11.5),
				Vector2(-0.5, -14),
				Vector2(6.5, -14),
				Vector2(11, -6)
			]
		),
		Color("ff6d00"),
		1.5
	)
	b.line(Vector2(-13, 5.5), Vector2(13, 5.5), Color("ff6d00"), 1.5)


## A battered hull smokes.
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


func _lamp_mount() -> Vector2:
	return Vector2(11 * float(facing), -5)


## The lamp's light is warm at Mk1 and whitens with every level.
func _lamp_color() -> Color:
	var lamp_lvl: int = levels["lamp"]
	return Color("ffe08a").lerp(Color("d6f4ff"), lamp_lvl / 5.0)


## This thruster level's first colour in FLAME.
func _flame_row() -> int:
	var thr: int = levels["thruster"]
	return (thr >> 1) * 3


func _chassis_outline() -> PackedVector2Array:
	return _shape(
		[Vector2(-13, 5), Vector2(-13, -2), Vector2(10, -2), Vector2(13, 1), Vector2(13, 5)]
	)


func _cab_outline() -> PackedVector2Array:
	return _shape(
		[
			Vector2(-2, -2),
			Vector2(-2, -11),
			Vector2(0, -13),
			Vector2(6, -13),
			Vector2(10, -6),
			Vector2(10, -2)
		]
	)


## Points given for a rig facing right, flipped to the way it faces.
func _shape(pts: Array[Vector2]) -> PackedVector2Array:
	var out := PackedVector2Array()
	for pt in pts:
		out.append(Vector2(pt.x * facing, pt.y))
	return out


## A rectangle spanning x0..x1 on a rig facing right, flipped to the way it faces.
func _box(x0: float, x1: float, y: float, height: float) -> Rect2:
	return Rect2(minf(x0 * facing, x1 * facing), y, absf(x1 - x0), height)


## A part's accent colour at its current level.
func _tint(key: String) -> Color:
	var c: Color = TIER_TINT[levels[key]]
	return c.darkened(0.6) if state == State.DOWNED else c


## The drill gets longer, wider and more finely fluted with each level, gains a
## collar at Mk2, cutter teeth at Mk4, a glowing tip at Mk5 and a bright core at Mk6.
func _draw_drill(base: Vector2, dir: Vector2, spin: float) -> void:
	var perp := Vector2(-dir.y, dir.x)
	var lvl: int = levels["drill"]
	var tint := _tint("drill")
	var half := 6.0 + 0.4 * lvl
	var length := 11.0 + 1.2 * lvl
	var tip := base + dir * length
	_batch.convex(PackedVector2Array([base + perp * half, base - perp * half, tip]), tint)
	_batch.convex(
		PackedVector2Array([base + perp * half, base + perp * 1.0, tip]), tint.lightened(0.35)
	)
	var flutes := 3 + (lvl >> 1)
	for k in flutes:
		var t := (k + spin) / flutes
		var c := base + dir * (t * (length - 1.0))
		var w := (1.0 - t) * half
		_batch.line(c + perp * w, c - perp * w, tint.darkened(0.55), 1.5)
	if lvl >= 3:
		for s: float in [-1.0, 1.0]:
			for t: float in [0.2, 0.5]:
				var e := base + dir * (length * t) + perp * (s * half * (1.0 - t))
				_batch.convex(
					PackedVector2Array(
						[e - dir * 2.0, e + dir * 2.0, e + perp * (s * 3.0) + dir * 0.5]
					),
					tint.lightened(0.2)
				)
	if lvl >= 1:
		_batch.line(base + perp * (half + 1.0), base - perp * (half + 1.0), Color("343a40"), 3.0)
		_batch.line(
			base + perp * (half + 1.0) + dir * 1.5,
			base - perp * (half + 1.0) + dir * 1.5,
			tint.darkened(0.15),
			1.0
		)
	if state == State.DOWNED:
		return
	if lvl >= 5:
		_batch.line(base + dir * 2.0, tip, Color(1, 1, 1, 0.65), 1.0)
	if lvl >= 4:
		_batch.circle(tip, 3.2, Color(tint, 0.3 + 0.2 * sin(anim * 8.0)))
		_batch.circle(tip, 1.3, Color(1, 1, 1, 0.9))
