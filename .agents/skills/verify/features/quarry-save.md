# Quarry save

The quarry saves every 15 seconds, after each sale or purchase, and on exit. It resumes by itself at the next launch.

## Sub-features

- Resume with the same position, cargo, cash and dug ground
- Keep a damaged save and turn saving off

## How to get to it (user POV)

Quit and start the game again. There is no menu. The notice says `Quarry restored`.

## Driving it with tests/drive.gd

Preconditions: the baseline in [README.md](README.md).

1. Dig, quit, and start again as the same player. The second process prints the same depth, cargo and number of dug cells, with the notice `Quarry restored`.

   ```sh
   SAVED='=[snappedf(rig.position.y,0.1),cargo,cash,ground.air.size(),notice]'
   play save quarry.tscn F:270 "$SAVED"
   play save quarry.tscn "$SAVED"
   SAVE=$(find "$SCRATCH/save" -name quarry.dat); ls -l "$SAVE"
   ```

2. Damage the file and start again. The game starts fresh with 0 cells dug and says `Could not load quarry. Saving disabled.` `kept` proves that it did not touch the file, even after more digging.

   ```sh
   head -c 40 "$SAVE" > "$EVIDENCE/damaged.dat"; cp "$EVIDENCE/damaged.dat" "$SAVE"
   play save quarry.tscn "$SAVED" F:270 "$SAVED"
   cmp "$SAVE" "$EVIDENCE/damaged.dat" && echo kept
   ```

## Gotchas

- The co-op campaign has its own file, `savegame.dat`. See [co-op.md](co-op.md).
- On macOS the save is under `Library/Application Support` in the scratch folder. Use `find`; do not write out the path.
