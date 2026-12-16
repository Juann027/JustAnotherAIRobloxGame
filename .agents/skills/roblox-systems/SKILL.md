---
name: roblox-systems
description: Existing Luau/Rojo architecture, server authority, RemoteEvent validation, rate limiting, inventory/shelter integration, and Studio sync workflow.
---

# Roblox Systems Skill

## Architecture (`default.project.json`)
- `src/shared/` -> `ReplicatedStorage.Shared`: Pure Luau modules (`Config`, `ItemCatalog`, `InventoryLogic`, `ShelterLogic`, `SurvivalLogic`, `SurvivorRegistry`, `MatchStateLogic`, `ProductionLogic`, `ExpeditionLogic`, `TradeLogic`, `DoorWindowLogic`, `RationLogic`) runnable in both Roblox and Lune.
- `src/server/` -> `ServerScriptService.Server`: `WorldBuilder` (procedural graybox/placeholders with stable `AssetKey`/IDs, `ProximityPromptStyle.Custom`, `HoldDuration = 0`, and `RoomZones`) and `GameManager.server.luau` (authoritative loop & remotes).
- `src/client/` -> `StarterPlayerScripts.Client`: `HUDController.client.luau` (thin client renderer, minimal custom interaction prompt fallback + object highlight, and remote dispatch).

## Server Authority & Security
- **Single Source of Truth**: Server owns all inventory stacks, containers, reservations, shelter room states, host authority, and match phases. Clients receive derived snapshots via `StateSync`.
- **Never Trust Client Costs/IDs**: Upgrade costs, requirements, and reservations are always defined on the server (`Config` / `ShelterLogic`), never accepted as arbitrary client payloads.
- **Validate Every Remote**:
  - Type-check all payload fields and enforce positive integer quantities (`math.floor(n) == n`, finite, `>= 1`).
  - Verify player is alive (`isPlayerAliveAndActive`), in the right phase, within interaction distance, and authorized (`isHost` for structural decisions, `isAuthorizedDev` for dev actions).
  - Apply per-player rate limiting on state-mutating remotes.
- **World Interaction (0.7.3.1)**: never connect `ProximityPrompt.Triggered`. Register prompt handlers with `bindInteraction`; the client fires `RequestWorldInteraction(prompt, slot)` on E/F and the server checks registration, slot, liveness, distance and line of sight.
- **At-home actions**: base storage, production, trade and construction go through `validateAtHomeBase` (Home team, not on an expedition, inside `Config.Shelter.PropertyBounds`). Expedition departure and return happen only at the physical travel points.
- **Timed actions** (locks): the server issues a token, times the action and completes it; never commit a client-reported success.
- **Labor**: humans direct only themselves; the host directs NPCs (`SurvivorRegistry.CanDirectSurvivor`).
- **Multiplayer Consistency**: Handle concurrent requests atomically on the server main thread, preserve item conservation on failed transactions, and implement deterministic host succession on disconnect.

## Rojo & Studio Sync
- Git (`src/`) is the source of truth; `rojo build default.project.json -o build/<name>.rbxl` must succeed cleanly.
- When syncing into a live Roblox Studio place via MCP, verify live state and remind the owner to Save/Publish to Roblox to persist cloud changes.
