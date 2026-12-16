---
id: INC-2026-12-15-10
date: 2026-12-15
milestone: "0.1.0 → 0.7.3"
status: fixed-verified-live
certainty: confirmed
agent: not attributable from Git (see agents/README)
origin: "cycle from d620ec8 (0.1.0); locks from fec76ec (0.7.1)"
files: [src/shared/MatchStateLogic.luau, src/shared/DoorWindowLogic.luau, src/shared/WindowProtection.luau, src/shared/ShelterLogic.luau, src/server/WorldBuilder.luau]
tags: [incident]
---
# Windows: free Cover state, cyclic E, locks without effect, two protection rules

**Description.** E cycled Open → Closed → Covered. Covered was free and gave the same night protection as a paid barricade. Locked windows could still be opened. Room exposure required an intact barricade while the HUD counted any usable one.

**Root cause.** Window state lived in two modules with two protection evaluations, and the 0.1.0 placeholder Covered state was never retired when barricades arrived in 0.5.0.

**Consequences.** Barricade costs were bypassed; locks were cosmetic; the HUD and night safety could disagree.

**Why it was missed.** Tests checked each module alone; nothing compared them.

**Correction (0.7.3.1).** One record per window (OpenState, LockState, Condition) in MatchState.Windows; `WindowProtection.Evaluate` is the only protection rule (barricade level 1+ and not Unusable). E opens or closes only an unlocked, unbarricaded, unbroken window; F locks or unlocks, and locking closes it. Covered is gone; a barricade comes only from the window_barricade project, and its removal is a separate host action. Geometry, collision and labels follow the evaluation.

**Verification.** Lune tests J1–J4 pass. Visual sync of planks, collision and labels needs Studio.

**Live Studio (2026-12-15, build 5f8fff6).** E closed and opened the living-room window; F on an open window closed and locked it; E on a locked window: "locked - unlock it first"; unlock took 1.29 s. Barricade from the Dossier: Start reserved materials, Contribute 2E built it: 3 visible colliding planks, window Closed, planks 3 to 2, nails 2 to 1, toolbox kept. E on it: "barricaded - remove the barricade first". Host removal: planks hidden and non-colliding, window Closed, no refund. Non-host removal refused. Observation: F "Lock Window" is still offered on a barricaded window (D-002 does not forbid it). See [[audit-log/2026-12-15-0.7.3.1-live-studio]].

**Prevention rule.** One state record and one evaluation per gameplay object.

**Related.** [[lessons/L-001-one-source-of-truth]], [[decisions/D-002-windows-and-barricades]]
