# Agent skills

Reference skills for coding agents working on Twin Bore. Twin Bore uses **Godot 4.8 stable**
with matching export templates. The skills come from [gamedev-skills/awesome-gamedev-agent-skills](https://github.com/gamedev-skills/awesome-gamedev-agent-skills)
at commit `93d39af` (Apache-2.0; licence and notice are alongside this file).

| Skill | Use it for |
|-------|------------|
| `godot-gdscript` | GDScript 2.0 for Godot 4.8: typing, annotations, warnings |
| `godot-gdscript-headless-testing` | Headless test runners and CI exit codes |
| `godot-tilemap` | `TileMapLayer` and `TileSet` |
| `game-feel` | Shake, hit-stop, flashes and other feedback |
| `level-design` | Pacing, gating and soft-lock checks |
| `procedural-gen` | Noise, seeds and generated layouts |
| `roguelike` | Run structure, seeds and meta-progression |

Twin Bore draws everything in code and uses its own grid collision, so treat the scene,
node and physics advice in these as background, not as how this project is built.

`skills-lock.json` at the repo root pins the versions. To update, run `npx skills update`,
review the diff, and retain the local version guidance in the GDScript and headless
testing skills. Dated verification notes describe the upstream tests.
