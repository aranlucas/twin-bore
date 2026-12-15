class_name SaveGame
extends RefCounted
## Saves a run to disk and brings it back, so a team can stop and carry on
## another day. The world regenerates from its seed, so only what the players
## changed is kept: the tile grid, the vaults, the team and both rigs.
##
## A save is always a calm moment. Anything mid-flight when it is taken (a Core
## being hauled, a rig half through a tile, a boulder in the air, the Warden's
## attacks) is written down as the safe state the game would fall back to
## anyway. The snapshot never touches the live game.

const PATH := "user://savegame.dat"
const VERSION := 2

## Every key a save must have, and its type. The arrays are positional:
## "contract" is [ore, need, have, reward], "stats" is [income, rescues, tows,
## vaults, time], "vaults" holds an [open, seen] pair per vault in the order
## the world generates them, and "boulders" lists the cells of wobbling ones.
const SCHEMA: Dictionary[String, int] = {
	"version": TYPE_INT,
	"seed_val": TYPE_INT,
	"level": TYPE_INT,
	"bank": TYPE_INT,
	"won": TYPE_BOOL,
	"core_recovered": TYPE_BOOL,
	"relics": TYPE_ARRAY,
	"sync_xp": TYPE_INT,
	"sync_level": TYPE_INT,
	"sync_charge": TYPE_FLOAT,
	"deepest_row": TYPE_INT,
	"elapsed": TYPE_FLOAT,
	"contract": TYPE_ARRAY,
	"contracts_done": TYPE_INT,
	"stats": TYPE_ARRAY,
	"grid": TYPE_PACKED_BYTE_ARRAY,
	"vaults": TYPE_ARRAY,
	"boulders": TYPE_ARRAY,
	"warden_phase": TYPE_INT,
	"rigs": TYPE_ARRAY,
}
## The same for each entry of "rigs".
const RIG_SCHEMA: Dictionary[String, int] = {
	"pos": TYPE_VECTOR2,
	"facing": TYPE_INT,
	"levels": TYPE_DICTIONARY,
	"fuel": TYPE_FLOAT,
	"hull": TYPE_FLOAT,
	"cargo": TYPE_ARRAY,
	"charges": TYPE_INT,
	"heat_shield": TYPE_BOOL,
	"earned": TYPE_INT,
	"downed": TYPE_BOOL,
	"down_timer": TYPE_FLOAT,
	"down_reason": TYPE_STRING,
}


## The run as plain data, with anything mid-flight settled.
static func snapshot(g: Game) -> Dictionary:
	var w := g.world
	var grids: Array[PackedByteArray] = []
	for slice in g.seams:
		grids.append(slice.grid.duplicate())
	var grid := grids[0]
	var rigs: Array[Dictionary] = []
	for r in g.rigs:
		if r.carrying_core and w.core_home.x >= 0:
			# The same thing a tow does: the Core sinks home and the magma drains.
			grid[w.core_home.y * World.W + w.core_home.x] = World.CORE
		rigs.append(_rig_snapshot(r))
	var boulders: Array[Vector3i] = []
	for b in g.boulders:
		boulders.append(Vector3i(b.cell.x, b.cell.y, b.seam))
		# One in mid-air goes back on its perch, to fall again after loading.
		var i := b.cell.y * World.W + b.cell.x
		if b.falling and grids[b.seam][i] == World.AIR:
			grids[b.seam][i] = World.BOULDER
	var vaults: Array[Array] = []
	for v in w.vaults:
		vaults.append([v.open, v.seen])
	var c := g.contract
	var st := g.stats
	return {
		"version": VERSION,
		"seed_val": g.seed_val,
		"level": g.level,
		"bank": g.bank,
		"won": g.won,
		"core_recovered": g.core_recovered,
		"relics": g.relics.duplicate(),
		"sync_xp": g.sync_xp,
		"sync_level": g.sync_level,
		"sync_charge": g.sync_charge,
		"deepest_row": g.deepest_row,
		"elapsed": g.elapsed,
		"contract": [c.ore, c.need, c.have, c.reward],
		"contracts_done": g.contracts_done,
		"stats": [st.income, st.rescues, st.tows, st.vaults, st.time],
		"grid": grid,
		"rear_grids": grids.slice(1),
		"vaults": vaults,
		"boulders": boulders,
		"warden_phase": -1 if g.warden == null else mini(g.warden.phase, Warden.PHASES - 1),
		"rigs": rigs,
	}


## One rig as plain data. A rig halfway through a tile is saved where it stood
## before it started on it.
static func _rig_snapshot(r: Rig) -> Dictionary:
	return {
		"seam": r.world.seam,
		"pos": r.dig_from if r.state == Rig.State.DIGGING else r.position,
		"facing": r.facing,
		"levels": r.levels.duplicate(),
		"cargo": r.cargo.duplicate(),
		"fuel": r.fuel,
		"hull": r.hull,
		"charges": r.charges,
		"heat_shield": r.heat_shield,
		"earned": r.earned,
		"vein_bonus": r.vein_bonus,
		"downed": r.state == Rig.State.DOWNED,
		"down_timer": r.down_timer,
		"down_reason": r.down_reason,
	}


## Writes next to the real file first, so a crash mid-write can't eat the save.
static func write(path: String, data: Dictionary) -> bool:
	if path == "":
		return false
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	var ok := f.store_var(data)
	f.close()
	return ok and DirAccess.rename_absolute(tmp, path) == OK


## The saved run, or {} when there is none or it can't be trusted.
static func read(path: String) -> Dictionary:
	if path == "" or not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var v: Variant = f.get_var() if f.get_length() >= 4 else null
	f.close()
	if typeof(v) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = v
	return d if _valid(d) else {}


## Deletes the save: a new run was chosen, or this one is won.
static func erase(path: String) -> void:
	if path != "" and FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


## One line about a saved run, for the Continue prompt and the resume card.
static func summary(d: Dictionary) -> String:
	var lvl: int = d["level"]
	var row: int = d["deepest_row"]
	var bank: int = d["bank"]
	return (
		"%s  -  %d m  -  $%s"
		% [World.LEVELS[lvl]["name"], row * World.METERS_PER_TILE, Game.fmt(bank)]
	)


## Puts a saved run back into a live game. `d` comes from read().
static func restore(g: Game, d: Dictionary) -> void:
	if d.is_empty():
		return
	g.seed_val = d["seed_val"]
	g.level = d["level"]
	var grid: PackedByteArray = d["grid"]
	g.world.restore_grid(g.level_seed(g.level), g.level, grid)
	g.generate_seams()
	if d["version"] >= 2:
		var rear: Array = d["rear_grids"]
		for i in rear.size():
			var saved_grid: PackedByteArray = rear[i]
			g.seams[i + 1].grid = saved_grid.duplicate()
	g.reset_level_state()
	g.transition = 0.0
	g.show_end = false
	g.burst_t = 0.0
	_restore_team(g, d)
	_restore_level(g, d)
	var rigs: Array = d["rigs"]
	for i in g.rigs.size():
		var saved: Dictionary = rigs[i]
		var seam: int = saved["seam"] if d["version"] >= 2 else 0
		g.rigs[i].world = g.seams[seam]
		_restore_rig(g.rigs[i], saved)
	g.snap_cameras()
	g.show_card("RUN RESUMED", summary(d), 4.0)


## What the team owns and has done: bank, relics, Sync, the order and the stats.
static func _restore_team(g: Game, d: Dictionary) -> void:
	g.bank = d["bank"]
	g.bank_shown = g.bank
	g.won = d["won"]
	g.core_recovered = d["core_recovered"]
	var relics: Array = d["relics"]
	g.relics.assign(relics)
	g.sync_xp = d["sync_xp"]
	g.sync_level = d["sync_level"]
	g.sync_charge = d["sync_charge"]
	g.deepest_row = d["deepest_row"]
	g.elapsed = d["elapsed"]
	var c: Array = d["contract"]
	var ore: int = c[0]
	var need: int = c[1]
	var reward: int = c[3]
	g.contract = Game.Contract.new(ore, need, reward)
	g.contract.have = c[2]
	g.contracts_done = d["contracts_done"]
	var st: Array = d["stats"]
	g.stats = Game.Stats.new()
	g.stats.income = st[0]
	g.stats.rescues = st[1]
	g.stats.tows = st[2]
	g.stats.vaults = st[3]
	g.stats.time = st[4]


## What the freshly rebuilt level needs on top of its grid: which vaults are
## open (and so have a lift), which relics are gone, the boulders left wobbling
## and how many shields the Warden has lost.
static func _restore_level(g: Game, d: Dictionary) -> void:
	var w := g.world
	var vaults: Array = d["vaults"]
	for i in mini(vaults.size(), w.vaults.size()):
		var flags: Array = vaults[i]
		var v := w.vaults[i]
		v.open = flags[0]
		v.seen = flags[1]
		if v.open:
			g.add_lift(v)
	for cell: Vector2i in w.relics.keys():
		if w.get_tile(cell) != World.RELIC:
			w.relics.erase(cell)
	var boulders: Array = d["boulders"]
	for key: Variant in boulders:
		var seam: int = key.z if d["version"] >= 2 else 0
		var x: int = key.x
		var y: int = key.y
		var cell := Vector2i(x, y)
		var slice := g.seams[seam]
		if (
			slice.get_tile(cell) == World.BOULDER
			and slice.get_tile(cell + Vector2i.DOWN) == World.AIR
		):
			g.boulders.append(Game.Boulder.new(cell, w.cell_center(cell), Game.BOULDER_DELAY, seam))
	var phase: int = d["warden_phase"]
	if g.warden != null and phase >= 0:
		g.warden.phase = phase


static func _restore_rig(r: Rig, s: Dictionary) -> void:
	r.position = s["pos"]
	r.velocity = Vector2.ZERO
	r.facing = s["facing"]
	var levels: Dictionary = s["levels"]
	for key: String in r.levels:
		r.levels[key] = levels.get(key, 0)
	var cargo: Array = s["cargo"]
	r.cargo.assign(cargo)
	r.fuel = s["fuel"]
	r.hull = s["hull"]
	r.charges = s["charges"]
	r.heat_shield = s["heat_shield"]
	r.earned = s["earned"]
	# Saves from before vein streaks have no vein bonus.
	var vein: Variant = s.get("vein_bonus", 0)
	r.vein_bonus = vein if typeof(vein) == TYPE_INT else 0
	r.vein_streak = 0
	r.carrying_core = false
	r.state = Rig.State.DOWNED if s["downed"] else Rig.State.NORMAL
	r.down_timer = s["down_timer"]
	r.down_reason = s["down_reason"]
	r.rescue_t = 0.0
	r.dig_t = 0.0
	r.assist_hold = 0.0
	r.assist_armed = false
	r.thrusting = false
	r.menu_index = 0
	# A tile that was put back (the Core, a boulder) may sit where the rig was:
	# lift it to the first open cell above.
	var cell := r.world.cell_of(r.position)
	if r.world.is_solid_cell(cell):
		while r.world.is_solid_cell(cell) and cell.y > r.world.sky_limit:
			cell.y -= 1
		r.position = r.world.cell_center(cell)


## A save is only loaded if every value in it has the right type and is in
## range. Anything else reads as no save, rather than as half of one.
static func _valid(d: Dictionary) -> bool:
	if not _matches(d, SCHEMA) or d["version"] not in [1, VERSION]:
		return false
	var lvl: int = d["level"]
	if lvl < 0 or lvl >= World.LEVELS.size():
		return false
	var grid: PackedByteArray = d["grid"]
	var h: int = World.LEVELS[lvl]["h"]
	if grid.size() != World.W * h:
		return false
	if not _all_of(d["contract"], TYPE_INT, 4) or not _all_of(d["relics"], TYPE_STRING, -1):
		return false
	var contract: Array = d["contract"]
	var ore: int = contract[0]
	if not _is_tile(ore):
		return false
	var relics: Array = d["relics"]
	for id: String in relics:
		if not Game.RELICS.has(id):
			return false
	var st: Array = d["stats"]
	if st.size() != 5 or not _all_of(st.slice(0, 4), TYPE_INT, 4) or typeof(st[4]) != TYPE_FLOAT:
		return false
	var vaults: Array = d["vaults"]
	for flags: Variant in vaults:
		if not _all_of(flags, TYPE_BOOL, 2):
			return false
	if d["version"] >= 2:
		if not _all_of(d.get("rear_grids"), TYPE_PACKED_BYTE_ARRAY, World.SEAMS - 1):
			return false
		for rear: PackedByteArray in d["rear_grids"]:
			if rear.size() != grid.size():
				return false
		if not _all_of(d["boulders"], TYPE_VECTOR3I, -1):
			return false
		for key: Vector3i in d["boulders"]:
			if key.z < 0 or key.z >= World.SEAMS:
				return false
	elif not _all_of(d["boulders"], TYPE_VECTOR2I, -1):
		return false
	var rigs: Array = d["rigs"]
	if rigs.size() != 2:
		return false
	var version: int = d["version"]
	for r: Variant in rigs:
		if not _valid_rig(r, version):
			return false
	return true


static func _valid_rig(r: Variant, version: int) -> bool:
	if typeof(r) != TYPE_DICTIONARY:
		return false
	var rd: Dictionary = r
	if version >= 2:
		if typeof(rd.get("seam")) != TYPE_INT or rd["seam"] < 0 or rd["seam"] >= World.SEAMS:
			return false
	if not _matches(rd, RIG_SCHEMA) or not _all_of(rd["cargo"], TYPE_INT, -1):
		return false
	var cargo: Array = rd["cargo"]
	for t: int in cargo:
		if not _is_tile(t):
			return false
	var levels: Dictionary = rd["levels"]
	for key: String in Rig.UPGRADE_ORDER:
		if typeof(levels.get(key)) != TYPE_INT:
			return false
		var lv: int = levels[key]
		if lv < 0 or lv > Rig.MAX_LEVEL:
			return false
	return true


static func _is_tile(t: int) -> bool:
	return t >= 0 and t < World.TYPE_COUNT


## True when `d` has every key of `schema`, each holding a value of its type.
static func _matches(d: Dictionary, schema: Dictionary[String, int]) -> bool:
	for key: String in schema:
		if not d.has(key) or typeof(d[key]) != schema[key]:
			return false
	return true


## True when `a` is an array of `n` values (any count if n < 0), all of `type`.
static func _all_of(a: Variant, type: int, n: int) -> bool:
	if typeof(a) != TYPE_ARRAY:
		return false
	var arr: Array = a
	if n >= 0 and arr.size() != n:
		return false
	for x: Variant in arr:
		if typeof(x) != type:
			return false
	return true
