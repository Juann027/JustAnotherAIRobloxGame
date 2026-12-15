# Status and handoff

## Current milestone
- **0.7.1 — Survival Experience Rework**: Implemented on branch `phase/0.7.1-survival-experience-rework` (stacked on unmerged PR #7 `phase/0.7.0-survival-integration`, commit `f65ca0b`).
- Reworked the foundational player experience based on the project owner's personal playtest of the 0.7.0 Survival Sandbox: mandatory host-controlled Dawn Ration Distribution, 2-portion standard Food/Water items, centralized Base Inventory (`base_storage` in `storage_room`), context-dependent Backpack vs Base Inventory with safe overflow handling, freely accessible residential exterior property (Home team preserved), grounded movement speeds (`WalkSpeed = 9.6`, `SprintSpeed = 12.65`), immediate custom-styled interactions (`HoldDuration = 0`), Door & Window locking minigame lifecycle hooks, and architectural Upgrade Camera metadata.

## Implemented systems (0.7.1)
1. **Permanent Playtest Feedback & Design Updates (`docs/PLAYTEST_FEEDBACK.md`, `docs/GAME_DESIGN.md`, `.agents/skills/*`)**:
   - Recorded all High, Medium, and Low priority owner feedback, the permanent **Active Nighttime Vigilance** design direction, owner Blender asset batches (A06 complete; preserve `AssetKey`s), and explicitly marked 11-day Episode I, 21-day Episode II, and Endless Mode as unapproved proposals under consideration.
2. **Property Access & Exploration Boundaries (`src/server/WorldBuilder.luau`, `src/shared/Config.luau`)**:
   - Replaced sealed exterior doors with interactive openable `FrontExteriorDoor` (`front_door`) and `BackExteriorDoor` (`back_door`) starting Closed & Unlocked.
   - Added accessible `FrontPorch`, `FrontLawn`, `Backyard`, unobstructed exterior `garden_area` / `water_collection_area`, low gapped `PerimeterFence_*` segments (`SupernaturalProof = false`), and a designated `ExpeditionDepartureGate` at the south property edge.
   - Leaving the house interior keeps the player on `Team = "Home"` without triggering expedition attendance, Energy cost, or teleports.
3. **Grounded Movement Speed (`src/shared/Config.luau`, `src/server/GameManager.server.luau`)**:
   - Updated configurable `Config.Stamina.WalkSpeed = 9.6` (-40% from 16) and `Config.Stamina.SprintSpeed = 12.65` (-45% from 23), preserving stamina drain, recovery, exhaustion lock, and dehydration cap.
   - Traversal note: feels grounded in the current graybox; revisit once Claude/Astra's larger three-floor house is built.
4. **Centralized Base Inventory & Context-Dependent Backpack (`src/shared/Config.luau`, `src/shared/InventoryLogic.luau`, `src/server/GameManager.server.luau`)**:
   - Consolidated gameplay-facing storage to ONE centralized `base_storage` (`48` starting slots) in dedicated `storage_room` (Ground Floor, starts unlocked).
   - Preserved item identities, stack quantities, remaining portions, reservations, reusable tools, capacity limits, server validation, and existing `InventoryLogic` APIs.
   - Migrated all room storage upgrades (`pantry`, `garage`, `kitchen`, `living_room`, `bedroom`, `materials_storage`, `water_reservoir`, `general_storage_expansion`) to expand `base_storage` capacity.
   - Physical `Prop_Refrigerator` carries `RequiresElectricity = true`, `RefrigerationActive = false` and opens ordinary shared `base_storage` while electricity is unavailable.
   - Added `InventoryLogic.TransferAllBackpackToBaseWithOverflow`: Day 0 arrival and expedition returns automatically transfer collected backpack supplies into `base_storage`, safely keeping any overflow in the player's backpack (zero loss or duplication). Exposed `InventoryContext = "DayZero" | "ShelterBase" | "Expedition"` in `StateSync`.
5. **Mandatory Dawn Ration Distribution (`src/shared/RationLogic.luau`, `src/shared/MatchStateLogic.luau`, `src/server/GameManager.server.luau`, `src/client/HUDController.client.luau`)**:
   - Added `DawnRation` phase at the start of every day (including Day 1), replacing dusk auto-rationing and removing ordinary manual Eat/Drink HUD actions & backpack consumption bypasses.
   - Host assigns Food and Water independently per eligible survivor (or uses `SuggestAll` greedy deprived-first helper) and confirms atomically; non-host clients view the live draft.
   - Resolves daily survival consequences **strictly once** per day, then renews daily labor Energy according to resulting survivor conditions.
   - Explicit eligibility: living, connected (`IsPresent`), `Home`-team survivors are eligible; Dead, Disconnected, and away Expedition survivors are ineligible and suffer normal missed-ration consequences. Normal expedition departure is blocked during `DawnRation`.
   - Host disconnect transfers control via `ShelterLogic.OnPlayerDisconnected`; configurable timeout fallback (`Config.Rationing.FallbackTimeoutSeconds = 60`, dev `20`, `FallbackPolicy = "SuggestAll"`) ensures matches never stall.
6. **Two-Person Food & Water Items (`src/shared/ItemCatalog.luau`, `src/shared/Config.luau`, `simulations/survival_economy.py`, `docs/ECONOMY.md`)**:
   - `canned_beans`, `canned_soup`, `water_bottle` = `2` portions each; `emergency_ration`, `water_gallon` = `3` portions each; produced `fresh_vegetables`, `collected_water` = `1` portion each. Unused portions are preserved.
   - Adjusted `barter_choc_food` and `barter_choc_water` to `1x` item (`2F` / `2W`) to avoid unintentionally doubling barter yields.
7. **Interaction, Door/Window & Upgrade Camera Foundations (`src/shared/DoorWindowLogic.luau`, `src/server/WorldBuilder.luau`, `src/client/HUDController.client.luau`)**:
   - All ordinary `ProximityPrompt`s use `HoldDuration = 0` and `Style = Enum.ProximityPromptStyle.Custom` with standardized attributes (`InteractionId`, `InteractionKind`, `ActionLabel`, `ObjectLabel`, `RequiresMinigame`, `CameraFocusTag`, `AssetKey`, `TargetId`).
   - Removed oversized floating `BillboardGui` labels on items/props; added minimal bottom-center prompt fallback + `Highlight` outline + `ReplicatedStorage.ClientHooks.InteractionPromptEvent`.
   - Hidden `DevTestPanel` by default (`[F8]` toggle for authorized devs).
   - `DoorWindowLogic` tracks Open/Closed, Locked/Unlocked, Condition, and Reinforcement/Barricade synced with `MatchStateLogic.Windows` and `ShelterLogic.Defenses`, with validated `Start` -> `Complete` / `Cancel` locking-minigame lifecycle (`RequestDoorWindowAction`).
   - Exposed `Shelter.Floors` (`ElevationY`, `CameraAnchorOffset`), `Shelter.PropertyBounds`, `Workspace.VerticalSliceWorld.DayOne_Shelter.RoomZones`, and per-room world `Bounds`, `NextLevelSpec.RequiredTools`, and `ActiveProject` for Claude/Astra's architectural room-selection upgrade camera.

## Verification & test results
- **Automated Luau tests (Lune 0.11.2)**: `lune run tests/run_tests.luau` — **30 passed, 0 failed** (covers all 0.1.0–0.7.0 regressions plus 5 new 0.7.1 acceptance & failure-case suites: centralized `base_storage` overflow preservation, 2-person items & unused portion preservation, Dawn Rationing authority/duplicate/insufficient/reserved/disconnect/timeout fallback, Door/Window locking minigame lifecycle, movement speeds, room camera metadata, and full 3-day Dawn Ration survival match).
- **Luau syntax compilation**: **16/16 `.luau` files compiled cleanly**.
- **Rojo build (Rojo 7.7.1)**: `rojo build default.project.json -o build/survival-experience-rework.rbxl` — **succeeded (`150,951` bytes)**.
- **Economy simulation**: Updated `simulations/survival_economy.py` (Section 9) to compute 2-portion Day 0, Abandoned Suburb, and NPC pool yields; note that `python3` was not installed in this Windows shell environment (Python calculations verified directly against live `src/` tables and documented in `docs/ECONOMY.md`).
- **Live Roblox Studio Playtest (via MCP on `build/survival-experience-rework.rbxl`)**:
  - Zero game script errors in Studio Output.
  - Verified Day 0 (`WalkSpeed = 9.60`, `DevHidden = true`, `24/24` Custom `HoldDuration = 0` prompts, `InventoryContext = DayZero`).
  - Verified Day 0 -> Day 1 `DawnRation` transition (`RationModalVisible = true`, backpack auto-transferred to `base_storage`, `InventoryContext = ShelterBase`), confirmed Day 1 rations, verified manual `RequestConsume` bypass rejected.
  - Verified walking out onto `FrontLawn` and `Backyard` keeps `IsLocalOnExpedition = false` (`Home` team preserved).
  - Verified Expedition departure (`InventoryContext = Expedition`), scavenging `9` real pickups at Abandoned Suburb (`BPBefore = 7` -> `BPAfter = 0` auto-transferred to `base_storage` with `7F / 7W` available), completing `Base Storage Expansion` Lv1 (`48 -> 56` slots), locking `front_door` via `RequestDoorWindowAction` `Start` -> `Complete`, and completing natural Day 2 & Day 3 Dawn Rations -> **Legitimate 3-Day Victory** (`Outcome = Victory`, `Day = 3/3`, `RemFood = 3`, `RemWater = 3`).
- **Live 2-client Studio Local Server test**: **Not executed** — Roblox Studio MCP supports single-client Play mode only. Automated 2-player concurrency and non-host ration rejection tests passed in Lune.

## Technical Handoff for Claude & Astra
1. **Custom Interaction Prompts & Highlighting**:
   - Listen to `ReplicatedStorage.ClientHooks.InteractionPromptEvent.Event(state: "Shown" | "Hidden", info)`.
   - `info` provides `Prompt`, `InteractionId`, `InteractionKind`, `ActionLabel`, `ObjectLabel`, `RequiresMinigame`, `CameraFocusTag`, and `TargetInstance`.
   - Replace `CustomPromptFallback` and `InteractableHighlight` in `HUDController.client.luau` with animated prompts, gamepad/mobile glyphs, click feedback, and camera transitions.
2. **Door & Window Locking Minigames**:
   - Read live state from `StateSync.DoorWindow.Doors` and `StateSync.DoorWindow.Windows`.
   - Drive short locking minigames via `ReplicatedStorage.Remotes.RequestDoorWindowAction`:
     - `{ Action = "Start", TargetType = "Door" | "Window", TargetId = id, LockAction = "Lock" | "Unlock" | "Cover" | "Uncover" }`
     - `{ Action = "Complete", TargetType = ..., TargetId = ..., Success = true | false }`
     - `{ Action = "Cancel", TargetType = ..., TargetId = ... }`
3. **Architectural Shelter Upgrade Camera UI**:
   - Read floors from `StateSync.Shelter.Floors` (`Id`, `DisplayName`, `ElevationY`, `CameraAnchorOffset`) and rooms from `StateSync.Shelter.Rooms` (`Id`, `FloorId`, `Bounds`, `GeometryZoneName`, `Level`, `MaxLevel`, `Condition`, `IsAvailable`, `NextLevelSpec`, `ActiveProject`).
   - Raycast/highlight selectable volumes in `Workspace.VerticalSliceWorld.DayOne_Shelter.RoomZones` (each tagged with `RoomId`, `FloorId`, `RoomType`, `DisplayName`).
   - Dispatch actions via `RequestShelterAction` (`StartProject`, `ContributeProject`, `CancelProject`, `ApplyMaintenance`).
4. **Dawn Ration Distribution UI**:
   - Shown automatically when `StateSync.Phase == "DawnRation"` and `StateSync.DawnRation.Active == true`.
   - Read `StateSync.DawnRation` (`AvailableFood`, `AvailableWater`, `ProjectedFood`, `ProjectedWater`, `RemainingFood`, `RemainingWater`, `Survivors`) and `StateSync.Shelter.IsHost`.
   - Dispatch host actions via `RequestRationAction` (`UpdateDraft`, `SuggestAll`, `Confirm`).
5. **Stable Keys**: Do NOT rename `AssetKey`, `ItemId`, `RoomId`, `FloorId`, `DoorId`, `WindowId`, `ContainerId` (`base_storage`), or `InteractionId` values so owner Blender asset batches (A01–A06+) drop in seamlessly.

## Remaining blockers & next step
- Manual 2-client Studio Local Server playtest by owner (MCP single-client limitation).
- `python3` was unavailable in this shell to execute `simulations/survival_economy.py` directly (updated script is ready to run whenever Python 3 is available).
- **Next step**: Owner reviews PR #8 (`phase/0.7.1-survival-experience-rework` stacked on PR #7) and approves merging before Claude/Astra visual/UI integration and Phase II (`0.8.x` — Psychological Horror & Active Nighttime Vigilance).
