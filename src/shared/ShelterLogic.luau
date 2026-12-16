--!strict
--[[
	ShelterLogic.luau
	Pure Luau server-authoritative shelter management, three-floor room registry,
	Level 0-3 individual room progression, construction project lifecycle,
	structural defenses, maintenance, occupancy, and host authority (Version 0.5.0).
]]

local WindowProtection = if script
	then require(script.Parent:WaitForChild("WindowProtection"))
	else require("./WindowProtection")

local ShelterLogic = {}

export type RoomCondition = "Intact" | "Damaged" | "Unusable"
export type ProjectStatus = "Planned" | "InProgress" | "Paused" | "Completed" | "Cancelled"
export type ProjectKind = "RoomUpgrade" | "NamedUpgrade" | "Defense" | "Repair"

export type RoomState = {
	Id: string,
	FloorId: string,
	RoomType: string,
	DisplayName: string,
	IsUnlocked: boolean,
	Level: number, -- 0 = Locked, 1 = Functional, 2 = Improved, 3 = Advanced
	Condition: RoomCondition, -- Orthogonal to Level!
	DefenseLevel: number,
	OccupancyBonus: number,
	QualifiesForNpcExpansion: boolean,
	Windows: { string },
	Doors: { string },
	ContainerIds: { string },
	Functions: { string },
	UnlockUpgradeId: string?,
}

export type DefenseState = {
	Id: string,
	DefenseKind: "window_barricade" | "door_reinforcement" | "room_reinforcement",
	TargetId: string,
	Level: number,
	Condition: RoomCondition,
}

export type ConstructionProject = {
	ProjectId: string,
	ProjectKind: ProjectKind,
	TargetId: string,
	TargetRoomId: string?,
	TargetLevel: number,
	DefenseKind: string?,
	DisplayName: string,
	Status: ProjectStatus,
	ReservationId: string?,
	TotalLabor: number,
	CompletedLabor: number,
	CarpenterDiscountApplied: boolean,
	AssignedSurvivorIds: { string },
}

export type OccupancySummary = {
	HumanPlayers: number,
	CurrentNpcs: number,
	SoloCompanionAllowance: number,
	AdditionalNpcCapacity: number,
	RoomUpgradeOccupancyBonus: number,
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
	Defenses: { [string]: DefenseState },
	Projects: { [string]: ConstructionProject },
	ProjectOrder: { string },
	NextProjectCounter: number,
	HostPlayerKey: string?,
}

local VALID_CONDITIONS: { [string]: boolean } = {
	Intact = true,
	Damaged = true,
	Unusable = true,
}

local function findRoomConfig(config: any, roomId: string): any?
	for _, rs in ipairs(config.Shelter.Rooms) do
		if rs.Id == roomId then
			return rs
		end
	end
	return nil
end

function ShelterLogic.New(config: any): ShelterState
	local sc = config.Shelter
	local rooms: { [string]: RoomState } = {}
	local order: { string } = {}
	local c2r: { [string]: string } = {}

	for _, rs in ipairs(sc.Rooms) do
		local startsUnlocked = rs.StartsUnlocked == true
		rooms[rs.Id] = {
			Id = rs.Id,
			FloorId = rs.FloorId or "ground",
			RoomType = rs.RoomType,
			DisplayName = rs.DisplayName,
			IsUnlocked = startsUnlocked,
			Level = if startsUnlocked then 1 else 0,
			Condition = "Intact",
			DefenseLevel = 0,
			OccupancyBonus = 0,
			QualifiesForNpcExpansion = rs.QualifiesForNpcExpansion == true,
			Windows = table.clone(rs.Windows or {}),
			Doors = table.clone(rs.Doors or {}),
			ContainerIds = {},
			Functions = table.clone(rs.Functions or {}),
			UnlockUpgradeId = rs.UnlockUpgradeId,
		}
		table.insert(order, rs.Id)
	end

	if config.Containers then
		for _, cs in ipairs(config.Containers) do
			if cs.RoomId and rooms[cs.RoomId] then
				table.insert(rooms[cs.RoomId].ContainerIds, cs.Id)
				c2r[cs.Id] = cs.RoomId
			end
		end
	end

	local ulevels: { [string]: number } = {}
	if sc.Upgrades then
		for uid in pairs(sc.Upgrades) do
			ulevels[uid] = 0
		end
	end

	return {
		ShelterId = sc.ShelterId,
		DisplayName = sc.DisplayName,
		Rooms = rooms,
		RoomOrder = order,
		ContainerToRoom = c2r,
		UpgradeLevels = ulevels,
		Defenses = {},
		Projects = {},
		ProjectOrder = {},
		NextProjectCounter = 0,
		HostPlayerKey = nil,
	}
end

function ShelterLogic.Reset(state: ShelterState, config: any)
	for _, rs in ipairs(config.Shelter.Rooms) do
		local r = state.Rooms[rs.Id]
		if r then
			local startsUnlocked = rs.StartsUnlocked == true
			r.IsUnlocked = startsUnlocked
			r.Level = if startsUnlocked then 1 else 0
			r.Condition = "Intact"
			r.DefenseLevel = 0
			r.OccupancyBonus = 0
		end
	end
	for uid in pairs(state.UpgradeLevels) do
		state.UpgradeLevels[uid] = 0
	end
	state.Defenses = {}
	state.Projects = {}
	state.ProjectOrder = {}
	state.NextProjectCounter = 0
end

-- Host Authority & Deterministic Succession
-- 0.7.3.1: only doors with a registered physical rig (Config.DoorWindow.PhysicalDoorIds) can be
-- reinforced. Room door ids without a door rig stay listed in Config but cannot be bought.
function ShelterLogic.IsPhysicalDoor(config: any, doorId: string): boolean
	local ids = config.DoorWindow and config.DoorWindow.PhysicalDoorIds
	return ids ~= nil and table.find(ids, doorId) ~= nil
end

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

-- Room Exposure: a room is exposed when any of its windows is not protected at night.
-- 0.7.3.1: protection is evaluated ONLY by WindowProtection (barricade construction).
function ShelterLogic.IsRoomExposed(state: ShelterState, roomId: string, matchState: any?): boolean
	local room = state.Rooms[roomId]
	if not room or not matchState or not matchState.Windows then
		return false
	end
	for _, winId in ipairs(room.Windows) do
		local win = matchState.Windows[winId]
		if win and not WindowProtection.IsSafeAtNight(win, state.Defenses) then
			return true
		end
	end
	return false
end

-- Finds the room that owns a window or door id (registered structural targets only).
function ShelterLogic.FindRoomForTarget(state: ShelterState, targetKind: "Window" | "Door", targetId: string): RoomState?
	for _, rid in ipairs(state.RoomOrder) do
		local room = state.Rooms[rid]
		local list = if targetKind == "Window" then room.Windows else room.Doors
		if table.find(list, targetId) then
			return room
		end
	end
	return nil
end

-- Pure property check used to keep base storage / shelter actions inside the residential lot.
-- (horizontal bounds only: basement, ground and upper floor all count; margin covers the gate edge)
function ShelterLogic.IsPositionInsideProperty(position: any, config: any, margin: number?): boolean
	local bounds = config.Shelter and config.Shelter.PropertyBounds
	local origin = config.World and config.World.ShelterOrigin
	if not bounds or not origin or not position then
		return false
	end
	local m = margin or 2
	local rx = position.X - origin.X
	local rz = position.Z - origin.Z
	return rx >= bounds.MinX - m and rx <= bounds.MaxX + m and rz >= bounds.MinZ - m and rz <= bounds.MaxZ + m
end

function ShelterLogic.IsRoomFunctionallyAvailable(state: ShelterState, roomId: string, matchState: any?): (boolean, string)
	local room = state.Rooms[roomId]
	if not room then
		return false, "Unknown room"
	end
	if not room.IsUnlocked or room.Level <= 0 then
		return false, room.DisplayName .. " is locked"
	end
	if room.Condition == "Unusable" then
		return false, room.DisplayName .. " is structurally unusable"
	end
	if matchState and matchState.Phase == "Night" and matchState.SupernaturalThreatsEnabled ~= false and ShelterLogic.IsRoomExposed(state, roomId, matchState) then
		return false, room.DisplayName .. " is exposed at night"
	end
	return true, "Available"
end

function ShelterLogic.HasRoomFunction(state: ShelterState, roomId: string, funcName: string, matchState: any?): boolean
	if not ShelterLogic.IsRoomFunctionallyAvailable(state, roomId, matchState) then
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

-- Room Condition (orthogonal to Level!)
function ShelterLogic.SetRoomCondition(state: ShelterState, roomId: string, newCondition: string): (boolean, string)
	local room = state.Rooms[roomId]
	if not room then
		return false, "Unknown room"
	end
	if not VALID_CONDITIONS[newCondition] then
		return false, "Invalid room condition"
	end
	room.Condition = newCondition :: RoomCondition
	return true, string.format("%s condition set to %s (Level %d preserved)", room.DisplayName, newCondition, room.Level)
end

function ShelterLogic.UnlockRoom(state: ShelterState, roomId: string): (boolean, string)
	local room = state.Rooms[roomId]
	if not room then
		return false, "Unknown room"
	end
	if room.IsUnlocked and room.Level >= 1 then
		return false, room.DisplayName .. " is already unlocked"
	end
	room.IsUnlocked = true
	if room.Level < 1 then
		room.Level = 1
	end
	if roomId == "blocked_room" and state.UpgradeLevels.blocked_room_unlock ~= nil then
		state.UpgradeLevels.blocked_room_unlock = math.max(1, state.UpgradeLevels.blocked_room_unlock)
	end
	return true, room.DisplayName .. " unlocked (Level 1)!"
end

function ShelterLogic.GetRoomRepairRequirements(state: ShelterState, roomId: string, config: any): { any }?
	local room = state.Rooms[roomId]
	if not room or room.Condition == "Intact" then
		return nil
	end
	local rs = findRoomConfig(config, roomId)
	return if rs then rs.RepairRequirements else nil
end

-- Occupancy & Shelter Capacity (incorporates bedroom Lv2/Lv3 OccupancyBonus!)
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
	local upgradeBonus = 0

	for _, roomId in ipairs(state.RoomOrder) do
		local room = state.Rooms[roomId]
		if room and room.IsUnlocked and room.Level >= 1 and room.Condition ~= "Unusable" then
			totalUsable += 1
			if room.QualifiesForNpcExpansion then
				qualifyingUnlocked += 1
			end
			upgradeBonus += room.OccupancyBonus or 0
		end
	end

	local isSolo = humanPlayerCount <= 1
	local soloAllowance = if isSolo then (occCfg.SoloCompanionAllowance or 1) else 0
	local baseline = occCfg.StartingBaselineRoomsForExpansion or 2
	local perNpc = math.max(1, occCfg.QualifyingRoomsPerAdditionalNpc or 2)
	local additionalCapacity = math.floor(math.max(0, qualifyingUnlocked - baseline) / perNpc) + upgradeBonus

	return {
		HumanPlayers = humanPlayerCount,
		CurrentNpcs = currentNpcCount,
		SoloCompanionAllowance = soloAllowance,
		AdditionalNpcCapacity = additionalCapacity,
		RoomUpgradeOccupancyBonus = upgradeBonus,
		TotalNpcCapacity = soloAllowance + additionalCapacity,
		QualifyingUnlockedRooms = qualifyingUnlocked,
		TotalUsableRooms = totalUsable,
	}
end

-- Workshop & Profession labor discount helper
function ShelterLogic.GetWorkshopLaborDiscount(state: ShelterState, matchState: any?): number
	local ws = state.Rooms.workshop
	if not ws or not ShelterLogic.IsRoomFunctionallyAvailable(state, "workshop", matchState) then
		return 0
	end
	return if ws.Level >= 2 then 2 elseif ws.Level >= 1 then 1 else 0
end

function ShelterLogic.GetEffectiveUpgradeLaborCost(
	upgradeDef: any,
	survivorRegistryLogic: any?,
	survivorRegistryState: any?,
	contributorIds: { string }?,
	config: any?,
	shelterState: ShelterState?,
	matchState: any?
): number
	local baseCost = upgradeDef.LaborCost or upgradeDef.FutureLaborCost or 0
	if baseCost <= 0 then
		return 0
	end
	local discount = 0
	if shelterState then
		discount += ShelterLogic.GetWorkshopLaborDiscount(shelterState, matchState)
	end
	if survivorRegistryLogic and survivorRegistryState and contributorIds and config and config.Professions then
		local bestProfDisc = 0
		for profId, profDef in pairs(config.Professions) do
			local d = profDef.UpgradeEnergyDiscount or 0
			if d > bestProfDisc and survivorRegistryLogic.ContributorsHaveProfession(survivorRegistryState, contributorIds, profId) then
				bestProfDisc = d
			end
		end
		discount += bestProfDisc
	end
	return math.max(1, baseCost - discount)
end

-- Check active project conflict on same target
local function hasActiveProjectForTarget(state: ShelterState, kind: ProjectKind, targetId: string): boolean
	for _, proj in pairs(state.Projects) do
		if
			proj.ProjectKind == kind
			and proj.TargetId == targetId
			and (proj.Status == "Planned" or proj.Status == "InProgress" or proj.Status == "Paused")
		then
			return true
		end
	end
	return false
end

-- Apply concrete gameplay benefit when a ConstructionProject finishes
local function applyCompletedProjectEffect(
	state: ShelterState,
	inventoryLogic: any,
	inventoryState: any,
	proj: ConstructionProject,
	config: any
): string
	if proj.ProjectKind == "RoomUpgrade" then
		local room = state.Rooms[proj.TargetId]
		local rSpec = findRoomConfig(config, proj.TargetId)
		if room then
			room.IsUnlocked = true
			room.Level = proj.TargetLevel
			if proj.TargetId == "blocked_room" and state.UpgradeLevels.blocked_room_unlock ~= nil then
				state.UpgradeLevels.blocked_room_unlock = math.max(1, state.UpgradeLevels.blocked_room_unlock)
			end
			local lvSpec = rSpec and rSpec.LevelUpgrades and rSpec.LevelUpgrades[proj.TargetLevel]
			if lvSpec then
				if lvSpec.ContainerBonus then
					local cb = lvSpec.ContainerBonus
					local c = inventoryState.Containers[cb.Id]
					if c then
						inventoryLogic.SetContainerCapacity(inventoryState, cb.Id, c.Capacity + cb.Slots)
					end
				end
				if lvSpec.OccupancyBonus then
					room.OccupancyBonus += lvSpec.OccupancyBonus
				end
				if lvSpec.DefenseBonus then
					room.DefenseLevel += lvSpec.DefenseBonus
				end
			end
			return string.format("%s reached Level %d!", room.DisplayName, room.Level)
		end
	elseif proj.ProjectKind == "NamedUpgrade" then
		local def = config.Shelter.Upgrades and config.Shelter.Upgrades[proj.TargetId]
		state.UpgradeLevels[proj.TargetId] = proj.TargetLevel
		if def and def.TargetContainerId and def.CapacityBonusPerLevel then
			local c = inventoryState.Containers[def.TargetContainerId]
			if c then
				local newCap = c.Capacity + def.CapacityBonusPerLevel
				inventoryLogic.SetContainerCapacity(inventoryState, def.TargetContainerId, newCap)
				return string.format("%s Lv%d complete! %s capacity increased to %d slots.", def.DisplayName, proj.TargetLevel, c.DisplayName, newCap)
			end
		elseif def and def.UnlocksRoomId then
			ShelterLogic.UnlockRoom(state, def.UnlocksRoomId)
			local r = state.Rooms[def.UnlocksRoomId]
			return string.format("%s complete! %s is now unlocked.", def.DisplayName, if r then r.DisplayName else def.UnlocksRoomId)
		end
	elseif proj.ProjectKind == "Defense" then
		local key = tostring(proj.DefenseKind) .. ":" .. proj.TargetId
		local existing = state.Defenses[key]
		if not existing then
			state.Defenses[key] = {
				Id = key,
				DefenseKind = proj.DefenseKind :: any,
				TargetId = proj.TargetId,
				Level = proj.TargetLevel,
				Condition = "Intact",
			}
		else
			existing.Level = proj.TargetLevel
			existing.Condition = "Intact"
		end
		if proj.DefenseKind == "room_reinforcement" and state.Rooms[proj.TargetId] then
			state.Rooms[proj.TargetId].DefenseLevel = proj.TargetLevel
		end
		return string.format("%s built on %s (Lv%d)!", proj.DisplayName, proj.TargetId, proj.TargetLevel)
	elseif proj.ProjectKind == "Repair" then
		local room = state.Rooms[proj.TargetId]
		if room then
			room.Condition = "Intact"
			return string.format("Repaired %s to Intact (Level %d preserved)!", room.DisplayName, room.Level)
		end
	end
	return proj.DisplayName .. " completed!"
end

-- 1. Start a Construction Project (reserves materials + reusable tools atomically; supports multi-day labor)
function ShelterLogic.StartConstructionProject(
	state: ShelterState,
	inventoryLogic: any,
	inventoryState: any,
	projectKind: ProjectKind,
	targetId: string,
	actorPlayerKey: string,
	catalog: any,
	config: any,
	matchState: any?,
	defenseKind: string?
): (boolean, string, ConstructionProject?)
	if not ShelterLogic.IsHost(state, actorPlayerKey) then
		return false, "Only the shelter host can start construction projects", nil
	end
	if not ShelterLogic.IsShelterFunctionAvailable(state, "host_controls", matchState) then
		return false, "Shelter management (Living Room) is currently unavailable", nil
	end
	if hasActiveProjectForTarget(state, projectKind, targetId) then
		return false, "An active construction project already exists for this target", nil
	end

	local requirements: { any } = {}
	local baseLabor = 1
	local targetLevel = 1
	local displayName = targetId
	local targetRoomId: string? = nil

	if projectKind == "RoomUpgrade" then
		local room = state.Rooms[targetId]
		local rSpec = findRoomConfig(config, targetId)
		if not room or not rSpec then
			return false, "Unknown room ID", nil
		end
		if room.Level >= 3 then
			return false, room.DisplayName .. " is already at max Level 3", nil
		end
		targetLevel = room.Level + 1
		local lvSpec = rSpec.LevelUpgrades and rSpec.LevelUpgrades[targetLevel]
		if not lvSpec then
			return false, "No upgrade definition for " .. room.DisplayName .. " Level " .. tostring(targetLevel), nil
		end
		if lvSpec.FutureOnly then
			return false, room.DisplayName .. " Level " .. tostring(targetLevel) .. " is reserved for a future milestone", nil
		end
		requirements = lvSpec.Requirements
		baseLabor = lvSpec.LaborCost or 3
		displayName = string.format("%s -> Lv%d", room.DisplayName, targetLevel)
		targetRoomId = if room.IsUnlocked then room.Id else "living_room"
	elseif projectKind == "NamedUpgrade" then
		local def, nxt, err = ShelterLogic.GetUpgradeNextLevelSpec(state, targetId, config)
		if not def then
			return false, err or "Invalid upgrade", nil
		end
		if not def.UnlocksRoomId and def.TargetRoomId then
			local ok, reason = ShelterLogic.IsRoomFunctionallyAvailable(state, def.TargetRoomId, matchState)
			if not ok then
				return false, "Target room unavailable: " .. reason, nil
			end
		end
		targetLevel = nxt
		requirements = def.Levels[nxt].Requirements
		baseLabor = def.LaborCost or def.FutureLaborCost or 2
		displayName = string.format("%s Lv%d", def.DisplayName, nxt)
		targetRoomId = if def.UnlocksRoomId then "living_room" else def.TargetRoomId
	elseif projectKind == "Defense" then
		local dSpec = defenseKind and config.Shelter.Defenses and config.Shelter.Defenses[defenseKind]
		if not dSpec then
			return false, "Unknown defense type", nil
		end
		-- 0.7.3.1: a defense must target a registered structural element.
		local ownerRoom: RoomState? = nil
		if defenseKind == "window_barricade" then
			ownerRoom = ShelterLogic.FindRoomForTarget(state, "Window", targetId)
			if not ownerRoom or (matchState and matchState.Windows and not matchState.Windows[targetId]) then
				return false, "Unknown window for barricade", nil
			end
		elseif defenseKind == "door_reinforcement" then
			ownerRoom = ShelterLogic.FindRoomForTarget(state, "Door", targetId)
			if not ownerRoom then
				return false, "Unknown door for reinforcement", nil
			end
			if not ShelterLogic.IsPhysicalDoor(config, targetId) then
				return false, "This door has no physical door yet; reinforcement is unavailable until the environment milestone", nil
			end
		elseif defenseKind == "room_reinforcement" then
			ownerRoom = state.Rooms[targetId]
			if not ownerRoom then
				return false, "Unknown room for reinforcement", nil
			end
		end
		local key = tostring(defenseKind) .. ":" .. targetId
		local cur = state.Defenses[key]
		local curLv = if cur then cur.Level else 0
		if curLv >= dSpec.MaxLevel then
			return false, dSpec.DisplayName .. " is already at max level", nil
		end
		targetLevel = curLv + 1
		requirements = dSpec.Requirements
		baseLabor = dSpec.LaborCost or 2
		displayName = string.format("%s (%s) Lv%d", dSpec.DisplayName, targetId, targetLevel)
		targetRoomId = if ownerRoom then ownerRoom.Id else "living_room"
	elseif projectKind == "Repair" then
		local room = state.Rooms[targetId]
		if not room or not room.IsUnlocked then
			return false, "Cannot repair locked or unknown room", nil
		end
		if room.Condition == "Intact" then
			return false, room.DisplayName .. " is already intact", nil
		end
		requirements = ShelterLogic.GetRoomRepairRequirements(state, targetId, config) or {}
		baseLabor = config.Shelter.MaintenanceLaborCost or 1
		targetLevel = room.Level
		displayName = "Repair " .. room.DisplayName
		targetRoomId = room.Id
	else
		return false, "Unsupported project kind", nil
	end

	-- Apply Workshop labor discount if Workshop is unlocked & usable
	local wsDiscount = ShelterLogic.GetWorkshopLaborDiscount(state, matchState)
	local totalLabor = math.max(1, baseLabor - wsDiscount)

	local accessFilter = ShelterLogic.MakeContainerAccessFilter(state, matchState)
	local resId: string? = nil
	if #requirements > 0 then
		local resOk, resMsg, createdResId = inventoryLogic.ReserveResources(
			inventoryState,
			displayName,
			requirements,
			catalog,
			accessFilter
		)
		if not resOk or not createdResId then
			return false, resMsg, nil
		end
		resId = createdResId
	end

	state.NextProjectCounter += 1
	local projId = string.format("proj_%04d", state.NextProjectCounter)
	local proj: ConstructionProject = {
		ProjectId = projId,
		ProjectKind = projectKind,
		TargetId = targetId,
		TargetRoomId = targetRoomId,
		TargetLevel = targetLevel,
		DefenseKind = defenseKind,
		DisplayName = displayName,
		Status = "Planned",
		ReservationId = resId,
		TotalLabor = totalLabor,
		CompletedLabor = 0,
		CarpenterDiscountApplied = false,
		AssignedSurvivorIds = {},
	}
	state.Projects[projId] = proj
	table.insert(state.ProjectOrder, projId)
	return true, string.format("Started project %s (%dE labor required).", displayName, totalLabor), proj
end

-- 2. Contribute Labor to an active Construction Project (supports partial multi-day progress & completion)
function ShelterLogic.ContributeProjectLabor(
	state: ShelterState,
	inventoryLogic: any,
	inventoryState: any,
	projectId: string,
	contributorIds: { string },
	laborAmount: number?,
	catalog: any,
	config: any,
	matchState: any?,
	regLogic: any,
	regState: any
): (boolean, string, boolean)
	local proj = state.Projects[projectId]
	if not proj then
		return false, "Project not found", false
	end
	if proj.Status == "Completed" then
		return false, "Project is already completed", false
	end
	if proj.Status == "Cancelled" then
		return false, "Project has been cancelled", false
	end

	-- Verify reserved storage is still accessible; if not, pause safely without deleting items
	local accessFilter = ShelterLogic.MakeContainerAccessFilter(state, matchState)
	if proj.ReservationId then
		local res = inventoryState.Reservations[proj.ReservationId]
		if res then
			for _, alloc in ipairs(res.Allocations) do
				if not accessFilter(alloc.ContainerId) then
					proj.Status = "Paused"
					return false, "Project paused: reserved storage container is currently inaccessible", false
				end
			end
		end
	end

	-- Reject workers who have a conflicting active assignment on a different project
	for _, sid in ipairs(contributorIds) do
		local rec = regLogic.Get(regState, sid)
		if rec and rec.ActiveProjectId and rec.ActiveProjectId ~= projectId then
			return false, rec.DisplayName .. " is already assigned to another active project", false
		end
	end

	-- Apply Carpenter discount once per project ONLY if a contributor with >0E is a Carpenter
	if not proj.CarpenterDiscountApplied and regLogic.ContributorsHaveProfession(regState, contributorIds, "Carpenter") then
		proj.CarpenterDiscountApplied = true
		proj.TotalLabor = math.max(proj.CompletedLabor + 1, proj.TotalLabor - 1)
	end

	local remainingNeeded = math.max(0, proj.TotalLabor - proj.CompletedLabor)
	if remainingNeeded <= 0 then
		return false, "Project has no remaining labor", false
	end

	-- Compute available Energy across selected contributors
	local _, availMsg, totalAvail = regLogic.CanSpendEnergy(regState, contributorIds, 1, "Home")
	if totalAvail <= 0 then
		return false, availMsg, false
	end

	local desired = if laborAmount and laborAmount > 0 then math.floor(laborAmount) else totalAvail
	local toSpend = math.min(desired, totalAvail, remainingNeeded)
	if toSpend <= 0 then
		return false, "No eligible Energy to contribute", false
	end

	-- Spend Energy and strictly verify success
	local spendOk, spendMsg = regLogic.SpendEnergy(
		regState,
		contributorIds,
		toSpend,
		"ConstructionWork",
		proj.TargetRoomId,
		"Home"
	)
	if not spendOk then
		return false, spendMsg, false
	end

	-- Record worker assignment on project
	for _, sid in ipairs(contributorIds) do
		local rec = regLogic.Get(regState, sid)
		if rec and rec.Survival.IsAlive and rec.IsPresent then
			rec.ActiveProjectId = projectId
			if not table.find(proj.AssignedSurvivorIds, sid) then
				table.insert(proj.AssignedSurvivorIds, sid)
			end
		end
	end

	proj.CompletedLabor += toSpend
	proj.Status = "InProgress"

	-- Check completion
	if proj.CompletedLabor >= proj.TotalLabor then
		if proj.ReservationId then
			local comOk, comMsg = inventoryLogic.CommitReservation(inventoryState, proj.ReservationId, catalog, accessFilter)
			if not comOk then
				proj.Status = "Paused"
				return false, "Project paused on commit: " .. comMsg, false
			end
			proj.ReservationId = nil
		end

		proj.Status = "Completed"
		regLogic.ClearProjectAssignment(regState, projectId)
		local effectMsg = applyCompletedProjectEffect(state, inventoryLogic, inventoryState, proj, config)
		-- A barricaded window is physically closed (boards go over a closed sash).
		if proj.DefenseKind == "window_barricade" and matchState and matchState.Windows then
			local win = matchState.Windows[proj.TargetId]
			if win then
				win.OpenState = "Closed"
			end
		end
		return true, effectMsg, true
	end

	return true, string.format(
		"Contributed %dE to %s (%d / %dE complete).",
		toSpend,
		proj.DisplayName,
		proj.CompletedLabor,
		proj.TotalLabor
	), false
end

-- 3. Cancel a Construction Project (releases unused reserved materials; already-spent Energy is NOT refunded)
function ShelterLogic.CancelConstructionProject(
	state: ShelterState,
	inventoryLogic: any,
	inventoryState: any,
	projectId: string,
	actorPlayerKey: string,
	regLogic: any?,
	regState: any?
): (boolean, string)
	if not ShelterLogic.IsHost(state, actorPlayerKey) then
		return false, "Only the shelter host can cancel construction projects"
	end
	local proj = state.Projects[projectId]
	if not proj then
		return false, "Project not found"
	end
	if proj.Status == "Completed" or proj.Status == "Cancelled" then
		return false, "Project cannot be cancelled in its current state"
	end

	if proj.ReservationId then
		inventoryLogic.ReleaseReservation(inventoryState, proj.ReservationId)
		proj.ReservationId = nil
	end
	proj.Status = "Cancelled"
	if regLogic and regState then
		regLogic.ClearProjectAssignment(regState, projectId)
	end
	return true, string.format("Cancelled %s (reserved materials released; %dE spent labor is not refunded).", proj.DisplayName, proj.CompletedLabor)
end

-- 0.7.3.1: Removing a built defense (e.g. taking a window barricade down) is a distinct,
-- host-only action. Materials are not refunded (pending owner design decision) and removal
-- is refused while a project on the same target is still active.
function ShelterLogic.RemoveDefense(
	state: ShelterState,
	defenseKind: string,
	targetId: string,
	actorPlayerKey: string
): (boolean, string)
	if not ShelterLogic.IsHost(state, actorPlayerKey) then
		return false, "Only the shelter host can remove defenses"
	end
	local key = defenseKind .. ":" .. targetId
	local def = state.Defenses[key]
	if not def then
		return false, "There is no " .. defenseKind .. " on " .. targetId
	end
	if hasActiveProjectForTarget(state, "Defense", targetId) then
		return false, "Finish or cancel the active project on " .. targetId .. " first"
	end
	state.Defenses[key] = nil
	if defenseKind == "room_reinforcement" and state.Rooms[targetId] then
		state.Rooms[targetId].DefenseLevel = 0
	end
	return true, string.format("Removed %s from %s (materials are not recovered).", defenseKind, targetId)
end

-- Legacy/convenience Upgrade API (routes cleanly through server-defined requirements + ConstructionProject)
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
	if not (upgradeDef.Levels and upgradeDef.Levels[nextLevel]) then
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
	matchState: any?,
	survivorRegistryLogic: any?,
	survivorRegistryState: any?,
	contributorIds: { string }?
): (boolean, string)
	if not ShelterLogic.IsHost(state, actorPlayerKey) then
		return false, "Only the shelter host can perform structural upgrades"
	end
	local upgradeDef, nextLevel, err = ShelterLogic.GetUpgradeNextLevelSpec(state, upgradeId, config)
	if not upgradeDef then
		return false, err or "Invalid upgrade"
	end
	if not ShelterLogic.IsShelterFunctionAvailable(state, "host_controls", matchState) then
		return false, "Shelter management (Living Room) is currently unavailable"
	end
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

	if survivorRegistryLogic and survivorRegistryState then
		local laborCost = ShelterLogic.GetEffectiveUpgradeLaborCost(
			upgradeDef,
			survivorRegistryLogic,
			survivorRegistryState,
			contributorIds,
			config,
			state,
			matchState
		)
		if laborCost > 0 then
			local energyOk, energyMsg = survivorRegistryLogic.CanSpendEnergy(survivorRegistryState, contributorIds or {}, laborCost, "Home")
			if not energyOk then
				return false, energyMsg
			end
		end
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
	matchState: any?,
	survivorRegistryLogic: any?,
	survivorRegistryState: any?,
	contributorIds: { string }?
): (boolean, string)
	local canOk, canMsg = ShelterLogic.CanApplyUpgrade(
		state, inventoryLogic, inventoryState, upgradeId, actorPlayerKey, catalog, config, matchState,
		survivorRegistryLogic, survivorRegistryState, contributorIds
	)
	if not canOk then
		return false, canMsg
	end

	local startOk, startMsg, proj = ShelterLogic.StartConstructionProject(
		state, inventoryLogic, inventoryState, "NamedUpgrade", upgradeId, actorPlayerKey, catalog, config, matchState
	)
	if not startOk or not proj then
		return false, startMsg
	end

	if survivorRegistryLogic and survivorRegistryState then
		local contribOk, contribMsg, completed = ShelterLogic.ContributeProjectLabor(
			state, inventoryLogic, inventoryState, proj.ProjectId, contributorIds or {}, nil,
			catalog, config, matchState, survivorRegistryLogic, survivorRegistryState
		)
		if not contribOk or not completed then
			ShelterLogic.CancelConstructionProject(state, inventoryLogic, inventoryState, proj.ProjectId, actorPlayerKey, survivorRegistryLogic, survivorRegistryState)
			return false, contribMsg
		end
		return true, contribMsg
	else
		-- Legacy 0.3.0 call without SurvivorRegistry: commit immediately
		local accessFilter = ShelterLogic.MakeContainerAccessFilter(state, matchState)
		if proj.ReservationId then
			local comOk, comMsg = inventoryLogic.CommitReservation(inventoryState, proj.ReservationId, catalog, accessFilter)
			if not comOk then
				ShelterLogic.CancelConstructionProject(state, inventoryLogic, inventoryState, proj.ProjectId, actorPlayerKey)
				return false, comMsg
			end
			proj.ReservationId = nil
		end
		proj.CompletedLabor = proj.TotalLabor
		proj.Status = "Completed"
		return true, applyCompletedProjectEffect(state, inventoryLogic, inventoryState, proj, config)
	end
end

-- Shelter Maintenance (restores Damaged/Unusable rooms while preserving Level; Mechanic saves wood on Damaged)
function ShelterLogic.ApplyRoomMaintenance(
	state: ShelterState,
	inventoryLogic: any,
	inventoryState: any,
	roomId: string,
	actorPlayerKey: string,
	catalog: any,
	config: any,
	matchState: any?,
	survivorRegistryLogic: any,
	survivorRegistryState: any,
	contributorIds: { string }
): (boolean, string)
	local room = state.Rooms[roomId]
	if not room then
		return false, "Unknown room"
	end
	if not room.IsUnlocked then
		return false, room.DisplayName .. " is locked"
	end
	if room.Condition == "Intact" then
		return false, room.DisplayName .. " is already intact"
	end

	local laborCost = config.Shelter.MaintenanceLaborCost or 1
	local energyOk, energyMsg = survivorRegistryLogic.CanSpendEnergy(survivorRegistryState, contributorIds, laborCost, "Home")
	if not energyOk then
		return false, energyMsg
	end

	local baseReqs = ShelterLogic.GetRoomRepairRequirements(state, roomId, config) or {}
	local reqsToUse = baseReqs
	if room.Condition == "Damaged" and config.Professions then
		for profId, profDef in pairs(config.Professions) do
			if profDef.MaintenanceSavesMaterialOnDamaged and survivorRegistryLogic.ContributorsHaveProfession(survivorRegistryState, contributorIds, profId) then
				reqsToUse = {}
				for _, r in ipairs(baseReqs) do
					if r.Reusable then
						table.insert(reqsToUse, r)
					end
				end
				break
			end
		end
	end

	local accessFilter = ShelterLogic.MakeContainerAccessFilter(state, matchState)
	if #reqsToUse > 0 then
		local resOk, resMsg, resId = inventoryLogic.ReserveResources(inventoryState, "Repair " .. room.DisplayName, reqsToUse, catalog, accessFilter)
		if not resOk or not resId then
			return false, resMsg
		end
		local comOk, comMsg = inventoryLogic.CommitReservation(inventoryState, resId, catalog, accessFilter)
		if not comOk then
			inventoryLogic.ReleaseReservation(inventoryState, resId)
			return false, comMsg
		end
	end

	local spendOk, spendMsg = survivorRegistryLogic.SpendEnergy(survivorRegistryState, contributorIds, laborCost, "ShelterMaintenance", roomId, "Home")
	if not spendOk then
		return false, spendMsg
	end
	room.Condition = "Intact"
	return true, string.format("Repaired %s to Intact (Level %d preserved, %dE spent)!", room.DisplayName, room.Level, laborCost)
end

return ShelterLogic
