---
name: game-pipeline
description: Dependency-driven milestone pipeline, scope boundaries, parallel responsibilities, and acceptance gates for this cooperative survival/horror Roblox game.
---

# Game Pipeline Skill

## Pre-Implementation Dependency Check
1. Read `docs/STATUS.md`, `docs/ROADMAP.md`, and inspect the actual `src/` modules before designing changes.
2. Verify that every prerequisite system exists as real gameplay state — never disguise missing mechanics with artificial workarounds (e.g., no free daily supply refills, no instant-construction frameworks that must be thrown away).
3. If an economy-sensitive cost or capacity is being introduced, run `simulations/survival_economy.py` first.

## Milestone Workflow
1. **Branching**: Inspect open PRs; branch from `main` or stack onto the latest unmerged milestone branch (`phase/<version>-<slug>`).
2. **Plan**: Define single source of truth for new state, how it connects to existing modules (`ItemCatalog`, `InventoryLogic`, `ShelterLogic`, `MatchStateLogic`), and concrete acceptance gates.
3. **Implement**: Build substantial, playable gameplay strictly within the assigned milestone scope. Avoid speculative frameworks or unused abstractions.
4. **Verify**: Run automated Lune tests, Luau compile check, Rojo build, and live Roblox Studio MCP playtest (exercising actual interactions, not just startup).
5. **Handoff**: Update `docs/STATUS.md` honestly and open a PR without merging/publishing without owner approval.

## Parallel Development Responsibilities
- **Gemini**: Programming, gameplay logic, technical architecture, server authority, economy simulations, and functional testing.
- **Claude & Astra**: Map design, artistic direction, lighting, atmosphere, UI/UX design, animations, VFX, and asset integration.
- **Project Owner**: Definitive low-poly 3D assets, final approvals, and publishing.
- Never redesign maps, lighting, or final UI during engineering milestones; use minimal functional placeholders and HUD bindings.
