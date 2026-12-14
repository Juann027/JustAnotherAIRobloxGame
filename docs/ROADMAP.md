# Roadmap — playable-first
Each milestone is a working gameplay increment, not just services/tests. Only Episode I ships in 1.0. Future episodes are out of scope.

| Version | Deliverable | Playable acceptance gate |
|---|---|---|
| 0.1.0 | First vertical slice: Day 0 supermarket, one house, one day/night, inventory and rationing | Join dev start, collect physical loot in 60s, carry it to shelter, ration, secure a window, encounter a telegraphed night threat, see survival/failure, reset. |
| 0.2.0 | Seven-day survival | Complete seven days or lose through clear rules; real food/water consequences, tuning, basic solo NPC. |
| 0.3.0 | Cooperative session & lobby | 1–4 player parties, voting/ties, host succession, same shared match state, reserved session teleport and failure recovery; verify multi-client and published teleport where available. |
| 0.4.0 | NPC survivors and energy | Solo companion, recruitment, limited capacity, task assignment, work budget split, consumption, behavior; multiplayer starts with no NPCs. |
| 0.5.0 | House expansion and defense | Host unlocks rooms, repairs, barricades, storage and basic production; real safe/exposed room states. |
| 0.6.0 | Expeditions & trade | Physical loot runs, NPC expeditions, shelter at night, house attendance constraint, traders and luxury. |
| 0.7.0 | Psychological horror | Multiple entities and anomalies, impostor uncertainty, NPC manipulation, clear counterplay and varied nights. |
| 0.8.0 | Full Day 0 and metaprogression | Four starting locations with meaningful resource profiles, persistent XP/currency, lobby shop/cosmetics/backpack upgrades; safe persistence and purchase validation. |
| 0.9.0 | Episode I content & beta | Final low-poly assets as available, audio, UI, mobile controls, performance, balancing, real end-to-end playtests. |
| 1.0.0 | Episode I release | Owner-approved published build, 1–4 real clients, persistence/teleports verified, no critical issues. |
| 1.1+ | Content updates | Episodes II–V, only after release feedback. |

## 0.1.0 explicit scope (Gemini)
- Bootstrap minimal reproducible Luau source project (Rojo if supported; document chosen workflow), dev start and configurable timers.
- Graybox supermarket, shelter with living room/kitchen/bedroom and locked room; physically interactable loot, inventory HUD, shared shelter stock.
- 60s timer, authoritative transition, Day/Sunset/Night, basic manual rations, independent missed-day counters and configurable penalty rules (test second miss via simulation, full seven days later).
- One closable/coverable window, readable room exposure, one clearly warned night encounter with counterplay, terminal result and clean reset.
- Build 1–4-player-compatible authoritative state from day one; actual lobby matchmaking, published teleport, persistence, monetization, NPC AI, construction, expeditions, voting and other locations are later. Solo NPC may be a labeled placeholder with no autonomous behavior; do not present it as complete.
- Minimal UI: phase timer, slots, food/water stocks, survival status, interaction hints, end result. Use standard Roblox input/ProximityPrompt where practical.
- Acceptance: successful and failed run; time/phase progression; valid/invalid pickup, capacity, no duplicated loot, inventory transition, ration counters, window protection/exposure, reset; two clients if available. Run real Studio playtest if access exists. Log exact evidence, blockers, screenshots only if actually obtained.
- Deliver branch phase/0.1.0-vertical-slice and PR, updated status. Stop after this scope; do not create future systems prematurely.
