# gdlint: disable=max-file-lines
# World keeps generation, queries and the procedural tile art together.
class_name World
extends Node2D
## The diggable ground: a grid of tile types, rendered through a TileMapLayer
## whose tileset is painted procedurally at startup. One World holds one level
## at a time (the Crust, then the Hollow); generate() swaps levels in place.

signal tile_cleared(c: Vector2i)

const TILE := 32
const W := 48
const PAD_X0 := 2  # depot landing pad, columns PAD_X0..PAD_X1 on the surface row
const PAD_X1 := 6
const GATE_X0 := 37  # the old Gate's plating on the Crust surface
const GATE_X1 := 44
const METERS_PER_TILE := 4

# Tile ids. A save stores the grid as these numbers, and is_ore() and lights_in()
# rely on their order, so add new tiles at the end instead of renumbering.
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
const FROSTGLASS := 20
const STARMETAL := 21
const VOIDPEARL := 22
const RELIC := 23
const LIFT := 24
const SHALE := 25
const GEODE := 26
const OBSIDIAN := 27
const ICE := 28
const CRUMBLE := 29
const LUMEN := 30
const MOSS := 31
const TYPE_COUNT := 32

## What the game calls each tile on screen.
const NAMES: Dictionary[int, String] = {
	AIR: "Air",
	GRASS: "Topsoil",
	DIRT: "Dirt",
	CLAY: "Clay",
	STONE: "Stone",
	BASALT: "Basalt",
	BEDROCK: "Bedrock",
	BOULDER: "Boulder",
	PLATE: "Plate",
	MAGMA: "Magma",
	GAS: "Gas pocket",
	VAULT: "Vault wall",
	SWITCH: "Switch",
	RUSTITE: "Rustite",
	BLUECAP: "Bluecap",
	SUNSTONE: "Sunstone",
	GLIMMER: "Glimmer",
	VERDITE: "Verdite",
	HEARTCORE: "Heartcore",
	CORE: "Ancient Core",
	FROSTGLASS: "Frostglass",
	STARMETAL: "Starmetal",
	VOIDPEARL: "Voidpearl",
	RELIC: "Relic",
	LIFT: "Lift station",
	SHALE: "Frost shale",
	GEODE: "Geode rock",
	OBSIDIAN: "Obsidian",
	ICE: "Ice",
	CRUMBLE: "Crumbling rock",
	LUMEN: "Lumen crystal",
	MOSS: "Glowmoss",
}
## Seconds-ish of drilling at drill power 1.0 (times DIG_BASE). Negative = undrillable.
const HARDNESS: Dictionary[int, float] = {
	AIR: 0.0,
	GRASS: 0.8,
	DIRT: 1.0,
	CLAY: 1.7,
	STONE: 2.8,
	BASALT: 4.2,
	BEDROCK: -1.0,
	BOULDER: -1.0,
	PLATE: -1.0,
	MAGMA: 1.5,
	GAS: 1.2,
	VAULT: -1.0,
	SWITCH: -1.0,
	RUSTITE: 1.3,
	BLUECAP: 1.8,
	SUNSTONE: 2.6,
	GLIMMER: 3.4,
	VERDITE: 4.4,
	HEARTCORE: 5.0,
	CORE: 2.0,
	FROSTGLASS: 5.4,
	STARMETAL: 6.4,
	VOIDPEARL: 7.4,
	RELIC: 2.0,
	LIFT: -1.0,
	SHALE: 3.6,
	GEODE: 5.0,
	OBSIDIAN: 6.8,
	ICE: 1.6,
	CRUMBLE: 0.8,
	LUMEN: 1.2,
	MOSS: 2.5,
}
## What one unit of ore sells for at the depot.
const VALUE: Dictionary[int, int] = {
	AIR: 0,
	GRASS: 0,
	DIRT: 0,
	CLAY: 0,
	STONE: 0,
	BASALT: 0,
	BEDROCK: 0,
	BOULDER: 0,
	PLATE: 0,
	MAGMA: 0,
	GAS: 0,
	VAULT: 0,
	SWITCH: 0,
	RUSTITE: 20,
	BLUECAP: 45,
	SUNSTONE: 110,
	GLIMMER: 260,
	VERDITE: 600,
	HEARTCORE: 2000,
	CORE: 0,
	FROSTGLASS: 900,
	STARMETAL: 2000,
	VOIDPEARL: 4500,
	RELIC: 0,
	LIFT: 0,
	SHALE: 0,
	GEODE: 0,
	OBSIDIAN: 0,
	ICE: 0,
	CRUMBLE: 0,
	LUMEN: 0,
	MOSS: 0,
}
## The colour of the rock itself. An ore tile is painted as its host rock.
const BASE_COLOR: Dictionary[int, Color] = {
	AIR: Color(0, 0, 0, 0),
	GRASS: Color("6b4a2b"),
	DIRT: Color("6b4a2b"),
	CLAY: Color("8a5a3c"),
	STONE: Color("5f5a58"),
	BASALT: Color("3b3845"),
	BEDROCK: Color("1c1a22"),
	BOULDER: Color("4a4440"),
	PLATE: Color("5c6770"),
	MAGMA: Color("c2410c"),
	GAS: Color("5f5a58"),
	VAULT: Color("2b2d42"),
	SWITCH: Color("343a40"),
	RUSTITE: Color("6b4a2b"),
	BLUECAP: Color("8a5a3c"),
	SUNSTONE: Color("5f5a58"),
	GLIMMER: Color("5f5a58"),
	VERDITE: Color("3b3845"),
	HEARTCORE: Color("3b3845"),
	CORE: Color("14121a"),
	FROSTGLASS: Color("45566e"),
	STARMETAL: Color("4b3f63"),
	VOIDPEARL: Color("1f1b2b"),
	RELIC: Color("2b2d42"),
	LIFT: Color("3a4750"),
	SHALE: Color("45566e"),
	GEODE: Color("4b3f63"),
	OBSIDIAN: Color("1f1b2b"),
	ICE: Color("8fcbe0"),
	CRUMBLE: Color("7d6f66"),
	LUMEN: Color("4b3f63"),
	MOSS: Color("45566e"),
}
## The colour of what is set in the rock, or of the tile's glow. Clear for plain rock.
const GEM_COLOR: Dictionary[int, Color] = {
	AIR: Color(0, 0, 0, 0),
	GRASS: Color(0, 0, 0, 0),
	DIRT: Color(0, 0, 0, 0),
	CLAY: Color(0, 0, 0, 0),
	STONE: Color(0, 0, 0, 0),
	BASALT: Color(0, 0, 0, 0),
	BEDROCK: Color(0, 0, 0, 0),
	BOULDER: Color(0, 0, 0, 0),
	PLATE: Color(0, 0, 0, 0),
	MAGMA: Color(0, 0, 0, 0),
	GAS: Color("b5e48c"),
	VAULT: Color("72efdd"),
	SWITCH: Color("72efdd"),
	RUSTITE: Color("e07a3f"),
	BLUECAP: Color("4cc9f0"),
	SUNSTONE: Color("ffd60a"),
	GLIMMER: Color("f72585"),
	VERDITE: Color("80ed99"),
	HEARTCORE: Color("ff2e2e"),
	CORE: Color("ff9e00"),
	FROSTGLASS: Color("a8e8ff"),
	STARMETAL: Color("e6e9f5"),
	VOIDPEARL: Color("b388ff"),
	RELIC: Color("ffd166"),
	LIFT: Color("80ed99"),
	SHALE: Color(0, 0, 0, 0),
	GEODE: Color(0, 0, 0, 0),
	OBSIDIAN: Color(0, 0, 0, 0),
	ICE: Color(0, 0, 0, 0),
	CRUMBLE: Color(0, 0, 0, 0),
	LUMEN: Color("7dffcf"),
	MOSS: Color("5eead4"),
}
## Tiles that shine in the dark: tile → (light radius in tiles, strength 0..1).
const GLOW: Dictionary[int, Vector2] = {
	MAGMA: Vector2(2.6, 0.9),
	GAS: Vector2(1.4, 0.45),
	SWITCH: Vector2(2.2, 0.8),
	CORE: Vector2(3.0, 1.0),
	LUMEN: Vector2(3.2, 0.95),
	RELIC: Vector2(2.2, 0.85),
	LIFT: Vector2(2.4, 0.85),
	HEARTCORE: Vector2(1.4, 0.5),
	VOIDPEARL: Vector2(1.4, 0.5),
	MOSS: Vector2(1.6, 0.5)
}

const HEAT_ROW := 235  # Crust basalt depths: rigs overheat without a heat shield
## Per level. Ore bands: [ore, min row, max row, vein count, max vein size].
## Veins: [tile, count, min row, max row (negative = rows from the bottom), min size, max size].
## Vaults: [interior top row, treasure ore, relic id].
const LEVELS: Array[Dictionary] = [
	{
		"name": "The Crust",
		"h": 360,
		"sky": -24,
		"heat_row": HEAT_ROW,
		"row_offset": 0,
		"top": GRASS,
		"strata": [[0, DIRT], [45, CLAY], [120, STONE], [230, BASALT]],
		"cave_freq": 0.07,
		"cave_cut": 0.5,
		"boulders": [0.015, 9000.0],
		"lumen": 0.0,
		"ore_bands":
		[
			[RUSTITE, 2, 90, 150, 4],
			[BLUECAP, 25, 160, 120, 4],
			[SUNSTONE, 70, 220, 100, 3],
			[GLIMMER, 130, 290, 80, 3],
			[VERDITE, 200, 345, 60, 3],
			[HEARTCORE, 290, 356, 30, 2],
		],
		"veins": [[MAGMA, 110, 70, -4, 2, 5], [GAS, 90, 100, -4, 2, 4]],
		"vaults": [[48, SUNSTONE, "lens"], [125, GLIMMER, "lucky"], [205, VERDITE, "gyro"]],
		"finale": "core",
	},
	{
		"name": "The Hollow",
		"h": 190,
		"sky": -14,
		"heat_row": 99999,
		"row_offset": 360,
		"top": MOSS,
		"strata": [[0, SHALE], [60, GEODE], [125, OBSIDIAN]],
		"cave_freq": 0.06,
		"cave_cut": 0.42,
		"boulders": [0.012, 30000.0],
		"lumen": 0.07,
		"ore_bands":
		[
			[FROSTGLASS, 3, 95, 95, 4],
			[STARMETAL, 50, 150, 70, 3],
			[VOIDPEARL, 105, 172, 45, 3],
		],
		"veins":
		[[ICE, 70, 4, 75, 3, 8], [CRUMBLE, 80, 35, -20, 3, 7], [MAGMA, 40, 110, -20, 2, 4]],
		"vaults": [[80, STARMETAL, "coil"]],
		"finale": "warden",
	},
]

## Painted looks per tile type; a cell picks one by its position.
const VARIANTS := 2
## Edge masks: one bit per side (1 up, 2 right, 4 down, 8 left), in _DIRS order.
const MASKS := 16
# Atlas sources in the tileset built by _build_tileset().
const SRC_ROCK := 0  # column = tile type, row = variant * MASKS + mask of sides open to air
const SRC_FEATURE := 1  # ore, boulders, gas and crystals on a clear background
const SRC_SHADOW := 2  # contact shadows, column = mask of solid neighbours
const _DIRS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var level := 0
var h := 360
var sky_limit := -24  # rows above the surface you can fly to
var heat_row := HEAT_ROW
var row_offset := 0  # rows of earlier levels above this one, for depth read-outs
var grid := PackedByteArray()
## The plain stratum rock at each cell, whatever sits in it now. Ore, boulders,
## gas and crystals are drawn as features on top of this host rock.
var host := PackedByteArray()
var tilemap: TileMapLayer
var features: TileMapLayer
## Contact shadows on the back wall of open cells, where they meet rock.
var shadows: TileMapLayer
var backdrop: Node2D
var scenery: Node2D
var wall_tex: ImageTexture
var vaults: Array[Vault] = []
var core_home := Vector2i(-1, -1)
## cell → relic id, for RELIC tiles still in the ground
var relics: Dictionary[Vector2i, String] = {}
## Gate pads on the Crust surface (switch tiles); empty on other levels.
var gate_pads: Array[Vector2i] = []
## The Warden's chamber (only in the Hollow): its interior cells, floor row and
## the four shield switches set into that floor.
var arena_rect := Rect2i()
var arena_floor := -1
var arena_switches: Array[Vector2i] = []


## A glowing tile: where it is, how far its light reaches and how bright it is.
class Light:
	var pos: Vector2
	var radius: float
	var strength: float
	var tile: int

	func _init(p_pos: Vector2, p_radius: float, p_strength: float, p_tile: int) -> void:
		pos = p_pos
		radius = p_radius
		strength = p_strength
		tile = p_tile


## A sealed chamber that opens while both rigs stand on its two switches. The
## Warden's hall has one too: its roof gate ("arena").
class Vault:
	var x0: int  ## interior top-left cell
	var y0: int
	var switches: Array[Vector2i]  ## the switch tiles both rigs must stand on
	var walls: Array[Vector2i]  ## cells that open
	var lift: Vector2i  ## becomes a lift pad once open
	var center: Vector2  ## world px
	var core: bool  ## holds the Ancient Core
	var arena: bool  ## the roof gate of the Warden's hall
	var open := false
	var seen := false

	func _init(
		p_x0: int,
		p_y0: int,
		p_switches: Array[Vector2i],
		p_walls: Array[Vector2i],
		p_lift: Vector2i,
		p_center: Vector2,
		p_core: bool,
		p_arena: bool
	) -> void:
		x0 = p_x0
		y0 = p_y0
		switches = p_switches
		walls = p_walls
		lift = p_lift
		center = p_center
		core = p_core
		arena = p_arena


func _init() -> void:
	# The scenery above ground is its own canvas item, so it is culled once the
	# cameras are underground instead of being submitted every frame.
	scenery = Node2D.new()
	scenery.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	scenery.draw.connect(_draw_scenery)
	add_child(scenery)
	backdrop = Node2D.new()
	backdrop.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	backdrop.draw.connect(_draw_backdrop)
	add_child(backdrop)
	wall_tex = _build_wall_texture()
	var ts := _build_tileset()
	shadows = TileMapLayer.new()
	shadows.tile_set = ts
	add_child(shadows)
	tilemap = TileMapLayer.new()
	tilemap.tile_set = ts
	add_child(tilemap)
	features = TileMapLayer.new()
	features.tile_set = ts
	add_child(features)


# --- queries -----------------------------------------------------------------


func get_tile(c: Vector2i) -> int:
	if c.x < 0 or c.x >= W or c.y >= h:
		return BEDROCK
	if c.y < 0:
		return AIR
	return grid[c.y * W + c.x]


func is_solid_cell(c: Vector2i) -> bool:
	if c.y < sky_limit:
		return true
	return get_tile(c) != AIR


func is_diggable(t: int) -> bool:
	return HARDNESS[t] > 0.0


func is_blastable(t: int) -> bool:
	return (
		t != AIR
		and t != BEDROCK
		and t != PLATE
		and t != VAULT
		and t != SWITCH
		and t != CORE
		and t != RELIC
		and t != LIFT
	)


func is_ore(t: int) -> bool:
	return (t >= RUSTITE and t <= HEARTCORE) or (t >= FROSTGLASS and t <= VOIDPEARL)


## Drawn as a feature set into the surrounding rock rather than as its own block.
func is_embedded(t: int) -> bool:
	return is_ore(t) or t == BOULDER or t == GAS or t == LUMEN


## Plain strata rock that veins and ore may replace.
func is_ground(t: int) -> bool:
	return (
		t == DIRT
		or t == CLAY
		or t == STONE
		or t == BASALT
		or t == SHALE
		or t == GEODE
		or t == OBSIDIAN
	)


func hardness(t: int) -> float:
	return HARDNESS[t]


## [ore, min row, max row, vein count, max vein size] for each ore on this level.
func ore_bands() -> Array:
	return LEVELS[level]["ore_bands"]


func level_name() -> String:
	return LEVELS[level]["name"]


func has_arena() -> bool:
	return arena_floor >= 0


func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / TILE), floori(p.y / TILE))


func cell_center(c: Vector2i) -> Vector2:
	return Vector2(c) * TILE + Vector2(TILE, TILE) * 0.5


func set_tile(c: Vector2i, t: int) -> void:
	if c.x < 0 or c.x >= W or c.y < 0 or c.y >= h:
		return
	grid[c.y * W + c.x] = t
	_refresh(c)
	for d in _DIRS:
		_refresh(c + d)
	if t == AIR:
		tile_cleared.emit(c)


func depot_rect() -> Rect2:
	return Rect2(PAD_X0 * TILE, -TILE, (PAD_X1 - PAD_X0 + 1) * TILE, TILE)


func in_arena(p: Vector2) -> bool:
	return has_arena() and arena_rect.has_point(cell_of(p))


## Light-emitting cells inside a cell rect. With `ore_glints`, ore counts too.
## Over `limit`, only the ones nearest the rect's centre are kept.
func lights_in(rect: Rect2i, ore_glints: bool, limit: int) -> Array[Light]:
	var out: Array[Light] = []
	var y0 := maxi(rect.position.y, 0)
	var y1 := mini(rect.end.y, h)
	var x0 := maxi(rect.position.x, 0)
	var x1 := mini(rect.end.x, W)
	for y in range(y0, y1):
		var row := y * W
		for x in range(x0, x1):
			var t: int = grid[row + x]
			if t < MAGMA:
				continue
			if GLOW.has(t):
				var g := GLOW[t]
				out.append(Light.new(cell_center(Vector2i(x, y)), g.x * TILE, g.y, t))
			elif ore_glints and is_ore(t):
				out.append(Light.new(cell_center(Vector2i(x, y)), 1.3 * TILE, 0.55, t))
	if out.size() > limit:
		var mid := Vector2(rect.get_center()) * TILE
		out.sort_custom(
			func(a: Light, b: Light) -> bool:
				return mid.distance_squared_to(a.pos) < mid.distance_squared_to(b.pos)
		)
		out.resize(limit)
	return out


# --- generation --------------------------------------------------------------


## Builds level `lvl` from scratch. The same seed always gives the same world,
## which is what lets a save keep only the grid. The steps below share one rng,
## so their order is part of the result.
func generate(seed_val: int, lvl := 0) -> void:
	level = lvl
	var cfg: Dictionary = LEVELS[lvl]
	h = cfg["h"]
	sky_limit = cfg["sky"]
	heat_row = cfg["heat_row"]
	row_offset = cfg["row_offset"]
	grid = PackedByteArray()
	grid.resize(W * h)
	host = PackedByteArray()
	host.resize(W * h)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	_lay_strata(cfg, seed_val, rng)
	_scatter_veins(cfg, rng)
	_grow_lumen(cfg, rng)
	for y in range(h - 2, h):
		for x in W:
			grid[y * W + x] = BEDROCK
	_place_chambers(cfg, rng)
	_clear_surface(cfg)
	_refresh_all()


## Fills the grid with its rock layers, caves and boulders, and records the
## plain rock of every cell in `host`.
func _lay_strata(cfg: Dictionary, seed_val: int, rng: RandomNumberGenerator) -> void:
	var caves := FastNoiseLite.new()
	caves.seed = seed_val
	caves.frequency = cfg["cave_freq"]
	var strata_noise := FastNoiseLite.new()
	strata_noise.seed = seed_val + 99
	strata_noise.frequency = 0.025
	var strata: Array = cfg["strata"]
	var base: int = strata[0][1]
	var cut: float = cfg["cave_cut"]
	# Boulders: a chance per cell, plus a little more with every row down.
	var boulders: Array = cfg["boulders"]
	var boulder_chance: float = boulders[0]
	var boulder_falloff: float = boulders[1]

	for y in h:
		for x in W:
			# The noise warps the layer boundaries so they aren't ruler-straight.
			var depth := float(y) + strata_noise.get_noise_2d(x, y) * 28.0
			var t := base
			for s: Array in strata:
				var from: float = s[0]
				if depth > from:
					t = s[1]
			host[y * W + x] = t
			if y == 0:
				t = cfg["top"]
			elif y > 6 and caves.get_noise_2d(x, y * 1.6) > cut:
				t = AIR
			elif y > 5 and rng.randf() < boulder_chance + y / boulder_falloff:
				t = BOULDER
			grid[y * W + x] = t


## Ore bands first, then the hazard veins (magma, gas, ice, crumbling rock).
func _scatter_veins(cfg: Dictionary, rng: RandomNumberGenerator) -> void:
	for band: Array in cfg["ore_bands"]:
		var ore: int = band[0]
		var y_min: int = band[1]
		var y_max: int = band[2]
		var count: int = band[3]
		var max_size: int = band[4]
		for i in count:
			var vx := rng.randi_range(0, W - 1)
			var vy := rng.randi_range(y_min, y_max)
			_vein(rng, ore, vx, vy, rng.randi_range(1, max_size))

	for v: Array in cfg["veins"]:
		var tile: int = v[0]
		var count: int = v[1]
		var y_min: int = v[2]
		var y_max: int = v[3]
		var min_size: int = v[4]
		var max_size: int = v[5]
		if y_max < 0:
			y_max += h
		for i in count:
			_vein(
				rng,
				tile,
				rng.randi_range(0, W - 1),
				rng.randi_range(y_min, y_max),
				rng.randi_range(min_size, max_size)
			)


## Lumen crystals grow out of rock that faces a cave.
func _grow_lumen(cfg: Dictionary, rng: RandomNumberGenerator) -> void:
	var lumen: float = cfg["lumen"]
	if lumen <= 0.0:
		return
	for y in range(4, h - 18):
		for x in range(1, W - 1):
			if is_ground(grid[y * W + x]) and rng.randf() < lumen and _touches_air(x, y):
				grid[y * W + x] = LUMEN


## The twin vaults, then the level's finale: the Core's vault or the Warden's hall.
func _place_chambers(cfg: Dictionary, rng: RandomNumberGenerator) -> void:
	vaults.clear()
	relics.clear()
	gate_pads.clear()
	arena_rect = Rect2i()
	arena_floor = -1
	arena_switches = []
	core_home = Vector2i(-1, -1)
	for plan: Array in cfg["vaults"]:
		var top: int = plan[0]
		var treasure: int = plan[1]
		var relic: String = plan[2]
		_place_vault(rng, top, treasure, relic, false)
	if cfg["finale"] == "core":
		_place_vault(rng, h - 9, HEARTCORE, "", true)
	else:
		_place_arena()


## A safe start: the depot pad with plain ground just under the base area and,
## on the Crust, the Gate's plating and its two pads.
func _clear_surface(cfg: Dictionary) -> void:
	var strata: Array = cfg["strata"]
	var base: int = strata[0][1]
	for x in range(PAD_X0, PAD_X1 + 1):
		grid[x] = PLATE
	for y in range(1, 4):
		for x in range(0, 14):
			if not is_ground(grid[y * W + x]) and not is_ore(grid[y * W + x]):
				grid[y * W + x] = base
	if level == 0:
		for x in range(GATE_X0, GATE_X1 + 1):
			grid[x] = PLATE
			for y in range(1, 3):
				grid[y * W + x] = base
		gate_pads = [Vector2i(GATE_X0 + 2, 0), Vector2i(GATE_X1 - 2, 0)]
		for p in gate_pads:
			grid[p.x] = SWITCH


## Rebuilds a saved level: the same terrain from its seed, then the tiles as
## the players left them. Goes around set_tile, so nothing reacts to the change.
func restore_grid(seed_val: int, lvl: int, saved: PackedByteArray) -> void:
	generate(seed_val, lvl)
	if saved.size() == grid.size():
		grid = saved.duplicate()
		_refresh_all()


func _refresh_all() -> void:
	tilemap.clear()
	features.clear()
	shadows.clear()
	for y in h:
		for x in W:
			_refresh(Vector2i(x, y))
	backdrop.queue_redraw()
	scenery.queue_redraw()


func _touches_air(x: int, y: int) -> bool:
	return (
		grid[y * W + x - 1] == AIR
		or grid[y * W + x + 1] == AIR
		or grid[(y - 1) * W + x] == AIR
		or grid[(y + 1) * W + x] == AIR
	)


func _place_vault(
	rng: RandomNumberGenerator, y0: int, treasure: int, relic: String, with_core: bool
) -> void:
	var x0 := rng.randi_range(8, W - 11)
	var walls: Array[Vector2i] = []
	for y in range(y0 - 1, y0 + 3):
		for x in range(x0 - 1, x0 + 4):
			grid[y * W + x] = VAULT
			# Everything opens but the bottom row, which stays as the floor so
			# rigs can drive in and drill the treasure.
			if y < y0 + 2:
				walls.append(Vector2i(x, y))
	for y in range(y0, y0 + 2):
		for x in range(x0, x0 + 3):
			grid[y * W + x] = treasure
	if with_core:
		core_home = Vector2i(x0 + 1, y0 + 1)
		grid[core_home.y * W + core_home.x] = CORE
	if relic != "":
		var rc := Vector2i(x0 + 1, y0)
		grid[rc.y * W + rc.x] = RELIC
		relics[rc] = relic
	var switches: Array[Vector2i] = [Vector2i(x0 - 6, y0 + 2), Vector2i(x0 + 8, y0 + 2)]
	for sw in switches:
		grid[sw.y * W + sw.x] = SWITCH
		grid[(sw.y - 1) * W + sw.x] = AIR
	vaults.append(
		Vault.new(
			x0,
			y0,
			switches,
			walls,
			Vector2i(x0 - 1, y0 + 2),
			Vector2((x0 + 1.5) * TILE, (y0 + 1.0) * TILE),
			with_core,
			false
		)
	)


## The Warden's chamber at the bottom of the Hollow: a sealed hall whose roof
## gate opens like a vault, with four shield switches set into its floor.
func _place_arena() -> void:
	var ax0 := 9
	var ax1 := 38
	var ay0 := h - 14
	var floor_row := h - 3
	for y in range(ay0 - 1, floor_row + 1):
		for x in range(ax0 - 1, ax1 + 2):
			var t := AIR
			if x == ax0 - 1 or x == ax1 + 1 or y == ay0 - 1:
				t = VAULT
			elif y == floor_row:
				t = PLATE
			grid[y * W + x] = t
	var floor_switches: Array[Vector2i] = []
	for x: int in [12, 19, 28, 35]:
		grid[floor_row * W + x] = SWITCH
		floor_switches.append(Vector2i(x, floor_row))
	var roof := ay0 - 1
	# An antechamber along the roof, joining both gate switches and the lift.
	for y in range(roof - 2, roof):
		for x in range(12, 36):
			grid[y * W + x] = AIR
	var switches: Array[Vector2i] = [Vector2i(14, roof), Vector2i(33, roof)]
	for sw in switches:
		grid[sw.y * W + sw.x] = SWITCH
		grid[(sw.y - 1) * W + sw.x] = AIR
	var walls: Array[Vector2i] = []
	for x in range(22, 26):
		walls.append(Vector2i(x, roof))
	arena_rect = Rect2i(ax0, ay0, ax1 - ax0 + 1, floor_row - ay0)
	arena_floor = floor_row
	arena_switches = floor_switches
	vaults.append(
		Vault.new(
			22,
			roof,
			switches,
			walls,
			Vector2i(20, roof),
			Vector2(24.0 * TILE, (roof + 0.5) * TILE),
			false,
			true
		)
	)


## Wall cells of a vault that are still standing.
func vault_walls(v: Vault) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c in v.walls:
		if get_tile(c) == VAULT:
			out.append(c)
	return out


func _vein(rng: RandomNumberGenerator, t: int, x: int, y: int, size: int) -> void:
	for i in size:
		if x >= 0 and x < W and y > 1 and y < h - 2:
			if is_ground(grid[y * W + x]):
				grid[y * W + x] = t
		match rng.randi_range(0, 3):
			0:
				x += 1
			1:
				x -= 1
			2:
				y += 1
			_:
				y -= 1


# --- tile rendering ------------------------------------------------------------


## Redraws one cell from the grid: its rock, any feature set into it, or, for
## an open cell, the shadow its solid neighbours cast.
func _refresh(c: Vector2i) -> void:
	if c.x < 0 or c.x >= W or c.y < 0 or c.y >= h:
		return
	var t: int = grid[c.y * W + c.x]
	if t == AIR:
		tilemap.erase_cell(c)
		features.erase_cell(c)
		var solid := 0
		for i in 4:
			if get_tile(c + _DIRS[i]) != AIR:
				solid |= 1 << i
		if solid == 0:
			shadows.erase_cell(c)
		else:
			shadows.set_cell(c, SRC_SHADOW, Vector2i(solid, 0))
		return
	shadows.erase_cell(c)
	var mask := 0
	for i in 4:
		if get_tile(c + _DIRS[i]) == AIR:
			mask |= 1 << i
	var variant := (c.x * 7 + c.y * 13 + (c.x * c.y) % 5) % VARIANTS
	if is_embedded(t):
		tilemap.set_cell(c, SRC_ROCK, Vector2i(host[c.y * W + c.x], variant * MASKS + mask))
		features.set_cell(c, SRC_FEATURE, Vector2i(t, variant))
	else:
		tilemap.set_cell(c, SRC_ROCK, Vector2i(t, variant * MASKS + mask))
		features.erase_cell(c)


func _build_tileset() -> TileSet:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var ts := TileSet.new()
	ts.tile_size = Vector2i(TILE, TILE)
	# The rock and feature painters share one rng, so their order matters.
	ts.add_source(_build_rock_atlas(rng), SRC_ROCK)
	ts.add_source(_build_feature_atlas(rng), SRC_FEATURE)
	ts.add_source(_build_shadow_atlas(), SRC_SHADOW)
	return ts


func _atlas(img: Image) -> TileSetAtlasSource:
	var atlas := TileSetAtlasSource.new()
	atlas.texture = ImageTexture.create_from_image(img)
	atlas.texture_region_size = Vector2i(TILE, TILE)
	return atlas


## Every tile type in each variant, shaded for each combination of open sides.
func _build_rock_atlas(rng: RandomNumberGenerator) -> TileSetAtlasSource:
	var bases := Image.create(TILE * TYPE_COUNT, TILE * VARIANTS, false, Image.FORMAT_RGBA8)
	for t in range(1, TYPE_COUNT):
		for v in VARIANTS:
			_paint_tile(bases, t * TILE, v * TILE, t, rng)
	var img := Image.create(TILE * TYPE_COUNT, TILE * MASKS * VARIANTS, false, Image.FORMAT_RGBA8)
	for t in range(1, TYPE_COUNT):
		for v in VARIANTS:
			var src := Rect2i(t * TILE, v * TILE, TILE, TILE)
			for mask in MASKS:
				var dst := Vector2i(t * TILE, (v * MASKS + mask) * TILE)
				img.blit_rect(bases, src, dst)
				if mask != 0:
					_paint_edges(img, dst.x, dst.y, t, mask)
	var atlas := _atlas(img)
	for t in range(1, TYPE_COUNT):
		for row in MASKS * VARIANTS:
			atlas.create_tile(Vector2i(t, row))
	return atlas


## Features with a clear background, laid over their host rock.
func _build_feature_atlas(rng: RandomNumberGenerator) -> TileSetAtlasSource:
	var img := Image.create(TILE * TYPE_COUNT, TILE * VARIANTS, false, Image.FORMAT_RGBA8)
	for t in range(1, TYPE_COUNT):
		if is_embedded(t):
			for v in VARIANTS:
				_paint_feature(img, t * TILE, v * TILE, t, rng)
	var atlas := _atlas(img)
	for t in range(1, TYPE_COUNT):
		if is_embedded(t):
			for v in VARIANTS:
				atlas.create_tile(Vector2i(t, v))
	return atlas


## Contact shadows for open cells, one per mask of solid neighbours. Rock
## overhead casts the deepest shadow.
func _build_shadow_atlas() -> TileSetAtlasSource:
	var img := Image.create(TILE * MASKS, TILE, false, Image.FORMAT_RGBA8)
	# Per side, in _DIRS order: how far the shadow reaches (px) and how dark it starts.
	var depth: Array[float] = [13.0, 9.0, 7.0, 9.0]
	var strength: Array[float] = [0.55, 0.38, 0.3, 0.38]
	for mask in range(1, MASKS):
		for y in TILE:
			for x in TILE:
				var dist: Array[float] = [
					float(y), float(TILE - 1 - x), float(TILE - 1 - y), float(x)
				]
				var a := 0.0
				for i in 4:
					if mask & (1 << i) != 0 and dist[i] < depth[i]:
						var f := 1.0 - dist[i] / depth[i]
						a = maxf(a, f * f * strength[i])
				if a > 0.0:
					img.set_pixel(mask * TILE + x, y, Color(0.0, 0.0, 0.02, a))
	var atlas := _atlas(img)
	for mask in range(1, MASKS):
		atlas.create_tile(Vector2i(mask, 0))
	return atlas


## Shades the sides of a tile that face open air: a dark outline, a lit lip on
## top, shadow underneath, and clipped corners so tunnels look carved.
func _paint_edges(img: Image, ox: int, oy: int, t: int, mask: int) -> void:
	var up := mask & 1 != 0
	var right := mask & 2 != 0
	var down := mask & 4 != 0
	var left := mask & 8 != 0
	var grassy := t == GRASS or t == MOSS
	var outline := BASE_COLOR[t].darkened(0.62)
	var n := TILE - 1
	for i in TILE:
		if up and not grassy:
			_shade(img, ox + i, oy, outline, 1.0)
			_tint(img, ox + i, oy + 1, 0.22)
			_tint(img, ox + i, oy + 2, 0.10)
		if down:
			_shade(img, ox + i, oy + n, outline, 1.0)
			_tint(img, ox + i, oy + n - 1, -0.30)
			_tint(img, ox + i, oy + n - 2, -0.16)
		if left:
			_shade(img, ox, oy + i, outline, 1.0)
			_tint(img, ox + 1, oy + i, 0.10)
		if right:
			_shade(img, ox + n, oy + i, outline, 1.0)
			_tint(img, ox + n - 1, oy + i, -0.22)
			_tint(img, ox + n - 2, oy + i, -0.10)
	# Clipped corners where two open sides meet.
	var clear := Color(0, 0, 0, 0)
	for k in 3:
		for j in 3 - k:
			if up and left and not grassy:
				img.set_pixel(ox + j, oy + k, outline if j + k == 2 else clear)
			if up and right and not grassy:
				img.set_pixel(ox + n - j, oy + k, outline if j + k == 2 else clear)
			if down and left:
				img.set_pixel(ox + j, oy + n - k, outline if j + k == 2 else clear)
			if down and right:
				img.set_pixel(ox + n - j, oy + n - k, outline if j + k == 2 else clear)


func _shade(img: Image, x: int, y: int, c: Color, a: float) -> void:
	var cur := img.get_pixel(x, y)
	if cur.a > 0.0:
		img.set_pixel(x, y, cur.lerp(c, a))


func _tint(img: Image, x: int, y: int, amount: float) -> void:
	var cur := img.get_pixel(x, y)
	if cur.a > 0.0:
		img.set_pixel(x, y, cur.lightened(amount) if amount > 0.0 else cur.darkened(-amount))


## Soft blotch that wraps around the tile, so neighbours blend without seams.
func _blob(img: Image, ox: int, oy: int, rng: RandomNumberGenerator, amount: float) -> void:
	var bx := rng.randi_range(0, TILE - 1)
	var by := rng.randi_range(0, TILE - 1)
	var br := rng.randi_range(3, 6)
	for dy in range(-br, br + 1):
		for dx in range(-br, br + 1):
			if dx * dx + dy * dy <= br * br:
				_tint(img, ox + posmod(bx + dx, TILE), oy + posmod(by + dy, TILE), amount)


func _line(img: Image, ox: int, oy: int, from: Vector2, to: Vector2, c: Color) -> void:
	var steps := int(maxf(absf(to.x - from.x), absf(to.y - from.y))) + 1
	for i in steps + 1:
		var p := from.lerp(to, float(i) / steps)
		img.set_pixel(ox + clampi(int(p.x), 0, TILE - 1), oy + clampi(int(p.y), 0, TILE - 1), c)


# Pixel art works on whole pixels: integer division is intended in the painters below.
@warning_ignore_start("integer_division")


func _gem(img: Image, ox: int, oy: int, cx: int, cy: int, r: int, gem: Color) -> void:
	var rim := gem.darkened(0.65)
	for dy in range(-r - 1, r + 2):
		for dx in range(-r - 1, r + 2):
			var d := absi(dx) + absi(dy)
			if d > r + 1:
				continue
			var x := ox + clampi(cx + dx, 0, TILE - 1)
			var y := oy + clampi(cy + dy, 0, TILE - 1)
			var g := gem
			if d == r + 1:
				g = rim
			elif dx + dy < -r / 2:
				g = gem.lightened(0.55)
			elif dx + dy > r / 2:
				g = gem.darkened(0.35)
			img.set_pixel(x, y, g)
	img.set_pixel(ox + clampi(cx - 1, 0, TILE - 1), oy + clampi(cy - 1, 0, TILE - 1), Color.WHITE)


func _paint_tile(img: Image, ox: int, oy: int, t: int, rng: RandomNumberGenerator) -> void:
	var base := BASE_COLOR[t]
	for y in TILE:
		for x in TILE:
			var c := base.darkened(rng.randf() * 0.10)
			if rng.randf() < 0.04:
				c = base.lightened(0.10)
			img.set_pixel(ox + x, oy + y, c)
	for i in 4:
		_blob(img, ox, oy, rng, 0.07 if i % 2 == 0 else -0.08)

	match t:
		GRASS, MOSS:
			var blade := Color("5a8f3a") if t == GRASS else Color("2fbf9f")
			var root := Color("3e6b28") if t == GRASS else Color("1b6f66")
			for x in TILE:
				var hh := 5 + rng.randi_range(0, 3)
				for y in hh:
					img.set_pixel(
						ox + x, oy + y, blade.darkened(rng.randf() * 0.2) if y < hh - 1 else root
					)
				if t == MOSS and rng.randf() < 0.18:
					img.set_pixel(ox + x, oy + 1, Color("b8fff0"))
		DIRT, RUSTITE:
			for i in 5:
				var px := rng.randi_range(2, TILE - 4)
				var py := rng.randi_range(2, TILE - 4)
				img.set_pixel(ox + px, oy + py, base.lightened(0.22))
				img.set_pixel(ox + px + 1, oy + py, base.lightened(0.14))
				img.set_pixel(ox + px, oy + py + 1, base.darkened(0.3))
				img.set_pixel(ox + px + 1, oy + py + 1, base.darkened(0.3))
		CLAY, BLUECAP:
			for i in 3:
				var sy := 4 + i * 10 + rng.randi_range(-2, 2)
				var ph := rng.randf() * TAU
				for x in TILE:
					var y := clampi(sy + roundi(sin(x * TAU / TILE + ph) * 1.6), 0, TILE - 1)
					_tint(img, ox + x, oy + y, -0.16)
					_tint(img, ox + x, oy + mini(y + 1, TILE - 1), 0.07)
		STONE, SUNSTONE, GLIMMER, GAS:
			for i in 2:
				var p := Vector2(rng.randi_range(3, 28), rng.randi_range(3, 28))
				for k in 9:
					_tint(
						img,
						ox + clampi(int(p.x), 0, TILE - 1),
						oy + clampi(int(p.y), 0, TILE - 1),
						-0.28
					)
					p += (
						Vector2(rng.randi_range(-1, 1), 1)
						if i == 0
						else Vector2(1, rng.randi_range(-1, 1))
					)
			for i in 6:
				_tint(
					img, ox + rng.randi_range(0, TILE - 1), oy + rng.randi_range(0, TILE - 1), 0.2
				)
		BASALT, VERDITE, HEARTCORE:
			for i in 4:
				var x := 3 + i * 8 + rng.randi_range(-1, 1)
				for y in TILE:
					if rng.randf() < 0.85:
						_tint(img, ox + posmod(x + (1 if y % 11 > 6 else 0), TILE), oy + y, -0.22)
			for i in 3:
				img.set_pixel(
					ox + rng.randi_range(1, TILE - 2),
					oy + rng.randi_range(1, TILE - 2),
					Color("7a2e1d")
				)
		SHALE, FROSTGLASS:
			for i in 5:
				var d := i * 7 + rng.randi_range(0, 2)
				for x in TILE:
					_tint(img, ox + x, oy + posmod(d + x / 3, TILE), -0.14)
			for i in 4:
				img.set_pixel(
					ox + rng.randi_range(0, TILE - 1),
					oy + rng.randi_range(0, TILE - 1),
					Color("9fbdd0")
				)
		GEODE, STARMETAL, LUMEN:
			for i in 7:
				var px := rng.randi_range(2, TILE - 4)
				var py := rng.randi_range(2, TILE - 4)
				var glint := Color("8e7cc3") if i % 2 == 0 else Color("5ec4b6")
				img.set_pixel(ox + px, oy + py, glint)
				img.set_pixel(ox + px + 1, oy + py + 1, glint.darkened(0.4))
				img.set_pixel(ox + px, oy + py + 1, glint.darkened(0.2))
		OBSIDIAN, VOIDPEARL:
			for i in 4:
				var d := rng.randi_range(0, TILE - 1)
				var ln := rng.randi_range(6, 14)
				var sx := rng.randi_range(0, TILE - 1)
				for k in ln:
					_tint(
						img,
						ox + posmod(sx + k, TILE),
						oy + posmod(d - k, TILE),
						0.2 if i % 2 == 0 else 0.1
					)
		ICE:
			for i in 5:
				var sx := rng.randi_range(0, TILE - 1)
				var sy := rng.randi_range(0, TILE - 1)
				for k in rng.randi_range(5, 12):
					img.set_pixel(
						ox + posmod(sx + k, TILE), oy + posmod(sy - k, TILE), Color("e8fbff")
					)
			for i in 4:
				_blob(img, ox, oy, rng, -0.05)
		CRUMBLE:
			var crack := base.darkened(0.55)
			for i in 3:
				var y := 5 + i * 10 + rng.randi_range(-2, 2)
				_line(
					img, ox, oy, Vector2(0, y), Vector2(TILE - 1, y + rng.randi_range(-3, 3)), crack
				)
			for i in 4:
				var x := 3 + i * 8 + rng.randi_range(-2, 2)
				var y0 := rng.randi_range(0, 20)
				_line(
					img, ox, oy, Vector2(x, y0), Vector2(x + rng.randi_range(-3, 3), y0 + 11), crack
				)
		BEDROCK:
			for y in TILE:
				for x in TILE:
					if (x + y) % 7 == 0:
						img.set_pixel(ox + x, oy + y, Color("2c2933"))
		PLATE:
			for y in TILE:
				for x in TILE:
					if y < 6:
						img.set_pixel(
							ox + x,
							oy + y,
							Color("ffc300") if ((x + y) / 4) % 2 == 0 else Color("1b1b1b")
						)
					elif y == 6 or y == 19:
						img.set_pixel(ox + x, oy + y, Color("3b444b"))
			for p: Vector2i in [
				Vector2i(4, 10), Vector2i(27, 10), Vector2i(4, 27), Vector2i(27, 27)
			]:
				img.set_pixel(ox + p.x, oy + p.y, Color("c9d1d9"))
				img.set_pixel(ox + p.x + 1, oy + p.y + 1, Color("2b2f33"))
		MAGMA:
			for y in TILE:
				for x in TILE:
					var n := sin(x * 0.55 + y * 0.3) + sin(y * 0.7 - x * 0.2) + rng.randf() * 0.6
					if n > 1.1:
						img.set_pixel(ox + x, oy + y, Color("ffd166"))
					elif n > 0.5:
						img.set_pixel(ox + x, oy + y, Color("f77f00"))
					elif n < -1.0:
						img.set_pixel(ox + x, oy + y, Color("5c1a0b"))
		VAULT, RELIC:
			for y in TILE:
				for x in TILE:
					if x % 16 == 0 or y % 16 == 0:
						img.set_pixel(ox + x, oy + y, Color("1b1d2e"))
					elif x % 16 == 1 or y % 16 == 1:
						_tint(img, ox + x, oy + y, 0.12)
			if t == VAULT:
				for i in range(6, 26):
					img.set_pixel(ox + i, oy + 16 + int(sin(i * 0.6) * 4.0), Color("72efdd"))
					img.set_pixel(ox + i, oy + 17 + int(sin(i * 0.6) * 4.0), Color("2a9d8f"))
		SWITCH, LIFT:
			var lit := Color("72efdd") if t == SWITCH else Color("80ed99")
			for y in TILE:
				for x in TILE:
					var d := Vector2(x - 15.5, y - 15.5).length()
					if d < 9.0:
						img.set_pixel(ox + x, oy + y, lit.darkened(d / 14.0))
					elif d < 11.0:
						img.set_pixel(ox + x, oy + y, Color("1b1d2e"))
			if t == LIFT:
				for k in 2:
					for i in 5:
						img.set_pixel(ox + 15 - i, oy + 11 + k * 6 + i, Color("0b3d2e"))
						img.set_pixel(ox + 16 + i, oy + 11 + k * 6 + i, Color("0b3d2e"))
						img.set_pixel(ox + 15 - i, oy + 12 + k * 6 + i, Color("0b3d2e"))
						img.set_pixel(ox + 16 + i, oy + 12 + k * 6 + i, Color("0b3d2e"))
		CORE:
			for y in TILE:
				for x in TILE:
					var d := Vector2(x - 15.5, y - 15.5).length()
					if d < 12.0:
						var c := Color("ff9e00").lerp(
							Color("fff3b0"), clampf(1.0 - d / 8.0, 0.0, 1.0)
						)
						img.set_pixel(ox + x, oy + y, c)
					elif d < 14.0:
						img.set_pixel(ox + x, oy + y, Color("9d0208"))

	if t == RELIC:
		var gold := GEM_COLOR[RELIC]
		_gem(img, ox, oy, 16, 15, 8, gold)
		_gem(img, ox, oy, 16, 15, 3, Color("fff3b0"))
		for a in 12:
			var p := Vector2(16, 15) + Vector2.from_angle(a * TAU / 12.0) * 13.0
			img.set_pixel(ox + int(p.x), oy + int(p.y), gold)


## Ore gems, boulders, gas bubbles and crystals, on a clear background.
func _paint_feature(img: Image, ox: int, oy: int, t: int, rng: RandomNumberGenerator) -> void:
	if t == BOULDER:
		for y in TILE:
			for x in TILE:
				var d := Vector2(x - 15.5, y - 16.5).length()
				if d < 14.0:
					var shade := Color("9a928a").darkened(clampf((x + y - 18) / 40.0, 0.0, 0.5))
					if d > 12.5:
						shade = Color("2a2522")
					elif rng.randf() < 0.1:
						shade = shade.darkened(0.2)
					img.set_pixel(ox + x, oy + y, shade)
		for i in 6:
			img.set_pixel(ox + 10 + i, oy + 12 + i / 2, Color("3a3430"))
		for i in 4:
			img.set_pixel(ox + 9 + i, oy + 8, Color("c9c2ba"))
	elif t == GAS:
		for i in 7:
			var bx := rng.randi_range(5, TILE - 6)
			var by := rng.randi_range(5, TILE - 6)
			var br := rng.randi_range(2, 4)
			for dy in range(-br, br + 1):
				for dx in range(-br, br + 1):
					var dd := Vector2(dx, dy).length()
					if dd <= br:
						img.set_pixel(
							ox + bx + dx,
							oy + by + dy,
							Color("d9ed92") if dd < br - 1 else Color("76c893")
						)
	elif t == LUMEN:
		var lum := GEM_COLOR[LUMEN]
		for i in 4:
			var bx := 6 + i * 6 + rng.randi_range(-1, 1)
			var top := rng.randi_range(4, 12)
			for y in range(top, 28):
				var half := 1 + (y - top) / 7
				for dx in range(-half, half + 1):
					var c := lum.lightened(0.5) if dx < 0 else lum.darkened(0.25 if dx > 0 else 0.0)
					img.set_pixel(ox + clampi(bx + dx, 0, TILE - 1), oy + y, c)
			img.set_pixel(ox + bx, oy + top, Color.WHITE)
	elif is_ore(t):
		var gem := GEM_COLOR[t]
		var count := 3 + rng.randi_range(0, 2)
		for i in count:
			_gem(
				img,
				ox,
				oy,
				rng.randi_range(7, TILE - 8),
				rng.randi_range(7, TILE - 8),
				rng.randi_range(2, 4),
				gem
			)
		if t == HEARTCORE or t == VOIDPEARL:
			_gem(img, ox, oy, 16, 16, 5, gem)


@warning_ignore_restore("integer_division")


func _build_wall_texture() -> ImageTexture:
	var s := 64
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for y in s:
		for x in s:
			var v := 0.62 + rng.randf() * 0.1
			img.set_pixel(x, y, Color(v, v, v))
	for i in 26:
		var bx := rng.randi_range(0, s - 1)
		var by := rng.randi_range(0, s - 1)
		var br := rng.randi_range(3, 9)
		var amt := rng.randf_range(-0.16, 0.12)
		for dy in range(-br, br + 1):
			for dx in range(-br, br + 1):
				if dx * dx + dy * dy <= br * br:
					var px := posmod(bx + dx, s)
					var py := posmod(by + dy, s)
					var c := img.get_pixel(px, py)
					# A faint rim only: hard rings read as a repeating pattern.
					var edge := dx * dx + dy * dy > (br - 1) * (br - 1)
					img.set_pixel(
						px,
						py,
						(
							c.darkened(0.06)
							if edge
							else (c.lightened(amt) if amt > 0.0 else c.darkened(-amt))
						)
					)
	return ImageTexture.create_from_image(img)


# --- backdrop ------------------------------------------------------------------


func _draw_scenery() -> void:
	var wpx := float(W * TILE)
	var top := float(sky_limit * TILE) - 400.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242 + level
	var batch := TriBatch.new()
	if level == 0:
		_draw_sky(batch, wpx, top, rng)
	else:
		_draw_cavern(batch, wpx, top, rng)
	batch.flush(scenery.get_canvas_item())


func _draw_backdrop() -> void:
	var wpx := float(W * TILE)
	var hpx := float(h * TILE)
	var top := float(sky_limit * TILE) - 400.0

	# Dug-out back wall: rock texture tinted by the stratum, darker with depth.
	var strata: Array = LEVELS[level]["strata"]
	var step := 8
	for y in range(0, h, step):
		var t: int = strata[0][1]
		for s: Array in strata:
			var from: int = s[0]
			if y >= from:
				t = s[1]
		var tint := BASE_COLOR[t].darkened(0.5 + 0.3 * float(y) / h)
		backdrop.draw_texture_rect(wall_tex, Rect2(0, y * TILE, wpx, step * TILE), true, tint)
	backdrop.draw_rect(Rect2(0, 0, wpx, 10), Color(0, 0, 0, 0.35))

	# Canyon walls at the edges of the dig site.
	var cliff := Color("2a2430") if level == 0 else Color("1c2733")
	backdrop.draw_texture_rect(wall_tex, Rect2(-2048, top, 2048, hpx - top + 640), true, cliff)
	backdrop.draw_texture_rect(wall_tex, Rect2(wpx, top, 2048, hpx - top + 640), true, cliff)
	var batch := TriBatch.new()
	batch.rect(Rect2(-6, top, 6, hpx - top), cliff.lightened(0.18))
	batch.rect(Rect2(wpx, top, 6, hpx - top), cliff.lightened(0.18))
	batch.rect(Rect2(-2048, hpx, wpx + 4096, 800), Color("0b0a0f"))
	batch.flush(backdrop.get_canvas_item())


func _draw_sky(batch: TriBatch, wpx: float, top: float, rng: RandomNumberGenerator) -> void:
	var sky_top := Color("141b3d")
	var sky_mid := Color("5b3a6e")
	var sky_bot := Color("f0a07a")
	batch.rect(Rect2(-2048, top - 2000, wpx + 4096, 2000), sky_top)
	var bands := 40
	for i in bands:
		var f := float(i) / (bands - 1)
		var c := (
			sky_top.lerp(sky_mid, f / 0.55)
			if f < 0.55
			else sky_mid.lerp(sky_bot, (f - 0.55) / 0.45)
		)
		batch.rect(
			Rect2(-2048, lerpf(top, 0.0, float(i) / bands), wpx + 4096, -top / bands + 1.0), c
		)
	for i in 160:
		var p := Vector2(rng.randf_range(-300, wpx + 300), rng.randf_range(top, -330))
		var a := clampf((-330 - p.y) / 500.0, 0.1, 0.9) * rng.randf_range(0.4, 1.0)
		batch.rect(
			Rect2(p, Vector2(2, 2) if rng.randf() < 0.2 else Vector2(1, 1)), Color(1, 1, 1, a)
		)
	var sun := Vector2(wpx * 0.72, -215)
	for i in 5:
		batch.circle(sun, 130.0 - i * 18.0, Color(1.0, 0.8, 0.55, 0.05 + i * 0.015))
	batch.circle(sun, 52, Color("ffe2ad"))
	batch.circle(sun + Vector2(-8, -8), 36, Color("fff1d0"))
	# A second, ringed moon.
	var moon := Vector2(wpx * 0.2, -520)
	batch.circle(moon, 22, Color("b8a9c9"))
	batch.circle(moon + Vector2(6, -4), 20, Color("d6cadd"))
	batch.arc(moon, 34, -0.5, PI + 0.5, 24, Color(0.85, 0.8, 0.9, 0.5), 2.0)
	# Clouds.
	for i in 7:
		var c := Vector2(rng.randf_range(-100, wpx + 100), rng.randf_range(-430, -250))
		var col := Color(1.0, 0.75, 0.7, 0.18)
		for k in 5:
			batch.xform = Transform2D(
				0.0, Vector2(2.4, 0.7), 0.0, c + Vector2(k * 26 - 52, rng.randf_range(-5, 5))
			)
			batch.circle(Vector2.ZERO, rng.randf_range(12, 20), col)
		batch.xform = Transform2D.IDENTITY
	# Three ranges of mesas, nearer ones darker.
	var cols: Array[Color] = [Color("8a5d7a"), Color("6d4c63"), Color("4a3550")]
	for layer in 3:
		var pts := PackedVector2Array([Vector2(-400, 0)])
		var x := -400.0
		var hh := 170.0 - layer * 45.0
		while x < wpx + 400:
			var w := rng.randf_range(90, 220)
			var y := -rng.randf_range(hh * 0.45, hh)
			pts.append(Vector2(x + 14, y))
			pts.append(Vector2(x + w - 14, y + rng.randf_range(-8, 8)))
			x += w
			if rng.randf() < 0.5:
				var gap := rng.randf_range(40, 120)
				pts.append(Vector2(x + 10, -hh * 0.3))
				pts.append(Vector2(x + gap - 10, -hh * 0.3))
				x += gap
		pts.append(Vector2(x, 0))
		batch.polygon(pts, cols[layer])
		batch.polyline(pts, cols[layer].lightened(0.16), 2.0)
	# Dead trees and rocks on the far ridge line.
	for i in 16:
		var bx := rng.randf_range(-200, wpx + 200)
		var col := Color("2e2136")
		if i % 3 == 0:
			batch.circle(Vector2(bx, 0), rng.randf_range(8, 16), col)
		else:
			var th := rng.randf_range(26, 48)
			batch.line(Vector2(bx, 0), Vector2(bx, -th), col, 3.0)
			batch.line(Vector2(bx, -th * 0.5), Vector2(bx - 12, -th * 0.8), col, 2.0)
			batch.line(Vector2(bx, -th * 0.7), Vector2(bx + 10, -th * 1.0), col, 2.0)


func _draw_cavern(batch: TriBatch, wpx: float, top: float, rng: RandomNumberGenerator) -> void:
	var c_top := Color("06141c")
	var c_bot := Color("123a44")
	batch.rect(Rect2(-2048, top - 2000, wpx + 4096, 2000), c_top)
	var bands := 24
	for i in bands:
		batch.rect(
			Rect2(-2048, lerpf(top, 0.0, float(i) / bands), wpx + 4096, -top / bands + 1.0),
			c_top.lerp(c_bot, float(i) / (bands - 1))
		)
	# Giant crystals glowing in the distance.
	for i in 22:
		var bx := rng.randf_range(-200, wpx + 200)
		var hh := rng.randf_range(60, 260)
		var w := hh * rng.randf_range(0.12, 0.22)
		var lean := rng.randf_range(-0.35, 0.35) * hh
		var col := Color("2dd4bf") if i % 3 != 0 else Color("a78bfa")
		col.a = rng.randf_range(0.12, 0.3)
		batch.tri(Vector2(bx - w, 0), Vector2(bx + lean, -hh), Vector2(bx + w, 0), col)
		batch.tri(
			Vector2(bx - w, 0),
			Vector2(bx + lean, -hh),
			Vector2(bx - w * 0.2, 0),
			Color(col, col.a * 0.8)
		)
	# Rock ceiling with stalactites.
	var ceil_y := float(sky_limit * TILE)
	batch.flush(scenery.get_canvas_item())
	scenery.draw_texture_rect(
		wall_tex, Rect2(-2048, ceil_y - 1200, wpx + 4096, 1200), true, Color("16212b")
	)
	var x := -200.0
	while x < wpx + 200:
		var w := rng.randf_range(18, 60)
		var hh := rng.randf_range(20, 150)
		batch.tri(
			Vector2(x, ceil_y),
			Vector2(x + w, ceil_y),
			Vector2(x + w * 0.5, ceil_y + hh),
			Color("111a22")
		)
		x += w * rng.randf_range(0.6, 1.4)
	# Drifting spores.
	for i in 120:
		var p := Vector2(rng.randf_range(-200, wpx + 200), rng.randf_range(ceil_y, -6))
		batch.circle(
			p, rng.randf_range(1.0, 2.2), Color(0.55, 1.0, 0.9, rng.randf_range(0.15, 0.6))
		)
