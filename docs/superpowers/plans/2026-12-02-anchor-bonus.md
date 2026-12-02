# Anchor Bonus Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Ore sells for more while the seller's partner holds deep, and a tow costs more as the bank grows.

**Architecture:** One pure query on `Game`, `anchor_bonus(seller)`, read by `sell_cargo` and by the HUD. The tow fee is one expression in `Rig.tow`. No new saved state.

**Tech Stack:** Godot 4.7.2, GDScript with strict warnings, gdformat/gdlint 4.5 (`tools/lint.sh`), headless smoke test.

**Spec:** `docs/superpowers/specs/2026-12-02-anchor-bonus-design.md`

## Global Constraints

- `ANCHOR_STEP_M := 100`, `ANCHOR_PER_STEP := 0.1`, `ANCHOR_MAX := 1.0`.
- Depth is measured within the current level (ignore `world.row_offset`).
- The bonus applies to the ore total only; order rewards, the Core bonus and Twin Payday are unchanged.
- Tow fee: `mini(bank, maxi(120, bank / 10))`.
- `tools/lint.sh` and `godot --headless --path . --script res://tests/smoke_test.gd` both pass before each commit.
- Commits follow Conventional Commits (release-please reads them).

## Review Focus

- Partner on the Hollow's surface (global depth 1,440 m): the bonus must be 0.
- Partner deep but downed: the bonus must be 0.
- Partner at 396 m (row 99): +30%, not +40% (full steps only).
- Seller with empty cargo at the depot: no message, no hint, no bank change.
- Bank below $120 when towed: the fee is the whole bank, never negative.

---

### Task 1: Anchor bonus on ore sales

**Files:**
- Modify: `scripts/game.gd` (constants near `PAYDAY_BONUS`, new `anchor_bonus`, `sell_cargo`)
- Modify: `scripts/hud.gd` (`_draw_team`)
- Test: `tests/smoke_test.gd` (new section after the depot section)

**Interfaces:**
- Produces: `Game.anchor_bonus(seller: Rig) -> float`, a fraction from 0.0 to 1.0.

- [x] **Step 1: Write the failing checks.** With P1 on the pad, `sync_level = 4` and an order for an ore P1 isn't carrying, sell `[GLIMMER]` (value 260) five times:
  - P2 at row 24 (96 m): bank rises by 260, "no anchor bonus when the partner is shallow".
  - P2 at row 100 (400 m): bank rises by 364 and `p1.earned` by 364, "partner holding at 400 m adds +40%".
  - P2 at row 99 (396 m): `is_equal_approx(game.anchor_bonus(p1), 0.3)`, "anchor bonus counts full 100 m steps".
  - P2 at row 300 (1,200 m): bank rises by 520, "anchor bonus is capped at +100%".
  - P2 at row 100 and `state = DOWNED` (set `down_timer` high, restore after): bank rises by 260, "a downed partner is no anchor".
  - After the test enters the Hollow, with both rigs on its surface: `game.anchor_bonus(p1) == 0.0`, "no anchor bonus on the Hollow's surface".
- [x] **Step 2: Run the smoke test; the new checks fail to parse or fail.**
- [x] **Step 3: Implement `anchor_bonus` and use it in `sell_cargo`.** Messages: seller `Sold %d ore for $%s (Anchor +%d%%!)`; partner `%s sold on your anchor: +%d%%`. One-time title card at the first ore sale after the team has been 100 m deep (see the spec).
- [x] **Step 4: HUD.** In `_draw_team`, while unlinked, the link-status slot shows `anchor +%d%%` for the upper rig and `%s gets +%d%%` for the lower one, in `ffd166`.
- [x] **Step 5: Run the smoke test and `tools/lint.sh`; both pass.**
- [x] **Step 6: Commit** `feat(economy): pay an anchor bonus when the partner holds deep`.

### Task 2: Tow fee scales with the bank

**Files:**
- Modify: `scripts/rig.gd` (`tow`)
- Modify: `README.md` (Playing together, Tests count)
- Test: `tests/smoke_test.gd` (next to the existing tow check)

- [x] **Step 1: Write the failing checks.** Tow P2 with `game.bank = 20000`: bank is 18000, "tow fee is 10% of a large bank". Tow with `game.bank = 500`: bank is 380, "tow fee is at least $120". Tow with `game.bank = 50`: bank is 0, "tow fee never exceeds the bank".
- [x] **Step 2: Run; the first check fails.**
- [x] **Step 3: Change the fee in `Rig.tow`.**
- [x] **Step 4: README.** Describe the anchor bonus and the new fee; update the check count.
- [x] **Step 5: Run the smoke test and `tools/lint.sh`; both pass.**
- [x] **Step 6: Commit** `feat(economy): scale the tow fee with the team bank`.
