--!strict
--[[
	ExpeditionLogic.luau
	Pure Luau server-authoritative expedition management for Version 0.6.0.
	Handles:
	- Home vs Expedition team transitions (preserving Energy; never regenerating)
	- Shelter attendance guard (cannot leave shelter completely unattended)
	- Finite physical expedition loot tracking (prevents duplication on re-entry)
	- Timed NPC scavenging expeditions backed by a finite server loot pool
	- Scavenger profession yield bonus & strict storage conservation
]]

local ExpeditionLogic = {}

export type HumanExpeditionRecord = {
	SurvivorId: string,
	SiteId: string,
	DepartedDay: number,
}

export type NpcExpeditionRecord = {
	ExpeditionId: string,
	SurvivorId: string,
	DisplayName: string,
	Profession: string,
	TimeRemaining: number,
	TotalDuration: number,
	StartedDay: number,
}

export type LootPoolEntry = {
	ItemId: string,
	Quantity: number,
}

export type ExpeditionState = {
	ActiveHumanExpeditions: { [string]: HumanExpeditionRecord },
	ActiveNpcExpeditions: { [string]: NpcExpeditionRecord },
	RemainingNpcLootPool: { LootPoolEntry },
	CollectedSitePickups: { [string]: boolean },
	NextNpcExpeditionCounter: number,
}

local function cloneLootPool(config: any): { LootPoolEntry }
	local out: { LootPoolEntry } = {}
	local src = config.Expedition and config.Expedition.NpcLootPool or {}
	for _, entry in ipairs(src) do
		table.insert(out, {
			ItemId = entry.ItemId,
			Quantity = entry.Quantity,
		})
	end
	return out
end

function ExpeditionLogic.New(config: any): ExpeditionState
	return {
		ActiveHumanExpeditions = {},
		ActiveNpcExpeditions = {},
		RemainingNpcLootPool = cloneLootPool(config),
		CollectedSitePickups = {},
		NextNpcExpeditionCounter = 0,
	}
end

function ExpeditionLogic.Reset(state: ExpeditionState, config: any)
	state.ActiveHumanExpeditions = {}
	state.ActiveNpcExpeditions = {}
	state.RemainingNpcLootPool = cloneLootPool(config)
	state.CollectedSitePickups = {}
	state.NextNpcExpeditionCounter = 0
end

function ExpeditionLogic.GetRemainingNpcLootCount(state: ExpeditionState): number
	local total = 0
	for _, entry in ipairs(state.RemainingNpcLootPool) do
		total += entry.Quantity
	end
	return total
end

-- Count living survivors currently at Home (excluding an optional survivorId who wants to depart)
function ExpeditionLogic.GetHomeAttendantCount(regState: any, excludeSurvivorId: string?): number
	local count = 0
	for _, rec in pairs(regState.Survivors) do
		if
			rec.SurvivorId ~= excludeSurvivorId
			and rec.Survival.IsAlive
			and rec.IsPresent
			and rec.Team == "Home"
		then
			count += 1
		end
	end
	return count
end

function ExpeditionLogic.CanLeaveShelter(regState: any, survivorId: string): (boolean, string)
	local rec = regState.Survivors[survivorId]
	if not rec then
		return false, "Survivor not found"
	end
	if not rec.Survival.IsAlive or not rec.IsPresent then
		return false, "Survivor is unavailable"
	end
	if rec.Team ~= "Home" then
		return false, rec.DisplayName .. " is already on an expedition"
	end
	if rec.ActiveProjectId ~= nil then
		return false, rec.DisplayName .. " is currently assigned to an active construction project"
	end
	if ExpeditionLogic.GetHomeAttendantCount(regState, survivorId) < 1 then
		return false, "Cannot leave the shelter unattended (at least 1 living survivor must remain at Home)"
	end
	return true, "OK"
end

-- Human departs physically to the Abandoned Suburban Property (preserves Energy!)
function ExpeditionLogic.DepartHuman(
	state: ExpeditionState,
	regState: any,
	survivorId: string,
	currentDay: number,
	config: any
): (boolean, string)
	local rec = regState.Survivors[survivorId]
	if not rec or rec.SurvivorType ~= "Human" then
		return false, "Only living human survivors can travel on physical expeditions"
	end
	local canLeave, reason = ExpeditionLogic.CanLeaveShelter(regState, survivorId)
	if not canLeave then
		return false, reason
	end

	rec.Team = "Expedition"
	rec.Location = config.Expedition.SiteId
	rec.Assignment = "ExpeditionWork"
	rec.AssignedRoomId = nil
	rec.BehaviorState = "Working"

	state.ActiveHumanExpeditions[survivorId] = {
		SurvivorId = survivorId,
		SiteId = config.Expedition.SiteId,
		DepartedDay = currentDay,
	}
	return true, string.format("%s departed for %s.", rec.DisplayName, config.Expedition.SiteName)
end

-- Human returns physically to the Shelter (preserves Energy!)
function ExpeditionLogic.ReturnHuman(
	state: ExpeditionState,
	regState: any,
	survivorId: string
): (boolean, string)
	local rec = regState.Survivors[survivorId]
	if not rec or rec.SurvivorType ~= "Human" then
		return false, "Human survivor not found"
	end
	if rec.Team ~= "Expedition" and not state.ActiveHumanExpeditions[survivorId] then
		return false, rec.DisplayName .. " is already at the shelter"
	end

	state.ActiveHumanExpeditions[survivorId] = nil
	rec.Team = "Home"
	rec.Location = "living_room"
	rec.Assignment = "Idle"
	rec.AssignedRoomId = nil
	if rec.Survival.IsAlive then
		rec.BehaviorState = if rec.RemainingEnergy > 0 then "Idle" else "Resting"
	end
	return true, rec.DisplayName .. " returned safely to the shelter."
end

-- Finite physical site pickup guard (prevents duplication on leave/re-enter)
function ExpeditionLogic.TryCollectSitePickup(
	state: ExpeditionState,
	invLogic: any,
	invState: any,
	playerKey: string,
	pickupId: string,
	itemId: string,
	quantity: number,
	catalog: any
): (boolean, string)
	if state.CollectedSitePickups[pickupId] then
		return false, "Item already collected"
	end
	local ok, msg = invLogic.TryPickupWorldItem(invState, playerKey, "exp_" .. pickupId, itemId, quantity, catalog)
	if ok then
		state.CollectedSitePickups[pickupId] = true
	end
	return ok, msg
end

-- Check overdue humans at Night end (humans must return within 1 in-game day)
function ExpeditionLogic.ResolveOverdueHumansAtDawn(
	state: ExpeditionState,
	regState: any,
	newDayNumber: number,
	config: any
): { string }
	local warnings: { string } = {}
	local maxDays = (config.Expedition and config.Expedition.MaxDaysAwayForHuman) or 1
	local toReturn: { string } = {}

	for sid, expRec in pairs(state.ActiveHumanExpeditions) do
		if (newDayNumber - expRec.DepartedDay) >= maxDays then
			table.insert(toReturn, sid)
		end
	end

	for _, sid in ipairs(toReturn) do
		local rec = regState.Survivors[sid]
		ExpeditionLogic.ReturnHuman(state, regState, sid)
		if rec and rec.Survival.IsAlive then
			rec.Survival.Health = math.max(10, rec.Survival.Health - 25)
			table.insert(
				warnings,
				string.format("%s failed to return before night ended and returned exhausted (-25 HP)!", rec.DisplayName)
			)
		end
	end
	return warnings
end

-- Start a timed NPC scavenging expedition (finite server pool, costs Energy, prevents shelter labor)
function ExpeditionLogic.StartNpcExpedition(
	state: ExpeditionState,
	regLogic: any,
	regState: any,
	survivorId: string,
	currentDay: number,
	devFastMode: boolean,
	config: any
): (boolean, string, NpcExpeditionRecord?)
	local rec = regState.Survivors[survivorId]
	if not rec or rec.SurvivorType ~= "NPC" then
		return false, "Select a living NPC survivor for an NPC expedition", nil
	end
	if state.ActiveNpcExpeditions[survivorId] then
		return false, rec.DisplayName .. " is already on an expedition", nil
	end
	local canLeave, reason = ExpeditionLogic.CanLeaveShelter(regState, survivorId)
	if not canLeave then
		return false, reason, nil
	end
	if ExpeditionLogic.GetRemainingNpcLootCount(state) <= 0 then
		return false, "Surrounding area is picked clean (no NPC expedition loot remaining)", nil
	end

	local expCfg = config.Expedition
	local energyCost = expCfg.NpcEnergyCost or 2
	local spendOk, spendMsg = regLogic.SpendEnergy(regState, { survivorId }, energyCost, "ExpeditionWork", nil, "Home")
	if not spendOk then
		return false, spendMsg, nil
	end

	rec.Team = "Expedition"
	rec.Location = expCfg.SiteId
	rec.Assignment = "ExpeditionWork"
	rec.AssignedRoomId = nil
	rec.BehaviorState = "Working"

	local duration = if devFastMode then (expCfg.DevNpcDurationSeconds or 4) else (expCfg.NpcDurationSeconds or 20)
	state.NextNpcExpeditionCounter += 1
	local npcExp: NpcExpeditionRecord = {
		ExpeditionId = string.format("npcexp_%03d", state.NextNpcExpeditionCounter),
		SurvivorId = survivorId,
		DisplayName = rec.DisplayName,
		Profession = rec.Profession,
		TimeRemaining = duration,
		TotalDuration = duration,
		StartedDay = currentDay,
	}
	state.ActiveNpcExpeditions[survivorId] = npcExp
	return true, string.format("%s departed on a scavenging run (%ds, -%dE).", rec.DisplayName, duration, energyCost), npcExp
end

-- Choose best accessible container for a scavenged item
local function storeScavengedItem(
	invLogic: any,
	invState: any,
	itemId: string,
	catalog: any,
	accessFilter: (string) -> boolean
): boolean
	local def = catalog.Get(itemId)
	if not def then
		return false
	end
	local preferred: { string }
	if def.Category == "Food" then
		preferred = { "food_cabinet", "pantry_shelves", "refrigerator", "general_crate" }
	elseif def.Category == "Water" then
		preferred = { "water_container", "basement_water_tank", "refrigerator", "general_crate" }
	elseif def.Category == "Tools" or def.Category == "Materials" then
		preferred = { "tool_storage", "garage_rack", "basement_materials_rack", "general_crate" }
	else
		preferred = { "general_crate" }
	end
	for _, cid in ipairs(preferred) do
		if invState.Containers[cid] and accessFilter(cid) then
			local ok = invLogic.AddItemToContainer(invState, cid, itemId, 1, catalog)
			if ok then
				return true
			end
		end
	end
	return false
end

export type CompletedNpcRun = {
	SurvivorId: string,
	DisplayName: string,
	CollectedItems: { string },
	ReturnedToPoolCount: number,
}

-- Tick active NPC expeditions; complete & store bounded loot cleanly
function ExpeditionLogic.StepNpcExpeditions(
	state: ExpeditionState,
	dt: number,
	regState: any,
	invLogic: any,
	invState: any,
	shelterLogic: any,
	shelterState: any,
	catalog: any,
	config: any,
	matchState: any?
): { CompletedNpcRun }
	local completed: { CompletedNpcRun } = {}
	local finishedIds: { string } = {}

	for sid, expRec in pairs(state.ActiveNpcExpeditions) do
		expRec.TimeRemaining = math.max(0, expRec.TimeRemaining - dt)
		if expRec.TimeRemaining <= 0 then
			table.insert(finishedIds, sid)
		end
	end

	local expCfg = config.Expedition
	local accessFilter = shelterLogic.MakeContainerAccessFilter(shelterState, matchState)

	for _, sid in ipairs(finishedIds) do
		local expRec = state.ActiveNpcExpeditions[sid]
		state.ActiveNpcExpeditions[sid] = nil

		local rec = regState.Survivors[sid]
		local isAlive = rec and rec.Survival.IsAlive
		if rec then
			rec.Team = "Home"
			rec.Location = "living_room"
			rec.Assignment = "Idle"
			if isAlive then
				rec.BehaviorState = if rec.RemainingEnergy > 0 then "Idle" else "Resting"
			end
		end

		local collected: { string } = {}
		local returnedCount = 0

		if isAlive then
			local drawCount = expCfg.NpcBaseLootCount or 2
			if expRec.Profession == "Scavenger" then
				drawCount += (expCfg.ScavengerBonusLootCount or 1)
			end

			for _ = 1, drawCount do
				-- Pick first non-empty entry deterministically (rotating variety across pool)
				local chosenEntry: LootPoolEntry? = nil
				for _, entry in ipairs(state.RemainingNpcLootPool) do
					if entry.Quantity > 0 then
						chosenEntry = entry
						break
					end
				end
				if not chosenEntry then
					break
				end

				chosenEntry.Quantity -= 1
				local stored = storeScavengedItem(invLogic, invState, chosenEntry.ItemId, catalog, accessFilter)
				if stored then
					local def = catalog.Get(chosenEntry.ItemId)
					table.insert(collected, if def then def.DisplayName else chosenEntry.ItemId)
				else
					-- Strict conservation: if shelter storage is full, return item to pool!
					chosenEntry.Quantity += 1
					returnedCount += 1
				end
			end
		end

		table.insert(completed, {
			SurvivorId = sid,
			DisplayName = expRec.DisplayName,
			CollectedItems = collected,
			ReturnedToPoolCount = returnedCount,
		})
	end

	return completed
end

return ExpeditionLogic
