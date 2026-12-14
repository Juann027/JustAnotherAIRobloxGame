# Status and handoff

## Current milestone
- **0.4.0 — Survivors & Labor**: Implemented on branch `phase/0.4.0-survivors-labor` (stacked on unmerged PR #3 `phase/0.3.0-shelter-management`).
- Extended `simulations/survival_economy.py` with daily Energy generation (4E/healthy survivor/day), deprivation/injury productivity penalties, shelter labor sinks, and recruitment timing tradeoffs; updated `docs/ECONOMY.md`.

## Implemented features (0.4.0)
- **Unified Survivor Registry (`src/shared/SurvivorRegistry.luau`)**:
  - Single authoritative source of truth for Human and NPC survivors (`SurvivorId`, `SurvivorType`, `DisplayName`, `Profession`, `Survival` reusing `SurvivalLogic`, `MaxEnergy`, `RemainingEnergy`, `Team` (`Home` | `Expedition`), `Assignment`, `AssignedRoomId`, `Location`, `BehaviorState`).
  - **Match Composition Lock**: Locked once at Shelter arrival (`DayZero -> Day`). Solo spawns 1 functional companion NPC (`Alex`, Civilian, 4E); Multiplayer (2–4 humans) starts with 0 companion NPCs and never downgrades to Solo on disconnect.
  - **Rejoin Preservation**: Disconnecting/rejoining preserves a human survivor's survival state and spent `RemainingEnergy` (no fresh Energy exploit).
- **Daily Energy & Labor System (`Config.Energy`, `SurvivorRegistry.luau`, `ShelterLogic.luau`)**:
  - Provisional `4E/day` per healthy survivor; hunger (`-1E`), thirst (`-1E`), and injury `<70%` HP (`-1E`) reduce daily Energy (min `1E` alive, `0E` dead).
  - Derived `TeamEnergy` (`Home` and future `Expedition` pools) computed directly from individual `RemainingEnergy`.
  - Atomic labor + resource validation on `ShelterLogic.ApplyUpgrade` (`general_storage_expansion`: 2E, `blocked_room_unlock`: 3E) and `ShelterLogic.ApplyRoomMaintenance` (1E). Insufficient Energy rejects cleanly without consuming materials or creating reservations.
- **Data-Driven Professions (`Config.Professions`)**:
  - 6 professions (`Civilian`, `Carpenter`, `Mechanic`, `Farmer`, `Scavenger`, `Medic`).
  - Active modifiers for implemented actions: `Carpenter` reduces upgrade/unlock Energy cost by `1E` (min `1E`); `Mechanic` repairs `Damaged` rooms using `1E` + reusable tool without consuming wood.
- **Individual Ration Allocation & Nighttime Guard (`GameManager.server.luau`)**:
  - Players can allocate Food and Water individually to any living Human or NPC survivor from accessible, unreserved item-based shelter containers (preserving unused portions).
  - Rationing restricted to `Day` and `Sunset` phases (prevents nighttime prepayment of the next day's ration).
  - Daily boundary resolves once per living survivor (Human and NPC); NPC deprivation reduces Energy, and 2 consecutive missed days kills the NPC (`0E`, `Dead`).
- **Daytime NPC Recruitment & Overcrowding**:
  - Integrated with `ShelterLogic.GetOccupancySummary`. Host can accept or refuse daytime candidates (`Sam`, `Elena`, `Marcus`, `Nora`, `Devon`).
  - Newly recruited NPCs join with `2E` remaining on join day and require `1F + 1W` at dusk.
  - Rejects recruitment when NPC capacity is full; shrinking capacity reports overcrowding without deleting/killing existing NPCs.
- **Dynamic NPC World Placeholders & Functional HUD (`WorldBuilder.luau`, `HUDController.client.luau`)**:
  - Replaced static decorative `SoloCompanionPlaceholder` with dynamic `ShelterNPCs` models reflecting live NPC name, profession, remaining Energy, room location, behavior state, and dead state.
  - Added toggleable `[R]` `SurvivorsManagementPanel` exposing the unified roster (`Feed`, `Water`, `Select Labor`, `Idle`), Home Energy, recruitment candidate (`Accept` / `Refuse` / dev spawn), overcrowding status, and contributor selection wired into `[H]` Shelter Upgrades.

## Verification & test results
- **Economy simulation (Python 3)**: `python3 simulations/survival_economy.py` executed cleanly against live `src/` constants.
- **Automated Luau tests (Lune 0.11.2)**: `lune run tests/run_tests.luau` — **16 passed, 0 failed** (covers Solo vs Multiplayer lock, disconnect/rejoin Energy preservation, NPC labor upgrades, insufficient Energy atomicity, Carpenter discount, recruitment capacity rejection, overcrowding, NPC deprivation & death removing Energy, clean reset, plus all 0.3.0/0.2.0/0.1.0 regressions).
- **Luau syntax compilation**: **11/11 `.luau` files compiled cleanly**.
- **Rojo build (Rojo 7.7.1)**: `rojo build default.project.json -o build/survivors-labor.rbxl` — **succeeded (`91,971` bytes)**.
- **Live Roblox Studio single-client acceptance test (via MCP)**:
  - Loaded all `0.4.0` scripts into open place `JustAnotherAIRobloxGame` (`placeId: 91910920978801`) and exercised the full end-to-end flow via real `ProximityPrompt`s and remotes:
    - Collected Food, Water, Materials, and `toolbox` in Supermarket -> transitioned to `Day 1 — Shelter` (`Mode=Solo`, `InitNPCs=1`, `InitHomeE=8`).
    - Deposited into containers and individually fed/watered Human and Companion NPC.
    - Assigned Companion NPC to `general_storage_expansion` Lv1 (`general_crate`: `16 -> 20`, Companion Energy: `4E -> 2E`, reusable `toolbox` preserved).
    - Attempted `blocked_room_unlock` (`3E`) with only Companion (`2E` left) -> rejected cleanly with Materials untouched (`2 -> 2`).
    - Unlocked `blocked_room`, accepted waiting candidate `Sam [Carpenter]` (`LivingNpcs=2`), spawned another candidate (`Elena [Mechanic]`) and verified `AcceptCandidate` rejected while capacity full (`2/2`).
    - Simulated daily boundary (`SimulateDayBoundary`) -> unfed/unwatered `Sam` dropped to `2E` productivity; verified `RequestRestart` reset Phase to `DayZero`, `LivingNpcs=0`, `HomeEnergy=4E`.
    - Captured live screenshot of `SurvivorsManagementPanel` + 3D NPC placeholder.
- **Live 2-client Studio Local Server test**: **Not executed** (Roblox Studio MCP supports single-client Play mode only; Multiplayer lock, disconnect persistence, non-host rejection, and concurrent access are verified in automated Lune tests).

## Remaining limitations
- Live 2-client Roblox Studio Local Server playtest (Multiplayer 0-companion start, multi-client labor/rationing UI, and disconnect/rejoin) should be run manually by the owner.
- Changes synced to the open Studio place (`JustAnotherAIRobloxGame`) remain local in Studio until the owner saves/publishes to Roblox.
- NPC placeholders move cleanly between room anchors rather than using full NavMesh pathfinding/animations (deliberately minimal per responsibility boundary).

## Readiness for 0.5.0 — Construction & Production
- **Ready**: `0.5.0 Construction & Production` can safely build directly on unified `SurvivorRegistry` (Home Energy pool, professions, assignments), `ShelterLogic` (rooms, conditions, host authority, upgrades), and `InventoryLogic` (item stacks, room-gated containers, reservations).

## Next step
Owner reviews and approves PR #1 (`0.1.0`), PR #2 (`0.2.0`), PR #3 (`0.3.0`), and PR #4 (`0.4.0`), optionally runs a 2-client Studio Local Server test, and approves merging before starting **0.5.0 — Construction & Production**.
