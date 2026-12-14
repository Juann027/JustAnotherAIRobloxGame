--!strict
--[[
	Config.luau
	Central configurable parameters for Version 0.3.0 (Shelter Management).
	All durations, capacities, room/container specs, shelter upgrades, occupancy rules,
	security policies, and survival rules are defined here as a single source of truth.
]]

local Config = {}

Config.Version = "0.4.0"

-- Inventory
Config.BackpackCapacity = 8 -- Provisional starting slots per survivor (upgradeable per player later)
Config.MaxBackpackCapacity = 16

-- Shelter storage container definitions (each associated with a RoomId)
Config.Containers = {
	{
		Id = "general_crate",
		DisplayName = "General Storage Crate",
		RoomId = "kitchen",
		Capacity = 16,
		AllowedCategories = nil, -- Accepts all categories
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
	{
		Id = "weapon_storage",
		DisplayName = "Weapon Storage",
		RoomId = "bedroom",
		Capacity = 8,
		AllowedCategories = { "Weapons" },
		AssetKey = "prop_shelter_weapon_storage",
	},
}

-- Server-authoritative Shelter Registry (Version 0.3.0)
Config.Shelter = {
	ShelterId = "suburban_house_01",
	DisplayName = "Suburban House Shelter",
	Occupancy = {
		SoloCompanionAllowance = 1, -- Solo starts with 1 companion NPC without needing expansion
		QualifyingRoomsPerAdditionalNpc = 2, -- +1 additional NPC per 2 qualifying unlocked rooms
		-- Provisional baseline: Living Room + Kitchen = 2 base rooms; Bedroom + Blocked Room = +2 -> +1 NPC slot on unlock
		StartingBaselineRoomsForExpansion = 2,
	},
	Rooms = {
		{
			Id = "living_room",
			RoomType = "LivingRoom",
			DisplayName = "Living Room",
			StartsUnlocked = true,
			QualifiesForNpcExpansion = true,
			Windows = { "living_room_window" },
			Doors = { "front_door" },
			Functions = { "shelter_management", "host_controls", "tool_storage" },
			RepairRequirements = {
				{ ItemId = "wood_planks", Quantity = 1, Reusable = false },
				{ Tag = "tool", Quantity = 1, Reusable = true },
			},
		},
		{
			Id = "kitchen",
			RoomType = "Kitchen",
			DisplayName = "Kitchen",
			StartsUnlocked = true,
			QualifiesForNpcExpansion = true,
			Windows = {},
			Doors = { "back_door" },
			Functions = { "food_storage", "water_storage", "refrigerator", "rationing" },
			RepairRequirements = {
				{ ItemId = "wood_planks", Quantity = 1, Reusable = false },
				{ Tag = "tool", Quantity = 1, Reusable = true },
			},
		},
		{
			Id = "bedroom",
			RoomType = "Bedroom",
			DisplayName = "Bedroom",
			StartsUnlocked = true,
			QualifiesForNpcExpansion = true,
			Windows = { "bedroom_window" },
			Doors = {},
			Functions = { "occupancy", "resting_future", "weapon_storage" },
			RepairRequirements = {
				{ ItemId = "wood_planks", Quantity = 1, Reusable = false },
				{ Tag = "tool", Quantity = 1, Reusable = true },
			},
		},
		{
			Id = "blocked_room",
			RoomType = "ExpansionRoom",
			DisplayName = "Blocked Room",
			StartsUnlocked = false,
			QualifiesForNpcExpansion = true,
			Windows = {},
			Doors = { "blocked_room_door" },
			Functions = { "expansion_capacity", "future_workspace" },
			UnlockUpgradeId = "blocked_room_unlock",
			RepairRequirements = {
				{ ItemId = "wood_planks", Quantity = 1, Reusable = false },
				{ Tag = "tool", Quantity = 1, Reusable = true },
			},
		},
	},
	-- Data-driven shelter upgrades (server-defined costs validated against simulations/survival_economy.py)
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
			DisplayName = "Unbarricade Blocked Room",
			Description = "Clears the barricade into the Blocked Room, increasing shelter occupancy capacity.",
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
	MaintenanceLaborCost = 1,
}

-- Daily Energy / Labor Budget (Version 0.4.0 — NOT sprint stamina, NOT an inventory item)
Config.Energy = {
	BaseDailyEnergy = 4, -- Provisional: 4 Energy per healthy survivor per day
	MissedFoodEnergyPenalty = 1,
	MissedWaterEnergyPenalty = 1,
	InjuredHealthRatioThreshold = 0.70,
	InjuredEnergyPenalty = 1,
	MinAliveDailyEnergy = 1,
	NewRecruitFirstDayEnergy = 2, -- Newly recruited NPC joins mid-day with 2E remaining
}

-- Data-driven Professions (Version 0.4.0 — active modifiers only for currently implemented actions)
Config.Professions = {
	Civilian = {
		Id = "Civilian",
		DisplayName = "Civilian",
		Description = "General survivor with standard labor efficiency.",
		UpgradeEnergyDiscount = 0,
		MaintenanceSavesMaterialOnDamaged = false,
	},
	Carpenter = {
		Id = "Carpenter",
		DisplayName = "Carpenter",
		Description = "Reduces Energy cost by 1 (min 1) on storage expansion and room-unlocking work.",
		UpgradeEnergyDiscount = 1,
		MaintenanceSavesMaterialOnDamaged = false,
	},
	Mechanic = {
		Id = "Mechanic",
		DisplayName = "Mechanic",
		Description = "Can repair Damaged rooms using 1 Energy and a reusable tool without consuming wood.",
		UpgradeEnergyDiscount = 0,
		MaintenanceSavesMaterialOnDamaged = true,
	},
	Farmer = {
		Id = "Farmer",
		DisplayName = "Farmer",
		Description = "Future agriculture specialist (production bonus planned for 0.5.0).",
		UpgradeEnergyDiscount = 0,
		MaintenanceSavesMaterialOnDamaged = false,
	},
	Scavenger = {
		Id = "Scavenger",
		DisplayName = "Scavenger",
		Description = "Future expedition specialist (scavenging bonus planned for 0.6.0).",
		UpgradeEnergyDiscount = 0,
		MaintenanceSavesMaterialOnDamaged = false,
	},
	Medic = {
		Id = "Medic",
		DisplayName = "Medic",
		Description = "Future medical specialist (injury recovery bonus planned for later milestones).",
		UpgradeEnergyDiscount = 0,
		MaintenanceSavesMaterialOnDamaged = false,
	},
}

-- Starting Companion & Daytime Recruitment Candidate Pool (Version 0.4.0)
Config.Recruitment = {
	SoloCompanion = {
		Id = "npc_companion_01",
		DisplayName = "Alex",
		Profession = "Civilian",
	},
	CandidatePool = {
		{ DisplayName = "Sam", Profession = "Carpenter" },
		{ DisplayName = "Elena", Profession = "Mechanic" },
		{ DisplayName = "Marcus", Profession = "Scavenger" },
		{ DisplayName = "Nora", Profession = "Farmer" },
		{ DisplayName = "Devon", Profession = "Medic" },
	},
}

-- Security & server-side authorization
Config.Security = {
	AllowDevActionsInStudio = true, -- Studio playtests allow dev actions; live servers require authorization
	AuthorizedDevUserIds = {} :: { number }, -- Optional explicit allowlist for live testing
	AllowRestartOnMatchEnd = true,
	MaxPlayerTransferDistance = 16,
	MaxDropOffset = 4,
	RemoteRateLimitSeconds = 0.15, -- Per-player rate limit on state-mutating remote actions
}

-- Survival rules (independent food & water requirements)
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

-- Phase identifiers
Config.Phases = {
	DayZero = "DayZero",
	Day = "Day",
	Sunset = "Sunset",
	Night = "Night",
	MatchEnd = "MatchEnd",
}

-- Standard phase durations (seconds)
Config.PhaseDurations = {
	DayZero = 60,
	Day = 150,
	Sunset = 45,
	Night = 120,
}

-- Shortened development/testing phase durations (seconds)
Config.DevPhaseDurations = {
	DayZero = 25,
	Day = 30,
	Sunset = 15,
	Night = 35,
}

Config.DefaultDevFastMode = false

-- Window states
Config.WindowStates = {
	Open = "Open",
	Closed = "Closed",
	Covered = "Covered",
}

-- Nighttime threat timing (seconds)
Config.NightThreat = {
	StandardTriggerDelay = 15,
	DevTriggerDelay = 6,
	GraceDuration = 16,
	BlockedKnockDuration = 6,
}

-- Optional audio hooks (intentionally empty; no unverified Roblox asset IDs)
Config.Audio = {
	KnockSoundId = "",
	BreachSoundId = "",
	PickupSoundId = "",
}

-- World layout origins
Config.World = {
	SupermarketOrigin = { X = 0, Y = 0, Z = 0 },
	ShelterOrigin = { X = 0, Y = 0, Z = 260 },
	MaxPickupDistance = 16,
	MaxInteractDistance = 16,
}

return Config
