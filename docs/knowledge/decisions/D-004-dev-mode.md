---
id: D-004
date: 2026-12-18
status: decided
decided_by: owner (Juan)
tags: [decision, testing, dev-mode]
---
# Dev mode for testing (0.7.5)

Owner request (2026-12-18): let the AI and the owner test any part of any day or night without waiting for timers or restarting the match. A testing tool, not a new mechanic.

- Commands: pause/resume and speed of the match clock (0 = pause), jump to a day and phase, in-memory save/load of the whole match in named slots, give items (through `ItemCatalog`, within backpack and storage limits) and Energy (up to today's maximum). Reference: [DEV_MODE](../../DEV_MODE.md).
- A jump runs the same clock the game runs (`advanceMatchClock` in `GameManager`), so every dawn ration (host-less fallback rule), production, consumption and Energy renewal happens on the way. No shortcuts, no created resources.
- Studio only by default. Outside Studio off unless `Config.DevMode.AllowOutsideStudio` is turned on on purpose, and then only for `isAuthorizedDev`. The server validates everything; the client only sends requests.
- Saved states live in server memory only; nothing is persisted.
- Unused, the game is unchanged: speed 1, normal phase durations, economy values and rules.
- Next AIs should use dev mode for live tests (pointer in `AGENTS.md`).
