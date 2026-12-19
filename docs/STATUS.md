# Status and handoff

## Current milestone — 0.8.0 Basic lobby

Branch `phase/0.8.0-lobby`, stacked on `phase/0.7.5-dev-mode` (`4d5323f`), draft PR against it. Decision [D-005](knowledge/decisions/D-005-lobby.md); audit [2026-12-18-0.8.0-lobby](knowledge/audit-log/2026-12-18-0.8.0-lobby.md). No economy change, no purchase, no upload, no place created or published.

**Done.**
- Lobby place, separate Rojo project `lobby.project.json` (`src/lobby/shared`, `server`, `client`; no match code): plain hub (floor, walls, spawn) and 9 pads (3 Solo, 3 Duo, 3 Squad) with a counter over each.
- `src/lobby/shared/LobbyQueue.luau` (pure): join/leave, one room per player, full → 5 s countdown, Start by the first in queue, leaving cancels, launch, failed launch returns the same members, lone failure released.
- `LobbyServer`: position polling every 0.25 s, notices, `TeleportAsync` + `ReservedServerId` (new GUID) + TeleportData `{source, mode, ticket}`, 3 attempts, `TeleportInitFailed` retries. `LobbyClient`: room panel, Start button (leader only), countdown, notices.
- Match: `src/shared/MatchRoster.luau` (pure) + `GameManager` entry: lobby group from `GetJoinData()` (Members + TeleportData), others refused; Day 0 waits for the group (`Config.Lobby.GroupWaitSeconds = 20`); Studio without lobby data unchanged.

**Evidence.** Automated: Lune 65/65 (6 new; one 0.7.5 test fixed for CRLF checkouts), `luau.compile` 49 files, both `rojo build` ok. Live, lobby place, 3 clients: counters equal on all clients, step on/off, Start only by the leader, countdown, cancel on leave, full-room refusal, automatic countdown on full Duo and Solo, expected teleport failure (`Invalid placeId`, MatchPlaceId 0) returning each room with its members and a notice. Live, match place, 1 client: admitted without lobby data, clock runs, 0 diagnostics findings, Solo lock with companion.

**Not verified.** Real teleport and match-side group admission (needs both places in one universe), `TeleportInitFailed` retries, 20–30 players, touch/gamepad.

**Owner actions (not done, need OK).** In the game's universe: create the Lobby place and the Match place (or use the existing start place for one of them), make Lobby the start place, set MaxPlayers (Lobby ~30, Match 4), Access Control for Places = "Secure within universe only", then put the Match place id in `LobbyConfig.MatchPlaceId`. Without that the lobby cannot send anyone. Note: once the Match code runs outside Studio it refuses anyone who did not come from the lobby.

**Next step.** Owner review of the draft PR and the place setup above; then a real teleport test (Studio Test on the Lobby place of that universe).

## Previous milestone — 0.7.5 Dev mode (testing tool)


Branch `phase/0.7.5-dev-mode`, stacked on `phase/0.7.4c-texture-batch2` (`2faacb4`), draft PR against it. Owner-authorized testing tool, not a mechanic: no economy change, no phase duration change, no new rule, no upload, no merge, no publish. Reference for every command and MCP example: [DEV_MODE](DEV_MODE.md); decision [D-004](knowledge/decisions/D-004-dev-mode.md).

**Done.**
- `src/server/DevCommands.luau` (server API, Output log `[DevMode]`, `Bridge` BindableFunction so an MCP/command-bar `require` reaches the running game) and `src/server/DevCommandsCore.luau` (pure, Lune-tested): Pause/Resume, SetTimeScale (0–10x), GoTo day+phase (optionally after Restart), SaveState/LoadState/DeleteState/ListStates (server memory, 8 slots), GiveItem (catalog, capacity, all or nothing), GiveEnergy (up to today's max), Status, Fingerprint (hash of every match state).
- `GameManager`: the clock part of the Heartbeat is now `advanceMatchClock(dt)` (NPC expeditions, phase/ration timers, every phase change); the Heartbeat calls it with `dt * speed`, GoTo calls it in 1 s steps. New remote `RequestDevCommand`; state payload carries `DevTimeScale`. Load rebuilds shelves, expedition site, floor items, lighting, doors/windows, NPCs, character positions and host from the restored state.
- `InventoryLogic.AddItemToBackpack` (dev only, same capacity check as a pickup). `Config.DevMode` (Studio only; `AllowOutsideStudio = false`).
- Dossier Dev page (F8): Pause/Resume, speed tabs, four jump buttons, Save/Load A and B, +1 Energy.

**Evidence — automated.** Lune 59/59: 5 new tests (gate in and out of Studio and for non-authorized players; pause/speed on the real phase clock and that the Heartbeat scales the whole clock; GoTo Day 3 Night through every dawn with the real modules: rations resolved by the fallback, production and Energy renewed each dawn, food eaten, simulated time equal to the sum of the normal phase durations; save/load identical twice, no duplicated items, live tables kept; give items within backpack/storage limits and Energy cap). The INC-15 test now counts 3 `ProxyVisibility` call sites (collect, restart, dev load). `luau.compile` 44 files, `rojo build` ok, `map/` unchanged.

**Evidence — live in Studio** (`build/dev_mode2.rbxl`, MCP, captures in `docs/screenshots/0.7.5-dev-mode/`):
- Single client, via the MCP API: Pause held 51.65 s for 3 s; 1x ran 2 s in 2 s; 10x ran 20 s in 2 s. GoTo(3, "Night") from Day 0: 811 s of match time in 0.03 s; the HUD showed Day 03 Night and HP 70/70 (missed food on the way, by the rules); GoTo backwards refused. GiveItem into a full backpack refused ("Backpack is full"). Save at Day 2 Day → fingerprint `af34f5a0`; after more items and a jump to Day 3 Night `055ddb60`; Load → `af34f5a0`, Load again → `af34f5a0`; the client showed Day 02 Day 02:30 paused.
- Dev page: Resume and 5x clicked in the page reached the server through the remote (logged as the player's name).
- Two clients (Studio Local Server, `ExecuteMultiplayerTestAsync(2, {})`): GoTo with Restart, items into storage, GoTo Day 2 Day, Save, more items, GoTo Day 2 Night, Load: server fingerprint equal to the saved one; both clients' last `StateSync` showed Day 2 Day 150 s, the same storage counts (the planks given after the save gone), Energy 4/4 for both, host Player1.
- On the way, a jump with food only in backpacks after Day 1 ended the match (two days without rations), as the rules say; GoTo stopped and said why.

**Not verified.** The refusals outside Studio and for a non-authorized player live (in Studio every player is authorized; covered by Lune). Save/load with an item dropped on the floor and with a human on an expedition (code path written, not exercised live). Real gamepad/touch on the Dev page.

**Found, not fixed.** Studio tries to upload TexturePacks when the place loads (six 429 failures in Output) — [INC-16](knowledge/incidents/INC-2026-12-18-16-studio-texturepack-uploads.md). The Dossier closes after any Dev page button (older buttons too).

**Next step.** Owner review of the draft PR. Use dev mode for the next live tests (see AGENTS.md).

## Previous milestone — 0.7.4c Texture batch 2 (whole map)

Branch `phase/0.7.4c-texture-batch2`, stacked on PR #13 (`phase/0.7.4b-texture-pilot`). Visual only, owner-approved: no economy change, no new mechanic, no upload, no merge, no publish. The owner imported the 22 batch 2 images (Asset Manager); their ids were checked in Studio (`MarketplaceService:GetProductInfo`: each id is an Image on the owner's account, named exactly like its file).

**Done.**
- 10 colour-only `MaterialVariant`s (`assets/roblox/MaterialService/Owner*.model.json`, synced by Rojo), applied by name and material with `Kit.dressSurfaces` at the end of each map module:
  - Shelter: linoleum (kitchen, nook, pantry floors), peeling paint (all interior walls and the inner face of the exterior walls; the living room keeps its wallpaper), stained ceiling (slab undersides, garage, fallen board), painted block (basement walls), weathered siding (a thin outer skin on the four exterior walls, plus gables, garage and the neighbours), plywood (boarded windows), roof shingles.
  - Supermarket: painted block (all walls, inside and out, and the stockroom wall), drop-ceiling tiles.
  - Both: rusty metal (every CorrodedMetal part), cardboard (every box).
  - Removed by owner decision (2026-12-17, after seeing it): cracked asphalt (parking lot, street) and the dead-grass yard. The outdoor ground keeps the engine materials; the two ids stay registered, unused.
  - Doors, gameplay windows and room barriers are skipped.
- 66 decal cards (inert): aisle signs over the aisles with the same goods (canned 3, snacks 2, beverages 1, household 4; the soup and water aisles keep only a bare wire) and the AISLE 5 · PHARMACY sign at the pharmacy, two-sided and partly self-lit (`lightInfluence` 0.55, as plain decals they were near black); 48 price strips on the gondola shelf edges; missing posters (two inside the store entrance, one on the shelter porch); handprints on three storefront panes; DO NOT OPEN on the jammed entrance door (inside) and beside the barricaded dining room; muddy footprints from the front door down the hall.
- Supermarket shelf lighting (owner request: horror, but lit where the player searches). Seen live: the ceiling grid of tubes lit the floor between the aisles while the shelf faces stayed dark, and the stockroom (7 of the 24 items) was near black. Added 24 tubes hung low over the middle of the six aisles (one in four dead, 18 lit), each a SpotLight pointing down at 150° that reaches both shelf faces and leaves the ceiling dark (a PointLight was tried first: it lit the whole ceiling and lost the mood), and 4 small warm work bulbs with shadows over the stockroom loot piles only. Corners, back walls and the rest of the stockroom stay dark. Captures `light_1_before_*`, `light_2_pointlight_rejected_*`, `light_3_final_*`. Same session, new lights on/off: 60 FPS in the aisle, entrance and stockroom views, worst frame 18.5–19.5 ms both ways (Studio caps at 60).
- The tubes carry a `Flicker` attribute since 0.7.2, but no script animates it: nothing flickers today.
- Exterior walls were one part seen from both sides, so the siding showed inside the kitchen and hall (seen live). Fixed with the outer skin (no collision, no query) and paint on the wall itself.

**Evidence — live in Studio** (`build/texture_batch2.rbxl`, Play, client view; captures in `docs/screenshots/0.7.4c/`): every material and decal above was seen on screen. Linoleum, stained ceiling, painted block, siding, roof, ceiling tiles, price strip, posters, handprints, footprints, sign (after the light fix), spray (after two moves: the loading dock shutter was hidden by the pallet rack, the stockroom doorway by the EXIT sign and darkness). Frame rate, same session and camera, textures on/off (400 parts with a variant, 70 images): 60 FPS in all four views (store entrance, aisle, shelter front, hall), worst frame 18–19 ms both ways. Studio caps at 60, so this shows no visible drop, not the real cost.

**Evidence — automated.** Lune 52/52 (new test: variant files match `TextureAssets.ColorOnly`, all 10 variants and every decal id (except the rejected tape) used, doors/windows/barriers untouched, the outdoor ground has no variant, and collision and focus-ray geometry identical to the map built without textures); `luau.compile` 41 files, 0 failures; `tools/build_map.luau` (3271 parts); `rojo build` ok.

**Not verified.** Multi-client; the real frame-rate cost (Studio caps at 60); handprints from outside the store (a card behind semi-transparent glass is not drawn); the stockroom (too dark to judge without a light).

**Map file at commit (2026-12-18).** The uncommitted `map/AuthoredMap.rbxm` was older than the map modules: it still had the two missing posters and the DO NOT OPEN spray inside the store and the grey `RottenProduce`. The modules and the decal test no longer place those (store: no poster, no spray; produce tables are coloured `Produce`). The committed `.rbxm` is regenerated from the modules (`tools/build_map.luau`, 3324 parts, 77 lights, same bytes on a second run). The poster and spray lines above describe the earlier live pass.

**Found, not fixed (pre-existing, 0.7.4a).** Three owner models have a texture Studio cannot load ("No asset content representation found"): `A01_03_CannedSoup`, `A03_02_Hammer`, `A03_10_Rope`. Fixing needs a re-import of those three (an upload to the owner's account).

**Next step.** See "What is missing" in [NEXT_ASSETS](assets/NEXT_ASSETS.md#o-que-falta-depois-do-lote-2-2026-12-17).

### Handoff (how this work is run)
- PRs: #12 (`phase/0.7.4a-asset-infrastructure`, draft), #13 (`phase/0.7.4b-texture-pilot`, draft, stacked on #12); 0.7.4c has no PR yet. Never merge, never touch `main`, never publish; owner approval first.
- Tools (Rokit has no manifest here; call them by path): Rojo 7.7.1 `~/.rokit/tool-storage/rojo-rbx/rojo/7.7.1/rojo.exe`, Lune 0.11.2 `~/.rokit/tool-storage/lune-org/lune/0.11.2/lune.exe`, Blender 5.2 `C:/Program Files/Blender Foundation/Blender 5.2/blender.exe` (headless, numpy).
- Checks: `lune run tests/run_tests.luau` (52 pass), `lune run tools/compile_all.luau .`, `lune run tools/build_map.luau` (regenerates `map/AuthoredMap.rbxm` after any map module change), `rojo build default.project.json -o build/<name>.rbxl`.
- Live check without the Rojo plugin: build the place, then in Studio (MCP) `save_place` → `close_place` → rebuild (saving overwrites the file) → `list_roblox_studios` (the id changes) → `open_place` → `start_stop_play`. Wait ~12 s before captures: images (the CRT screen) appear a few seconds after load.
- Living room camera: world = local + 260 in Z. Wide view from (-10, 8, 264) toward (-26, 4.5, 280); TV/window from (-20, 7, 276) toward (-20, 7.5, 284).
- Images: only the Asset Manager importer gives ids that render; `ContentProvider:PreloadAsync` reports Failure even for good images, so judge on screen.
- Live place for this batch: `build/texture_batch2.rbxl`. Store camera: aisle 2 sign from (-22, 9, 34) toward (-22, 12.5, 21); entrance spray from (0, 6, 70) toward (-5, 6, 84). Shelter hall from (0, 7, 283) toward (0, 1.5, 268).

## Previous milestone — 0.7.4b Texture pilot (living room)

Branch `phase/0.7.4b-texture-pilot`, stacked on PR #12 (`phase/0.7.4a-asset-infrastructure`, `c75c2dd`). Visual only, owner-approved pilot: no economy change, no new mechanic, no merge, no publish. Textures were generated by the owner outside the repository; the models were not changed.

**Done.**
- 13 processed images (`assets/textures/pilot/`) imported by the owner through Studio's Asset Manager; ids in `src/shared/Assets/TextureAssets.luau`. The first 13 uploads, through the Assistant's image upload, never rendered and are unused (see [ASSET_IMPORT](ASSET_IMPORT.md#textures-074b-living-room-pilot)).
- Three `MaterialVariant`s in `MaterialService` (synced by Rojo): old wallpaper (Plaster), worn wood floor (WoodPlanks), painted wood (Wood).
- Living room: a thin wallpaper lining on its four walls (no collision, no query), worn wood floor, painted door casings and window frame; emergency notice on the hall wall, water stain on the ceiling. Tape crosses on the window were tried and removed by owner decision (2026-12-17: the XX looked wrong); the tape image stays imported, unused.
- The CRT faced the wall since 0.7.4a; a per-model front correction in `AssetRegistry` fixes it, and its screen shows the emergency broadcast with a faint glow ([INC-14](knowledge/incidents/INC-2026-12-16-14-crt-faces-wall.md)).
- The "window covered" decal was not used: the only living room window is a gameplay window (open, close, barricade).

**Evidence — live in Studio** (local place built from the branch, `build/texture_pilot.rbxl`, Play, client view; captures in `docs/screenshots/0.7.4b/`): wallpaper, floor, trim, notice, water stain and broadcast render; the CRT faces the room; the window is plain glass again (`after_window_no_tape.jpg`).

**Evidence — automated.** Lune 51/51 (one new test: variant files match `TextureAssets`, every variant used in the map exists, lining and decal cards are inert, no tape on the window, CRT correction); `luau.compile` 40 files, 0 failures; `rojo build` ok.

**Not verified.** Frame rate with the textures (three materials, not measured); multi-client.

**Limitations.** Wood floor and metal shelf sources came from compressed WebP copies. The texture source pack is kept locally only (`assets/source/textures/`, ignored by Git).

**Owner feedback (2026-12-17).** Liked the living room; rejected the XX tape on the window (removed). Agreed that the map needs many more 3D models and textures: the supermarket and most of the shelter are still placeholder blocks. The measured list of the next models (A07–A10) and textures, with the GPT prompts, is [docs/assets/NEXT_ASSETS.md](assets/NEXT_ASSETS.md).

**Next step.**
1. Apply the 11 textures the owner already generated (see NEXT_ASSETS, "Já geradas"): process with `tools/textures/process_textures.py`, the owner imports them through Asset Manager → Importar, add the ids to `TextureAssets.luau`, add MaterialVariants/decals, check live, capture.
2. When the owner sends new textures (prompts in NEXT_ASSETS), same path.
3. When the owner sends A07+ FBX: same path as A01–A06 (ASSET_IMPORT.md), owner OK before the first Studio import.


## Previous milestone — 0.7.4a Owner Asset Infrastructure

Branch `phase/0.7.4a-asset-infrastructure`, stacked on PR #11 (`fix/0.7.3.1-technical-stabilization`, `88aa305`). Visual integration only: no economy change, no new mechanic, no merge, no publish. Log: [audit-log/2026-12-16-0.7.4a-asset-infrastructure](knowledge/audit-log/2026-12-16-0.7.4a-asset-infrastructure.md).

**Done (cloud, earlier commit).** The owner's 55 FBX (A01–A06) are in `assets/source/owner/`, measured into a manifest, registered and wired: collectible items (pickups, drops, expedition loot, inventory previews), supermarket shelf decor, shelter furniture, appliances and electronics, hinge and clock motion without native prompts.

**Done (Studio, 2026-12-16).** The 55 FBX were imported in Studio with the owner's OK (asset ids generated by Studio, 160 MeshParts, all textured), split into `assets/roblox/OwnerAssets/**` (55 written, 0 blocked) and checked in Play. **55 integrated.** The two tall backpacks (`A04_02_AdvancedBackpack` 1.97 studs, `A04_09_TravelerPack` 2.12) did not fit any equipment shelf (1.90); by owner decision the two equipment shelves in the shelter storage room went from 7 to 8.2 studs (2.30 per level). Per model: [OWNER_ASSET_STATUS](assets/OWNER_ASSET_STATUS.md).

**Fixes in this pass (visual and tooling only).**
- `tools/studio/stage_owner_imports.lua` moved 0 models (`Workspace` is a Model in the engine); fixed.
- `InteractionDiagnostics` listed the engine's default player scripts as 44 findings; they are now skipped (0 findings live).
- Shelf decor: the budget (1400, two rows) dressed only 99 of 430 volumes → 2900, one row. Same-named volumes shared one seed and the generator lost precision → seed includes the position, Park–Miller generator. A gap before the first product emptied short shelves → no gap before the first product. Wide products filled whole shelves → shuffled bag and clusters capped at a third of the shelf. One Lune test covers all four.

**Evidence — live in Studio** (local place built from the branch, `build/owner_synced.rbxl`, Play, client view):
- Output: `[OwnerAssets] 33 map spots dressed; 0 registered models not imported yet`, `[InteractionDiagnostics] build 0.7.4a: 0 finding(s)`.
- 55 of 55 models in the world; 428 of 430 shelf volumes dressed with 2730 models (the 2 empty ones are the 0.55-stud tops of the equipment shelves); 53–60 FPS depending on the camera view, worst frame 19.6–32.7 ms.
- Seen in captures: canned, beverages/water and snacks aisles; the taller equipment shelves (window between them unobstructed); sofa facing into the living room (`ImportFrontYawDegrees = 180` is right, no change); kitchen; TV corner.
- Furniture pivots on the floor (ground floor 1.5, upstairs 12.5; TV, radio and VHS on the rack), telephone on the wall.
- Mouse: left and right click on a supermarket pickup did not collect; E collected it ([INC-13](knowledge/incidents/INC-2026-12-16-13-mouse-collects-pickups.md)).

**Evidence — automated.** Lune 50/50; `luau.compile` 39 files, 0 failures; `rojo build` ok; `tools/build_map.luau` leaves `map/` unchanged.

### Mouse fix and live verification (2026-12-18)
Log: [audit-log/2026-12-18-0.7.4a-mouse-fix-live](knowledge/audit-log/2026-12-18-0.7.4a-mouse-fix-live.md). Owner-authorized: the mouse fix only; no other gameplay change, no economy change, no upload, no publish. The cloud place was not opened.

**Change.** Game prompts are keyed to `Config.World.NativePromptKeyboardKey = "F15"` and `NativePromptGamepadKey = "ButtonL2"` instead of `KeyCode.Unknown`. Live, the click matched the prompt's *gamepad* key `Unknown` (moving only the keyboard key did not stop it). Diagnostics and a new Lune guard keep both keys off `Unknown` ([INC-13](knowledge/incidents/INC-2026-12-16-13-mouse-collects-pickups.md)).

**Seen live (single client, `build/mousefix_after2.rbxl`).** Left and right click on a focused door, window, container, supermarket item, dropped item, expedition item and gate: nothing happened, 0 native triggers, no "native prompt trigger" in Output. E worked on each; F locked and unlocked the door and the window.

**Seen live (2 clients, `StudioTestService:ExecuteMultiplayerTestAsync`).**
- Supermarket: same 24 items and owner models on both clients; an item collected by Player1 disappeared for both.
- Test 10: a third player joining after Day 0 was removed in 1.1 s; roster and host unchanged. The refusal text was not readable (that window closes).
- Test 12: Player2 offline at dawn was "Eligible (offline)" and fed (by the timeout fallback, not a host click); People showed "Offline", "Add to crew" disabled; a crew naming Player2 was refused ("Crew refused: Player2 is offline and cannot contribute labor."), Energy unchanged.
- Level 2 shelves: forced in the test session (moved the cached `Lv2` models in; not reached through gameplay). Dining room and office personal shelves dressed with teddy bears, books, cards, cassettes and VHS, sitting on the boards.
- Inventory previews: 44×44 px 3D owner models (coffee tin, candy pack, nails, toolbox, hammer), recognisable but small; the hammer is the hardest to read.

**Automated.** Lune 51/51 (the new guard fails on the old code); `luau.compile` 39 files, 0 failures; `rojo build` ok; `tools/build_map.luau` leaves `map/` unchanged.

**Not verified.** Test 11 (same-player reconnect): Studio gives a rejoining client a new identity, which the lobby correctly refuses. Real gamepad and touch input (the MCP sends gamepad buttons as keyboard). The cloud place.

**New finding, fixed on the owner's go-ahead.** A collected expedition item's owner model stayed visible, and a match restart brought the grey placeholder back around it: the 0.6.0 hide/reset code touched only the proxy part, not the `OwnerVisual` added in 0.7.4a. `ProxyVisibility.SetShown` now handles both; a Lune test fails on the old code and passes; seen live (collected coffee tin gone; after a restart it is back as the owner model with no placeholder) ([INC-15](knowledge/incidents/INC-2026-12-18-15-expedition-item-stays-visible.md)). Lune 52/52, `luau.compile` 40 files, `rojo build` ok.

**Merged into `phase/0.7.4c-texture-batch2` (2026-12-18).** `origin/phase/0.7.4a-asset-infrastructure` (`72ecf69`: INC-13 mouse fix `90fc141`, INC-15 expedition item fix `72ecf69`) merged on top of `df0419f`; only `tests/run_tests.luau` conflicted (both sides kept). Lune 53/53, `luau.compile` 42 files, `rojo build` ok, `tools/build_map.luau` leaves `map/` unchanged. Live (Studio, local `build/0.7.4c_merge.rbxl`, single client): 63 prompts, none keyed to Unknown; left/right click on a supermarket item, the front door and an expedition coffee tin did nothing (0 native triggers); E collected / opened, F locked and unlocked the door; the collected coffee tin disappeared on server and client. Log: [audit-log/2026-12-18-0.7.4a-mouse-fix-live](knowledge/audit-log/2026-12-18-0.7.4a-mouse-fix-live.md).

**Known issues (not fixed, out of scope).**
- Pressing the reserved keys F15 or gamepad L2 fires native prompts in range; the server ignores them and the diagnostics log a line.
- Expedition pickups float about 0.5–1 stud above the floor; the loot offsets have been like that since 0.6.0.
- Inventory previews are small (44 px); the TV corner is dark.
- The owner's cloud place (91910920978801) still holds build 0.4.0, so mouse clicks there still behave as before. It was not changed or published.

**Next step.** Owner review of PR #12. Sync the cloud place to the branch only when the owner asks.

## Previous milestone — 0.7.3.1 Technical Stabilization

Branch `fix/0.7.3.1-technical-stabilization`, stacked on PR #10 (`phase/0.7.3-ui-experience`, `496d05c`). Owner-authorized fixes only. No 0.7.4 work, no new gameplay systems, no merge, no publish. Incidents, lessons and decisions: [docs/knowledge/HOME.md](knowledge/HOME.md).

### Cloud verification (no Studio)
- Lune: 45 passed, 0 failed (30 earlier + 15 for 0.7.3.1).
- luau-compile: every tracked `.luau` plus the new modules, 0 failures.
- `rojo build default.project.json`: built.
- `lune run tools/build_map.luau`: `map/AuthoredMap.rbxm` byte-identical to `496d05c`.
- `python3 simulations/survival_economy.py`: runs from the game modules; an empty data file exits with code 2. Results in [ECONOMY.md](ECONOMY.md).

### Status by category
**Fixed and verified (automated):** C3 simulator, C4 dawn overdue only, C6 lock lifecycle, C8 obsolete containers, J1–J4 window logic, S1 ration failures reported, S3/S4 composition counts Day-0 humans, lobby admission (logic), reconnect state (logic), invalid crew selections refused (logic), offline survivors listed as Offline (payload), rations for disconnected Home survivors, door reinforcement limited to physical doors, voluntary labor, `Config.Version` 0.7.3.1.

**Fixed, awaiting Studio:** M1 mouse clicks (cause still suspected), window geometry/collision/labels, C1 base storage only at home, C2 physical travel, C5 drop floor detection, C7 permissions with two clients, Day-0 disconnect and rejoin. Changed after the live pass and not yet seen live: lobby admission (refused join), Offline roster status, explicit crew refusal, offline dawn assignment reset.

**Confirmed, not fixed:** owner Blender batches A01–A06 are still unused; the game shows placeholders ([INC-12](knowledge/incidents/INC-2026-12-15-12-owner-assets-not-integrated.md), for the asset milestone). 14 room doors have no physical door ([checklist](knowledge/audit-log/2026-12-15-door-window-registration.md)).

**Suspected:** S2 partial items in barter (not reproducible with current offers; guarded by a test).

**Owner decisions applied (2026-12-16):** [D-003](knowledge/decisions/D-003-pending-owner-decisions.md). Economy values unchanged; balance recommendations not applied.

### Live Studio verification (2026-12-15, build 5f8fff6)
Tests 1–9, 12 and 13 passed in live Studio (single client and 2–4 client Local Server); results per test and findings in [the live audit](knowledge/audit-log/2026-12-15-0.7.3.1-live-studio.md). Not verified: gamepad/touch (1) and same-player reconnect (11). Test 10: the owner rejected late-arrival observers (lobby model, no joins after start, [D-003](knowledge/decisions/D-003-pending-owner-decisions.md) item 4).

### Final corrections after the live pass (2026-12-16)
Lobby admission, Offline roster, explicit crew refusal and one reconnect fix. Verified by Lune tests, compile and Rojo build only; **not verified live**. Details and remaining limitations: [the final corrections log](knowledge/audit-log/2026-12-16-0.7.3.1-final-corrections.md). The Shelter tab scrolling issue is left for the UI milestone.

### Studio acceptance (manual)
1. LMB and RMB near a door, window, pickup and container: nothing happens in the world. E and F work; gamepad X/Y and touch buttons work; the golden outline follows the target.
2. Window: E opens/closes; F locks (closes first) and unlocks after about 1.2 s; E on a locked or barricaded window is refused.
3. Build a window barricade in the Dossier: materials consumed, planks and collision appear, window closes. Remove it as host: planks go, no refund. Non-host removal is refused.
4. Base storage, production, trade and construction refused off the property and during an expedition; allowed on every floor.
5. Departure only at the gate; return only at the return point; the Dossier shows directions.
6. Drop items on the upper floor and in the basement: they land on that floor. Drop where there is no floor: refused, item kept.
7. Two clients on one door: only one lock action at a time; leaving cancels it.
8. Two clients, one overdue at dawn: only that player is moved and unloaded.
9. Non-host cannot assign NPCs, send NPC expeditions or spend another player's Energy; a non-host can still contribute their own labor to the host's project.
10. Late arrival (lobby model): start with two clients, pass Day 0, then join a third. The server removes the third with "This match has already started…"; no survivor, backpack or host change is created and the other two see no roster change. A player who joins during Day 0 plays normally. (In Studio, the removed client's window shows the disconnect message.)
11. Reconnect: a participant leaves on Day 2 and rejoins. Health, Energy, deprivation and backpack are the same as when they left; they are not a new survivor.
12. Offline ration: with one participant disconnected at dawn, the host sees them as "Eligible (offline)" and can feed them; they cannot be assigned work while away; an unfed offline survivor still misses the day. In People they stay listed as **Offline**, "Add to crew" is disabled, and a crew that names them is refused with "Crew refused: … is offline" while nobody's Energy is spent.
13. The Dossier has no door reinforcement button today; the server refuses reinforcement on any room door without a physical door (only front and back doors qualify).

## Previous milestone — 0.7.3 Survival Dossier

Branch `phase/0.7.3-ui-experience` stacks on PR #9 at `9bd280d`. Client-only changes preserve the authored map, remotes, seven-day balance and 14/19 movement. No publish or merge.

- **Play** — I or B opens supplies, R people, H rooms and production, T travel and barter. The dossier button works without a keyboard. Close with × or Backspace. Motion preference lasts for the session. F8 is restricted to authorized developers. Dawn takes priority and follows the server draft and timeout.
- **Structure** — HUDController owns one StateSync subscription, input, focus, vitals and modal lifetime. DossierViews reads snapshots and passes action payloads back. DossierUI holds tokens and components. See [.agents/skills/survival-ui](../.agents/skills/survival-ui/SKILL.md).
- **Assets** — inspected the four supplied archives. Only four default Kenney CC0 keycaps and their license are staged under `assets/prompts`. After owner-approved upload map keyboard_e/f and xbox_button_x/y to E/F/X/Y in HUDController.glyphs. Empty values use text keycaps. ItemId stamps are provisional. No uploads. StaminaFeedbackEvent remains the hook for future breathing audio.
- **Checks** — Lune 30 passed, 0 failed. Compiled 23 Luau files including tools and tests. Rojo built the default project. [18 Studio Play captures](screenshots/0.7.3/) span several passes, including interim wording.
- **Single-client MCP** — tested the desktop viewport at 1666×636. Used keyboard, pointer, Humanoid movement and camera positioning in Play. Collected water and chocolate, left one water portion after dawn, packed it and traded chocolate for beans. Returned with nails, toolbox and planks. Inspected reservations and completed storage L2 with two workers (48 → 56 slots). Tested crew assignment, sprint recovery, E/F, sunset, night, second dawn and developer restart. No game script errors observed. Studio logged unrelated plugin icon warnings.
- **Fixes during QA** — a native prompt could intercept modal clicks near a door. Suspend ProximityPromptService and the gameplay input context while open, then restore both. Retested next to a pickup and door. I needed priority over camera zoom. Post-dawn deprivation now uses consecutive missed days because consumption counters reset at resolution. NPC travel reads Survival.IsAlive.
- **Coverage limits** — iPhone 17 Pro landscape simulation covered HUD and opening an empty backpack only. No physical mobile, gamepad or live two-client validation. Non-host sync, recruitment, repairs, production and death still need live matrix coverage. No full seven-day playthrough. Existing upper hall, stairs, L2/L3 art, FBX and CI gaps remain.

### 0.7.4 handoff

Keep modal ownership in HUDController.open. It leaves the default camera in control today. Add cinematic entry and cleanup there for all close paths, including forced phase changes. Drive the floor view from Shelter.Floors, CameraAnchorOffset and selected room Bounds/GeometryZoneName. Reuse the interaction hook for locks. Verify two-client host succession and input restoration before release.

## Previous milestone — 0.7.2
- **0.7.2 — Environment, Movement & Interaction Rework**: implemented on branch `phase/0.7.2-environment-rework` (stacked on 0.7.1, commit `fec76ec`, PR #8). Not merged, not published.

## 0.7.2 — what changed
1. **Persistent authored map** — `src/server/Map/{MapKit,ShelterMap,SupermarketMap,AssembleMap}.luau` are pure Luau builders. `lune run tools/build_map.luau` writes `map/AuthoredMap.rbxm`, which Rojo maps to `Workspace.AuthoredMap`. The map survives Play, init, restart, Studio reopen and Rojo sync; `WorldBuilder.BuildAll()` no longer creates or destroys art. If the model is missing, WorldBuilder regenerates it from the same modules (warning printed). **Edit the Luau modules, never the .rbxm by hand**, then rerun the build script.
2. **Layers** — art (`Architecture`, `Furniture`, `Fixtures`, `Exterior`, `Lighting`) / gameplay anchors (`*.Gameplay`: Doors, Windows, Barriers, RoomStates, LootSlots, Spawns, NPCAnchors, StorageAnchors, Interactables) / dynamic state (`Workspace.VerticalSliceWorld`: pickups, dropped items, NPCs, RoomZones, silhouettes, expedition site).
3. **Three-floor house** — ground (living, dining = `blocked_room`, kitchen + nook, pantry, storage room with `base_storage` + 18 storage anchors, garage), upper (bedroom, office, secondary, guest), basement (materials, workshop, electrical, infirmary, water reservoir, reinforced shelter). All RoomIds/FloorIds kept; `Config.Shelter.Rooms[*].Bounds`, `Floors` and `PropertyBounds` updated to the new layout.
4. **Stairs** — real steps, slab openings, rails; walked in Play (see PLAYTEST_FEEDBACK §7).
5. **Doors/windows** — modular rigs (frame, panel, handle, lock plate, hinge pivot; window sash, latch, barricade mounts, cover planks) with `ClosedCFrame`/`OpenCFrame` attributes; doors and sashes tween.
6. **Room progression visuals** — `Gameplay/RoomStates/<roomId>/{Locked,Lv1,Lv2,Lv3,Damaged}` swapped by `WorldBuilder.SyncRoomStates` (inactive models parked in `ServerStorage.RoomStateCache`). Verified: unlocking the pantry removes its barrier and swaps Locked → Lv1, and condition Damaged adds the Damaged set.
7. **Property** — porch, front lawn, driveway, backyard, side yards, garden beds, water collection, shed, low gapped picket fences (not supernatural-proof), street, 4 neighbour silhouettes, departure gate at (0, 2.5, 78) local.
8. **Supermarket “Fairview Market”** (original) — ~5.8× floor area; checkouts, 6 aisles, produce, bakery, pharmacy, hardware & garden, dead refrigeration wall, stockroom & loading dock; 24 `LootSlot_NN` anchors with ItemId/Department.
9. **Lighting** — `Technology = Future` in the project file; `applyLightingProfile` tweens Lighting + Atmosphere + ColorCorrection + Bloom and toggles fixtures by `LightGroup` attribute (`Supermarket`, `ShelterLantern`, `DayFill`). The house has no grid power: ceiling fixtures are dead; battery lanterns light the night.
10. **Movement/Stamina** — WalkSpeed 14, SprintSpeed 19, drain 12/s, recovery 10/s after `RecoveryDelay` 1.5 s, threshold 30 (`SurvivalLogic.StepStamina`). Restrained sprint FOV (+6), contextual stamina meter, `ClientHooks.StaminaFeedbackEvent`.
11. **Focus interaction** — prompts have no native key; client raycast picks the targeted Interactable; Input Action System context `ReplicatedStorage.Inputs.SurvivalGameplay` (Interact E/ButtonX/touch, InteractAlt F/ButtonY/touch, Sprint LeftShift/L3/touch); focused prompt fires via `InputHoldBegin/End`; `InteractionPromptEvent` Shown/Hidden now follows focus. Server validation unchanged.

## Bugs found & fixed during the Studio playtest
- `Kit.wall` filled stacked-band openings: an upper window above the front door sealed the doorway (57 hidden slabs across all exterior walls). Fixed: each band only cuts the openings that cross it.
- **Pre-existing (0.7.1)**: server sprint used `Humanoid.MoveDirection`, which is always 0 on the server, so sprint never engaged. Now uses replicated horizontal velocity (client FOV likewise).

## Verification (Studio MCP Play mode, `build/environment-rework-2.rbxl`)
- Server boot, no script errors; 24 pickups on anchors; spawn at the supermarket entrance.
- Walk 14.0 / sprint 19.0 studs/s measured; stamina meter fades in while sprinting.
- Main stairs and basement stairs: up and down at three widths, ~2 s each. One early descent stalled at the bottom tread once and could not be reproduced in 6 further runs — watch for it.
- Front door: focus shows "[E] Open Door [F] Lock Door"; E opens, E closes (when aimed at the swung panel), F locks; aiming into the empty doorway selects nothing.
- Pickup: focus outline → E → collected (backpack 1/8); a bottle behind a checkout rack is correctly not selectable from the blocked side.
- Pantry unlock + Damaged state visuals; match restart resets map states, door, 24 pickups.
- Automated overlap audit (doors closed/open, sashes, barriers, interactables): none.
- `lune run tests/run_tests.luau`: 30 passed, 0 failed (stamina tests updated to the 0.7.2 values incl. recovery delay).

## Final verification on the last build (`build/environment-rework-final.rbxl`)
- Day Zero: 3 items collected (aisle 5 water, aisle 1 beans, checkout water) and transferred to `base_storage` on arrival.
- Dawn ration: modal showed Base Stock 2 Food / 4 Water; host SuggestAll + Confirm → player FED, stock 0F / 2W.
- Back door: hall → kitchen doorway → back door walked without blocking; door opened; walked out to the backyard (yard level).
- Garden & water collector: walked to both; server answered correctly — both areas start **locked**; after dev unlock, planting asked for a `seed_packet` (none collected) and the collector had 0 units (fills over time). The map blocks neither system; the full plant/harvest/collect cycle was not run.
- Screenshots: `docs/screenshots/0.7.2/` (01–06 Edit mode with an approximated daytime profile — 03 supermarket is unrepresentatively dark there; 07–11 Play mode).

## Known issues (recorded for the owner)
- **Upper-floor hall lighting**: very dark in the daytime profile (`09_play_upper_landing_dark.jpg`). Cause: no window in the upper hall and `DayFill` lights only in rooms. Fix candidates: a hall window/skylight or a dim `DayFill` light on the landing.
- **Possible stair descent inconsistency**: one descent of the main stairs stalled on the bottom tread (HRP Z 266.4, Y 5.0) for the full 8 s MoveTo timeout. Six later runs (3 widths, up and down) and three basement runs were clean (~2 s). Not reproduced; suspects: the ~0.1-stud lip between the smoothing ramp and the first tread nosing, or the automation's MoveTo. Watch in manual playtests.
- FBX import options and the asset-preservation contract: `docs/ASSET_IMPORT.md`.

## Not done / known gaps
- Owner FBX assets not imported (needs Open Cloud upload); AssetKeys + placeholders kept. Kenney packs unused.
- Lv2/Lv3 room-state art exists only for some rooms; most rooms show Locked/Lv1/Damaged sets.
- Upper hall is very dark in the daytime profile (few windows) — tune `DayFill` lights or add a hall window.
- Mobile/gamepad paths compiled and wired but only keyboard/mouse was exercised in Play.
- Dawn ration, garden/water and back door were not individually re-walked after the final rebuild (dawn ration auto-confirmed; back door passed the overlap audit).
- Across-street neighbour silhouettes face away from the street.

## Handoff for Astra (UI/UX, VFX)
- Focus UI lives in `HUDController` section 7B (`CustomPromptFallback` panel, `FocusReticle`, `TouchActionButtons`). Restyle freely; keep `InteractionPromptEvent` payload (now includes `InputKey`).
- Stamina presentation: section 8 (`StaminaMeter`) + `ClientHooks.StaminaFeedbackEvent` ("SprintStart", "SprintStop", "Exhausted", "Recovered") for breathing SFX and vignette.
- Lights carrying `Flicker = true` are ready for a client flicker script; `BaseBrightness` holds the nominal value.
- Room upgrade camera can use `Config.Shelter.Floors[*].CameraAnchorOffset` and RoomZones (CanQuery=false; query them with an Include filter).

---

## Previous milestone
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

## Separate art study | Depot 17

Branch `art/depot17-storm-lobby` based on `4f8d30c`. [Local Studio prototype and QA notes](../prototypes/Depot17/README.md) and [L01 art sources](../assets/source/L01_Lobby_Essentials/README.md). The operational lobby and match projects are unchanged. Single-client Studio navigation and visual review only. Lune compiled 60 files and passed 65 tests. Both Rojo projects built successfully. Next step is owner review of the local prototype before any integration or multiplayer validation.
