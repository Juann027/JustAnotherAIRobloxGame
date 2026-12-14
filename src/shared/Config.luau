--!strict
--[[
	Config.luau
	Central configurable parameters for Version 0.5.0 (Construction & Production).
	Defines the three-floor + exterior shelter registry, Level 0-3 room progression,
	construction projects, structural defenses, renewable Garden & Water Collector
	production, professions, Energy rules, and security policies.
]]

local Config = {}

Config.Version = "0.7.0"

-- Inventory
Config.BackpackCapacity = 8
Config.MaxBackpackCapacity = 16

-- Shelter storage containers (associated with stable RoomIds across all 3 floors)
Config.Containers = {
	-- Ground Floor (Starting)
	{
		Id = "general_crate",
		DisplayName = "General Storage Crate",
		RoomId = "kitchen",
		Capacity = 16,
		AllowedCategories = nil,
		AssetKey = "prop_shelter_storage_crate",
	},
	{
		Id = "food_cabinet",
		DisplayName = "Food Storage Cabinet",
		RoomId = "kitchen",
		Capacity = 12,
		AllowedCategories = { "Food" },
		AssetKey = "prop_shelter_food_cabinet",
	},
	{
		Id = "water_container",
		DisplayName = "Water Storage Container",
		RoomId = "kitchen",
		Capacity = 12,
		AllowedCategories = { "Water" },
		AssetKey = "prop_shelter_water_container",
	},
	{
		Id = "refrigerator",
		DisplayName = "Refrigerator",
		RoomId = "kitchen",
		Capacity = 10,
		AllowedCategories = { "Food", "Water" },
		AssetKey = "prop_shelter_refrigerator",
	},
	{
		Id = "tool_storage",
		DisplayName = "Tool Storage",
		RoomId = "living_room",
		Capacity = 10,
		AllowedCategories = { "Tools", "Materials" },
		AssetKey = "prop_shelter_tool_storage",
	},
	-- Ground Floor (Unlockable Rooms)
	{
		Id = "pantry_shelves",
		DisplayName = "Pantry Shelves",
		RoomId = "pantry",
		Capacity = 8,
		AllowedCategories = { "Food" },
		AssetKey = "prop_shelter_pantry_shelves",
	},
	{
		Id = "garage_rack",
		DisplayName = "Garage Tool Rack",
		RoomId = "garage",
		Capacity = 8,
		AllowedCategories = { "Tools", "Materials" },
		AssetKey = "prop_shelter_garage_rack",
	},
	-- Upper Floor
	{
		Id = "weapon_storage",
		DisplayName = "Weapon Storage",
		RoomId = "bedroom",
		Capacity = 8,
		AllowedCategories = { "Weapons" },
		AssetKey = "prop_shelter_weapon_storage",
	},
	-- Basement (Unlockable Rooms)
	{
		Id = "basement_materials_rack",
		DisplayName = "Basement Materials Rack",
		RoomId = "materials_storage",
		Capacity = 12,
		AllowedCategories = { "Materials" },
		AssetKey = "prop_shelter_materials_rack",
	},
	{
		Id = "basement_water_tank",
		DisplayName = "Basement Water Tank",
		RoomId = "water_reservoir",
		Capacity = 16,
		AllowedCategories = { "Water" },
		AssetKey = "prop_shelter_water_tank",
	},
}

-- Reusable requirement templates (validated against simulations/survival_economy.py)
local STD_REPAIR = {
	{ ItemId = "wood_planks", Quantity = 1, Reusable = false },
	{ Tag = "tool", Quantity = 1, Reusable = true },
}
local UNLOCK_STD = {
	LaborCost = 4,
	Requirements = {
		{ ItemId = "wood_planks", Quantity = 2, Reusable = false },
		{ ItemId = "metal_scrap", Quantity = 1, Reusable = false },
		{ Tag = "tool", Quantity = 1, Reusable = true },
	},
}
local UPGRADE_LV2_STD = {
	LaborCost = 4,
	Requirements = {
		{ ItemId = "wood_planks", Quantity = 2, Reusable = false },
		{ ItemId = "nails_box", Quantity = 1, Reusable = false },
		{ Tag = "tool", Quantity = 1, Reusable = true },
	},
}
local UPGRADE_LV3_STD = {
	LaborCost = 6,
	Requirements = {
		{ ItemId = "wood_planks", Quantity = 2, Reusable = false },
		{ ItemId = "metal_scrap", Quantity = 2, Reusable = false },
		{ ItemId = "nails_box", Quantity = 2, Reusable = false },
		{ Tag = "tool", Quantity = 1, Reusable = true },
	},
}

-- Three-Floor + Exterior Shelter Registry (Version 0.5.0)
Config.Shelter = {
	ShelterId = "suburban_house_01",
	DisplayName = "Suburban Three-Floor Shelter",
	Floors = {
		{ Id = "ground", DisplayName = "Ground Floor" },
		{ Id = "upper", DisplayName = "Upper Floor" },
		{ Id = "basement", DisplayName = "Basement" },
		{ Id = "exterior", DisplayName = "Exterior Yard" },
	},
	Occupancy = {
		SoloCompanionAllowance = 1,
		QualifyingRoomsPerAdditionalNpc = 2,
		StartingBaselineRoomsForExpansion = 2,
	},
	MaintenanceLaborCost = 1,
	Rooms = {
		-- GROUND FLOOR
		{
			Id = "living_room",
			FloorId = "ground",
			RoomType = "LivingRoom",
			DisplayName = "Living Room",
			StartsUnlocked = true,
			QualifiesForNpcExpansion = true,
			Windows = { "living_room_window" },
			Doors = { "front_door" },
			Functions = { "shelter_management", "host_controls", "tool_storage" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "Reinforces community hub (+2 tool_storage slots)", ContainerBonus = { Id = "tool_storage", Slots = 2 } },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "Advanced hub (+4 tool_storage slots)", ContainerBonus = { Id = "tool_storage", Slots = 4 } },
			},
		},
		{
			Id = "kitchen",
			FloorId = "ground",
			RoomType = "Kitchen",
			DisplayName = "Kitchen",
			StartsUnlocked = true,
			QualifiesForNpcExpansion = true,
			Windows = {},
			Doors = { "back_door" },
			Functions = { "food_storage", "water_storage", "refrigerator", "rationing" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "Improved food prep (+4 food_cabinet slots)", ContainerBonus = { Id = "food_cabinet", Slots = 4 } },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "Advanced kitchen (+4 water_container slots)", ContainerBonus = { Id = "water_container", Slots = 4 } },
			},
		},
		{
			Id = "blocked_room", -- Preserved stable ID mapped to Ground Floor Dining Room
			FloorId = "ground",
			RoomType = "DiningRoom",
			DisplayName = "Dining Room",
			StartsUnlocked = false,
			QualifiesForNpcExpansion = true,
			Windows = {},
			Doors = { "blocked_room_door" },
			Functions = { "expansion_capacity", "dining_area" },
			UnlockUpgradeId = "blocked_room_unlock",
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[1] = { LaborCost = 3, Requirements = UNLOCK_STD.Requirements, Benefit = "Unlocks Dining Room (+occupancy expansion)" },
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "Improved dining (+2 general_crate slots)", ContainerBonus = { Id = "general_crate", Slots = 2 } },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "Advanced dining (+1 structural defense)", DefenseBonus = 1 },
			},
		},
		{
			Id = "pantry",
			FloorId = "ground",
			RoomType = "Pantry",
			DisplayName = "Pantry",
			StartsUnlocked = false,
			QualifiesForNpcExpansion = true,
			Windows = {},
			Doors = { "pantry_door" },
			Functions = { "food_storage" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[1] = { LaborCost = 3, Requirements = { { ItemId = "wood_planks", Quantity = 1, Reusable = false }, { ItemId = "nails_box", Quantity = 1, Reusable = false }, { Tag = "tool", Quantity = 1, Reusable = true } }, Benefit = "Unlocks Pantry (8 Food slots)" },
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "+4 Pantry Food slots", ContainerBonus = { Id = "pantry_shelves", Slots = 4 } },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "+6 Pantry Food slots", ContainerBonus = { Id = "pantry_shelves", Slots = 6 } },
			},
		},
		{
			Id = "garage",
			FloorId = "ground",
			RoomType = "Garage",
			DisplayName = "Garage",
			StartsUnlocked = false,
			QualifiesForNpcExpansion = true,
			Windows = {},
			Doors = { "garage_door" },
			Functions = { "tool_storage" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[1] = { LaborCost = 4, Requirements = UNLOCK_STD.Requirements, Benefit = "Unlocks Garage (8 Tool/Material slots)" },
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "+4 Garage rack slots", ContainerBonus = { Id = "garage_rack", Slots = 4 } },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "+6 Garage rack slots", ContainerBonus = { Id = "garage_rack", Slots = 6 } },
			},
		},

		-- UPPER FLOOR
		{
			Id = "bedroom", -- Preserved stable ID mapped to Upper Floor Main Bedroom
			FloorId = "upper",
			RoomType = "MainBedroom",
			DisplayName = "Main Bedroom",
			StartsUnlocked = true,
			QualifiesForNpcExpansion = true,
			Windows = { "bedroom_window" },
			Doors = {},
			Functions = { "occupancy", "resting_future", "weapon_storage" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "+1 extra NPC occupancy slot (+future rest bonus)", OccupancyBonus = 1 },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "+1 extra NPC occupancy slot (+4 weapon_storage slots)", OccupancyBonus = 1, ContainerBonus = { Id = "weapon_storage", Slots = 4 } },
			},
		},
		{
			Id = "secondary_bedroom",
			FloorId = "upper",
			RoomType = "Bedroom",
			DisplayName = "Secondary Bedroom",
			StartsUnlocked = false,
			QualifiesForNpcExpansion = true,
			Windows = {},
			Doors = { "secondary_bedroom_door" },
			Functions = { "occupancy", "resting_future" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[1] = { LaborCost = 4, Requirements = UNLOCK_STD.Requirements, Benefit = "Unlocks Secondary Bedroom (qualifies for NPC occupancy)" },
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "+1 extra NPC occupancy slot", OccupancyBonus = 1 },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "+1 extra NPC occupancy slot", OccupancyBonus = 1 },
			},
		},
		{
			Id = "guest_bedroom",
			FloorId = "upper",
			RoomType = "Bedroom",
			DisplayName = "Guest Bedroom",
			StartsUnlocked = false,
			QualifiesForNpcExpansion = true,
			Windows = {},
			Doors = { "guest_bedroom_door" },
			Functions = { "occupancy", "resting_future" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[1] = { LaborCost = 4, Requirements = UNLOCK_STD.Requirements, Benefit = "Unlocks Guest Bedroom (qualifies for NPC occupancy)" },
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "+1 extra NPC occupancy slot", OccupancyBonus = 1 },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "+1 extra NPC occupancy slot", OccupancyBonus = 1 },
			},
		},
		{
			Id = "office",
			FloorId = "upper",
			RoomType = "Office",
			DisplayName = "Office",
			StartsUnlocked = false,
			QualifiesForNpcExpansion = true,
			Windows = {},
			Doors = { "office_door" },
			Functions = { "planning_future" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[1] = { LaborCost = 4, Requirements = UNLOCK_STD.Requirements, Benefit = "Unlocks Office (counts toward room occupancy; expedition desk in 0.6.0)" },
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "Future expedition coordination upgrade (0.6.0)", FutureOnly = true },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "Future trade communications upgrade (0.6.0)", FutureOnly = true },
			},
		},

		-- BASEMENT
		{
			Id = "materials_storage",
			FloorId = "basement",
			RoomType = "MaterialsStorage",
			DisplayName = "Materials Storage",
			StartsUnlocked = false,
			QualifiesForNpcExpansion = false,
			Windows = {},
			Doors = { "materials_storage_door" },
			Functions = { "materials_storage" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[1] = { LaborCost = 3, Requirements = UNLOCK_STD.Requirements, Benefit = "Unlocks Basement Materials Storage (12 Material slots)" },
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "+6 Material storage slots", ContainerBonus = { Id = "basement_materials_rack", Slots = 6 } },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "+8 Material storage slots", ContainerBonus = { Id = "basement_materials_rack", Slots = 8 } },
			},
		},
		{
			Id = "workshop",
			FloorId = "basement",
			RoomType = "Workshop",
			DisplayName = "Workshop",
			StartsUnlocked = false,
			QualifiesForNpcExpansion = false,
			Windows = {},
			Doors = { "workshop_door" },
			Functions = { "construction_efficiency" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[1] = { LaborCost = 4, Requirements = UNLOCK_STD.Requirements, Benefit = "Unlocks Workshop (-1E labor cost on construction projects, min 1E)" },
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "Improved Workshop (-1E extra discount on Lv2/3 upgrades, min 1E)" },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "Advanced Workshop (+2 defense cap for shelter reinforcements)" },
			},
		},
		{
			Id = "electrical_room",
			FloorId = "basement",
			RoomType = "ElectricalRoom",
			DisplayName = "Electrical Room",
			StartsUnlocked = false,
			QualifiesForNpcExpansion = false,
			Windows = {},
			Doors = { "electrical_room_door" },
			Functions = { "electricity_future" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[1] = { LaborCost = 4, Requirements = UNLOCK_STD.Requirements, Benefit = "Future Electricity infrastructure room (not active in 0.5.0)", FutureOnly = true },
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "Future generator grid (unavailable in 0.5.0)", FutureOnly = true },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "Future power distribution (unavailable in 0.5.0)", FutureOnly = true },
			},
		},
		{
			Id = "infirmary",
			FloorId = "basement",
			RoomType = "Infirmary",
			DisplayName = "Infirmary",
			StartsUnlocked = false,
			QualifiesForNpcExpansion = false,
			Windows = {},
			Doors = { "infirmary_door" },
			Functions = { "medical_future" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[1] = { LaborCost = 4, Requirements = UNLOCK_STD.Requirements, Benefit = "Future medical bay (medicine system deferred)", FutureOnly = true },
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "Future treatment beds (deferred)", FutureOnly = true },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "Future surgical station (deferred)", FutureOnly = true },
			},
		},
		{
			Id = "water_reservoir",
			FloorId = "basement",
			RoomType = "WaterReservoir",
			DisplayName = "Water Reservoir",
			StartsUnlocked = false,
			QualifiesForNpcExpansion = false,
			Windows = {},
			Doors = { "water_reservoir_door" },
			Functions = { "water_storage" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[1] = { LaborCost = 3, Requirements = UNLOCK_STD.Requirements, Benefit = "Unlocks Basement Water Reservoir (16 Water slots)" },
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "+8 Water reservoir slots", ContainerBonus = { Id = "basement_water_tank", Slots = 8 } },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "+10 Water reservoir slots", ContainerBonus = { Id = "basement_water_tank", Slots = 10 } },
			},
		},
		{
			Id = "reinforced_shelter",
			FloorId = "basement",
			RoomType = "ReinforcedShelter",
			DisplayName = "Reinforced Shelter",
			StartsUnlocked = false,
			QualifiesForNpcExpansion = true,
			Windows = {},
			Doors = { "reinforced_shelter_door" },
			Functions = { "safe_room", "structural_defense" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[1] = { LaborCost = 4, Requirements = UNLOCK_STD.Requirements, Benefit = "Unlocks Reinforced Shelter (+1 structural defense, safe-room hook)" },
				[2] = { LaborCost = 5, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "+1 structural defense rating", DefenseBonus = 1 },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "+2 structural defense rating", DefenseBonus = 2 },
			},
		},

		-- EXTERIOR PRODUCTION AREAS
		{
			Id = "garden_area",
			FloorId = "exterior",
			RoomType = "Garden",
			DisplayName = "Garden Area",
			StartsUnlocked = false,
			QualifiesForNpcExpansion = false,
			Windows = {},
			Doors = {},
			Functions = { "food_production" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[1] = { LaborCost = 3, Requirements = { { ItemId = "wood_planks", Quantity = 1, Reusable = false }, { ItemId = "nails_box", Quantity = 1, Reusable = false }, { Tag = "tool", Quantity = 1, Reusable = true } }, Benefit = "Constructs Garden (1 plot, 2 vegetables / 2 days)" },
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "Improved Garden (2 plots, 3 vegetables / plot)" },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "Advanced Garden (3 plots, 4 vegetables / plot)" },
			},
		},
		{
			Id = "water_collection_area",
			FloorId = "exterior",
			RoomType = "WaterCollector",
			DisplayName = "Water Collection Area",
			StartsUnlocked = false,
			QualifiesForNpcExpansion = false,
			Windows = {},
			Doors = {},
			Functions = { "water_production" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[1] = { LaborCost = 3, Requirements = { { ItemId = "wood_planks", Quantity = 1, Reusable = false }, { ItemId = "metal_scrap", Quantity = 1, Reusable = false }, { Tag = "tool", Quantity = 1, Reusable = true } }, Benefit = "Constructs Water Collector (2W/day, cap 4)" },
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "Improved Collector (3W/day, cap 6)" },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "Advanced Collector (4W/day, cap 8)" },
			},
		},
	},

	-- Legacy/named infrastructure upgrades (now executed through the Construction Project system!)
	Upgrades = {
		general_storage_expansion = {
			Id = "general_storage_expansion",
			DisplayName = "General Storage Expansion",
			Description = "Reinforces the General Storage Crate (+4 slots per level). Preserves reusable tool.",
			TargetRoomId = "kitchen",
			TargetContainerId = "general_crate",
			MaxLevel = 2,
			CapacityBonusPerLevel = 4,
			LaborCost = 2,
			FutureLaborCost = 2,
			Levels = {
				[1] = {
					Requirements = {
						{ ItemId = "wood_planks", Quantity = 1, Reusable = false },
						{ ItemId = "nails_box", Quantity = 1, Reusable = false },
						{ Tag = "tool", Quantity = 1, Reusable = true },
					},
				},
				[2] = {
					Requirements = {
						{ ItemId = "wood_planks", Quantity = 2, Reusable = false },
						{ ItemId = "metal_scrap", Quantity = 1, Reusable = false },
						{ ItemId = "nails_box", Quantity = 1, Reusable = false },
						{ Tag = "tool", Quantity = 1, Reusable = true },
					},
				},
			},
		},
		blocked_room_unlock = {
			Id = "blocked_room_unlock",
			DisplayName = "Unbarricade Dining Room",
			Description = "Clears the barricade into the Dining Room, increasing shelter occupancy capacity.",
			TargetRoomId = "blocked_room",
			TargetContainerId = nil,
			UnlocksRoomId = "blocked_room",
			MaxLevel = 1,
			LaborCost = 3,
			FutureLaborCost = 3,
			Levels = {
				[1] = {
					Requirements = {
						{ ItemId = "wood_planks", Quantity = 2, Reusable = false },
						{ ItemId = "metal_scrap", Quantity = 1, Reusable = false },
						{ Tag = "tool", Quantity = 1, Reusable = true },
					},
				},
			},
		},
	},

	-- Basic Structural Defenses (Section 11)
	Defenses = {
		window_barricade = {
			Id = "window_barricade",
			DisplayName = "Window Barricade",
			MaxLevel = 3,
			LaborCost = 2,
			Requirements = {
				{ ItemId = "wood_planks", Quantity = 1, Reusable = false },
				{ ItemId = "nails_box", Quantity = 1, Reusable = false },
				{ Tag = "tool", Quantity = 1, Reusable = true },
			},
		},
		door_reinforcement = {
			Id = "door_reinforcement",
			DisplayName = "Door Reinforcement",
			MaxLevel = 3,
			LaborCost = 2,
			Requirements = {
				{ ItemId = "wood_planks", Quantity = 1, Reusable = false },
				{ ItemId = "metal_scrap", Quantity = 1, Reusable = false },
				{ Tag = "tool", Quantity = 1, Reusable = true },
			},
		},
		room_reinforcement = {
			Id = "room_reinforcement",
			DisplayName = "Room Reinforcement",
			MaxLevel = 3,
			LaborCost = 3,
			Requirements = {
				{ ItemId = "wood_planks", Quantity = 2, Reusable = false },
				{ ItemId = "nails_box", Quantity = 1, Reusable = false },
				{ Tag = "tool", Quantity = 1, Reusable = true },
			},
		},
	},
}

-- Renewable Production Configuration (Sections 12 & 13 — all values provisional)
Config.Production = {
	Garden = {
		GrowthDaysRequired = 2,
		PlantLaborCost = 1,
		PlantWaterCost = 1,
		SeedItemId = "seed_packet",
		OutputItemId = "fresh_vegetables",
		FarmerYieldBonus = 1, -- Farmer profession adds +1 vegetable on harvest
		Levels = {
			[1] = { MaxPlots = 1, BaseYield = 2, WaterCost = 1 },
			[2] = { MaxPlots = 2, BaseYield = 3, WaterCost = 1 },
			[3] = { MaxPlots = 3, BaseYield = 4, WaterCost = 1 },
		},
	},
	WaterCollector = {
		OutputItemId = "collected_water",
		-- Simplified configurable collection condition (true by default for rain/dew collection day; toggleable in tests)
		DefaultCollectionActive = true,
		Levels = {
			[1] = { DailyYield = 2, InternalCapacity = 4 },
			[2] = { DailyYield = 3, InternalCapacity = 6 },
			[3] = { DailyYield = 4, InternalCapacity = 8 },
		},
	},
}

-- Daily Energy / Labor Budget (Energy != Stamina != Electricity)
Config.Energy = {
	BaseDailyEnergy = 4,
	MissedFoodEnergyPenalty = 1,
	MissedWaterEnergyPenalty = 1,
	InjuredHealthRatioThreshold = 0.70,
	InjuredEnergyPenalty = 1,
	MinAliveDailyEnergy = 1,
	NewRecruitFirstDayEnergy = 2,
}

-- Data-driven Professions
Config.Professions = {
	Civilian = {
		Id = "Civilian",
		DisplayName = "Civilian",
		Description = "General survivor with standard labor efficiency.",
		UpgradeEnergyDiscount = 0,
		MaintenanceSavesMaterialOnDamaged = false,
		GardenYieldBonus = 0,
	},
	Carpenter = {
		Id = "Carpenter",
		DisplayName = "Carpenter",
		Description = "Reduces Energy cost by 1 (min 1) on construction, room unlocks, and defenses.",
		UpgradeEnergyDiscount = 1,
		MaintenanceSavesMaterialOnDamaged = false,
		GardenYieldBonus = 0,
	},
	Mechanic = {
		Id = "Mechanic",
		DisplayName = "Mechanic",
		Description = "Repairs Damaged rooms/defenses using 1E and a reusable tool without consuming wood.",
		UpgradeEnergyDiscount = 0,
		MaintenanceSavesMaterialOnDamaged = true,
		GardenYieldBonus = 0,
	},
	Farmer = {
		Id = "Farmer",
		DisplayName = "Farmer",
		Description = "Increases Garden harvest yield by +1 fresh vegetables per plot.",
		UpgradeEnergyDiscount = 0,
		MaintenanceSavesMaterialOnDamaged = false,
		GardenYieldBonus = 1,
	},
	Scavenger = {
		Id = "Scavenger",
		DisplayName = "Scavenger",
		Description = "Future expedition specialist (scavenging bonus planned for 0.6.0).",
		UpgradeEnergyDiscount = 0,
		MaintenanceSavesMaterialOnDamaged = false,
		GardenYieldBonus = 0,
	},
	Medic = {
		Id = "Medic",
		DisplayName = "Medic",
		Description = "Future medical specialist (injury recovery bonus planned for later milestones).",
		UpgradeEnergyDiscount = 0,
		MaintenanceSavesMaterialOnDamaged = false,
		GardenYieldBonus = 0,
	},
}

Config.Recruitment = {
	SoloCompanion = {
		Id = "npc_companion_01",
		DisplayName = "Alex",
		Profession = "Civilian",
	},
	CandidatePool = {
		{ DisplayName = "Sam", Profession = "Carpenter" },
		{ DisplayName = "Elena", Profession = "Mechanic" },
		{ DisplayName = "Nora", Profession = "Farmer" },
		{ DisplayName = "Marcus", Profession = "Scavenger" },
		{ DisplayName = "Devon", Profession = "Medic" },
	},
}

Config.Security = {
	AllowDevActionsInStudio = true,
	AuthorizedDevUserIds = {} :: { number },
	AllowRestartOnMatchEnd = true,
	MaxPlayerTransferDistance = 16,
	MaxDropOffset = 4,
	RemoteRateLimitSeconds = 0.12,
}

Config.Survival = {
	BaseMaxHealth = 100,
	BaseMaxStamina = 100,
	DailyFoodRequirement = 1,
	DailyWaterRequirement = 1,
	MissedFoodMaxHealthPenalty = 0.30,
	MissedWaterMaxStaminaPenalty = 0.40,
	ConsecutiveMissedDaysForDeath = 2,
	FoodHealAmount = 20,
	WaterStaminaRestoreAmount = 30,
}

-- Version 0.7.0: Functional Physical Stamina (completely independent of daily labor Energy)
Config.Stamina = {
	WalkSpeed = 16,
	SprintSpeed = 23,
	SprintDrainPerSecond = 18,
	RecoveryPerSecond = 12,
	ExhaustionRecoveryThreshold = 20,
}

Config.Phases = {
	DayZero = "DayZero",
	Day = "Day",
	Sunset = "Sunset",
	Night = "Night",
	MatchEnd = "MatchEnd",
}

Config.PhaseDurations = {
	DayZero = 60,
	Day = 150,
	Sunset = 45,
	Night = 120,
}

Config.DevPhaseDurations = {
	DayZero = 20,
	Day = 24,
	Sunset = 10,
	Night = 30,
}

Config.DefaultDevFastMode = false

-- Version 0.6.0 / 0.7.0: Survival Sandbox Mode & Multi-Day Episode Configuration
Config.Sandbox = {
	SupernaturalThreatsEnabled = false, -- Disabled by default during Phase I (Survival Sandbox)
	DefaultEpisodeMode = "SevenDay", -- "ThreeDay" (3 days) or "SevenDay" (7 days)
	EpisodeModes = {
		ThreeDay = 3,
		SevenDay = 7,
	},
	SandboxNightDuration = 12, -- Calm, short night while supernatural threats are disabled
	DevSandboxNightDuration = 4,
	AutoRationDefault = false, -- Optional automatic rationing before Dusk resolution
}

-- Version 0.6.0: Expeditions (Physical Abandoned Suburban Property + Finite NPC Scavenging)
Config.Expedition = {
	SiteId = "abandoned_suburb",
	SiteName = "Abandoned Suburban Property",
	MaxDaysAwayForHuman = 1, -- Humans must return before Night ends
	NpcEnergyCost = 2,
	NpcDurationSeconds = 20,
	DevNpcDurationSeconds = 4,
	NpcBaseLootCount = 2,
	ScavengerBonusLootCount = 1,
	-- Finite server-authoritative NPC scavenging budget per match (cannot duplicate infinitely)
	NpcLootPool = {
		{ ItemId = "canned_beans", Quantity = 2 },
		{ ItemId = "canned_soup", Quantity = 2 },
		{ ItemId = "emergency_ration", Quantity = 2 },
		{ ItemId = "water_bottle", Quantity = 4 },
		{ ItemId = "water_gallon", Quantity = 2 },
		{ ItemId = "seed_packet", Quantity = 4 },
		{ ItemId = "wood_planks", Quantity = 2 },
		{ ItemId = "metal_scrap", Quantity = 2 },
	},
}

-- Version 0.6.0: Basic Barter Trading (Finite Luxury -> Survival Resource exchange)
Config.Trading = {
	Offers = {
		{
			OfferId = "barter_choc_food",
			DisplayName = "Chocolate -> 2x Canned Beans",
			GiveItemId = "chocolate_bar",
			GiveQuantity = 1,
			ReceiveItemId = "canned_beans",
			ReceiveQuantity = 2,
			MaxStock = 2,
		},
		{
			OfferId = "barter_choc_water",
			DisplayName = "Chocolate -> 2x Water Bottle",
			GiveItemId = "chocolate_bar",
			GiveQuantity = 1,
			ReceiveItemId = "water_bottle",
			ReceiveQuantity = 2,
			MaxStock = 2,
		},
		{
			OfferId = "barter_candy_seeds",
			DisplayName = "Candy Pack -> 2x Vegetable Seeds",
			GiveItemId = "candy_pack",
			GiveQuantity = 1,
			ReceiveItemId = "seed_packet",
			ReceiveQuantity = 2,
			MaxStock = 2,
		},
		{
			OfferId = "barter_coffee_materials",
			DisplayName = "Coffee Tin -> 2x Wood Planks",
			GiveItemId = "coffee_tin",
			GiveQuantity = 1,
			ReceiveItemId = "wood_planks",
			ReceiveQuantity = 2,
			MaxStock = 2,
		},
		{
			OfferId = "barter_coffee_metal",
			DisplayName = "Coffee Tin -> 2x Metal Scrap",
			GiveItemId = "coffee_tin",
			GiveQuantity = 1,
			ReceiveItemId = "metal_scrap",
			ReceiveQuantity = 2,
			MaxStock = 2,
		},
	},
}

Config.WindowStates = {
	Open = "Open",
	Closed = "Closed",
	Covered = "Covered",
}

Config.NightThreat = {
	StandardTriggerDelay = 15,
	DevTriggerDelay = 6,
	GraceDuration = 16,
	BlockedKnockDuration = 6,
}

Config.Audio = {
	KnockSoundId = "",
	BreachSoundId = "",
	PickupSoundId = "",
}

Config.World = {
	SupermarketOrigin = { X = 0, Y = 0, Z = 0 },
	ShelterOrigin = { X = 0, Y = 0, Z = 260 },
	ExpeditionOrigin = { X = 260, Y = 0, Z = 260 },
	MaxPickupDistance = 16,
	MaxInteractDistance = 18,
}

return Config
