---
id: INC-2026-12-15-08
date: 2026-12-15
milestone: "0.7.1"
status: fixed-verified
certainty: confirmed
agent: not attributable from Git (see agents/README)
origin: "fec76ec (base storage centralized; old container lists left in ExpeditionLogic and TradeLogic)"
files: [src/shared/ExpeditionLogic.luau, src/shared/TradeLogic.luau]
tags: [incident]
---
# Expedition storage and barter looked for containers that no longer exist

**Description.** Hard-coded preference lists (food_cabinet, pantry_shelves, general_crate and others) survived the move to a single base_storage.

**Root cause.** Centralization changed Config but not the two modules with private copies of the list.

**Consequences.** Mostly dead code; it would break silently if containers came back.

**Why it was missed.** The lists fell back to base_storage, so nothing failed.

**Correction (0.7.3.1).** Both modules use `shelterContainerCandidates`: every configured container, base_storage first. Item ids, reservations, capacity and upgrades are unchanged.

**Verification.** Lune static guard: no obsolete ids in either module; existing transfer tests pass.

**Prevention rule.** Container lists come from Config, never from local copies.

**Related.** [[lessons/L-001-one-source-of-truth]]
