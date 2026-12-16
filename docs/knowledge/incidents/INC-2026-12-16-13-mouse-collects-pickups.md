---
id: INC-2026-12-16-13
date: 2026-12-16
milestone: "0.7.3.1 → 0.7.4a"
status: suspected
certainty: confirmed-report, suspected-cause
agent: not attributable from Git (see agents/README)
origin: "owner report after 88aa305; related to INC-2026-12-15-09 (87ffc0b)"
files: [src/client/HUDController.client.luau, src/server/WorldBuilder.luau, src/server/InteractionDiagnostics.luau, default.project.json]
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

**Verification.** Static and automated only (Lune input-guard tests). **Not verified live.** Next step in Studio: open Output after Play, check `[InteractionDiagnostics] build 0.7.4a` (an older version string means the place is not synced) and remove or report each finding; then left and right click on a supermarket pickup.

**Prevention rule.** Every live input check covers each interaction kind (door, window, container, pickup, dropped item, expedition loot). Before a live check, confirm the build version in Output and that the diagnostics list no unmanaged content.

**Related.** [[incidents/INC-2026-12-15-09-mouse-world-interaction]], [[lessons/L-003-validate-every-entry-point]], [[lessons/L-004-claims-need-evidence]]
