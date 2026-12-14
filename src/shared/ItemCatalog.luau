--!strict
--[[
	ItemCatalog.luau
	Representative item catalog for Version 0.1.0.
	Uses stable item IDs decoupled from temporary graybox visuals so the owner's
	final low-poly 3D assets can replace placeholder Parts without logic changes.
]]

export type ItemCategory = "Food" | "Water" | "Tools" | "Weapons" | "Luxury"

export type ItemDefinition = {
	Id: string,
	DisplayName: string,
	Category: ItemCategory,
	Units: number, -- Resource units contributed to shared shelter stock
	AssetKey: string, -- Stable key for future low-poly mesh replacement
	PlaceholderColor: { number }, -- {R, G, B} in 0..255 for neutral low-poly graybox
	PlaceholderSize: { number }, -- {X, Y, Z} studs
	Shape: "Block" | "Cylinder",
}

local ItemCatalog = {}

ItemCatalog.Categories = {
	"Food",
	"Water",
	"Tools",
	"Weapons",
	"Luxury",
}

ItemCatalog.Items = {
	canned_beans = {
		Id = "canned_beans",
		DisplayName = "Canned Beans",
		Category = "Food",
		Units = 1,
		AssetKey = "prop_food_canned_beans",
		PlaceholderColor = { 176, 98, 72 },
		PlaceholderSize = { 1.1, 1.3, 1.1 },
		Shape = "Cylinder",
	},
	canned_soup = {
		Id = "canned_soup",
		DisplayName = "Canned Soup",
		Category = "Food",
		Units = 1,
		AssetKey = "prop_food_canned_soup",
		PlaceholderColor = { 184, 72, 68 },
		PlaceholderSize = { 1.1, 1.3, 1.1 },
		Shape = "Cylinder",
	},
	emergency_ration = {
		Id = "emergency_ration",
		DisplayName = "Emergency Ration",
		Category = "Food",
		Units = 2,
		AssetKey = "prop_food_emergency_ration",
		PlaceholderColor = { 164, 146, 96 },
		PlaceholderSize = { 1.6, 0.8, 1.2 },
		Shape = "Block",
	},
	water_bottle = {
		Id = "water_bottle",
		DisplayName = "Water Bottle",
		Category = "Water",
		Units = 1,
		AssetKey = "prop_water_bottle",
		PlaceholderColor = { 92, 152, 198 },
		PlaceholderSize = { 0.9, 1.6, 0.9 },
		Shape = "Cylinder",
	},
	water_gallon = {
		Id = "water_gallon",
		DisplayName = "Water Gallon",
		Category = "Water",
		Units = 2,
		AssetKey = "prop_water_gallon",
		PlaceholderColor = { 74, 134, 186 },
		PlaceholderSize = { 1.5, 1.9, 1.3 },
		Shape = "Block",
	},
	chocolate_bar = {
		Id = "chocolate_bar",
		DisplayName = "Chocolate Bar",
		Category = "Luxury",
		Units = 1,
		AssetKey = "prop_luxury_chocolate_bar",
		PlaceholderColor = { 112, 76, 58 },
		PlaceholderSize = { 1.3, 0.4, 0.8 },
		Shape = "Block",
	},
	toolbox = {
		Id = "toolbox",
		DisplayName = "Toolbox",
		Category = "Tools",
		Units = 1,
		AssetKey = "prop_tool_toolbox",
		PlaceholderColor = { 158, 62, 62 },
		PlaceholderSize = { 2.0, 1.1, 1.2 },
		Shape = "Block",
	},
	baseball_bat = {
		Id = "baseball_bat",
		DisplayName = "Wooden Bat",
		Category = "Weapons",
		Units = 1,
		AssetKey = "prop_weapon_baseball_bat",
		PlaceholderColor = { 168, 132, 92 },
		PlaceholderSize = { 0.5, 3.0, 0.5 },
		Shape = "Cylinder",
	},
} :: { [string]: ItemDefinition }

function ItemCatalog.Get(itemId: string): ItemDefinition?
	return ItemCatalog.Items[itemId]
end

function ItemCatalog.IsValid(itemId: string): boolean
	return ItemCatalog.Items[itemId] ~= nil
end

return ItemCatalog
