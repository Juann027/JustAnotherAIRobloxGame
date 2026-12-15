---
name: survival-economy
description: Food/water consumption rules, resource acquisition and sinks, NPC upkeep, labor/energy principles, and economy simulation methodology.
---

# Survival Economy Skill

## Core Rules (Authoritative in `Config.luau`, `ItemCatalog.luau` & `SurvivalLogic.luau`)
- **Daily Demand**: 1 Food portion and 1 Water portion per survivor (human or NPC) per day, distributed during the mandatory host-controlled **Dawn Rationing** phase (including Day 1). Ordinary manual Eat/Drink HUD actions and backpack consumption bypasses are disabled.
- **Two-Person Standard Items (0.7.1)**: Standard food/water items (`canned_beans`, `canned_soup`, `water_bottle`) supply **2** individual survivor portions; larger packs (`emergency_ration`, `water_gallon`) supply **3** portions; produced items (`fresh_vegetables`, `collected_water`) supply **1** portion each. Unused portions are always preserved.
- **Independent Penalties**: 1 missed Food day = -30% MaxHealth; 1 missed Water day = -40% MaxStamina; 2 consecutive missed days in either category = death. Consuming restores the affected cap. Daily survival consequences resolve once on Dawn Ration confirmation, immediately before renewing daily labor Energy.
- **Luxury vs Food**: Luxury (`chocolate_bar`, `coffee_tin`, `candy_pack`) is a high-value barter resource, never ordinary Food.
- **Energy**: Daily labor budget (home vs expedition pools), NOT a physical inventory item and NOT sprint stamina.

## Resource Flow & Sinks
- **Initial Acquisition**: Day 0 supermarket (24 physical pickups; predominantly Food/Water, plus Tools, Weapons, Luxury, Materials) constrained by 8-slot backpacks (stackable consumables, non-stackable tools/weapons).
- **Sinks**: Daily consumption (scales linearly with humans + NPCs), shelter upgrades/repairs (consumes Materials while preserving reusable Tools), and future trading.
- **No Artificial Refills**: Never add free daily supply replenishment to mask missing production/expedition systems.

## Simulation Methodology
- Run `python3 simulations/survival_economy.py` (needs `lune` on PATH or `LUNE=<path>`) before locking upgrade costs, storage capacities, or group-size balance.
- The simulator reads data only through `simulations/export_economy_data.luau`, which requires the real modules (`Config`, `ItemCatalog`, `LootTables`, map LootSlots). Never parse source text with regex. Missing or unknown loot must fail (exit code 2), not read as zero. Put new expedition loot in `src/shared/LootTables.luau`.
- Clearly separate deterministic math from player-behavior assumptions and hypothetical future systems (0.4.0–0.6.0).
- Record findings and provisional vs validated values in `docs/ECONOMY.md`.
