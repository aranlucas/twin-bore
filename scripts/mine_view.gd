class_name MineView
extends Node3D
## Each player has a perspective cutaway through the same three-seam mine.
## The off-axis lens keeps the active face registered with the canvas (tags,
## hit markers, HUD light mask), while deeper geometry has real parallax.

const STRIDE := 1.25
const LENS_DISTANCE := 17.0
const SPECIAL: Dictionary[int, String] = {
	World.PLATE: "Plate",
	World.SWITCH: "Switch",
	World.LIFT: "Lift",
	World.VAULT: "Vault",
	World.CORE: "Core",
	World.RELIC: "Relic",
	World.MAGMA: "Lava",
	World.ICE: "Ice",
	World.CRUMBLE: "Fault",
}
const STONE: Dictionary[int, Color] = {
	World.DIRT: Color("a45f41"),
	World.GRASS: Color("996042"),
	World.CLAY: Color("ac513c"),
	World.STONE: Color("747893"),
	World.BASALT: Color("53445e"),
	World.BEDROCK: Color("372b42"),
	World.SHALE: Color("586c96"),
	World.GEODE: Color("665297"),
	World.OBSIDIAN: Color("433655"),
	World.MOSS: Color("466685"),
}
var game: Game
var rig: Rig
var tracker: Camera2D
var terrain := MineBatch.new()
var scenery := MineBatch.new()
var moving := MineBatch.new()
var lens := Camera3D.new()
var env := Environment.new()
var lamps: Array[OmniLight3D] = []
var _last_region := Rect2i()
var _revision := -1
var _layer := -1
var _level := -1
var _look := 0.0
var _cuts: Dictionary[Vector3i, Rig] = {}


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_priority = 5
	add_child(terrain)
	add_child(scenery)
	add_child(moving)
	add_child(lens)
	lens.current = true
	lens.environment = env
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("d3dfff")
	env.ambient_light_energy = 0.445
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-43, -32, 0)
	sun.light_color = Color("fff0d2")
	sun.light_energy = .84
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 29
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun)
	for i in 2:
		var lamp := OmniLight3D.new()
		add_child(lamp)
		lamps.append(lamp)


func _process(dt: float) -> void:
	var center := tracker.get_screen_center_position() / World.TILE
	var span := get_viewport().get_visible_rect().size / tracker.zoom / World.TILE
	if span.y <= 0:
		return
	var depth := -rig.visual_seam() * STRIDE
	_look = lerpf(_look, rig.velocity.x / Rig.MOVE_SPEED, 1.0 - exp(-dt * 4.0))
	var eye := Vector2(5.3 + _look * 1.7, 6.3)
	lens.position = Vector3(center.x + eye.x, -center.y + eye.y, depth + LENS_DISTANCE)
	lens.set_frustum(span.y / LENS_DISTANCE, -eye / LENS_DISTANCE, 1.0, 100.0)
	if game.level != _level:
		_build_scenery()
		_level = game.level
	var region := Rect2i(Vector2i((center - span * 0.5).floor()), Vector2i(span.ceil())).grow(3)
	var rev := 0
	for slice in game.seams:
		rev += slice.revision
	var layer := rig.world.seam
	get_viewport().canvas_cull_mask = 1 | (2 << layer)
	var cuts: Dictionary[Vector3i, Rig] = {}
	for r in game.rigs:
		if r.state == Rig.State.DIGGING and r.dig_seam >= layer:
			cuts[Vector3i(r.dig_cell.x, r.dig_cell.y, r.dig_seam)] = r
	if region != _last_region or rev != _revision or layer != _layer or cuts != _cuts:
		_cuts = cuts
		_build_terrain(region, layer)
		_last_region = region
		_revision = rev
		_layer = layer
	_animate(center, depth)


func _build_terrain(region: Rect2i, layer: int) -> void:
	terrain.begin()
	for y in range(maxi(0, region.position.y), region.end.y):
		for x in range(region.position.x, region.end.x):
			var cell := Vector2i(x, y)
			if layer == 0 and game.world.arena_rect.has_point(cell):
				terrain.put("Grille", Vector3(x + .5, -y, -1.41))
				continue
			var open := true
			for z in range(layer, World.SEAMS):
				var slice := game.seams[z]
				var t := slice.get_tile(cell)
				if t == World.AIR or _cuts.has(Vector3i(x, y, z)):
					continue
				if not open and y > 0 and not _exposed(slice, cell):
					continue
				var pos := Vector3(x + .5, -y - .5, -z * STRIDE)
				var shade := pow(.54, z - layer) if y > 0 else 1.0
				_tile(slice, cell, t, pos, shade)
				open = false
			if open:
				_tile(
					game.world,
					cell,
					World.BEDROCK,
					Vector3(x + .5, -y - .5, -World.SEAMS * STRIDE),
					.38
				)
	terrain.finish()


## Deeper faces are hidden unless a nearby opening exposes their side.
func _exposed(slice: World, cell: Vector2i) -> bool:
	return (
		slice.get_tile(cell + Vector2i.UP) == World.AIR
		or slice.get_tile(cell + Vector2i.RIGHT) == World.AIR
		or slice.get_tile(cell + Vector2i.LEFT) == World.AIR
		or slice.get_tile(cell + Vector2i.DOWN) == World.AIR
	)


func _tile(slice: World, cell: Vector2i, t: int, pos: Vector3, shade: float) -> void:
	var tint := Color(shade, shade, shade)
	if SPECIAL.has(t):
		terrain.put(SPECIAL[t], pos, tint)
		return
	var n := absi(hash(cell))
	var base := slice.host[cell.y * World.W + cell.x] if slice.is_embedded(t) else t
	var col: Color = STONE.get(base, World.BASE_COLOR[base])
	terrain.put("Rock" + str(n % 12), pos, col * tint)
	match t:
		World.GRASS:
			terrain.put("Turf", pos, tint)
		World.MOSS:
			terrain.put("Moss", pos, tint)
		World.BOULDER:
			terrain.put("Boulder", pos + Vector3.BACK * .22, tint)
		World.GAS:
			terrain.put("Gas", pos, tint)
		_:
			if slice.is_ore(t) or t == World.LUMEN:
				var color := World.GEM_COLOR[t].lightened(.1)
				terrain.put("Vein" + str(n % 3), pos, color * tint)


func _build_scenery() -> void:
	var hollow := game.level == 1
	env.background_color = Color("252348") if hollow else Color("ffca94")
	scenery.begin()
	scenery.put(
		"Backing",
		Vector3(World.W * .5, -game.world.h * .5 - 1.05, -4.22),
		Color.WHITE,
		Basis.from_scale(Vector3(120, game.world.h, 1))
	)
	var rng := RandomNumberGenerator.new()
	rng.seed = 901
	if hollow:
		var hall := game.world.arena_rect
		for x in range(hall.position.x + 1, hall.end.x, 5):
			scenery.put("Pillar", Vector3(x + .5, -hall.position.y - 5.5, -1.29))
	else:
		scenery.put("Horizon", Vector3(0, 0, -36))
		for i in range(-12, 22):
			var height := rng.randf_range(3.25, 7.95)
			scenery.put(
				"Peak" + str(posmod(i, 3)),
				Vector3(i * 4, -3, -16),
				Color("a0788e"),
				Basis.from_scale(Vector3(7, height, 4))
			)
	for i in range(-8, 21):
		var h := rng.randf_range(2.9, 5.4)
		var col := Color("413866") if hollow else Color("d58168")
		scenery.put(
			"Mesa" + str(posmod(i, 3)),
			Vector3(i * 4, -2, -11),
			col,
			Basis.from_scale(Vector3(5, h, 3))
		)
		if not hollow:
			scenery.put("Cloud", Vector3(i * 6, rng.randf_range(1, 9), -24))
	for i in range(-6, 31):
		var x := i * 2.0 + rng.randf_range(-.65, .65)
		var h := rng.randf_range(.55, 1.67)
		var col := Color("393562") if hollow else Color("766080")
		scenery.put("Mesa1", Vector3(x, -.43, -7), col, Basis.from_scale(Vector3(3, h, 3)))
		scenery.put(
			"Spire" if hollow else "Pine",
			Vector3(x, -.23, -4.2),
			Color.WHITE,
			Basis.IDENTITY.scaled(Vector3.ONE * rng.randf_range(.7, 1.94))
		)
	if not hollow:
		for x: float in [10.5, 21.0, 32.5, 44.0]:
			scenery.put("Tower", Vector3(x, 0, -5.3))
		scenery.put(
			"Sun", Vector3(2.8, 2.8, -20), Color.WHITE, Basis.from_scale(Vector3.ONE * 2.14)
		)
	scenery.finish()


func _animate(center: Vector2, depth: float) -> void:
	moving.begin()
	var time := game.elapsed
	for r: Rig in _cuts.values():
		_excavate(r)
	if rig.world == game.world:
		moving.put("Depot", Vector3(4.5, 0, -1.98))
	for i in game.rigs.size():
		_rig(game.rigs[i], i)
	for b in game.boulders:
		if b.falling and b.seam == rig.world.seam:
			var p := b.prev_pos.lerp(b.pos, Engine.get_physics_interpolation_fraction())
			moving.put("Boulder", _point(p, depth), Color.WHITE, Basis(Vector3.BACK, time * 4))
	if game.level == 0:
		for x: float in [10.5, 21.0, 32.5, 44.0]:
			moving.put(
				"Rotor", Vector3(x, 3.44, -5.09), Color.WHITE, Basis(Vector3.BACK, time * .63 + x)
			)
	if game.level == 0 and rig.world == game.world:
		var gate := _point(game.gate_center(), -1.39)
		moving.put("LiveGate" if game.gate_open() else "Gate", gate)
		if game.gate_open():
			moving.put("Vortex", gate + Vector3(0, 2.69, 0))
			for j in 4:
				var r := 2.1 - j * .49 - game.gate_charge * .24
				moving.put(
					"Portal",
					gate + Vector3(0, 2.69, .12 * j),
					Color.WHITE,
					Basis(Vector3.BACK, time * (1 + j * .4)).scaled(Vector3(r, 1.13 * r, 1))
				)
	if game.magma_visible():
		var y := -game.magma_visual_y() / World.TILE + sin(time * 3) * .066
		moving.put(
			"Pool",
			Vector3(center.x, y - .44, depth + .52),
			Color.WHITE,
			Basis.from_scale(Vector3(70, 400, 1))
		)
		for i in range(-2, 3):
			moving.put(
				"Flood", Vector3(center.x + i * 14, y, depth + .64), Color.WHITE, Basis.IDENTITY
			)
	if game.warden != null and rig.world == game.world:
		_warden(game.warden)
	moving.finish()


## The material ahead of the bit separates into four pieces. Keep the
## collision cell intact until the drill actually finishes.
func _excavate(r: Rig) -> void:
	var slice := game.seams[r.dig_seam]
	var tile := slice.get_tile(r.dig_cell)
	if tile == World.AIR or r.dig_seam > rig.world.seam + 1:
		return
	var center := _point(slice.cell_center(r.dig_cell), -r.dig_seam * STRIDE)
	var progress := clampf(r.dig_t, 0, 1)
	var color := World.GEM_COLOR[tile] if slice.is_ore(tile) else World.BASE_COLOR[tile]
	var dir := Vector3(r.dig_dir.x, -r.dig_dir.y, 0)
	for j in 4:
		var offset := Vector3(.25 if j % 2 else -.25, .25 if j > 1 else -.25, 0)
		var pos := center + offset + dir * .45 * progress + Vector3.BACK * .25 * progress
		var basis_3d := Basis(Vector3.BACK, (j - 1.5) * progress).scaled(
			Vector3.ONE * (1 - progress * .95)
		)
		moving.put("Chip", pos, color, basis_3d)


## Project the partner onto this view's canvas plane for the tether and locator.
func marker_position(other: Rig) -> Vector2:
	var dz := (other.visual_seam() - rig.visual_seam()) * STRIDE
	var eye := Vector2(lens.position.x, -lens.position.y) * World.TILE
	return eye.lerp(other.visual_position(), LENS_DISTANCE / (LENS_DISTANCE + dz))


func _point(p: Vector2, z: float) -> Vector3:
	return Vector3(p.x / World.TILE, -p.y / World.TILE, z)


func _warden(w: Warden) -> void:
	var pos := _point(w.visual_position(), -.26)
	var color := w.color() if w.awake() else Color("485571")
	var tilt := .09 * sin(w.anim * 25) if w.state == Warden.State.STUNNED else .0
	moving.put(
		"Warden",
		pos,
		Color.WHITE if w.state != Warden.State.DEAD else Color.DIM_GRAY,
		Basis(Vector3.BACK, tilt)
	)
	moving.put("Iris", pos, color)
	if w.state == Warden.State.SHIELDED:
		moving.put("Vanes", pos, color, Basis(Vector3.BACK, w.anim * 1.4))


func _rig(r: Rig, index: int) -> void:
	var light := lamps[index]
	var down := r.state == Rig.State.DOWNED
	light.visible = not down and r.world == rig.world
	if not r.visible or r.world.seam < rig.world.seam:
		return
	var drilling := (
		r.ram_t > 0.0
		or (
			r.state == Rig.State.DIGGING
			and game.seams[r.dig_seam].get_tile(r.dig_cell) != World.AIR
		)
	)
	var pos := _point(r.visual_position(), -r.visual_seam() * STRIDE)
	if r.state == Rig.State.DIGGING and r.dig_dir != Vector2i.ZERO:
		pos.z += .25 * sin(PI * r.dig_t)
	var yaw := -.17
	if r.state == Rig.State.DIGGING and r.dig_dir == Vector2i.ZERO:
		yaw += signi(r.dig_seam - r.world.seam) * sin(PI * r.dig_t) * 1.25
	var body := Basis(Vector3.UP, yaw).scaled(Vector3(r.facing, 1, 1))
	var tint := Color("72667b") if down else Color.WHITE
	moving.put("Cab" + str(index), pos, tint, body)
	for part: String in ["Hull", "Tank", "Cargo", "Thruster", "Lamp"]:
		moving.put(part + str(r.levels[part.to_lower()]), pos, tint, body)
	for j in 4:
		var wheel := pos + body * Vector3(-.352 + j * .204, -.294, .368)
		moving.put("Wheel", wheel, tint, body * Basis(Vector3.BACK, -r.position.x * .31 * r.facing))
	var aim := body
	if drilling:
		if r.state == Rig.State.DIGGING and r.dig_dir == Vector2i.DOWN:
			aim = Basis(Vector3.BACK, -PI * .5)
		elif r.state == Rig.State.DIGGING and r.dig_dir == Vector2i.ZERO:
			aim = Basis(Vector3.UP, signi(r.dig_seam - r.world.seam) * PI * .5)
		aim *= Basis(Vector3.RIGHT, r.anim * 28)
	moving.put("Bit" + str(r.levels["drill"]), pos + aim * Vector3(.33, -.038, 0), tint, aim)
	if r.heat_shield:
		moving.put("Shield", pos, tint, body)
	if r.thrusting:
		var jet: String = ["Jetffb5", "Jetffe6", "Jet83fa"][r.levels["thruster"] >> 1]
		moving.put(
			jet,
			pos + Vector3.DOWN * .43,
			tint,
			body.scaled(Vector3(1, 1 + .24 * sin(r.anim * 57), 1))
		)
	if not r.cargo.is_empty() or r.carrying_core:
		var ore: int = World.CORE if r.carrying_core else r.cargo.back()
		moving.put(
			"Vein0",
			pos + body * Vector3(-.32, .224, .26),
			World.GEM_COLOR[ore],
			body.scaled(Vector3.ONE * .37)
		)
	light.position = pos + Vector3(.48 * r.facing, .265, .84)
	light.light_color = Color("ffdf99").lerp(Color("d2faff"), r.levels["lamp"] * .2)
	light.omni_range = 2.45 * r.lamp()
	light.light_energy = .235
