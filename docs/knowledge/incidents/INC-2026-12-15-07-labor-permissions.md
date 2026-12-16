---
id: INC-2026-12-15-07
date: 2026-12-15
milestone: "0.4.0 → 0.7.3"
status: fixed-verified-live
certainty: confirmed
agent: not attributable from Git (see agents/README)
origin: "82700c2 (registry and labor, 0.4.0). Exact commits per remote not established."
files: [src/shared/SurvivorRegistry.luau, src/server/GameManager.server.luau, src/client/DossierViews.luau]
tags: [incident]
---
# Any player could spend other survivors' Energy and direct NPCs

**Description.** Contribution and assignment remotes accepted any survivor id. A player could assign another human or spend their Energy, and any player could direct NPCs and NPC expeditions.

**Root cause.** Permission rules were never written down; the server checked that a survivor existed, not who could direct them.

**Consequences.** One player could drain the group's daily labor.

**Why it was missed.** No multi-player permission tests.

**Correction (0.7.3.1).** Owner rule (confirmed 2026-12-16): humans direct only their own labor; the host directs NPC recruitment, NPC assignments, NPC expeditions, rations and major upgrades; survivors on an expedition get no shelter assignment. Enforced by `SurvivorRegistry.CanDirectSurvivor` and server-side contributor filtering. The Dossier disables host-only buttons.

**Verification.** Lune test of CanDirectSurvivor. The remotes need a two-client Studio check.

**Live Studio (2026-12-15, build 5f8fff6).** Two clients. Non-host Player2: ration UpdateDraft/Confirm refused; a contribution naming Player1 spent only Player2's Energy (P1 4, P2 3); Player2's own labor completed the host's barricade; RemoveDefense, StartNpcExpedition, SetAssignment (NPC and other human) and AcceptCandidate refused with host-only messages. A host contribution naming a disconnected survivor spent the host's Energy instead. See [[audit-log/2026-12-15-0.7.3.1-live-studio]].

**Follow-up (2026-12-16).** The live pass showed that an invalid selection was silently replaced by the actor's own labor (a host naming a disconnected survivor spent the host's Energy). `SurvivorRegistry.ValidateLaborContributors` now refuses the whole request with a reason (offline, dead, away, another player's survivor, NPC for a non-host, unknown id); an empty selection still means "my own labor". Lune test; not yet seen live.

**Prevention rule.** Every action that names a survivor checks who may direct that survivor, and refuses rather than substitutes.

**Related.** [[decisions/D-003-pending-owner-decisions]]
