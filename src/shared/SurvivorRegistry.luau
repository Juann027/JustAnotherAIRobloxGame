--!strict
--[[
	SurvivorRegistry.luau
	Unified server-authoritative registry for Human and NPC survivors (Version 0.4.0).
	Single source of truth for:
	- Survivor identity, type (Human/NPC), profession, location, assignment, and behavior state
	- Survival state (reusing SurvivalLogic directly — zero conflicting copies)
	- Individual daily Energy budget & derived Home / Expedition team Energy totals
	- Match composition lock (Solo = 1 Human + 1 Companion NPC; Multiplayer = 2-4 Humans, 0 starting NPCs)
	- Daytime NPC recruitment integrated with ShelterLogic occupancy & overcrowding detection
]]

local SurvivalLogic = if script
	then require(script.Parent:WaitForChild("SurvivalLogic"))
	else require("./SurvivalLogic")

local SurvivorRegistry = {}

export type SurvivorType = "Human" | "NPC"
export type TeamKind = "Home" | "Expedition"
export type AssignmentKind = "Idle" | "ShelterMaintenance" | "UpgradeWork" | "RoomUnlockWork" | "ConstructionWork" | "ProductionWork" | "ExpeditionWork"
export type BehaviorState = "Idle" | "Assigned" | "Working" | "Resting" | "Unavailable" | "Dead"

export type SurvivorRecord = {
	SurvivorId: string,
	SurvivorType: SurvivorType,
	UserId: number?,
	DisplayName: string,
	Profession: string,
	Survival: SurvivalLogic.SurvivorState,
	MaxEnergy: number,
	RemainingEnergy: number,
	Team: TeamKind,
	Assignment: AssignmentKind,
	AssignedRoomId: string?,
	ActiveProjectId: string?,
	Location: string,
	BehaviorState: BehaviorState,
	IsPresent: boolean, -- False for disconnected humans (preserved so rejoin never resets Energy/Survival)
	JoinedDay: number,
}

export type PendingCandidate = {
	CandidateId: string,
	DisplayName: string,
	Profession: string,
	SpawnedDay: number,
}

export type TeamEnergySummary = {
	Team: TeamKind,
	TotalMaxEnergy: number,
	TotalRemainingEnergy: number,
	LivingCount: number,
	AvailableCount: number,
}

export type SurvivorRegistryState = {
	MatchMode: "Undecided" | "Solo" | "Multiplayer",
	CompositionLocked: boolean,
	Survivors: { [string]: SurvivorRecord },
	SurvivorOrder: { string },
	PendingCandidate: PendingCandidate?,
	CandidateCursor: number,
	NextNpcCounter: number,
	LastEnergyRenewedDay: number,
}

local VALID_ASSIGNMENTS: { [string]: boolean } = {
	Idle = true,
	ShelterMaintenance = true,
	UpgradeWork = true,
	RoomUnlockWork = true,
	ConstructionWork = true,
	ProductionWork = true,
}

function SurvivorRegistry.MakeHumanId(userId: number): string
	return "human_" .. tostring(userId)
end

function SurvivorRegistry.ComputeMaxDailyEnergy(survival: SurvivalLogic.SurvivorState, config: any): number
	if not survival.IsAlive then
		return 0
	end
	local eCfg = config.Energy
	local energy = eCfg.BaseDailyEnergy or 4
	if survival.ConsecutiveMissedFoodDays > 0 then
		energy -= (eCfg.MissedFoodEnergyPenalty or 1)
	end
	if survival.ConsecutiveMissedWaterDays > 0 then
		energy -= (eCfg.MissedWaterEnergyPenalty or 1)
	end
	local hpRatio = if survival.MaxHealth > 0 then (survival.Health / survival.MaxHealth) else 0
	if hpRatio < (eCfg.InjuredHealthRatioThreshold or 0.70) then
		energy -= (eCfg.InjuredEnergyPenalty or 1)
	end
	return math.max(eCfg.MinAliveDailyEnergy or 1, energy)
end

function SurvivorRegistry.New(): SurvivorRegistryState
	return {
		MatchMode = "Undecided",
		CompositionLocked = false,
		Survivors = {},
		SurvivorOrder = {},
		PendingCandidate = nil,
		CandidateCursor = 0,
		NextNpcCounter = 0,
		LastEnergyRenewedDay = 0,
	}
end

local function addRecord(state: SurvivorRegistryState, rec: SurvivorRecord)
	if not state.Survivors[rec.SurvivorId] then
		table.insert(state.SurvivorOrder, rec.SurvivorId)
	end
	state.Survivors[rec.SurvivorId] = rec
end

-- 0.7.3.1 match admission (owner decision, lobby model): the people who are in the match when it
-- starts are its participants; nobody else may enter an ongoing match. Until the lobby and
-- matchmaking system exists, the Day 0 phase is the admission window (the composition locks at
-- the Day 0 -> Day 1 boundary). After the lock, only humans with an existing survivor record may
-- (re)connect. This is the single server-side admission check: the future lobby should feed its
-- participant list into the registry before the lock and keep calling this function.
function SurvivorRegistry.CheckMatchAdmission(state: SurvivorRegistryState, userId: number): (boolean, string?)
	if not state.CompositionLocked then
		return true, nil
	end
	if state.Survivors[SurvivorRegistry.MakeHumanId(userId)] ~= nil then
		return true, nil
	end
	return false, "This match has already started and only its original survivors can rejoin. Please join another server."
end

-- Human join/rejoin: preserves existing survival & Energy state if player reconnects mid-match.
-- Returns nil for a new arrival after the composition lock (see CheckMatchAdmission).
function SurvivorRegistry.EnsureHumanSurvivor(
	state: SurvivorRegistryState,
	userId: number,
	displayName: string,
	config: any,
	currentDay: number?
): SurvivorRecord?
	local id = SurvivorRegistry.MakeHumanId(userId)
	local existing = state.Survivors[id]
	if existing then
		existing.IsPresent = true
		existing.DisplayName = displayName
		if existing.Survival.IsAlive and existing.BehaviorState == "Unavailable" then
			existing.BehaviorState = if existing.Assignment == "Idle" then "Idle" else "Assigned"
		end
		return existing
	end
	if state.CompositionLocked then
		return nil
	end

	local surv = SurvivalLogic.NewSurvivor(config.Survival)
	local maxE = SurvivorRegistry.ComputeMaxDailyEnergy(surv, config)
	local rec: SurvivorRecord = {
		SurvivorId = id,
		SurvivorType = "Human",
		UserId = userId,
		DisplayName = displayName,
		Profession = "Civilian",
		Survival = surv,
		MaxEnergy = maxE,
		RemainingEnergy = maxE,
		Team = "Home",
		Assignment = "Idle",
		AssignedRoomId = nil,
		Location = "Supermarket",
		BehaviorState = "Idle",
		IsPresent = true,
		JoinedDay = currentDay or 0,
	}
	addRecord(state, rec)
	return rec
end

function SurvivorRegistry.MarkHumanDisconnected(state: SurvivorRegistryState, userId: number)
	local rec = state.Survivors[SurvivorRegistry.MakeHumanId(userId)]
	if not rec then
		return
	end
	rec.IsPresent = false
	if rec.Survival.IsAlive then
		rec.BehaviorState = "Unavailable"
	end
end

function SurvivorRegistry.GetByUserId(state: SurvivorRegistryState, userId: number): SurvivorRecord?
	return state.Survivors[SurvivorRegistry.MakeHumanId(userId)]
end

function SurvivorRegistry.Get(state: SurvivorRegistryState, survivorId: string): SurvivorRecord?
	return state.Survivors[survivorId]
end

-- S4 (0.7.3.1): every human who took part in Day 0, connected or not. Used to lock the match
-- composition so a brief disconnect at the Day 0 -> Day 1 boundary cannot grant a Solo companion
-- to a group that is actually multiplayer (and then keep it after the player rejoins).
function SurvivorRegistry.GetHumanParticipantCount(state: SurvivorRegistryState): number
	local count = 0
	for _, rec in pairs(state.Survivors) do
		if rec.SurvivorType == "Human" then
			count += 1
		end
	end
	return count
end

function SurvivorRegistry.GetPresentHumanCount(state: SurvivorRegistryState): number
	local count = 0
	for _, rec in pairs(state.Survivors) do
		if rec.SurvivorType == "Human" and rec.IsPresent then
			count += 1
		end
	end
	return count
end

function SurvivorRegistry.GetLivingNpcCount(state: SurvivorRegistryState): number
	local count = 0
	for _, rec in pairs(state.Survivors) do
		if rec.SurvivorType == "NPC" and rec.Survival.IsAlive then
			count += 1
		end
	end
	return count
end

function SurvivorRegistry.GetLivingHumanCount(state: SurvivorRegistryState): number
	local count = 0
	for _, rec in pairs(state.Survivors) do
		if rec.SurvivorType == "Human" and rec.IsPresent and rec.Survival.IsAlive then
			count += 1
		end
	end
	return count
end

-- Lock starting party composition once at match-start boundary (Section 5)
function SurvivorRegistry.LockMatchComposition(
	state: SurvivorRegistryState,
	humanCount: number,
	config: any
): ("Solo" | "Multiplayer", SurvivorRecord?)
	if state.CompositionLocked then
		return state.MatchMode :: ("Solo" | "Multiplayer"), nil
	end

	state.CompositionLocked = true
	if humanCount <= 1 then
		state.MatchMode = "Solo"
		local compSpec = config.Recruitment.SoloCompanion
		local surv = SurvivalLogic.NewSurvivor(config.Survival)
		local maxE = SurvivorRegistry.ComputeMaxDailyEnergy(surv, config)
		local npc: SurvivorRecord = {
			SurvivorId = compSpec.Id,
			SurvivorType = "NPC",
			UserId = nil,
			DisplayName = compSpec.DisplayName,
			Profession = compSpec.Profession or "Civilian",
			Survival = surv,
			MaxEnergy = maxE,
			RemainingEnergy = maxE,
			Team = "Home",
			Assignment = "Idle",
			AssignedRoomId = nil,
			Location = "living_room",
			BehaviorState = "Idle",
			IsPresent = true,
			JoinedDay = 1,
		}
		addRecord(state, npc)
		return "Solo", npc
	else
		state.MatchMode = "Multiplayer"
		return "Multiplayer", nil
	end
end

-- Derived Team Energy (single source of truth from individual RemainingEnergy)
function SurvivorRegistry.GetTeamEnergySummary(state: SurvivorRegistryState, team: TeamKind): TeamEnergySummary
	local totalMax = 0
	local totalRem = 0
	local living = 0
	local available = 0

	for _, id in ipairs(state.SurvivorOrder) do
		local rec = state.Survivors[id]
		if rec and rec.Team == team and rec.Survival.IsAlive and rec.IsPresent then
			living += 1
			totalMax += rec.MaxEnergy
			totalRem += rec.RemainingEnergy
			if rec.BehaviorState ~= "Unavailable" and rec.RemainingEnergy > 0 then
				available += 1
			end
		end
	end

	return {
		Team = team,
		TotalMaxEnergy = totalMax,
		TotalRemainingEnergy = totalRem,
		LivingCount = living,
		AvailableCount = available,
	}
end

-- Renew daily Energy strictly once per new day at Dawn (NEVER during Night!)
function SurvivorRegistry.RenewDailyEnergyAtDawn(state: SurvivorRegistryState, dayNumber: number, config: any): boolean
	if dayNumber <= state.LastEnergyRenewedDay then
		return false
	end
	state.LastEnergyRenewedDay = dayNumber
	for _, rec in pairs(state.Survivors) do
		if rec.Survival.IsAlive then
			local maxE = SurvivorRegistry.ComputeMaxDailyEnergy(rec.Survival, config)
			rec.MaxEnergy = maxE
			rec.RemainingEnergy = maxE
			if rec.ActiveProjectId then
				if rec.IsPresent then
					rec.BehaviorState = "Assigned"
				end
			else
				-- 0.7.3.1: yesterday's daily assignment ends for offline survivors too, so a reconnect
				-- restores the same state a connected survivor would have (BehaviorState stays
				-- Unavailable until they return).
				rec.Assignment = "Idle"
				rec.AssignedRoomId = nil
				if rec.IsPresent then
					rec.BehaviorState = "Idle"
				end
			end
		else
			rec.MaxEnergy = 0
			rec.RemainingEnergy = 0
			rec.Assignment = "Idle"
			rec.AssignedRoomId = nil
			rec.ActiveProjectId = nil
			rec.BehaviorState = "Dead"
		end
	end
	return true
end

-- Legacy alias kept for compatibility (delegates to dawn renewal)
function SurvivorRegistry.ResetDailyEnergy(state: SurvivorRegistryState, config: any)
	SurvivorRegistry.RenewDailyEnergyAtDawn(state, state.LastEnergyRenewedDay + 1, config)
end

-- Sync Energy cap immediately if a survivor heals/eats/drinks (never increases RemainingEnergy above new cap or grants free Energy)
function SurvivorRegistry.RefreshSurvivorEnergyCap(rec: SurvivorRecord, config: any)
	if not rec.Survival.IsAlive then
		rec.MaxEnergy = 0
		rec.RemainingEnergy = 0
		rec.Assignment = "Idle"
		rec.AssignedRoomId = nil
		rec.BehaviorState = "Dead"
		return
	end
	local newMax = SurvivorRegistry.ComputeMaxDailyEnergy(rec.Survival, config)
	rec.MaxEnergy = newMax
	rec.RemainingEnergy = math.min(rec.RemainingEnergy, newMax)
end

-- Validate & spend Energy across selected contributors (no double-spend, no negative Energy)
function SurvivorRegistry.CanSpendEnergy(
	state: SurvivorRegistryState,
	contributorIds: { string },
	requiredEnergy: number,
	requiredTeam: TeamKind?
): (boolean, string, number)
	if requiredEnergy <= 0 then
		return true, "No Energy required", 0
	end
	if typeof(contributorIds) ~= "table" or #contributorIds == 0 then
		return false, "Select at least one living survivor to contribute labor", 0
	end

	local teamFilter: TeamKind = requiredTeam or "Home"
	local seen: { [string]: boolean } = {}
	local totalAvail = 0

	for _, sid in ipairs(contributorIds) do
		if seen[sid] then
			continue
		end
		seen[sid] = true
		local rec = state.Survivors[sid]
		if not rec then
			return false, "Selected survivor not found: " .. tostring(sid), 0
		end
		if not rec.Survival.IsAlive or not rec.IsPresent or rec.BehaviorState == "Unavailable" then
			return false, rec.DisplayName .. " is unavailable for labor", 0
		end
		if rec.Team ~= teamFilter then
			return false, rec.DisplayName .. " is not on the " .. teamFilter .. " team", 0
		end
		totalAvail += rec.RemainingEnergy
	end

	if totalAvail < requiredEnergy then
		return false, string.format("Not enough Energy (need %dE, selected have %dE)", requiredEnergy, totalAvail), totalAvail
	end

	return true, "OK", totalAvail
end

function SurvivorRegistry.SpendEnergy(
	state: SurvivorRegistryState,
	contributorIds: { string },
	requiredEnergy: number,
	assignment: AssignmentKind,
	targetRoomId: string?,
	requiredTeam: TeamKind?
): (boolean, string)
	local ok, reason = SurvivorRegistry.CanSpendEnergy(state, contributorIds, requiredEnergy, requiredTeam)
	if not ok then
		return false, reason
	end

	local remainingToSpend = requiredEnergy
	local seen: { [string]: boolean } = {}
	for _, sid in ipairs(contributorIds) do
		if remainingToSpend <= 0 then
			break
		end
		if seen[sid] then
			continue
		end
		seen[sid] = true
		local rec = state.Survivors[sid]
		if rec and rec.RemainingEnergy > 0 then
			local spend = math.min(rec.RemainingEnergy, remainingToSpend)
			rec.RemainingEnergy -= spend
			remainingToSpend -= spend
			rec.Assignment = assignment
			rec.AssignedRoomId = targetRoomId
			if targetRoomId then
				rec.Location = targetRoomId
			end
			rec.BehaviorState = if rec.RemainingEnergy > 0 then "Working" else "Resting"
		end
	end

	return true, string.format("Spent %d Energy", requiredEnergy)
end

-- Check if any selected contributor with >0 RemainingEnergy has a given profession (prevents 0E bystander exploits)
function SurvivorRegistry.ContributorsHaveProfession(
	state: SurvivorRegistryState,
	contributorIds: { string },
	professionId: string
): boolean
	for _, sid in ipairs(contributorIds) do
		local rec = state.Survivors[sid]
		if
			rec
			and rec.Survival.IsAlive
			and rec.IsPresent
			and rec.BehaviorState ~= "Unavailable"
			and rec.RemainingEnergy > 0
			and rec.Profession == professionId
		then
			return true
		end
	end
	return false
end

function SurvivorRegistry.ClearProjectAssignment(state: SurvivorRegistryState, projectId: string)
	for _, rec in pairs(state.Survivors) do
		if rec.ActiveProjectId == projectId then
			rec.ActiveProjectId = nil
			if rec.Survival.IsAlive and rec.IsPresent then
				rec.Assignment = "Idle"
				rec.AssignedRoomId = nil
				rec.BehaviorState = if rec.RemainingEnergy > 0 then "Idle" else "Resting"
			end
		end
	end
end

-- C7 (0.7.3.1) provisional permission rule for directing a survivor's labor / assignment:
-- a player directs their own human survivor; only the host directs NPCs; nobody directs another
-- human; survivors away on an expedition cannot take shelter assignments.
function SurvivorRegistry.CanDirectSurvivor(
	state: SurvivorRegistryState,
	actorUserId: number,
	targetSurvivorId: string,
	actorIsHost: boolean
): (boolean, string)
	local rec = state.Survivors[targetSurvivorId]
	if not rec then
		return false, "Survivor not found"
	end
	if rec.Team ~= "Home" then
		return false, rec.DisplayName .. " is away on an expedition"
	end
	if rec.SurvivorType == "Human" then
		if rec.UserId ~= actorUserId then
			return false, "You cannot direct another player's survivor"
		end
		return true, "OK"
	end
	if not actorIsHost then
		return false, "Only the shelter host can direct NPC survivors"
	end
	return true, "OK"
end

-- 0.7.3.1: validates a labor contributor selection. Every named survivor must be one the actor
-- may direct (CanDirectSurvivor), alive, at home and connected. Any invalid entry rejects the
-- whole selection with a reason; no other survivor's Energy is ever substituted. An empty or
-- missing selection means "my own labor".
function SurvivorRegistry.ValidateLaborContributors(
	state: SurvivorRegistryState,
	actorUserId: number,
	actorIsHost: boolean,
	raw: any
): ({ string }?, string?)
	local selfId = SurvivorRegistry.MakeHumanId(actorUserId)
	if raw == nil or (typeof(raw) == "table" and #raw == 0) then
		return { selfId }, nil
	end
	if typeof(raw) ~= "table" then
		return nil, "Invalid crew selection"
	end
	local out: { string } = {}
	for _, v in ipairs(raw) do
		if typeof(v) ~= "string" then
			return nil, "Invalid crew selection"
		end
		if not table.find(out, v) then
			local rec = state.Survivors[v]
			if not rec then
				return nil, "A selected survivor no longer exists"
			end
			if not rec.Survival.IsAlive then
				return nil, rec.DisplayName .. " has died and cannot work"
			end
			if not rec.IsPresent then
				return nil, rec.DisplayName .. " is offline and cannot contribute labor"
			end
			local ok, reason = SurvivorRegistry.CanDirectSurvivor(state, actorUserId, v, actorIsHost)
			if not ok then
				return nil, reason
			end
			table.insert(out, v)
		end
	end
	return out, nil
end

-- Labor assignment (1 active assignment per living survivor)
function SurvivorRegistry.SetAssignment(
	state: SurvivorRegistryState,
	survivorId: string,
	assignment: string,
	roomId: string?,
	shelterState: any?,
	shelterLogic: any?,
	matchState: any?
): (boolean, string)
	local rec = state.Survivors[survivorId]
	if not rec then
		return false, "Survivor not found"
	end
	if not rec.Survival.IsAlive or not rec.IsPresent then
		return false, rec.DisplayName .. " cannot be assigned"
	end
	if not VALID_ASSIGNMENTS[assignment] then
		return false, "Invalid assignment"
	end
	if roomId and shelterState and shelterLogic then
		-- Allow RoomUnlockWork targeting a locked room if Living Room host controls are available
		if assignment ~= "RoomUnlockWork" then
			local roomAvail, roomReason = shelterLogic.IsRoomFunctionallyAvailable(shelterState, roomId, matchState)
			if not roomAvail then
				return false, "Cannot assign to unavailable room: " .. roomReason
			end
		end
	end

	rec.Assignment = assignment :: AssignmentKind
	rec.AssignedRoomId = roomId
	if roomId and assignment ~= "RoomUnlockWork" then
		rec.Location = roomId
	end
	if assignment == "Idle" then
		rec.BehaviorState = if rec.RemainingEnergy > 0 then "Idle" else "Resting"
	else
		rec.BehaviorState = "Assigned"
	end
	return true, string.format("%s assigned to %s", rec.DisplayName, assignment)
end

-- Daytime Recruitment & Occupancy Integration (Section 6)
function SurvivorRegistry.GetRecruitmentStatus(
	state: SurvivorRegistryState,
	shelterState: any,
	shelterLogic: any,
	config: any,
	matchState: any?
)
	-- Use MatchMode to determine solo companion allowance (disconnects in Multiplayer never grant solo companion!)
	local effectiveHumanCountForOccupancy = if state.MatchMode == "Multiplayer"
		then math.max(2, SurvivorRegistry.GetPresentHumanCount(state))
		else 1
	local livingNpcs = SurvivorRegistry.GetLivingNpcCount(state)
	local occ = shelterLogic.GetOccupancySummary(shelterState, effectiveHumanCountForOccupancy, livingNpcs, config, matchState)
	-- Report actual present humans in Occupancy.HumanPlayers
	occ.HumanPlayers = SurvivorRegistry.GetPresentHumanCount(state)
	local remainingCap = math.max(0, occ.TotalNpcCapacity - livingNpcs)
	local overcrowdedBy = math.max(0, livingNpcs - occ.TotalNpcCapacity)

	return {
		MatchMode = state.MatchMode,
		Occupancy = occ,
		LivingNpcs = livingNpcs,
		RemainingNpcCapacity = remainingCap,
		IsOvercrowded = overcrowdedBy > 0,
		OvercrowdedBy = overcrowdedBy,
		PendingCandidate = state.PendingCandidate,
	}
end

function SurvivorRegistry.SpawnCandidate(
	state: SurvivorRegistryState,
	dayNumber: number,
	config: any
): (boolean, string, PendingCandidate?)
	if state.PendingCandidate then
		return false, "A candidate is already waiting at the shelter", state.PendingCandidate
	end
	local pool = config.Recruitment.CandidatePool
	if not pool or #pool == 0 then
		return false, "No recruitment candidates configured", nil
	end
	state.CandidateCursor = (state.CandidateCursor % #pool) + 1
	local spec = pool[state.CandidateCursor]
	state.NextNpcCounter += 1
	local cand: PendingCandidate = {
		CandidateId = string.format("cand_%03d", state.NextNpcCounter),
		DisplayName = spec.DisplayName,
		Profession = spec.Profession,
		SpawnedDay = dayNumber,
	}
	state.PendingCandidate = cand
	return true, string.format("%s (%s) is requesting shelter!", cand.DisplayName, cand.Profession), cand
end

function SurvivorRegistry.AcceptCandidate(
	state: SurvivorRegistryState,
	actorPlayerKey: string,
	shelterState: any,
	shelterLogic: any,
	config: any,
	matchState: any?
): (boolean, string, SurvivorRecord?)
	if not shelterLogic.IsHost(shelterState, actorPlayerKey) then
		return false, "Only the shelter host can accept new survivors", nil
	end
	local cand = state.PendingCandidate
	if not cand then
		return false, "No survivor candidate is waiting", nil
	end
	if not shelterLogic.IsShelterFunctionAvailable(shelterState, "host_controls", matchState) then
		return false, "Shelter management (Living Room) is currently unavailable", nil
	end

	local status = SurvivorRegistry.GetRecruitmentStatus(state, shelterState, shelterLogic, config, matchState)
	if status.IsOvercrowded then
		return false, "Shelter is overcrowded! Cannot recruit additional survivors.", nil
	end
	if status.RemainingNpcCapacity <= 0 then
		return false, "No available NPC shelter capacity. Unlock more rooms first.", nil
	end

	local surv = SurvivalLogic.NewSurvivor(config.Survival)
	local maxE = SurvivorRegistry.ComputeMaxDailyEnergy(surv, config)
	-- Newly recruited NPC joins mid-day with configured first-day Energy and must be fed/watered by dusk
	local firstDayE = math.min(maxE, config.Energy.NewRecruitFirstDayEnergy or 2)
	local npcId = "npc_" .. cand.CandidateId
	local rec: SurvivorRecord = {
		SurvivorId = npcId,
		SurvivorType = "NPC",
		UserId = nil,
		DisplayName = cand.DisplayName,
		Profession = cand.Profession,
		Survival = surv,
		MaxEnergy = maxE,
		RemainingEnergy = firstDayE,
		Team = "Home",
		Assignment = "Idle",
		AssignedRoomId = nil,
		Location = "living_room",
		BehaviorState = "Idle",
		IsPresent = true,
		JoinedDay = cand.SpawnedDay,
	}
	addRecord(state, rec)
	state.PendingCandidate = nil
	return true, string.format("Recruited %s (%s) with %dE remaining today!", rec.DisplayName, rec.Profession, firstDayE), rec
end

function SurvivorRegistry.RefuseCandidate(
	state: SurvivorRegistryState,
	actorPlayerKey: string,
	shelterState: any,
	shelterLogic: any
): (boolean, string)
	if not shelterLogic.IsHost(shelterState, actorPlayerKey) then
		return false, "Only the shelter host can refuse candidates"
	end
	local cand = state.PendingCandidate
	if not cand then
		return false, "No survivor candidate is waiting"
	end
	state.PendingCandidate = nil
	return true, string.format("Refused shelter to %s (%s).", cand.DisplayName, cand.Profession)
end

-- Resolve daily survival boundary once for every living survivor (Human and NPC)
export type DailyBoundaryResult = {
	Summaries: { [string]: SurvivalLogic.DayResolutionSummary },
	AnyHumanAlive: boolean,
	AnySurvivorAlive: boolean,
	TotalHumans: number,
}

export type AutoRationSummary = {
	FedCount: number,
	WateredCount: number,
	UnfedNames: { string },
	UnwateredNames: { string },
	SkippedAwayOrOfflineNames: { string },
}

-- Optional automatic rationing before Dusk resolution:
-- Only rations living Home-team survivors (connected or temporarily disconnected).
-- Never generates items; skips already-fed & reserved/inaccessible stock.
function SurvivorRegistry.RunAutoRation(
	state: SurvivorRegistryState,
	invLogic: any,
	invState: any,
	shelterLogic: any,
	shelterState: any,
	catalog: any,
	config: any,
	matchState: any?
): AutoRationSummary
	local summary: AutoRationSummary = {
		FedCount = 0,
		WateredCount = 0,
		UnfedNames = {},
		UnwateredNames = {},
		SkippedAwayOrOfflineNames = {},
	}
	if not shelterLogic.IsShelterFunctionAvailable(shelterState, "rationing", matchState) then
		for _, sid in ipairs(state.SurvivorOrder) do
			local rec = state.Survivors[sid]
			if rec and rec.Survival.IsAlive and rec.Team == "Home" then
				if rec.Survival.FoodConsumedToday < 1 then
					table.insert(summary.UnfedNames, rec.DisplayName)
				end
				if rec.Survival.WaterConsumedToday < 1 then
					table.insert(summary.UnwateredNames, rec.DisplayName)
				end
			end
		end
		return summary
	end

	local accessFilter = shelterLogic.MakeContainerAccessFilter(shelterState, matchState)
	for _, sid in ipairs(state.SurvivorOrder) do
		local rec = state.Survivors[sid]
		if rec and rec.Survival.IsAlive then
			-- 0.7.3.1 owner decision: disconnected Home survivors may still be fed; only absence
			-- from the shelter (expedition) skips them.
			if rec.Team ~= "Home" then
				table.insert(summary.SkippedAwayOrOfflineNames, rec.DisplayName)
			else
				-- Independent Food allocation
				if rec.Survival.FoodConsumedToday < 1 then
					local cid, eid = invLogic.FindConsumableInShelter(invState, "Food", catalog, accessFilter)
					if cid and eid then
						local ok = invLogic.ConsumeItemPortion(invState, "Container", cid, eid, "Food", catalog)
						if ok then
							SurvivalLogic.ConsumeFood(rec.Survival, config.Survival)
							SurvivorRegistry.RefreshSurvivorEnergyCap(rec, config)
							summary.FedCount += 1
						else
							table.insert(summary.UnfedNames, rec.DisplayName)
						end
					else
						table.insert(summary.UnfedNames, rec.DisplayName)
					end
				end

				-- Independent Water allocation
				if rec.Survival.WaterConsumedToday < 1 then
					local cid, eid = invLogic.FindConsumableInShelter(invState, "Water", catalog, accessFilter)
					if cid and eid then
						local ok = invLogic.ConsumeItemPortion(invState, "Container", cid, eid, "Water", catalog)
						if ok then
							SurvivalLogic.ConsumeWater(rec.Survival, config.Survival)
							SurvivorRegistry.RefreshSurvivorEnergyCap(rec, config)
							summary.WateredCount += 1
						else
							table.insert(summary.UnwateredNames, rec.DisplayName)
						end
					else
						table.insert(summary.UnwateredNames, rec.DisplayName)
					end
				end
			end
		end
	end
	return summary
end

-- Resolve daily survival boundary at Dusk (Sunset -> Night):
-- Evaluates rations and updates MaxEnergy cap ONLY; does NOT grant fresh Energy during Night!
function SurvivorRegistry.ResolveDailyBoundary(state: SurvivorRegistryState, config: any): DailyBoundaryResult
	local summaries: { [string]: SurvivalLogic.DayResolutionSummary } = {}
	local anyHumanAlive = false
	local anySurvivorAlive = false
	local totalHumans = 0

	for _, id in ipairs(state.SurvivorOrder) do
		local rec = state.Survivors[id]
		if rec then
			if rec.SurvivorType == "Human" and rec.IsPresent then
				totalHumans += 1
			end
			if rec.Survival.IsAlive then
				local sum = SurvivalLogic.ResolveDayBoundary(rec.Survival, config.Survival)
				summaries[id] = sum
				if not rec.Survival.IsAlive then
					rec.MaxEnergy = 0
					rec.RemainingEnergy = 0
					rec.Assignment = "Idle"
					rec.AssignedRoomId = nil
					rec.ActiveProjectId = nil
					rec.BehaviorState = "Dead"
				else
					-- Update MaxEnergy based on hunger/thirst/injury, clamping RemainingEnergy (NEVER refilling at Dusk!)
					local newMax = SurvivorRegistry.ComputeMaxDailyEnergy(rec.Survival, config)
					rec.MaxEnergy = newMax
					rec.RemainingEnergy = math.min(rec.RemainingEnergy, newMax)
				end
			end

			if rec.Survival.IsAlive then
				anySurvivorAlive = true
				if rec.SurvivorType == "Human" and rec.IsPresent then
					anyHumanAlive = true
				end
			end
		end
	end

	return {
		Summaries = summaries,
		AnyHumanAlive = anyHumanAlive,
		AnySurvivorAlive = anySurvivorAlive,
		TotalHumans = totalHumans,
	}
end

function SurvivorRegistry.Reset(state: SurvivorRegistryState, config: any)
	state.MatchMode = "Undecided"
	state.CompositionLocked = false
	state.PendingCandidate = nil
	state.CandidateCursor = 0
	state.NextNpcCounter = 0
	state.LastEnergyRenewedDay = 0

	local newOrder: { string } = {}
	local newSurvivors: { [string]: SurvivorRecord } = {}
	for _, id in ipairs(state.SurvivorOrder) do
		local rec = state.Survivors[id]
		if rec and rec.SurvivorType == "Human" and rec.IsPresent then
			SurvivalLogic.ResetSurvivor(rec.Survival, config.Survival)
			local maxE = SurvivorRegistry.ComputeMaxDailyEnergy(rec.Survival, config)
			rec.MaxEnergy = maxE
			rec.RemainingEnergy = maxE
			rec.Team = "Home"
			rec.Assignment = "Idle"
			rec.AssignedRoomId = nil
			rec.ActiveProjectId = nil
			rec.Location = "Supermarket"
			rec.BehaviorState = "Idle"
			rec.JoinedDay = 0
			newSurvivors[id] = rec
			table.insert(newOrder, id)
		end
	end
	state.Survivors = newSurvivors
	state.SurvivorOrder = newOrder
end

return SurvivorRegistry
