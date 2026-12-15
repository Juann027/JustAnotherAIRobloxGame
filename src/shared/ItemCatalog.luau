--!strict
--[[
	ItemCatalog.luau
	Representative item registry for Version 0.2.0 (Inventory & Resource Management).
	Uses stable item IDs decoupled from temporary graybox visuals so the owner's
	final low-poly 3D assets can replace placeholder Parts without logic changes.
	Future categories can be added to ItemCatalog.Categories without architectural changes.
]]

export type ItemCategory = "Food" | "Water" | "Tools" | "Weapons" | "Luxury" | "Materials" | string

export type ConsumptionProperties = {
	Kind: "Food" | "Water",
	UnitsPerConsume: number,
	HealthRestore: number?,
	StaminaRestore: number?,
}

export type ItemDefinition = {
	Id: string,
	DisplayName: string,
	Description: string,
	Category: ItemCategory,
	StackLimit: number, -- 1 = non-stackable (receives unique instance ID)
	SlotCost: number, -- Inventory slots consumed per stack/entry
	Units: number, -- Resource contribution units per whole item (kept for compatibility)
	ResourceUnits: number, -- Canonical resource units contributed per whole item
	Consumption: ConsumptionProperties?, -- Nil for non-consumables
	TradeValue: number, -- Base trade valuation (configurable; Luxury has highest value)
	AssetKey: string, -- Stable key for future low-poly mesh replacement
	Tags: { string }, -- Gameplay tags for construction, repair, equipment, trade queries
	PlaceholderColor: { number }, -- {R, G, B} in 0..255
	PlaceholderSize: { number }, -- {X, Y, Z} studs
	Shape: "Block" | "Cylinder",
}

local ItemCatalog = {}

-- Energy is a future daily labor budget, not a physical inventory item.
ItemCatalog.Categories = {
	"Food",
	"Water",
	"Tools",
	"Weapons",
	"Luxury",
	"Materials",
}

ItemCatalog.Items = {
	-- FOOD (0.7.1: Standard canned food supplies 2 individual survivor portions)
	canned_beans = {
		Id = "canned_beans",
		DisplayName = "Canned Beans",
		Description = "Sealed tin of beans. Supplies 2 individual food portions.",
		Category = "Food",
		StackLimit = 4,
		SlotCost = 1,
		Units = 2,
		ResourceUnits = 2,
		Consumption = {
			Kind = "Food",
			UnitsPerConsume = 1,
			HealthRestore = 20,
		},
		TradeValue = 5,
		AssetKey = "prop_food_canned_beans",
		Tags = { "consumable", "food", "canned", "multi_portion" },
		PlaceholderColor = { 176, 98, 72 },
		PlaceholderSize = { 1.1, 1.3, 1.1 },
		Shape = "Cylinder",
	},
	canned_soup = {
		Id = "canned_soup",
		DisplayName = "Canned Soup",
		Description = "Shelf-stable soup. Supplies 2 individual food portions.",
		Category = "Food",
		StackLimit = 4,
		SlotCost = 1,
		Units = 2,
		ResourceUnits = 2,
		Consumption = {
			Kind = "Food",
			UnitsPerConsume = 1,
			HealthRestore = 20,
		},
		TradeValue = 5,
		AssetKey = "prop_food_canned_soup",
		Tags = { "consumable", "food", "canned", "multi_portion" },
		PlaceholderColor = { 184, 72, 68 },
		PlaceholderSize = { 1.1, 1.3, 1.1 },
		Shape = "Cylinder",
	},
	emergency_ration = {
		Id = "emergency_ration",
		DisplayName = "Emergency Ration",
		Description = "Compact multi-portion survival pack. Supplies 3 individual food portions.",
		Category = "Food",
		StackLimit = 2,
		SlotCost = 1,
		Units = 3,
		ResourceUnits = 3,
		Consumption = {
			Kind = "Food",
			UnitsPerConsume = 1,
			HealthRestore = 20,
		},
		TradeValue = 8,
		AssetKey = "prop_food_emergency_ration",
		Tags = { "consumable", "food", "multi_portion" },
		PlaceholderColor = { 164, 146, 96 },
		PlaceholderSize = { 1.6, 0.8, 1.2 },
		Shape = "Block",
	},

	-- WATER (0.7.1: Standard water bottle supplies 2 individual survivor portions)
	water_bottle = {
		Id = "water_bottle",
		DisplayName = "Water Bottle",
		Description = "Clean drinking water bottle. Supplies 2 individual water portions.",
		Category = "Water",
		StackLimit = 4,
		SlotCost = 1,
		Units = 2,
		ResourceUnits = 2,
		Consumption = {
			Kind = "Water",
			UnitsPerConsume = 1,
			StaminaRestore = 30,
		},
		TradeValue = 5,
		AssetKey = "prop_water_bottle",
		Tags = { "consumable", "water", "multi_portion" },
		PlaceholderColor = { 92, 152, 198 },
		PlaceholderSize = { 0.9, 1.6, 0.9 },
		Shape = "Cylinder",
	},
	water_gallon = {
		Id = "water_gallon",
		DisplayName = "Water Gallon",
		Description = "Multi-portion clean water jug. Supplies 3 individual water portions.",
		Category = "Water",
		StackLimit = 2,
		SlotCost = 1,
		Units = 3,
		ResourceUnits = 3,
		Consumption = {
			Kind = "Water",
			UnitsPerConsume = 1,
			StaminaRestore = 30,
		},
		TradeValue = 8,
		AssetKey = "prop_water_gallon",
		Tags = { "consumable", "water", "multi_portion" },
		PlaceholderColor = { 74, 134, 186 },
		PlaceholderSize = { 1.5, 1.9, 1.3 },
		Shape = "Block",
	},

	-- TOOLS (non-stackable, reusable by future construction/repair tasks)
	toolbox = {
		Id = "toolbox",
		DisplayName = "Toolbox",
		Description = "Assorted hand tools for shelter repairs and construction.",
		Category = "Tools",
		StackLimit = 1,
		SlotCost = 1,
		Units = 1,
		ResourceUnits = 1,
		Consumption = nil,
		TradeValue = 12,
		AssetKey = "prop_tool_toolbox",
		Tags = { "tool", "reusable", "repair", "construction" },
		PlaceholderColor = { 158, 62, 62 },
		PlaceholderSize = { 2.0, 1.1, 1.2 },
		Shape = "Block",
	},
	hammer = {
		Id = "hammer",
		DisplayName = "Claw Hammer",
		Description = "Sturdy hammer for boarding windows and basic carpentry.",
		Category = "Tools",
		StackLimit = 1,
		SlotCost = 1,
		Units = 1,
		ResourceUnits = 1,
		Consumption = nil,
		TradeValue = 8,
		AssetKey = "prop_tool_hammer",
		Tags = { "tool", "reusable", "barricade", "construction" },
		PlaceholderColor = { 132, 118, 102 },
		PlaceholderSize = { 0.6, 1.8, 0.5 },
		Shape = "Block",
	},

	-- WEAPONS (non-stackable, identifiable for future combat/equipment)
	baseball_bat = {
		Id = "baseball_bat",
		DisplayName = "Wooden Bat",
		Description = "Heavy wooden bat for improvised self-defense.",
		Category = "Weapons",
		StackLimit = 1,
		SlotCost = 1,
		Units = 1,
		ResourceUnits = 1,
		Consumption = nil,
		TradeValue = 10,
		AssetKey = "prop_weapon_baseball_bat",
		Tags = { "weapon", "melee", "blunt", "reusable" },
		PlaceholderColor = { 168, 132, 92 },
		PlaceholderSize = { 0.5, 3.0, 0.5 },
		Shape = "Cylinder",
	},
	kitchen_knife = {
		Id = "kitchen_knife",
		DisplayName = "Kitchen Knife",
		Description = "Compact steel blade usable as an emergency defense weapon.",
		Category = "Weapons",
		StackLimit = 1,
		SlotCost = 1,
		Units = 1,
		ResourceUnits = 1,
		Consumption = nil,
		TradeValue = 8,
		AssetKey = "prop_weapon_kitchen_knife",
		Tags = { "weapon", "melee", "blade", "reusable" },
		PlaceholderColor = { 172, 178, 184 },
		PlaceholderSize = { 0.4, 1.5, 0.3 },
		Shape = "Block",
	},

	-- LUXURY (high trade value; intentionally NOT classified as ordinary Food)
	chocolate_bar = {
		Id = "chocolate_bar",
		DisplayName = "Chocolate Bar",
		Description = "Scarce sweet treat prized by traders.",
		Category = "Luxury",
		StackLimit = 4,
		SlotCost = 1,
		Units = 1,
		ResourceUnits = 1,
		Consumption = nil,
		TradeValue = 14,
		AssetKey = "prop_luxury_chocolate_bar",
		Tags = { "luxury", "tradeable" },
		PlaceholderColor = { 112, 76, 58 },
		PlaceholderSize = { 1.3, 0.4, 0.8 },
		Shape = "Block",
	},
	coffee_tin = {
		Id = "coffee_tin",
		DisplayName = "Coffee Tin",
		Description = "Sealed ground coffee. High barter value with traders.",
		Category = "Luxury",
		StackLimit = 2,
		SlotCost = 1,
		Units = 1,
		ResourceUnits = 1,
		Consumption = nil,
		TradeValue = 20,
		AssetKey = "prop_luxury_coffee_tin",
		Tags = { "luxury", "tradeable" },
		PlaceholderColor = { 84, 58, 44 },
		PlaceholderSize = { 1.1, 1.4, 1.1 },
		Shape = "Cylinder",
	},
	candy_pack = {
		Id = "candy_pack",
		DisplayName = "Candy Pack",
		Description = "Assorted hard candies useful for small trades.",
		Category = "Luxury",
		StackLimit = 5,
		SlotCost = 1,
		Units = 1,
		ResourceUnits = 1,
		Consumption = nil,
		TradeValue = 10,
		AssetKey = "prop_luxury_candy_pack",
		Tags = { "luxury", "tradeable" },
		PlaceholderColor = { 178, 108, 138 },
		PlaceholderSize = { 1.1, 0.5, 0.9 },
		Shape = "Block",
	},

	-- MATERIALS (consumable construction & repair supplies)
	wood_planks = {
		Id = "wood_planks",
		DisplayName = "Wood Planks",
		Description = "Cut timber planks for barricading and shelter upgrades.",
		Category = "Materials",
		StackLimit = 6,
		SlotCost = 1,
		Units = 1,
		ResourceUnits = 1,
		Consumption = nil,
		TradeValue = 4,
		AssetKey = "prop_material_wood_planks",
		Tags = { "material", "construction", "wood" },
		PlaceholderColor = { 146, 112, 74 },
		PlaceholderSize = { 2.2, 0.5, 1.1 },
		Shape = "Block",
	},
	metal_scrap = {
		Id = "metal_scrap",
		DisplayName = "Metal Scrap",
		Description = "Salvaged sheet metal and brackets for reinforcement.",
		Category = "Materials",
		StackLimit = 6,
		SlotCost = 1,
		Units = 1,
		ResourceUnits = 1,
		Consumption = nil,
		TradeValue = 5,
		AssetKey = "prop_material_metal_scrap",
		Tags = { "material", "construction", "metal" },
		PlaceholderColor = { 126, 134, 142 },
		PlaceholderSize = { 1.6, 0.6, 1.3 },
		Shape = "Block",
	},
	nails_box = {
		Id = "nails_box",
		DisplayName = "Box of Nails",
		Description = "Fasteners required for carpentry and window barricades.",
		Category = "Materials",
		StackLimit = 6,
		SlotCost = 1,
		Units = 1,
		ResourceUnits = 1,
		Consumption = nil,
		TradeValue = 4,
		AssetKey = "prop_material_nails_box",
		Tags = { "material", "construction", "fastener" },
		PlaceholderColor = { 110, 112, 118 },
		PlaceholderSize = { 1.0, 0.7, 0.9 },
		Shape = "Block",
	},
	seed_packet = {
		Id = "seed_packet",
		DisplayName = "Vegetable Seeds",
		Description = "Hardy vegetable seeds required to plant crops in the exterior Garden.",
		Category = "Materials",
		StackLimit = 6,
		SlotCost = 1,
		Units = 1,
		ResourceUnits = 1,
		Consumption = nil,
		TradeValue = 5,
		AssetKey = "prop_material_seed_packet",
		Tags = { "material", "planting", "seeds" },
		PlaceholderColor = { 104, 148, 84 },
		PlaceholderSize = { 0.8, 0.3, 1.0 },
		Shape = "Block",
	},
	fresh_vegetables = {
		Id = "fresh_vegetables",
		DisplayName = "Fresh Vegetables",
		Description = "Home-grown vegetables harvested from the Garden. Provides 1 food ration.",
		Category = "Food",
		StackLimit = 4,
		SlotCost = 1,
		Units = 1,
		ResourceUnits = 1,
		Consumption = {
			Kind = "Food",
			UnitsPerConsume = 1,
			HealthRestore = 25,
		},
		TradeValue = 4,
		AssetKey = "prop_food_fresh_vegetables",
		Tags = { "consumable", "food", "produce" },
		PlaceholderColor = { 96, 168, 86 },
		PlaceholderSize = { 1.2, 0.8, 1.2 },
		Shape = "Block",
	},
	collected_water = {
		Id = "collected_water",
		DisplayName = "Collected Water",
		Description = "Filtered rainwater collected at the shelter. Provides 1 water ration.",
		Category = "Water",
		StackLimit = 4,
		SlotCost = 1,
		Units = 1,
		ResourceUnits = 1,
		Consumption = {
			Kind = "Water",
			UnitsPerConsume = 1,
			StaminaRestore = 30,
		},
		TradeValue = 3,
		AssetKey = "prop_water_collected_water",
		Tags = { "consumable", "water", "collected" },
		PlaceholderColor = { 82, 164, 212 },
		PlaceholderSize = { 0.9, 1.5, 0.9 },
		Shape = "Cylinder",
	},
} :: { [string]: ItemDefinition }

function ItemCatalog.Get(itemId: string): ItemDefinition?
	return ItemCatalog.Items[itemId]
end

function ItemCatalog.IsValid(itemId: string): boolean
	return ItemCatalog.Items[itemId] ~= nil
end

function ItemCatalog.IsStackable(itemId: string): boolean
	local def = ItemCatalog.Items[itemId]
	return def ~= nil and def.StackLimit > 1
end

function ItemCatalog.HasTag(itemId: string, tag: string): boolean
	local def = ItemCatalog.Items[itemId]
	if not def then
		return false
	end
	for _, t in ipairs(def.Tags) do
		if t == tag then
			return true
		end
	end
	return false
end

function ItemCatalog.GetByCategory(category: string): { ItemDefinition }
	local list = {}
	for _, def in pairs(ItemCatalog.Items) do
		if def.Category == category then
			table.insert(list, def)
		end
	end
	table.sort(list, function(a, b)
		return a.Id < b.Id
	end)
	return list
end

function ItemCatalog.GetByTag(tag: string): { ItemDefinition }
	local list = {}
	for _, def in pairs(ItemCatalog.Items) do
		if ItemCatalog.HasTag(def.Id, tag) then
			table.insert(list, def)
		end
	end
	table.sort(list, function(a, b)
		return a.Id < b.Id
	end)
	return list
end

return ItemCatalog
