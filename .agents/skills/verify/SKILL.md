---
name: verify
description: Verify Twin Bore by playing the real quarry or co-op scene with key events, then reading its state and screenshots. Use before shipping a change to gameplay, saves, the HUD or rendering; skip for docs-only or test-only changes.
---

# Verify Twin Bore

The suites in `AGENTS.md` cover known behaviour. This plays the change: `tests/drive.gd` loads a scene, sends real key events and prints or photographs the result. Run everything from the repository root in one shell.

## Launch

`HOME` points at a scratch folder because the game saves on exit, and the default folder holds the player's real save. Two runs can go side by side with different `HOME`s.

```sh
OUT=$(mktemp -d)
godot --headless --path . --import > $OUT/import.log 2>&1; echo "import $?"
drive() { HOME=$OUT/home godot --headless --path . --fixed-fps 60 --script tests/drive.gd -- "$@"; }
STATE='=[snappedf(rig.position.y,0.1),station(),shop,cash,cargo.size(),capacity,notice]'
drive quarry.tscn "$STATE"
```

Ready when it prints `[0.0, -1, -1, 20, 0, 7, ""]`. Steps are `KEYS:FRAMES` (60 frames is one second), `=expression` on the scene's root node, and `shot=/path.png`. A bad step prints `DRIVE FAILED` and exits 1. Also search the output for `SCRIPT ERROR`: Godot still exits 0 after one.

## Drive

1. Dig, lift out, drive to the weigh station and sell. Cargo goes 3 → 0 and cash 20 → 200.

   ```sh
   drive quarry.tscn F:270 "$STATE" Space:120 Space+W:50 W:140 E:1 "$STATE" E:1 "$STATE"
   ```

2. Relaunch with the same `HOME`. It must print `200` and `Quarry restored`.

   ```sh
   drive quarry.tscn "$STATE"
   ```

3. Co-op: both rigs drill, then Esc pauses.

   ```sh
   drive main.tscn S+Down:120 '=[rigs[0].position, rigs[1].position, bank]' Escape:1 '=get_tree().paused'
   ```

4. Look at it. Headless draws nothing, and a normal window takes keyboard focus from whoever is using the Mac. This macOS form renders with no window; the `nc` listener stands in for the editor it expects. On Linux, use `xvfb-run -a godot` without the embed flags (not tried here).

   ```sh
   nc -lk 127.0.0.1 6917 > /dev/null & NC=$!
   look() { HOME=$OUT/look godot --path . --embedded --remote-debug tcp://127.0.0.1:6917 --wid 1 --editor-pid $$ --audio-driver Dummy --fixed-fps 60 --script tests/drive.gd -- "$@"; }
   look quarry.tscn F:270 shot=$OUT/dig.png
   look main.tscn S+Down:120 shot=$OUT/coop.png
   ```

   Open both PNGs. The first shows the rig in its shaft with `004.5 m` and `CARGO 3 / 7`; the second shows two separate views.

Then try to break your change. Give each case its own `HOME`:

- Hold too long: `F:300 F:600` fills the hold to 7. Drilling pauses by itself at the gold vein, so it needs the second press.
- No money: `T:1 S:40 A:38 W:88 D:38 W:45 E:1` parks at the workshop. `2:1` must refuse and leave cash at 20.
- Protected ground: `T:1 F:120` at the depot must leave `=ground.air.size()` at 0.
- Run dry: `F:270 Space:2700` must end in `Recovered at surface  /  cargo lost`, with no cargo.
- Damaged save: overwrite `quarry.dat` under `$OUT/home` with junk. The game must start fresh, say `Saving disabled` and leave the file as it was.

`F2` swaps scenes on the real window, so this driver cannot follow it. Real audio, frame rate and exports also need a windowed or exported run; ask first.

## Clean up

```sh
kill $NC; git status --short
```

Importing can touch `*.import` and add `*.uid` files. Leave them out of your commit unless the change needs them. The PNGs and logs stay in `$OUT`.

## Report

Give each command, the state it printed and what the screenshots show. If the import or a scene failed, quote the error.
