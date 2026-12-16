---
id: INC-2026-12-15-05
date: 2026-12-15
milestone: "0.2.0 → 0.7.3"
status: fixed-verified-live
certainty: confirmed
agent: not attributable from Git (see agents/README)
origin: "f231356 (DropFromBackpack); the 0.7.2 three-floor house made it visible"
files: [src/shared/InventoryLogic.luau, src/server/GameManager.server.luau]
tags: [incident]
---
# Dropped items placed without finding the floor

**Description.** The drop position did not look for the floor under the player, so items on the upper floor or in the basement could land at the wrong level.

**Root cause.** Drop placement predates the multi-floor house.

**Consequences.** Items could end up under floors or out of reach (item conservation risk).

**Why it was missed.** No placement test; single-floor maps hid it.

**Correction (0.7.3.1).** Pure `InventoryLogic.ComputeDropPosition` tries in front, half-way and at the feet, checks the path and casts down for a floor. The server computes it with raycasts before removing the item; with no floor nothing is removed and the player is told.

**Verification.** Lune test: upper floor, basement, wall in front, no floor. Real raycasts need Studio.

**Live Studio (2026-12-15, build 5f8fff6).** Drops landed on the floor the player stood on: upper floor y 13.1 (floor 12.5), ground y 2.1 (floor 1.5), basement y -9.9 (floor -10.5). With no floor below (y about 195), the drop was refused and the item kept. Not tested: dropping at the upper stairwell edge (the 14-stud downward search would land the item on the stair ramp). See [[audit-log/2026-12-15-0.7.3.1-live-studio]].

**Prevention rule.** Compute a valid world position before changing inventory.

**Related.** —
