# Status and handoff

## Current milestone
- **0.6.0 — Playable Survival Sandbox**: Implemented on branch `phase/0.6.0-survival-sandbox` (stacked on unmerged PR #5 `phase/0.5.0-construction-production`).
- Updated `docs/ROADMAP.md` with the 3-phase strategy (Phase I: Survival Foundation `0.6.0`–`0.7.0`, Phase II: Psychological Horror `0.8.x`, Phase III: Complete Experience `0.9.0`–`1.0.0`).
- Audited actual `WorldBuilder.SUPERMARKET_SPAWN_PLAN` counts (`7F / 7W / 2 seed_packet`, correcting older `8F / 8W` docs), modeled finite seeds, physical/NPC expeditions, and Luxury barter recovery paths in `simulations/survival_economy.py`, and updated `docs/ECONOMY.md`.

## Implemented features (0.6.0)
- **Natural Multi-Day Survival Loop & Sandbox Mode (`src/shared/Config.luau`, `src/shared/MatchStateLogic.luau`, `src/server/GameManager.server.luau`)**:
  - Natural timer-based progression without developer commands: `DayZero -> Day 1 -> Sunset -> Night -> Dawn Day 2 -> ... -> Final Day -> Victory` (or `Defeat` on survival deprivation).
  - Configurable episode duration: `ThreeDay` (3-day sandbox default) and `SevenDay` (7-day standard episode), switchable by the shelter host.
  - `Config.Sandbox.SupernaturalThreatsEnabled = false` by default: disables supernatural window threats, entities, window-breach defeats, and nighttime room lockouts while preserving the existing horror code for `0.8.x`; uses a short calm night (`16s` standard, `5s` FastMode).
  - Single-clock Dawn transition (`events.DawnStarted`) automatically renews daily Energy once per day, advances Garden growth & Water Collector collection, preserves construction progress, and resolves overdue expeditions.
- **Simplified Auto/Manual Rationing (`src/shared/SurvivorRegistry.luau`)**:
  - Preserves manual individual rationing and adds a host-toggleable `Auto-Ration` policy (`SurvivorRegistry.RunAutoRation`) executed automatically before Dusk resolution.
  - Distributes accessible, unreserved Food and Water independently, skips already-fed/hydrated survivors (never double-charges), never generates resources, and broadcasts readable shortage warnings when stock is insufficient.
- **Physical Expeditions & Team Management (`src/shared/ExpeditionLogic.luau`, `src/server/WorldBuilder.luau`)**:
  - Minimal graybox scavenging site (`Expedition_AbandonedSuburb` at `Config.World.ExpeditionOrigin`) with house, detached garage, planter bench, return-to-shelter `ProximityPrompt` gate, and `25` finite physical `ProximityPrompt` pickups (`6F`, `6W`, `3 seed_packet`, `4 wood_planks`, `3 metal_scrap`, `2 nails_box`, `1 toolbox`, `2 Luxury`).
  - Integrates with `SurvivorRegistry` Home vs Expedition teams without regenerating or duplicating Energy, prevents expedition survivors from simultaneously doing Home construction, enforces the shelter attendance guard (cannot leave shelter with `0` living attendants; Solo player can leave Companion NPC at Home), warns at Sunset, and enforces 1-day return rule at Dawn.
  - Strictly finite pickup tracking (`CollectedSitePickups`) prevents loot duplication across repeated visits; resets cleanly on match restart.
- **Timed NPC Scavenging Expeditions (`src/shared/ExpeditionLogic.luau`)**:
  - Living idle NPCs can be dispatched for `2E` (`20s` standard / `4s` FastMode) to scavenge from a finite server loot pool (`14` items/match).
  - `Scavenger` profession grants `+1` bonus loot draw (`2 -> 3` items). Deposits real items into accessible shelter containers and returns any overflow back to the pool (strict item conservation).
- **Basic Barter Trading (`src/shared/TradeLogic.luau`)**:
  - Gives Luxury items (`chocolate_bar`, `coffee_tin`, `candy_pack`) concrete gameplay utility through `5` finite barter offers (`Food`, `Water`, `Seeds`, `Wood`, `Metal`).
  - Validates accessible unreserved payment items, destination container capacity, and finite remaining stock to prevent infinite loops or item loss.
- **Cooperative Permissions & Functional HUD (`GameManager.server.luau`, `HUDController.client.luau`)**:
  - `sanitizeContributorIds` prevents clients from spending another human player's Energy while letting ordinary players collect supplies, manage storage, ration, harvest/collect production, undertake expeditions, trade, and contribute their own or eligible NPC labor.
  - Added `[T] Expeditions & Barter` drawer exposing Auto-Ration toggle, 3-Day/7-Day mode selector, Home vs Expedition Energy, Depart/Return controls, NPC scavenging dispatch/timers, and Barter Trader offers.

## Verification & test results
- **Economy simulation (Python 3)**: `python3 simulations/survival_economy.py` executed cleanly against live `src/` constants (verified `7F / 7W / 2 seed_packet` Supermarket baseline and viable 3-day & 7-day recovery paths).
- **Automated Luau tests (Lune 0.11.2)**: `lune run tests/run_tests.luau` — **23 passed, 0 failed** (covers natural 3-day & 7-day progression, Sandbox no-threat nights, Auto-Rationing without double-charge or reserved-stock consumption, attendance guard, Energy preservation across teams, finite physical loot, timed NPC Scavenger runs, finite Luxury barter trading, plus all 0.1.0–0.5.0 regressions).
- **Luau syntax compilation**: **14/14 `.luau` files compiled cleanly**.
- **Rojo build (Rojo 7.7.1)**: `rojo build default.project.json -o build/survival-sandbox.rbxl` — **succeeded (`128,007` bytes)**.
- **Live Roblox Studio natural 3-day survival playthrough (via MCP on `build/survival-sandbox.rbxl`)**:
  - Zero game script errors in console (caught and fixed two real Roblox API issues during initial boot: `addBillboard` -> `addLabel` and `KeyboardCode` -> `KeyboardKeyCode`).
  - Executed a connected, natural 3-day playthrough using shortened FastMode timers **without `AdvanceDevDay` or manual item grants**:
    1. Collected Supermarket supplies via real `ProximityPrompt`s (`canned_beans` x2, `emergency_ration` x1, `water_bottle` x2, `water_gallon` x1, `wood_planks` x1, `metal_scrap` x1, `toolbox` x1, `chocolate_bar` x1).
    2. Arrived at Shelter Day 1 (`Sandbox=true`), deposited supplies into proximity-validated containers, enabled `Auto-Ration`.
    3. Built `water_collection_area` Lv1 using Companion NPC labor.
    4. Departed physically to `Abandoned Suburban Property`, scavenged `wood_planks`, `nails_box`, `seed_packet`, `canned_beans`, `water_bottle` via real `ProximityPrompt`s, returned to Shelter, and deposited them.
    5. Executed Luxury barter trade (`barter_choc_food`: `Food: 5 -> 7`).
    6. Progressed **naturally** through Sunset -> Night 1 (`noThreat=true`) -> **Natural Dawn Day 2** (`waterStored=2`, `homeE=8`).
    7. Collected produced water, constructed `garden_area` Lv1 using expedition materials, and dispatched Companion NPC on a timed scavenging run (`npcPool: 14 -> 12`, loot stored).
    8. Progressed **naturally** through Night 2 -> Dawn Day 3 -> Night 3 -> **Legitimate 3-Day Victory** (`"Dawn breaks! You survived all 3 days in the shelter."`) with `Food: 3`, `Water: 1`, `Tools: 1`, `Materials: 1` remaining.
  - Captured live screenshot of the Victory modal & updated HUD.
- **Live 2-client Studio Local Server test**: **Not executed** (Roblox Studio MCP supports single-client Play mode only; multi-client concurrency, host authority, and cross-human Energy protection are verified in automated logic/server validation).

## Remaining limitations & blockers
- Live 2-client Roblox Studio Local Server playtest (multiplayer co-op expedition + shelter teamwork + cross-human Energy permission checks) should be run manually by the owner in `0.7.0` or before merging.
- 4-player 7-day balance remains tight (`-5F/-2W` before extra NPC/barter runs) and is scheduled for full tuning in `0.7.0 Survival Integration & Balance`.
- Graybox expedition site, 3-floor shelter, and functional HUD panels are temporary placeholders awaiting Claude/Astra art & UI/UX integration.

## Next step
Owner reviews and approves PR #1–#6 (`0.1.0` through `0.6.0`), optionally runs a 2-client Studio Local Server playtest, and approves merging before starting **0.7.0 — Survival Integration & Balance**.
