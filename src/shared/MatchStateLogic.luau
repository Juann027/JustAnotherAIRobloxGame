--!strict
--[[
	MatchStateLogic.luau
	Pure Luau phase controller, window safety state, nighttime supernatural threat,
	and victory/defeat match outcome logic for Version 0.1.0.
]]

local WindowProtection = if script
	then require(script.Parent:WaitForChild("WindowProtection"))
	else require("./WindowProtection")

local MatchStateLogic = {}

export type ActiveLockInteraction = {
	PlayerKey: string,
	Action: "Lock" | "Unlock",
	StartedAt: number,
	Token: number,
}

-- 0.7.3.1: the single authoritative window record (see WindowProtection.luau).
-- Open/Closed, Locked/Unlocked and structural Condition live here; barricades live
-- only in ShelterLogic.Defenses. There is no "Covered" state any more.
export type WindowInfo = {
	Id: string,
	RoomId: string,
	RoomName: string,
	DisplayName: string,
	OpenState: "Open" | "Closed",
	LockState: "Unlocked" | "Locked",
	Condition: "Intact" | "Damaged" | "Broken",
	ActiveInteraction: ActiveLockInteraction?,
}

export type ThreatState = {
	Status: "Inactive" | "Warning" | "KnockingBlocked" | "Repelled" | "Breached",
	TargetWindowId: string?,
	TargetRoomName: string?,
	TimeRemaining: number,
	HasTriggeredTonight: boolean,
}

export type MatchState = {
	Phase: string,
	DayNumber: number,
	TargetDays: number,
	EpisodeMode: string,
	SupernaturalThreatsEnabled: boolean,
	AutoRationEnabled: boolean,
	PhaseTimeRemaining: number,
	PhaseTotalDuration: number,
	DevFastMode: boolean,
	DayBoundaryResolved: boolean,
	Windows: { [string]: WindowInfo },
	Threat: ThreatState,
	Outcome: "None" | "Victory" | "Defeat",
	OutcomeReason: string,
	MatchId: number,
}

MatchStateLogic.WindowOrder = { "living_room_window", "bedroom_window" }

local function createInitialWindows(): { [string]: WindowInfo }
	return {
		living_room_window = {
			Id = "living_room_window",
			RoomId = "living_room",
			RoomName = "Living Room",
			DisplayName = "Living Room Window",
			OpenState = "Open", -- Starts open so players immediately see an unprotected window
			LockState = "Unlocked",
			Condition = "Intact",
			ActiveInteraction = nil,
		},
		bedroom_window = {
			Id = "bedroom_window",
			RoomId = "bedroom",
			RoomName = "Bedroom",
			DisplayName = "Bedroom Window",
			OpenState = "Closed",
			LockState = "Unlocked",
			Condition = "Intact",
			ActiveInteraction = nil,
		},
	}
end

function MatchStateLogic.GetPhaseDuration(phase: string, devFastMode: boolean, config: any, threatsEnabled: boolean?): number
	if phase == config.Phases.DawnRation and config.Rationing then
		return if devFastMode
			then (config.Rationing.DevFallbackTimeoutSeconds or 20)
			else (config.Rationing.FallbackTimeoutSeconds or 60)
	end
	if phase == config.Phases.Night and threatsEnabled == false and config.Sandbox then
		return if devFastMode
			then (config.Sandbox.DevSandboxNightDuration or 5)
			else (config.Sandbox.SandboxNightDuration or 16)
	end
	local tableToUse = if devFastMode then config.DevPhaseDurations else config.PhaseDurations
	return tableToUse[phase] or 30
end

function MatchStateLogic.New(config: any, devFastMode: boolean?, episodeMode: string?): MatchState
	local fastMode = if devFastMode ~= nil then devFastMode else config.DefaultDevFastMode
	local sb = config.Sandbox or {}
	local mode = episodeMode or sb.DefaultEpisodeMode or "ThreeDay"
	local targetDays = (sb.EpisodeModes and sb.EpisodeModes[mode]) or 3
	local threatsEnabled = sb.SupernaturalThreatsEnabled == true
	local duration = MatchStateLogic.GetPhaseDuration(config.Phases.DayZero, fastMode, config, threatsEnabled)
	return {
		Phase = config.Phases.DayZero,
		DayNumber = 0,
		TargetDays = targetDays,
		EpisodeMode = mode,
		SupernaturalThreatsEnabled = threatsEnabled,
		AutoRationEnabled = sb.AutoRationDefault == true,
		PhaseTimeRemaining = duration,
		PhaseTotalDuration = duration,
		DevFastMode = fastMode,
		DayBoundaryResolved = false,
		Windows = createInitialWindows(),
		Threat = {
			Status = "Inactive",
			TargetWindowId = nil,
			TargetRoomName = nil,
			TimeRemaining = 0,
			HasTriggeredTonight = false,
		},
		Outcome = "None",
		OutcomeReason = "",
		MatchId = 1,
	}
end

function MatchStateLogic.SetEpisodeMode(state: MatchState, mode: string, config: any): (boolean, string)
	local modes = config.Sandbox and config.Sandbox.EpisodeModes
	if not modes or not modes[mode] then
		return false, "Unknown episode mode: " .. tostring(mode)
	end
	state.EpisodeMode = mode
	state.TargetDays = modes[mode]
	return true, string.format("Episode mode set to %s (%d days).", mode, state.TargetDays)
end

function MatchStateLogic.Reset(state: MatchState, config: any)
	local duration = MatchStateLogic.GetPhaseDuration(config.Phases.DayZero, state.DevFastMode, config, state.SupernaturalThreatsEnabled)
	state.Phase = config.Phases.DayZero
	state.DayNumber = 0
	state.PhaseTimeRemaining = duration
	state.PhaseTotalDuration = duration
	state.DayBoundaryResolved = false
	state.Windows = createInitialWindows()
	state.Threat = {
		Status = "Inactive",
		TargetWindowId = nil,
		TargetRoomName = nil,
		TimeRemaining = 0,
		HasTriggeredTonight = false,
	}
	state.Outcome = "None"
	state.OutcomeReason = ""
	state.MatchId += 1
end

-- `defenses` is ShelterLogic state.Defenses (barricades). Protection is evaluated only
-- by WindowProtection so threats, room exposure and the HUD always agree.
function MatchStateLogic.IsWindowSafeAtNight(windowInfo: WindowInfo, defenses: any?): boolean
	return WindowProtection.IsSafeAtNight(windowInfo, defenses)
end

function MatchStateLogic.GetMostExposedWindow(state: MatchState, defenses: any?): WindowInfo?
	-- Prioritize open, unprotected windows over closed, unprotected windows
	local closedCandidate: WindowInfo? = nil
	for _, id in ipairs(MatchStateLogic.WindowOrder) do
		local win = state.Windows[id]
		if win then
			local eval = WindowProtection.Evaluate(win, defenses)
			if not eval.IsSafeAtNight then
				if eval.OpenState == "Open" then
					return win
				elseif not closedCandidate then
					closedCandidate = win
				end
			end
		end
	end
	return closedCandidate
end

function MatchStateLogic.GetExposedRooms(state: MatchState, defenses: any?): { string }
	local exposed = {}
	for _, id in ipairs(MatchStateLogic.WindowOrder) do
		local win = state.Windows[id]
		if win and not WindowProtection.IsSafeAtNight(win, defenses) then
			table.insert(exposed, win.RoomName)
		end
	end
	return exposed
end

function MatchStateLogic.SetPhase(state: MatchState, nextPhase: string, config: any)
	state.Phase = nextPhase
	if nextPhase == config.Phases.DawnRation then
		if state.DayNumber < 1 then
			state.DayNumber = 1
		end
		state.DayBoundaryResolved = false
	elseif nextPhase == config.Phases.Day then
		if state.DayNumber < 1 then
			state.DayNumber = 1
		end
	elseif nextPhase == config.Phases.MatchEnd then
		state.PhaseTimeRemaining = 0
		state.PhaseTotalDuration = 0
		return
	end
	local duration = MatchStateLogic.GetPhaseDuration(nextPhase, state.DevFastMode, config, state.SupernaturalThreatsEnabled)
	state.PhaseTimeRemaining = duration
	state.PhaseTotalDuration = duration
end

function MatchStateLogic.CompleteDawnRation(state: MatchState, config: any): boolean
	if state.Phase ~= config.Phases.DawnRation then
		return false
	end
	state.DayBoundaryResolved = true
	MatchStateLogic.SetPhase(state, config.Phases.Day, config)
	return true
end

function MatchStateLogic.EndMatch(state: MatchState, outcome: "Victory" | "Defeat", reason: string, config: any)
	state.Outcome = outcome
	state.OutcomeReason = reason
	state.Phase = config.Phases.MatchEnd
	state.PhaseTimeRemaining = 0
	state.PhaseTotalDuration = 0
end

export type StepEvents = {
	PhaseChangedTo: string?,
	ResolveDailyBoundary: boolean,
	DawnStarted: boolean,
	DawnRationStarted: boolean,
	DawnRationFallbackTriggered: boolean,
	NewDayNumber: number?,
	ThreatEvent: string?, -- "WarningStarted" | "KnockingBlocked" | "Repelled" | "Breached"
	MatchEnded: ("Victory" | "Defeat")?,
}

function MatchStateLogic.Step(state: MatchState, dt: number, config: any, defenses: any?): StepEvents
	local events: StepEvents = {
		PhaseChangedTo = nil,
		ResolveDailyBoundary = false,
		DawnStarted = false,
		DawnRationStarted = false,
		DawnRationFallbackTriggered = false,
		NewDayNumber = nil,
		ThreatEvent = nil,
		MatchEnded = nil,
	}

	if state.Phase == config.Phases.MatchEnd then
		return events
	end

	state.PhaseTimeRemaining = math.max(0, state.PhaseTimeRemaining - dt)

	-- Nighttime horror threat update (ONLY active when SupernaturalThreatsEnabled == true)
	if state.Phase == config.Phases.Night and state.SupernaturalThreatsEnabled then
		local elapsedNight = state.PhaseTotalDuration - state.PhaseTimeRemaining
		local triggerDelay = if state.DevFastMode
			then config.NightThreat.DevTriggerDelay
			else config.NightThreat.StandardTriggerDelay

		if not state.Threat.HasTriggeredTonight and elapsedNight >= triggerDelay then
			state.Threat.HasTriggeredTonight = true
			local exposedWin = MatchStateLogic.GetMostExposedWindow(state, defenses)
			if exposedWin then
				state.Threat.Status = "Warning"
				state.Threat.TargetWindowId = exposedWin.Id
				state.Threat.TargetRoomName = exposedWin.RoomName
				state.Threat.TimeRemaining = config.NightThreat.GraceDuration
				events.ThreatEvent = "WarningStarted"
			else
				-- All windows barricaded: play tense blocked knocking on living room window
				local win = state.Windows.living_room_window
				state.Threat.Status = "KnockingBlocked"
				state.Threat.TargetWindowId = win.Id
				state.Threat.TargetRoomName = win.RoomName
				state.Threat.TimeRemaining = config.NightThreat.BlockedKnockDuration
				events.ThreatEvent = "KnockingBlocked"
			end
		elseif state.Threat.Status == "Warning" then
			state.Threat.TimeRemaining = math.max(0, state.Threat.TimeRemaining - dt)
			if state.Threat.TimeRemaining <= 0 then
				-- Check once more if target window is still unsafe
				local targetId = state.Threat.TargetWindowId
				local targetWin = if targetId then state.Windows[targetId] else nil
				if targetWin and not MatchStateLogic.IsWindowSafeAtNight(targetWin, defenses) then
					state.Threat.Status = "Breached"
					events.ThreatEvent = "Breached"
					MatchStateLogic.EndMatch(
						state,
						"Defeat",
						"A supernatural threat breached the exposed " .. targetWin.RoomName .. " window!",
						config
					)
					events.MatchEnded = "Defeat"
					return events
				else
					state.Threat.Status = "Repelled"
					events.ThreatEvent = "Repelled"
				end
			end
		elseif state.Threat.Status == "KnockingBlocked" then
			state.Threat.TimeRemaining = math.max(0, state.Threat.TimeRemaining - dt)
			if state.Threat.TimeRemaining <= 0 then
				state.Threat.Status = "Repelled"
				events.ThreatEvent = "Repelled"
			end
		end
	end

	-- Phase transition when timer reaches zero
	if state.PhaseTimeRemaining <= 0 then
		if state.Phase == config.Phases.DayZero then
			state.DayNumber = 1
			MatchStateLogic.SetPhase(state, config.Phases.DawnRation, config)
			events.PhaseChangedTo = config.Phases.DawnRation
			events.DawnRationStarted = true
			events.NewDayNumber = 1
		elseif state.Phase == config.Phases.DawnRation then
			-- Timeout fallback: signal server to auto-confirm so match never stalls
			events.DawnRationFallbackTriggered = true
		elseif state.Phase == config.Phases.Day then
			MatchStateLogic.SetPhase(state, config.Phases.Sunset, config)
			events.PhaseChangedTo = config.Phases.Sunset
		elseif state.Phase == config.Phases.Sunset then
			-- 0.7.1: Daily survival boundary now resolves once at Dawn Rationing (NOT at dusk), preventing double-charging!
			MatchStateLogic.SetPhase(state, config.Phases.Night, config)
			events.PhaseChangedTo = config.Phases.Night
		elseif state.Phase == config.Phases.Night then
			-- Reset per-night threat state before next day or victory
			state.Threat.Status = "Inactive"
			state.Threat.TargetWindowId = nil
			state.Threat.TargetRoomName = nil
			state.Threat.TimeRemaining = 0
			state.Threat.HasTriggeredTonight = false

			if state.DayNumber >= state.TargetDays then
				MatchStateLogic.EndMatch(
					state,
					"Victory",
					string.format("Dawn breaks! You survived all %d days in the shelter.", state.TargetDays),
					config
				)
				events.MatchEnded = "Victory"
			else
				-- Natural multi-day Dawn transition -> DawnRation phase!
				state.DayNumber += 1
				MatchStateLogic.SetPhase(state, config.Phases.DawnRation, config)
				events.PhaseChangedTo = config.Phases.DawnRation
				events.DawnStarted = true
				events.DawnRationStarted = true
				events.NewDayNumber = state.DayNumber
			end
		end
	end

	return events
end

return MatchStateLogic
