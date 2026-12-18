---
id: INC-2026-12-16-13
date: 2026-12-16
milestone: "0.7.3.1 → 0.7.4a"
status: fixed-verified-live # 2026-12-18: clicks no longer fire any prompt (repository build); the owner's cloud place still runs 0.4.0
certainty: confirmed report; collection on click most likely from the stale cloud place (not re-checked there); the native trigger on click was reproduced and fixed on 0.7.4a
agent: not attributable from Git (see agents/README)
origin: "owner report after 88aa305; related to INC-2026-12-15-09 (87ffc0b)"
files: [src/client/HUDController.client.luau, src/server/WorldBuilder.luau, src/server/InteractionDiagnostics.luau, src/shared/Config.luau, tests/run_tests.luau, default.project.json]
tags: [incident, input, pickups]
---
# Mouse buttons still collect items while the HUD shows E

**Description.** The owner reports that both mouse buttons still collect items, although the interface shows the E instruction. The live pass on 5f8fff6 (INC-09) clicked doors, windows and storage and found them inert; pickups were not part of that pass.

**Root cause (suspected, static analysis only).** Nothing in the repository at 88aa305 lets a mouse button collect an item:
- pickups get the same custom prompt as doors (`createCustomPrompt`: Custom style, `KeyboardKeyCode = Unknown`, `ClickablePrompt = false`) and the server never listens to `Triggered`;
- the only way to collect is `RequestWorldInteraction`, fired by the Interact action (E, gamepad X, the touch USE button that only shows on touch devices); no mouse binding, no `InputBegan` path to the world, no ClickDetector, DragDetector or Tool exists in `src/` or in `map/AuthoredMap.rbxm`;
- pickups and doors share the same client path, and the door path was inert to clicks live.
So the most likely source is content in the owner's place that Rojo does not manage. Rojo replaces only the folders in `default.project.json` and keeps every other instance, so a script, ClickDetector or native prompt from an earlier build, from a plugin, or from the owner's sample scripts (`PropHinges.lua` / `AnalogProps.lua` create native ProximityPrompts with `.Triggered`) keeps running. A place that is not synced to the current branch would show the same symptom.

**Consequences.** Clicks meant for the camera collect loot; the on-screen E is misleading; any server-side fix in the repository may not reach the place being tested.

**Why it was missed.** The live pass tested doors, windows and storage, not pickups; nothing in the game reports what non-repository content the place holds.

**Correction (0.7.4a, static).** `src/server/InteractionDiagnostics.luau` prints at server start the build version and every script or module outside `Server`, `Shared` and `Client`, every ClickDetector, DragDetector and Tool, every ProximityPrompt without an `InteractionId` and every clickable or keyed game prompt, plus one line for any native prompt trigger. The HUD logs any native prompt trigger with the last input type. Owner models are cloned without scripts, prompts, ClickDetectors or DragDetectors, the owner's sample scripts are not synced, and a static test guards the new asset code.

**Verification.** Static and automated (Lune input-guard tests), then live in Studio on 2026-12-16 (below).

**Live findings (0.7.4a, Studio, 2026-12-16).**
- *Cloud place.* Place 91910920978801, as saved in the cloud, holds build **0.4.0**: no `AuthoredMap`, no owner assets, no Rojo plugin in that Studio. It had no ClickDetector, DragDetector, Tool or unmanaged prompt either. Mouse collection in builds before 0.7.x was a known problem (INC-09), so an unsynced place is the most likely source of the owner's report. It was closed without changes and was not published.
- *Synced build.* Tested in a local place built from the branch with `rojo build` (`build/owner_synced.rbxl`). Output showed `[InteractionDiagnostics] build 0.7.4a`.
- *Diagnostics false positives.* The first run listed 44 findings, all engine-injected default player scripts (`PlayerModule`, `PlayerScriptsLoader`, `RbxCharacterSounds` under `StarterPlayerScripts`). `InteractionDiagnostics` now skips them. After that: **0 findings**. Nothing unmanaged was found to remove.
- *Mouse test.* On a supermarket pickup (the box of nails, with the owner's model, focus outline and HUD "E Collect Box of Nails"), left click and right click did **not** collect: the pickup stayed and PACK stayed 0/8. E collected it (pickup gone, PACK 1/8). The same was seen on a second pickup before the import.
- *Remaining quirk (fixed 2026-12-18, below).* Each click still fired the native `CollectPrompt.Triggered`; client and server both logged "native prompt trigger (ignored by the server)". The suspected cause was `KeyboardKeyCode = Enum.KeyCode.Unknown`; the live fix pass showed it was the gamepad key.

**Fix (2026-12-18, owner-authorized).** Mouse inputs carry `KeyCode.Unknown`. Live on the unfixed build, left and right click near a pickup fired the native prompt. Moving only `KeyboardKeyCode` to F15 did not stop it; moving `GamepadKeyCode` off `Unknown` did, so the click matched the prompt's **gamepad** key. `createCustomPrompt` now keys every game prompt to `Config.World.NativePromptKeyboardKey = "F15"` and `NativePromptGamepadKey = "ButtonL2"`, keys the game never binds. E/F, gamepad X/Y and touch still go through the Input Action System and `RequestWorldInteraction`, unchanged. `InteractionDiagnostics` flags any game prompt keyed otherwise. Lune test "INC-13 mouse guard" fails on the old code and passes now: neither key may be `Unknown`/`None` or a game key, the HUD binds neither, and no source file keys a prompt (keyboard or gamepad) to `Unknown`.

**Live after the fix (2026-12-18, `build/mousefix_after2.rbxl`, single client).** Left and right click on a focused door, window, container, supermarket item, dropped item, expedition item and the expedition gate: nothing happened, 0 native triggers, no "native prompt trigger" line in Output. E then worked on each (door open/close, window close, container opened storage, the three items collected, gate departed); F locked and unlocked the door and the window. Pressing the reserved F15 or ButtonL2 still fires the native prompt, which the server ignores. Real gamepad and touch were not exercised (the MCP sends gamepad buttons as keyboard input). Details: [[audit-log/2026-12-18-0.7.4a-mouse-fix-live]].

**Owner action.** To play the current branch in the cloud place, sync it with the Rojo plugin (now installed in Studio with `rojo plugin install`) or open the place built by `rojo build`. Publishing stays the owner's decision.

**Prevention rule.** Every live input check covers each interaction kind (door, window, container, pickup, dropped item, expedition loot). Before a live check, confirm the build version in Output and that the diagnostics list no unmanaged content. A prompt's keyboard **and** gamepad keys must never be `KeyCode.Unknown` (guarded by the Lune test). Count native triggers during click tests instead of only checking that nothing was collected.

**Related.** [[incidents/INC-2026-12-15-09-mouse-world-interaction]], [[lessons/L-003-validate-every-entry-point]], [[lessons/L-004-claims-need-evidence]]
