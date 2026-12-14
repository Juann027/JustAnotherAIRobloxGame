# Status and handoff

## Current milestone
- **0.1.0 — First playable vertical slice**: Implemented on branch `phase/0.1.0-vertical-slice` (**not yet playtested in Roblox Studio** — Studio is unavailable in the Linux execution environment).

## Implemented features
- **Source-of-truth workflow**: Rojo 7.x (`default.project.json`) mapping `src/shared` -> `ReplicatedStorage/Shared`, `src/server` -> `ServerScriptService/Server`, and `src/client` -> `StarterPlayerScripts/Client`.
- **Day Zero — Supermarket (`WorldBuilder.luau`)**: Graybox supermarket with entrance/spawn area (`SpawnLocation`), checkout counters, 4 navigable shelf rows, and 24 physical `ProximityPrompt` pickups predominantly stocked with Food and Water (`canned_beans`, `canned_soup`, `emergency_ration`, `water_bottle`, `water_gallon`, `chocolate_bar`, `toolbox`, `baseball_bat`).
- **Inventory & Shelter Transfer (`InventoryLogic.luau`)**: Configurable 8-slot backpack per player, server-authoritative pickup validation, duplicate pickup prevention, and atomic deposit into the Kitchen's Shared Shelter Storage crate.
- **Shelter — Day One (`WorldBuilder.luau`)**: Graybox suburban house with Living Room, Kitchen, Bedroom, sealed/barricaded Blocked Room (0.5.0 hook), locked exterior doors, 2 interactable windows (`Open` -> `Closed` -> `Covered`), shared storage crate, and a labeled Solo Companion placeholder (hidden automatically when 2+ human players join).
- **Survival System (`SurvivalLogic.luau`)**: Independent per-survivor tracking for Health, MaxHealth, Stamina, MaxStamina, daily food/water consumption, and consecutive missed days. Manual Eat/Drink buttons in HUD; daily boundary resolves once at Sunset -> Night (-30% MaxHealth on 1st missed food day, -40% MaxStamina on 1st missed water day, death on 2 consecutive missed days in either category; consuming restores the affected cap).
- **Phase Controller & First Nighttime Horror Mechanic (`MatchStateLogic.luau`, `GameManager.server.luau`)**: Server-authoritative `DayZero` (60s) -> `Day` -> `Sunset` -> `Night` -> `MatchEnd` with dynamic lighting, configurable standard and dev-fast timers, telegraphed window threat (warning countdown, silhouette & pulsing red light outside exposed window, actionable close+cover counterplay, or blocked knocking when already covered), Victory/Defeat outcomes, and clean match restart.
- **Prototype HUD (`HUDController.client.luau`)**: Phase & timer bar, survival status & manual ration buttons, backpack slots & shelter shared stock, room exposure indicator, nighttime warning banner, contextual objective hints, toast notifications, compact dev test controls (`Fast Timers`, `Skip Phase`, `Sim Day End`, `Restart`), and Match End modal.

## Verification & test results
- **Automated Luau logic tests (Lune 0.11.2)**: `lune run tests/run_tests.luau` — **8 passed, 0 failed** (backpack capacity, duplicate/invalid pickup rejection, atomic 2-player shelter transfer, independent missed food/water penalties & cap restoration, 2nd consecutive missed-day starvation/dehydration death, full Victory flow, nighttime threat counterplay, exposed-window Defeat, and clean Reset).
- **Luau syntax compilation**: All 9 `.luau` files compiled cleanly with `luau.compile`.
- **Rojo build (Rojo 7.7.1)**: `rojo build -o build/vertical-slice.rbxl` succeeded cleanly (38 KB `.rbxl` generated).
- **Roblox Studio playtest**: **Not executed** (headless Linux environment without Roblox Studio).
- **Multi-client Studio test (2 simulated clients)**: **Not executed**.
- **Screenshots**: None captured (no Studio GUI access).

## Important implementation decisions
- **Procedural graybox geometry**: Supermarket and Shelter are built at server start by `WorldBuilder.luau` using simple `SmoothPlastic` Parts with stable `ItemId`/`AssetKey` attributes so the entire vertical slice survives a fresh Git checkout without binary `.rbxl` commits and is ready for owner low-poly mesh swaps.
- **No invented Roblox asset IDs**: `Config.Audio` provides clean sound ID hooks left intentionally empty rather than guessing unverified `rbxassetid://` values.
- **Dev testing strip**: Included a compact bottom-right dev control bar (`Fast Timers`, `Skip Phase`, `Sim Day End`, `Restart`) so the owner can rapidly test all phases and the 2nd missed-day death rule in Studio.

## Known limitations / unverified items
- Visual proportions, camera feel, lighting readability, `ProximityPrompt` positioning, and HUD layout on desktop/mobile need visual verification in Roblox Studio.
- Live 2-client concurrent pickup/storage/window interaction needs Studio Local Server (2 players) verification.
- No audio plays during knocking/pickups until verified sound IDs are populated in `Config.Audio`.

## How to reproduce & manually verify in Roblox Studio
1. Check out branch `phase/0.1.0-vertical-slice`.
2. Run `rojo build -o build/vertical-slice.rbxl` (or `rojo serve` and connect via the Rojo Studio plugin).
3. Open `build/vertical-slice.rbxl` in Roblox Studio and click **Play** (and later **Test -> Local Server -> 2 Players**).
4. Verify:
   - Spawn inside Supermarket; collect items with `[E]`; confirm backpack caps at 8 slots and collected items disappear without duplicating.
   - Wait for the 60s timer (or use `Fast Timers` / `Skip Phase`) to transition into the Shelter.
   - Walk to the Kitchen **Shared Storage Crate** and press `[E]` to deposit supplies; verify HUD shelter stock updates accurately.
   - Use **Eat Food (1)** and **Drink Water (1)** in the left HUD panel (or skip eating/drinking and use `Sim Day End` twice to verify -30% Max HP / -40% Max Stamina and 2nd-day death).
   - Interact with Living Room and Bedroom windows (`Open` -> `Closed` -> `Covered`).
   - Test both Night outcomes: (a) leave a window exposed, observe the silhouette/red light/warning banner, and either cover it in time to repel or let the timer expire for Defeat; (b) cover both windows before Night to observe blocked knocking and survive until dawn for Victory.
   - Click **Restart Match** and verify timers, pickups, windows, shelter stock, and player state reset cleanly.

## Next step
Owner runs the manual single-client and 2-client Roblox Studio playtest, reviews/approves the PR for `phase/0.1.0-vertical-slice`, and merges into `main` before starting **0.2.0 — Seven-day survival**.
