---
id: INC-2026-12-15-11
date: 2026-12-15
milestone: "0.7.1 → 0.7.3"
status: mixed
agent: not attributable from Git (see agents/README)
tags: [incident]
---
# Smaller server issues from the audits (S1–S5)

| Issue | Status | Evidence |
|---|---|---|
| S1 Dawn ration skipped a survivor silently when a portion could not be consumed | fixed-verified: `Failures` list, "Could not serve" message and a warning notification | Lune test with a failing consume stub |
| S2 Partly eaten items used as barter payment | Not reproducible: every payment item is single-portion and not consumable | Lune guard fails if an offer starts taking multi-portion items |
| S3 Day 0 disconnect: composition counted only connected players, so a duo could become "solo + companion" | fixed-verified in logic: composition counts every Day-0 human | Lune test; rejoin needs Studio |
| S4 Composition exploit through the same count | Same fix as S3 | — |
| S5 Unauthorized NPC labor | See [[incidents/INC-2026-12-15-07-labor-permissions]] | — |

| Late joiners after Day 0 became fresh, healthy survivors with full Energy (`EnsureHumanSurvivor`, `onPlayerAdded`) | fixed-verified in logic: after the composition lock a new arrival gets no survivor record and observes; participants reconnect with their saved state | Lune test; join/rejoin needs Studio |
| Disconnected Home survivors could not be fed by the host | Changed by owner decision D-003 item 6: eligible for rations, still unable to work; dusk consequences still apply | Lune test |
