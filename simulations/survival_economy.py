"""
survival_economy.py (0.7.3.1)

Day-by-day economy model of the Survival Sandbox for 1-4 human players and several
strategies. All game numbers come from the game itself through
simulations/export_economy_data.luau (Lune), which reads ItemCatalog, Config,
Shared/LootTables and the LootSlots of the generated map. Nothing is parsed with
regular expressions any more (the 0.7.2 map move broke that silently: the old
script reported 0 Day-0 loot and still printed conclusions).

The script separates three kinds of numbers:
  * DATA: read from the game (portions, loot, costs, yields, energy).
  * ASSUMPTIONS: listed in ASSUMPTIONS below and printed with every run.
  * RESULTS: what the model computes from the two above.

Usage (from the repository root):
  python3 simulations/survival_economy.py                 # runs the Lune exporter
  python3 simulations/survival_economy.py --data econ.json
  LUNE=/path/to/lune python3 simulations/survival_economy.py
Exit code 2 means the data was missing or invalid.
"""

from __future__ import annotations

import argparse
import json
import os
import random
import shutil
import statistics
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
EXPORTER = REPO_ROOT / "simulations" / "export_economy_data.luau"

ASSUMPTIONS = [
    "Day 0: each human fills at most one backpack (BackpackCapacity slots); the 60 s run is assumed long enough for that.",
    "A human expedition takes one day, returns on time and fills one backpack from the remaining Abandoned Suburb loot.",
    "At least one survivor always stays home (as the game enforces).",
    "Energy: BaseDailyEnergy minus the missed-food / missed-water penalties of the last dawn; injuries are not modelled.",
    "Labor is pooled per day across survivors at home (real assignments are per survivor; the totals are the same).",
    "Profession bonuses are ignored except the Scavenger bonus draw on NPC expeditions.",
    "The water collector is emptied every day, so its internal cap never blocks.",
    "Storage capacity is not a limit (base storage holds far more than the finite loot).",
    "Dawn rations always feed whoever can be fed (no deliberate skipping).",
    "NPC scavenging draws are weighted-random like ExpeditionLogic; every case runs several seeds and reports the worst one.",
]

FOOD, WATER = "Food", "Water"


class DataError(Exception):
    pass


def load_data(path: str | None) -> dict:
    if path:
        raw = Path(path).read_text(encoding="utf-8")
    else:
        lune = os.environ.get("LUNE") or shutil.which("lune")
        if not lune:
            raise DataError("Lune not found: set LUNE=/path/to/lune or pass --data")
        proc = subprocess.run([lune, "run", str(EXPORTER)], cwd=REPO_ROOT, capture_output=True, text=True)
        if proc.returncode != 0:
            raise DataError("exporter failed: " + proc.stderr.strip())
        raw = proc.stdout
    try:
        data = json.loads(raw)
    except json.JSONDecodeError as exc:
        raise DataError(f"exporter output is not JSON: {exc}") from exc
    normalize(data)
    validate(data)
    return data


def normalize(d: dict) -> None:
    """Luau arrays become JSON lists; key production levels by "1", "2", ... like room levels."""
    for kind in ("Garden", "WaterCollector"):
        spec = (d.get("Production") or {}).get(kind)
        if spec and isinstance(spec.get("Levels"), list):
            spec["Levels"] = {str(i + 1): lvl for i, lvl in enumerate(spec["Levels"])}


def validate(d: dict) -> None:
    items = d.get("Items") or {}
    loot = d.get("Loot") or {}
    if not items:
        raise DataError("item catalog is missing")
    for key in ("Supermarket", "AbandonedSuburb"):
        ids = loot.get(key)
        if not ids:
            raise DataError(f"loot table {key} is missing or empty")
        for iid in ids:
            if iid not in items:
                raise DataError(f"loot table {key} references unknown item {iid!r}")
    for e in loot.get("NpcPool") or []:
        if e.get("ItemId") not in items or int(e.get("Quantity", 0)) <= 0:
            raise DataError(f"invalid NPC pool entry {e!r}")
    for cat in (FOOD, WATER):
        if sum(items[i]["ResourceUnits"] for i in loot["Supermarket"] if items[i]["Category"] == cat) <= 0:
            raise DataError(f"Day 0 supermarket has no {cat} portions: the loot source is broken")
    rooms = {r["Id"]: r for r in d.get("Rooms") or []}
    for rid in ("garden_area", "water_collection_area"):
        if rid not in rooms or "1" not in rooms[rid]["Levels"]:
            raise DataError(f"construction cost for {rid} Lv1 is missing")
    for kind in ("Garden", "WaterCollector"):
        if "1" not in ((d.get("Production") or {}).get(kind) or {}).get("Levels", {}):
            raise DataError(f"production levels for {kind} are missing")
    for o in d.get("Trading") or []:
        if o["GiveItemId"] not in items or o["ReceiveItemId"] not in items:
            raise DataError(f"trade offer {o.get('OfferId')} references an unknown item")


# --------------------------------------------------------------------------------------
# Model
# --------------------------------------------------------------------------------------


@dataclass
class Survivor:
    name: str
    human: bool
    profession: str = "Civilian"
    alive: bool = True
    missed_food: int = 0
    missed_water: int = 0
    first_day: bool = False


@dataclass
class World:
    data: dict
    rng: random.Random
    stock: dict = field(default_factory=dict)  # Food/Water portions + other item counts
    suburb: list = field(default_factory=list)
    npc_pool: list = field(default_factory=list)
    trade_left: dict = field(default_factory=dict)
    rooms_unlocked: set = field(default_factory=set)
    built: list = field(default_factory=list)
    plots: list = field(default_factory=list)  # harvest day of each planted plot
    garden_level: int = 0
    collector_level: int = 0
    survivors: list = field(default_factory=list)
    missed_portions: int = 0
    recruited: int = 0

    @property
    def items(self) -> dict:
        return self.data["Items"]

    def add(self, item_id: str, qty: int = 1) -> None:
        info = self.items[item_id]
        if info["Category"] in (FOOD, WATER):
            self.stock[info["Category"]] = self.stock.get(info["Category"], 0) + info["ResourceUnits"] * qty
        else:
            self.stock[item_id] = self.stock.get(item_id, 0) + qty

    def has_tag(self, tag: str) -> bool:
        return any(self.stock.get(i, 0) > 0 and tag in (self.items[i]["Tags"] or []) for i in self.items)

    def can_pay(self, reqs: list) -> bool:
        for r in reqs:
            if r.get("Tag"):
                if not self.has_tag(r["Tag"]):
                    return False
            elif self.stock.get(r["ItemId"], 0) < r["Quantity"]:
                return False
        return True

    def pay(self, reqs: list) -> None:
        for r in reqs:
            if r.get("ItemId") and not r.get("Reusable"):
                self.stock[r["ItemId"]] -= r["Quantity"]


def pack(world: World, pool: list, slots: int, priority) -> list:
    """Take items from pool in priority order until one backpack's slots are used."""
    order = sorted(range(len(pool)), key=lambda i: priority(world.items[pool[i]]))
    used: dict = {}
    slot_count = 0
    taken = []
    for i in order:
        iid = pool[i]
        info = world.items[iid]
        n = used.get(iid, 0)
        cost = info["SlotCost"] if n % max(1, info["StackLimit"]) == 0 else 0
        if slot_count + cost > slots:
            continue
        slot_count += cost
        used[iid] = n + 1
        taken.append(i)
    picked = [pool[i] for i in taken]
    for i in sorted(taken, reverse=True):
        pool.pop(i)
    return picked


def prio_food_water(info):
    return {FOOD: 0, WATER: 0, "Luxury": 1, "Tools": 2, "Materials": 3}.get(info["Category"], 4)


def prio_materials(info):
    if "tool" in (info["Tags"] or []):
        return 0
    return {"Materials": 1, FOOD: 2, WATER: 2, "Luxury": 3}.get(info["Category"], 4)


def prio_barter(info):
    return {"Luxury": 0, FOOD: 1, WATER: 1, "Tools": 2, "Materials": 3}.get(info["Category"], 4)


@dataclass
class Strategy:
    label: str
    day0: object
    expedition_days: tuple
    expedition_priority: object
    build_production: bool = False
    barter: bool = False
    npc_runs: bool = False
    recruit: bool = False


STRATEGIES = [
    Strategy("A. Food and water first, 1 expedition (day 2)", prio_food_water, (2,), prio_food_water),
    Strategy("B. Materials, garden + water collector", prio_materials, (2,), prio_materials, build_production=True),
    Strategy("C. Expeditions days 1-2 + NPC runs", prio_food_water, (1, 2), prio_food_water, npc_runs=True),
    Strategy("D. Luxury for barter + 1 expedition", prio_barter, (2,), prio_barter, barter=True),
    Strategy("E. Unlock rooms, recruit early, NPC runs", prio_materials, (1,), prio_materials, npc_runs=True, recruit=True),
    Strategy("F. Balanced: B + C + D", prio_food_water, (1, 2), prio_materials, build_production=True, barter=True, npc_runs=True),
]


def energy_of(world: World, s: Survivor) -> int:
    e = world.data["Energy"]
    if not s.alive:
        return 0
    if s.first_day:
        return e["NewRecruitFirstDayEnergy"]
    val = e["BaseDailyEnergy"]
    val -= e["MissedFoodEnergyPenalty"] if s.missed_food > 0 else 0
    val -= e["MissedWaterEnergyPenalty"] if s.missed_water > 0 else 0
    return max(e["MinAliveDailyEnergy"], val)


def try_build(world: World, room_id: str, labor: list) -> bool:
    room = next(r for r in world.data["Rooms"] if r["Id"] == room_id)
    spec = room["Levels"].get("1")
    if not spec or spec["FutureOnly"] or labor[0] < spec["LaborCost"] or not world.can_pay(spec["Requirements"]):
        return False
    world.pay(spec["Requirements"])
    labor[0] -= spec["LaborCost"]
    world.rooms_unlocked.add(room_id)
    world.built.append(room_id)
    return True


def npc_capacity(world: World, humans: int) -> int:
    occ = world.data["Occupancy"]
    qualifying = sum(1 for r in world.data["Rooms"] if r["QualifiesForNpcExpansion"] and r["Id"] in world.rooms_unlocked)
    extra = max(0, qualifying - occ["StartingBaselineRoomsForExpansion"]) // max(1, occ["QualifyingRoomsPerAdditionalNpc"])
    return (occ["SoloCompanionAllowance"] if humans <= 1 else 0) + extra


def dawn_ration(world: World) -> None:
    death_after = world.data["Survival"]["ConsecutiveMissedDaysForDeath"]
    for s in world.survivors:
        if not s.alive:
            continue
        s.first_day = False
        for cat, attr in ((FOOD, "missed_food"), (WATER, "missed_water")):
            if world.stock.get(cat, 0) >= 1:
                world.stock[cat] -= 1
                setattr(s, attr, 0)
            else:
                setattr(s, attr, getattr(s, attr) + 1)
                world.missed_portions += 1
        if max(s.missed_food, s.missed_water) >= death_after:
            s.alive = False


def npc_draw(world: World, count: int) -> None:
    for _ in range(count):
        total = sum(q for _, q in world.npc_pool)
        if total <= 0:
            return
        roll = world.rng.randint(1, total)
        acc = 0
        for entry in world.npc_pool:
            if entry[1] <= 0:
                continue
            acc += entry[1]
            if roll <= acc:
                entry[1] -= 1
                world.add(entry[0])
                break


def run(data: dict, humans: int, strat: Strategy, days: int, seed: int) -> dict:
    world = World(data=data, rng=random.Random(seed))
    world.suburb = list(data["Loot"]["AbandonedSuburb"])
    world.npc_pool = [[e["ItemId"], int(e["Quantity"])] for e in data["Loot"]["NpcPool"]]
    world.trade_left = {o["OfferId"]: o.get("MaxStock", 1) for o in data["Trading"]}
    world.rooms_unlocked = {r["Id"] for r in data["Rooms"] if r["StartsUnlocked"]}
    world.survivors = [Survivor(f"H{i + 1}", True) for i in range(humans)]
    if humans == 1:
        world.survivors.append(Survivor("Companion", False))
    cap = data["BackpackCapacity"]
    prod = data["Production"]
    garden = prod["Garden"]

    supermarket = list(data["Loot"]["Supermarket"])
    for _ in range(humans):
        for iid in pack(world, supermarket, cap, strat.day0):
            world.add(iid)

    for day in range(1, days + 1):
        dawn_ration(world)
        alive = [s for s in world.survivors if s.alive]
        if not alive:
            break
        for _ in [d for d in world.plots if d <= day]:
            world.add(garden["OutputItemId"], garden["Levels"][str(world.garden_level)]["BaseYield"])
        world.plots = [d for d in world.plots if d > day]
        if world.collector_level:
            world.add(prod["WaterCollector"]["OutputItemId"], prod["WaterCollector"]["Levels"][str(world.collector_level)]["DailyYield"])

        alive_humans = [s for s in alive if s.human]
        travellers = 0
        if day in strat.expedition_days and world.suburb:
            travellers = min(len(alive_humans), max(0, len(alive) - 1))
            for _ in range(travellers):
                for iid in pack(world, world.suburb, cap, strat.expedition_priority):
                    world.add(iid)
        home = [s for s in alive if not s.human] + alive_humans[travellers:]
        labor = [sum(energy_of(world, s) for s in home)]

        if strat.barter:
            for o in data["Trading"]:
                while world.trade_left[o["OfferId"]] > 0 and world.stock.get(o["GiveItemId"], 0) >= o["GiveQuantity"]:
                    world.stock[o["GiveItemId"]] -= o["GiveQuantity"]
                    world.add(o["ReceiveItemId"], o["ReceiveQuantity"])
                    world.trade_left[o["OfferId"]] -= 1
        if strat.build_production:
            if not world.collector_level and try_build(world, "water_collection_area", labor):
                world.collector_level = 1
            if not world.garden_level and try_build(world, "garden_area", labor):
                world.garden_level = 1
        if strat.recruit:
            locked = [r for r in data["Rooms"] if r["QualifiesForNpcExpansion"] and r["Id"] not in world.rooms_unlocked]
            for r in sorted(locked, key=lambda r: r["Levels"].get("1", {}).get("LaborCost", 99)):
                try_build(world, r["Id"], labor)
            npcs = sum(1 for s in world.survivors if not s.human)
            pool = data["Recruitment"]["CandidatePool"]
            while npcs < npc_capacity(world, humans) and world.recruited < len(pool):
                cand = pool[world.recruited]
                world.survivors.append(Survivor(cand["DisplayName"], False, cand["Profession"], first_day=True))
                world.recruited += 1
                npcs += 1
        if world.garden_level:
            max_plots = garden["Levels"][str(world.garden_level)]["MaxPlots"]
            living = len([s for s in world.survivors if s.alive])
            while (
                len(world.plots) < max_plots
                and world.stock.get(garden["SeedItemId"], 0) > 0
                and world.stock.get(WATER, 0) - garden["PlantWaterCost"] >= living  # keep tomorrow's water
                and labor[0] >= garden["PlantLaborCost"]
            ):
                world.stock[garden["SeedItemId"]] -= 1
                world.stock[WATER] -= garden["PlantWaterCost"]
                labor[0] -= garden["PlantLaborCost"]
                world.plots.append(day + garden["GrowthDaysRequired"])
        if strat.npc_runs:
            exp = data["Expedition"]
            for s in [s for s in world.survivors if s.alive and not s.human]:
                if labor[0] >= exp["NpcEnergyCost"] and energy_of(world, s) >= exp["NpcEnergyCost"]:
                    labor[0] -= exp["NpcEnergyCost"]
                    bonus = exp["ScavengerBonusLootCount"] if s.profession == "Scavenger" else 0
                    npc_draw(world, exp["NpcBaseLootCount"] + bonus)

    return {
        "alive": sum(1 for s in world.survivors if s.alive),
        "total": len(world.survivors),
        "missed": world.missed_portions,
        "food": world.stock.get(FOOD, 0),
        "water": world.stock.get(WATER, 0),
        "built": len(world.built),
        "recruited": world.recruited,
    }


def worst_of(data: dict, humans: int, strat: Strategy, days: int, seeds: int) -> dict:
    results = [run(data, humans, strat, days, seed) for seed in range(1, seeds + 1)]
    worst = min(results, key=lambda r: (r["alive"] - r["total"], -r["missed"], r["food"] + r["water"]))
    worst = dict(worst)
    worst["median_missed"] = statistics.median(r["missed"] for r in results)
    return worst


def summarize_supply(data: dict) -> None:
    items = data["Items"]

    def portions(ids, cat):
        return sum(items[i]["ResourceUnits"] for i in ids if items[i]["Category"] == cat)

    sm, sub = data["Loot"]["Supermarket"], data["Loot"]["AbandonedSuburb"]
    npc_ids = [e["ItemId"] for e in data["Loot"]["NpcPool"] for _ in range(int(e["Quantity"]))]
    print("=== DATA (read from the game) ===")
    print(f"Config.Version: {data['Version']} | backpack: {data['BackpackCapacity']} slots")
    for name, ids in (("Day 0 supermarket", sm), ("Abandoned Suburb", sub), ("NPC scavenging pool", npc_ids)):
        print(f"- {name}: {len(ids)} items, {portions(ids, FOOD)}F / {portions(ids, WATER)}W portions")
    total_f = portions(sm, FOOD) + portions(sub, FOOD) + portions(npc_ids, FOOD)
    total_w = portions(sm, WATER) + portions(sub, WATER) + portions(npc_ids, WATER)
    print(f"- Finite F/W in one match (without barter or production): {total_f}F / {total_w}W")
    lux = sum(1 for i in sm + sub if items[i]["Category"] == "Luxury")
    print(f"- Luxury items for barter: {lux}; offers: " + ", ".join(f"{o['OfferId']} x{o.get('MaxStock', 1)}" for o in data["Trading"]))
    rooms = {r["Id"]: r for r in data["Rooms"]}
    for rid in ("garden_area", "water_collection_area"):
        spec = rooms[rid]["Levels"]["1"]
        req = ", ".join(f"{r['Quantity']} {r.get('ItemId') or r.get('Tag')}" for r in spec["Requirements"])
        print(f"- {rid} Lv1: {spec['LaborCost']}E + {req}")
    g, w = data["Production"]["Garden"], data["Production"]["WaterCollector"]
    print(
        f"- Garden Lv1: {g['Levels']['1']['BaseYield']} vegetables per plot after {g['GrowthDaysRequired']} days "
        f"(1 seed + {g['PlantWaterCost']}W + {g['PlantLaborCost']}E); water collector Lv1: {w['Levels']['1']['DailyYield']}W/day"
    )
    s = data["Survival"]
    print(f"- Demand: {s['DailyFoodRequirement']}F + {s['DailyWaterRequirement']}W per survivor per day; death after {s['ConsecutiveMissedDaysForDeath']} missed days in a row")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--data", help="JSON exported by export_economy_data.luau (default: run the exporter)")
    ap.add_argument("--seeds", type=int, default=25)
    args = ap.parse_args()
    try:
        data = load_data(args.data)
    except DataError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 2

    summarize_supply(data)
    print("\n=== ASSUMPTIONS ===")
    for a in ASSUMPTIONS:
        print(f"- {a}")
    print(f"\n=== RESULTS (worst of {args.seeds} seeds: alive/total, missed portions, F/W left) ===")
    for days in sorted(set(data["EpisodeModes"].values())):
        print(f"\n[{days} days]")
        for humans in (1, 2, 3, 4):
            print(f"  {humans} human(s){' + companion' if humans == 1 else ''}:")
            for strat in STRATEGIES:
                r = worst_of(data, humans, strat, days, args.seeds)
                if r["alive"] < r["total"]:
                    verdict = "DEATHS"
                elif r["missed"]:
                    verdict = "missed meals"
                else:
                    verdict = "OK"
                print(
                    f"    - {strat.label:45s} alive {r['alive']}/{r['total']} | missed {r['missed']:2d} (median {r['median_missed']:.0f})"
                    f" | left {r['food']:2d}F/{r['water']:2d}W | built {r['built']} | recruits {r['recruited']} -> {verdict}"
                )
    return 0


if __name__ == "__main__":
    sys.exit(main())
