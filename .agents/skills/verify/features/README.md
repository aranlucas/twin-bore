# Feature map

| File | Covers |
| --- | --- |
| [quarry-haul.md](quarry-haul.md) | Solo quarry: scan, dig, tunnel, lift, sell, run out of fuel |
| [quarry-services.md](quarry-services.md) | Solo quarry: workshop, weigh station and fuel depot offers |
| [quarry-save.md](quarry-save.md) | Solo quarry: save, resume and a damaged save |
| [co-op.md](co-op.md) | Two-player campaign: rigs, seams, depot, pause, save and continue |

## Baseline preconditions

- `Launch` and `Doctor` in [SKILL.md](../SKILL.md) have passed in this shell, so `play`, `look`, `$STATE`, `$SCRATCH` and `$EVIDENCE` exist.
- Each command uses its own player name, so it starts with no save. Run a file twice only after a fresh `Launch`.

## Proof rules

- Read the state before and after the action. The last value alone does not prove that the action caused it.
- Numbers given here are exact unless the text says otherwise. The quarry layout is fixed. Co-op worlds are random, so compare positions, not ore.
- For saves, check the file and a second process.
- Screenshots count only after you have opened them.
