# Status and handoff

## Current milestone
- **0.7.0 — Survival Integration & Balance**: Implemented on branch `phase/0.7.0-survival-integration` (stacked on unmerged PR #6 `phase/0.6.0-survival-sandbox`).
- Consolidated the complete Phase I seven-day Survival Sandbox baseline: fixed all 7 targeted 0.6.0 correctness issues, completed functional physical Stamina, extended the 7-day strategy economy simulation, tuned 3–4 player co-op finite loot and Sandbox pacing, improved HUD usability, and verified a full natural 7-day playthrough + legitimate deprivation defeat in live Roblox Studio.

## Confirmed fixes & implemented systems (0.7.0)
1. **Disconnect/Rejoin Inventory Preservation (`src/server/GameManager.server.luau`)**:
   - Removed `InventoryLogic.RemovePlayer` from `onPlayerRemoving` so a disconnected player's backpack entries stay preserved alongside their `SurvivorRegistry` record for the duration of the match (cleared only on `InventoryLogic.Reset`), preventing both item loss and duplicate re-collection.
   - Rejoining players who were on an expedition are restored directly to `ExpeditionSpawns` rather than overwritten back to `living_room`; host succession prioritizes living connected players.
2. **Atomic Barter Payment Commit Order (`src/shared/TradeLogic.luau`, `src/shared/InventoryLogic.luau`)**:
   - Added `InventoryLogic.CanContainerFitItem` dry-run validation. `TradeLogic.ExecuteTrade` now pre-validates destination capacity, commits the Luxury payment **first**, and inserts traded goods afterward (with deterministic refund rollback if insertion unexpectedly fails) — a failed payment commit can never leave free goods in storage.
3. **Expedition & Disconnected Survivor Rationing (`src/shared/SurvivorRegistry.luau`, `src/server/GameManager.server.luau`)**:
   - `allocateRationToSurvivor` rejects rationing disconnected survivors and rejects feeding/hydrating away-on-expedition survivors from Shelter containers (humans on expeditions can still consume from their own backpack).
   - `SurvivorRegistry.RunAutoRation` only rations living survivors physically present at the shelter (`IsPresent and Team == "Home"`) and reports skipped away/offline survivors cleanly.
4. **Seeded Weighted NPC Expedition Selection (`src/shared/ExpeditionLogic.luau`)**:
   - Replaced first-entry-first draws with a deterministic seeded LCG weighted by remaining item quantities in `RemainingNpcLootPool` (strictly finite, never generates extra items).
5. **Expedition Attendance, Cleanup & Overdue HP Penalty (`src/shared/ExpeditionLogic.luau`, `src/server/GameManager.server.luau`)**:
   - Added `ExpeditionLogic.CleanupDeadNpcRuns` after daily boundary resolution.
   - Documented forced return with `-25 HP` as a provisional Sandbox rule and clamped it via `math.min(Health, math.max(10, Health - 25))` so it can never accidentally heal an already-injured survivor (`<10 HP`).
6. **Functional Physical Stamina (`src/shared/Config.luau`, `src/shared/SurvivalLogic.luau`, `src/server/GameManager.server.luau`, `src/client/HUDController.client.luau`)**:
   - Added `Config.Stamina` (`WalkSpeed = 16`, `SprintSpeed = 23`, `SprintDrainPerSecond = 18`, `RecoveryPerSecond = 12`, `ExhaustionRecoveryThreshold = 20`) and pure `SurvivalLogic.StepStamina`.
   - Hold `LeftShift` while moving to sprint; exhausting stamina to `0` locks sprinting until recovering to `>= 20`; dehydration's `-40%` `MaxStamina` (`60`) directly caps sprint endurance while remaining 100% independent of daily labor `Energy`.
7. **Economy Balance, Pacing & Usability (`simulations/survival_economy.py`, `docs/ECONOMY.md`, `Config.luau`, `WorldBuilder.luau`, `HUDController.client.luau`)**:
   - Extended `survival_economy.py` with Section 8 (Solo, 2H, 3H, 4H across 6 strategies). Tuned finite `Expedition_AbandonedSuburb` (`+1 emergency_ration`, `+1 water_gallon`) and finite `NpcLootPool` (`+2 emergency_ration`, `+2 water_gallon`, `+2 seed_packet`) so 3–4 human co-op has viable 7-day paths without free daily supplies.
   - Defaulted `Config.Sandbox.DefaultEpisodeMode = "SevenDay"` (`ThreeDay` toggleable), shortened calm `SandboxNightDuration` to `12s` (`4s` FastMode), and upgraded HUD objective hints with live Food/Water shortage warnings, sprint/exhaustion status, and `"SURVIVED ALL X DAYS"` victory modal.

## Verification & test results
- **Economy simulation (Python 3)**: `python3 simulations/survival_economy.py` executed cleanly against live `src/` constants.
- **Automated Luau tests (Lune 0.11.2)**: `lune run tests/run_tests.luau` — **25 passed, 0 failed** (covers functional Stamina sprint/exhaustion/dehydration cap, auto-ration skipping away/offline survivors, overdue HP penalty never healing injured humans, atomic trade payment commit, seeded weighted NPC loot, plus all 0.1.0–0.6.0 regressions).
- **Luau syntax compilation**: **14/14 `.luau` files compiled cleanly**.
- **Rojo build (Rojo 7.7.1)**: `rojo build default.project.json -o build/survival-integration.rbxl` — **succeeded (`131,428` bytes)**.
- **Live Roblox Studio Natural 7-Day Survival Sandbox Playthrough (via MCP on `build/survival-integration.rbxl`)**:
  - Zero game script errors in console.
  - Executed a **100% natural 7-day playthrough** using shortened FastMode timers **WITHOUT `AdvanceDevDay`, artificial item grants, free Energy, debug room unlocks, or forced victory**:
    - Day 0: Collected real Supermarket `ProximityPrompt` pickups (`canned_beans` x2, `emergency_ration` x1, `water_bottle` x2, `water_gallon` x1, `wood_planks` x1, `metal_scrap` x1, `toolbox` x1, `chocolate_bar` x1).
    - Day 1: Deposited into proximity-validated containers, enabled `Auto-Ration`, constructed **Water Collector Lv1**, ran **Physical Expedition #1** to Abandoned Suburb (`3 wood`, `1 metal`, `1 nails`, `2 seeds`, `1 er`, `1 wg`), executed **Barter Trade** (`barter_choc_food`).
    - Natural Dawn Day 2: Constructed **Garden Lv1**, planted plot (`1 seed + 1W + 1E`), dispatched Companion NPC on **Timed NPC Scavenging Run** (`npcPool: 20 -> 18`, seeded weighted draw).
    - Natural Dawn Day 3: Unlocked **Dining Room (`blocked_room`)** using scavenged materials.
    - Natural Dawn Day 4: **Harvested Garden** (`fresh_vegetables`), **Recruited Sam [Carpenter]** (`Home Energy: 12/12 E` across 3 survivors), ran **Physical Expedition #2**.
    - Natural Dawn Days 5 -> 6 -> 7 -> **Legitimate 7-Day Victory** (`"SURVIVED ALL 7 DAYS"`, `Food: 0`, `Water: 2` remaining, all 3 survivors at `100/100` HP).
  - **Legitimate Defeat Verification**: Cleanly restarted match, skipped collecting/rationing, let Day 1 and Day 2 pass naturally -> **Legitimate Defeat** on Day 2 (`"All human survivors perished from lack of food or water."`).
- **Live 2-client Studio Local Server test**: **Not executed** — Roblox Studio MCP supports single-client Play mode only. See manual multi-client test procedure below.

## Manual 2-Client Roblox Studio Playtest Procedure (For Owner)
1. Open `build/survival-integration.rbxl` (or sync via `rojo serve`) in Roblox Studio.
2. Go to **Test -> Local Server -> 2 Players** and click **Start**.
3. Verify **Day 0**: Both players spawn in Supermarket, hold `LeftShift` to sprint (stamina drains/recovers), race for the same pickup (only 1 succeeds), and wait for Day 1.
4. Verify **Multiplayer Composition**: Shelter starts with **0 companion NPCs** (`Home Energy: 8 / 8 E`).
5. Verify **Co-op Permissions**: Player 2 (non-host) can deposit/withdraw, ration, depart on physical expedition to Abandoned Suburb, and contribute their own Energy to a project started by Player 1 (host), but cannot start/cancel structural projects or spend Player 1's Energy.
6. Verify **Host Disconnect & Rejoin**: Close Player 1's client -> verify host authority transfers to Player 2 -> reconnect or verify remaining state stays consistent with zero duplicated or lost items.

## Remaining limitations & readiness
- Live 2-client Studio Local Server verification must be executed manually by the owner (MCP single-client limitation).
- **Ready for Visual Integration (Claude/Astra) and Phase II Psychological Horror (`0.8.x`)**: All Phase I survival mechanics, stable IDs (`RoomId`, `ContainerId`, `ItemId`, `AssetKey`, `SurvivorId`), 7-day loop, physical Stamina, expeditions, trading, and Sandbox/Horror toggle (`SupernaturalThreatsEnabled`) are consolidated and verified.

## Next step
Owner reviews PR #1–#7 (`0.1.0` through `0.7.0`), runs the manual 2-client Studio Local Server playtest, and approves merging before beginning **Phase II (`0.8.x` — Psychological Horror & Entities)** and Claude/Astra visual integration.
