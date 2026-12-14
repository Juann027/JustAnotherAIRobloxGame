# AGENTS.md — Project operating rules

This repository is the source of truth for an original Roblox cooperative survival/psychological horror game (working repository name only).

## Read before changing anything
- docs/GAME_DESIGN.md — design requirements and provisional decisions.
- docs/ROADMAP.md — milestone scope and acceptance gates.
- docs/STATUS.md — current implementation status, handoff and blockers.
- Inspect actual repository and Studio state; never assume a feature exists.

## Delivery principles
- Build playable vertical slices, not sprawling foundations. Every milestone must visibly improve the experience in Roblox Studio.
- Implement only the assigned milestone. Do not independently start future phases, redesign agreed mechanics, add unrelated features, or create elaborate frameworks.
- Prefer straightforward Luau modules, shared configuration, server-authoritative game state and validated client requests. Keep session state separate from persistent progression. Use stable item IDs rather than visual asset names.
- Keep gameplay, visuals and UI decoupled enough to replace temporary models. The owner is producing final low-poly assets separately. Use basic Roblox Parts and neutral placeholder models; do not spend development time on final meshes or import random Toolbox scripts.
- If using Studio and Git, document the actual sync/source-of-truth workflow and ensure source changes survive a fresh checkout. Do not claim an unpublished local place is synchronized when it is not.
- Use a dedicated branch per milestone and a PR for review. No force push, destructive edits, production publishing, purchases, or merge without owner approval. Do not commit credentials.
- Avoid redundant docs, excessive abstractions, repeated broad audits and tests with no meaningful behavior covered. Write concise tests for important rules, and prioritize an actual end-to-end playtest.
- Report verification honestly: distinguish automated logic checks, Studio playtests, multi-client tests, published-client tests and untested items. Never invent test counts, screenshots, or successful Studio access.
- Update docs/STATUS.md after each milestone with changes, evidence, limitations, decisions and exact next step. Record major decisions in the relevant design/roadmap section instead of duplicating documents.
- If a requirement is unclear, choose a reversible prototype default and record it; ask the owner only for decisions that materially change the design or cannot be safely reversed.

## Definition of done
Playable in the intended environment; relevant acceptance scenarios actually exercised where possible; no known blocking regressions; concise handoff with branch/commit, commands, observed results, and remaining blockers. If Studio is unavailable, deliver runnable source/build and explicit manual verification steps, but label the milestone as not yet playtested.
