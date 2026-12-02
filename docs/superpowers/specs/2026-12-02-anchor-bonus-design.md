# Anchor bonus: design

## Why

Staying linked is always right. The link gives Sync XP, the Burst charge, every perk but
Recall, halved heat and full Core lift, and nothing pays for splitting up. Failure is cheap
too: a tow costs at most $120 however rich the team is. This change gives splitting up a
payoff and makes a tow hurt, so "stay together or split" becomes a decision the team makes
every trip.

## Goals

- Selling while your partner holds deep pays more, in proportion to how deep they are.
- The cost of splitting stays what the game already charges: no link perks, no Sync XP, a
  draining Burst charge, and no rescuer in range of the lone rig.
- A tow costs more as the bank grows.

## Non-goals

- No new tiles, no new keys, and no state worth saving (the only new variable is whether
  the hint card has been shown this session).
- No change to Twin Payday, orders, the Core bonus or the Warden bounty.

## Anti-goals

- The bonus must never pay while the rigs stand together, in either level.
- Leaving a downed partner below must not pay.

## Approaches considered

1. **Anchor bonus (picked).** A sale bonus read from the partner's depth at the moment of
   sale. Stateless, so it needs no save data, and it reuses hand-offs, lifts, Recall and the
   tow as its supporting cast.
2. **Dive chain.** A multiplier that grows with each sale while one rig stays below and
   breaks when both surface. More dramatic, but it adds saved state and a second rule to
   learn. Left for later if the flat bonus feels too tame.
3. **Solo-mined ore premium.** Ore drilled while unlinked sells for more. Rejected: standing
   one tile outside link range collects it for no risk.

## Design

**Anchor bonus.** When a rig sells ore, look at its partner:

- the partner is not downed, and
- the partner is at least 100 m below the surface of the current level (depth within the
  level, so two rigs on the Hollow's surface count as 0 m).

If both hold, the ore total gains +10% per full 100 m of the partner's depth, capped at
+100% (1,000 m). Constants: `ANCHOR_STEP_M := 100`, `ANCHOR_PER_STEP := 0.1`,
`ANCHOR_MAX := 1.0`.

- It applies to the ore total only, like Twin Payday. Order rewards and the Core bonus are
  unchanged.
- It cannot stack with Twin Payday in practice: Payday needs the link (9 tiles at most) and
  the anchor needs 25 rows.
- `Game.anchor_bonus(seller: Rig) -> float` returns the fraction (0.0 to 1.0) and is the
  single source for the sale and the HUD.

**Feedback.**

- Sale message: `Sold 6 ore for $1,240 (Anchor +40%!)`, and the partner hears
  `P1 sold on your anchor: +40%`.
- Team panel: once the rigs are unlinked, the link-status slot shows the bonus in gold in
  place of `unlinked`. The upper rig reads `anchor +40%` (what its ore would sell for now);
  the lower rig reads `P1 gets +40%` (what it is holding open). Hidden at zero.
- A one-time title card teaches it at the first ore sale after the team has been 100 m
  deep: `ANCHOR BONUS` / `Haul ore up by hand while your partner holds deep: +10% per 100 m
  they're at.` It is skipped on the sale that delivers the Core, which has its own card.

**Tow fee.** The fee becomes the larger of $120 or 10% of the bank, never more than the
bank holds: `mini(bank, maxi(120, bank / 10))`.

## Lifts (builder's call, not in the approved design)

Lift stations are instant, so a runner could ride up from beside the anchor, sell on the
bonus and ride back with nobody ever at risk. That would make splitting the dominant play,
and no value of the three constants fixes it. So ore that rode a lift up sells without the
anchor bonus: `Rig.lift_freight` is set by `Game.ride_lift_up` when the rig carries cargo
and cleared when it sells. The sale message says `(no anchor bonus by lift)` when a bonus
was on offer. Riding the lift back down afterwards is fine.

The numbers themselves (step, rate, cap) are starting guesses that need playtesting.

## Tests (smoke test)

- No bonus when the partner is shallower than 100 m.
- +40% when the partner holds at 400 m; the per-player earnings match.
- Capped at +100% below 1,000 m.
- No bonus when the deep partner is downed.
- No bonus in the Hollow when the partner is on its surface.
- Ore that rode a lift up sells without the bonus; the next hand-hauled load earns it.
- Tow fee is 10% of a large bank and $120 for a small one.

## Left to the builder

Exact wording, colours and the HUD line's position.
