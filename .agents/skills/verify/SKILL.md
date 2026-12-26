---
name: verify
description: Verify Twin Bore by playing the real quarry or co-op scene with key events, then reading its state, save files and screenshots. Use before shipping a change to gameplay, saves, the HUD or rendering; skip for docs-only or test-only changes.
---

# Verify Twin Bore

The suites in `AGENTS.md` cover known behaviour. This plays the change. `tests/drive.gd` loads a scene, sends real key events, and prints or photographs the result. Run everything from the repository root in one shell (zsh or bash).

## Launch

Use Python 3 and a fresh shell. If Launch stops before `ready`, go to Clean up in the same shell.

```sh
verify_id() {
  [[ -n $SCRATCH && -n $EVIDENCE && $PORT =~ ^[0-9]+$ ]] || return 1
  python3 - "$SCRATCH" "$EVIDENCE" "$PORT" <<'PYTHON'
import pathlib, sys
root, proof = map(pathlib.Path, sys.argv[1:3])
marker = root / ".verify-run"
if root.is_symlink() or marker.is_symlink() or not marker.is_file():
    sys.exit(1)
if not proof.is_dir() or root.resolve() in (proof.resolve(), *proof.resolve().parents):
    sys.exit(1)
print(sys.argv[1:], [(p.stat().st_dev, p.stat().st_ino) for p in (root, marker, proof)])
PYTHON
}
verify_listener() {
  local child socket parent cmd day month date time year
  child=$(ps -ww -p "$NC" -o ppid=,lstart=,command=) && read -r parent day month date time year cmd <<< "$child" &&
  [[ $parent == $$ && $cmd == "nc -dlk 127.0.0.1 $PORT" && $child == "${START:-$child}" ]] &&
  socket=$(lsof -nP -a -p "$NC" -iTCP:"$PORT" -sTCP:LISTEN -Fn) &&
  [[ $socket == "p$NC"$'\n'f*$'\n'"n127.0.0.1:$PORT" ]] && START=$child
}
verify_launch() {
  OWNER= SCRATCH= START= NC= SAVED_NC= PORT=${VERIFY_PORT:-6917}
  EVIDENCE=${VERIFY_EVIDENCE:-$(mktemp -d)} && mkdir -p "$EVIDENCE" &&
  SCRATCH=$(mktemp -d) && mkdir "${SCRATCH:?}/import" && : > "$SCRATCH/.verify-run" &&
  OWNER=$(verify_id) && git status --porcelain > "$EVIDENCE/tree.txt" || return 1
  HOME="$SCRATCH/import" godot --headless --path . --import > "$EVIDENCE/import.log" 2>&1 || return 1
  nc -dlk 127.0.0.1 "$PORT" > /dev/null & NC=$! SAVED_NC=$!
  for i in {1..50}; do
    verify_listener && return 0
    kill -0 "$NC" 2>/dev/null || break
    sleep 0.2
  done
  return 1
}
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
verify_launch && echo ready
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
[[ "$(lsof -nP -t -iTCP:"$PORT" -sTCP:LISTEN)" == "$NC" ]] && verify_listener && echo "port ours"
play doctor quarry.tscn "$STATE" && find "$SCRATCH/doctor" -name quarry.dat
```

Go on only if you see `4.8.stable`, your commit, `0` errors, `port ours`, the state `[0.0, -1, -1, 20, 0, 7, ""]`, and a `quarry.dat` inside the scratch folder. If the port is not ours, run Clean up, set another `VERIFY_PORT` and launch again.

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

If a check fails, keep the shell open. Restore the original variables or tools and retry.

```sh
verify_cleanup() {
  local id shell_pid cwd
  id=$(verify_id) && [[ -n $OWNER && $id == "$OWNER" && $NC == "$SAVED_NC" ]] &&
  shell_pid=$(ps -p $$ -o pid=) && [[ ${shell_pid// /} == $$ ]] &&
  cwd=$(lsof -a -p $$ -d cwd -Fn) && [[ $cwd == "p$$"$'\nfcwd\nn'"$(pwd -P)" ]] || return 1
  if [[ -n $NC ]] && kill -0 "$NC" 2>/dev/null; then
    verify_listener && kill "$NC" || return 1
    wait "$NC" 2>/dev/null || :
  fi
  python3 -c 'import socket, sys; socket.socket().bind(("127.0.0.1", int(sys.argv[1])))' "$PORT" &&
  echo "port free" && id=$(verify_id) && [[ $id == "$OWNER" ]] &&
  rm -rf "${SCRATCH:?}" && [[ ! -e $SCRATCH ]] &&
  git status --porcelain > "$EVIDENCE/after.txt" && diff "$EVIDENCE/tree.txt" "$EVIDENCE/after.txt" &&
  echo "tree unchanged" && ls "$EVIDENCE" && echo "evidence: $EVIDENCE"
}
verify_cleanup
```

## Report

Give each command, the state it printed and what the screenshots show. Quote any import or script error. Say what was not covered: real sound, mouse orbit, frame rate, exports, and the `F2` scene switch, which acts on the real window and which this driver cannot follow. Those need a windowed or exported run; ask first.
