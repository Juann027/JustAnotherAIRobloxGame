---
id: D-005
date: 2026-12-18
status: decided
decided_by: owner (Juan)
tags: [decision, lobby, matchmaking, teleport]
---
# Basic lobby and group entry (0.8.0)

Owner request (2026-12-18): a basic Roblox-style lobby, no art yet, no purchases.

- Two places in one universe: **Lobby** (start place, MaxPlayers ~30) and **Match** (the current game, MaxPlayers 4). Separate Rojo project `lobby.project.json` with only `src/lobby/*`; no match server code in the lobby.
- Hub with floor pads: 3 Solo (1), 3 Duo (2), 3 Squad (4); max 4 per match. Standing on a pad queues, stepping off leaves; the counter shows over the pad for everyone. A room counts down (5 s) when full, or when the first player in its queue presses Start (1+ players). Anyone leaving cancels the countdown. Stepping off once it is teleporting is ignored.
- Everything is decided by the lobby server (`LobbyQueue`, pure, Lune-tested; pad detection by position polling, not `Touched`). The client only shows the counter, the Start button and the countdown.
- Teleport: `TeleportService:TeleportAsync` with `TeleportOptions.ReservedServerId` (new GUID per room) and `SetTeleportData({ source = "lobby", mode, ticket })`. 3 attempts in `pcall`; all failed → the room goes back to Open with the same members in order, each told. `TeleportInitFailed` after a successful call → up to 2 retries with the same options (same server), then the player is released with a notice. No deprecated teleport APIs.
- Match entry (`MatchRoster`, pure): the first lobby arrival fixes the group from `GetJoinData().Members` + TeleportData; only members with the same ticket are admitted. Day 0 waits until the whole group is in or `Config.Lobby.GroupWaitSeconds` (20 s) after the first arrival, then plays with whoever came; the composition still locks at Day 1 (`LockMatchComposition`) and `CheckMatchAdmission` still refuses anyone new after it. Outside Studio a player without lobby data is refused; in Studio without lobby data the match works as before.
- Not in this decision: gamepasses (later), reconnecting to a reserved match from the lobby, the hub's art.
