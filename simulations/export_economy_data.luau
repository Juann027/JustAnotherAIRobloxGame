--[[
	simulations/export_economy_data.luau (0.7.3.1)
	Exports the real economy data as JSON for simulations/survival_economy.py, straight from
	the game modules (no regex parsing):
	  - ItemCatalog (category, portions, stack limit, slot cost, trade value, tags)
	  - Day 0 supermarket loot: LootSlots of the generated map (the same anchors
	    WorldBuilder.SpawnSupermarketPickups spawns from)
	  - Abandoned Suburb loot: Shared/LootTables
	  - NPC scavenging pool, barter offers, production, energy, survival, occupancy,
	    room unlock/upgrade costs and defenses: Shared/Config
	Any unknown or missing loot definition is an error, never a silent zero.

	Usage (from the repository root): lune run simulations/export_economy_data.luau
]]

local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local process = require("@lune/process")

local Config = require("../src/shared/Config")
local ItemCatalog = require("../src/shared/ItemCatalog")
local LootTables = require("../src/shared/LootTables")
local MapKit = require("../src/server/Map/MapKit")
local ShelterMap = require("../src/server/Map/ShelterMap")
local SupermarketMap = require("../src/server/Map/SupermarketMap")
local AssembleMap = require("../src/server/Map/AssembleMap")

local function fail(msg: string)
	io.stderr:write("export_economy_data: " .. msg .. "\n")
	process.exit(1)
end

local function requireItem(itemId: any, where: string)
	if type(itemId) ~= "string" or ItemCatalog.Get(itemId) == nil then
		fail(string.format("unknown or missing item id %s in %s", tostring(itemId), where))
	end
	return itemId
end

-- Items
local items = {}
for _, cat in ipairs(ItemCatalog.Categories) do
	for _, def in ipairs(ItemCatalog.GetByCategory(cat)) do
		items[def.Id] = {
			Category = def.Category,
			ResourceUnits = def.ResourceUnits or 1,
			StackLimit = def.StackLimit or 1,
			SlotCost = def.SlotCost or 1,
			TradeValue = def.TradeValue or 0,
			Tags = def.Tags or {},
		}
	end
end

-- Day 0 supermarket: build the authored map in memory and read its LootSlots
local Kit = MapKit({
	Instance = roblox.Instance,
	Vector3 = roblox.Vector3,
	CFrame = roblox.CFrame,
	Color3 = roblox.Color3,
	Enum = roblox.Enum,
	UDim2 = roblox.UDim2,
	Font = roblox.Font,
})
local map = AssembleMap(Kit, ShelterMap, SupermarketMap, Config.World)
local slotsFolder
for _, d in map:GetDescendants() do
	if d.Name == "LootSlots" and d.Parent and d.Parent.Name == "Gameplay" and d.Parent.Parent and d.Parent.Parent.Name == "Supermarket" then
		slotsFolder = d
	end
end
if not slotsFolder then
	fail("Supermarket.Gameplay.LootSlots not found in the generated map")
end
local slots = slotsFolder:GetChildren()
table.sort(slots, function(a, b)
	return a.Name < b.Name
end)
local supermarket = {}
for _, slot in ipairs(slots) do
	table.insert(supermarket, requireItem(slot:GetAttribute("ItemId"), "supermarket " .. slot.Name))
end
if #supermarket == 0 then
	fail("supermarket has no loot slots")
end

local suburb = {}
for i, entry in ipairs(LootTables.AbandonedSuburb) do
	table.insert(suburb, requireItem(entry.ItemId, "LootTables.AbandonedSuburb[" .. i .. "]"))
end
if #suburb == 0 then
	fail("LootTables.AbandonedSuburb is empty")
end

local npcPool = {}
for i, e in ipairs(Config.Expedition.NpcLootPool or {}) do
	table.insert(npcPool, { ItemId = requireItem(e.ItemId, "Expedition.NpcLootPool[" .. i .. "]"), Quantity = e.Quantity })
end

local offers = {}
for _, o in ipairs(Config.Trading.Offers or {}) do
	requireItem(o.GiveItemId, "Trading " .. o.OfferId)
	requireItem(o.ReceiveItemId, "Trading " .. o.OfferId)
	table.insert(offers, o)
end

local function cleanReqs(reqs)
	local out = {}
	for _, r in ipairs(reqs or {}) do
		if r.ItemId then
			requireItem(r.ItemId, "construction requirement")
		end
		table.insert(out, { ItemId = r.ItemId, Tag = r.Tag, Quantity = r.Quantity, Reusable = r.Reusable == true })
	end
	return out
end

local rooms = {}
for _, r in ipairs(Config.Shelter.Rooms) do
	local levels = {}
	for lvl, spec in pairs(r.LevelUpgrades or {}) do
		levels[tostring(lvl)] = {
			LaborCost = spec.LaborCost,
			Requirements = cleanReqs(spec.Requirements),
			FutureOnly = spec.FutureOnly == true,
			ContainerSlots = spec.ContainerBonus and spec.ContainerBonus.Slots or 0,
			OccupancyBonus = spec.OccupancyBonus or 0,
		}
	end
	table.insert(rooms, {
		Id = r.Id,
		StartsUnlocked = r.StartsUnlocked == true,
		QualifiesForNpcExpansion = r.QualifiesForNpcExpansion == true,
		Levels = levels,
	})
end

local defenses = {}
for id, d in pairs(Config.Shelter.Defenses) do
	defenses[id] = { LaborCost = d.LaborCost, MaxLevel = d.MaxLevel, Requirements = cleanReqs(d.Requirements) }
end

local out = {
	Version = Config.Version,
	BackpackCapacity = Config.BackpackCapacity,
	Items = items,
	Loot = { Supermarket = supermarket, AbandonedSuburb = suburb, NpcPool = npcPool },
	Trading = offers,
	Production = Config.Production,
	Energy = Config.Energy,
	Survival = Config.Survival,
	Occupancy = Config.Shelter.Occupancy,
	Rooms = rooms,
	Defenses = defenses,
	Expedition = {
		MaxDaysAwayForHuman = Config.Expedition.MaxDaysAwayForHuman,
		NpcEnergyCost = Config.Expedition.NpcEnergyCost,
		NpcBaseLootCount = Config.Expedition.NpcBaseLootCount,
		ScavengerBonusLootCount = Config.Expedition.ScavengerBonusLootCount,
	},
	EpisodeModes = Config.Sandbox.EpisodeModes,
	Recruitment = Config.Recruitment,
}
print(serde.encode("json", out, false))
