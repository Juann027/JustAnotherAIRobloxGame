# Status and handoff

## Current milestone
- **0.3.0 — Shelter Management**: Implemented on branch `phase/0.3.0-shelter-management` (stacked on unmerged PR #2 `phase/0.2.0-resource-management`).
- Established lightweight project-specific skills in `.agents/skills/` (`game-pipeline`, `survival-economy`, `roblox-systems`, `shelter-design`, `playtest-qa`) and updated `AGENTS.md` as the skill router.
- Built and ran `simulations/survival_economy.py` against actual `src/` values and documented findings in `docs/ECONOMY.md`.

## Implemented features (0.3.0)
- **Shelter Registry & Orthogonal Room State (`src/shared/ShelterLogic.luau`, `src/shared/Config.luau`)**:
  - Server-authoritative shelter model (`suburban_house_01`) with stable IDs for rooms (`living_room`, `kitchen`, `bedroom`, `blocked_room`), windows, doors, containers, and upgrades.
  - Orthogonal room state: `IsUnlocked`, `Condition` (`Intact` | `Damaged` | `Unusable`), `IsExposed` (derived from `MatchStateLogic.Windows` as single source of truth), and derived `IsRoomFunctionallyAvailable`.
  - Room functions: Living Room (`shelter_management`, `host_controls`, `tool_storage`), Kitchen (`food_storage`, `water_storage`, `refrigerator`, `rationing`), Bedroom (`occupancy`, `resting_future`, `weapon_storage`), Blocked Room (`expansion_capacity`, `future_workspace`).
- **Room-Gated Storage & Reservation Policy (`src/shared/InventoryLogic.luau`, `src/server/GameManager.server.luau`)**:
  - Every shelter container is bound to a `RoomId` (`general_crate`, `food_cabinet`, `water_container`, `refrigerator` -> `kitchen`; `tool_storage` -> `living_room`; `weapon_storage` -> `bedroom`).
  - Unavailable/locked rooms block container access, prompts, rationing, and resource queries without deleting stored items.
  - Derived `GetShelterOverview()` reports `TotalByCategory`, `AccessibleByCategory`, `ReservedByCategory`, and `InaccessibleByCategory`.
  - Deterministic reservation commit policy: `CommitReservation` rejects cleanly without destroying items if an allocated container becomes inaccessible.
  - `SetContainerCapacity` preserves all existing items (capacity reductions never destroy overflow items).
- **Occupancy & NPC Capacity API (`ShelterLogic.GetOccupancySummary`)**:
  - Solo starts with `1` companion NPC (`SoloCompanionAllowance = 1`, no expansion required); multiplayer starts with `0` NPCs; `+1` additional NPC per `2` qualifying unlocked rooms beyond configurable `StartingBaselineRoomsForExpansion = 2` (unlocking `blocked_room` immediately grants `+1` additional NPC capacity). Ready for `0.4.0 Survivors & Labor`.
- **Host Authority & Succession**:
  - Deterministic host assignment (first joined player) and deterministic succession on host disconnect. Only the host may execute structural upgrades.
- **Data-Driven Shelter Upgrades (`general_storage_expansion`, `blocked_room_unlock`)**:
  - Server-defined requirements validated against `simulations/survival_economy.py` and executed via `InventoryLogic` reservations.
  - `general_storage_expansion` (Lv1: `1 wood_planks + 1 nails_box + 1 reusable tool`; Lv2: `2 wood_planks + 1 metal_scrap + 1 nails_box + 1 reusable tool`) consumes materials, preserves the reusable tool, and expands `general_crate` by `+4` slots per level (`16 -> 20 -> 24`).
  - `blocked_room_unlock` (`2 wood_planks + 1 metal_scrap + 1 reusable tool`) clears the barricade physically (`WorldBuilder.ApplyBlockedRoomVisual`) and unlocks `blocked_room`.
- **Maintenance & Security Fixes**:
  - Authorized condition transitions (`Intact`/`Damaged`/`Unusable`) and repair requirement queries (`GetRoomRepairRequirements`).
  - Restricted debug reservation remotes (`ReserveMaterialsTest`, `ReleaseReservation`, `CommitReservation`) to authorized devs only; production upgrades use server-defined costs only.
  - Enforced consistent container proximity + room availability validation in `consumeSpecificEntry` and container actions, plus per-player rate limiting (`RemoteRateLimitSeconds = 0.15`).
- **Functional Testing HUD (`src/client/HUDController.client.luau`)**:
  - Added toggleable `[H]` `ShelterManagementPanel` showing Host, Occupancy, Rooms & Conditions (with dev condition/unlock buttons), Server-Defined Upgrades, and `Inaccessible Stock` readout in the top-right HUD.

## Verification & test results
- **Economy simulation (Python 3)**: `simulations/survival_economy.py` executed against live `src/` files — validated Day 0 Supermarket exact supply (`8F / 8W / 4 Luxury / 4 Materials / 2 Tools / 2 Weapons`), 7-day group deficits, and Day 1 achievability of `general_storage_expansion` Lv1.
- **Automated Luau logic tests (Lune 0.11.2)**: `lune run tests/run_tests.luau` — **13 passed, 0 failed** (covers orthogonal room states, night exposure gating, room-gated containers & reservation commit conservation, capacity preservation, occupancy calculations, host authority & succession, storage upgrade material consumption + tool preservation, reset, plus all 0.2.0 & 0.1.0 regressions).
- **Luau syntax compilation**: **10/10 `.luau` files compiled cleanly**.
- **Rojo build (Rojo 7.7.1)**: `rojo build default.project.json -o build/shelter-management.rbxl` — **succeeded (`75,966` bytes)**.
- **Live Roblox Studio single-client acceptance test (via MCP)**:
  - Loaded all 0.3.0 scripts into open place `JustAnotherAIRobloxGame` (`placeId: 91910920978801`), started Play mode, and verified **zero game script errors**.
  - Exercised end-to-end live flow through real ProximityPrompts & remotes: collected `4` items (`wood_planks`, `nails_box`, `toolbox`, `canned_beans`), skipped to Shelter, deposited into `tool_storage` and `food_cabinet`, applied `general_storage_expansion` Lv1 (`general_crate` capacity `16 -> 20`, Materials `2 -> 0`, Tools `1 -> 1`), set Kitchen to `Unusable` (`InaccFood = 1`, `AccFood = 0`, `ContainerPrompt.Enabled = false`), restored Kitchen to `Intact` (`AccFood = 1`, zero items lost), captured live screenshot of `ShelterManagementPanel`, and verified `RequestRestart` reset Phase to `DayZero` and `general_crate.Capacity` back to `16`.
- **Live 2-client Studio Local Server test**: **Not executed** (Roblox Studio MCP supports single-client Play mode only; 2-player concurrency, non-host rejection, and host succession are verified in automated Lune tests).

## Remaining limitations
- Live 2-client Roblox Studio Local Server playtest (multi-client host authority, host disconnect succession, and concurrent shelter/container UI) should be run manually by the owner.
- Changes synced to the open Studio place (`JustAnotherAIRobloxGame`) remain local in Studio until the owner saves/publishes to Roblox.
- Provisional immediate completion of `general_storage_expansion` will integrate with Energy/labor in `0.4.0`–`0.5.0`.

## Dependencies satisfied for 0.4.0 — Survivors & Labor
- **Satisfied**: `ShelterLogic.GetOccupancySummary` provides human count, solo companion allowance, qualifying unlocked rooms, and additional NPC capacity; room functions (`living_room`, `kitchen`, `bedroom`, `blocked_room`), orthogonal room availability, `ItemCatalog` tags, and `InventoryLogic` reservations are all live and tested.

## Next step
Owner reviews and approves PR #1 (`0.1.0`), PR #2 (`0.2.0`), and PR #3 (`0.3.0`), optionally runs a 2-client Studio Local Server test, and approves merging before starting **0.4.0 — Survivors & Labor**.
