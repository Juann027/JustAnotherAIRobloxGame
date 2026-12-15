--!strict
--[[
	DoorWindowLogic.luau
	Pure Luau server-authoritative Door & Window state and locking-minigame
	lifecycle foundation (Version 0.7.1).

	Single source of truth:
	- Window Open/Closed/Covered state stays synchronized directly with MatchStateLogic.Windows.
	- Reinforcement / Barricade levels derive directly from ShelterLogic.Defenses.
	- Ordinary open/close interactions are immediate; locking/unlocking supports
	  validated Start -> Complete / Cancel lifecycle hooks for Claude/Astra's
	  future short locking minigames, camera close-ups, and animations.
]]

local DoorWindowLogic = {}

export type OpenState = "Open" | "Closed"
export type LockState = "Unlocked" | "Locked"
export type StructuralCondition = "Intact" | "Damaged" | "Broken"
export type LockAction = "Lock" | "Unlock" | "Cover" | "Uncover"

export type ActiveLockInteraction = {
	PlayerKey: string,
	Action: LockAction,
	StartedAt: number,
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

export type WindowExtendedState = {
	Id: string,
	RoomId: string,
	DisplayName: string,
	LockState: LockState,
	Condition: StructuralCondition,
	ActiveInteraction: ActiveLockInteraction?,
}

export type DoorWindowState = {
	Doors: { [string]: DoorState },
	DoorOrder: { string },
	Windows: { [string]: WindowExtendedState },
	WindowOrder: { string },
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

local function createDefaultWindows(): ({ [string]: WindowExtendedState }, { string })
	local wins: { [string]: WindowExtendedState } = {
		living_room_window = {
			Id = "living_room_window",
			RoomId = "living_room",
			DisplayName = "Living Room Window",
			LockState = "Unlocked",
			Condition = "Intact",
			ActiveInteraction = nil,
		},
		bedroom_window = {
			Id = "bedroom_window",
			RoomId = "bedroom",
			DisplayName = "Bedroom Window",
			LockState = "Unlocked",
			Condition = "Intact",
			ActiveInteraction = nil,
		},
	}
	return wins, { "living_room_window", "bedroom_window" }
end

function DoorWindowLogic.New(): DoorWindowState
	local doors, doorOrder = createDefaultDoors()
	local wins, winOrder = createDefaultWindows()
	return {
		Doors = doors,
		DoorOrder = doorOrder,
		Windows = wins,
		WindowOrder = winOrder,
	}
end

function DoorWindowLogic.Reset(state: DoorWindowState)
	local doors, doorOrder = createDefaultDoors()
	local wins, winOrder = createDefaultWindows()
	state.Doors = doors
	state.DoorOrder = doorOrder
	state.Windows = wins
	state.WindowOrder = winOrder
end

function DoorWindowLogic.GetReinforcementLevel(shelterState: any?, targetType: "Door" | "Window", targetId: string): number
	if not shelterState or not shelterState.Defenses then
		return 0
	end
	local prefix = if targetType == "Door" then "door_reinforcement:" else "window_barricade:"
	local def = shelterState.Defenses[prefix .. targetId]
	return if def and def.Condition ~= "Unusable" then (def.Level or 0) else 0
end

-- Ordinary immediate door open/close (blocked if Locked)
function DoorWindowLogic.ToggleDoorOpen(state: DoorWindowState, doorId: string): (boolean, string, OpenState?)
	local door = state.Doors[doorId]
	if not door then
		return false, "Unknown door", nil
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

-- Validated interaction start (hook for future short locking/unlocking minigames & camera close-ups)
function DoorWindowLogic.StartInteraction(
	state: DoorWindowState,
	playerKey: string,
	targetType: "Door" | "Window",
	targetId: string,
	action: LockAction,
	nowTime: number?,
	matchState: any?
): (boolean, string)
	if targetType == "Door" then
		local door = state.Doors[targetId]
		if not door then
			return false, "Unknown door"
		end
		if door.Condition == "Broken" then
			return false, door.DisplayName .. " is broken and cannot be locked"
		end
		if door.ActiveInteraction and door.ActiveInteraction.PlayerKey ~= playerKey then
			return false, door.DisplayName .. " is already being used by another survivor"
		end
		if action == "Lock" then
			if door.LockState == "Locked" then
				return false, door.DisplayName .. " is already locked"
			end
			-- Auto-close door if open when starting lock interaction
			door.OpenState = "Closed"
		elseif action == "Unlock" then
			if door.LockState == "Unlocked" then
				return false, door.DisplayName .. " is already unlocked"
			end
		else
			return false, "Unsupported door lock action"
		end
		door.ActiveInteraction = {
			PlayerKey = playerKey,
			Action = action,
			StartedAt = nowTime or 0,
		}
		return true, string.format("Started %s on %s", action, door.DisplayName)
	else
		local win = state.Windows[targetId]
		local matchWin = matchState and matchState.Windows and matchState.Windows[targetId]
		if not win or not matchWin then
			return false, "Unknown window"
		end
		if win.Condition == "Broken" then
			return false, win.DisplayName .. " is broken"
		end
		if win.ActiveInteraction and win.ActiveInteraction.PlayerKey ~= playerKey then
			return false, win.DisplayName .. " is already being used by another survivor"
		end
		if action == "Lock" then
			if win.LockState == "Locked" then
				return false, win.DisplayName .. " is already locked"
			end
			if matchWin.State == "Open" then
				matchWin.State = "Closed"
			end
		elseif action == "Unlock" then
			if win.LockState == "Unlocked" then
				return false, win.DisplayName .. " is already unlocked"
			end
		elseif action == "Cover" then
			if matchWin.State == "Covered" then
				return false, win.DisplayName .. " is already covered"
			end
		elseif action == "Uncover" then
			if matchWin.State ~= "Covered" then
				return false, win.DisplayName .. " is not covered"
			end
		else
			return false, "Unsupported window action"
		end
		win.ActiveInteraction = {
			PlayerKey = playerKey,
			Action = action,
			StartedAt = nowTime or 0,
		}
		return true, string.format("Started %s on %s", action, win.DisplayName)
	end
end

-- Validated interaction completion (commits Lock/Unlock/Cover/Uncover on minigame success)
function DoorWindowLogic.CompleteInteraction(
	state: DoorWindowState,
	playerKey: string,
	targetType: "Door" | "Window",
	targetId: string,
	success: boolean,
	matchState: any?
): (boolean, string)
	if targetType == "Door" then
		local door = state.Doors[targetId]
		if not door or not door.ActiveInteraction then
			return false, "No active door interaction"
		end
		if door.ActiveInteraction.PlayerKey ~= playerKey then
			return false, "Another survivor owns this interaction"
		end
		local action = door.ActiveInteraction.Action
		door.ActiveInteraction = nil
		if not success then
			return false, string.format("%s failed on %s", action, door.DisplayName)
		end
		if action == "Lock" then
			door.OpenState = "Closed"
			door.LockState = "Locked"
			return true, door.DisplayName .. " locked"
		elseif action == "Unlock" then
			door.LockState = "Unlocked"
			return true, door.DisplayName .. " unlocked"
		end
		return false, "Invalid door action"
	else
		local win = state.Windows[targetId]
		local matchWin = matchState and matchState.Windows and matchState.Windows[targetId]
		if not win or not matchWin or not win.ActiveInteraction then
			return false, "No active window interaction"
		end
		if win.ActiveInteraction.PlayerKey ~= playerKey then
			return false, "Another survivor owns this interaction"
		end
		local action = win.ActiveInteraction.Action
		win.ActiveInteraction = nil
		if not success then
			return false, string.format("%s failed on %s", action, win.DisplayName)
		end
		if action == "Lock" then
			if matchWin.State == "Open" then
				matchWin.State = "Closed"
			end
			win.LockState = "Locked"
			return true, win.DisplayName .. " locked"
		elseif action == "Unlock" then
			win.LockState = "Unlocked"
			return true, win.DisplayName .. " unlocked"
		elseif action == "Cover" then
			matchWin.State = "Covered"
			if matchState.Threat and matchState.Threat.Status == "Warning" and matchState.Threat.TargetWindowId == targetId then
				matchState.Threat.Status = "Repelled"
				matchState.Threat.TimeRemaining = 0
			end
			return true, win.DisplayName .. " covered"
		elseif action == "Uncover" then
			matchWin.State = "Closed"
			return true, win.DisplayName .. " uncovered"
		end
		return false, "Invalid window action"
	end
end

function DoorWindowLogic.CancelInteraction(
	state: DoorWindowState,
	playerKey: string,
	targetType: "Door" | "Window",
	targetId: string
): (boolean, string)
	if targetType == "Door" then
		local door = state.Doors[targetId]
		if not door or not door.ActiveInteraction then
			return false, "No active interaction to cancel"
		end
		if door.ActiveInteraction.PlayerKey ~= playerKey then
			return false, "Cannot cancel another survivor's interaction"
		end
		door.ActiveInteraction = nil
		return true, "Cancelled interaction on " .. door.DisplayName
	else
		local win = state.Windows[targetId]
		if not win or not win.ActiveInteraction then
			return false, "No active interaction to cancel"
		end
		if win.ActiveInteraction.PlayerKey ~= playerKey then
			return false, "Cannot cancel another survivor's interaction"
		end
		win.ActiveInteraction = nil
		return true, "Cancelled interaction on " .. win.DisplayName
	end
end

function DoorWindowLogic.CancelAllForPlayer(state: DoorWindowState, playerKey: string)
	for _, d in pairs(state.Doors) do
		if d.ActiveInteraction and d.ActiveInteraction.PlayerKey == playerKey then
			d.ActiveInteraction = nil
		end
	end
	for _, w in pairs(state.Windows) do
		if w.ActiveInteraction and w.ActiveInteraction.PlayerKey == playerKey then
			w.ActiveInteraction = nil
		end
	end
end

function DoorWindowLogic.BuildPayload(state: DoorWindowState, matchState: any?, shelterState: any?)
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
	for _, id in ipairs(state.WindowOrder) do
		local w = state.Windows[id]
		local mw = matchState and matchState.Windows and matchState.Windows[id]
		if w and mw then
			local openState = if mw.State == "Open" then "Open" else "Closed"
			local coverState = if mw.State == "Covered" then "Covered" else "Uncovered"
			table.insert(windows, {
				Id = w.Id,
				RoomId = w.RoomId,
				DisplayName = w.DisplayName,
				LegacyState = mw.State,
				OpenState = openState,
				LockState = w.LockState,
				CoverState = coverState,
				Condition = w.Condition,
				BarricadeLevel = DoorWindowLogic.GetReinforcementLevel(shelterState, "Window", w.Id),
				IsBusy = w.ActiveInteraction ~= nil,
			})
		end
	end

	return {
		Doors = doors,
		Windows = windows,
	}
end

return DoorWindowLogic
