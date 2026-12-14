--!strict
--[[
	Config.luau
	Central configurable parameters for Version 0.1.0 vertical slice.
	All durations, capacities, and survival rules are defined here so
	balancing and development testing require no logic changes.
]]

local Config = {}

Config.Version = "0.1.0"

-- Inventory
Config.BackpackCapacity = 8 -- Provisional starting slots per survivor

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

-- Default to standard durations; toggleable at runtime for testing
Config.DefaultDevFastMode = false

-- Window states
Config.WindowStates = {
	Open = "Open",
	Closed = "Closed",
	Covered = "Covered",
}

-- Nighttime threat timing (seconds)
Config.NightThreat = {
	StandardTriggerDelay = 15, -- Seconds into Night before incident starts
	DevTriggerDelay = 6,
	GraceDuration = 16, -- Seconds player has to close & cover exposed window
	BlockedKnockDuration = 6, -- Duration of muffled knocking when all windows are covered
}

-- Optional audio hooks (left empty so no invented/unverified Roblox asset IDs are used;
-- owner may populate with verified rbxassetid:// strings later)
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
	MaxInteractDistance = 14,
}

return Config
