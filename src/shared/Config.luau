--!strict
--[[
	Config.luau
	Central configurable parameters for Version 0.5.0 (Construction & Production).
	Defines the three-floor + exterior shelter registry, Level 0-3 room progression,
	construction projects, structural defenses, renewable Garden & Water Collector
	production, professions, Energy rules, and security policies.
]]

local Config = {}

Config.Version = "0.7.4a"

-- Inventory (0.7.1: Centralized Base Inventory in dedicated Storage Room; Backpack for Day 0 & Expeditions)
Config.BackpackCapacity = 8
Config.MaxBackpackCapacity = 16
Config.PrimaryStorageContainerId = "base_storage"

-- Gameplay-facing storage model: ONE centralized shared shelter inventory.
-- Physical cabinets, refrigerators, shelves, and racks remain world props/infrastructure;
-- room upgrades expand base_storage capacity so no upgrade becomes useless.
Config.Containers = {
	{
		Id = "base_storage",
		DisplayName = "Shelter Base Storage",
		RoomId = "storage_room",
		Capacity = 48,
		AllowedCategories = nil,
		AssetKey = "prop_shelter_base_storage",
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
		{ Id = "ground", DisplayName = "Ground Floor", ElevationY = 1.5, CameraAnchorOffset = { X = 0, Y = 50, Z = 70 } },
		{ Id = "upper", DisplayName = "Upper Floor", ElevationY = 12.5, CameraAnchorOffset = { X = 0, Y = 62, Z = 70 } },
		{ Id = "basement", DisplayName = "Basement", ElevationY = -10.5, CameraAnchorOffset = { X = 0, Y = 34, Z = 70 } },
		{ Id = "exterior", DisplayName = "Exterior Property", ElevationY = 0.5, CameraAnchorOffset = { X = 0, Y = 80, Z = 110 } },
	},
	-- Residential property exploration bounds (distinct from physical defenses; small fences are NOT supernatural-proof)
	PropertyBounds = {
		MinX = -88,
		MaxX = 88,
		MinZ = -78,
		MaxZ = 78,
		Zones = {
			{ Id = "front_porch", DisplayName = "Front Porch", CenterOffset = { X = 0, Y = 1.0, Z = 28.25 }, Size = { X = 22, Y = 1, Z = 7.5 } },
			{ Id = "front_lawn", DisplayName = "Front Lawn", CenterOffset = { X = 0, Y = 0.6, Z = 56 }, Size = { X = 176, Y = 0.4, Z = 44 } },
			{ Id = "backyard", DisplayName = "Backyard", CenterOffset = { X = 0, Y = 0.6, Z = -51 }, Size = { X = 176, Y = 0.4, Z = 54 } },
			{ Id = "expedition_gate", DisplayName = "Expedition Departure Gate", CenterOffset = { X = 0, Y = 2.5, Z = 78 }, Size = { X = 8, Y = 5, Z = 2 } },
		},
	},
	RefrigerationRequiresElectricity = true,
	Occupancy = {
		SoloCompanionAllowance = 1,
		QualifyingRoomsPerAdditionalNpc = 2,
		StartingBaselineRoomsForExpansion = 2,
	},
	MaintenanceLaborCost = 1,
	Rooms = {
		-- GROUND FLOOR
		{
			Id = "storage_room",
			FloorId = "ground",
			RoomType = "StorageRoom",
			DisplayName = "Storage Room",
			StartsUnlocked = true,
			QualifiesForNpcExpansion = false,
			Bounds = { CenterOffset = { X = 20, Y = 6.5, Z = 17 }, Size = { X = 24, Y = 10, Z = 14 } },
			Windows = {},
			Doors = {},
			Functions = { "base_storage" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "Organized shelving (+8 Base Storage slots)", ContainerBonus = { Id = "base_storage", Slots = 8 } },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "High-density racks (+12 Base Storage slots)", ContainerBonus = { Id = "base_storage", Slots = 12 } },
			},
		},
		{
			Id = "living_room",
			FloorId = "ground",
			RoomType = "LivingRoom",
			DisplayName = "Living Room",
			StartsUnlocked = true,
			QualifiesForNpcExpansion = true,
			Bounds = { CenterOffset = { X = -20, Y = 6.5, Z = 13 }, Size = { X = 24, Y = 10, Z = 22 } },
			Windows = { "living_room_window" },
			Doors = { "front_door" },
			Functions = { "shelter_management", "host_controls", "tool_storage" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "Reinforces community hub (+4 Base Storage slots)", ContainerBonus = { Id = "base_storage", Slots = 4 } },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "Advanced hub (+6 Base Storage slots)", ContainerBonus = { Id = "base_storage", Slots = 6 } },
			},
		},
		{
			Id = "kitchen",
			FloorId = "ground",
			RoomType = "Kitchen",
			DisplayName = "Kitchen",
			StartsUnlocked = true,
			QualifiesForNpcExpansion = true,
			Bounds = { CenterOffset = { X = 20, Y = 6.5, Z = -14 }, Size = { X = 24, Y = 10, Z = 20 } },
			Windows = {},
			Doors = { "back_door" },
			Functions = { "food_storage", "water_storage", "refrigerator", "rationing" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "Improved kitchen cabinets (+6 Base Storage slots)", ContainerBonus = { Id = "base_storage", Slots = 6 } },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "Advanced kitchen storage (+8 Base Storage slots)", ContainerBonus = { Id = "base_storage", Slots = 8 } },
			},
		},
		{
			Id = "blocked_room", -- Preserved stable ID mapped to Ground Floor Dining Room
			FloorId = "ground",
			RoomType = "DiningRoom",
			DisplayName = "Dining Room",
			StartsUnlocked = false,
			QualifiesForNpcExpansion = true,
			Bounds = { CenterOffset = { X = -20, Y = 6.5, Z = -11 }, Size = { X = 24, Y = 10, Z = 26 } },
			Windows = {},
			Doors = { "blocked_room_door" },
			Functions = { "expansion_capacity", "dining_area" },
			UnlockUpgradeId = "blocked_room_unlock",
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[1] = { LaborCost = 3, Requirements = UNLOCK_STD.Requirements, Benefit = "Unlocks Dining Room (+occupancy expansion)" },
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "Improved dining (+4 Base Storage slots)", ContainerBonus = { Id = "base_storage", Slots = 4 } },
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
			Bounds = { CenterOffset = { X = 27, Y = 6.5, Z = 3 }, Size = { X = 10, Y = 10, Z = 14 } },
			Windows = {},
			Doors = { "pantry_door" },
			Functions = { "food_storage" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[1] = { LaborCost = 3, Requirements = { { ItemId = "wood_planks", Quantity = 1, Reusable = false }, { ItemId = "nails_box", Quantity = 1, Reusable = false }, { Tag = "tool", Quantity = 1, Reusable = true } }, Benefit = "Unlocks Pantry (+8 Base Storage slots)", ContainerBonus = { Id = "base_storage", Slots = 8 } },
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "Expanded Pantry shelving (+6 Base Storage slots)", ContainerBonus = { Id = "base_storage", Slots = 6 } },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "Bulk Pantry storage (+8 Base Storage slots)", ContainerBonus = { Id = "base_storage", Slots = 8 } },
			},
		},
		{
			Id = "garage",
			FloorId = "ground",
			RoomType = "Garage",
			DisplayName = "Garage",
			StartsUnlocked = false,
			QualifiesForNpcExpansion = true,
			Bounds = { CenterOffset = { X = -44, Y = 6.5, Z = 10 }, Size = { X = 24, Y = 10, Z = 28 } },
			Windows = {},
			Doors = { "garage_door" },
			Functions = { "tool_storage" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[1] = { LaborCost = 4, Requirements = UNLOCK_STD.Requirements, Benefit = "Unlocks Garage (+8 Base Storage slots)", ContainerBonus = { Id = "base_storage", Slots = 8 } },
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "Heavy Garage racks (+6 Base Storage slots)", ContainerBonus = { Id = "base_storage", Slots = 6 } },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "Reinforced Garage bay (+8 Base Storage slots)", ContainerBonus = { Id = "base_storage", Slots = 8 } },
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
			Bounds = { CenterOffset = { X = -20, Y = 17.5, Z = -12 }, Size = { X = 24, Y = 10, Z = 24 } },
			Windows = { "bedroom_window" },
			Doors = {},
			Functions = { "occupancy", "resting_future", "weapon_storage" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "+1 extra NPC occupancy slot (+future rest bonus)", OccupancyBonus = 1 },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "+1 extra NPC occupancy slot (+6 Base Storage slots)", OccupancyBonus = 1, ContainerBonus = { Id = "base_storage", Slots = 6 } },
			},
		},
		{
			Id = "secondary_bedroom",
			FloorId = "upper",
			RoomType = "Bedroom",
			DisplayName = "Secondary Bedroom",
			StartsUnlocked = false,
			QualifiesForNpcExpansion = true,
			Bounds = { CenterOffset = { X = 20, Y = 17.5, Z = -12 }, Size = { X = 24, Y = 10, Z = 24 } },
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
			Bounds = { CenterOffset = { X = 20, Y = 17.5, Z = 12 }, Size = { X = 24, Y = 10, Z = 24 } },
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
			Bounds = { CenterOffset = { X = -20, Y = 17.5, Z = 12 }, Size = { X = 24, Y = 10, Z = 24 } },
			Windows = {},
			Doors = { "office_door" },
			Functions = { "planning_future" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[1] = { LaborCost = 4, Requirements = UNLOCK_STD.Requirements, Benefit = "Unlocks Office (counts toward room occupancy; expedition desk hook)" },
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "Future expedition coordination upgrade", FutureOnly = true },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "Future trade communications upgrade", FutureOnly = true },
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
			Bounds = { CenterOffset = { X = -20, Y = -5.5, Z = 16 }, Size = { X = 24, Y = 10, Z = 16 } },
			Windows = {},
			Doors = { "materials_storage_door" },
			Functions = { "materials_storage" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[1] = { LaborCost = 3, Requirements = UNLOCK_STD.Requirements, Benefit = "Unlocks Basement Materials Storage (+12 Base Storage slots)", ContainerBonus = { Id = "base_storage", Slots = 12 } },
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "+8 Base Storage slots", ContainerBonus = { Id = "base_storage", Slots = 8 } },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "+10 Base Storage slots", ContainerBonus = { Id = "base_storage", Slots = 10 } },
			},
		},
		{
			Id = "workshop",
			FloorId = "basement",
			RoomType = "Workshop",
			DisplayName = "Workshop",
			StartsUnlocked = false,
			QualifiesForNpcExpansion = false,
			Bounds = { CenterOffset = { X = -20, Y = -5.5, Z = 0 }, Size = { X = 24, Y = 10, Z = 16 } },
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
			Bounds = { CenterOffset = { X = -20, Y = -5.5, Z = -16 }, Size = { X = 24, Y = 10, Z = 16 } },
			Windows = {},
			Doors = { "electrical_room_door" },
			Functions = { "electricity_future" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[1] = { LaborCost = 4, Requirements = UNLOCK_STD.Requirements, Benefit = "Future Electricity infrastructure room (not active yet)", FutureOnly = true },
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "Future generator grid", FutureOnly = true },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "Future power distribution", FutureOnly = true },
			},
		},
		{
			Id = "infirmary",
			FloorId = "basement",
			RoomType = "Infirmary",
			DisplayName = "Infirmary",
			StartsUnlocked = false,
			QualifiesForNpcExpansion = false,
			Bounds = { CenterOffset = { X = 20, Y = -5.5, Z = 16 }, Size = { X = 24, Y = 10, Z = 16 } },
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
			Bounds = { CenterOffset = { X = 20, Y = -5.5, Z = 0 }, Size = { X = 24, Y = 10, Z = 16 } },
			Windows = {},
			Doors = { "water_reservoir_door" },
			Functions = { "water_storage" },
			RepairRequirements = STD_REPAIR,
			LevelUpgrades = {
				[1] = { LaborCost = 3, Requirements = UNLOCK_STD.Requirements, Benefit = "Unlocks Basement Water Reservoir (+12 Base Storage slots)", ContainerBonus = { Id = "base_storage", Slots = 12 } },
				[2] = { LaborCost = 4, Requirements = UPGRADE_LV2_STD.Requirements, Benefit = "+8 Base Storage slots", ContainerBonus = { Id = "base_storage", Slots = 8 } },
				[3] = { LaborCost = 6, Requirements = UPGRADE_LV3_STD.Requirements, Benefit = "+10 Base Storage slots", ContainerBonus = { Id = "base_storage", Slots = 10 } },
			},
		},
		{
			Id = "reinforced_shelter",
			FloorId = "basement",
			RoomType = "ReinforcedShelter",
			DisplayName = "Reinforced Shelter",
			StartsUnlocked = false,
			QualifiesForNpcExpansion = true,
			Bounds = { CenterOffset = { X = 20, Y = -5.5, Z = -16 }, Size = { X = 24, Y = 10, Z = 16 } },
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
			Bounds = { CenterOffset = { X = -31, Y = 3, Z = -45 }, Size = { X = 18, Y = 6, Z = 14 } },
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
			Bounds = { CenterOffset = { X = 29, Y = 3, Z = -48 }, Size = { X = 18, Y = 6, Z = 14 } },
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

	-- Legacy/named infrastructure upgrades (now routed to centralized base_storage)
	Upgrades = {
		general_storage_expansion = {
			Id = "general_storage_expansion",
			DisplayName = "Base Storage Expansion",
			Description = "Expands the Shelter Base Storage (+8 slots per level). Preserves reusable tool.",
			TargetRoomId = "storage_room",
			TargetContainerId = "base_storage",
			MaxLevel = 2,
			CapacityBonusPerLevel = 8,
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
	-- 0.7.3.1 server-validated world interactions (RequestWorldInteraction)
	InteractionDistanceTolerance = 3, -- studs on top of the prompt's MaxActivationDistance (latency)
	InteractionLineOfSightTolerance = 3.5, -- a ray stopping this close to the target still counts as visible
	-- 0.7.3.1 drop placement: downward floor search below the drop point
	DropFloorSearchUp = 3,
	DropFloorSearchDown = 14,
}

-- 0.7.5 dev mode (testing tool, docs/DEV_MODE.md): pause and speed up the clock, jump to a day
-- and phase, save and load the match in memory, give items and Energy. Off outside Studio unless
-- AllowOutsideStudio is turned on on purpose, and then only for authorized developers. Unused,
-- it changes nothing: normal phase durations and economy values stay as they are.
Config.DevMode = {
	EnabledInStudio = true,
	AllowOutsideStudio = false,
	MaxTimeScale = 10,
	TimeScaleOptions = { 0.5, 1, 2, 5, 10 }, -- the Dev page buttons; 0 is Pause
	GoToStepSeconds = 1, -- simulated seconds per clock step when jumping to a day and phase
	GoToMaxSimSeconds = 7200,
	MaxSnapshots = 8,
	MaxGiveQuantity = 50,
	MaxGiveEnergy = 10,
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

-- Version 0.7.2: Movement rework after the owner playtest (0.7.1 values 9.6 / 12.65 were too slow).
-- Comfortable walking, limited sprinting: ~8.3 s of continuous sprint, recovery starts 1.5 s after sprint stops.
Config.Stamina = {
	WalkSpeed = 14,
	SprintSpeed = 19,
	MaxStamina = 100, -- mirrors Config.Survival.BaseMaxStamina (dehydration still caps it)
	SprintDrainPerSecond = 12,
	RecoveryPerSecond = 10,
	RecoveryDelay = 1.5,
	ExhaustionRecoveryThreshold = 30,
	SprintFovBoost = 6, -- client-side presentation only
}

Config.Phases = {
	DayZero = "DayZero",
	DawnRation = "DawnRation",
	Day = "Day",
	Sunset = "Sunset",
	Night = "Night",
	MatchEnd = "MatchEnd",
}

Config.PhaseDurations = {
	DayZero = 60,
	DawnRation = 60,
	Day = 150,
	Sunset = 45,
	Night = 120,
}

-- 0.8.0 lobby entry (docs/knowledge/decisions/D-005-lobby.md): how long Day 0 waits for the rest of
-- the lobby group after the first member arrives before the match goes on with whoever came.
Config.Lobby = {
	GroupWaitSeconds = 20,
}

Config.DevPhaseDurations = {
	DayZero = 20,
	DawnRation = 20,
	Day = 24,
	Sunset = 10,
	Night = 30,
}

-- Version 0.7.1: Mandatory Host-Controlled Dawn Ration Distribution
Config.Rationing = {
	FallbackTimeoutSeconds = 60,
	DevFallbackTimeoutSeconds = 20,
	FallbackPolicy = "SuggestAll", -- "SuggestAll" (greedy deprived-first) | "ConfirmCurrentDraft"
	AllowManualOutsideDawn = false,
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
			DisplayName = "Chocolate -> 1x Canned Beans (2F)",
			GiveItemId = "chocolate_bar",
			GiveQuantity = 1,
			ReceiveItemId = "canned_beans",
			ReceiveQuantity = 1,
			MaxStock = 2,
		},
		{
			OfferId = "barter_choc_water",
			DisplayName = "Chocolate -> 1x Water Bottle (2W)",
			GiveItemId = "chocolate_bar",
			GiveQuantity = 1,
			ReceiveItemId = "water_bottle",
			ReceiveQuantity = 1,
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

-- 0.7.3.1: window state is OpenState (Open/Closed) + LockState + Condition; protection
-- comes only from window_barricade construction (see WindowProtection.luau).
Config.WindowStates = {
	Open = "Open",
	Closed = "Closed",
}

-- 0.7.3.1: provisional server-owned lock/unlock lifecycle (the final minigame belongs to
-- the next UI milestone). The server completes the action itself after LockDurationSeconds;
-- a client "Complete" earlier than that is refused and client "Success" is never trusted.
Config.DoorWindow = {
	LockDurationSeconds = 1.2,
	MaxInteractionAgeSeconds = 15,
	-- Doors that exist as interactive rigs in ShelterMap (Door_<id>). Only these can be reinforced;
	-- the other room door ids in Shelter.Rooms have no physical door until environment integration.
	PhysicalDoorIds = { "front_door", "back_door" },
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
	-- INC-2026-12-16-13: the engine's native keys for every game ProximityPrompt. Mouse buttons carry
	-- KeyCode.Unknown, and a prompt whose GamepadKeyCode was Unknown fired on every left or right click
	-- (seen live: changing only the keyboard key did not stop it; changing the gamepad key did). The game
	-- never fires prompts natively (E/F and gamepad X/Y go through the Input Action System and
	-- RequestWorldInteraction), so both native keys are keys the game never uses. Never set either to
	-- "Unknown", or to a key the game binds (E, F, ButtonX, ButtonY, ...).
	NativePromptKeyboardKey = "F15",
	NativePromptGamepadKey = "ButtonL2",
}

-- 0.7.4a: the owner's original model library (A01-A06). Visual only: no item, loot, price or
-- economy value lives here. Models are looked up by name in ReplicatedStorage.OwnerAssets; while a
-- model is missing there, the existing placeholder stays visible, so gameplay never depends on it.
Config.Assets = {
	-- Studio 3D Importer with "Scale Unit: Meters" (owner's LEIA-ME): 1 stud = 0.28 m
	StudsPerMeter = 1 / 0.28,
	-- The FBX files are Y-up with their front on +Z; Roblox fronts are -Z (LookVector). Turn every
	-- imported model this many degrees about Y so its front matches the placement. Calibrate once in
	-- Studio against A05_01_Sofa (docs/ASSET_IMPORT.md); every model shares the same export setting.
	ImportFrontYawDegrees = 180,
	-- Hand-held props (food, drinks, tools) are drawn larger than real life so they read at the
	-- game's character scale. Furniture, appliances and electronics stay at real size.
	PropScale = 1.6,
	-- Client-side shelf dressing in the supermarket (purely decorative, never collectible)
	ShelfDecorEnabled = true,
	-- Live check 2026-12-16: with two rows and 1400 the budget ran out after 99 of 430 volumes and the
	-- rest kept their coloured boxes. At one row the live map plans 2730 models, 2791 with the Lv2
	-- shelter shelves (personal pool); a test keeps the plan under this cap. 2700 placed ran at ~60 FPS.
	MaxShelfDecorModels = 2900,
	ShelfDecorGap = 0.06,
	ShelfDecorMaxRows = 1,
	-- 0.7.4c: Day 0 is the first day of the collapse and the store is being grabbed empty, so its
	-- shelves show more and wider gaps than the shelter shelves (owner, 2026-12-17). Visual only: the
	-- 24 collectible items are unchanged.
	SupermarketShelfEmptyChance = 0.45,
	SupermarketShelfEmptyWidth = 4,
	-- Inventory slots show a ViewportFrame of the owner's model when it is available
	InventoryPreviews = true,
}

return Config
