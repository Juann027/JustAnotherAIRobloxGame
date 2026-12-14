# Status and handoff

## Current milestone
- **0.2.0 — Inventory & Resource Management**: Implemented on branch `phase/0.2.0-resource-management` (stacked on unmerged PR #1 `phase/0.1.0-vertical-slice`).
- Updated `AGENTS.md` (permanent dependency-order rules and responsibility boundary) and `docs/ROADMAP.md` (revised 0.1.0 -> 1.0.0 dependency-ordered roadmap).

## Implemented features (0.2.0)
- **Expanded Item Registry (`src/shared/ItemCatalog.luau`)**: Covers all 6 physical resource categories (`Food`, `Water`, `Tools`, `Weapons`, `Luxury`, `Materials`) with stable item IDs, descriptions, stack limits, slot costs, resource contribution units, consumption properties, trade values, `AssetKey`, and gameplay tags (`reusable`, `construction`, `repair`, `barricade`, `melee`, `luxury`, etc.). Preserves all 8 original 0.1.0 item IDs; Luxury is kept distinct from ordinary Food; Energy remains excluded as a future labor budget.
- **Single-Source-of-Truth Item Storage (`src/shared/InventoryLogic.luau`)**: Replaced aggregated counter storage with real item stacks (`ItemStack` entries with unique `EntryId`s preserved for non-stackables). Derived `GetShelterOverview()` computes total, available, and reserved category totals + trade value directly from stored items.
- **Backpack System**: Configurable per-player capacity (default 8 slots, upgradeable via `SetPlayerCapacity` without rewrite), stacking, partial-stack transfers, physical world dropping (`DropFromBackpack` + `WorldBuilder.SpawnDroppedItem`), dropped-item pickup (`PickupDroppedItem`), capacity validation, and duplication prevention.
- **Reusable Shelter Storage Containers (`src/shared/Config.luau`, `src/server/WorldBuilder.luau`)**: 6 logical containers placed as simple labeled placeholders inside the shelter (`general_crate`, `food_cabinet`, `water_container`, `refrigerator`, `tool_storage`, `weapon_storage`) with configurable capacity, optional category restrictions, and concurrent access safety.
- **Validated Resource Transfers (`src/server/GameManager.server.luau`)**: Server-authoritative `RequestInventoryAction` remote supporting World Pickup -> Backpack, Backpack <-> Container (single & DepositAll), Backpack <-> Dropped World Item, Container -> Container, and Player -> Player (with proximity & alive checks). Atomic validation prevents negative quantities, invalid IDs, over-quantity transfers, capacity overflow, and item loss on failure.
- **Portion-Preserving Food & Water Consumption**: Consuming 1 unit from multi-portion items (`emergency_ration` 2 Food, `water_gallon` 2 Water) preserves unused portions via `TopPortions` across storage and transfers; integrates with existing `SurvivalLogic`.
- **Resource Requirements & Reservations**: `CheckRequirements`, `ReserveResources`, `ReleaseReservation`, and `CommitReservation` supporting specific `ItemId`, `Category`, or `Tag` requirements, locking reserved items from withdrawal/transfer/consumption, and distinguishing reusable tools (kept & unlocked on commit) from consumable materials (consumed on commit).
- **Security Fixes**: Server-side authorization (`isAuthorizedDev`) restricts `RequestDevActionRemote`; `RequestRestartRemote` restricted to `MatchEnd` or authorized devs; `isPlayerAliveAndActive` enforced across all pickups, drops, transfers, container/window interactions, and dead-player respawn synchronization.
- **Functional Testing HUD (`src/client/HUDController.client.luau`)**: Reuses existing HUD layout and adds a toggleable `[I]` / container-prompt Storage & Reservations drawer exposing backpack items (`Drop 1`, `Dep 1`, `Use`, `Give 1`), 6 container tabs (`Take 1`, `Move 1`, `Consume 1`), derived Available vs Reserved category totals, and reservation test controls (`Reserve 1 Material`, `Reserve Tool + 1 Wood`, `Release`, `Commit`).

## Verification & test results
- **Automated Luau logic tests (Lune 0.11.2)**: `lune run tests/run_tests.luau` — **9 passed, 0 failed** (covers all 6 categories, backpack stacking/capacity/drop/re-pickup/capacity upgrade, container restrictions & derived totals, partial/inter-container/player-to-player transfers & atomic failure, portion-preserving consumption, reservations with reusable vs consumable commit, concurrent 2-player access, and 0.1.0 survival/phase regressions).
- **Luau syntax compilation**: All 9 `.luau` files compiled cleanly with `luau.compile`.
- **Rojo build (Rojo 7.7.1)**: `rojo build default.project.json -o build/resource-management.rbxl` succeeded cleanly (`62,209` bytes).
- **Roblox Studio single-client playtest (live via Roblox Studio MCP)**:
  - Loaded all 0.2.0 scripts into open place `JustAnotherAIRobloxGame` (`placeId: 91910920978801`).
  - Verified **zero game script errors** in Studio Output.
  - Verified `VerticalSliceWorld` spawned `DayZero_Supermarket` (**24** pickups across all 6 categories), `DroppedItems` folder, and `DayOne_Shelter` with **6/6** logical containers.
  - Verified transition to `DAY 1 — SHELTER` and rendered the 0.2.0 `StorageManagementPanel` + `SHELTER STOCK (AVAIL / RES)` HUD cleanly (screenshot captured).
- **Multi-client Studio test (2 live clients)**: **Not executed** in Studio Local Server (covered via automated 2-player concurrency tests in `tests/run_tests.luau`; live 2-client Studio test recommended before release).

## Important technical decisions
- **Unified container/backpack entry model with `TopPortions`**: Multi-portion items track remaining portions on the top item of a stack (`TopPortions`), preventing slot-overflow edge cases when opening an item in a full container while preserving exact portions across transfers and drops.
- **Reservations by `(ContainerId, EntryId)` allocation**: Items stay in their containers as the single source of truth; reservations lock quantities in place and `CommitReservation` consumes only `Reusable == false` allocations so future construction/repair tasks can require tools without destroying them.
- **No premature 0.3.0+ mechanics**: Refrigerator has no power/spoilage; tools/weapons have no durability/combat; construction recipes and trading UI are deferred to their proper milestones.

## Known limitations / remaining items
- Live 2-client Roblox Studio Local Server playtest (for Player -> Player `Give 1` and concurrent container access in live UI) should be run manually by the owner.
- Changes synced to the open Studio place (`JustAnotherAIRobloxGame`) are local in Studio until the owner saves/publishes to Roblox.
- Visual polish, final low-poly container/item meshes, and final UI design remain out of scope (handled separately by Claude/Astra/owner).

## Readiness for 0.3.0 — Shelter Management
- **Yes — 0.3.0 Shelter Management can safely build directly upon 0.2.0**: Shelter rooms, maintenance, storage placement/capacity management, and future repair/barricade tasks can directly query `ItemCatalog` tags, `InventoryLogic.CheckRequirements`, `ReserveResources`, `CommitReservation`, and `GetShelterOverview` without reworking storage.

## Next step
Owner reviews and approves PR #1 (`phase/0.1.0-vertical-slice`) and the stacked PR for `phase/0.2.0-resource-management`, optionally runs a 2-player Studio Local Server check, and approves merging before starting **0.3.0 — Shelter Management**.
