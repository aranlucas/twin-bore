<img src="assets/icon.svg" width="64" height="64" alt="">

# Twin Bore

A two-player, same-keyboard co-op mining game made in Godot 4.7.

Drill down through a procedurally generated crust. Haul ore back up to the **DEPOT** pad, sell it into the shared team bank, then spend that money on rig upgrades. Fuel and hull are what keep you alive, and your partner is your safety net. Open the twin vaults on the way down, then bring the **Ancient Core** up from the bottom to win.

## Run

1. Install [Godot 4.7](https://godotengine.org/download) (standard build, not .NET).
2. Open `project.godot` in the editor and press **F5**, or run from a terminal:

   ```sh
   godot --path .
   ```

## Controls

|            | Player 1 | Player 2 |
|------------|----------|----------|
| Move / dig | `A` `D`, `S` to drill down | `←` `→`, `↓` to drill down |
| Thrust up  | `W` | `↑` |
| Blast charge / shop | `F` or `Space` | `/`, `Enter` or numpad `0` |
| Assist: pass cargo / ping (hold: recall) | `G` | `.` or numpad `1` |

To drill sideways, drive into a wall. To drill down, hold down while standing still. `-` and `=` zoom both cameras out and in. Esc quits.

## Playing together

- **Link:** when the rigs are within 6 tiles of each other, a tether connects them. While linked, every tile you drill earns **Sync XP**. Hand-offs, rescues, finished orders and opened vaults earn more. Each Sync level unlocks a team perk, and every perk except Recall works only while you're linked:

  | Sync | Perk | Effect |
  |------|------|--------|
  | 1 | Fuel Link | Fuel flows from the fuller tank to the emptier one |
  | 2 | Tandem Drills | +35% drill speed |
  | 3 | Slipstream | Thrusting costs 40% less fuel |
  | 4 | Recall | Hold the assist key to warp to your partner (15 fuel, 20 s cooldown) |
  | 5 | Twin Payday | +20% on ore sales |

- **Downed, not dead:** a rig that runs out of fuel or hull goes down for 20 seconds. If the partner drives up next to it, they revive it after a second and donate some fuel. The cargo is saved. If nobody comes, or the downed player calls the tow with their action key, the rig is towed onto the depot pad for a fee and loses its cargo.
- **Assist key:** next to your partner it hands over your cargo, including the Core. Anywhere else, a tap sends a ping ("Ore here!", "Help!", "On a switch!") that shows on your partner's screen with an edge arrow. An edge arrow always points to your partner, too.
- **Twin vaults:** sealed chambers full of ore lie at roughly 200 m, 500 m, 800 m and the very bottom. Each has two glowing switches, one on either side, and opens only while both rigs stand on them at the same time.
- **The Ancient Core** sits in the bottom vault. It's too heavy to lift well alone, so a rig carrying it only gets full thrust while linked. Pass it back and forth on the way up. If the carrier gets towed, the Core sinks back into its vault.
- **Friendly rivalry:** the team panel tracks how much each player has earned and marks the leader with `*`.

## Progression

- **Depth unlocks the shop:** Mk2 parts are always for sale. Mk3 unlocks at 200 m, Mk4 at 600 m and Mk5 at 1,000 m (the team's deepest point counts). Upgrades cover the drill, fuel tank, cargo bay, hull, thrusters and lamp; a better lamp pushes back the darkness.
- **Each layer adds a new hazard:**
  - **Boulders** can't be drilled. Use blast charges, but they also hurt your partner if they're close.
  - **Magma** burns your hull when you drill into it.
  - **Gas pockets** (from about 400 m) chain-explode when drilled or blasted.
  - **Basalt heat** (below about 940 m) drains your hull unless you've fitted a **heat shield**, which goes on sale at 800 m. Staying linked halves the heat damage.
- **Depot orders:** there is always one order posted, such as "6 Rustite for +$246". Either player's sales count toward it. Filling it pays a bonus and posts a new, deeper order.
- **Milestones:** banking $50,000 is a milestone. Recovering the Core is the win.

## Code

| File | What it does |
|------|--------------|
| `scripts/game.gd` | Split screen setup, input, team bank, Sync levels and perks, shop, orders, vaults, explosions |
| `scripts/world.gd` | Terrain generation, gas, vaults, tile data, procedurally painted tileset |
| `scripts/rig.gd` | Player rig: grid collision, drilling, fuel, hull and heat, downed and rescue, assist key, depot menu |
| `scripts/overlay.gd` | Link tether, pings and vault switch beacons (drawn in the world, so both screens see them) |
| `scripts/hud.gd` | Per-player gauges, depth darkness, team panel, partner and ping locators, shop UI |
| `scripts/fx.gd`, `scripts/depot.gd` | Particles, floating text, depot building |

All art is drawn in code, so the project has no image assets apart from the icon.

## Tests

```sh
godot --headless --path . --script res://tests/smoke_test.gd
```

The test runs 42 checks, driving both players through the real input actions. It covers drilling and cargo, Sync XP and perks, hand-offs, pings, recall, the downed state with both rescue and tow, gas chains, heat and the heat shield, orders, the depth-gated shop, the twin vaults and delivering the Core.
