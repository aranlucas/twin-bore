# Save and continue a run

## Why

A full run (Crust → Hollow → Warden) is long. Players want to stop and pick
the same run back up on another evening. Crash protection is a side effect, not
a goal.

## Goals

- Quitting never loses progress: Esc, closing the window, or closing the tab.
- On launch with a save present: a small **Continue / New run** prompt.
- Continue drops both rigs back **exactly where they were**: same spot, fuel,
  hull, cargo, upgrades, and the tunnels as dug. *(Claude's call: the user
  approved autosave but didn't pick between "exact spot" and "back at the
  depot". Exact spot was the recommendation.)*

## Non-goals

- Multiple save slots, manual save/load menus, cloud sync.
- Freezing mid-action moments exactly (magma mid-climb, boulder mid-fall, a
  Warden beam mid-fire).

## Anti-goals

- A stale or broken save file must never crash the game or block a new run.
- Saving must never change the live game (an autosave mid-chase can't drop the
  Core).
- Tests, `--shot` scenes and the benchmark must never read, write or clobber the
  player's save.

## Approaches considered

1. **Snapshot the run state into one file, regenerate the world from its seed,
   then overlay the saved tile grid** (chosen). The world is deterministic from
   `seed_val` + level, so only what players changed is stored. The grid is
   48×360 bytes, which is cheap to store whole.
2. *Checkpoint at the depot*: simpler, but quitting at 1,200 m means a long trip
   back. Rejected by the user's goal.
3. *Godot scene serialisation (`PackedScene.pack`)*: the game builds everything
   in code with inner classes, so this would save half the state and none of the
   grid. Doesn't fit.

## Design

**When it saves:** every 30 s of play, on Esc, and on window close
(`NOTIFICATION_WM_CLOSE_REQUEST`). It never saves during a level change
(`transition > 0`). Once the Warden is beaten, the save is deleted and no more
saves happen.

**File:** `user://savegame.dat`, a Dictionary written with
`FileAccess.store_var`, so ints stay ints and the grid stays a
`PackedByteArray`. It carries a `version` field. A missing, unreadable or
wrong-version file counts as "no save". Writes go to a temp file first, then
replace the real one, so a crash mid-write can't corrupt it.

**What's saved:**
- **Game:** `seed_val`, `level`, `bank`, `won`, `core_recovered`, `relics`,
  `sync_xp`, `sync_level`, `sync_charge`, `deepest_row`, `elapsed`, the contract
  (ore, need, have, reward), `contracts_done`, `stats`.
- **World:** `grid`, each vault's `open`/`seen` (by index), and the relic cells
  still in the ground.
- **Each rig:** position, facing, `levels`, fuel, hull, cargo, charges,
  `heat_shield`, `earned`, state (downed or not) and `down_timer`.
- **Warden:** `phase` only.

**Making mid-action moments safe.** These rules are applied to the *snapshot*,
never to the live game, and reuse rules the game already has:
- A rig carrying the Core: in the snapshot it isn't carrying it, `CORE` is back
  at `world.core_home`, and the magma is off (the same thing that happens on a
  tow).
- A rig mid-dig: saved at `dig_from`, in state NORMAL. The tile isn't dug yet.
- A rig in the depot menu: saved as NORMAL.
- A falling boulder: `BOULDER` is put back at its original cell in the snapshot.
  Only boulders that were already wobbling or falling get re-armed on load.
  There is no grid scan, because generation leaves boulders perched over caves
  on purpose.
- Pending crumbling rock: dropped. The tiles stay crumbling rock and break again
  when stood on.
- Warden: comes back DORMANT on its saved phase at full shield. That's the same
  thing its idle timer already does.
- Downed rig: restored downed, with its saved tow timer.

**Restore path.** This doesn't go through `_load_level`, which would refill
fuel, roll a new contract and show the level card. It also doesn't go through
`set_tile`, which would arm boulders. A new `World` method regenerates from
`seed + level × 7919`, overwrites `grid`, and refreshes every tile. Then Game:
- sets the vault flags;
- prunes `world.relics`;
- rebuilds `lifts` from the open vaults;
- shows the Gate only on the Crust;
- creates the Warden if the level has an arena;
- places the rigs and snaps the cameras to them.

**Continue prompt.** If a save exists at launch, the game holds frozen behind a
prompt drawn by the HUD. It shows the level, depth and bank, then:
**Continue: either action key**, **New run: N**. A new run deletes the save. New
run is on a key nobody presses during play, so it can't be hit by accident.

**Code layout.** A new `scripts/save_game.gd` (`class_name SaveGame`) holds
snapshot, restore and file I/O, so `game.gd` only gains the hooks.
`Game.save_path` defaults to the real path. An empty string turns saving and
loading off.
- `--shot` mode sets it empty.
- `tests/bench.gd` sets it empty.
- `tests/smoke_test.gd` points it at a test file for its round-trip checks and
  deletes that file afterwards.

**Tests (smoke test).**
- Round trip: change the bank, upgrades, cargo, an opened vault and a dug tile;
  save; scramble them; load; check each one.
- Saving mid-Core-haul leaves the live rig carrying the Core, and the loaded
  game has the Core back in its vault with the magma off.
- A corrupt file loads as "no save".

**Docs.** README:
- the Controls note ("Esc quits" becomes "Esc saves and quits");
- a short "Saving" paragraph;
- the check count;
- the Code table.

## Left to the builder

- The exact prompt layout. It follows the existing HUD card style.
- The autosave interval can be tuned, as long as it stays around 30 s.

## Known risk

Godot's web export keeps `user://` in IndexedDB, so saving *should* work in the
browser build. That hasn't been tested here; it needs a check in a real web
export.
