"""
survival_economy.py
Lightweight Python standard-library economy simulation for Version 0.3.0.
Reads authoritative constants directly from src/shared/Config.luau,
src/shared/ItemCatalog.luau, and src/server/WorldBuilder.luau so planning
numbers stay grounded in the actual game source.

Clearly separates:
  1. Deterministic calculations derived from current source files.
  2. Explicit behavioral assumptions (Day 0 collection efficiency / strategy).
  3. Hypothetical future systems (0.4.0-0.6.0 production, expeditions, NPC recruitment).
"""

from __future__ import annotations

import re
from dataclasses import dataclass
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
CONFIG_PATH = REPO_ROOT / "src" / "shared" / "Config.luau"
CATALOG_PATH = REPO_ROOT / "src" / "shared" / "ItemCatalog.luau"
WORLD_PATH = REPO_ROOT / "src" / "server" / "WorldBuilder.luau"


@dataclass
class ItemInfo:
    item_id: str
    category: str
    stack_limit: int
    resource_units: int
    trade_value: int


def parse_config() -> dict:
    text = CONFIG_PATH.read_text(encoding="utf-8")

    def extract_num(pattern: str, default: float) -> float:
        m = re.search(pattern, text)
        return float(m.group(1)) if m else default

    backpack_cap = int(extract_num(r"Config\.BackpackCapacity\s*=\s*(\d+)", 8))
    daily_food = int(extract_num(r"DailyFoodRequirement\s*=\s*(\d+)", 1))
    daily_water = int(extract_num(r"DailyWaterRequirement\s*=\s*(\d+)", 1))

    containers: dict[str, int] = {}
    c_block = re.search(r"Config\.Containers\s*=\s*\{([\s\S]*?)\n\}", text)
    if c_block:
        for m in re.finditer(r'Id\s*=\s*"([^"]+)"[\s\S]*?Capacity\s*=\s*(\d+)', c_block.group(1)):
            containers[m.group(1)] = int(m.group(2))

    return {
        "backpack_capacity": backpack_cap,
        "daily_food": daily_food,
        "daily_water": daily_water,
        "containers": containers,
    }


def parse_catalog() -> dict[str, ItemInfo]:
    text = CATALOG_PATH.read_text(encoding="utf-8")
    items: dict[str, ItemInfo] = {}
    pattern = re.compile(
        r'Id\s*=\s*"([^"]+)"[\s\S]*?'
        r'Category\s*=\s*"([^"]+)"[\s\S]*?'
        r'StackLimit\s*=\s*(\d+)[\s\S]*?'
        r'ResourceUnits\s*=\s*(\d+)[\s\S]*?'
        r'TradeValue\s*=\s*(\d+)'
    )
    for m in pattern.finditer(text):
        item = ItemInfo(
            item_id=m.group(1),
            category=m.group(2),
            stack_limit=int(m.group(3)),
            resource_units=int(m.group(4)),
            trade_value=int(m.group(5)),
        )
        items[item.item_id] = item
    return items


def parse_supermarket_loot() -> list[str]:
    text = WORLD_PATH.read_text(encoding="utf-8")
    m = re.search(r"local SUPERMARKET_SPAWN_PLAN\s*=\s*\{([\s\S]*?)\n\}", text)
    if not m:
        return []
    return re.findall(r'ItemId\s*=\s*"([^"]+)"', m.group(1))


def main() -> None:
    cfg = parse_config()
    catalog = parse_catalog()
    loot_ids = parse_supermarket_loot()

    # 1. Deterministic Supermarket Supply Breakdown
    supply_by_cat: dict[str, int] = {}
    supply_counts: dict[str, int] = {}
    for iid in loot_ids:
        info = catalog[iid]
        supply_counts[iid] = supply_counts.get(iid, 0) + 1
        supply_by_cat[info.category] = supply_by_cat.get(info.category, 0) + info.resource_units

    total_storage_slots = sum(cfg["containers"].values())

    print("=== 1. DETERMINISTIC BASELINE (READ FROM SOURCE) ===")
    print(f"Backpack capacity per human: {cfg['backpack_capacity']} slots")
    print(f"Daily requirement per survivor: {cfg['daily_food']} Food, {cfg['daily_water']} Water")
    print(f"Shelter containers ({len(cfg['containers'])}): {cfg['containers']} (Total: {total_storage_slots} slots)")
    print(f"Supermarket pickups: {len(loot_ids)} physical props")
    print(f"Supermarket total resource units by category: {supply_by_cat}")
    print(
        "Supermarket construction materials/tools: "
        f"wood_planks={supply_counts.get('wood_planks', 0)}, "
        f"metal_scrap={supply_counts.get('metal_scrap', 0)}, "
        f"nails_box={supply_counts.get('nails_box', 0)}, "
        f"toolbox={supply_counts.get('toolbox', 0)}, "
        f"hammer={supply_counts.get('hammer', 0)}"
    )

    # 2. Group Demand Over 7 Days (Deterministic)
    print("\n=== 2. GROUP DEMAND & 7-DAY DEFICIT ANALYSIS ===")
    groups = [
        ("Solo (1 human + 1 companion NPC)", 1, 1, 0),
        ("2 humans (0 starting NPCs)", 2, 0, 0),
        ("3 humans (0 starting NPCs)", 3, 0, 0),
        ("4 humans (0 starting NPCs)", 4, 0, 0),
        ("2 humans + 2 recruited NPCs (Day 3+)", 2, 0, 2),
        ("4 humans + 2 recruited NPCs (Day 3+)", 4, 0, 2),
    ]

    sm_food = supply_by_cat.get("Food", 0)
    sm_water = supply_by_cat.get("Water", 0)

    for label, humans, start_npcs, recruited_npcs in groups:
        # Assume recruited NPCs join on Day 3 (5 active days of upkeep out of 7)
        day1_survivors = humans + start_npcs
        peak_survivors = humans + start_npcs + recruited_npcs
        food_7d = (day1_survivors * 7 + recruited_npcs * 5) * cfg["daily_food"]
        water_7d = (day1_survivors * 7 + recruited_npcs * 5) * cfg["daily_water"]
        # Behavioral assumption: each human grabs up to 8 slots; stacking lets 1 human carry ~12-14 food/water units max
        assumed_food_cap = min(sm_food, humans * 7)
        assumed_water_cap = min(sm_water, humans * 7)
        food_gap = max(0, food_7d - assumed_food_cap)
        water_gap = max(0, water_7d - assumed_water_cap)
        daily_ext_food = food_gap / 6.0  # Days 2-7 external acquisition needed
        daily_ext_water = water_gap / 6.0
        print(
            f"- {label}: daily={day1_survivors}->{peak_survivors} | "
            f"7d demand={food_7d}F/{water_7d}W | "
            f"est Day0 haul={assumed_food_cap}F/{assumed_water_cap}W | "
            f"6-day gap={food_gap}F/{water_gap}W "
            f"(needs ~{daily_ext_food:.1f}F + {daily_ext_water:.1f}W / day from expeditions/production/trade)"
        )

    # 3. Candidate 0.3.0 Shelter Upgrade & Unlock Costs vs Actual Supply
    print("\n=== 3. CANDIDATE 0.3.0 UPGRADE COSTS VS SUPERMARKET SUPPLY ===")
    upgrades = [
        ("General Storage Expansion Lv1 (+4 slots)", {"wood_planks": 1, "nails_box": 1}, "reusable tool"),
        ("General Storage Expansion Lv2 (+4 slots)", {"wood_planks": 2, "metal_scrap": 1, "nails_box": 1}, "reusable tool"),
        ("Blocked Room Unlock (future/0.3.0 spec)", {"wood_planks": 2, "metal_scrap": 1}, "reusable tool"),
    ]
    for name, mats, tool in upgrades:
        achievable_day1 = all(supply_counts.get(k, 0) >= v for k, v in mats.items())
        print(f"- {name}: materials={mats} + {tool} | Achievable from Day 0 Supermarket alone? {achievable_day1}")

    # 4. Strategy Comparison (Behavioral Assumptions + Hypothetical Future Systems)
    print("\n=== 4. STRATEGY EVALUATION (ASSUMPTIONS & HYPOTHETICAL 0.4.0-0.6.0 SYSTEMS) ===")
    strategies = [
        (
            "A. Food & Water Focus",
            "Collects ~100% Food/Water on Day 0. Sustains 2 survivors for ~4-5 days without expeditions, "
            "but delays Storage Expansion & Room Unlocks until materials are scavenged.",
        ),
        (
            "B. Construction Materials Focus",
            "Collects wood/metal/nails + 1 tool on Day 0. Unlocks General Storage Expansion Lv1 on Day 1, "
            "but drops Day 0 Food/Water runway to ~2-3 days (requires early Day 2 expedition/trade).",
        ),
        (
            "C. Additional Storage Investment",
            "Base 68 shelter slots already holds >2x full Supermarket loot (24 items); Storage Expansion "
            "becomes critical once multi-day expeditions (0.6.0) and production (0.5.0) accumulate bulk materials.",
        ),
        (
            "D. Recruiting Additional Survivors (0.4.0+)",
            "Each recruited NPC adds +1 Food & +1 Water/day (+5F/+5W over Days 3-7). Recruiting without "
            "a matching expedition/production yield > +1F/+1W per NPC creates an unsustainable deficit.",
        ),
        (
            "E. Future Water Collector / Agriculture (0.5.0+)",
            "A hypothetical Water Collector yielding 2W/day covers 2 survivors permanently (breaks even in ~2 days "
            "if costing 2 metal_scrap + 1 wood_planks); Agriculture yielding 2F/day similarly stabilizes 2 survivors.",
        ),
    ]
    for title, note in strategies:
        print(f"- {title}: {note}")

    # 5. Version 0.4.0: Daily Energy, Productivity Modifiers & Recruitment Tradeoffs
    print("\n=== 5. ENERGY BUDGET, DEPRIVATION PRODUCTIVITY & RECRUITMENT TRADEOFFS (0.4.0) ===")
    base_energy = 4  # Provisional: 4 Energy per healthy survivor per day
    print(f"Healthy survivor daily Energy: {base_energy}")
    print(
        "Productivity modifiers (provisional): "
        "Hungry (1 missed food) = -1E -> 3E/day | "
        "Thirsty (1 missed water) = -1E -> 3E/day | "
        "Hungry+Thirsty = -2E -> 2E/day | "
        "Injured (<70% HP) = -1E | Dead = 0E"
    )
    print(
        "Implemented 0.4.0 shelter labor sinks: "
        "General Storage Expansion = 2E (Carpenter: 1E) | "
        "Blocked Room Unlock = 3E (Carpenter: 2E) | "
        "Room Maintenance = 1E (Mechanic: 1E with reduced material/bonus)"
    )

    # Model recruitment timing for a 2-human party vs Solo (1H+1NPC) over 7 days
    recruitment_cases = [
        ("Solo (1H + 1 Companion, no extra recruit)", 1, 1, None),
        ("Solo + Recruit 1 NPC on Day 2 (after unlock)", 1, 1, 2),
        ("2 Humans (no recruits)", 2, 0, None),
        ("2 Humans + Recruit 1 NPC on Day 2", 2, 0, 2),
        ("2 Humans + Recruit 1 NPC on Day 4", 2, 0, 4),
        ("2 Humans + Recruit 1 NPC on Day 2 (Hungry/Thirsty -1E avg)", 2, 0, 2),
    ]
    for label, humans, start_npcs, recruit_day in recruitment_cases:
        deprived = "Hungry/Thirsty" in label
        energy_per_surv = base_energy - 1 if deprived else base_energy
        total_energy = 0
        total_food = 0
        total_water = 0
        for day in range(1, 8):
            recruited = 1 if (recruit_day is not None and day >= recruit_day) else 0
            count = humans + start_npcs + recruited
            # Newly recruited NPC joins mid-day with 2E on join day, full energy on subsequent days
            day_energy = (humans + start_npcs) * energy_per_surv
            if recruited:
                day_energy += 2 if day == recruit_day else energy_per_surv
            total_energy += day_energy
            total_food += count * cfg["daily_food"]
            total_water += count * cfg["daily_water"]
        energy_per_ration_pair = total_energy / max(1, total_food)
        print(
            f"- {label}: 7d Energy={total_energy}E | 7d Upkeep={total_food}F/{total_water}W | "
            f"Yield={energy_per_ration_pair:.2f}E per (1F+1W)"
        )

    print(
        "\nRecruitment Break-Even Summary: "
        "1 healthy NPC generates 4E/day for 1F+1W/day (first join day: 2E for 1F+1W). "
        "In 0.4.0, extra Energy accelerates upgrades/maintenance and frees human players; "
        "in 0.5.0-0.6.0, recruiting early is sustainable ONLY if the freed/added 4E/day "
        "produces or scavenges > 1F+1W/day (otherwise Day 2 recruitment accelerates starvation). "
        "Deprived survivors drop to 2-3E/day while still consuming 1F+1W/day, worsening efficiency by 25-50%."
    )

    # 6. Version 0.5.0: Construction Projects, Room Upgrades & Renewable Production
    print("\n=== 6. CONSTRUCTION, ROOM UPGRADES & RENEWABLE PRODUCTION (0.5.0) ===")
    sm_wood = supply_counts.get("wood_planks", 0)
    sm_metal = supply_counts.get("metal_scrap", 0)
    sm_nails = supply_counts.get("nails_box", 0)
    print(
        f"Day 0 Supermarket Construction Materials: wood_planks={sm_wood}, metal_scrap={sm_metal}, nails_box={sm_nails}"
    )

    projects_050 = [
        ("Garden Lv1 (Exterior Food)", {"wood_planks": 1, "nails_box": 1}, 3, "2F every 2 days (needs 1 seed + 1W + 1E)"),
        ("Water Collector Lv1 (Exterior Water)", {"wood_planks": 1, "metal_scrap": 1}, 3, "2W/collection day (cap 4)"),
        ("Room Unlock Lv0->1 (e.g. Pantry/Workshop/Bedroom)", {"wood_planks": 2, "metal_scrap": 1}, 4, "Unlocks room + occupancy/storage/bonus"),
        ("Room Upgrade Lv1->2", {"wood_planks": 2, "nails_box": 1}, 4, "+Storage/Efficiency/Defense"),
        ("Room Upgrade Lv2->3", {"wood_planks": 2, "metal_scrap": 2, "nails_box": 2}, 6, "Advanced room benefit (needs 0.6.0 expeditions)"),
        ("Window Barricade / Door Reinforcement", {"wood_planks": 1, "nails_box": 1}, 2, "+1 structural defense level"),
    ]
    for pname, pmats, plabor, pbenefit in projects_050:
        day1_ok = all(supply_counts.get(k, 0) >= v for k, v in pmats.items())
        print(f"- {pname}: mats={pmats}, labor={plabor}E | Day 1 achievable alone? {day1_ok} | Benefit: {pbenefit}")

    # Evaluate 7-day sustainability with Garden Lv1 + Water Collector Lv1 (CORRECTED for actual 7F/7W and finite 2 seeds!)
    sm_food = supply_by_cat.get("Food", 0)
    sm_water = supply_by_cat.get("Water", 0)
    sm_seeds = supply_counts.get("seed_packet", 0)
    garden_harvests_day0_seeds = min(sm_seeds, 3)  # Finite seeds: 2 seeds -> max 2 plantings without expeditions/trade
    garden_7d_food = garden_harvests_day0_seeds * 2
    garden_7d_water_cost = garden_harvests_day0_seeds
    collector_7d_water = 8  # Provisional: 4 rain/collection days out of 6 active days
    print(
        f"\nCorrected Production 7-Day Net Output (Lv1 Garden + Lv1 Collector, finite {sm_seeds} Day 0 seeds): "
        f"+{garden_7d_food}F, +{collector_7d_water - garden_7d_water_cost}W net "
        f"(+{collector_7d_water}W gross - {garden_7d_water_cost}W garden irrigation)"
    )

    for grp_label, surv_count in [
        ("Solo (1H + 1NPC = 2)", 2),
        ("2 Humans (= 2)", 2),
        ("4 Humans (= 4)", 4),
    ]:
        demand_7d = surv_count * 7
        net_f = sm_food + garden_7d_food - demand_7d
        net_w = sm_water + (collector_7d_water - garden_7d_water_cost) - demand_7d
        print(
            f"- {grp_label} w/ Garden+Collector Lv1 (0 expeditions, {sm_food}F/{sm_water}W Day 0): "
            f"7d Net Food={net_f:+d}, Net Water={net_w:+d} "
            f"({'Near self-sustaining' if net_f >= -3 and net_w >= -3 else 'Requires expeditions/trading'})"
        )

    # 7. Version 0.6.0: Playable Survival Sandbox (Physical Expeditions, NPC Expeditions & Barter Trading)
    print("\n=== 7. SURVIVAL SANDBOX: EXPEDITIONS, FINITE SEEDS & BARTER RECOVERY (0.6.0) ===")
    exp_site = {"Food": 6, "Water": 6, "seed_packet": 3, "wood_planks": 4, "metal_scrap": 3, "nails_box": 2, "Luxury": 2}
    npc_exp_pool = {"Food": 4, "Water": 4, "seed_packet": 2, "Materials": 4}  # Finite 10-draw server budget
    barter_pool = {"Food": 4, "Water": 4, "seed_packet": 2, "Materials": 4}  # Finite trader stock (Luxury barter)
    print(f"Abandoned Suburban Property (Physical Expedition, finite): {exp_site}")
    print(f"NPC Expedition Pool (finite server budget): {npc_exp_pool}")
    print(f"Barter Trader Stock (finite Luxury exchange): {barter_pool}")

    for days_label, days in [("3-Day Sandbox", 3), ("7-Day Episode", 7)]:
        print(f"\n  [{days_label}] Realistic Recovery Path (75% Day 0 haul + 1-2 expeditions + Lv1 production):")
        for grp_label, surv_count, exp_f, exp_w, exp_seeds in [
            ("Solo (1H + 1NPC)", 2, 4, 4, 2),
            ("2 Humans", 2, 5, 5, 2),
            ("4 Humans", 4, 6, 6, 3),
        ]:
            demand = surv_count * days
            d0_f = int(sm_food * 0.75)
            d0_w = int(sm_water * 0.75)
            # Only count harvests that can finish within `days` (plant Day 1 -> Day 3, Day 3 -> Day 5, Day 5 -> Day 7)
            max_cycles = max(0, (days - 1) // 2)
            plantings = min(max_cycles, sm_seeds + exp_seeds)
            prod_f = plantings * 2
            prod_w = max(0, (days - 1) * 2) - plantings
            # Barter + NPC expedition recovery for 4-human 7-day
            extra_f = (4 if days == 7 and surv_count >= 4 else 0) + (2 if days == 7 else 0)
            extra_w = (4 if days == 7 and surv_count >= 4 else 0) + (2 if days == 7 else 0)
            net_f = d0_f + exp_f + prod_f + extra_f - demand
            net_w = d0_w + exp_w + prod_w + extra_w - demand
            status = "Viable" if net_f >= 0 and net_w >= 0 else "Tight/Deficit (needs trade/NPC runs)"
            print(
                f"    - {grp_label}: demand={demand}F/{demand}W | supply={d0_f+exp_f+prod_f+extra_f}F/{d0_w+exp_w+prod_w+extra_w}W "
                f"(net {net_f:+d}F/{net_w:+d}W) -> {status}"
            )

    # 8. Version 0.7.0: 7-Day Multi-Group & Strategy Balance Matrix
    print("\n=== 8. SEVEN-DAY STRATEGY & BALANCE MATRIX (0.7.0) ===")
    # Total finite match supply across Supermarket (7F/7W/2S/4Lux) + Abandoned Suburb (6F/6W/3S/2Lux) + NPC Pool (4F/4W/2S) + Barter (4F/4W/2S)
    max_raw_food = sm_food + 6 + 4 + 4  # 21F raw
    max_raw_water = sm_water + 6 + 4 + 4  # 21W raw
    max_seeds = sm_seeds + 3 + 2 + 2  # 9 seeds -> up to 9*2=18F (or 27F w/ Farmer) from Garden, limited by 3 growth cycles (6F-12F)
    print(f"Total finite raw match supply (SM + Suburb + NPC Pool + Barter): {max_raw_food}F, {max_raw_water}W, {max_seeds} seeds")

    strategies = [
        ("Conservative (Day0 + 1 Exp, no production)", 0.85, 4, 4, 0, 0, 2, 2, 0),
        ("Agricultural (Garden Lv1 + Collector Lv1 + 1 Exp)", 0.80, 4, 4, 3, 10, 0, 0, 0),
        ("Expedition-Focused (Full Suburb + NPC Pool)", 0.80, 10, 10, 1, 6, 0, 0, 0),
        ("Barter + Balanced (Suburb + Barter + Collector Lv1)", 0.80, 6, 6, 2, 10, 4, 4, 0),
        ("Early Construction (Unlock Room Day 1 -> delays Prod)", 0.70, 5, 5, 1, 6, 2, 2, 0),
        ("Early Recruitment (+1 NPC Day 2 + Balanced)", 0.80, 6, 6, 2, 10, 4, 4, 6),
    ]
    for grp_name, base_surv in [("Solo (1H+1NPC)", 2), ("2 Humans", 2), ("3 Humans", 3), ("4 Humans", 4)]:
        print(f"\n  Group: {grp_name}")
        for s_name, d0_eff, exp_f, exp_w, harvests, coll_w, bar_f, bar_w, extra_upkeep in strategies:
            demand = base_surv * 7 + extra_upkeep
            sup_f = int(sm_food * d0_eff) + exp_f + harvests * 2 + bar_f
            sup_w = int(sm_water * d0_eff) + exp_w + max(0, coll_w - harvests) + bar_w
            nf, nw = sup_f - demand, sup_w - demand
            verdict = "SURVIVES" if nf >= 0 and nw >= 0 else ("RAZOR-THIN" if nf >= -2 and nw >= -2 else "STARVATION SPIRAL")
            print(f"    - {s_name:52s} -> Net {nf:+3d}F / {nw:+3d}W [{verdict}]")

    # 9. Version 0.7.1: Two-Person Food/Water Items (2 Portions Standard, 3 Portions Large, 1 Portion Produced)
    print("\n=== 9. TWO-PERSON PORTION ECONOMY ANALYSIS (0.7.1) ===")
    # Read actual Abandoned Suburb & NPC pool item counts directly from source
    world_text = WORLD_PATH.read_text(encoding="utf-8")
    exp_m = re.search(r"local EXPEDITION_LOOT_PLAN\s*=\s*\{([\s\S]*?)\n\}", world_text)
    exp_ids = re.findall(r'ItemId\s*=\s*"([^"]+)"', exp_m.group(1)) if exp_m else []
    exp_food_p = sum(catalog[i].resource_units for i in exp_ids if i in catalog and catalog[i].category == "Food")
    exp_water_p = sum(catalog[i].resource_units for i in exp_ids if i in catalog and catalog[i].category == "Water")

    cfg_text = CONFIG_PATH.read_text(encoding="utf-8")
    npc_m = re.search(r"NpcLootPool\s*=\s*\{([\s\S]*?)\n\t\},", cfg_text)
    npc_food_p, npc_water_p = 0, 0
    if npc_m:
        for nm in re.finditer(r'ItemId\s*=\s*"([^"]+)"[\s\S]*?Quantity\s*=\s*(\d+)', npc_m.group(1)):
            iid, qty = nm.group(1), int(nm.group(2))
            if iid in catalog:
                if catalog[iid].category == "Food":
                    npc_food_p += catalog[iid].resource_units * qty
                elif catalog[iid].category == "Water":
                    npc_water_p += catalog[iid].resource_units * qty

    print(
        f"Day 0 Supermarket total portions: {sm_food}F / {sm_water}W "
        f"(canned_beans={catalog['canned_beans'].resource_units}F, canned_soup={catalog['canned_soup'].resource_units}F, "
        f"emergency_ration={catalog['emergency_ration'].resource_units}F, water_bottle={catalog['water_bottle'].resource_units}W, "
        f"water_gallon={catalog['water_gallon'].resource_units}W)"
    )
    print(f"Abandoned Suburb finite portions: {exp_food_p}F / {exp_water_p}W")
    print(f"NPC Scavenging Pool finite portions: {npc_food_p}F / {npc_water_p}W")
    print("Produced items remain 1 portion each (fresh_vegetables=1F, collected_water=1W); Barter offers adjusted to 1x item (2F/2W).")

    for grp_name, surv_count, d0_cap_ratio in [
        ("Solo (1H + 1NPC = 2)", 2, 0.70),
        ("2 Humans (= 2)", 2, 0.85),
        ("4 Humans (= 4)", 4, 1.00),
    ]:
        demand_3d = surv_count * 3
        demand_7d = surv_count * 7
        d0_f = int(sm_food * d0_cap_ratio)
        d0_w = int(sm_water * d0_cap_ratio)
        print(
            f"  - {grp_name:22s}: Est Day 0 Haul={d0_f:2d}F/{d0_w:2d}W | "
            f"3d Demand={demand_3d:2d}F/{demand_3d:2d}W (Net {d0_f-demand_3d:+3d}F/{d0_w-demand_3d:+3d}W before exp/prod) | "
            f"7d Demand={demand_7d:2d}F/{demand_7d:2d}W (Deficit {d0_f-demand_7d:+3d}F/{d0_w-demand_7d:+3d}W -> bridged by exp/prod)"
        )

    print(
        "\n0.5.0 Strategy Tradeoffs:\n"
        "  1. Food Priority (Garden Lv1): Costs 1 wood + 1 nails + 3E; yields +6F over 7d (+9F with Farmer), "
        "but drains 3W irrigation — pairs tightly with Water Collector.\n"
        "  2. Water Priority (Water Collector Lv1): Costs 1 wood + 1 metal + 3E; yields +8W over 4 collection days, "
        "stabilizing 2 survivors and funding Garden irrigation.\n"
        "  3. Accommodation Early (Unlock Room): Consumes 2 wood + 1 metal (nearly entire Day 0 material pool), "
        "delaying both Garden & Water Collector until 0.6.0 expeditions.\n"
        "  4. Heavy Shelter Upgrades (Lv2/Lv3): Exceeds Day 0 Supermarket supply; intentionally requires 0.6.0 expeditions/trading.\n"
        "  5. Preserving Materials for Expeditions: Keeps Day 0 Food/Water haul maximized for Days 1-3 while deferring infrastructure."
    )


if __name__ == "__main__":
    main()
