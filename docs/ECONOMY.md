# Economy Analysis & Simulation Summary (Version 0.3.0)

Generated from [survival_economy.py](file:///C:/Users/Juan/.gemini/antigravity/scratch/JustAnotherAIRobloxGame/simulations/survival_economy.py), which reads authoritative values directly from `src/shared/Config.luau`, `src/shared/ItemCatalog.luau`, and `src/server/WorldBuilder.luau`.

## 1. Deterministic Baseline (Current Source)
- **Backpack Capacity**: `8` slots per human player (`Config.BackpackCapacity`).
- **Daily Survival Demand**: `1` Food unit + `1` Water unit per survivor/day (`Config.Survival`).
- **Day 0 Supermarket Supply** (`24` physical pickups — verified from `WorldBuilder.SUPERMARKET_SPAWN_PLAN`):
  - **Food**: `7` total units (`canned_beans` x2, `canned_soup` x1, `emergency_ration` x2 @ 2 units each) *(corrected from older 8F estimate)*
  - **Water**: `7` total units (`water_bottle` x3, `water_gallon` x2 @ 2 units each) *(corrected from older 8W estimate)*
  - **Luxury**: `4` items (`chocolate_bar` x2, `coffee_tin` x1, `candy_pack` x1)
  - **Materials**: `6` items (`wood_planks` x2, `metal_scrap` x1, `nails_box` x1, `seed_packet` x2)
  - **Tools**: `2` items (`toolbox` x1, `hammer` x1)
  - **Weapons**: `2` items (`baseball_bat` x1, `kitchen_knife` x1)
- **Shelter Storage Capacity**: `112` total slots across 10 containers (`general_crate`: 16, `food_cabinet`: 12, `water_container`: 12, `refrigerator`: 10, `tool_storage`: 10, `pantry_shelves`: 8, `garage_rack`: 8, `weapon_storage`: 8, `basement_materials_rack`: 12, `basement_water_tank`: 16).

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

## 5. Daily Energy, Productivity & Recruitment Tradeoffs (Version 0.4.0)
- **Provisional Energy Baseline**: `4` Energy points per healthy survivor per day (`Config.Energy.BaseDailyEnergy = 4`).
- **Deprivation & Injury Modifiers (Provisional)**: `1` missed food day (`-1E`), `1` missed water day (`-1E`), injury `<70%` HP (`-1E`), clamped to min `1E` while alive; `0E` when dead.
- **Implemented 0.4.0 Labor Sinks**:
  - `general_storage_expansion`: `2E` (`1E` with a `Carpenter` contributor)
  - `blocked_room_unlock`: `3E` (`2E` with a `Carpenter` contributor)
  - Shelter room maintenance/repair: `1E` (`Mechanic` efficiency modifier ready; skips wood cost on `Damaged` maintenance when applicable or reduces effort)
- **7-Day Recruitment & Energy Tradeoffs** (newly recruited NPC joins with `2E` on join day and requires `1F + 1W` at dusk):

| Strategy / Composition | 7-Day Energy | 7-Day Upkeep (F/W) | Efficiency (`E` per `1F+1W`) |
|---|---|---|---|
| Solo (1H + 1 Companion, no recruit) | 56E | 14 / 14 | 4.00E |
| Solo + Recruit 1 NPC on Day 2 | 78E | 20 / 20 | 3.90E |
| 2 Humans (no recruits) | 56E | 14 / 14 | 4.00E |
| 2 Humans + Recruit 1 NPC on Day 2 | 78E | 20 / 20 | 3.90E |
| 2 Humans + Recruit 1 NPC on Day 4 | 70E | 18 / 18 | 3.89E |
| 2 Humans + Day 2 Recruit (Deprived `-1E` avg) | 59E | 20 / 20 | 2.95E (-24% yield) |

- **Takeaways**:
  - Recruiting an NPC adds `+22E` over Days 2–7 for `+6F / +6W` upkeep. In `0.4.0`, that labor handles upgrades/maintenance and frees human players; in `0.5.0`–`0.6.0` (hypothetical), recruiting early is beneficial only if the extra/freed `4E/day` yields `> 1F + 1W/day` via production or expeditions.
  - Letting survivors become hungry or thirsty cuts Energy output by `25–50%` while upkeep remains `1F + 1W`, creating a downward spiral — keeping fewer healthy survivors is strictly more efficient than starving an overcrowded roster.

## 6. Construction, Room Progression & Renewable Production (Version 0.5.0)
- **Day 0 Supermarket Material Budget**: `2 wood_planks`, `1 metal_scrap`, `1 nails_box`, `2 seed_packet` (added in 0.5.0), `1 toolbox`, `1 hammer`.
- **Validated 0.5.0 Construction Costs (Provisional)**:
  - **Garden Lv1** (Exterior): `1 wood_planks + 1 nails_box + tool + 3E` (Day 1 achievable). Planting costs `1 seed_packet + 1 Water + 1E`; 2-day growth cycle yields `2` `fresh_vegetables` (`+1` with `Farmer`, `+1` per garden upgrade level).
  - **Water Collector Lv1** (Exterior): `1 wood_planks + 1 metal_scrap + tool + 3E` (Day 1 achievable). Collects `2` `collected_water` per collection day up to internal cap `4` (`+2` cap and `+1` yield per upgrade level).
  - **Room Unlock (Lv0 -> Lv1)**: `2 wood_planks + 1 metal_scrap + tool + 4E` (Day 1 achievable if materials are prioritized, at the cost of delaying Garden/Collector).
  - **Room Upgrade (Lv1 -> Lv2)**: `2 wood_planks + 1 nails_box + tool + 4E`; **(Lv2 -> Lv3)**: `2 wood_planks + 2 metal_scrap + 2 nails_box + tool + 6E` (intentionally requires `0.6.0` expeditions).
  - **Window Barricade / Door Reinforcement**: `1 wood_planks + 1 nails_box + tool + 2E`.
- **Corrected 7-Day Production Impact (Lv1 Garden + Lv1 Collector, finite 2 Day 0 seeds, 0 expeditions)**:
  - Because harvesting does **not** replenish seeds, Day 0's `2` `seed_packet`s cap Garden Lv1 at `2` harvests (`+4F`, `-2W` irrigation). Combined with `+8W` from Water Collector (4 active collection days) -> Net `+4F / +6W`.
  - **Solo (1H + 1NPC)**: `-3F / -1W` net over 7 days (requires expeditions or barter to bridge the gap).
  - **2 Humans**: `-3F / -1W` net over 7 days.
  - **4 Humans**: `-17F / -15W` net over 7 days (requires expeditions, NPC runs, and barter).

## 7. Playable Survival Sandbox: Expeditions, Finite Seeds & Barter Recovery (Version 0.6.0)
- **Physical Expedition — Abandoned Suburban Property (Finite per Match)**: `18` physical pickups (`6F`, `6W`, `3 seed_packet`, `4 wood_planks`, `3 metal_scrap`, `2 nails_box`, `1 toolbox`, `2 Luxury`).
- **NPC Expeditions (Finite Server Budget)**: `10` bounded scavenging draws per match (`4F`, `4W`, `2 seed_packet`, `4 Materials`), costing `2E` + timed duration (`Scavenger` profession draws `+1` bonus item when budget permits).
- **Basic Barter Trader (Finite Luxury Exchange)**: Finite offers exchanging Luxury items (`chocolate_bar`, `coffee_tin`, `candy_pack`) for Food, Water, Seeds, Materials, or a Tool — provides a recovery path without infinite trade loops.
- **Recovery Path Evaluation (assuming realistic 75% Day 0 haul + 1–2 expeditions + Lv1 production)**:
  - **3-Day Sandbox**: Solo (`+5F/+6W`), 2 Humans (`+6F/+7W`), and 4 Humans (`+1F/+2W`) are all viable.
  - **7-Day Episode**: Solo (`+3F/+6W`) and 2 Humans (`+4F/+7W`) are viable; 4 Humans (`-5F/-2W` before extra barter/NPC runs) intentionally requires combining expeditions, NPC scavenging, Luxury barter, and Garden/Collector upgrades.

## 8. Seven-Day Strategy Matrix & Balance Tuning (Version 0.7.0)
- **Simulation Audit**: Evaluating Solo (`1H+1NPC`), 2H, 3H, and 4H across 6 strategies (Conservative, Agricultural, Expedition-Focused, Barter+Balanced, Early Construction, Early Recruitment) showed:
  - **Solo & 2 Humans**: Healthy tradeoffs — passive/conservative play starves (`-3F/-3W`), early room unlocks or early recruitment are razor-thin (`-1F/+2W`), while Agricultural (`+1F/+2W`), Expedition-Focused (`+3F/+6W`), and Barter+Balanced (`+5F/+9W`) survive all 7 days with no single dominant strategy.
  - **3–4 Humans Bottleneck Detected**: Previously, finite raw supply (`21F/21W`) left 4-Human groups (`28F/28W` demand) in an unavoidable deficit (`-9F/-5W`) without Lv2–3 production.
- **Targeted 0.7.0 Tuning (Provisional, No Free Daily Supplies)**:
  - Added `+1 emergency_ration` (`+2F`) and `+1 water_gallon` (`+2W`) to the finite `Expedition_AbandonedSuburb` site (`27` finite props total) and `+2 emergency_ration`, `+2 water_gallon`, `+2 seed_packet` to the finite NPC scavenging pool (`20` draws total).
  - Combined with 4-Human labor (`16E/day`) enabling early **Garden Lv2** (`2` simultaneous plots) and **Water Collector Lv2** (`3W/day`), 3-Human and 4-Human co-op now have viable 7-day recovery paths while keeping Solo/2H tight.
- **Pacing Tuning**: Kept standard `Day = 150s`, `Sunset = 45s`, shortened calm `SandboxNightDuration` to `12s` (`4s` in FastMode), and defaulted `Config.Sandbox.DefaultEpisodeMode = "SevenDay"` (with `ThreeDay` toggleable).

## 9. Two-Person Food & Water Items & Dawn Rationing Economy (Version 0.7.1 — Provisional)
- **Portion Changes (`ItemCatalog.luau`)**:
  - Standard items now supply **2 individual survivor portions** each: `canned_beans` (`2F`), `canned_soup` (`2F`), `water_bottle` (`2W`). Unused portions are preserved across storage and transfers.
  - Larger multi-portion packs scale proportionally without blindly doubling: `emergency_ration` (`3F`), `water_gallon` (`3W`).
  - Produced renewable items remain **1 portion** each: `fresh_vegetables` (`1F`), `collected_water` (`1W`), preserving Garden & Water Collector balance.
  - Luxury barter offers (`barter_choc_food`, `barter_choc_water`) adjusted from `2x` to `1x` item so each trade still yields `2F` / `2W` rather than accidentally doubling to `4F` / `4W`.
- **Resource Availability Impact (Read from `Config.luau`, `ItemCatalog.luau`, `WorldBuilder.luau`)**:
  - **Day 0 Supermarket**: `12F` (`canned_beans` x2 = 4F, `canned_soup` x1 = 2F, `emergency_ration` x2 = 6F) and `12W` (`water_bottle` x3 = 6W, `water_gallon` x2 = 6W) — up from `7F / 7W`.
  - **Abandoned Suburban Property (Physical Expedition, finite)**: `14F` (`canned_beans` x2, `canned_soup` x2, `emergency_ration` x2) and `14W` (`water_bottle` x4, `water_gallon` x2).
  - **NPC Scavenging Pool (finite)**: `14F` and `14W` across finite draws.
- **Group Scenario Comparison (Provisional — Do Not Lock Final Values Yet)**:
  - **Solo (`1H + 1NPC = 2`, 70% Day 0 haul ~ `8F / 8W`)**: Comfortably clears a 3-day match (`6F / 6W` demand) with room for construction/exploration; 7-day match (`14F / 14W` demand) still requires at least 1 expedition or renewable production.
  - **2 Humans (`2`, 85% Day 0 haul ~ `10F / 10W`)**: Strong 3-day foundation; 7-day match (`14F / 14W`) requires 1 expedition or production.
  - **4 Humans (`4`, 100% Day 0 haul = `12F / 12W`)**: Covers exact 3-day demand (`12F / 12W`) with zero waste; 7-day match (`28F / 28W`) requires expeditions, production, and barter.
- **Next Balance Pass**: Because `12F / 12W` on Day 0 + `14F / 14W` at Abandoned Suburb makes Solo/2-player noticeably more forgiving, Supermarket/Expedition item counts should be revisited once the larger three-floor house, active nighttime vigilance, and Phase II horror threats are playtested.

*Note: All costs, capacities, Energy modifiers, expedition pools, and barter offers remain provisional until Phase II psychological horror (`0.8.x`) is integrated. No artificial daily free-supply replenishment is used.*
