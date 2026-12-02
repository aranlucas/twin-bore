# gdlint: disable=max-file-lines
# The rig's procedural art, one look per upgrade level, lives with its logic.
class_name Rig
extends Node2D
## One player's drilling rig. Uses its own grid collision (AABB vs tiles)
## instead of the physics engine, so digging can snap cleanly to cells.

enum State { NORMAL, DIGGING, MENU, DOWNED }

const HX := 13.0
const HY := 13.0
const GRAVITY := 900.0
const MAX_FALL := 900.0
const MOVE_SPEED := 170.0
const THRUST := 1700.0
const MAX_RISE := 240.0
const SAFE_IMPACT := 480.0
const DIG_BASE := 0.3
const EPS := 0.01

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

const ICE_GRIP := 130.0  # ground acceleration on ice (900 on rock)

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
var blocked_side := 0
var facing := 1
var state := State.NORMAL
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
var earned := 0
var at_depot := false
var at_lift := false
var ram_t := 0.0  # >0 while grinding against the stunned Warden
var thrusting := false
var menu_index := 0

var dig_cell := Vector2i.ZERO
var dig_dir := Vector2i.DOWN
var dig_from := Vector2.ZERO
var dig_t := 0.0
var down_timer := 0.0
var down_reason := ""
var rescue_t := 0.0
var assist_hold := 0.0
var assist_armed := false
var recall_cd := 0.0
var anim := 0.0
var msg := ""
var msg_t := 0.0
var _boulder_hint_t := 0.0
var _heat_hint_t := 0.0
var _batch := TriBatch.new()

## Where this node stood at the start of the current physics tick. With
## physics interpolation on it is drawn between there and `position`.
var _prev_pos := Vector2.ZERO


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
		* (1.35 if game.perk_active(Game.PERK_TANDEM) else 1.0)
		* (1.3 if game.has_relic("coil") else 1.0)
		* (2.0 if game.bursting() else 1.0)
	)


func thrust_mult() -> float:
	var m := stat("thruster")
	if carrying_core and not game.linked:
		m *= CORE_LIFT
	return m


func partner() -> Rig:
	return game.partner(self)


func say(text: String, secs := 2.5) -> void:
	msg = text
	msg_t = secs


func _ready() -> void:
	z_index = 5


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
	if game.frozen():
		velocity = Vector2.ZERO
		thrusting = false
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
	queue_redraw()


# --- movement ----------------------------------------------------------------


func _process_normal(dt: float) -> void:
	var ix := Input.get_axis(prefix + "left", prefix + "right")
	var want_up := Input.is_action_pressed(prefix + "up")
	var want_down := Input.is_action_pressed(prefix + "down")
	var dir := int(signf(ix))
	if dir != 0:
		facing = dir

	var floor_t := (
		world.get_tile(world.cell_of(position) + Vector2i.DOWN) if on_floor else World.AIR
	)
	var grip := 500.0
	if on_floor:
		grip = ICE_GRIP if floor_t == World.ICE else 900.0
	velocity.x = move_toward(velocity.x, ix * MOVE_SPEED, grip * dt)
	thrusting = want_up and fuel > 0.0
	velocity.y += GRAVITY * dt
	if thrusting:
		velocity.y -= THRUST * thrust_mult() * dt
	velocity.y = clampf(velocity.y, -MAX_RISE * maxf(thrust_mult(), 0.5), MAX_FALL)

	var was_floor := on_floor
	var impact := velocity.y
	_move_x(velocity.x * dt)
	_move_y(velocity.y * dt)
	if on_floor and not was_floor and impact > SAFE_IMPACT:
		game.fx.burst(position + Vector2(0, HY), Color("8d99ae"), 8, 120.0)
		if not game.has_relic("gyro"):
			damage((impact - SAFE_IMPACT) * 0.09, "Hard landing!")
			if state != State.NORMAL:
				return
	if on_floor:
		var under := world.cell_of(position).y + 1
		for cx in range(
			floori((position.x - HX) / World.TILE), floori((position.x + HX) / World.TILE) + 1
		):
			game.crumble(Vector2i(cx, under))

	at_depot = (
		on_floor
		and world.cell_of(position).y == -1
		and world.depot_rect().grow_individual(-4, 0, -4, 0).has_point(Vector2(position.x, -16))
	)

	if not at_depot:
		var burn := 0.5
		if absf(velocity.x) > 5.0:
			burn += 0.8
		if thrusting:
			burn += 2.2 * (0.6 if game.perk_active(Game.PERK_SLIPSTREAM) else 1.0)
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
		if want_down and dir == 0:
			_try_dig(Vector2i.DOWN)
		elif dir != 0 and blocked_side == dir:
			_try_dig(Vector2i(dir, 0))


func _move_x(dx: float) -> void:
	blocked_side = 0
	if dx == 0.0:
		return
	position.x += dx
	var y0 := floori((position.y - HY) / World.TILE)
	var y1 := floori((position.y + HY) / World.TILE)
	if dx > 0.0:
		var cx := floori((position.x + HX) / World.TILE)
		for cy in range(y0, y1 + 1):
			if world.is_solid_cell(Vector2i(cx, cy)):
				position.x = cx * World.TILE - HX - EPS
				velocity.x = 0.0
				blocked_side = 1
				return
	else:
		var cx := floori((position.x - HX) / World.TILE)
		for cy in range(y0, y1 + 1):
			if world.is_solid_cell(Vector2i(cx, cy)):
				position.x = (cx + 1) * World.TILE + HX + EPS
				velocity.x = 0.0
				blocked_side = -1
				return


func _move_y(dy: float) -> void:
	on_floor = false
	if dy == 0.0:
		return
	position.y += dy
	var x0 := floori((position.x - HX) / World.TILE)
	var x1 := floori((position.x + HX) / World.TILE)
	if dy > 0.0:
		var cy := floori((position.y + HY) / World.TILE)
		for cx in range(x0, x1 + 1):
			if world.is_solid_cell(Vector2i(cx, cy)):
				position.y = cy * World.TILE - HY - EPS
				velocity.y = 0.0
				on_floor = true
				return
	else:
		var cy := floori((position.y - HY) / World.TILE)
		for cx in range(x0, x1 + 1):
			if world.is_solid_cell(Vector2i(cx, cy)):
				position.y = (cy + 1) * World.TILE + HY + EPS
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


func _try_dig(dir: Vector2i) -> void:
	var target := world.cell_of(position) + dir
	var t := world.get_tile(target)
	if not world.is_diggable(t):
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


func _process_dig(dt: float) -> void:
	var t := world.get_tile(dig_cell)
	if t == World.AIR:  # partner (or a blast) got there first
		state = State.NORMAL
		return
	dig_t += dt * drill_power() / (DIG_BASE * world.hardness(t))
	_burn(1.6 * dt)
	if state != State.DIGGING:
		return
	var target := world.cell_center(dig_cell)
	position = dig_from.lerp(target, clampf(dig_t, 0.0, 1.0))
	if randf() < 0.5:
		game.fx.burst(position + Vector2(dig_dir) * 16.0, World.BASE_COLOR[t], 1, 90.0)
	if dig_t >= 1.0:
		_finish_dig(t, target)


func _finish_dig(t: int, target: Vector2) -> void:
	world.set_tile(dig_cell, World.AIR)
	position = target
	velocity = Vector2.ZERO
	state = State.NORMAL
	game.fx.burst(target, World.BASE_COLOR[t], 8, 140.0)
	game.note_dig(self, world.is_ore(t))
	if world.is_ore(t):
		if cargo.size() < cargo_cap():
			cargo.append(t)
			var double := game.has_relic("lucky") and randf() < 0.25 and cargo.size() < cargo_cap()
			if double:
				cargo.append(t)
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


func _burn(amount: float) -> void:
	if game.bursting():
		return
	fuel = maxf(fuel - amount, 0.0)
	if fuel <= 0.0:
		go_down("Out of fuel!")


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


func damage(amount: float, reason: String) -> void:
	if state == State.DOWNED:
		return
	if game.bursting():
		amount *= 0.5
	hull -= amount
	game.fx.text(position + Vector2(0, -24), "-%d hull" % int(ceilf(amount)), Color("ff6b6b"))
	if hull <= 0.0:
		_hull_gone(reason)
	else:
		say(reason, 1.5)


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


func revive(fuel_amount: float) -> void:
	state = State.NORMAL
	rescue_t = 0.0
	fuel = maxf(fuel, fuel_amount)
	hull = maxf(hull, max_hull() * 0.3)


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


func _draw() -> void:
	var shake := Vector2.ZERO
	if state == State.DIGGING or ram_t > 0.0:
		shake = Vector2(randf_range(-1, 1), randf_range(-1, 1))
	var b := _batch
	b.xform = Transform2D(0.0, shake)
	var downed := state == State.DOWNED
	var body := body_color if not downed else body_color.darkened(0.6)
	var dark := body.darkened(0.45)
	var lite := body.lightened(0.3)
	var f := float(facing)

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

	# Headlamp beam.
	var lamp_lvl: int = levels["lamp"]
	var lamp_pos := Vector2(11 * f, -5)
	var lamp_col := Color("ffe08a").lerp(Color("d6f4ff"), lamp_lvl / 5.0)
	if not downed:
		# A beam that fades out along its length, with a brighter core.
		# Better lamps throw a longer, wider, whiter beam.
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

	# Thruster flames grow, and burn from orange through yellow to blue.
	var thr: int = levels["thruster"]
	var flame_row := (thr >> 1) * 3  # this level's row in FLAME
	if thrusting and state == State.NORMAL:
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
					[
						Vector2(sx - fw * 0.5, 12),
						Vector2(sx + fw * 0.5, 12),
						Vector2(sx, 12 + fl * 0.6)
					]
				),
				FLAME[flame_row + 2]
			)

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

	# Tracks: a belt slung round a drive sprocket, an idler and two road wheels.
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

	# Thruster nozzles flare wider with each level; from Mk4 a pilot light stays lit.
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

	# Fuel tank on the back: an upright cylinder with a domed cap in its level's
	# colour. It gets taller each level, gains a second strap and a sight glass at
	# Mk3, and a reserve canister slung underneath at Mk4.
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

	# Chassis: a low body with a sloped nose and the drill's gearbox on the front.
	var edge := dark.darkened(0.3)
	var chassis := _shape(
		[Vector2(-13, 5), Vector2(-13, -2), Vector2(10, -2), Vector2(13, 1), Vector2(13, 5)]
	)
	b.convex(chassis, body.darkened(0.2))
	b.rect(Rect2(-13, 2, 26, 3), dark)
	b.polyline(chassis, edge, 1.5)
	b.line(Vector2(-12 * f, -1.5), Vector2(9.5 * f, -1.5), lite, 1.0)
	for i in 3:
		b.rect(_box(-11.5 + i * 2.0, -10.5 + i * 2.0, 0, 2), edge)  # engine vents
	b.rect(_box(8, 13, -3, 8), Color("495057") if not downed else Color("2b2d30"))
	b.rect(_box(8, 13, -3, 1.5), Color("868e96") if not downed else Color("3a3d40"))
	b.rect(_box(10, 11.5, 0.5, 1.5), Color("212529"))

	# Cargo bay: a hopper behind the cab that gets taller each level and shows its ore.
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

	# Exhaust stack between the hopper and the cab.
	b.rect(_box(-4, -2, -16, 14), Color("495057") if not downed else Color("2b2d30"))
	b.rect(_box(-4.5, -1.5, -17, 2), Color("343a40"))

	# Cab with a raked windscreen.
	var cab := _shape(
		[
			Vector2(-2, -2),
			Vector2(-2, -11),
			Vector2(0, -13),
			Vector2(6, -13),
			Vector2(10, -6),
			Vector2(10, -2)
		]
	)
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

	# Hull plating: a riveted belt at Mk2, an armoured cab at Mk3, a side panel at
	# Mk4, a track skirt at Mk5 and a glowing trim at Mk6.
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
		b.polyline(cab, trim, 1.0)
		b.polyline(chassis, trim, 1.0)

	# Lamps: a bigger lens each level, a roof spotlight at Mk3 and a light bar at Mk5.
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

	# Antenna: its tip shows the link.
	b.line(Vector2(2 * f, -13), Vector2(3 * f, -20), Color("adb5bd"), 1.0)
	var tip := Color("80ed99") if game.linked else Color("8d99ae")
	if downed:
		tip = Color("ff595e")
	b.circle(Vector2(3 * f, -20), 1.8, tip)
	if heat_shield:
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

	# A battered hull smokes.
	if not downed and hull < max_hull() * 0.3:
		for i in 2:
			var sp := Vector2(
				sin(anim * 3.0 + i * 2.0) * 4.0 - 3 * f, -18.0 - fmod(anim * 26.0 + i * 11.0, 22.0)
			)
			b.circle(sp, 3.5, Color(0.2, 0.2, 0.2, 0.45))

	if downed:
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

	b.flush(get_canvas_item())
	var font := ThemeDB.fallback_font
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
