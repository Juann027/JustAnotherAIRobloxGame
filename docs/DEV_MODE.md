# Dev mode (0.7.5) — test any moment without waiting

A testing tool, not a game mechanic. It lets an AI or the owner reach any day and phase, stop or speed up the clock, save and load the match, and set up a scenario with items and Energy. Decision: [D-004](knowledge/decisions/D-004-dev-mode.md).

**Where it runs.** Studio only by default. Outside Studio every command is refused unless `Config.DevMode.AllowOutsideStudio = true` is set on purpose, and then only for players `isAuthorizedDev` accepts (the place creator or `Config.Security.AuthorizedDevUserIds`); calls without a player (the API below) stay refused outside Studio. `Config.DevMode.EnabledInStudio = false` turns it off in Studio too.

**What it never changes.** Unused, nothing differs from the normal game: speed 1, the normal phase durations, economy values and rules. Jumping runs the normal clock; it does not skip rules or create resources. Everything is decided on the server; the client only sends requests.

## Commands

| Command | API (server) | Arguments | What it does |
|---|---|---|---|
| Status | `Dev.Status()` | — | Day, phase, seconds left, speed, saved slots |
| Pause | `Dev.Pause()` | — | Speed 0: phase timer, dawn ration timer, NPC expedition timers and (through them) production and consumption stop |
| Resume | `Dev.Resume()` | — | Back to the last speed above 0 |
| SetTimeScale | `Dev.SetSpeed(x)` | `Scale` 0 to `MaxTimeScale` (10) | Match clock runs x times faster. The existing fast mode (shorter phases) still works and combines with it |
| GoTo | `Dev.GoTo(day, phase, restart?)` | `Day`, `Phase` (`DayZero`, `DawnRation`, `Day`, `Sunset`, `Night`), `Restart` | Runs the normal clock in 1 s steps until that phase starts: every dawn ration (host-less fallback, the same rule as a timeout), production at dawn, Energy renewal, Day 1 arrival, overdue expeditions, night threats if enabled. Stops and says why if the match ends or a dawn cannot resolve. Only forward; `restart = true` restarts first |
| SaveState | `Dev.Save(slot)` | `Slot` (1–32 letters, digits, space, `_`, `-`) | Copies the whole match into server memory: phase, day, time, inventories and storage, items on the floor (with positions), shelter, survivors, production, expeditions, trade, dawn ration, doors and windows, player positions. Up to `MaxSnapshots` (8). Lost when the server stops |
| LoadState | `Dev.Load(slot)` | `Slot` | Puts that copy back and rebuilds the world from it for everyone: supermarket shelves, expedition site, floor items, lighting, doors and windows, NPCs, character positions, host. A lock in progress is cancelled. Refused if a connected player is not a survivor in that saved match |
| DeleteState / ListStates | `Dev.Delete(slot)`, `Dev.ListSaves()` | `Slot` | Manage slots |
| GiveItem | `Dev.GiveItem(target, itemId, qty)` | target: container id (`"base_storage"`) or a player's `UserId` (their backpack); `ItemId` from `ItemCatalog`; `Quantity` 1–`MaxGiveQuantity` (50) | Through the normal capacity and category checks, all or nothing ("Backpack is full", "Not enough storage capacity") |
| GiveEnergy | `Dev.GiveEnergy(who, amount)` | who: `SurvivorId` (`"human_<UserId>"`, or an NPC's `SurvivorId`, which starts with `npc_`) or `UserId`; `Amount` 1–`MaxGiveEnergy` (10) | Adds to today's remaining Energy, never above today's maximum; refused for the dead |
| Fingerprint | `Dev.Fingerprint()` | — | Read only: a hash of every match state. Same hash = same state (use it to check a load) |

Every call returns `ok, message, data` and prints `[DevMode] <player or API> <command> {args}: <result>` to the Output (`REFUSED` when it fails). Calls from the Dev page also tell all players.

## From the MCP (no clicks)

`execute_luau` on the **Server** data model during Play:

```lua
local Dev = require(game.ServerScriptService.Server.DevCommands)
print(Dev.Pause())
print(Dev.SetSpeed(10))
print(Dev.GoTo(3, "Night"))            -- or Dev.GoTo(1, "DawnRation", true) to restart first
print(Dev.GiveItem("base_storage", "canned_beans", 6))
print(Dev.GiveItem(game.Players:GetPlayers()[1].UserId, "toolbox", 1))
print(Dev.GiveEnergy(game.Players:GetPlayers()[1].UserId, 2))
print(Dev.Save("night3"))
local _, before = Dev.Fingerprint()
-- ... change things ...
print(Dev.Load("night3"))
local _, after = Dev.Fingerprint()
print(before == after)
```

A `require` from the MCP or the command bar can return its own copy of the module; that copy is not bound to the game and forwards every call through the `Bridge` BindableFunction under the module, so the calls above act on the running match either way. With a Studio Local Server (`StudioTestService:ExecuteMultiplayerTestAsync(2, {})`), run these on the server window's Server data model.

Tip: a sandbox night lasts 12 s. Pause right after `GoTo(…, "Night")` if you need time there.

## From the Dossier (F8, Studio tools)

The right column has Pause/Resume, speed tabs (0.5x–10x), Jump to (Day 1 Day, Day 2 Night, Day 3 Day, Day 3 Night), Save/Load slots A and B, and +1 Energy for yourself. They fire the `RequestDevCommand` remote with the command name and arguments; the server checks the rate limit, `isAuthorizedDev` and the Studio rule before anything runs. The left column keeps the older actions (ToggleFastMode, SkipPhase, SimulateDayBoundary, AdvanceDevDay, Restart, Candidate).

## Not covered

- Nothing is persisted: slots live in server memory until the server stops (no DataStore by design).
- Going back in time is only by Restart or by loading a slot.
- Physics and positions are not part of the match state: loose physical objects, NPC walking paths and camera are not saved; characters are put back where they were saved.
- A lock action in progress, a player's open Dossier page and a pending client request are not saved.
- In Studio every player is an authorized developer (`AllowDevActionsInStudio`), so "refused for a non-authorized player" and "refused outside Studio" are covered by Lune tests, not live.
- The Dossier closes after any Dev page button (the older buttons do the same); reopen with F8.
