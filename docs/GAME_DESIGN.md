# Game design — working brief
Status: original owner requirements plus explicitly provisional design proposals. Public game name TBD.

## Core fantasy
1–4 survivors (2+ recommended) collect supplies during the collapse, manage a boarded-up suburban house by day, and survive supernatural threats at night. Physical interaction and cooperation matter; not a menu-only simulator or a monster shooter. Five planned episodes of seven days each; release Episode I only.

## Owner requirements
- Lobby with solo/group starts, persistent player XP/currency, cosmetics/shop and potential backpack upgrades.
- Day 0: vote for starting location; ties choose randomly among tied leaders. Four planned locations. 60 seconds to collect limited backpack inventory amid fleeing NPCs and chaos.
- Supermarket: high food/water, low/no weapons, low–medium luxury, medium tools. Gun Store: high weapons, little food/luxury/tools. Other locations proposed below.
- Transition to a partially sealed three-floor house on Day 1 (**Ground Floor**, **Upper Floor**, **Basement**, plus **Exterior** residential property: front lawn, porch, backyard, garden, and water collection area). Players may walk freely across the entire residential property while remaining on the Home team; leaving the house interior does not trigger an expedition. Every room supports individual upgrade progression (Level 0: Locked -> Level 1: Functional -> Level 2: Improved -> Level 3: Advanced), accessed through a dedicated architectural room-selection camera and interface. Solo starts with one NPC; multiplayer starts without NPCs. Host controls room expansions; one additional NPC per two rooms unlocked (exact counting baseline to validate).
- Storage & Inventory (updated 0.7.1): One centralized shared shelter inventory (`base_storage`) associated with a dedicated storage room (`storage_room`) is used for ordinary shelter management, production, trading, rationing, repairs, and construction. Personal backpacks are primarily used during Day Zero collection and expeditions (supplies transfer safely into base storage upon arrival/return, with overflow preserved in the backpack). Existing cabinets, shelves, and the refrigerator remain physical props/infrastructure; the refrigerator provides no active refrigeration benefit while electricity is unavailable.
- Daily phases: Dawn Rationing / Day / Sunset / Night. At Dawn (including Day 1), a mandatory host-controlled ration distribution phase allocates Food and Water portions independently per eligible survivor, resolves daily survival consequences once, and renews daily labor Energy accordingly (ordinary manual Eat/Drink HUD actions and backpack consumption bypasses are disabled). Day: allocate work, prepare and undertake expeditions (after dawn rationing), trade, repair and upgrade shelter. Separate work energy pools for home and expedition teams. Energy is not sprint stamina.
- Movement (updated 0.7.1): Slower, grounded shelter movement (`WalkSpeed = 9.6`, `SprintSpeed = 12.65`, configurable; to be revisited on the larger three-floor house).
- Interactions & Locking (updated 0.7.1): Immediate activation (`HoldDuration = 0`) for ordinary interactions with custom prompt presentation and object highlighting (replacing default Roblox `ProximityPrompt` UI). Doors and windows track Open/Closed, Locked/Unlocked, Damaged, and Barricaded/Reinforced states with hooks for short locking/unlocking minigames.
- Never leave house unattended; NPC may cover it, but a human player must be present within one in-game day. Game over if exceeded.
- One missed daily meal: reduced max health; one missed daily drink: reduced max stamina. Second consecutive missed day in either category: death. Track separately per survivor.
- Resources: Food, Water, Tools, Weapons, Luxury (high trader value), Energy (daily labor budget).
- Night (updated 0.7.1): Active vigilance — observe windows, inspect doors, monitor exterior areas, identify suspicious signals, and react to danger rather than playing a repetitive window-closing simulator. Future psychological horror distinguishes necessary observation from dangerous direct exposure to particular entities. Small perimeter fences and damaged walls do not provide supernatural-proof safety. Uncovered/open/broken windows expose the room when supernatural threats are active; expedition players must return or find shelter by night.
- NPCs provide labor and automation but consume supplies and may be manipulated or impostors.

## Provisional defaults to validate
- Remaining Day 0 sites: convenience store (high luxury, low food, medium water); hardware store (high tools/water, little food/weapons).
- One food portion and one water portion per survivor/day; standard food/water items (`canned_beans`, `canned_soup`, `water_bottle`) supply **two** individual survivor portions (preserving unused portions). Penalties -30% max HP and -40% max stamina, restore corresponding cap on consumption. Resolve once at Dawn Rationing, independently; do not double-charge expedition participants.
- Proposals under consideration (NOT approved for implementation yet): 11-day Episode I, unlockable 21-day Episode II, endless survival mode. See `docs/PLAYTEST_FEEDBACK.md`.
- Initial backpack 8 slots, max upgrade 10 accessible through gameplay as well as potential paid shortcut. Item stacking configurable; prototype uses simple single-slot pickups.
- Four work points per healthy survivor per day, adjustable.
- Proposed cycle 150s day, 45s dusk, 120s night; shortened development mode. Test duration and resource economy before locking.
- Separate Materials, Medicine, Ammo candidates for later milestones. Luxury trades and optional morale effects. More elaborate morale, classes, fuel and other systems are optional backlog, not release commitments.
- First supernatural threat: a telegraphed window incident with an actionable counter, no unavoidable random death. Distinguish exposure from merely looking; exact gaze penalty to be playtested. No random Day 0 deaths in prototype.
- Death: spectate; optional takeover of an eligible NPC later. Disconnect and host succession policies need testing.
- Monetization: cosmetics first, no survival immunity or exclusive capacity advantage; no real purchases in prototype.

## Art
Genuine Roblox low-poly, Kenney-like geometric simplicity, solid muted colors, flat/faceted shading, minimal geometry/textures. Owner produces final assets independently. Use inexpensive placeholders with stable asset keys and consistent scale/pivots. No mid/high-poly, realistic PBR, gratuitous gore or final art dependencies. Retro analog aesthetic is a proposal, not fixed lore.

## Open decisions
Public title, camera perspective, exact room capacity baseline, cycle lengths, resource quantities, expedition mechanics, gaze consequences, NPC behavior and paid products require playtesting/owner validation. For initial prototype use default Roblox third-person movement; do not lock camera or narrative permanently.
