--!strict
--[[
	RationLogic.luau
	Pure Luau server-authoritative Dawn Ration Distribution engine (Version 0.7.1).
	Replaces dusk auto-rationing and ordinary manual Eat/Drink actions with a
	mandatory host-controlled dawn allocation phase at the start of every day
	(including Day 1).

	Lifecycle on each new Dawn:
	1. BeginSession(dayNumber, ...) collects eligible vs ineligible survivors and initializes draft.
	2. Host toggles Food/Water per eligible survivor independently (UpdateDraft) or uses
	   ApplySuggestedDistribution (greedy deprived-first). Non-host clients view live state.
	3. ConfirmDistribution validates host authority, prevents duplicate confirmation, checks
	   accessible unreserved base storage stock atomically, consumes 1 portion per assignment
	   (preserving remaining portions on 2-portion items), resolves daily survival consequences
	   EXACTLY ONCE, and renews daily labor Energy according to resulting conditions.
	4. Timeout / host-disconnect fallback ensures the match never stalls permanently.
]]

local SurvivalLogic = if script
	then require(script.Parent:WaitForChild("SurvivalLogic"))
	else require("./SurvivalLogic")

local RationLogic = {}

export type SurvivorAllocation = {
	Food: boolean,
	Water: boolean,
}

export type RationSession = {
	Active: boolean,
	Confirmed: boolean,
	DayNumber: number,
	DraftAllocations: { [string]: SurvivorAllocation },
	HasHostEdited: boolean,
	LastResolvedDay: number,
}

export type RationFailure = {
	SurvivorId: string,
	DisplayName: string,
	Category: string,
	Reason: string,
}

export type ConfirmResult = {
	Success: boolean,
	Message: string,
	FoodConsumed: number,
	WaterConsumed: number,
	BoundaryResult: any?,
	Failures: { RationFailure }?,
}

function RationLogic.New(): RationSession
	return {
		Active = false,
		Confirmed = false,
		DayNumber = 0,
		DraftAllocations = {},
		HasHostEdited = false,
		LastResolvedDay = 0,
	}
end

function RationLogic.Reset(session: RationSession)
	session.Active = false
	session.Confirmed = false
	session.DayNumber = 0
	session.DraftAllocations = {}
	session.HasHostEdited = false
	session.LastResolvedDay = 0
end

-- Explicit, consistent eligibility policy (owner decision, 0.7.3.1):
-- Living Home-team survivors are eligible for shelter rations, including humans who are
-- temporarily disconnected (the host may still feed them). Dead or away-on-expedition survivors
-- are ineligible and receive 0 from shelter stock. A disconnected survivor still cannot spend
-- Energy or perform tasks (SurvivorRegistry.CanSpendEnergy requires IsPresent), and survival
-- consequences keep applying at dusk whether or not they are connected.
function RationLogic.GetEligibility(rec: any): (boolean, string)
	if not rec then
		return false, "Unknown"
	end
	if not rec.Survival or not rec.Survival.IsAlive then
		return false, "Dead"
	end
	if rec.Team ~= "Home" then
		return false, "On Expedition"
	end
	if not rec.IsPresent then
		return true, "Eligible (offline)"
	end
	return true, "Eligible"
end

function RationLogic.BeginSession(
	session: RationSession,
	dayNumber: number,
	regState: any,
	invLogic: any,
	invState: any,
	shelterLogic: any,
	shelterState: any,
	catalog: any,
	matchState: any?
)
	session.Active = true
	session.Confirmed = false
	session.DayNumber = dayNumber
	session.DraftAllocations = {}
	session.HasHostEdited = false

	for _, sid in ipairs(regState.SurvivorOrder) do
		local rec = regState.Survivors[sid]
		local eligible = RationLogic.GetEligibility(rec)
		if eligible then
			session.DraftAllocations[sid] = { Food = false, Water = false }
		end
	end

	-- Pre-populate a helpful initial draft without auto-confirming (host still reviews & confirms)
	RationLogic.ApplySuggestedDistribution(session, regState, invLogic, invState, shelterLogic, shelterState, catalog, matchState)
	session.HasHostEdited = false
end

function RationLogic.GetProjectedDemand(session: RationSession, regState: any): (number, number)
	local foodNeed = 0
	local waterNeed = 0
	for sid, alloc in pairs(session.DraftAllocations) do
		local rec = regState.Survivors[sid]
		if RationLogic.GetEligibility(rec) then
			if alloc.Food then
				foodNeed += 1
			end
			if alloc.Water then
				waterNeed += 1
			end
		end
	end
	return foodNeed, waterNeed
end

function RationLogic.UpdateDraft(
	session: RationSession,
	actorPlayerKey: string,
	targetSurvivorId: string,
	category: "Food" | "Water",
	assigned: boolean,
	shelterLogic: any,
	shelterState: any,
	regState: any
): (boolean, string)
	if not session.Active or session.Confirmed then
		return false, "Dawn ration distribution is not currently active"
	end
	if not shelterLogic.IsHost(shelterState, actorPlayerKey) then
		return false, "Only the shelter host can modify daily ration distribution"
	end
	local rec = regState.Survivors[targetSurvivorId]
	local eligible, reason = RationLogic.GetEligibility(rec)
	if not eligible then
		return false, string.format("%s is not eligible for shelter rations (%s)", if rec then rec.DisplayName else targetSurvivorId, reason)
	end
	if category ~= "Food" and category ~= "Water" then
		return false, "Invalid ration category"
	end

	local alloc = session.DraftAllocations[targetSurvivorId]
	if not alloc then
		alloc = { Food = false, Water = false }
		session.DraftAllocations[targetSurvivorId] = alloc
	end
	if category == "Food" then
		alloc.Food = assigned == true
	else
		alloc.Water = assigned == true
	end
	session.HasHostEdited = true
	return true, "Updated ration selection"
end

-- Greedy suggestion prioritizing survivors closest to starvation/dehydration, capped by available unreserved stock
function RationLogic.ApplySuggestedDistribution(
	session: RationSession,
	regState: any,
	invLogic: any,
	invState: any,
	shelterLogic: any,
	shelterState: any,
	catalog: any,
	matchState: any?
): (number, number)
	local accessFilter = shelterLogic.MakeContainerAccessFilter(shelterState, matchState)
	local overview = invLogic.GetShelterOverview(invState, catalog, accessFilter)
	local availFood = (overview.AccessibleByCategory and overview.AccessibleByCategory.Food) or 0
	local availWater = (overview.AccessibleByCategory and overview.AccessibleByCategory.Water) or 0

	local eligibleList: { any } = {}
	for _, sid in ipairs(regState.SurvivorOrder) do
		local rec = regState.Survivors[sid]
		if RationLogic.GetEligibility(rec) then
			table.insert(eligibleList, rec)
			session.DraftAllocations[sid] = { Food = false, Water = false }
		else
			session.DraftAllocations[sid] = nil
		end
	end

	-- Prioritize Food: higher missed food days first, then humans before NPCs
	local foodOrder = table.clone(eligibleList)
	table.sort(foodOrder, function(a, b)
		if a.Survival.ConsecutiveMissedFoodDays ~= b.Survival.ConsecutiveMissedFoodDays then
			return a.Survival.ConsecutiveMissedFoodDays > b.Survival.ConsecutiveMissedFoodDays
		end
		if a.SurvivorType ~= b.SurvivorType then
			return a.SurvivorType == "Human"
		end
		return a.SurvivorId < b.SurvivorId
	end)

	local assignedFood = 0
	for _, rec in ipairs(foodOrder) do
		if assignedFood < availFood then
			session.DraftAllocations[rec.SurvivorId].Food = true
			assignedFood += 1
		end
	end

	-- Prioritize Water: higher missed water days first, then humans before NPCs
	local waterOrder = table.clone(eligibleList)
	table.sort(waterOrder, function(a, b)
		if a.Survival.ConsecutiveMissedWaterDays ~= b.Survival.ConsecutiveMissedWaterDays then
			return a.Survival.ConsecutiveMissedWaterDays > b.Survival.ConsecutiveMissedWaterDays
		end
		if a.SurvivorType ~= b.SurvivorType then
			return a.SurvivorType == "Human"
		end
		return a.SurvivorId < b.SurvivorId
	end)

	local assignedWater = 0
	for _, rec in ipairs(waterOrder) do
		if assignedWater < availWater then
			session.DraftAllocations[rec.SurvivorId].Water = true
			assignedWater += 1
		end
	end

	session.HasHostEdited = true
	return assignedFood, assignedWater
end

-- Atomic server-side confirmation:
-- Consumes assigned portions -> resolves daily survival boundary ONCE -> renews daily Energy!
function RationLogic.ConfirmDistribution(
	session: RationSession,
	actorPlayerKey: string?,
	isFallback: boolean,
	regLogic: any,
	regState: any,
	invLogic: any,
	invState: any,
	shelterLogic: any,
	shelterState: any,
	catalog: any,
	config: any,
	matchState: any?
): ConfirmResult
	if not session.Active then
		return { Success = false, Message = "No active dawn ration session", FoodConsumed = 0, WaterConsumed = 0 }
	end
	if session.Confirmed or session.LastResolvedDay == session.DayNumber then
		return { Success = false, Message = "Today's rations have already been confirmed", FoodConsumed = 0, WaterConsumed = 0 }
	end
	if not isFallback then
		if not actorPlayerKey or not shelterLogic.IsHost(shelterState, actorPlayerKey) then
			return { Success = false, Message = "Only the shelter host can confirm dawn ration distribution", FoodConsumed = 0, WaterConsumed = 0 }
		end
	end

	local accessFilter = shelterLogic.MakeContainerAccessFilter(shelterState, matchState)
	local overview = invLogic.GetShelterOverview(invState, catalog, accessFilter)
	local availFood = (overview.AccessibleByCategory and overview.AccessibleByCategory.Food) or 0
	local availWater = (overview.AccessibleByCategory and overview.AccessibleByCategory.Water) or 0

	-- On fallback timeout, ensure draft never exceeds available stock
	if isFallback then
		local policy = (config.Rationing and config.Rationing.FallbackPolicy) or "SuggestAll"
		local needF, needW = RationLogic.GetProjectedDemand(session, regState)
		if policy == "SuggestAll" or not session.HasHostEdited or needF > availFood or needW > availWater then
			RationLogic.ApplySuggestedDistribution(session, regState, invLogic, invState, shelterLogic, shelterState, catalog, matchState)
		end
	end

	local foodNeed, waterNeed = RationLogic.GetProjectedDemand(session, regState)
	if foodNeed > availFood then
		return {
			Success = false,
			Message = string.format("Not enough accessible Food portions (assigned %d, available %d)", foodNeed, availFood),
			FoodConsumed = 0,
			WaterConsumed = 0,
		}
	end
	if waterNeed > availWater then
		return {
			Success = false,
			Message = string.format("Not enough accessible Water portions (assigned %d, available %d)", waterNeed, availWater),
			FoodConsumed = 0,
			WaterConsumed = 0,
		}
	end

	-- Execute portion consumption in deterministic SurvivorOrder.
	-- S2 (0.7.3.1): a portion that cannot be served is no longer skipped silently; it is reported
	-- back (Failures + message) so the host knows exactly who went without and why.
	local foodConsumed = 0
	local waterConsumed = 0
	local failures: { RationFailure } = {}
	local function serve(rec: any, category: string): boolean
		local cid, eid = invLogic.FindConsumableInShelter(invState, category, catalog, accessFilter)
		if not cid or not eid then
			table.insert(failures, { SurvivorId = rec.SurvivorId, DisplayName = rec.DisplayName, Category = category, Reason = "no accessible portion found" })
			return false
		end
		local ok = invLogic.ConsumeItemPortion(invState, "Container", cid, eid, category, catalog)
		if not ok then
			table.insert(failures, { SurvivorId = rec.SurvivorId, DisplayName = rec.DisplayName, Category = category, Reason = "portion could not be consumed" })
		end
		return ok
	end
	for _, sid in ipairs(regState.SurvivorOrder) do
		local rec = regState.Survivors[sid]
		local alloc = session.DraftAllocations[sid]
		if rec and alloc and RationLogic.GetEligibility(rec) then
			if alloc.Food and serve(rec, "Food") then
				SurvivalLogic.ConsumeFood(rec.Survival, config.Survival)
				foodConsumed += 1
			end
			if alloc.Water and serve(rec, "Water") then
				SurvivalLogic.ConsumeWater(rec.Survival, config.Survival)
				waterConsumed += 1
			end
		end
	end

	-- Resolve daily survival consequences EXACTLY ONCE
	local boundaryResult = regLogic.ResolveDailyBoundary(regState, config)

	-- Renew daily labor Energy according to the resulting survivor conditions!
	regLogic.RenewDailyEnergyAtDawn(regState, session.DayNumber, config)

	session.Confirmed = true
	session.Active = false
	session.LastResolvedDay = session.DayNumber

	local prefix = if isFallback then "Auto-confirmed (timeout): " else "Dawn rations confirmed: "
	local message = string.format("%sDistributed %d Food and %d Water portion(s).", prefix, foodConsumed, waterConsumed)
	if #failures > 0 then
		local parts = {}
		for _, f in ipairs(failures) do
			table.insert(parts, string.format("%s (%s: %s)", f.DisplayName, f.Category, f.Reason))
		end
		message ..= " Could not serve: " .. table.concat(parts, ", ") .. "."
	end
	return {
		Success = true,
		Message = message,
		FoodConsumed = foodConsumed,
		WaterConsumed = waterConsumed,
		BoundaryResult = boundaryResult,
		Failures = failures,
	}
end

function RationLogic.BuildPayload(
	session: RationSession,
	regState: any,
	invLogic: any,
	invState: any,
	shelterLogic: any,
	shelterState: any,
	catalog: any,
	matchState: any?
)
	local accessFilter = shelterLogic.MakeContainerAccessFilter(shelterState, matchState)
	local overview = invLogic.GetShelterOverview(invState, catalog, accessFilter)
	local availFood = (overview.AccessibleByCategory and overview.AccessibleByCategory.Food) or 0
	local availWater = (overview.AccessibleByCategory and overview.AccessibleByCategory.Water) or 0
	local projFood, projWater = RationLogic.GetProjectedDemand(session, regState)

	local survivors = {}
	for _, sid in ipairs(regState.SurvivorOrder) do
		local rec = regState.Survivors[sid]
		if rec then
			local eligible, reason = RationLogic.GetEligibility(rec)
			local alloc = session.DraftAllocations[sid] or { Food = false, Water = false }
			table.insert(survivors, {
				SurvivorId = rec.SurvivorId,
				DisplayName = rec.DisplayName,
				SurvivorType = rec.SurvivorType,
				Profession = rec.Profession,
				IsAlive = rec.Survival.IsAlive,
				Health = rec.Survival.Health,
				MaxHealth = rec.Survival.MaxHealth,
				Stamina = rec.Survival.Stamina,
				MaxStamina = rec.Survival.MaxStamina,
				ConsecutiveMissedFoodDays = rec.Survival.ConsecutiveMissedFoodDays,
				ConsecutiveMissedWaterDays = rec.Survival.ConsecutiveMissedWaterDays,
				Eligible = eligible,
				EligibilityReason = reason,
				AssignedFood = eligible and alloc.Food == true,
				AssignedWater = eligible and alloc.Water == true,
			})
		end
	end

	return {
		Active = session.Active,
		Confirmed = session.Confirmed,
		DayNumber = session.DayNumber,
		AvailableFood = availFood,
		AvailableWater = availWater,
		ProjectedFood = projFood,
		ProjectedWater = projWater,
		RemainingFood = availFood - projFood,
		RemainingWater = availWater - projWater,
		Survivors = survivors,
	}
end

return RationLogic
