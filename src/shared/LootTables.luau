--!strict
--[[
	LootTables.luau (0.7.3.1)
	Single data source for finite physical loot that is NOT authored into map/AuthoredMap.rbxm.
	WorldBuilder spawns the Abandoned Suburb from this table and simulations/survival_economy.py
	reads it (through simulations/export_economy_data.luau) so the economy model can never drift
	from the game again. The Day 0 supermarket loot stays authored as LootSlots in
	src/server/Map/SupermarketMap.luau (the exporter reads it from the generated map).
	Offsets are plain numbers so this module also loads under Lune.
]]

export type LootEntry = { ItemId: string, Offset: { X: number, Y: number, Z: number } }

local LootTables = {}

-- Version 0.6.0 / 0.7.0: Abandoned Suburban Property (physical expedition, finite per match)
LootTables.AbandonedSuburb = {
	-- Inside abandoned house (Food, Water, Luxury)
	{ ItemId = "canned_beans", Offset = { X = -10, Y = 2.2, Z = -6 } },
	{ ItemId = "canned_beans", Offset = { X = -8, Y = 2.2, Z = -6 } },
	{ ItemId = "canned_soup", Offset = { X = -10, Y = 2.2, Z = -2 } },
	{ ItemId = "canned_soup", Offset = { X = -8, Y = 2.2, Z = -2 } },
	{ ItemId = "emergency_ration", Offset = { X = -6, Y = 2.2, Z = -6 } },
	{ ItemId = "emergency_ration", Offset = { X = -4, Y = 2.2, Z = -6 } },
	{ ItemId = "water_bottle", Offset = { X = -12, Y = 2.2, Z = 4 } },
	{ ItemId = "water_bottle", Offset = { X = -10, Y = 2.2, Z = 4 } },
	{ ItemId = "water_bottle", Offset = { X = -8, Y = 2.2, Z = 4 } },
	{ ItemId = "water_bottle", Offset = { X = -6, Y = 2.2, Z = 4 } },
	{ ItemId = "water_gallon", Offset = { X = -12, Y = 2.2, Z = 8 } },
	{ ItemId = "water_gallon", Offset = { X = -10, Y = 2.2, Z = 8 } },
	{ ItemId = "chocolate_bar", Offset = { X = -4, Y = 2.2, Z = 8 } },
	{ ItemId = "coffee_tin", Offset = { X = -2, Y = 2.2, Z = 8 } },
	-- Detached garage & yard (Materials, Seeds, Tool)
	{ ItemId = "wood_planks", Offset = { X = 12, Y = 2.2, Z = -8 } },
	{ ItemId = "wood_planks", Offset = { X = 15, Y = 2.2, Z = -8 } },
	{ ItemId = "wood_planks", Offset = { X = 12, Y = 2.2, Z = -4 } },
	{ ItemId = "wood_planks", Offset = { X = 15, Y = 2.2, Z = -4 } },
	{ ItemId = "metal_scrap", Offset = { X = 12, Y = 2.2, Z = 2 } },
	{ ItemId = "metal_scrap", Offset = { X = 15, Y = 2.2, Z = 2 } },
	{ ItemId = "metal_scrap", Offset = { X = 18, Y = 2.2, Z = 2 } },
	{ ItemId = "nails_box", Offset = { X = 12, Y = 2.2, Z = 6 } },
	{ ItemId = "nails_box", Offset = { X = 15, Y = 2.2, Z = 6 } },
	{ ItemId = "toolbox", Offset = { X = 18, Y = 2.2, Z = 6 } },
	{ ItemId = "seed_packet", Offset = { X = 0, Y = 2.2, Z = -16 } },
	{ ItemId = "seed_packet", Offset = { X = 3, Y = 2.2, Z = -16 } },
	{ ItemId = "seed_packet", Offset = { X = 6, Y = 2.2, Z = -16 } },
} :: { LootEntry }

return LootTables
