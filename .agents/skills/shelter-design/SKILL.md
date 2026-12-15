---
name: shelter-design
description: Server-authoritative shelter model, orthogonal room states, container-room coupling, occupancy calculations, upgrades, and maintenance rules.
---

# Shelter Design Skill

## Permanent Three-Floor Architecture & Room Progression
- The house MUST have three distinct interior floors (**Ground Floor**, **Upper Floor**, **Basement**) plus **Exterior** production areas (Garden, Water Collection).
- Every room supports individual upgrade progression: **Level 0 (Locked)** -> **Level 1 (Functional)** -> **Level 2 (Improved)** -> **Level 3 (Advanced)**.
- **Condition is orthogonal to Upgrade Level**: a Level 3 room may become `Damaged` or `Unusable` without silently losing its upgrade level; repairs restore condition while preserving level and stored items.
- **Three separate resource concepts**: **Energy** (daily survivor labor budget), **Stamina** (physical endurance), and **Electricity** (future electrical infrastructure) must NEVER be merged.

## Orthogonal Room State Model
Never collapse independent room properties into one mutually exclusive enum. Track separately:
- **Unlock State**: `Locked` vs `Unlocked` (e.g., `blocked_room` starts `Locked`).
- **Structural Condition**: `Intact` | `Damaged` | `Unusable` (a room can be Unlocked + Damaged).
- **Exposure / Safety**: Derived only through `WindowProtection.Evaluate` from `MatchState.Windows` (OpenState, LockState, Condition) and the `window_barricade` defense. Only a barricade (level 1+, not Unusable) is night-safe; a lock prevents opening but is not protection. Barricades are built and removed as construction, never toggled. See `docs/knowledge/incidents/INC-2026-12-15-10-window-state-machine.md`.
- **Functional Availability**: Derived from `Unlocked` AND `Condition ~= "Unusable"` (and room-specific safety rules).

## Room Functions & Centralized Storage (Updated 0.7.1)
- Gameplay-facing shelter storage uses **ONE centralized shared base inventory** (`base_storage`) associated with the dedicated `storage_room` (Ground Floor, starts unlocked).
- Shelter production, trading, dawn rationing, repairs, and construction all draw from and store into the same authoritative `base_storage` inventory.
- Existing cabinets, shelves, and the refrigerator remain physical props/infrastructure with stable `AssetKey`s; the refrigerator provides no active refrigeration benefit while electricity is unavailable.
- Room upgrades (`pantry`, `garage`, `kitchen`, `living_room`, `bedroom`, `materials_storage`, `water_reservoir`, `general_storage_expansion`) expand `base_storage` capacity or provide occupancy/defense/workshop benefits so no upgrade is useless.
- Containers inside unavailable/locked rooms cannot be accessed, withdrawn from, deposited into, or consumed from; stored items are **never silently deleted**.
- Distinguish **Total**, **Accessible**, **Reserved**, and **Inaccessible** shelter stock.
- If a room becomes unavailable while items inside it are reserved, prevent committing that reservation until the room is restored (preserving item conservation).
- Container capacity upgrades preserve existing items; capacity reductions never destroy overflow items.
- **Property Access**: The shelter encompasses the entire residential property (interior + front porch + front lawn + backyard + exterior garden + water collection area). Players move freely across the property as part of the `Home` team without starting an expedition.
- **Upgrade Camera Hooks**: Expose stable `FloorId`, `RoomId`, world `Bounds`, `RoomZones` geometry references, next-level specs, and active project state for Claude/Astra's architectural room-selection camera UI.

## Occupancy & Upgrades
- **Occupancy**: Solo starts with 1 companion NPC (included in baseline, no expansion required); multiplayer starts with 0 NPCs; +1 additional NPC capacity per 2 qualifying unlocked rooms (configurable baseline in `Config.luau`).
- **Upgrades**: Data-driven (`UpgradeId`, target, prerequisites, consumable Materials, reusable Tools, max level, concrete gameplay benefit). Host-only authority. Future labor/Energy requirements hook cleanly into `0.4.0`–`0.5.0`.
