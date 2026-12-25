---
name: verify
description: Verify Twin Bore by playing the real quarry or co-op scene with key events, then reading its state, save files and screenshots. Use before shipping a change to gameplay, saves, the HUD or rendering; skip for docs-only or test-only changes.
---

# Verify Twin Bore

The suites in `AGENTS.md` cover known behaviour. This plays the change. `tests/drive.gd` loads a scene, sends real key events, and prints or photographs the result. Run everything from the repository root in one shell (zsh or bash).

## Launch

```sh
EVIDENCE=${VERIFY_EVIDENCE:-$(mktemp -d)}; SCRATCH=$(mktemp -d) && : > "$SCRATCH/.verify-run" || SCRATCH=; PORT=${VERIFY_PORT:-6917}
mkdir -p "$EVIDENCE" "$SCRATCH/import"
HOME="$SCRATCH/import" godot --headless --path . --import > "$EVIDENCE/import.log" 2>&1; echo "import $?"
git status --porcelain > "$EVIDENCE/tree.txt"
run() {
  local out code
  printf '$ %s\n' "$*" >> "$EVIDENCE/$1.log"
  out=$(env -u XDG_DATA_HOME HOME="${SCRATCH:?}/$1" godot --path . --fixed-fps 60 "${MODE[@]}" --script tests/drive.gd -- "${@:2}" 2>&1); code=$?
  printf '%s\n' "$out" | tee -a "$EVIDENCE/$1.log"
  [[ $code == 0 && $out != *"SCRIPT ERROR"* ]]
}
play() { local MODE=(--headless); run "$@"; }
look() { local MODE=(--embedded --remote-debug "tcp://127.0.0.1:$PORT" --wid 1 --editor-pid $$ --audio-driver Dummy); run "$@"; }
STATE='=[snappedf(rig.position.y,0.1),station(),shop,cash,cargo.size(),capacity,notice]'
nc -dlk 127.0.0.1 "$PORT" > /dev/null & NC=$!
for i in {1..50}; do lsof -nP -a -p $NC -iTCP:"$PORT" -sTCP:LISTEN > /dev/null && break; sleep 0.2; done
```

- `play NAME SCENE STEP...` runs headless. `look` takes the same arguments and also draws.
- `NAME` is a throwaway player. Reuse a name to test a relaunch; use a new one for a fresh start. The game saves on exit, so never drive it with your real `HOME`.
- A step is `KEYS:FRAMES` (60 frames is one second), `=expression` on the scene's root node, or `shot=/path.png`.
- Both return non-zero for a bad step (`DRIVE FAILED`) or a `SCRIPT ERROR`. Godot alone exits 0 after a script error. A warning about leaked ObjectDB instances at exit is normal.
- `look` needs macOS. It renders without a window, so it does not take keyboard focus. `nc` stands in for the editor it expects. Not verified: Linux, where `xvfb-run -a godot` without the embed flags should do the same.
- Two runs can go side by side with different `VERIFY_PORT`s. In one checkout, let the first import finish before starting the second.

## Doctor

```sh
godot --version; git rev-parse HEAD; grep -c ERROR "$EVIDENCE/import.log"
[[ "$(lsof -nP -t -iTCP:"$PORT" -sTCP:LISTEN)" == "$NC" ]] && echo "port ours"
play doctor quarry.tscn "$STATE" && find "$SCRATCH/doctor" -name quarry.dat
```

Go on only if you see `4.8.stable`, your commit, `0` errors, `port ours`, the state `[0.0, -1, -1, 20, 0, 7, ""]`, and a `quarry.dat` inside the scratch folder. If the port is not ours, run `kill $NC`, set another `VERIFY_PORT` and launch again.

## Drive

Dig three copper, lift out, drive to the weigh station and sell. Then relaunch as the same player.

```sh
play main quarry.tscn F:270 "$STATE" Space:120 Space+W:50 W:140 E:1 "$STATE" E:1 "$STATE"
play main quarry.tscn "$STATE"
```

Cargo goes 3, 3, 0 and cash 20, 20, 200. The relaunch prints `200` and `Quarry restored`.

Then follow the files in [features](features/README.md) that your change touches, and try to break it there.

## Evidence

`$EVIDENCE` holds one log per player with each command and its output, the import log and the screenshots. Open every PNG. For a save, check the file as well as the screen.

## Clean up

```sh
kill $NC; wait $NC 2>/dev/null
[ -f "${SCRATCH:?}/.verify-run" ] && rm -rf "$SCRATCH"
git status --porcelain | diff "$EVIDENCE/tree.txt" - && echo "tree unchanged"
lsof -nP -iTCP:"$PORT" -sTCP:LISTEN || echo "port free"
ls "$EVIDENCE" && echo "evidence: $EVIDENCE"
```

## Report

Give each command, the state it printed and what the screenshots show. Quote any import or script error. Say what was not covered: real sound, mouse orbit, frame rate, exports, and the `F2` scene switch, which acts on the real window and which this driver cannot follow. Those need a windowed or exported run; ask first.
