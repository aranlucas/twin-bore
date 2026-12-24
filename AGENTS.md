# Local verification

Use Godot 4.8 stable and gdtoolkit 4.5 on PATH. From the repository root on macOS or Linux, run

```sh
godot --headless --path . --import
godot --headless --path . --fixed-fps 66 --script res://tests/run.gd
tools/lint.sh
```

Allow about 20 seconds on a Mac, including import and lint. The gameplay command runs smoke, quarry and quarry discovery in one process. Update the expected counts in `tests/run.gd` when adding or removing checks. Headless verification skips windowed rendering, performance benchmarks and platform exports.

# Gotchas

- Physics interpolation: anything drawn from outside a moving node reads `visual_position()`, not `position`. Jumps (lift, recall, tow, respawn, level change) go through `teleport()`.
- Draw shapes through `TriBatch`, not `draw_circle`, `draw_arc` or `draw_polygon`; each of those costs a draw call. Call `queue_redraw()` only when something drawn has changed.
- Editing `art/Twin Bore.blend` alone does not change the game. It loads `assets/mine.glb`, exported by `tools/build_mine.py`.
- `:=` is the house style; the strict typing warnings are errors in lint.
- PR and commit titles follow Conventional Commits; release-please reads them.
