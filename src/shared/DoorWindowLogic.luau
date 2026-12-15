--!strict
--[[
	DoorWindowLogic.luau
	Pure Luau server-authoritative door & window state and lock lifecycle.

	0.7.3.1 single source of truth:
	- Window records live ONLY in MatchState.Windows (OpenState, LockState, Condition,
	  ActiveInteraction). This module no longer keeps a second window table.
	- Window protection is evaluated ONLY by WindowProtection.Evaluate (barricades come
	  from ShelterLogic.Defenses "window_barricade:<id>").
	- E (primary): open/close an eligible window or door. A locked or barricaded window
	  cannot be opened. F (secondary): lock/unlock only. There is no free Cover/Uncover.
	- Lock/unlock is a server-owned lifecycle: Start records owner, action, start time and
	  a token; Complete requires the same owner and token and at least `minDuration`
	  elapsed; the client's "Success" flag is never trusted. Stale interactions expire.
]]

local WindowProtection = if script
	then require(script.Parent:WaitForChild("WindowProtection"))
	else require("./WindowProtection")

local DoorWindowLogic = {}

export type OpenState = "Open" | "Closed"
export type LockState = "Unlocked" | "Locked"
export type StructuralCondition = "Intact" | "Damaged" | "Broken"
export type LockAction = "Lock" | "Unlock"
export type TargetType = "Door" | "Window"

export type ActiveLockInteraction = {
	PlayerKey: string,
	Action: LockAction,
	StartedAt: number,
	Token: number,
}

export type DoorState = {
	Id: string,
	RoomId: string,
	DisplayName: string,
	IsExterior: boolean,
	OpenState: OpenState,
	LockState: LockState,
	Condition: StructuralCondition,
	ActiveInteraction: ActiveLockInteraction?,
}

export type DoorWindowState = {
	Doors: { [string]: DoorState },
	DoorOrder: { string },
	NextToken: number,
}

local function createDefaultDoors(): ({ [string]: DoorState }, { string })
	local doors: { [string]: DoorState } = {
		front_door = {
			Id = "front_door",
			RoomId = "living_room",
			DisplayName = "Front Door",
			IsExterior = true,
			OpenState = "Closed",
			LockState = "Unlocked", -- Starts unlocked so players can freely walk out onto the front porch & lawn!
			Condition = "Intact",
			ActiveInteraction = nil,
		},
		back_door = {
			Id = "back_door",
			RoomId = "kitchen",
			DisplayName = "Back Door",
			IsExterior = true,
			OpenState = "Closed",
			LockState = "Unlocked", -- Starts unlocked so players can freely walk out into the backyard!
			Condition = "Intact",
			ActiveInteraction = nil,
		},
	}
	return doors, { "front_door", "back_door" }
end

function DoorWindowLogic.New(): DoorWindowState
	local doors, doorOrder = createDefaultDoors()
	return {
		Doors = doors,
		DoorOrder = doorOrder,
		NextToken = 1,
	}
end

function DoorWindowLogic.Reset(state: DoorWindowState)
	local doors, doorOrder = createDefaultDoors()
	state.Doors = doors
	state.DoorOrder = doorOrder
end

local function getTarget(state: DoorWindowState, matchState: any?, targetType: TargetType, targetId: string): any?
	if targetType == "Door" then
		return state.Doors[targetId]
	end
	return matchState and matchState.Windows and matchState.Windows[targetId] or nil
end

local function phaseBlocks(matchState: any?, targetType: TargetType): boolean
	local phase = matchState and matchState.Phase
	if phase == "MatchEnd" then
		return true
	end
	-- Windows are part of the shelter routine; Day 0 is spent scavenging elsewhere.
	return targetType == "Window" and phase == "DayZero"
end

function DoorWindowLogic.GetReinforcementLevel(shelterState: any?, targetType: TargetType, targetId: string): number
	local defenses = shelterState and shelterState.Defenses
	if targetType == "Window" then
		local level = WindowProtection.GetBarricade(defenses, targetId)
		return level
	end
	if not defenses then
		return 0
	end
	local def = defenses["door_reinforcement:" .. targetId]
	return if def and def.Condition ~= "Unusable" then (def.Level or 0) else 0
end

function DoorWindowLogic.EvaluateWindow(matchState: any, shelterState: any?, windowId: string): WindowProtection.Evaluation?
	local win = matchState and matchState.Windows and matchState.Windows[windowId]
	if not win then
		return nil
	end
	return WindowProtection.Evaluate(win, shelterState and shelterState.Defenses)
end

-- E on a door: immediate open/close (blocked if locked or mid-lock)
function DoorWindowLogic.ToggleDoorOpen(state: DoorWindowState, doorId: string, matchState: any?): (boolean, string, OpenState?)
	local door = state.Doors[doorId]
	if not door then
		return false, "Unknown door", nil
	end
	if phaseBlocks(matchState, "Door") then
		return false, "Doors cannot be used right now", door.OpenState
	end
	if door.ActiveInteraction then
		return false, door.DisplayName .. " is currently being locked/unlocked", door.OpenState
	end
	if door.OpenState == "Closed" then
		if door.LockState == "Locked" then
			return false, door.DisplayName .. " is locked — unlock it first", door.OpenState
		end
		door.OpenState = "Open"
		return true, door.DisplayName .. " opened", door.OpenState
	else
		door.OpenState = "Closed"
		return true, door.DisplayName .. " closed", door.OpenState
	end
end

-- E on a window: open/close only. Never covers, never uncovers.
function DoorWindowLogic.ToggleWindowOpen(matchState: any, shelterState: any?, windowId: string): (boolean, string, OpenState?)
	local win = matchState and matchState.Windows and matchState.Windows[windowId]
	if not win then
		return false, "Unknown window", nil
	end
	if phaseBlocks(matchState, "Window") then
		return false, "Cannot interact with windows right now", win.OpenState
	end
	if win.ActiveInteraction then
		return false, win.DisplayName .. " is currently being locked/unlocked", win.OpenState
	end
	if win.OpenState == "Open" then
		win.OpenState = "Closed"
		return true, win.DisplayName .. " closed", win.OpenState
	end
	if win.Condition == "Broken" then
		return false, win.DisplayName .. " is broken", win.OpenState
	end
	if win.LockState == "Locked" then
		return false, win.DisplayName .. " is locked — unlock it first", win.OpenState
	end
	if WindowProtection.Evaluate(win, shelterState and shelterState.Defenses).IsBarricaded then
		return false, win.DisplayName .. " is barricaded — remove the barricade first", win.OpenState
	end
	win.OpenState = "Open"
	return true, win.DisplayName .. " opened", win.OpenState
end

-- Validated lock/unlock start. Returns the token the server must present to complete.
function DoorWindowLogic.StartInteraction(
	state: DoorWindowState,
	playerKey: string,
	targetType: TargetType,
	targetId: string,
	action: LockAction,
	nowTime: number,
	matchState: any?
): (boolean, string, number?)
	if action ~= "Lock" and action ~= "Unlock" then
		return false, "Unsupported lock action", nil
	end
	local target = getTarget(state, matchState, targetType, targetId)
	if not target then
		return false, "Unknown " .. string.lower(targetType), nil
	end
	if phaseBlocks(matchState, targetType) then
		return false, "Cannot do that right now", nil
	end
	if target.Condition == "Broken" then
		return false, target.DisplayName .. " is broken and cannot be locked", nil
	end
	if target.ActiveInteraction then
		if target.ActiveInteraction.PlayerKey ~= playerKey then
			return false, target.DisplayName .. " is already being used by another survivor", nil
		end
		return false, "You are already working on " .. target.DisplayName, nil
	end
	if action == "Lock" and target.LockState == "Locked" then
		return false, target.DisplayName .. " is already locked", nil
	elseif action == "Unlock" and target.LockState == "Unlocked" then
		return false, target.DisplayName .. " is already unlocked", nil
	end
	local token = state.NextToken
	state.NextToken += 1
	target.ActiveInteraction = {
		PlayerKey = playerKey,
		Action = action,
		StartedAt = nowTime,
		Token = token,
	}
	return true, string.format("%s %s...", if action == "Lock" then "Locking" else "Unlocking", target.DisplayName), token
end

-- Commit a lock/unlock. Requires owner, matching token (when given) and minDuration elapsed.
-- A completed or cancelled interaction cannot be completed again (token is consumed).
function DoorWindowLogic.CompleteInteraction(
	state: DoorWindowState,
	playerKey: string,
	targetType: TargetType,
	targetId: string,
	nowTime: number,
	minDuration: number,
	matchState: any?,
	token: number?
): (boolean, string)
	local target = getTarget(state, matchState, targetType, targetId)
	if not target or not target.ActiveInteraction then
		return false, "No active interaction"
	end
	local active = target.ActiveInteraction
	if active.PlayerKey ~= playerKey then
		return false, "Another survivor owns this interaction"
	end
	if token ~= nil and active.Token ~= token then
		return false, "Interaction expired"
	end
	if nowTime - active.StartedAt < minDuration then
		return false, "Interaction not finished yet"
	end
	target.ActiveInteraction = nil
	if phaseBlocks(matchState, targetType) or target.Condition == "Broken" then
		return false, "Cannot do that right now"
	end
	if active.Action == "Lock" then
		target.OpenState = "Closed" -- locking always closes the sash/door
		target.LockState = "Locked"
		return true, target.DisplayName .. " locked"
	else
		target.LockState = "Unlocked"
		return true, target.DisplayName .. " unlocked"
	end
end

function DoorWindowLogic.CancelInteraction(
	state: DoorWindowState,
	playerKey: string,
	targetType: TargetType,
	targetId: string,
	matchState: any?
): (boolean, string)
	local target = getTarget(state, matchState, targetType, targetId)
	if not target or not target.ActiveInteraction then
		return false, "No active interaction to cancel"
	end
	if target.ActiveInteraction.PlayerKey ~= playerKey then
		return false, "Cannot cancel another survivor's interaction"
	end
	target.ActiveInteraction = nil
	return true, "Cancelled interaction on " .. target.DisplayName
end

local function forEachTarget(state: DoorWindowState, matchState: any?, fn: (any) -> ())
	for _, d in pairs(state.Doors) do
		fn(d)
	end
	if matchState and matchState.Windows then
		for _, w in pairs(matchState.Windows) do
			fn(w)
		end
	end
end

function DoorWindowLogic.CancelAllForPlayer(state: DoorWindowState, playerKey: string, matchState: any?)
	forEachTarget(state, matchState, function(t)
		if t.ActiveInteraction and t.ActiveInteraction.PlayerKey == playerKey then
			t.ActiveInteraction = nil
		end
	end)
end

-- Clears interactions older than maxAge (owner left, crashed client, lost completion).
function DoorWindowLogic.ExpireStale(state: DoorWindowState, matchState: any?, nowTime: number, maxAge: number): number
	local expired = 0
	forEachTarget(state, matchState, function(t)
		if t.ActiveInteraction and nowTime - t.ActiveInteraction.StartedAt > maxAge then
			t.ActiveInteraction = nil
			expired += 1
		end
	end)
	return expired
end

function DoorWindowLogic.BuildPayload(state: DoorWindowState, matchState: any?, shelterState: any?, windowOrder: { string }?)
	local doors = {}
	for _, id in ipairs(state.DoorOrder) do
		local d = state.Doors[id]
		if d then
			table.insert(doors, {
				Id = d.Id,
				RoomId = d.RoomId,
				DisplayName = d.DisplayName,
				IsExterior = d.IsExterior,
				OpenState = d.OpenState,
				LockState = d.LockState,
				Condition = d.Condition,
				ReinforcementLevel = DoorWindowLogic.GetReinforcementLevel(shelterState, "Door", d.Id),
				IsBusy = d.ActiveInteraction ~= nil,
			})
		end
	end

	local windows = {}
	local defenses = shelterState and shelterState.Defenses
	if matchState and matchState.Windows then
		local order = windowOrder
		if not order then
			local ids = {}
			for id in pairs(matchState.Windows) do
				table.insert(ids, id)
			end
			table.sort(ids)
			order = ids
		end
		for _, id in ipairs(order :: { string }) do
			local w = matchState.Windows[id]
			if w then
				local eval = WindowProtection.Evaluate(w, defenses)
				table.insert(windows, {
					Id = w.Id,
					RoomId = w.RoomId,
					DisplayName = w.DisplayName,
					OpenState = eval.OpenState,
					LockState = eval.LockState,
					Condition = eval.Condition,
					BarricadeLevel = eval.BarricadeLevel,
					Protection = eval.Protection,
					IsSafeAtNight = eval.IsSafeAtNight,
					IsBusy = w.ActiveInteraction ~= nil,
				})
			end
		end
	end

	return {
		Doors = doors,
		Windows = windows,
	}
end

return DoorWindowLogic
