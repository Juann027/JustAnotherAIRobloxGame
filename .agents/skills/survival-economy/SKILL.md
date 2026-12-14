---
name: survival-economy
description: Food/water consumption rules, resource acquisition and sinks, NPC upkeep, labor/energy principles, and economy simulation methodology.
---

# Survival Economy Skill

## Core Rules (Authoritative in `Config.luau` & `SurvivalLogic.luau`)
- **Daily Demand**: 1 Food unit and 1 Water unit per survivor (human or NPC) per day.
- **Independent Penalties**: 1 missed Food day = -30% MaxHealth; 1 missed Water day = -40% MaxStamina; 2 consecutive missed days in either category = death. Consuming restores the affected cap.
- **Portion Preservation**: Multi-portion items (`emergency_ration` = 2 Food, `water_gallon` = 2 Water) preserve unused portions when consumed.
- **Luxury vs Food**: Luxury (`chocolate_bar`, `coffee_tin`, `candy_pack`) is a high-value barter resource, never ordinary Food.
- **Energy**: Daily labor budget for 0.4.0+ (home vs expedition pools), NOT a physical inventory item and NOT sprint stamina.

## Resource Flow & Sinks
- **Initial Acquisition**: Day 0 supermarket (24 physical pickups; predominantly Food/Water, plus Tools, Weapons, Luxury, Materials) constrained by 8-slot backpacks (stackable consumables, non-stackable tools/weapons).
- **Sinks**: Daily consumption (scales linearly with humans + NPCs), shelter upgrades/repairs (consumes Materials while preserving reusable Tools), and future trading.
- **No Artificial Refills**: Never add free daily supply replenishment to mask missing production/expedition systems.

## Simulation Methodology
- Run `python simulations/survival_economy.py` before locking upgrade costs, storage capacities, or group-size balance.
- Read actual constants from `src/shared/Config.luau`, `ItemCatalog.luau`, and `WorldBuilder.luau` (or explicitly document exact correspondence).
- Clearly separate deterministic math from player-behavior assumptions and hypothetical future systems (0.4.0–0.6.0).
- Record findings and provisional vs validated values in `docs/ECONOMY.md`.
