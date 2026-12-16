---
id: INC-2026-12-15-03
date: 2026-12-15
milestone: "0.7.2"
status: fixed-verified
certainty: confirmed
agent: not attributable from Git (see agents/README)
origin: "87ffc0b (supermarket loot moved into SupermarketMap.luau)"
files: [simulations/survival_economy.py, docs/ECONOMY.md]
tags: [incident]
---
# Economy simulator read zero Day-0 loot and still printed conclusions

**Description.** The simulator parsed `SUPERMARKET_SPAWN_PLAN` out of WorldBuilder with a regular expression. 0.7.2 removed that table; the regex matched nothing and every result was computed with zero supermarket loot.

**Root cause.** Data was copied from source text by regex, and an empty match was treated as an empty table instead of an error.

**Consequences.** ECONOMY.md conclusions after 0.7.2 were wrong.

**Why it was missed.** Nothing checked the simulator's inputs; it ran without errors.

**Correction (0.7.3.1).** New `simulations/export_economy_data.luau` reads the real modules (ItemCatalog, Config, new `Shared/LootTables`, the built map's LootSlots). The simulator exits with code 2 on missing or unknown loot. Suburb loot moved to `Shared/LootTables`, and WorldBuilder spawns from it. Strategies × 1–4 players × 3 and 7 days. ECONOMY.md rewritten; balance advice is kept in its own section and not applied.

**Verification.** Simulator run (cloud): supermarket 12 food / 12 water, suburb 14/14, NPC pool 14/14. Feeding it an empty data file exits 2. A Lune test checks every LootTables item id.

**Prevention rule.** Tools read data from the game modules, never with regex over source.

**Related.** [[lessons/L-002-fail-loudly]]
