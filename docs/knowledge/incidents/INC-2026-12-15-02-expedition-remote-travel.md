---
id: INC-2026-12-15-02
date: 2026-12-15
milestone: "0.6.0 → 0.7.3"
status: fixed-verified-live
certainty: confirmed
agent: not attributable from Git (see agents/README)
origin: "a2a99d1 (0.6.0); kept in the 0.7.3 Travel page (496d05c)"
files: [src/server/GameManager.server.luau, src/client/DossierViews.luau]
tags: [incident]
---
# Expedition departure and return possible from the Dossier

**Description.** The DepartHuman and ReturnHuman remotes moved a player to or from the suburb without visiting the gate or the return point.

**Root cause.** Travel was added as a remote action before physical travel points existed and was not removed when they arrived.

**Consequences.** Travel without travelling; the expedition loop lost its cost.

**Why it was missed.** No test exercised the remotes; reviews compared features, not the path a player takes.

**Correction (0.7.3.1).** The remotes now only send directions. Departure happens at the gate prompt (validated with validateAtHomeBase), return at the suburb return point. The Travel page shows directions. Overdue policy unchanged, see [[incidents/INC-2026-12-15-04-dawn-overdue-scope]].

**Verification.** Static: no server path changes the expedition team except the two prompts and the dawn overdue rule. Needs a Studio walk-through.

**Live Studio (2026-12-15, build 5f8fff6).** Dossier DepartHuman/ReturnHuman only send directions. The gate from about 33 studs: "Move closer to interact."; at the gate, the golden outline plus a real E keypress departed. The return point from 27.5 studs: refused; at the point: returned, 4 stacks moved to base storage. With two humans, the second could not leave ("Cannot leave the shelter unattended"). See [[audit-log/2026-12-15-0.7.3.1-live-studio]].

**Prevention rule.** Owner decision [[decisions/D-001-physical-expeditions]]: travel is physical.

**Related.** [[incidents/INC-2026-12-15-01-base-storage-remote-access]]
