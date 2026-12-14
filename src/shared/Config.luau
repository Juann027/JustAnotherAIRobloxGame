--!strict
--[[
	Config.luau
	Central configurable parameters for Version 0.2.0 (Inventory & Resource Management).
	All durations, capacities, container specs, security policies, and survival rules
	are defined here so balancing and testing require no logic changes.
]]

local Config = {}

Config.Version = "0.2.0"

-- Inventory
Config.BackpackCapacity = 8 -- Provisional starting slots per survivor (upgradeable per player later)
Config.MaxBackpackCapacity = 16 -- Architectural ceiling for future upgrades

-- Shelter storage container definitions (logical containers; visuals are simple placeholders)
Config.Containers = {
	{
		Id = "general_crate",
		DisplayName = "General Storage Crate",
		Capacity = 16,
		AllowedCategories = nil, -- Accepts all categories
		AssetKey = "prop_shelter_storage_crate",
	},
	{
		Id = "food_cabinet",
		DisplayName = "Food Storage Cabinet",
		Capacity = 12,
		AllowedCategories = { "Food" },
		AssetKey = "prop_shelter_food_cabinet",
	},
	{
		Id = "water_container",
		DisplayName = "Water Storage Container",
		Capacity = 12,
		AllowedCategories = { "Water" },
		AssetKey = "prop_shelter_water_container",
	},
	{
		Id = "refrigerator",
		DisplayName = "Refrigerator",
		Capacity = 10,
		AllowedCategories = { "Food", "Water" },
		AssetKey = "prop_shelter_refrigerator",
	},
	{
		Id = "tool_storage",
		DisplayName = "Tool Storage",
		Capacity = 10,
		AllowedCategories = { "Tools", "Materials" },
		AssetKey = "prop_shelter_tool_storage",
	},
	{
		Id = "weapon_storage",
		DisplayName = "Weapon Storage",
		Capacity = 8,
		AllowedCategories = { "Weapons" },
		AssetKey = "prop_shelter_weapon_storage",
	},
}

-- Security & server-side authorization
Config.Security = {
	AllowDevActionsInStudio = true, -- Studio playtests allow dev actions; live servers require authorization
	AuthorizedDevUserIds = {} :: { number }, -- Optional explicit allowlist for live testing
	AllowRestartOnMatchEnd = true, -- Any living/session player may restart once MatchEnd is reached
	MaxPlayerTransferDistance = 16,
	MaxDropOffset = 4,
}

-- Survival rules (independent food & water requirements)
Config.Survival = {
	BaseMaxHealth = 100,
	BaseMaxStamina = 100,
	DailyFoodRequirement = 1,
	DailyWaterRequirement = 1,
	MissedFoodMaxHealthPenalty = 0.30, -- -30% max health after 1 missed day
	MissedWaterMaxStaminaPenalty = 0.40, -- -40% max stamina after 1 missed day
	ConsecutiveMissedDaysForDeath = 2, -- 2 consecutive missed days in either category = death
	FoodHealAmount = 20, -- Small health recovery when eating
	WaterStaminaRestoreAmount = 30, -- Stamina recovery when drinking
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
	DayZero = 60, -- Required 60-second supermarket collection
	Day = 150, -- Proposed Day cycle
	Sunset = 45, -- Proposed Dusk/Sunset preparation
	Night = 120, -- Proposed Night survival
}

-- Shortened development/testing phase durations (seconds)
Config.DevPhaseDurations = {
	DayZero = 25,
	Day = 30,
	Sunset = 15,
	Night = 35,
}

-- Default to standard durations; toggleable at runtime by authorized dev testers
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

-- Optional audio hooks (left empty so no invented/unverified Roblox asset IDs are used)
Config.Audio = {
	KnockSoundId = "",
	BreachSoundId = "",
	PickupSoundId = "",
}

-- World layout origins (keeps Supermarket and Shelter cleanly separated)
Config.World = {
	SupermarketOrigin = { X = 0, Y = 0, Z = 0 },
	ShelterOrigin = { X = 0, Y = 0, Z = 260 },
	MaxPickupDistance = 16,
	MaxInteractDistance = 16,
}

return Config
