---
id: INC-2026-12-15-09
date: 2026-12-15
milestone: "0.7.2 → 0.7.3"
status: fixed-awaiting-studio
certainty: confirmed-symptom, suspected-cause
agent: not attributable from Git (see agents/README)
origin: "87ffc0b (prompts with KeyCode.Unknown activated through InputHoldBegin/End)"
files: [src/client/HUDController.client.luau, src/server/GameManager.server.luau, src/server/WorldBuilder.luau]
tags: [incident]
---
# Mouse buttons triggered world interactions (owner playtest)

**Description.** The owner reported that left and right mouse clicks used world objects. The cause is suspected, not confirmed: prompts with `KeyboardKeyCode = Unknown` may still be activated by Roblox's native prompt input (click or touch), and the server listened to `ProximityPrompt.Triggered`, which fires for every activation path.

**Root cause.** Native prompt activation stayed reachable after focus input moved to the Input Action System.

**Consequences.** Clicks meant for the camera or the UI acted on the world.

**Why it was missed.** No automated test can drive Roblox input, and the cloud cannot run Studio.

**Correction (0.7.3.1).** The server no longer listens to `Triggered`. Every prompt handler is registered with `bindInteraction`, and the only way in is the `RequestWorldInteraction` remote that the HUD fires on E (primary) or F (secondary). The server checks the prompt is registered, enabled and in Workspace, the slot matches, the player is alive, within distance and in line of sight. Focus raycast, golden outline, gamepad and touch buttons are unchanged; no mouse binding exists.

**Verification.** Lune static guards: no `.Triggered:Connect` on the server, no `InputHoldBegin` and no mouse button binding in the HUD. Whether native activation was the cause, and whether clicks are now inert, needs Studio.

**Prevention rule.** World actions enter only through a validated server request, never through native prompt events.

**Related.** [[lessons/L-003-validate-every-entry-point]], [[lessons/L-004-claims-need-evidence]]
