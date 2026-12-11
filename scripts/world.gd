class_name World
extends Node2D
## One vertical slice of the mine. The front seam owns the shared objectives.
## MineView renders visible cells from the three seams in each player's viewport.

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

const SEAM_NAMES: Array[String] = ["Front", "Middle", "Back"]
const SEAMS := 3
var seam := 0
var revision := 0
var fx: Fx
var overlay: Overlay

var level := 0
var h := 360
var sky_limit := -24  # rows above the surface you can fly to
var heat_row := HEAT_ROW
var row_offset := 0  # rows of earlier levels above this one, for depth read-outs
var grid := PackedByteArray()
## The plain stratum rock at each cell, whatever sits in it now. Ore, boulders,
## gas and crystals are drawn as features on top of this host rock.
var host := PackedByteArray()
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
	revision += 1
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
	if seam == 0:
		_place_chambers(cfg, rng)
		_clear_surface(cfg)
	revision += 1


## Solid backing keeps players from tunnelling around a locked vault or the arena.
func seal_chambers(front: World) -> void:
	for v in front.vaults:
		var rect := Rect2i(v.x0 - 1, v.y0 - 1, 5, 4)
		if v.arena:
			rect = front.arena_rect.grow(1)
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				grid[y * W + x] = BEDROCK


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
		revision += 1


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
