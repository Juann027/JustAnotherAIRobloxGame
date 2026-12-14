--!strict
--[[
	ShelterLogic.luau
	Pure Luau server-authoritative shelter management model for Version 0.3.0.
	Manages:
	- Shelter & room registry with orthogonal state (IsUnlocked, Condition, Exposure, Functional Availability)
	- Single-source-of-truth window safety linkage with MatchStateLogic
	- Container-to-room access gating
	- Shelter occupancy & NPC capacity calculations (0.4.0 API ready)
	- Match-level host authority and deterministic host succession
	- Data-driven resource-based shelter upgrades integrated with InventoryLogic reservations
	- Minimal maintenance/condition queries and repair requirement checks
]]

local ShelterLogic = {}

export type RoomCondition = "Intact" | "Damaged" | "Unusable"

export type RoomState = {
	Id: string,
	RoomType: string,
	DisplayName: string,
	IsUnlocked: boolean,
	Condition: RoomCondition,
	QualifiesForNpcExpansion: boolean,
	Windows: { string },
	Doors: { string },
	ContainerIds: { string },
	Functions: { string },
	UnlockUpgradeId: string?,
}

export type OccupancySummary = {
	HumanPlayers: number,
	CurrentNpcs: number,
	SoloCompanionAllowance: number,
	AdditionalNpcCapacity: number,
	TotalNpcCapacity: number,
	QualifyingUnlockedRooms: number,
	TotalUsableRooms: number,
}

export type ShelterState = {
	ShelterId: string,
	DisplayName: string,
	Rooms: { [string]: RoomState },
	RoomOrder: { string },
	ContainerToRoom: { [string]: string },
	UpgradeLevels: { [string]: number },
	HostPlayerKey: string?,
}

local VALID_CONDITIONS: { [string]: boolean } = {
	Intact = true,
	Damaged = true,
	Unusable = true,
}

function ShelterLogic.New(config: any): ShelterState
	local shelterCfg = config.Shelter
	local rooms: { [string]: RoomState } = {}
	local roomOrder: { string } = {}
	local containerToRoom: { [string]: string } = {}

	for _, rSpec in ipairs(shelterCfg.Rooms) do
		local rState: RoomState = {
			Id = rSpec.Id,
			RoomType = rSpec.RoomType,
			DisplayName = rSpec.DisplayName,
			IsUnlocked = rSpec.StartsUnlocked == true,
			Condition = "Intact",
			QualifiesForNpcExpansion = rSpec.QualifiesForNpcExpansion == true,
			Windows = table.clone(rSpec.Windows or {}),
			Doors = table.clone(rSpec.Doors or {}),
			ContainerIds = {},
			Functions = table.clone(rSpec.Functions or {}),
			UnlockUpgradeId = rSpec.UnlockUpgradeId,
		}
		rooms[rSpec.Id] = rState
		table.insert(roomOrder, rSpec.Id)
	end

	-- Associate configured containers with their rooms
	if config.Containers then
		for _, cSpec in ipairs(config.Containers) do
			if cSpec.RoomId and rooms[cSpec.RoomId] then
				table.insert(rooms[cSpec.RoomId].ContainerIds, cSpec.Id)
				containerToRoom[cSpec.Id] = cSpec.RoomId
			end
		end
	end

	local upgradeLevels: { [string]: number } = {}
	if shelterCfg.Upgrades then
		for upgradeId in pairs(shelterCfg.Upgrades) do
			upgradeLevels[upgradeId] = 0
		end
	end

	return {
		ShelterId = shelterCfg.ShelterId,
		DisplayName = shelterCfg.DisplayName,
		Rooms = rooms,
		RoomOrder = roomOrder,
		ContainerToRoom = containerToRoom,
		UpgradeLevels = upgradeLevels,
		HostPlayerKey = nil,
	}
end

function ShelterLogic.Reset(state: ShelterState, config: any)
	local shelterCfg = config.Shelter
	for _, rSpec in ipairs(shelterCfg.Rooms) do
		local room = state.Rooms[rSpec.Id]
		if room then
			room.IsUnlocked = rSpec.StartsUnlocked == true
			room.Condition = "Intact"
		end
	end
	for upgradeId in pairs(state.UpgradeLevels) do
		state.UpgradeLevels[upgradeId] = 0
	end
end

-- Host Authority & Deterministic Succession (Section 14)
function ShelterLogic.AssignHostIfNeeded(state: ShelterState, orderedPlayerKeys: { string }): string?
	if state.HostPlayerKey and table.find(orderedPlayerKeys, state.HostPlayerKey) then
		return state.HostPlayerKey
	end
	state.HostPlayerKey = orderedPlayerKeys[1]
	return state.HostPlayerKey
end

function ShelterLogic.OnPlayerDisconnected(
	state: ShelterState,
	disconnectedKey: string,
	remainingOrderedKeys: { string }
): string?
	if state.HostPlayerKey == disconnectedKey then
		state.HostPlayerKey = remainingOrderedKeys[1]
	end
	return state.HostPlayerKey
end

function ShelterLogic.IsHost(state: ShelterState, playerKey: string): boolean
	return state.HostPlayerKey ~= nil and state.HostPlayerKey == playerKey
end

-- Room Exposure (derived directly from MatchStateLogic.Windows — single source of truth)
function ShelterLogic.IsRoomExposed(state: ShelterState, roomId: string, matchState: any?): boolean
	local room = state.Rooms[roomId]
	if not room or not matchState or not matchState.Windows then
		return false
	end
	for _, winId in ipairs(room.Windows) do
		local win = matchState.Windows[winId]
		if win and win.State ~= "Covered" then
			return true
		end
	end
	return false
end

-- Functional Availability: orthogonal combination of Unlock + Structural Condition + Night Exposure
function ShelterLogic.IsRoomFunctionallyAvailable(state: ShelterState, roomId: string, matchState: any?): (boolean, string)
	local room = state.Rooms[roomId]
	if not room then
		return false, "Unknown room"
	end
	if not room.IsUnlocked then
		return false, room.DisplayName .. " is locked"
	end
	if room.Condition == "Unusable" then
		return false, room.DisplayName .. " is structurally unusable"
	end
	if matchState and matchState.Phase == "Night" and ShelterLogic.IsRoomExposed(state, roomId, matchState) then
		return false, room.DisplayName .. " is exposed at night"
	end
	return true, "Available"
end

function ShelterLogic.HasRoomFunction(state: ShelterState, roomId: string, funcName: string, matchState: any?): boolean
	local avail = ShelterLogic.IsRoomFunctionallyAvailable(state, roomId, matchState)
	if not avail then
		return false
	end
	local room = state.Rooms[roomId]
	if not room then
		return false
	end
	for _, fn in ipairs(room.Functions) do
		if fn == funcName then
			return true
		end
	end
	return false
end

function ShelterLogic.IsShelterFunctionAvailable(state: ShelterState, funcName: string, matchState: any?): boolean
	for _, roomId in ipairs(state.RoomOrder) do
		if ShelterLogic.HasRoomFunction(state, roomId, funcName, matchState) then
			return true
		end
	end
	return false
end

-- Container Access Predicate (binds 0.2.0 containers to 0.3.0 rooms)
function ShelterLogic.IsContainerAccessible(state: ShelterState, containerId: string, matchState: any?): (boolean, string)
	local roomId = state.ContainerToRoom[containerId]
	if not roomId then
		return true, "Accessible"
	end
	return ShelterLogic.IsRoomFunctionallyAvailable(state, roomId, matchState)
end

function ShelterLogic.MakeContainerAccessFilter(state: ShelterState, matchState: any?): (string) -> boolean
	return function(containerId: string): boolean
		local ok = ShelterLogic.IsContainerAccessible(state, containerId, matchState)
		return ok
	end
end

-- Maintenance & Condition (Section 13)
function ShelterLogic.SetRoomCondition(state: ShelterState, roomId: string, newCondition: string): (boolean, string)
	local room = state.Rooms[roomId]
	if not room then
		return false, "Unknown room"
	end
	if not VALID_CONDITIONS[newCondition] then
		return false, "Invalid room condition"
	end
	room.Condition = newCondition :: RoomCondition
	return true, string.format("%s condition set to %s", room.DisplayName, newCondition)
end

function ShelterLogic.UnlockRoom(state: ShelterState, roomId: string): (boolean, string)
	local room = state.Rooms[roomId]
	if not room then
		return false, "Unknown room"
	end
	if room.IsUnlocked then
		return false, room.DisplayName .. " is already unlocked"
	end
	room.IsUnlocked = true
	return true, room.DisplayName .. " unlocked!"
end

function ShelterLogic.GetRoomRepairRequirements(state: ShelterState, roomId: string, config: any): { any }?
	local room = state.Rooms[roomId]
	if not room or room.Condition == "Intact" then
		return nil
	end
	for _, rSpec in ipairs(config.Shelter.Rooms) do
		if rSpec.Id == roomId then
			return rSpec.RepairRequirements
		end
	end
	return nil
end

-- Occupancy & Shelter Capacity (Section 11 — API for 0.4.0 Survivors & Labor)
function ShelterLogic.GetOccupancySummary(
	state: ShelterState,
	humanPlayerCount: number,
	currentNpcCount: number,
	config: any,
	matchState: any?
): OccupancySummary
	local occCfg = config.Shelter.Occupancy
	local qualifyingUnlocked = 0
	local totalUsable = 0

	for _, roomId in ipairs(state.RoomOrder) do
		local room = state.Rooms[roomId]
		if room and room.IsUnlocked and room.Condition ~= "Unusable" then
			totalUsable += 1
			if room.QualifiesForNpcExpansion then
				qualifyingUnlocked += 1
			end
		end
	end

	local isSolo = humanPlayerCount <= 1
	local soloAllowance = if isSolo then (occCfg.SoloCompanionAllowance or 1) else 0
	local baseline = occCfg.StartingBaselineRoomsForExpansion or 2
	local perNpc = math.max(1, occCfg.QualifyingRoomsPerAdditionalNpc or 2)
	local additionalCapacity = math.floor(math.max(0, qualifyingUnlocked - baseline) / perNpc)

	return {
		HumanPlayers = humanPlayerCount,
		CurrentNpcs = currentNpcCount,
		SoloCompanionAllowance = soloAllowance,
		AdditionalNpcCapacity = additionalCapacity,
		TotalNpcCapacity = soloAllowance + additionalCapacity,
		QualifyingUnlockedRooms = qualifyingUnlocked,
		TotalUsableRooms = totalUsable,
	}
end

-- Data-Driven Shelter Upgrades (Section 12 — server-defined requirements + InventoryLogic reservations)
function ShelterLogic.GetUpgradeNextLevelSpec(state: ShelterState, upgradeId: string, config: any): (any?, number, string?)
	local upgradeDef = config.Shelter.Upgrades and config.Shelter.Upgrades[upgradeId]
	if not upgradeDef then
		return nil, 0, "Unknown upgrade ID"
	end
	local currentLevel = state.UpgradeLevels[upgradeId] or 0
	if currentLevel >= upgradeDef.MaxLevel then
		return nil, currentLevel, upgradeDef.DisplayName .. " is already at maximum level"
	end
	local nextLevel = currentLevel + 1
	local levelSpec = upgradeDef.Levels and upgradeDef.Levels[nextLevel]
	if not levelSpec then
		return nil, currentLevel, "Missing level definition"
	end
	return upgradeDef, nextLevel, nil
end

function ShelterLogic.CanApplyUpgrade(
	state: ShelterState,
	inventoryLogic: any,
	inventoryState: any,
	upgradeId: string,
	actorPlayerKey: string,
	catalog: any,
	config: any,
	matchState: any?
): (boolean, string)
	if not ShelterLogic.IsHost(state, actorPlayerKey) then
		return false, "Only the shelter host can perform structural upgrades"
	end

	local upgradeDef, nextLevel, err = ShelterLogic.GetUpgradeNextLevelSpec(state, upgradeId, config)
	if not upgradeDef then
		return false, err or "Invalid upgrade"
	end

	-- Host management room (Living Room) must be functional to coordinate upgrades
	if not ShelterLogic.IsShelterFunctionAvailable(state, "host_controls", matchState) then
		return false, "Shelter management (Living Room) is currently unavailable"
	end

	-- If upgrading an existing container/room (not unlocking a locked room), target room must be available
	if not upgradeDef.UnlocksRoomId and upgradeDef.TargetRoomId then
		local roomAvail, roomReason = ShelterLogic.IsRoomFunctionallyAvailable(state, upgradeDef.TargetRoomId, matchState)
		if not roomAvail then
			return false, "Target room unavailable: " .. roomReason
		end
	end

	local levelSpec = upgradeDef.Levels[nextLevel]
	local accessFilter = ShelterLogic.MakeContainerAccessFilter(state, matchState)
	local canFulfill, missing = inventoryLogic.CheckRequirements(inventoryState, levelSpec.Requirements, catalog, accessFilter)
	if not canFulfill then
		return false, "Insufficient accessible resources: " .. table.concat(missing, ", ")
	end

	return true, "Ready"
end

function ShelterLogic.ApplyUpgrade(
	state: ShelterState,
	inventoryLogic: any,
	inventoryState: any,
	upgradeId: string,
	actorPlayerKey: string,
	catalog: any,
	config: any,
	matchState: any?
): (boolean, string)
	local canOk, canMsg = ShelterLogic.CanApplyUpgrade(
		state,
		inventoryLogic,
		inventoryState,
		upgradeId,
		actorPlayerKey,
		catalog,
		config,
		matchState
	)
	if not canOk then
		return false, canMsg
	end

	local upgradeDef, nextLevel = ShelterLogic.GetUpgradeNextLevelSpec(state, upgradeId, config)
	local levelSpec = upgradeDef.Levels[nextLevel]
	local accessFilter = ShelterLogic.MakeContainerAccessFilter(state, matchState)

	-- Atomically reserve and commit using server-defined requirements (consumes materials, preserves reusable tools)
	local resOk, resMsg, resId = inventoryLogic.ReserveResources(
		inventoryState,
		upgradeDef.DisplayName .. " Lv" .. tostring(nextLevel),
		levelSpec.Requirements,
		catalog,
		accessFilter
	)
	if not resOk or not resId then
		return false, resMsg
	end

	local commitOk, commitMsg = inventoryLogic.CommitReservation(inventoryState, resId, catalog, accessFilter)
	if not commitOk then
		inventoryLogic.ReleaseReservation(inventoryState, resId)
		return false, commitMsg
	end

	-- Apply concrete gameplay benefit
	state.UpgradeLevels[upgradeId] = nextLevel

	if upgradeDef.TargetContainerId and upgradeDef.CapacityBonusPerLevel then
		local container = inventoryState.Containers[upgradeDef.TargetContainerId]
		if container then
			local newCap = container.Capacity + upgradeDef.CapacityBonusPerLevel
			inventoryLogic.SetContainerCapacity(inventoryState, upgradeDef.TargetContainerId, newCap)
			return true, string.format(
				"%s Lv%d complete! %s capacity increased to %d slots.",
				upgradeDef.DisplayName,
				nextLevel,
				container.DisplayName,
				newCap
			)
		end
	end

	if upgradeDef.UnlocksRoomId then
		ShelterLogic.UnlockRoom(state, upgradeDef.UnlocksRoomId)
		local room = state.Rooms[upgradeDef.UnlocksRoomId]
		return true, string.format("%s complete! %s is now unlocked.", upgradeDef.DisplayName, if room then room.DisplayName else upgradeDef.UnlocksRoomId)
	end

	return true, string.format("%s Lv%d complete!", upgradeDef.DisplayName, nextLevel)
end

return ShelterLogic
