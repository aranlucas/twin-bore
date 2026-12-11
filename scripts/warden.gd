class_name Warden
extends Node2D
## The machine that guards the heart of the Hollow, and the game's finale.
## Its shield only drops while both rigs stand on the two lit floor switches;
## then it falls stunned and can be ground down with drills and blast charges.
## Three shields, three phases, each angrier than the last.

enum State { DORMANT, SHIELDED, STUNNED, DYING, DEAD }

const PHASES := 3
const PHASE_HP := 260.0
const STUN_TIME := 9.0
const RADIUS := 38.0
const HOVER := 132.0  # px above the floor while shielded
const BEAM_DAMAGE := 45.0
const WAVE_DAMAGE := 35.0
const BUMP_DAMAGE := 20.0
const BLAST_DAMAGE := 60.0
const RAM_DPS := 14.0  # times sqrt(drill power), per rig
const WAVE_SPEED := 340.0
const SLEEP_AFTER := 6.0  # seconds with nobody in the hall before it resets
const ATTACK_EVERY: Array[float] = [3.2, 2.7, 2.2]
const PHASE_COLOR: Array[Color] = [Color("2dd4bf"), Color("fbbf24"), Color("f43f5e")]
## Which two of the four floor switches can light up together (indices into
## World.arena_switches, left to right).
const PAIRS: Array[Vector2i] = [
	Vector2i(0, 3), Vector2i(1, 2), Vector2i(0, 2), Vector2i(1, 3), Vector2i(0, 1), Vector2i(2, 3)
]

var game: Game
var state := State.DORMANT
var phase := 0
var hp := PHASE_HP
## The two floor switches that must be held right now.
var active: Array[Vector2i] = []
var beams: Array[Beam] = []
var waves: Array[Wave] = []
var attack_t := 2.5  # seconds until the next attack
var attack_n := 0  # attacks so far: from the second phase every other one is a slam
var slam_t := 0.0  # seconds left of the dive to the floor that sends out shockwaves
var stun_t := 0.0  # seconds of stun left
var hold_t := 0.0  # how long both switches have been held
var idle_t := 0.0  # how long the hall has been empty
var die_t := 0.0  # seconds left of the death throes
var anim := 0.0  # a running clock for everything that bobs, spins and blinks
## rig → seconds before its shield bump can hurt again
var bump_cd: Dictionary[Rig, float] = {}
var floor_y := 0.0
var left_x := 0.0
var right_x := 0.0
var home := Vector2.ZERO

var _pair := -1
var _rng := RandomNumberGenerator.new()
var _batch := TriBatch.new()

## Where this node stood at the start of the current physics tick. With
## physics interpolation on it is drawn between there and `position`.
var _prev_pos := Vector2.ZERO


## A floor-to-ceiling beam: a warning stripe first, then it fires.
class Beam:
	var x: float
	var t: float  ## warning time left
	var fire: float  ## firing time left
	var hit: Array[Rig] = []

	func _init(p_x: float, warn: float, p_fire: float) -> void:
		x = p_x
		t = warn
		fire = p_fire


## A shockwave rolling along the floor after a slam.
class Wave:
	var x: float
	var dir: float
	var hit: Array[Rig] = []

	func _init(p_x: float, p_dir: float) -> void:
		x = p_x
		dir = p_dir


func _ready() -> void:
	z_index = 12
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # for the MSDF font
	var rect := game.world.arena_rect
	floor_y = float(game.world.arena_floor * World.TILE)
	left_x = float(rect.position.x * World.TILE)
	right_x = float(rect.end.x * World.TILE)
	home = Vector2((left_x + right_x) * 0.5, floor_y - HOVER)
	teleport(home)


func color() -> Color:
	return PHASE_COLOR[mini(phase, PHASES - 1)]


func awake() -> bool:
	return state == State.SHIELDED or state == State.STUNNED or state == State.DYING


## Rigs that are up and inside the hall.
func fighters() -> Array[Rig]:
	var out: Array[Rig] = []
	for r in game.rigs:
		if r.state != Rig.State.DOWNED and game.world.in_arena(r.position):
			out.append(r)
	return out


func wake() -> void:
	if state != State.DORMANT:
		return
	state = State.SHIELDED
	attack_t = 2.5
	idle_t = 0.0
	_pick_switches()
	game.show_card("THE WARDEN", "Both rigs: hold the two lit switches to break its shield.", 5.0)
	game.shake(position, 10.0)
	game.fx.ring(position, color(), 200.0)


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


## The hall effects are drawn in world space against the interpolated body, so
## while they're on screen they need redrawing every frame, not every tick.
func _process(_dt: float) -> void:
	if awake():
		queue_redraw()


func _physics_process(dt: float) -> void:
	_prev_pos = position
	anim += dt
	for r: Rig in bump_cd.keys():
		bump_cd[r] = maxf(bump_cd[r] - dt, 0.0)
	if game.frozen():
		queue_redraw()
		return
	match state:
		State.DORMANT:
			if not fighters().is_empty():
				wake()
		State.SHIELDED:
			_hover(dt)
			_attacks(dt)
			_update_beams(dt)
			_update_waves(dt)
			_bump()
			_check_switches(dt)
			_check_idle(dt)
		State.STUNNED:
			position.y = move_toward(position.y, floor_y - RADIUS - 6.0, 300.0 * dt)
			_ram(dt)
			stun_t -= dt
			if hp <= 0.0:
				_next_phase()
			elif stun_t <= 0.0:
				_reshield()
				game.say_all("The Warden's shield is back. Hit the switches again!", 3.0)
			else:
				_check_idle(dt)
		State.DYING:
			die_t -= dt
			if _rng.randf() < 0.35:
				var p := position + Vector2(_rng.randf_range(-40, 40), _rng.randf_range(-40, 40))
				game.fx.burst(p, Color("ffd166") if _rng.randf() < 0.5 else color(), 14, 260.0)
				game.fx.ring(p, Color("fff3b0"), 40.0)
				game.shake(position, 9.0)
			if die_t <= 0.0:
				state = State.DEAD
				position.y = floor_y - 20.0
				game.fx.ring(position, Color.WHITE, 320.0)
				game.shake(position, 18.0)
				game.warden_defeated()
	queue_redraw()


# --- movement & attacks -----------------------------------------------------------


func _hover(dt: float) -> void:
	var targets := fighters()
	var tx := home.x
	if not targets.is_empty():
		tx = 0.0
		for r in targets:
			tx += r.position.x / targets.size()
	position.x = move_toward(
		position.x, clampf(tx, left_x + 90.0, right_x - 90.0), (50.0 + 22.0 * phase) * dt
	)
	var ty := home.y + sin(anim * 1.5) * 10.0
	if slam_t > 0.0:
		ty = floor_y - 96.0
	position.y = move_toward(position.y, ty, 220.0 * dt)


func _attacks(dt: float) -> void:
	if slam_t > 0.0:
		slam_t -= dt
		if slam_t <= 0.0:
			for dir: float in [-1.0, 1.0]:
				waves.append(Wave.new(position.x, dir))
			game.shake(position, 10.0)
			game.fx.burst(Vector2(position.x, floor_y), color(), 24, 240.0)
		return
	attack_t -= dt
	if attack_t > 0.0:
		return
	attack_t = ATTACK_EVERY[phase]
	attack_n += 1
	var slam := phase >= 1 and attack_n % 2 == 0
	if slam:
		slam_t = 0.7
	if not slam or phase == 2:
		_beam_volley()


func _beam_volley() -> void:
	var xs: Array[float] = []
	for r in fighters():
		xs.append(game.world.cell_center(game.world.cell_of(r.position)).x)
	for i in phase + 1:
		xs.append(
			(
				floorf(_rng.randf_range(left_x, right_x - 1.0) / World.TILE) * World.TILE
				+ World.TILE * 0.5
			)
		)
	for x in xs:
		beams.append(Beam.new(x, 1.0 - 0.1 * phase, 0.35))


func _update_beams(dt: float) -> void:
	var i := 0
	while i < beams.size():
		var b := beams[i]
		if b.t > 0.0:
			b.t -= dt
			if b.t <= 0.0:
				game.shake(Vector2(b.x, floor_y), 4.0)
		else:
			b.fire -= dt
			for r in game.rigs:
				if (
					r.state != Rig.State.DOWNED
					and game.world.in_arena(r.position)
					and absf(r.position.x - b.x) < 18.0
					and not b.hit.has(r)
				):
					b.hit.append(r)
					r.damage(BEAM_DAMAGE, "Warden beam!")
		if b.t <= 0.0 and b.fire <= 0.0:
			beams.remove_at(i)
		else:
			i += 1


func _update_waves(dt: float) -> void:
	var i := 0
	while i < waves.size():
		var w := waves[i]
		w.x += w.dir * WAVE_SPEED * dt
		for r in game.rigs:
			if (
				r.state != Rig.State.DOWNED
				and r.position.y > floor_y - 30.0
				and absf(r.position.x - w.x) < 16.0
				and not w.hit.has(r)
			):
				w.hit.append(r)
				r.damage(WAVE_DAMAGE, "Shockwave! Thrust over it.")
		if w.x < left_x or w.x > right_x:
			waves.remove_at(i)
		else:
			i += 1


## Touching the shield burns and throws the rig clear.
func _bump() -> void:
	for r in fighters():
		if r.position.distance_to(position) < RADIUS + 20.0 and bump_cd.get(r, 0.0) <= 0.0:
			bump_cd[r] = 1.0
			r.damage(BUMP_DAMAGE, "The shield burns!")
			r.velocity = (r.position - position).normalized() * 340.0
			game.fx.burst(r.position, color(), 10, 180.0)


func _check_switches(dt: float) -> void:
	if game.switches_held(active) < 2:
		hold_t = 0.0
		return
	hold_t += dt
	if hold_t >= 0.4:
		stun()


## The shield drops: for STUN_TIME seconds the Warden can be hurt.
func stun() -> void:
	state = State.STUNNED
	stun_t = STUN_TIME
	beams.clear()
	waves.clear()
	slam_t = 0.0
	game.fx.ring(position, color(), 160.0)
	game.fx.burst(position, color(), 40, 300.0)
	game.shake(position, 12.0)
	game.say_all("SHIELD DOWN! Ram it with your drills - blast charges hit hard.", 3.5)


func _ram(dt: float) -> void:
	for r in fighters():
		if r.position.distance_to(position) < RADIUS + 30.0:
			hp -= RAM_DPS * sqrt(r.drill_power()) * dt
			r.ram_t = 0.15
			if _rng.randf() < 0.5:
				game.fx.burst(r.position.lerp(position, 0.5), Color("ffd166"), 2, 200.0)
			game.shake(position, 2.0)


func blast_hit(origin: Vector2, by: Rig) -> void:
	if origin.distance_to(position) > RADIUS + 80.0:
		return
	if state == State.STUNNED:
		hp -= BLAST_DAMAGE
		game.fx.text(position + Vector2(0, -50), "-%d" % int(BLAST_DAMAGE), Color("ffd166"))
		game.fx.burst(position, Color("ffd166"), 20, 260.0)
	elif state == State.SHIELDED:
		by.say("The shield shrugs it off. Hold the lit switches first!", 2.5)


func _next_phase() -> void:
	phase += 1
	game.fx.ring(position, Color.WHITE, 220.0)
	game.shake(position, 14.0)
	if phase >= PHASES:
		state = State.DYING
		die_t = 3.2
		game.say_all("THE WARDEN IS BREAKING APART!", 4.0)
		return
	hp = PHASE_HP
	_reshield()
	game.add_xp(50)
	game.say_all(
		"Shield %d of %d shattered! It re-forms, angrier.  +50 sync" % [phase, PHASES], 3.5
	)


func _reshield() -> void:
	state = State.SHIELDED
	hold_t = 0.0
	attack_t = 1.6
	_pick_switches()
	for r in fighters():
		if r.position.distance_to(position) < 150.0:
			r.velocity = (r.position - position).normalized() * 380.0 + Vector2(0, -160)
	game.fx.ring(position, color(), 180.0)


func _pick_switches() -> void:
	var all := game.world.arena_switches
	var pick := _rng.randi_range(0, PAIRS.size() - 1)
	if pick == _pair:
		pick = (pick + 1) % PAIRS.size()
	_pair = pick
	active = [all[PAIRS[pick].x], all[PAIRS[pick].y]]


## With nobody left standing in the hall, the Warden powers down and mends
## the shield it was on, so a wiped team has to earn that phase again.
func _check_idle(dt: float) -> void:
	if not fighters().is_empty():
		idle_t = 0.0
		return
	idle_t += dt
	if idle_t < SLEEP_AFTER:
		return
	state = State.DORMANT
	hp = PHASE_HP
	idle_t = 0.0
	beams.clear()
	waves.clear()
	slam_t = 0.0
	active.clear()
	teleport(home)
	game.say_all("The Warden powers down and mends itself.", 3.5)


# --- drawing ---------------------------------------------------------------------


func _draw() -> void:
	var col := color()
	var b := _batch
	_draw_hall(col)

	if state == State.DEAD:
		_draw_body(Color("23232e"), Color("15151c"), col.darkened(0.7), false)
		b.flush(get_canvas_item())
		return
	var jitter := Vector2.ZERO
	if state == State.DYING or state == State.STUNNED:
		jitter = Vector2(randf_range(-2, 2), randf_range(-2, 2))
	b.xform = Transform2D(0.0, jitter)

	if state == State.SHIELDED:
		b.circle(Vector2.ZERO, RADIUS + 16.0, Color(col, 0.10))
		for i in 3:
			var a0 := anim * 1.4 + i * TAU / 3.0
			b.arc(Vector2.ZERO, RADIUS + 16.0, a0, a0 + 1.5, 16, Color(col, 0.85), 3.0)
		if slam_t > 0.0:
			b.arc(Vector2.ZERO, RADIUS + 24.0, 0.3, PI - 0.3, 16, Color(1, 1, 1, 0.8), 4.0)

	var shell := Color("3d405b")
	var plate := Color("2b2d42")
	if state == State.DYING and fmod(anim, 0.16) < 0.08:
		shell = Color.WHITE
	_draw_body(shell, plate, col, state != State.DORMANT)

	if state == State.STUNNED:
		b.arc(
			Vector2.ZERO,
			RADIUS + 10.0,
			-PI / 2,
			-PI / 2 + TAU * stun_t / STUN_TIME,
			32,
			Color("ffd166"),
			3.0
		)
		b.flush(get_canvas_item())
		draw_set_transform(jitter)
		draw_string(
			Game.ui_font(),
			Vector2(-60, -RADIUS - 20),
			"RAM IT!",
			HORIZONTAL_ALIGNMENT_CENTER,
			120,
			16,
			Color("ffd166")
		)
		draw_set_transform(Vector2.ZERO)
	b.xform = Transform2D.IDENTITY
	b.flush(get_canvas_item())


## The lit switches' beacons, the beams and the shockwaves.
func _draw_hall(col: Color) -> void:
	var w := game.world
	var b := _batch
	# These sit still in the world while the body is drawn interpolated.
	b.xform = Transform2D(0.0, -visual_position())
	if state == State.SHIELDED:
		for sw in active:
			var c := w.cell_center(sw)
			var on := game.switch_occupant(sw) != null
			var sc := Color("80ed99") if on else col
			b.rect(
				Rect2(c.x - 14, c.y - 16 - 150, 28, 150), Color(sc, 0.10 + 0.06 * sin(anim * 5.0))
			)
			b.arc(c + Vector2(0, -16), 16.0 + sin(anim * 5.0) * 3.0, PI, TAU, 16, sc, 3.0)
			b.tri(
				c + Vector2(-7, -50 + sin(anim * 5.0) * 4.0),
				c + Vector2(7, -50 + sin(anim * 5.0) * 4.0),
				c + Vector2(0, -38 + sin(anim * 5.0) * 4.0),
				sc
			)
	var top := float(w.arena_rect.position.y * World.TILE)
	for beam in beams:
		var x := beam.x
		if beam.t > 0.0:
			var a := 0.25 + 0.35 * absf(sin(anim * 22.0))
			b.rect(Rect2(x - 15, top, 30, floor_y - top), Color(1, 0.2, 0.25, a * 0.35))
			b.line(Vector2(x, top), Vector2(x, floor_y), Color(1, 0.3, 0.3, a), 2.0)
		else:
			b.rect(Rect2(x - 17, top, 34, floor_y - top), Color(col, 0.55))
			b.rect(Rect2(x - 8, top, 16, floor_y - top), Color(1, 1, 1, 0.9))
	for wv in waves:
		var x := wv.x
		var d := wv.dir
		b.tri(
			Vector2(x - d * 26.0, floor_y),
			Vector2(x, floor_y - 26.0),
			Vector2(x + d * 8.0, floor_y),
			Color(col, 0.85)
		)
		b.tri(
			Vector2(x - d * 12.0, floor_y),
			Vector2(x, floor_y - 14.0),
			Vector2(x + d * 4.0, floor_y),
			Color(1, 1, 1, 0.9)
		)
	b.xform = Transform2D.IDENTITY


func _draw_body(shell: Color, plate: Color, col: Color, alive: bool) -> void:
	var b := _batch
	var pts := PackedVector2Array()
	for i in 8:
		pts.append(Vector2.from_angle(i * TAU / 8.0 + PI / 8.0) * RADIUS)
	b.convex(pts, shell)
	pts.append(pts[0])
	b.polyline(pts, plate.darkened(0.4), 3.0)
	# Rotating fins.
	for i in 4:
		var a := (anim * 0.8 if alive else 0.4) + i * TAU / 4.0
		var d := Vector2.from_angle(a)
		b.tri(
			d * (RADIUS - 6.0) + d.orthogonal() * 7.0,
			d * (RADIUS + 12.0),
			d * (RADIUS - 6.0) - d.orthogonal() * 7.0,
			plate
		)
	b.circle(Vector2.ZERO, 24.0, plate)
	b.arc(Vector2.ZERO, 24.0, 0, TAU, 24, col.darkened(0.3), 2.0)
	# The eye follows the nearest rig.
	if alive and state != State.STUNNED:
		var look := Vector2.DOWN
		var best := INF
		for r in game.rigs:
			var d := r.position.distance_to(position)
			if d < best:
				best = d
				look = (r.position - position).normalized()
		b.circle(Vector2.ZERO, 14.0, Color("f8f9fa"))
		b.circle(look * 6.0, 7.0, col)
		b.circle(look * 7.0, 3.0, Color("0b0a0f"))
	elif alive:
		b.circle(Vector2.ZERO, 14.0, Color("6c757d") if fmod(anim, 0.3) < 0.15 else Color("adb5bd"))
		b.line(Vector2(-8, -8), Vector2(8, 8), Color("212529"), 3.0)
		b.line(Vector2(-8, 8), Vector2(8, -8), Color("212529"), 3.0)
	else:
		b.line(Vector2(-12, 0), Vector2(12, 0), col.darkened(0.2), 3.0)
	# One pip per shield still standing.
	for i in PHASES:
		var p := Vector2(-14.0 + i * 14.0, RADIUS - 9.0)
		b.circle(p, 4.0, plate.darkened(0.5))
		if alive and i >= phase:
			b.circle(p, 2.8, PHASE_COLOR[i])
