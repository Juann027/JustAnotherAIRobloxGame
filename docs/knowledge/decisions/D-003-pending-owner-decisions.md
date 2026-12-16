---
id: D-003
date: 2026-12-16
status: decided
decided_by: owner (Juan), 2026-12-16
tags: [decision]
---
# Owner decisions on the 0.7.3.1 provisional choices

File name kept for stable links; every item below is now decided.

1. Removing a barricade returns no materials (for now).
2. A Damaged barricade still protects; its resistance should be lower once threats return. An Unusable barricade gives no protection.
3. A locked window without a barricade is not automatically safe against future supernatural threats.
4. Participation locks after Day 0. Existing participants can reconnect with their state; new players do not become active survivors after the lock (they observe until the match restarts).
   **Revised by the owner, 2026-12-15 (during live verification):** no late arrivals at all. The game works like a lobby: whoever is in the lobby when the match starts plays, and nobody from outside can join after the match begins (no observer mode). Implemented 2026-12-16 (owner request): the server refuses and removes any player who was not a participant when the composition locked; the observer mode is gone; original participants reconnect with their state. Until a lobby exists, Day 0 is the admission window. Cloud-verified only. See [[audit-log/2026-12-15-0.7.3.1-live-studio]] and [[audit-log/2026-12-16-0.7.3.1-final-corrections]].
5. Permission split stays: humans control their own labor; the host controls NPCs, recruitment, ration distribution and major structural upgrades. Voluntary cooperative labor stays possible.
6. Living Home-team survivors who are disconnected can still receive food and water from the host. While absent they cannot spend Energy or do tasks. Disconnecting gives no free resources, does not prevent survival consequences and does not reset survivor state.
7. Door reinforcement is unavailable for room doors without a registered physical door until the environment integration milestone.
8. `Config.Version` is 0.7.3.1.
9. Economy values stay as they are; balance recommendations in ECONOMY.md are not applied.

Still open for later milestones: how much weaker a Damaged barricade is, and which decorative windows become gameplay windows when threats return.
