---
id: INC-2026-12-15-01
date: 2026-12-15
milestone: "0.3.0 → 0.7.3"
status: fixed-verified-live
certainty: confirmed
agent: not attributable from Git (see agents/README)
origin: "8f9ad0e (validateContainerAccess, 0.3.0); centralized storage in fec76ec (0.7.1). Exact introducing commit not established."
files: [src/server/GameManager.server.luau]
tags: [incident]
---
# Base storage usable from anywhere, including during expeditions

**Description.** Storage, production, trade and construction remotes checked phase and liveness but not where the player was. A player on an expedition, or anywhere on the map, could withdraw from and deposit into base storage through the Dossier.

**Root cause.** Server validation was written per remote and never included team, expedition state or property bounds.

**Consequences.** Expeditions lost their carrying cost, and inventory conservation depended on honest clients.

**Why it was missed.** Tests covered pure logic modules; GameManager remotes have no automated tests, and the Dossier made the remote path easy to use.

**Correction (0.7.3.1).** New `validateAtHomeBase(player)` (shelter phase, alive, Team Home, not on an expedition, horizontally inside `Config.Shelter.PropertyBounds`, every floor) gates container access, production, trade and every construction or maintenance action. Automatic transfers on return and Day 0 are unchanged.

**Verification.** Lune test of `ShelterLogic.IsPositionInsideProperty` (basement, upper floor, gate edge, outside). The remote gating itself is server code and needs a Studio check (STATUS acceptance list).

**Live Studio (2026-12-15, build 5f8fff6).** From the street (off property): Deposit, Withdraw, StartProject, ExecuteTrade and CollectWater refused with "You must be on the shelter property to do that." During an expedition: Withdraw and StartProject refused ("You are away on an expedition..."). Allowed: Withdraw on the upper floor (bedroom) and in the basement; Deposit and Withdraw on the front lawn. See [[audit-log/2026-12-15-0.7.3.1-live-studio]].

**Prevention rule.** Every remote that reads or writes base storage calls validateAtHomeBase.

**Related.** [[lessons/L-003-validate-every-entry-point]], [[INC-2026-12-15-02-expedition-remote-travel]]
