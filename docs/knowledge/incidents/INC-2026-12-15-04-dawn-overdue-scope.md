---
id: INC-2026-12-15-04
date: 2026-12-15
milestone: "0.6.0 → 0.7.3"
status: fixed-verified
certainty: confirmed
agent: not attributable from Git (see agents/README)
origin: "Dawn loop in GameManager; ResolveOverdueHumansAtDawn added in a2a99d1. Exact introducing commit not established."
files: [src/shared/ExpeditionLogic.luau, src/server/GameManager.server.luau]
tags: [incident]
---
# Dawn overdue rule moved and emptied everyone, not only overdue travellers

**Description.** After ResolveOverdueHumansAtDawn, the server teleported, changed health and emptied the backpacks of all players instead of the overdue ones.

**Root cause.** The logic function returned only warnings, so the server had no list of who was returned and looped over everyone.

**Consequences.** Players at home or on time were moved at dawn and lost their backpack contents to storage.

**Why it was missed.** The logic test checked the penalty; no test covered the server loop.

**Correction (0.7.3.1).** ResolveOverdueHumansAtDawn returns the sorted ids it returned. The server applies teleport, humanoid changes and backpack transfer only to those ids (by UserId, also when disconnected).

**Verification.** Lune test: two travellers, only the overdue one is returned; a survivor at home is untouched. The server loop needs a two-client Studio check.

**Live Studio (2026-12-15, build 5f8fff6).** Two clients (Local Server): Player2 stayed at the suburb past night. At the Day 4 dawn only Player2 was returned (-25 HP) and their backpack (toolbox, scrap, planks, nails) went to base storage; Player1, at home, kept the same position. See [[audit-log/2026-12-15-0.7.3.1-live-studio]].

**Prevention rule.** Logic functions return the exact set they changed; the server acts only on that set.

**Related.** [[incidents/INC-2026-12-15-02-expedition-remote-travel]]
