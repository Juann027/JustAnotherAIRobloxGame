--!strict
--[[
	SurvivalLogic.luau
	Pure Luau individual survivor state and independent food/water rationing rules.
	Provisional rules:
	- 1 food unit per survivor per day; 1 missed day = -30% max health; 2 consecutive = death.
	- 1 water unit per survivor per day; 1 missed day = -40% max stamina; 2 consecutive = death.
	- Consuming the corresponding resource restores the affected attribute cap.
	- Daily consumption is resolved once at the established daily boundary.
]]

local SurvivalLogic = {}

export type SurvivalConfig = {
	BaseMaxHealth: number,
	BaseMaxStamina: number,
	DailyFoodRequirement: number,
	DailyWaterRequirement: number,
	MissedFoodMaxHealthPenalty: number,
	MissedWaterMaxStaminaPenalty: number,
	ConsecutiveMissedDaysForDeath: number,
	FoodHealAmount: number,
	WaterStaminaRestoreAmount: number,
}

export type SurvivorState = {
	Health: number,
	MaxHealth: number,
	Stamina: number,
	MaxStamina: number,
	IsExhausted: boolean,
	FoodConsumedToday: number,
	WaterConsumedToday: number,
	ConsecutiveMissedFoodDays: number,
	ConsecutiveMissedWaterDays: number,
	IsAlive: boolean,
	DeathReason: string?,
}

function SurvivalLogic.NewSurvivor(cfg: SurvivalConfig): SurvivorState
	return {
		Health = cfg.BaseMaxHealth,
		MaxHealth = cfg.BaseMaxHealth,
		Stamina = cfg.BaseMaxStamina,
		MaxStamina = cfg.BaseMaxStamina,
		IsExhausted = false,
		FoodConsumedToday = 0,
		WaterConsumedToday = 0,
		ConsecutiveMissedFoodDays = 0,
		ConsecutiveMissedWaterDays = 0,
		IsAlive = true,
		DeathReason = nil,
	}
end

function SurvivalLogic.ResetSurvivor(survivor: SurvivorState, cfg: SurvivalConfig)
	survivor.Health = cfg.BaseMaxHealth
	survivor.MaxHealth = cfg.BaseMaxHealth
	survivor.Stamina = cfg.BaseMaxStamina
	survivor.MaxStamina = cfg.BaseMaxStamina
	survivor.IsExhausted = false
	survivor.FoodConsumedToday = 0
	survivor.WaterConsumedToday = 0
	survivor.ConsecutiveMissedFoodDays = 0
	survivor.ConsecutiveMissedWaterDays = 0
	survivor.IsAlive = true
	survivor.DeathReason = nil
end

-- Physical sprint stamina step (independent of daily labor Energy; dehydration caps MaxStamina)
function SurvivalLogic.StepStamina(
	survivor: SurvivorState,
	dt: number,
	wantsSprint: boolean,
	staminaCfg: { SprintDrainPerSecond: number, RecoveryPerSecond: number, ExhaustionRecoveryThreshold: number, RecoveryDelay: number? }
): boolean
	if not survivor.IsAlive then
		survivor.Stamina = 0
		survivor.IsExhausted = true
		return false
	end
	survivor.Stamina = math.min(survivor.Stamina, survivor.MaxStamina)
	local s = survivor :: any

	if wantsSprint and not survivor.IsExhausted and survivor.Stamina > 0 then
		survivor.Stamina = math.max(0, survivor.Stamina - staminaCfg.SprintDrainPerSecond * dt)
		s.RecoveryCooldown = staminaCfg.RecoveryDelay or 0
		if survivor.Stamina <= 0 then
			survivor.IsExhausted = true
			return false
		end
		return true
	end

	-- 0.7.2: recovery only starts after RecoveryDelay seconds without sprinting
	local cooldown = (s.RecoveryCooldown or 0) :: number
	if cooldown > 0 then
		local used = math.min(cooldown, dt)
		s.RecoveryCooldown = cooldown - used
		dt -= used
		if dt <= 0 then
			return false
		end
	end
	survivor.Stamina = math.min(survivor.MaxStamina, survivor.Stamina + staminaCfg.RecoveryPerSecond * dt)
	local threshold = math.min(survivor.MaxStamina, staminaCfg.ExhaustionRecoveryThreshold)
	if survivor.IsExhausted and survivor.Stamina >= threshold then
		survivor.IsExhausted = false
	end
	return false
end

function SurvivalLogic.ConsumeFood(survivor: SurvivorState, cfg: SurvivalConfig): (boolean, string)
	if not survivor.IsAlive then
		return false, "Survivor is no longer alive"
	end
	if survivor.FoodConsumedToday >= cfg.DailyFoodRequirement then
		return false, "Already ate today's ration"
	end

	survivor.FoodConsumedToday += 1
	survivor.ConsecutiveMissedFoodDays = 0
	survivor.MaxHealth = cfg.BaseMaxHealth
	survivor.Health = math.min(survivor.MaxHealth, survivor.Health + cfg.FoodHealAmount)
	return true, "Ate food ration (Max Health restored)"
end

function SurvivalLogic.ConsumeWater(survivor: SurvivorState, cfg: SurvivalConfig): (boolean, string)
	if not survivor.IsAlive then
		return false, "Survivor is no longer alive"
	end
	if survivor.WaterConsumedToday >= cfg.DailyWaterRequirement then
		return false, "Already drank today's ration"
	end

	survivor.WaterConsumedToday += 1
	survivor.ConsecutiveMissedWaterDays = 0
	survivor.MaxStamina = cfg.BaseMaxStamina
	survivor.Stamina = math.min(survivor.MaxStamina, survivor.Stamina + cfg.WaterStaminaRestoreAmount)
	return true, "Drank water ration (Max Stamina restored)"
end

export type DayResolutionSummary = {
	MissedFood: boolean,
	MissedWater: boolean,
	Died: boolean,
	DeathReason: string?,
}

function SurvivalLogic.ResolveDayBoundary(survivor: SurvivorState, cfg: SurvivalConfig): DayResolutionSummary
	if not survivor.IsAlive then
		return {
			MissedFood = false,
			MissedWater = false,
			Died = false,
			DeathReason = survivor.DeathReason,
		}
	end

	local missedFood = false
	local missedWater = false

	-- Evaluate Food independently
	if survivor.FoodConsumedToday >= cfg.DailyFoodRequirement then
		survivor.ConsecutiveMissedFoodDays = 0
		survivor.MaxHealth = cfg.BaseMaxHealth
	else
		missedFood = true
		survivor.ConsecutiveMissedFoodDays += 1
		if survivor.ConsecutiveMissedFoodDays >= cfg.ConsecutiveMissedDaysForDeath then
			survivor.IsAlive = false
			survivor.Health = 0
			survivor.DeathReason = "Starvation (2 consecutive days without food)"
		else
			local reducedMaxHealth = math.floor(cfg.BaseMaxHealth * (1 - cfg.MissedFoodMaxHealthPenalty) + 0.5)
			survivor.MaxHealth = reducedMaxHealth
			survivor.Health = math.min(survivor.Health, survivor.MaxHealth)
		end
	end

	-- Evaluate Water independently
	if survivor.WaterConsumedToday >= cfg.DailyWaterRequirement then
		survivor.ConsecutiveMissedWaterDays = 0
		survivor.MaxStamina = cfg.BaseMaxStamina
	else
		missedWater = true
		survivor.ConsecutiveMissedWaterDays += 1
		if survivor.ConsecutiveMissedWaterDays >= cfg.ConsecutiveMissedDaysForDeath then
			survivor.IsAlive = false
			survivor.Health = 0
			if survivor.DeathReason then
				survivor.DeathReason = "Starvation and Dehydration (2 consecutive missed days)"
			else
				survivor.DeathReason = "Dehydration (2 consecutive days without water)"
			end
		else
			local reducedMaxStamina = math.floor(cfg.BaseMaxStamina * (1 - cfg.MissedWaterMaxStaminaPenalty) + 0.5)
			survivor.MaxStamina = reducedMaxStamina
			survivor.Stamina = math.min(survivor.Stamina, survivor.MaxStamina)
		end
	end

	-- Reset daily consumption counters for the next day
	survivor.FoodConsumedToday = 0
	survivor.WaterConsumedToday = 0

	return {
		MissedFood = missedFood,
		MissedWater = missedWater,
		Died = not survivor.IsAlive,
		DeathReason = survivor.DeathReason,
	}
end

return SurvivalLogic
