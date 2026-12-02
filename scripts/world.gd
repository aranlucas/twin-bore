class_name World
extends Node2D
## The diggable planet crust: a grid of tile types, rendered through a
## TileMapLayer whose tileset is painted procedurally at startup.

const TILE := 32
const W := 48
const H := 360
const PAD_X0 := 2 # depot landing pad, columns PAD_X0..PAD_X1 on the surface row
const PAD_X1 := 6
const SKY_LIMIT := -24 # rows above the surface you can fly to
const METERS_PER_TILE := 4

const AIR := 0
const GRASS := 1
const DIRT := 2
const CLAY := 3
const STONE := 4
const BASALT := 5
const BEDROCK := 6
const BOULDER := 7
const PLATE := 8
const MAGMA := 9
const GAS := 10
const VAULT := 11
const SWITCH := 12
const RUSTITE := 13
const BLUECAP := 14
const SUNSTONE := 15
const GLIMMER := 16
const VERDITE := 17
const HEARTCORE := 18
const CORE := 19
const TYPE_COUNT := 20

const NAMES := ["Air", "Topsoil", "Dirt", "Clay", "Stone", "Basalt", "Bedrock", "Boulder",
	"Plate", "Magma", "Gas pocket", "Vault wall", "Switch", "Rustite", "Bluecap", "Sunstone",
	"Glimmer", "Verdite", "Heartcore", "Ancient Core"]
## Seconds-ish of drilling at drill power 1.0 (times DIG_BASE). Negative = undrillable.
const HARDNESS := [0.0, 0.8, 1.0, 1.7, 2.8, 4.2, -1.0, -1.0, -1.0, 1.5, 1.2, -1.0, -1.0,
	1.3, 1.8, 2.6, 3.4, 4.4, 5.0, 2.0]
const VALUE := [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 20, 45, 110, 260, 600, 2000, 0]
const BASE_COLOR := [Color(0, 0, 0, 0), Color("6b4a2b"), Color("6b4a2b"), Color("8a5a3c"),
	Color("5f5a58"), Color("3b3845"), Color("1c1a22"), Color("4a4440"), Color("5c6770"),
	Color("c2410c"), Color("5f5a58"), Color("2b2d42"), Color("343a40"), Color("6b4a2b"),
	Color("8a5a3c"), Color("5f5a58"), Color("5f5a58"), Color("3b3845"), Color("3b3845"),
	Color("14121a")]
const GEM_COLOR := [Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0),
	Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0),
	Color(0, 0, 0, 0), Color("b5e48c"), Color("72efdd"), Color("72efdd"), Color("e07a3f"),
	Color("4cc9f0"), Color("ffd60a"), Color("f72585"), Color("80ed99"), Color("ff2e2e"),
	Color("ff9e00")]
## [ore, min row, max row, vein count, max vein size]
const ORE_BANDS := [
	[RUSTITE, 2, 90, 150, 4],
	[BLUECAP, 25, 160, 120, 4],
	[SUNSTONE, 70, 220, 100, 3],
	[GLIMMER, 130, 290, 80, 3],
	[VERDITE, 200, 345, 60, 3],
	[HEARTCORE, 290, 356, 30, 2],
]
const HEAT_ROW := 235 # basalt depths: rigs overheat without a heat shield
## [interior top row, treasure ore, holds the core?]
const VAULT_PLAN := [[48, SUNSTONE, false], [125, GLIMMER, false], [205, VERDITE, false],
	[H - 9, HEARTCORE, true]]

var grid := PackedByteArray()
var tilemap: TileMapLayer
## Each: {x0, y0 (interior top-left), switches: [Vector2i, Vector2i] (switch tiles),
## open, seen, core}
var vaults: Array[Dictionary] = []
var core_home := Vector2i(-1, -1)


func _init() -> void:
	tilemap = TileMapLayer.new()
	tilemap.tile_set = _build_tileset()
	add_child(tilemap)


# --- queries -----------------------------------------------------------------

func get_tile(c: Vector2i) -> int:
	if c.x < 0 or c.x >= W or c.y >= H:
		return BEDROCK
	if c.y < 0:
		return AIR
	return grid[c.y * W + c.x]


func is_solid_cell(c: Vector2i) -> bool:
	if c.y < SKY_LIMIT:
		return true
	return get_tile(c) != AIR


func is_diggable(t: int) -> bool:
	return float(HARDNESS[t]) > 0.0


func is_blastable(t: int) -> bool:
	return t != AIR and t != BEDROCK and t != PLATE and t != VAULT and t != SWITCH and t != CORE


func is_ore(t: int) -> bool:
	return t >= RUSTITE and t <= HEARTCORE


func hardness(t: int) -> float:
	return float(HARDNESS[t])


func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / TILE), floori(p.y / TILE))


func cell_center(c: Vector2i) -> Vector2:
	return Vector2(c) * TILE + Vector2(TILE, TILE) * 0.5


func set_tile(c: Vector2i, t: int) -> void:
	if c.x < 0 or c.x >= W or c.y < 0 or c.y >= H:
		return
	grid[c.y * W + c.x] = t
	if t == AIR:
		tilemap.erase_cell(c)
	else:
		tilemap.set_cell(c, 0, Vector2i(t, 0))


func depot_rect() -> Rect2:
	return Rect2(PAD_X0 * TILE, -TILE, (PAD_X1 - PAD_X0 + 1) * TILE, TILE)


# --- generation --------------------------------------------------------------

func generate(seed_val: int) -> void:
	grid = PackedByteArray()
	grid.resize(W * H)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var caves := FastNoiseLite.new()
	caves.seed = seed_val
	caves.frequency = 0.07
	var strata := FastNoiseLite.new()
	strata.seed = seed_val + 99
	strata.frequency = 0.025

	for y in H:
		for x in W:
			var d := float(y) + strata.get_noise_2d(x, y) * 28.0
			var t := DIRT
			if d > 230.0:
				t = BASALT
			elif d > 120.0:
				t = STONE
			elif d > 45.0:
				t = CLAY
			if y == 0:
				t = GRASS
			elif y > 6 and caves.get_noise_2d(x, y * 1.6) > 0.5:
				t = AIR
			elif y > 5 and rng.randf() < 0.015 + y / 9000.0:
				t = BOULDER
			grid[y * W + x] = t

	for band in ORE_BANDS:
		for i in int(band[3]):
			var vx := rng.randi_range(0, W - 1)
			var vy := rng.randi_range(int(band[1]), int(band[2]))
			_vein(rng, int(band[0]), vx, vy, rng.randi_range(1, int(band[4])))

	for i in 110:
		_vein(rng, MAGMA, rng.randi_range(0, W - 1), rng.randi_range(70, H - 4), rng.randi_range(2, 5))
	for i in 90:
		_vein(rng, GAS, rng.randi_range(0, W - 1), rng.randi_range(100, H - 4), rng.randi_range(2, 4))

	for y in range(H - 2, H):
		for x in W:
			grid[y * W + x] = BEDROCK

	vaults.clear()
	for plan in VAULT_PLAN:
		_place_vault(rng, int(plan[0]), int(plan[1]), bool(plan[2]))

	# Safe start: the pad, and plain dirt just under the base area.
	for x in range(PAD_X0, PAD_X1 + 1):
		grid[x] = PLATE
	for y in range(1, 4):
		for x in range(0, 14):
			var t2: int = grid[y * W + x]
			if t2 == AIR or t2 == BOULDER:
				grid[y * W + x] = DIRT

	tilemap.clear()
	for y in H:
		for x in W:
			var t3: int = grid[y * W + x]
			if t3 != AIR:
				tilemap.set_cell(Vector2i(x, y), 0, Vector2i(t3, 0))
	queue_redraw()


func _place_vault(rng: RandomNumberGenerator, y0: int, treasure: int, with_core: bool) -> void:
	var x0 := rng.randi_range(8, W - 11)
	for y in range(y0 - 1, y0 + 3):
		for x in range(x0 - 1, x0 + 4):
			grid[y * W + x] = VAULT
	for y in range(y0, y0 + 2):
		for x in range(x0, x0 + 3):
			grid[y * W + x] = treasure
	if with_core:
		core_home = Vector2i(x0 + 1, y0 + 1)
		grid[core_home.y * W + core_home.x] = CORE
	var switches: Array[Vector2i] = [Vector2i(x0 - 6, y0 + 2), Vector2i(x0 + 8, y0 + 2)]
	for sw in switches:
		grid[sw.y * W + sw.x] = SWITCH
		grid[(sw.y - 1) * W + sw.x] = AIR
	vaults.append({"x0": x0, "y0": y0, "switches": switches, "open": false, "seen": false,
		"core": with_core})


## Wall cells that open up: everything but the bottom row, which stays as the
## floor so rigs can drive in and drill the treasure.
func vault_walls(v: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var x0: int = v["x0"]
	var y0: int = v["y0"]
	for y in range(y0 - 1, y0 + 2):
		for x in range(x0 - 1, x0 + 4):
			if get_tile(Vector2i(x, y)) == VAULT:
				out.append(Vector2i(x, y))
	return out


func vault_center(v: Dictionary) -> Vector2:
	return Vector2((int(v["x0"]) + 1.5) * TILE, (int(v["y0"]) + 1.0) * TILE)


func _vein(rng: RandomNumberGenerator, t: int, x: int, y: int, size: int) -> void:
	for i in size:
		if x >= 0 and x < W and y > 1 and y < H - 2:
			var cur: int = grid[y * W + x]
			if cur == DIRT or cur == CLAY or cur == STONE or cur == BASALT:
				grid[y * W + x] = t
		match rng.randi_range(0, 3):
			0: x += 1
			1: x -= 1
			2: y += 1
			_: y -= 1


# --- visuals -----------------------------------------------------------------

func _draw() -> void:
	var wpx := float(W * TILE)
	var hpx := float(H * TILE)
	var top := float(SKY_LIMIT * TILE) - 400.0
	# Dusk sky.
	var sky_top := Color("1d2a55")
	var sky_bot := Color("e9967a")
	draw_rect(Rect2(-2000, top - 2000, wpx + 4000, 2000), sky_top)
	var bands := 16
	for i in bands:
		var y0 := lerpf(top, 0.0, float(i) / bands)
		draw_rect(Rect2(-2000, y0, wpx + 4000, -top / bands + 1.0),
			sky_top.lerp(sky_bot, float(i) / (bands - 1)))
	draw_circle(Vector2(wpx * 0.72, -230), 54, Color("ffd9a0"))
	draw_circle(Vector2(wpx * 0.72, -230), 70, Color(1, 0.85, 0.6, 0.15))
	# Distant mesas.
	draw_colored_polygon(PackedVector2Array([Vector2(-200, 0), Vector2(-200, -140), Vector2(120, -170),
		Vector2(260, -120), Vector2(420, -200), Vector2(640, -190), Vector2(760, -90), Vector2(760, 0)]),
		Color("6d4c63"))
	draw_colored_polygon(PackedVector2Array([Vector2(600, 0), Vector2(700, -110), Vector2(980, -150),
		Vector2(1120, -100), Vector2(1300, -180), Vector2(1600, -160), Vector2(1800, -60), Vector2(1800, 0)]),
		Color("57405a"))
	# Dug-out back wall, darker with depth.
	var steps := 24
	for i in steps:
		var c := Color("3a2618").lerp(Color("0b0a0f"), float(i) / (steps - 1))
		draw_rect(Rect2(0, hpx * i / steps, wpx, hpx / steps + 1.0), c)
	# Cliffs at the edges of the dig site.
	var cliff := Color("2a2430")
	draw_rect(Rect2(-2000, top, 2000, hpx - top + 600), cliff)
	draw_rect(Rect2(wpx, top, 2000, hpx - top + 600), cliff)
	draw_rect(Rect2(-6, top, 6, hpx - top), Color("3d3545"))
	draw_rect(Rect2(wpx, top, 6, hpx - top), Color("3d3545"))


func _build_tileset() -> TileSet:
	var img := Image.create(TILE * TYPE_COUNT, TILE, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	for t in TYPE_COUNT:
		_paint_tile(img, t, rng)
	var ts := TileSet.new()
	ts.tile_size = Vector2i(TILE, TILE)
	var src := TileSetAtlasSource.new()
	src.texture = ImageTexture.create_from_image(img)
	src.texture_region_size = Vector2i(TILE, TILE)
	ts.add_source(src, 0)
	for t in range(1, TYPE_COUNT):
		src.create_tile(Vector2i(t, 0))
	return ts


func _paint_tile(img: Image, t: int, rng: RandomNumberGenerator) -> void:
	if t == AIR:
		return
	var ox := t * TILE
	var base: Color = BASE_COLOR[t]
	for y in TILE:
		for x in TILE:
			var c := base.darkened(rng.randf() * 0.14)
			if rng.randf() < 0.05:
				c = base.lightened(0.12)
			if y < 1 or x < 1:
				c = c.lightened(0.08)
			elif y > TILE - 2 or x > TILE - 2:
				c = c.darkened(0.2)
			img.set_pixel(ox + x, y, c)

	match t:
		GRASS:
			for x in TILE:
				var h := 5 + rng.randi_range(0, 3)
				for y in h:
					img.set_pixel(ox + x, y, Color("5a8f3a").darkened(rng.randf() * 0.2) if y < h - 1 else Color("3e6b28"))
		BEDROCK:
			for y in TILE:
				for x in TILE:
					if (x + y) % 7 == 0:
						img.set_pixel(ox + x, y, Color("2c2933"))
		BOULDER:
			for y in TILE:
				for x in TILE:
					var d := Vector2(x - 15.5, y - 16.5).length()
					if d < 14.0:
						var shade := Color("9a928a").darkened(clampf((x + y - 18) / 40.0, 0.0, 0.5))
						if d > 12.5:
							shade = Color("2a2522")
						elif rng.randf() < 0.1:
							shade = shade.darkened(0.2)
						img.set_pixel(ox + x, y, shade)
			for i in 6:
				img.set_pixel(ox + 10 + i, 12 + i / 2, Color("3a3430"))
		PLATE:
			for y in TILE:
				for x in TILE:
					if y < 6:
						img.set_pixel(ox + x, y, Color("ffc300") if ((x + y) / 4) % 2 == 0 else Color("1b1b1b"))
			for p in [Vector2i(4, 10), Vector2i(27, 10), Vector2i(4, 27), Vector2i(27, 27)]:
				img.set_pixel(ox + p.x, p.y, Color("c9d1d9"))
				img.set_pixel(ox + p.x + 1, p.y + 1, Color("2b2f33"))
		MAGMA:
			for y in TILE:
				for x in TILE:
					var n := sin(x * 0.55 + y * 0.3) + sin(y * 0.7 - x * 0.2) + rng.randf() * 0.6
					if n > 1.1:
						img.set_pixel(ox + x, y, Color("ffd166"))
					elif n < -1.0:
						img.set_pixel(ox + x, y, Color("5c1a0b"))

		GAS:
			for i in 7:
				var bx := rng.randi_range(5, TILE - 6)
				var by := rng.randi_range(5, TILE - 6)
				var br := rng.randi_range(2, 4)
				for dy in range(-br, br + 1):
					for dx in range(-br, br + 1):
						var dd := Vector2(dx, dy).length()
						if dd <= br:
							img.set_pixel(ox + bx + dx, by + dy, Color("d9ed92") if dd < br - 1 else Color("76c893"))
		VAULT:
			for y in TILE:
				for x in TILE:
					if x % 16 == 0 or y % 16 == 0:
						img.set_pixel(ox + x, y, Color("1b1d2e"))
			for i in range(6, 26):
				img.set_pixel(ox + i, 16 + int(sin(i * 0.6) * 4.0), Color("72efdd"))
		SWITCH:
			for y in TILE:
				for x in TILE:
					var d := Vector2(x - 15.5, y - 15.5).length()
					if d < 9.0:
						img.set_pixel(ox + x, y, Color("72efdd").darkened(d / 14.0))
					elif d < 11.0:
						img.set_pixel(ox + x, y, Color("1b1d2e"))
		CORE:
			for y in TILE:
				for x in TILE:
					var d := Vector2(x - 15.5, y - 15.5).length()
					if d < 12.0:
						var c := Color("ff9e00").lerp(Color("fff3b0"), clampf(1.0 - d / 8.0, 0.0, 1.0))
						img.set_pixel(ox + x, y, c)
					elif d < 14.0:
						img.set_pixel(ox + x, y, Color("9d0208"))

	if is_ore(t):
		var gem: Color = GEM_COLOR[t]
		var count := 4 + rng.randi_range(0, 2)
		for i in count:
			var cx := rng.randi_range(6, TILE - 7)
			var cy := rng.randi_range(6, TILE - 7)
			var r := rng.randi_range(2, 4)
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					if absi(dx) + absi(dy) <= r:
						var g := gem
						if dx + dy < -r / 2:
							g = gem.lightened(0.5)
						elif dx + dy > r / 2:
							g = gem.darkened(0.35)
						img.set_pixel(ox + cx + dx, cy + dy, g)
		if t == HEARTCORE:
			for y in TILE:
				for x in TILE:
					if x < 1 or y < 1 or x > TILE - 2 or y > TILE - 2:
						img.set_pixel(ox + x, y, Color("ff5d5d"))
