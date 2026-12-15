# Owner Playtest Feedback & Design Decisions (0.7.1)

Recorded permanently from the project owner's personal playtest of the 0.7.0 seven-day Survival Sandbox. Future agents (Gemini, Claude, Astra) must preserve these requirements and respect the distinction between **approved 0.7.1 gameplay foundations**, **deferred visual/UX work**, and **unapproved proposals under consideration**.

---

## 1. High Priority Requirements

| Requirement | Owner | Status in 0.7.1 |
|---|---|---|
| Substantially cleaner, more animated and immersive UI | Claude / Astra | Deferred (0.7.1 reduces clutter & hides dev panel by default) |
| Replace default Roblox `ProximityPrompt` presentation | Gemini (hooks) + Claude/Astra (visuals) | Foundation implemented (`Style = Custom`, standardized attributes, minimal client fallback) |
| Immediate ordinary interactions instead of holding buttons | Gemini | Implemented (`HoldDuration = 0` on ordinary interactions) |
| Better visibility and identification of interactable objects | Gemini (hooks) + Claude/Astra (visuals) | Foundation implemented (selection `Highlight` + interaction metadata; oversized floating labels removed) |
| Mandatory dawn ration distribution interface controlled by the host | Gemini (logic + functional UI) + Claude/Astra (polish) | Implemented (`DawnRation` phase, host draft/suggest/confirm, live viewer mode, timeout fallback) |
| Food and water consumption triggered by daily ration distribution rather than ordinary inventory consumption | Gemini | Implemented (manual Eat/Drink HUD & backpack consumption bypass removed) |
| Each standard food or water item supplies two individual survivor portions | Gemini | Implemented (`canned_beans`, `canned_soup`, `water_bottle` = 2 portions; unused portions preserved) |
| Shelter upgrades accessed through a dedicated room-selection camera and interface | Gemini (data/bounds hooks) + Claude/Astra (camera/UI) | Foundation implemented (stable `FloorId`, `RoomId`, world `Bounds`, `RoomZones`, `ActiveProject`, benefits) |
| Context-specific interface animations, camera transitions and special effects | Claude / Astra | Deferred (hooks exposed) |
| Atmospheric juicy feedback throughout the experience | Claude / Astra | Deferred |
| Interactive door and window locking mechanisms with short minigames | Gemini (state + lifecycle hooks) + Claude/Astra (minigame UI/anims) | Foundation implemented (`DoorWindowLogic`, Open/Closed/Locked/Unlocked/Damaged/Barricaded, start/complete/cancel) |
| Backpack inventory primarily used during expeditions and initial Day Zero collection | Gemini | Implemented (context-dependent inventory + safe Day 0 / expedition return auto-transfer with overflow preservation) |
| Shared base inventory used during ordinary shelter management | Gemini | Implemented (single centralized `base_storage` in dedicated `storage_room`) |
| Larger, more spacious three-floor house | Claude / Astra | Deferred (movement speeds & room IDs prepared for larger layout) |
| Approximately 40% lower walking speed and 45% lower sprint speed | Gemini | Implemented (`WalkSpeed = 9.6`, `SprintSpeed = 12.65`, configurable; revisit on larger house) |
| Freely accessible lawn, backyard and exterior property | Gemini (functional access) + Claude/Astra (art) | Implemented (openable exterior doors, accessible front porch/lawn/backyard/garden/water collector, Home team preserved) |
| Small perimeter fences and damaged walls that cannot provide absolute protection from future supernatural threats | Gemini (placeholder bounds) + Claude/Astra (final art) | Implemented (low gapped perimeter fence + clear distinction between gameplay property bounds and physical defenses) |
| Active nighttime vigilance involving windows, doors and exterior observation, rather than repeatedly opening and closing windows | Design / Phase II (`0.8.x`) | Recorded permanently; Survival Sandbox threats remain disabled in 0.7.1 |

---

## 2. Medium Priority Requirements

| Requirement | Owner | Status in 0.7.1 |
|---|---|---|
| Decorative, non-enterable neighboring houses | Claude / Astra | Deferred |
| Potential Episode I duration of 11 days | Proposal | **Under consideration — NOT approved for implementation yet** |
| Potential unlockable Episode II with 21 days | Proposal | **Under consideration — NOT approved for implementation yet** |
| Possible endless survival mode | Proposal | **Under consideration — NOT approved for implementation yet** |
| One centralized shelter storage room and shared inventory | Gemini | Implemented (`storage_room` + `base_storage`) |
| Refrigerator used as ordinary storage while electricity is unavailable | Gemini | Implemented (physical prop with `RequiresElectricity = true`, `RefrigerationActive = false`; opens centralized base storage without active refrigeration bonus) |

---

## 3. Low Priority Requirements

| Requirement | Owner | Status in 0.7.1 |
|---|---|---|
| Distant city scenery | Claude / Astra | Deferred |
| Appropriate LOD, streaming and environmental optimization | Claude / Astra / Beta (`0.12.0`) | Deferred |

---

## 4. Nighttime Design Correction (Permanent)

- Nighttime gameplay must revolve around **ACTIVE VIGILANCE**: observing windows, inspecting doors, monitoring exterior property areas, identifying suspicious signals, and reacting to danger.
- The game must **NOT** become a repetitive window-opening/closing simulator.
- Future Phase II (`0.8.x`) psychological horror systems must distinguish **necessary observation** from **dangerous direct exposure** to particular entities.
- Perimeter fences and damaged exterior walls do **not** provide supernatural-proof safety.
- Supernatural threats remain disabled by default in Survival Sandbox mode during `0.7.1`.

---

## 5. Owner 3D Asset Production

- The project owner has completed Blender 3D asset batches through **A06** and is currently gathering additional UI resources.
- Agents must **NOT** recreate these assets.
- Preserve all stable `AssetKey`, `ItemId`, `RoomId`, `FloorId`, `DoorId`, `WindowId`, and `InteractionId` values so final assets drop in without breaking logic.

---

## 6. Unapproved Proposals (Do Not Implement Yet)

The following items were raised as possibilities during playtesting and are **proposals under consideration only** — do not implement them until explicitly approved by the owner:
- 11-day Episode I duration.
- Unlockable 21-day Episode II.
- Endless survival mode.

---

## 7. Owner Playtest of 0.7.1 → Findings Addressed in 0.7.2 (Environment, Movement & Interaction Rework)

| # | Finding (owner) | Priority | 0.7.2 response |
|---|---|---|---|
| 1 | Stairs were poorly built inclined blocks | High | Real stairs: individual step bodies + tread boards with nosing (main: 14 × 0.79 rise × 1.3 tread; basement: 15 × 0.8 × 1.2), real slab openings, guard rails, handrails, landings, invisible smoothing ramp. Walked up/down both stairs in Play at three widths (~2 s each way). |
| 2 | Upper-floor entrance obstructed by geometry | High | Stair top lands in an open upper hall; slab hole X[3,8] Z[-12.2,6] with rails on the two open sides only. |
| 3 | Floor/ceiling openings wrong | High | Openings cut from slabs by grid decomposition (`Kit.slab` holes); head clearance verified by walking. |
| 4 | Pantry barrier overlapped the back exterior door | High | Pantry door is on the interior wall X=22 (Z=3); back door is on the exterior wall Z=-24 (X=26). Automated overlap audit: no overlaps. |
| 5 | Barriers/upgrade objects overlapped unrelated geometry | High | Barriers sit inside their own doorway; spatial-query audit of all door swings, window sashes, 12 barriers and interactables → no overlaps. |
| 6 | Supermarket lighting poor | High | Future lighting + per-phase profiles (Atmosphere, desaturated ColorCorrection, low Bloom); emergency fluorescent grid (~1/3 lit, some flicker-tagged), red exit signs. |
| 7 | Supermarket must be 5–8× larger | High | 192 × 168 = 32,256 sq studs (~5.8× the old 80 × 70). Same 24-item loot budget redistributed across departments. |
| 8 | Walking speed cut too much; walk & sprint faster; better Stamina | High | Walk 14 / Sprint 19 / drain 12/s / recovery 10/s after a 1.5 s delay / exhaustion threshold 30. Measured in Play: 14.0 and 19.0 studs/s. |
| 9 | Keep golden outline | Medium | Kept (same colours), now tweened in/out. |
| 10 | Highlight must follow mouse targeting, not proximity | High | Client raycast focus (mouse / screen centre on gamepad / tap on touch); only the targeted object is outlined and can be triggered; no selection through geometry (verified: a checkout rack correctly blocked a bottle behind it). |

### Traversal (computed from measured speeds)
- Supermarket spawn → stockroom (~140 studs): ~10 s walking, ~7.4 s sprinting. A 60 s run allows roughly two deep trips, which forces choices between front (food/water) and back (materials/tools).
- House: front door → back door ~50 studs (3.6 s walk). Ground ↔ upper / ground ↔ basement stairs: ~2 s each.

---

## 8. Owner Playtest of 0.7.3 → Findings Addressed in 0.7.3.1 (Technical Stabilization)

| # | Finding (owner) | Priority | 0.7.3.1 response | Evidence |
|---|---|---|---|---|
| 1 | Left and right mouse clicks triggered world interactions | High | The server no longer listens to native `ProximityPrompt.Triggered`; E/F fire a validated `RequestWorldInteraction`. LMB is for UI, RMB for the camera; the golden focus outline stays. Cause (native prompt activation) is suspected, not confirmed. | Static guards in Lune. Awaiting Studio. |
| 2 | Window E cycled Open → Closed → Covered | High | E only opens or closes. Covered is removed. | Lune J1–J4. Awaiting Studio for visuals. |
| 3 | Free wooden cover gave the same protection as a paid barricade | High | Protection comes only from the `window_barricade` construction project, with its real cost; removal is a separate host action. | Lune. Awaiting Studio. |
| 4 | Locked windows still allowed opening | High | Locked windows refuse E; F locks (closing first) or unlocks after a server-timed action. | Lune. Awaiting Studio. |

Details: [knowledge base incidents 09 and 10](knowledge/incidents/INC-2026-12-15-09-mouse-world-interaction.md).
