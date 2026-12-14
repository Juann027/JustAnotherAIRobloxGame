# Economy Analysis & Simulation Summary (Version 0.3.0)

Generated from [survival_economy.py](file:///C:/Users/Juan/.gemini/antigravity/scratch/JustAnotherAIRobloxGame/simulations/survival_economy.py), which reads authoritative values directly from `src/shared/Config.luau`, `src/shared/ItemCatalog.luau`, and `src/server/WorldBuilder.luau`.

## 1. Deterministic Baseline (Current Source)
- **Backpack Capacity**: `8` slots per human player (`Config.BackpackCapacity`).
- **Daily Survival Demand**: `1` Food unit + `1` Water unit per survivor/day (`Config.Survival`).
- **Day 0 Supermarket Supply** (`24` physical pickups):
  - **Food**: `8` total units (`canned_beans` x2, `canned_soup` x2, `emergency_ration` x2 @ 2 units each)
  - **Water**: `8` total units (`water_bottle` x4, `water_gallon` x2 @ 2 units each)
  - **Luxury**: `4` items (`chocolate_bar` x2, `coffee_tin` x1, `candy_pack` x1)
  - **Materials**: `4` items (`wood_planks` x2, `metal_scrap` x1, `nails_box` x1)
  - **Tools**: `2` items (`toolbox` x1, `hammer` x1)
  - **Weapons**: `2` items (`baseball_bat` x1, `kitchen_knife` x1)
- **Shelter Storage Capacity**: `68` total slots across 6 containers (`general_crate`: 16, `food_cabinet`: 12, `water_container`: 12, `refrigerator`: 10, `tool_storage`: 10, `weapon_storage`: 8).

## 2. Seven-Day Demand vs. Day 0 Supply

| Group Profile | Daily Demand (F/W) | 7-Day Demand (F/W) | Est. Day 0 Haul* (F/W) | 6-Day Deficit (F/W) | Req. External Yield/Day (Days 2–7) |
|---|---|---|---|---|---|
| Solo (1 human + 1 companion NPC) | 2 / 2 | 14 / 14 | 7 / 7 | 7 / 7 | ~1.2F + 1.2W |
| 2 humans (0 starting NPCs) | 2 / 2 | 14 / 14 | 8 / 8 | 6 / 6 | ~1.0F + 1.0W |
| 3 humans (0 starting NPCs) | 3 / 3 | 21 / 21 | 8 / 8 | 13 / 13 | ~2.2F + 2.2W |
| 4 humans (0 starting NPCs) | 4 / 4 | 28 / 28 | 8 / 8 | 20 / 20 | ~3.3F + 3.3W |
| 2 humans + 2 recruited NPCs (Day 3+) | 2 -> 4 | 24 / 24 | 8 / 8 | 16 / 16 | ~2.7F + 2.7W |
| 4 humans + 2 recruited NPCs (Day 3+) | 4 -> 6 | 38 / 38 | 8 / 8 | 30 / 30 | ~5.0F + 5.0W |

*\*Behavioral assumption: players prioritize Food/Water in Day 0; capped by Supermarket's deterministic `8F / 8W` ceiling.*

## 3. Validated 0.3.0 Provisional Upgrade Costs
- **General Storage Expansion (`general_storage_expansion`)**:
  - **Level 1 (+4 slots on `general_crate`)**: `1 wood_planks` + `1 nails_box` + `1 reusable tool` (achievable on Day 1 from Supermarket).
  - **Level 2 (+4 slots on `general_crate`)**: `2 wood_planks` + `1 metal_scrap` + `1 nails_box` + `1 reusable tool` (achievable if materials are prioritized or scavenged).
- **Blocked Room Unlock (`blocked_room_unlock`)**:
  - `2 wood_planks` + `1 metal_scrap` + `1 reusable tool` (achievable on Day 1 if a player prioritizes materials; also testable via authorized dev unlock action).

## 4. Key Economy Risks & Future Design Implications
1. **4-Player Day 0 Bottleneck**: Fixed `8F / 8W` supermarket loot gives a 4-player party only **2 days** of food/water. Before `0.7.0` (7-day survival), Day 0 loot count should either scale lightly with player count or early Day 1–2 expeditions (`0.6.0`) must yield >= 3–4 F/W per trip.
2. **Initial Storage Headroom**: `68` starting slots is generous for Day 0 alone, which is acceptable in `0.3.0` while rooms can become temporarily unavailable (locking out Kitchen/Living Room containers). Storage pressure will tighten in `0.5.0`/`0.6.0` when bulk materials and expedition hauls accumulate.
3. **NPC Recruitment Upkeep (`0.4.0+`)**: Each recruited NPC adds `+1F / +1W` per day. An NPC must generate > `1F + 1W` equivalent value per day (via labor, production, or expeditions) to avoid accelerating starvation.
4. **Hypothetical Production Break-Even (`0.5.0+`, Not Yet Implemented)**: A Water Collector yielding `2W/day` or Agriculture yielding `2F/day` stabilizes 2 survivors permanently and is essential for 4-player + NPC parties in `0.7.0`.

*Note: All costs and capacities remain provisional until `0.5.0` Construction, `0.6.0` Expeditions/Trading, and `0.7.0` 7-Day Survival are playtested together. No artificial daily free-supply replenishment is used.*
