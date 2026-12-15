# Economy (0.7.3.1)

Source: `python3 simulations/survival_economy.py` (needs Lune; `LUNE=/path/to/lune` if it is not on PATH).
The simulator reads the game itself through `simulations/export_economy_data.luau`: ItemCatalog, Config, `Shared/LootTables` and the LootSlots of the generated map. A missing or unknown loot entry stops it with exit code 2.

> **Correction.** The tables that stood here until 0.7.3 were produced by a script that parsed `WorldBuilder.luau` with regular expressions. After 0.7.2 moved the supermarket loot into `SupermarketMap.luau`, that script read **0 Day-0 loot** without failing, and the old conclusions (7F/7W supermarket, 10 shelter containers with 112 slots, "Solo starvation spiral", "4 humans in unavoidable deficit") no longer described the game. They are removed. See [INC-2026-12-15-03](knowledge/incidents/INC-2026-12-15-03-economy-simulator.md).

## Data read from the game (Config.Version still says 0.7.1)

| Source | Items | Food / Water portions |
|---|---|---|
| Day 0 supermarket (24 LootSlots) | 24 | 12F / 12W |
| Abandoned Suburb (`LootTables.AbandonedSuburb`) | 27 | 14F / 14W |
| NPC scavenging pool (`Config.Expedition.NpcLootPool`) | 20 | 14F / 14W |
| **Finite total, before barter and production** | | **40F / 40W** |

- Demand: 1F + 1W per survivor per day at dawn; 2 missed days in a row kill.
- Luxury for barter: 6 items (supermarket + suburb). Each offer has stock 2.
- Garden Lv1: 3E + 1 wood + 1 nails + tool; a plot gives 2 vegetables after 2 days (1 seed + 1W + 1E).
- Water collector Lv1: 3E + 1 wood + 1 metal + tool; 2W per day.
- Recruitment costs no items; it needs qualifying rooms (2 extra rooms per NPC above a baseline of 2).

## Results (worst of 25 NPC-draw seeds; assumptions printed by the script)

| Group | 3 days | 7 days |
|---|---|---|
| 1 human + companion | Every strategy that takes some food and water on Day 0 is comfortable. Taking only materials on Day 0 kills both survivors by dawn of day 2. | Same: food-and-water-first ends with 12F/12W left; materials-only Day 0 is lethal. |
| 2 humans | Every strategy is comfortable. | Every strategy survives; early recruitment misses 2 portions in the worst seed. |
| 3 humans | Every strategy is comfortable. | Every strategy survives; food-and-water-first ends with 5F/5W. |
| 4 humans | Every strategy is comfortable (the supermarket alone covers 4 × 3 days). | Food-and-water-first and expedition-only miss 4 portions; production, barter, recruitment or the balanced mix close the gap. |

What this means for design: the finite supply (40F/40W) covers 4 survivors for 7 days with 12 portions to spare, so groups of 1–3 are rarely under food pressure. The real constraint is the 8-slot backpack on Day 0, which decides whether a solo player can afford materials at all.

## Balance recommendations (not applied; for the owner to decide)

1. The 3-day mode puts no food pressure on any group size. If pressure is intended, reduce Day-0 portions or scale them with player count.
2. Solo Day 0 is a trap when materials are taken first (one backpack cannot hold both). A short in-game hint, or a slightly larger solo backpack, would avoid a silent loss.
3. Groups of 1–3 finish 7 days with large surpluses under almost every strategy. Production and recruitment are optional rather than needed; consider lowering the suburb or NPC pool for small groups.
4. `Config.Version` still reads `0.7.1`.

Provisional until playtested: all values above are model results, not live play.
