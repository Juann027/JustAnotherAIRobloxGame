---
name: shelter-design
description: Server-authoritative shelter model, orthogonal room states, container-room coupling, occupancy calculations, upgrades, and maintenance rules.
---

# Shelter Design Skill

## Orthogonal Room State Model
Never collapse independent room properties into one mutually exclusive enum. Track separately:
- **Unlock State**: `Locked` vs `Unlocked` (e.g., `blocked_room` starts `Locked`).
- **Structural Condition**: `Intact` | `Damaged` | `Unusable` (a room can be Unlocked + Damaged).
- **Exposure / Safety**: Derived directly from associated windows (`Open` or `Closed` uncovered = exposed at night; `Covered` = safe). One authoritative source shared with `MatchStateLogic`.
- **Functional Availability**: Derived from `Unlocked` AND `Condition ~= "Unusable"` (and room-specific safety rules).

## Room Functions & Container Coupling
- Every shelter container belongs to a `RoomId` (`living_room`, `kitchen`, `bedroom`, `blocked_room`).
- Containers inside unavailable/locked rooms cannot be accessed, withdrawn from, deposited into, or consumed from; stored items are **never silently deleted**.
- Distinguish **Total**, **Accessible**, **Reserved**, and **Inaccessible** shelter stock.
- If a room becomes unavailable while items inside it are reserved, prevent committing that reservation until the room is restored (preserving item conservation).
- Container capacity upgrades preserve existing items; capacity reductions never destroy overflow items.

## Occupancy & Upgrades
- **Occupancy**: Solo starts with 1 companion NPC (included in baseline, no expansion required); multiplayer starts with 0 NPCs; +1 additional NPC capacity per 2 qualifying unlocked rooms (configurable baseline in `Config.luau`).
- **Upgrades**: Data-driven (`UpgradeId`, target, prerequisites, consumable Materials, reusable Tools, max level, concrete gameplay benefit). Host-only authority. Future labor/Energy requirements hook cleanly into `0.4.0`–`0.5.0`.
