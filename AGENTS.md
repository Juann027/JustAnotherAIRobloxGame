# AGENTS.md — Project Operating Rules & Skill Router

This repository is the source of truth for an original Roblox cooperative survival/psychological horror game (working repository name only).

## Read before changing anything
- `docs/GAME_DESIGN.md` — owner requirements and provisional design proposals.
- `docs/ROADMAP.md` — dependency-ordered milestone scope and acceptance gates.
- `docs/STATUS.md` — current implementation status, handoff and blockers.
- Inspect actual repository and Studio state; never assume a feature exists.
- `docs/knowledge/HOME.md` — known incidents, lessons and owner decisions per system. Before changing a system, open HOME.md, read only the incidents and lessons listed for that system, and check pending decisions (`docs/knowledge/decisions/`). When you find or fix a regression, add or update an incident from `docs/knowledge/templates/`. It is a learning record: name a commit, not an agent, unless Git authorship shows who wrote it.

## Project Skills Router (Read Only What Matches Your Task)
- **Survival Dossier UI, input focus, motion and visual QA**: `.agents/skills/survival-ui/SKILL.md`
- **Milestone planning, dependencies & scope**: `.agents/skills/game-pipeline/SKILL.md`
- **Economy math, consumption, sinks & balance simulation**: `.agents/skills/survival-economy/SKILL.md`
- **Luau/Rojo architecture, server authority & remotes**: `.agents/skills/roblox-systems/SKILL.md`
- **Shelter rooms, containers, occupancy, maintenance & upgrades**: `.agents/skills/shelter-design/SKILL.md`
- **Automated tests, Rojo build & live Studio QA**: `.agents/skills/playtest-qa/SKILL.md`
- **Live tests at any day or phase (pause, speed, jump, save/load, give items)**: `docs/DEV_MODE.md` — use dev mode instead of waiting for timers or restarting.

## Permanent Delivery Principles
- Evaluate gameplay dependencies before implementing features.
- Never implement advanced gameplay mechanics before their required foundational systems exist.
- If a requested system depends on missing mechanics, identify the dependency rather than disguising its absence with artificial workarounds.
- Do not confuse functional scripts and counters with complete gameplay systems.
- Avoid speculative architectures, excessive abstraction, redundant documentation and unnecessary development phases.
- Implement substantial, usable gameplay functionality during each milestone.
- Do not autonomously expand the scope of the assigned milestone.
- Prefer straightforward Luau modules, shared configuration, server-authoritative game state and validated client requests. Keep session state separate from persistent progression. Use stable item, room, and container IDs rather than visual asset names.
- Use a dedicated branch per milestone and a PR for review. No force push, destructive edits, production publishing, purchases, or merge without owner approval. Do not commit credentials.
- Report verification honestly: distinguish automated logic checks, live Studio playtests, multi-client tests, and untested items.
- Update `docs/STATUS.md` after each milestone with changes, evidence, limitations, decisions and exact next step.

## Responsibility Boundary
- **Gemini** is exclusively responsible for programming, gameplay logic, technical systems, economy simulations and functional testing.
- **Claude and Astra** are responsible for visual development, map design, lighting, atmosphere, UI/UX design, animations, visual effects and asset integration.
- **The project owner** is producing the definitive low-poly assets independently.
- Do not redesign existing visual elements. Minimal functional placeholder interactions and UI bindings are allowed when necessary to test gameplay.

## Definition of Done
Playable in the intended environment; relevant acceptance scenarios actually exercised where possible; no known blocking regressions; concise handoff with branch/commit, commands, observed results, and remaining blockers.
