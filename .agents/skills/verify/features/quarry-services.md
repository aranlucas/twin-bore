# Quarry services

Three pads at the far end of the yard sell upgrades, buy ore and refuel the rig. Each opens an offer first, and a second press confirms it.

## Sub-features

- Workshop: cargo rack, turbo auger, crystal shielding
- Weigh station: sell the load
- Fuel depot: refuel and repair
- Refusals when the player cannot pay

## How to get to it (user POV)

Drive onto a pad and press `E` to see the offer. Press `E` again to confirm or `Esc` to leave. At the workshop, `2` buys the turbo auger and `3` the shielding.

## Driving it with tests/drive.gd

Preconditions: the baseline in [README.md](README.md). A new player has $20. In `$STATE`, the second value is the pad (`0` workshop, `1` weigh station, `2` fuel depot) and the third is the open offer (`-1` for none).

1. Bring ore to the weigh station, open the offer and leave. The offer goes from `1` to `-1`, and the cargo stays at 3 and cash at 20.

   ```sh
   play leave quarry.tscn F:270 Space:120 Space+W:50 W:140 E:1 "$STATE" Escape:1 "$STATE"
   ```

2. Park at the workshop and try to buy each item. Cash stays at 20 and capacity at 7. The notices are `Need $300 for a cargo rack`, `Need $800 for the turbo auger` and `Need $1400 for shielding`.

   ```sh
   play workshop quarry.tscn T:1 S:40 A:38 W:88 D:38 W:45 E:1 E:1 "$STATE" E:1 2:1 "$STATE" E:1 3:1 "$STATE"
   ```

3. Refuel. Cash goes from 20 to 0, fuel returns to 100, and the notice is `Refueled and repaired`. A second try is refused with `Need $20 for service`.

   ```sh
   play fuel quarry.tscn T:1 S:40 D:38 W:88 A:38 W:45 '=[cash,fuel]' E:1 E:1 '=[cash,fuel,notice]' E:1 E:1 '=[cash,notice]'
   ```

4. Look at an open offer. The picture shows the weigh station panel with three copper and `Sell load   $180`.

   ```sh
   look offer quarry.tscn F:270 Space:120 Space+W:50 W:140 E:1 shot="$EVIDENCE/offer.png"
   ```

## Gotchas

- Driving is frozen while an offer is open. A `W` step after `E` does nothing.
- The driving steps are timed. If the pad number is `-1`, read `=rig.position` before you blame the shop.
