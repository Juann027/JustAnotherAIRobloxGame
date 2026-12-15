---
name: survival-ui
description: Use for the Survival Dossier HUD, interaction prompts and shelter management screens in src/client.
---

# Survival Dossier

- Read HUDController for the single StateSync subscription, focus hooks and modal ownership. DossierViews consumes snapshots. Limit mutable view state to navigation, filters and selections. Send IDs and intent through existing remotes.
- Reuse DossierUI. Use warm paper on charcoal, amber for focus, olive for food, blue for water and rust for shortages. Use BuilderSans for reading, Code for small labels and clocks. Keep the world visible. Only show the pack in the field and market.
- Use 8 px spacing, 42–44 px targets, short labels and scrollable records. Collapse columns below 680 content pixels. Check small landscape and desktop in Play.
- Use U.tween for event-driven feedback around 140 ms. Respect reduced motion. Never rebuild the dossier on countdown ticks or duplicate a remote connection.
- Keep Dawn above optional records. Test near a door with E/F and clicks, then close and retest focus. Clicks must never act on the world: E/F go through `RequestWorldInteraction`; never fire native prompt input or bind mouse buttons to world actions. Keep camera ownership in one place. Verify restored input after death, restart and phase changes.
- Use stable ItemId stamps and text keycaps until approved images exist. Capture actual gameplay and separate device simulation from hardware validation.
