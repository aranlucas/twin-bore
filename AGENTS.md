# Local verification

Use Godot 4.8 stable and gdtoolkit 4.5 on PATH. From the repository root on macOS or Linux, run

```sh
godot --headless --path . --import
godot --headless --path . --fixed-fps 66 --script res://tests/run.gd
tools/lint.sh
```

Allow about 20 seconds on a Mac, including import and lint. The gameplay command runs smoke, quarry and quarry discovery in one process. Update the expected counts in `tests/run.gd` when adding or removing checks. Headless verification skips windowed rendering, performance benchmarks and platform exports.
