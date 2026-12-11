<img src="assets/icon.svg" width="64" height="64" alt="">

# Twin Bore

A two-player, same-keyboard co-op mining game made in Godot 4.8.

Drill down through a procedurally generated crust. Haul ore back up to the **DEPOT** pad, sell it into the shared team bank, then spend that money on rig upgrades. Fuel and hull are what keep you alive, and your partner is your safety net.

The run has three acts:

1. **The Crust.** Dig 1,400 m down, opening twin vaults for relics and lift stations on the way, and lift the **Ancient Core** out of the bottom vault. That wakes the planet: magma climbs the shaft behind you while you haul the Core to the surface together.
2. **The Hollow.** The Core powers an old **Gate** on the surface. Both rigs step onto its pads to descend into a second, stranger level of ice, crumbling rock and glowing crystal.
3. **The Warden.** A machine guards the bottom of the Hollow. Break its three shields together to finish the game and see your run's stats.

## Run

1. Install the standard build of [Godot 4.8 RC 2](https://godotengine.org/download/archive/4.8-rc2/), the version used by CI. To export locally, install the matching export templates from the same page.
2. Open `project.godot` in the editor and press **F5**, or run from a terminal:

   ```sh
   godot --path .
   ```

Or download a build for Windows, Linux, macOS or the web from the [Releases](https://github.com/aranlucas/twin-bore/releases) page. The macOS build is not notarized, so the first launch is blocked: open **System Settings → Privacy & Security** and click **Open Anyway**, or run `xattr -dr com.apple.quarantine "Twin Bore.app"`.

## Releasing

Releases are cut by [release-please](https://github.com/googleapis/release-please) from [Conventional Commits](https://www.conventionalcommits.org/) on `main` (`feat:` bumps the minor version, `fix:` the patch). It keeps a release PR open; merging it tags the version, and CI exports every platform from `export_presets.cfg` and attaches the builds to that GitHub Release. Every PR also runs the exports and uploads them as workflow artifacts.

Under **Settings → Actions → General → Workflow permissions**, enable **Allow GitHub Actions to create and approve pull requests** so Release Please can open the release PR. The CI workflow grants write access to the Release Please job and the job that attaches builds to a release.

## Controls

|            | Player 1 | Player 2 |
|------------|----------|----------|
| Move / dig | `A` `D`, `S` to drill down | `←` `→`, `↓` to drill down |
| Thrust up  | `W` | `↑` |
| Blast charge / shop / ride a lift | `F` or `Space` | `/`, `Enter` or numpad `0` |
| Assist: pass cargo / ping (hold: recall) | `G` | `.` or numpad `1` |
| Sync Burst | both players hold their assist key | |

To drill sideways, drive into a wall. To drill down, hold down while standing still. `-` and `=` zoom both cameras out and in. Esc (or `P`) pauses and shows the controls; from there you can resume, restart on a new map, or save and quit.

Each player's on-screen control hints resize and wrap to fit their half of the window.

## Playing together

- **Link:** when the rigs are within 6 tiles of each other, a tether connects them. While linked, every tile you drill earns **Sync XP**, and double if your partner finished a tile in the last second and a half (a **tandem** dig). Hand-offs, rescues, finished orders, opened vaults, relics and the Warden's shields earn more. Each Sync level unlocks a team perk, and every perk except Recall works only while you're linked:

  | Sync | Perk | Effect |
  |------|------|--------|
  | 1 | Fuel Link | Fuel flows from the fuller tank to the emptier one |
  | 2 | Sync Burst | Unlocks the Sync charge and its burst (below) |
  | 3 | Tandem Drills | +35% drill speed |
  | 4 | Slipstream | Thrusting costs 40% less fuel |
  | 5 | Recall | Hold the assist key to warp to your partner (15 fuel, 20 s cooldown) |
  | 6 | Twin Payday | +20% on ore sales |
  | 7 | Long Tether | The link reaches 9 tiles instead of 6 |
  | 8 | Guardian Link | A linked rig about to lose its last hull is saved at 30%, and its partner pays 15% of theirs (90 s cooldown) |

- **Sync Burst:** the Burst bar in the team panel fills as you drill while linked, fastest with tandem digs, and drains while you're apart. When it's full, both players hold their assist keys together for 8 seconds of overdrive: double drill speed, no fuel use and half damage. It's built for the Warden's stun window and the magma chase.
- **Downed, not dead:** a rig that runs out of fuel or hull goes down for 20 seconds. If the partner drives up next to it, they revive it after a second and donate some fuel. The cargo is saved. If nobody comes, or the downed player calls the tow with their action key, the rig is towed onto the depot pad and loses its cargo. The tow costs a tenth of the team bank, and never less than $120.
- **Assist key:** a tap next to your partner hands over your cargo, including the Core. Anywhere else, a tap sends a ping ("Ore here!", "Help!", "On a switch!") that shows on your partner's screen with an edge arrow. An edge arrow always points to your partner, too.
- **Twin vaults:** sealed chambers full of ore lie at roughly 200 m, 500 m, 800 m and the very bottom of the Crust, with one more in the Hollow. Each has two glowing switches, one on either side, and opens only while both rigs stand on them at the same time. An opened vault gives you three things (the bottom vault of the Crust holds the Core in place of a relic):
  - its **treasure** ore;
  - a **relic**, a permanent boon for the whole team:

    | Relic | Boon |
    |-------|------|
    | Prospector's Lens | Ore glints through the dark |
    | Lucky Vein | One ore in four comes up double |
    | Gyro Dampers | Hard landings no longer hurt |
    | Overdrive Coil | +30% drill power |

  - a **lift station**. Stand on its pad and press your action key to ride up to the depot; the depot menu lists every station to ride back down. The Core can't ride the lift or be recalled.
- **The Ancient Core** sits in the bottom vault. It's too heavy to lift well alone, so a rig carrying it only gets full thrust while linked. Lifting it starts the **magma** rising from below. It speeds up as it climbs, burns any rig it reaches, and stops just under the surface. If the carrier gets towed, the Core sinks back into its vault and the magma drains away, so you can try again.
- **The Gate** stands at the right-hand end of the Crust's surface. It's dead until the Core is home. Then both rigs stand on its pads for a moment to descend. There is no way back, so sell up first.
- **The Warden** sleeps in a hall at the bottom of the Hollow, behind a gate that opens like a vault. Two of the four floor switches light up; while both rigs stand on them the shield drops and the Warden falls stunned for 9 seconds. Drive into it to grind it down with your drills, and set blast charges next to it for big hits. Shielded, it fires beams down the columns you're standing in (move out of the red line) and, from the second shield on, slams out shockwaves along the floor (thrust over them). If nobody is left standing in the hall it powers down and repairs the shield it was on.
- **Anchor bonus:** splitting up pays, too. Ore you haul up by hand sells for +10% for every 100 m your partner is holding at when you sell, up to double at 1,000 m. Ore that rides a lift up sells at the normal price. Depth counts from the surface of the level you're in, and a downed partner is no anchor. The rig that stays below gives up the link's perks, Sync XP and Burst charge for the trip and has nobody close enough to revive it. Once you're apart, the team panel shows the bonus where it normally says `unlinked`.
- **Friendly rivalry:** the team panel tracks how much each player has earned and marks the leader with `*`.

## Saving

The run saves itself every 30 seconds, and again when you press Esc, close the window or switch away from it, so you can stop a long run and pick it up another day. Next time you launch, the game asks whether to continue: press either action key to carry on, or `N` to start a new run (which deletes the save). There is one save, shared by both players, and beating the Warden clears it.

Continuing puts both rigs back exactly where they were, with their fuel, hull, cargo and upgrades, and the tunnels as you dug them. Anything in the middle of happening falls back to a safe state: a Core being hauled sinks back into its vault and the magma drains away, a rig halfway through a tile starts that tile again, a falling boulder is back on its perch, and the Warden is asleep on the shield you'd reached.

## Progression

- **Depth unlocks the shop:** Mk2 parts are always for sale. Mk3 unlocks at 200 m, Mk4 at 600 m, Mk5 at 1,000 m and Mk6 at 1,560 m, which is 120 m into the Hollow (the team's deepest point counts, and the Hollow's depth carries on from the Crust's). Upgrades cover the drill, fuel tank, cargo bay, hull, thrusters and lamp.
- **Every upgrade changes the rig:** each part wears the colour of its level (steel, bronze, gold, cyan, violet, white) and changes shape as it levels up. The drill grows longer with finer flutes, then gains cutter teeth and a glowing tip. The fuel tank gets taller, then gains a second strap, a sight glass and a reserve canister. The hopper behind the cab gets taller and shows the ore you're carrying. Hull plating adds a riveted belt, an armoured cab, a side panel, a track skirt and a glowing trim. The thruster nozzles flare wider and their flames burn from orange to yellow to blue. The lamp gains a roof spotlight and then a light bar, and its beam gets longer and whiter.
- **Each layer adds a new hazard:**
  - **Boulders** can't be drilled. Use blast charges, but they also hurt your partner if they're close. Dig out the tile under a boulder and it wobbles, then **falls**: it crushes a rig below it, or lands and blocks the tunnel.
  - **Magma** burns your hull when you drill into it.
  - **Gas pockets** (from about 400 m) chain-explode when drilled or blasted.
  - **Basalt heat** (below about 940 m) drains your hull unless you've fitted a **heat shield**, which goes on sale at 800 m. Staying linked halves the heat damage.
  - **Ice** (the Hollow) gives your treads almost no grip.
  - **Crumbling rock** (the Hollow) breaks up half a second after a rig stands on it, and the collapse spreads to every crumbling tile it touches.
- **Light:** the deeper you go the darker it gets, and the Hollow has no daylight at all. Your lamp, your partner's lamp, magma, switches, lift pads and lumen crystals all light the rock around them.
- **Depth map:** the strip down the left of each screen shows the whole level: both rigs, vaults, the heat line and the magma.
- **Depot orders:** there is always one order posted, such as "6 Rustite for +$246". Either player's sales count toward it. Filling it pays a bonus and posts a new, deeper order.
- **Milestones:** banking $50,000 is a milestone. Bringing the Core home opens the Gate. Breaking the Warden is the win.

## Code

| File | What it does |
|------|--------------|
| `scripts/game.gd` | Split screen setup, input, team bank, Sync levels, charge and burst, shop, orders, vaults, relics, lifts, falling boulders, rising magma, the Gate and level change, explosions, end-of-run stats |
| `scripts/world.gd` | Level definitions and terrain generation for the Crust and the Hollow, vaults and the Warden's hall, tile data, the procedurally painted tileset with shaded edges, backdrops |
| `scripts/rig.gd` | Player rig: grid collision, drilling, fuel, hull and heat, ice and crumbling rock, downed and rescue, assist key, depot menu |
| `scripts/warden.gd` | The final boss: shield switches, beams, shockwaves, stun and phases |
| `scripts/overlay.gd` | Link tether, pings, switch beacons, lift pads, falling boulders, magma and coloured glow (drawn in the world, so both screens see them) |
| `scripts/hud.gd` | Per-player gauges, lamp-lit darkness shader, team panel, depth map, partner and ping locators, shop UI, Warden health bar, title cards, end screen |
| `scripts/save_game.gd` | Saving and continuing a run: the snapshot (with anything mid-flight settled), the save file, and putting a run back |
| `scripts/gate.gd`, `scripts/fx.gd`, `scripts/depot.gd` | The Gate, particles (debris, chunks, sparks, glints), tile-break flashes and shock rings, depot building |
| `scripts/sfx.gd` | Synthesized sound effects and per-player panned audio buses |
| `scripts/pause_menu.gd` | Pause menu (Resume / Restart / Save and quit) and controls reference |
| `scripts/tri_batch.gd` | Batches untextured shapes into one triangle list per `_draw()`, so each layer costs one draw call instead of one per circle, arc or polygon |
| `scripts/screenshot.gd` | Screenshot mode: stages a named scene and saves the window as a PNG (see Tests) |

All art is drawn in code and every sound is synthesized at startup, so the project has no image or audio assets apart from the icon. Player 1's sounds pan left and Player 2's pan right.

Coding agents get Godot and game-design reference skills from `.claude/skills/` (third-party, pinned by `skills-lock.json`; see the README there).

## Tests

```sh
godot --headless --path . --script res://tests/smoke_test.gd
```

The test runs 138 checks in about a minute, driving both players through the real input actions. It covers drilling and cargo, Sync XP, perks, tandem digs and the Sync Burst, hand-offs, pings, recall, the downed state with rescue, tow, the tow fee and Guardian Link, the anchor bonus, gas chains, heat and the heat shield, orders, the depth-gated shop, vaults, lift stations, relics, falling boulders, the magma chase, the Gate and the Hollow, ice and crumbling rock, drilling feedback (sound and shake), the pause menu, saving and continuing a run, and the whole Warden fight through to the end screen. It saves to its own file, so it never touches your save.

To look at a scene without playing to it, run windowed with a staged screenshot:

```sh
godot --path . --fixed-fps 60 -- --shot=/tmp/out.png --scene=boss
```

`--fixed-fps 60` advances the game by exactly one sixtieth of a second per frame, so the staging doesn't depend on how fast the window renders. Scenes are `dig`, `pause`, `sync`, `surface`, `magma`, `gate`, `arrival`, `hollow`, `boss`, `stun` and `end`. `upgrades`, `upgrades-fly` and `upgrades-shaft` show both rigs close up (in the open, thrusting, or boxed into one tile) with every part at the levels given by `--tiers=A,B` (0 to 5, one per rig). To replay a particular world, pass `-- --seed=N` to the game or to the test.

## Performance

The frame-time benchmark needs a window, since a headless run doesn't render:

```sh
godot --path . --script res://tests/bench.gd -- --frames=600
```

It stages six scenes (`surface`, `deep_dig`, `particles`, `magma`, `hollow`, `warden`) and prints the mean and 95th-percentile frame time, the time spent in physics, in `_process` and `_draw`, and in render submission, plus draw calls per frame. Add `--only=NAME` to run one scene, or `--hide=hud,dark,overlay,rigs,backdrop,tiles,fx` to see what a layer costs.

Both viewports share one World2D, so everything in the world is drawn twice a frame. The drawing code keeps the draw-call count low:

- Shapes go through `TriBatch` instead of `draw_circle`, `draw_arc` or `draw_polygon`, each of which is a draw call of its own.
- Plain `draw_rect` and same-texture `draw_texture_rect` calls already batch, so particles and spores use those.
- Nodes only call `queue_redraw()` when something they draw has changed.

Physics runs at 60 Hz, and physics interpolation draws the rigs, the Warden, falling boulders and the magma between ticks, so motion stays smooth on high-refresh screens. Two rules come with it:

- Anything drawn from outside a moving node (cameras, the tether, lights, locators) reads `visual_position()`, not `position`, which runs up to a tick ahead of the screen.
- A jump (a lift, recall, tow, respawn or level change) goes through `teleport()`, so the node doesn't slide across the gap for a frame.

## Lint

```sh
tools/lint.sh        # check
tools/lint.sh --fix  # reformat with gdformat first
```

Needs gdtoolkit 4.5 (`pip install "gdtoolkit==4.5.*"`). The script runs `gdformat --check` and `gdlint`, then parses every script with Godot's warnings turned into errors. project.godot turns on the strict typing warnings (untyped declarations, unsafe property and method access, unsafe casts and call arguments, missing `await`). Two stay off: `inferred_declaration`, because `:=` is the house style, and `return_value_discarded`, because it would force throwaway variables.
