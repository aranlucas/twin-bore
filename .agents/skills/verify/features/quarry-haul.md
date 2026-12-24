# Quarry haul

The solo quarry is the opening scene. The player digs for ore, lifts out of the shaft and drives the load to the weigh station.

## Sub-features

- Scanner guidance to a nearby deposit
- Digging down, and the pause at the gold vein
- Tunnelling sideways
- Protected ground around the service pads
- Recovery when the fuel runs out

## How to get to it (user POV)

Start the game. Press `R` to scan, hold `F` to dig, hold `W` and `F` to tunnel, and hold `Space` to lift. `T` recovers the rig and loses the cargo.

## Driving it with tests/drive.gd

Preconditions: the baseline in [README.md](README.md).

1. Scan from the start. The guidance names gold and a turn to the right.

   ```sh
   play scan quarry.tscn R:1 '=[scan>0,_guidance()]'
   ```

2. Dig to the vein, turn right and tunnel. The cargo goes from three copper (`1`) to three copper and three gold (`3`). The rig stays at -4.5 and moves about 7 m along x.

   ```sh
   play tunnel quarry.tscn F:270 '=cargo' D:38 W+F:180 '=[rig.position,cargo]'
   ```

3. Hold the drill too long. The drill pauses by itself at the vein, so the second press is needed. The hold must stop at 7.

   ```sh
   play hold quarry.tscn F:300 "$STATE" F:600 "$STATE"
   ```

4. Dig on protected ground beside the depot. No ground may be removed: `0`.

   ```sh
   play protected quarry.tscn T:1 F:120 '=ground.air.size()'
   ```

5. Burn all the fuel. It ends with `Recovered at surface  /  cargo lost` and no cargo.

   ```sh
   play dry quarry.tscn F:270 "$STATE" Space:2700 "$STATE"
   ```

6. Look at the shaft. The picture shows the rig from above, `004.5 m` and `CARGO 3 / 7`.

   ```sh
   look dig quarry.tscn F:270 shot="$EVIDENCE/dig.png"
   ```

## Gotchas

- Release `F` before turning. The rig does not steer while it digs down.
- `T` moves the rig to the depot at once. It is a quick way to the pads, but it empties the hold.
