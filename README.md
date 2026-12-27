<img src="assets/icon.svg" width="64" height="64" alt="">

# Twin Bore

A 3D mining game made in Godot 4.8. It opens in a solo quarry; press **F2** for the two-player, same-keyboard co-op campaign.

![A twin-drill rig cuts through a seam of rock and turquoise crystals.](docs/cover.jpg)

## Run

Download a build from [Releases](https://github.com/aranlucas/twin-bore/releases). The macOS build is not notarized, so open **System Settings → Privacy & Security** and click **Open Anyway**, or run `xattr -dr com.apple.quarantine "Twin Bore.app"`.

Or install the standard build of [Godot 4.8 stable](https://godotengine.org/download/archive/4.8-stable/) and run `godot --path .`.

## Quarry controls

**W/S** drive, **A/D** steer, **Shift** fast, **Ctrl** brake, **R** scan, **F** dig, **Space** lift, **E** use a service pad, **Q** cut a crystal, **T** recover the rig (loses its cargo). Drag with the right mouse button to orbit.

## Co-op controls

|                                          | Player 1                             | Player 2                          |
| ---------------------------------------- | ------------------------------------ | --------------------------------- |
| Move / dig                               | `A` `D`, `S` to drill down           | `←` `→`, `↓` to drill down        |
| Bore nearer / farther                    | `Q` / `E`                            | `K` / `L` or numpad `4` / `6`     |
| Thrust up                                | `W`                                  | `↑`                               |
| Blast charge / shop / ride a lift        | `F` or `Space`                       | `/`, `Enter` or numpad `0`        |
| Assist: pass cargo / ping (hold: recall) | `G`                                  | `.` or numpad `1`                 |
| Sync Burst                               | both players hold their assist key   |                                   |

`-` and `=` zoom. Esc or `P` pauses. The campaign has one save, and starting a new run deletes it.

## Develop

```sh
godot --headless --path . --import
godot --headless --path . --fixed-fps 66 --script res://tests/run.gd   # append -- smoke, -- quarry or -- quarry_discovery for one suite
tools/lint.sh        # needs gdtoolkit 4.5; --fix reformats
```

Rebuild the models with Blender 5.2 using `tools/build_mine.py` or `tools/build_quarry.py` (`blender --background --factory-startup --python <script>`), then reimport.

To release, merge the release-please PR. The repository must allow GitHub Actions to create and approve pull requests.

## Credits

[Brown Mud 03](https://polyhaven.com/a/brown_mud_03) and [Kloofendal 48d Partly Cloudy Pure Sky](https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky) from Poly Haven (CC0).
