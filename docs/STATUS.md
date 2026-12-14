# Status and handoff

## Current milestone
- **0.5.0 — Construction & Production**: Implemented on branch `phase/0.5.0-construction-production` (stacked on unmerged PR #4 `phase/0.4.0-survivors-labor`).
- Recorded permanent three-floor + exterior + Level 0–3 individual room progression owner requirement in `docs/GAME_DESIGN.md` and `.agents/skills/shelter-design/SKILL.md`.
- Extended `simulations/survival_economy.py` with construction costs, room unlock/upgrade costs, Garden & Water Collector production, and 7-day net tradeoffs; updated `docs/ECONOMY.md`.

## Implemented features (0.5.0)
- **Three-Floor + Exterior Shelter Architecture (`src/shared/Config.luau`, `src/shared/ShelterLogic.luau`, `src/server/WorldBuilder.luau`)**:
  - 17 rooms across 4 zones (`ground`: Living Room, Kitchen, Dining Room [`blocked_room`], Pantry, Garage; `upper`: Main Bedroom [`bedroom`], Secondary Bedroom, Guest Bedroom, Office; `basement`: Materials Storage, Workshop, Electrical Room, Infirmary, Water Reservoir, Reinforced Shelter; `exterior`: Garden Area, Water Collection Area).
  - Preserved all stable 0.1.0–0.4.0 room and container IDs (`living_room`, `kitchen`, `bedroom`, `blocked_room`, `general_crate`, `food_cabinet`, `water_container`, `refrigerator`, `tool_storage`, `weapon_storage`) and added 4 specialized containers (`pantry_shelves`, `garage_rack`, `basement_materials_rack`, `basement_water_tank`).
  - Minimal graybox 3-floor traversal (Ground Y=0, Upper Y=14, Basement Y=-12, stairs up/down, Exterior Garden/Water zones) with server-synced `RoomBarriers` blocking locked rooms until unlocked.
- **Individual Room Progression (Level 0–3) Orthogonal to Condition (`ShelterLogic.luau`)**:
  - Every room tracks `Level` (`0` Locked, `1` Functional, `2` Improved, `3` Advanced) independently of `Condition` (`Intact` / `Damaged` / `Unusable`). Damage/repair never resets upgrade level.
  - Concrete implemented benefits: storage container capacity expansion (Pantry, Garage, Materials Storage, Water Reservoir, Living Room, Kitchen, Main Bedroom), NPC occupancy expansion (Bedrooms), Workshop construction/repair labor discount (`-1E` Lv1/2, `-2E` Lv3), and Reinforced Shelter structural defense bonus.
  - Upgrades depending on unimplemented systems (`electrical_room` Lv2–3, `infirmary` Lv2–3, `office` Lv2–3) are explicitly flagged `FutureOnly = true` and rejected cleanly.
- **Construction Project Lifecycle & Structural Defenses (`ShelterLogic.luau`, `SurvivorRegistry.luau`)**:
  - Multi-day project lifecycle (`Planned`, `InProgress`, `Paused`, `Completed`, `Cancelled`) with atomic material & reusable tool reservations, preventing concurrent double-reservation.
  - Supports partial labor contribution across multiple days, automatic pausing if reserved storage becomes inaccessible, no-refund Energy cancellation policy (releases unused materials/tools without refunding spent Energy), and conflicting active-project assignment rejection.
  - Fixed 0.4.0 Energy lifecycle issues: separated Dusk ration resolution (`ResolveDailyBoundary`, clamps `MaxEnergy` without refilling at Night) from Dawn Energy renewal (`RenewDailyEnergyAtDawn`, strictly once per day), required `RemainingEnergy > 0` for profession discounts, and fixed `MatchStateLogic.SetPhase` so multi-day `DayNumber` is preserved on Dawn transitions.
  - Structural defenses (`window_barricade`, `door_reinforcement`, `room_reinforcement`) integrated directly into `ShelterLogic.IsRoomExposed` (barricaded windows protect rooms at Night).
- **Renewable Food & Water Production (`src/shared/ProductionLogic.luau`, `src/shared/ItemCatalog.luau`, `src/shared/InventoryLogic.luau`)**:
  - Added real `ItemCatalog` items: `seed_packet` (Materials, 2 pickups in Day 0 Supermarket), `fresh_vegetables` (Food, 1 ration), `collected_water` (Water, 1 ration), and `InventoryLogic.AddItemToContainer`.
  - **Garden (`garden_area`)**: Constructible/upgradeable (Lv1–3), requires `1 seed_packet` + `1 accessible Water` + `1E` labor to plant, 2 Dawn growth cycles, harvests real `fresh_vegetables` into accessible storage (preserving ready crop if container is full), with `Farmer` profession `+1` yield bonus.
  - **Water Collector (`water_collection_area`)**: Constructible/upgradeable (Lv1–3), collects up to internal capacity at Dawn (`2/day`, cap `4` at Lv1), transfers real `collected_water` into accessible Water containers (preserving remaining internal water if destination is full).
  - Single-clock Dawn advancement via authorized `AdvanceDevDay` dev control (`ResolveDailyBoundary` -> increment `DayNumber` -> `RenewDailyEnergyAtDawn` -> `ProductionLogic.AdvanceDayAtDawn`).
- **Functional HUD Controls (`src/client/HUDController.client.luau`)**:
  - Added Floor tabs (`Ground`, `Upper`, `Basement`, `Exterior`), Room Lv 0–3 upgrade/repair buttons, Active Construction Projects list (`Contribute Labor`, `Cancel`), Renewable Production controls (`Plant Garden`, `Harvest -> Food`, `Collect Water -> Tank`), dynamic `DAY %d — SHELTER` banner, and `Next Day (Dawn)` dev button.

## Verification & test results
- **Economy simulation (Python 3)**: `python3 simulations/survival_economy.py` executed cleanly against live `src/` constants.
- **Automated Luau tests (Lune 0.11.2)**: `lune run tests/run_tests.luau` — **19 passed, 0 failed** (covers 3-floor registry, Lv 0–3 progression orthogonal to Condition, `FutureOnly` rejection, structural defenses, multi-day construction, Dusk/Dawn Energy separation, concurrent reservation blocking, pause on inaccessible storage, cancellation without Energy refund, Garden planting/growth/harvesting/Farmer bonus, Water Collector internal cap/transfer, rationing of produced items, plus all 0.1.0–0.4.0 regressions).
- **Luau syntax compilation**: **12/12 `.luau` files compiled cleanly**.
- **Rojo build (Rojo 7.7.1)**: `rojo build default.project.json -o build/construction-production.rbxl` — **succeeded (`111,630` bytes)**.
- **Live Roblox Studio single-client acceptance test (via MCP on `build/construction-production.rbxl`)**:
  - Zero game script errors in Studio console.
  - **Scenario A (Shelter Expansion)**: Collected real Supermarket pickups via `ProximityPrompt` (`wood_planks` x2, `metal_scrap` x1, `nails_box` x1, `toolbox` x1, `seed_packet` x1, `water_bottle` x3, `canned_beans` x2) -> entered Shelter Day 1 -> deposited into proximity-validated containers -> started & completed `pantry` Lv0 -> Lv1 (`proj_0001`) using Companion NPC labor -> verified `pantry` unlocked Lv1, `Barrier_pantry` opened (`CanCollide == false`), and reusable `toolbox` preserved.
  - **Scenario B (Multi-Day Construction)**: Started `water_collection_area` Lv0 -> Lv1 (`3E`), contributed partial `1E` on Day 1 (`InProgress`, `1/3`), triggered `AdvanceDevDay` to Day 2 Dawn (caught & fixed a real `MatchStateLogic.SetPhase` bug that had reset `DayNumber` to 1!), renewed Energy, and completed remaining `2E` on Day 2 with `toolbox` preserved.
  - **Scenario C (Food Production)**: Unlocked `garden_area`, planted plot (`1 seed_packet` + `1 Water` + `1E`), advanced Days 3 & 4 via `AdvanceDevDay`, harvested `fresh_vegetables` into `food_cabinet`, and consumed 1 portion via `RationSurvivor` (`Food: 2 -> 1`, HUD confirmed `FED`).
  - **Scenario D (Water Production)**: Water Collector filled to internal cap (`4/4`) across Days 3 & 4, transferred `4 collected_water` into `water_container` (`StoredWater: 4 -> 0`), and consumed 1 portion via `RationSurvivor` (`Water: 4 -> 3`, HUD confirmed `HYDRATED`).
  - **Scenario E (Failure & Restart)**: Verified insufficient materials rejected (`workshop` start rejected cleanly) and `RequestRestart` reset `Phase == DayZero`, `DayNumber == 0`, locked rooms back to Lv0, `0` projects, `0` plots, and `0` stored collector water.
  - Captured live HUD screenshot (which also caught & let us fix the hardcoded `DAY 1 — SHELTER` banner text to dynamically display `DAY %d — SHELTER`).
- **Live 2-client Studio Local Server test**: **Not executed** (Roblox Studio MCP supports single-client Play mode only; multi-client concurrency, host authority, and non-host rejection are verified in automated Lune tests).

## Remaining limitations
- Live 2-client Roblox Studio Local Server playtest should be run manually by the owner before merging.
- Electrical Room (Lv2–3), Infirmary (Lv2–3), and Office (Lv2–3) are explicitly deferred (`FutureOnly = true`) until electricity, medical, and expedition systems exist.
- Graybox 3-floor geometry and barriers are strictly functional placeholders; final visual maps, lighting, and low-poly assets remain Claude/Astra and owner responsibilities.

## Readiness for 0.6.0 — Expeditions & Trading
- **Ready**: `0.6.0 Expeditions & Trading` can safely build on `SurvivorRegistry` (separate `Home` / `Expedition` Energy pools & `Scavenger` profession), `ItemCatalog` (`TradeValue` & `Luxury` items), `InventoryLogic` (item stacks & reservations), `ShelterLogic` (`Office` room hook & multi-floor storage), and `ProductionLogic` (renewable Food/Water baseline creating real expedition tradeoffs).

## Next step
Owner reviews and approves PR #1–#5 (`0.1.0` through `0.5.0`), optionally runs a 2-client Studio Local Server test, and approves merging before starting **0.6.0 — Expeditions & Trading**.
