# Co-op campaign

Two players share one keyboard and a split screen. They dig in three parallel seams, share one bank and save one run.

## Sub-features

- Both rigs dig at the same time
- Change seam
- Buy at the depot from the shared bank
- Pause, save and quit
- Continue the saved run or start a new one

## How to get to it (user POV)

Press `F2` in the quarry. Player 1 uses `W A S D`, `Q`/`E` for the seam and `F` to act. Player 2 uses the arrow keys, `K`/`L` and `/`. `Esc` pauses.

## Driving it with tests/drive.gd

Preconditions: the baseline in [README.md](README.md). Load `main.tscn` directly.

1. Drill with both rigs, then pause and hold drill again. Both `y` values grow from `-28.75` to over 100. After the pause they must not change.

   ```sh
   RIGS='=[rigs[0].position,rigs[1].position,rigs[0].world.seam,rigs[1].world.seam,bank]'
   play coop main.tscn "$RIGS" S+Down:120 Escape:1 "$RIGS" S+Down:120 "$RIGS" '=get_tree().paused'
   ```

2. Move both rigs to the middle seam. The two seam numbers go from `0` to `1`.

   ```sh
   play seam main.tscn "$RIGS" E+L:2 Tab:60 "$RIGS"
   ```

3. Drive player 1 to the depot, open the menu and pick the drill, which costs more than the bank holds. It says `Need $250 in the team bank.` and the bank stays at 150. Then buy a blast charge: charges go from 2 to 3 and the bank to 0.

   ```sh
   DEPOT='=[rigs[0].at_depot,rigs[0].levels["drill"],rigs[0].charges,bank,rigs[0].msg]'
   play depot main.tscn A:30 F:2 S:1 S:1 F:2 "$DEPOT" W:1 W:1 W:1 F:2 "$DEPOT"
   ```

4. Dig, then choose `Save and quit` in the pause menu. Start again. The game offers the run with its depth and bank. `F` continues it, and both rigs return to their tunnels.

   ```sh
   play resume main.tscn S+Down:120 Escape:1 Down:1 Down:1 Enter:2
   find "$SCRATCH/resume" -name savegame.dat
   play resume main.tscn '=[awaiting_choice,continue_summary]' "$RIGS" F:2 '=awaiting_choice' "$RIGS"
   ```

5. Start again and press `N`. The seed changes and both rigs are back above the ground.

   ```sh
   play resume main.tscn F:2 '=seed_val' "$RIGS"
   play resume main.tscn N:2 '=[awaiting_choice,seed_val]' "$RIGS"
   ```

6. Look at it. The picture shows two separate views, one rig in each shaft, and both players' gauges.

   ```sh
   look split main.tscn S+Down:120 shot="$EVIDENCE/coop.png"
   ```

## Gotchas

- `Save and quit` ends the process, so the steps after it do not run.
- A rig that is halfway through a tile resumes at the start of that tile. A slightly smaller `y` after a resume is correct.
