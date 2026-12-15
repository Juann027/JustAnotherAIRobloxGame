---
id: INC-2026-12-15-05
date: 2026-12-15
milestone: "0.2.0 → 0.7.3"
status: fixed-awaiting-studio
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

**Prevention rule.** Compute a valid world position before changing inventory.

**Related.** —
