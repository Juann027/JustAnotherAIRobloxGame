---
id: INC-2026-12-15-09
date: 2026-12-15
milestone: "0.7.2 → 0.7.3"
status: fixed-verified-live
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

**Live Studio (2026-12-15, build 5f8fff6).** Keyboard and mouse only. Left and right clicks, plus 1.2 to 1.5 s holds, on a focused window, the front door and base storage changed nothing and produced no notification. E opened the door, storage and window; the golden outline appeared on the window, door, storage and gate. Through the floor (ground floor under the bedroom window) and through a wall (outside the front wall, aiming at storage): no focus, and a forged RequestWorldInteraction was refused ("You can't reach that from here."). Not verified: gamepad X/Y and touch buttons. Clicks are inert now; whether native activation was the original cause is still unconfirmed. See [[audit-log/2026-12-15-0.7.3.1-live-studio]].

**Follow-up (2026-12-16).** The owner reports that both mouse buttons still collect items; pickups were not in the live pass. Tracked in [[incidents/INC-2026-12-16-13-mouse-collects-pickups]] with start-up diagnostics added in 0.7.4a.

**Prevention rule.** World actions enter only through a validated server request, never through native prompt events.

**Related.** [[lessons/L-003-validate-every-entry-point]], [[lessons/L-004-claims-need-evidence]]
