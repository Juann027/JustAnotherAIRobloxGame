# Roadmap — dependency-ordered gameplay milestones
Each milestone delivers substantial, usable gameplay functionality built only on completed foundational systems. Only Episode I ships in 1.0. Future episodes are out of scope. Multiplayer compatibility and server authority are maintained throughout.

| Version | Milestone | Focus |
|---|---|---|
| 0.1.0 | Initial Prototype | First playable vertical slice: Day 0 supermarket, shelter layout, basic cycle, inventory and rationing prototype. |
| 0.2.0 | Inventory & Resource Management | Item registry, real item-based backpacks & shelter containers, transfers/drops, portion-preserving food/water consumption, tools/weapons/luxury/materials, resource requirements & reservations, and server authorization fixes. |
| 0.3.0 | Shelter Management | Shelter state, room usability/safety, window/door maintenance, storage placement/capacity management, and house attendance rules. |
| 0.4.0 | Survivors & Labor | Solo companion, NPC recruitment/capacity, task assignment, daily labor energy budget (home vs expedition), consumption and behavior. |
| 0.5.0 | Construction & Production | Room unlocking/expansion, repairs, barricades, storage expansion and basic shelter production using reserved materials and tools. |
| 0.6.0 | Expeditions & Trading | Physical loot runs, NPC expeditions, return-by-night rules, traders and luxury trade valuation. |
| 0.7.0 | Integrated Seven-Day Survival | Full 7-day loop integrating resource economy, shelter maintenance, labor, construction, expeditions and survival consequences. |
| 0.8.0 | Psychological Horror & Entities | Multiple supernatural entities and anomalies, impostor uncertainty, NPC manipulation, clear counterplay and varied nights. |
| 0.9.0 | Multiplayer Sessions, Lobby & Metaprogression | 1–4 player parties, Day 0 location voting/ties, host succession, reserved session teleports, persistent XP/currency, shop and backpack upgrades. |
| 0.10.0 | Episode I Content Integration | All four Day 0 locations, full Episode I content and progression tuning. |
| 0.11.0 | Art & Experience | Final low-poly assets, lighting, atmosphere, audio, UI/UX, animations, visual effects and mobile controls. |
| 0.12.0 | Beta, Optimization & Monetization | Performance profiling, balancing, multi-client beta playtests and validated monetization. |
| 1.0.0 | Episode I Release | Owner-approved published build verified with 1–4 real clients, persistence and teleports. |

## 0.2.0 explicit scope (Gemini)
- Expanded `ItemCatalog` covering `Food`, `Water`, `Tools`, `Weapons`, `Luxury`, and `Materials` with stable IDs, stack limits, slot requirements, resource contributions, consumption properties, trade values, `AssetKey`, and gameplay tags.
- Item-based inventory and shelter container storage (single authoritative source of truth; derived aggregate totals; unique instance IDs for non-stackables, stacks for consumables).
- Backpack improvements: stacking, partial transfers, physical world dropping and pickup, capacity validation, duplication prevention, upgradeable capacity architecture.
- Reusable shelter containers: General Storage Crate, Food Storage Cabinet, Water Storage Container, Refrigerator, Tool Storage, Weapon Storage (logical containers with capacity, optional category restrictions, concurrent access safety).
- Validated transfers: World → Backpack, Backpack ↔ Container, Backpack ↔ Dropped World Item, Container → Container, Player → Player.
- Portion-preserving Food & Water consumption (consuming 1 unit from a 2-unit item preserves remaining portions).
- Resource requirement queries & reservation system (check, reserve, prevent consumption/withdrawal of reserved stock, release, commit; distinguishes reusable tools from consumable materials).
- Server-side authorization fixes for dev actions, match restarts, and dead-player interaction validation.
- Minimal functional testing HUD bindings and automated + Studio verification.
