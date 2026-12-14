--!strict
--[[
	GameManager.server.luau
	Server-authoritative game loop for Version 0.3.0 (Shelter Management).
	Integrates ShelterLogic (room states, exposure, container gating, occupancy,
	host authority, upgrades, and maintenance) with InventoryLogic, SurvivalLogic,
	MatchStateLogic, rate limiting, and server-side security validation.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ItemCatalog = require(Shared:WaitForChild("ItemCatalog"))
local InventoryLogic = require(Shared:WaitForChild("InventoryLogic"))
local ShelterLogic = require(Shared:WaitForChild("ShelterLogic"))
local SurvivalLogic = require(Shared:WaitForChild("SurvivalLogic"))
local MatchStateLogic = require(Shared:WaitForChild("MatchStateLogic"))

local WorldBuilder = require(script.Parent:WaitForChild("WorldBuilder"))

-- Create RemoteEvents folder
local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
if not remotesFolder then
	remotesFolder = Instance.new("Folder")
	remotesFolder.Name = "Remotes"
	remotesFolder.Parent = ReplicatedStorage
end

local function getOrCreateRemote(name: string): RemoteEvent
	local existing = remotesFolder:FindFirstChild(name)
	if existing and existing:IsA("RemoteEvent") then
		return existing
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = remotesFolder
	return remote
end

local StateSyncRemote = getOrCreateRemote("StateSync")
local NotificationRemote = getOrCreateRemote("Notification")
local RequestConsumeRemote = getOrCreateRemote("RequestConsume")
local RequestRestartRemote = getOrCreateRemote("RequestRestart")
local RequestDevActionRemote = getOrCreateRemote("RequestDevAction")
local RequestInventoryActionRemote = getOrCreateRemote("RequestInventoryAction")
local RequestShelterActionRemote = getOrCreateRemote("RequestShelterAction")
local ContainerOpenedRemote = getOrCreateRemote("ContainerOpened")

-- Authoritative State
local world = WorldBuilder.BuildAll()
local matchState = MatchStateLogic.New(Config, Config.DefaultDevFastMode)
local inventoryState = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
local shelterState = ShelterLogic.New(Config)
local survivors: { [string]: SurvivalLogic.SurvivorState } = {}
local playerJoinOrder: { string } = {}
local rateLimitTimestamps: { [string]: number } = {}

local function getPlayerKey(player: Player): string
	return tostring(player.UserId)
end

-- Per-player remote rate limiter (Section 15)
local function checkRateLimit(player: Player, channel: string): boolean
	local now = os.clock()
	local k = getPlayerKey(player) .. ":" .. channel
	local last = rateLimitTimestamps[k] or 0
	if now - last < Config.Security.RemoteRateLimitSeconds then
		return false
	end
	rateLimitTimestamps[k] = now
	return true
end

-- Server-side dev authorization check
local function isAuthorizedDev(player: Player): boolean
	if RunService:IsStudio() and Config.Security.AllowDevActionsInStudio then
		return true
	end
	if game.CreatorId ~= 0 and player.UserId == game.CreatorId then
		return true
	end
	for _, allowedId in ipairs(Config.Security.AuthorizedDevUserIds) do
		if player.UserId == allowedId then
			return true
		end
	end
	return false
end

local function isPlayerAliveAndActive(player: Player): boolean
	local survivor = survivors[getPlayerKey(player)]
	if not survivor or not survivor.IsAlive then
		return false
	end
	local character = player.Character
	if not character then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	return true
end

local function notifyPlayer(player: Player, message: string, level: string?)
	NotificationRemote:FireClient(player, {
		Message = message,
		Level = level or "Info",
	})
end

local function notifyAll(message: string, level: string?)
	NotificationRemote:FireAllClients({
		Message = message,
		Level = level or "Info",
	})
end

local function isInShelterPhase(): boolean
	return matchState.Phase == Config.Phases.Day
		or matchState.Phase == Config.Phases.Sunset
		or matchState.Phase == Config.Phases.Night
end

local function getContainerAccessFilter(): (string) -> boolean
	return ShelterLogic.MakeContainerAccessFilter(shelterState, matchState)
end

local function applyLightingForPhase(phase: string)
	if phase == Config.Phases.DayZero then
		Lighting.ClockTime = 14.5
		Lighting.Brightness = 2.0
		Lighting.Ambient = Color3.fromRGB(115, 118, 122)
		Lighting.OutdoorAmbient = Color3.fromRGB(130, 132, 136)
	elseif phase == Config.Phases.Day then
		Lighting.ClockTime = 11.5
		Lighting.Brightness = 1.9
		Lighting.Ambient = Color3.fromRGB(110, 112, 116)
		Lighting.OutdoorAmbient = Color3.fromRGB(135, 138, 142)
	elseif phase == Config.Phases.Sunset then
		Lighting.ClockTime = 17.8
		Lighting.Brightness = 1.2
		Lighting.Ambient = Color3.fromRGB(95, 72, 62)
		Lighting.OutdoorAmbient = Color3.fromRGB(130, 82, 58)
	elseif phase == Config.Phases.Night then
		Lighting.ClockTime = 1.0
		Lighting.Brightness = 0.25
		Lighting.Ambient = Color3.fromRGB(22, 24, 34)
		Lighting.OutdoorAmbient = Color3.fromRGB(16, 18, 28)
	elseif phase == Config.Phases.MatchEnd then
		if matchState.Outcome == "Victory" then
			Lighting.ClockTime = 6.5
			Lighting.Brightness = 1.8
			Lighting.Ambient = Color3.fromRGB(115, 110, 105)
			Lighting.OutdoorAmbient = Color3.fromRGB(145, 135, 120)
		else
			Lighting.ClockTime = 0.5
			Lighting.Brightness = 0.2
			Lighting.Ambient = Color3.fromRGB(40, 16, 18)
			Lighting.OutdoorAmbient = Color3.fromRGB(30, 12, 14)
		end
	end
end

local function syncWindowVisuals()
	for windowId, rig in pairs(world.Windows) do
		local winInfo = matchState.Windows[windowId]
		if winInfo then
			WorldBuilder.ApplyWindowVisual(rig, winInfo.State)
		end
	end
end

local function syncShelterVisuals()
	local blockedRoom = shelterState.Rooms.blocked_room
	if blockedRoom then
		WorldBuilder.ApplyBlockedRoomVisual(world, blockedRoom.IsUnlocked)
	end
	for containerId, rig in pairs(world.Containers) do
		local container = inventoryState.Containers[containerId]
		if container then
			local accessible = ShelterLogic.IsContainerAccessible(shelterState, containerId, matchState)
			WorldBuilder.UpdateContainerVisual(rig, container.Capacity, accessible)
		end
	end
end

local function updateThreatVisuals(elapsedTime: number)
	for windowId, rig in pairs(world.Windows) do
		local isTarget = (matchState.Threat.TargetWindowId == windowId)
		if isTarget and matchState.Threat.Status == "Warning" then
			local pulse = 1.5 + math.abs(math.sin(elapsedTime * 7)) * 3.0
			WorldBuilder.SetSilhouetteVisible(rig, true, pulse)
		elseif isTarget and matchState.Threat.Status == "KnockingBlocked" then
			local pulse = 0.4 + math.abs(math.sin(elapsedTime * 5)) * 0.8
			WorldBuilder.SetSilhouetteVisible(rig, false, pulse)
		elseif isTarget and matchState.Threat.Status == "Breached" then
			WorldBuilder.SetSilhouetteVisible(rig, true, 5.0)
		else
			WorldBuilder.SetSilhouetteVisible(rig, false, 0)
		end
	end
end

local function updateSoloCompanionVisibility()
	local isSolo = #Players:GetPlayers() <= 1
	for _, descendant in ipairs(world.SoloCompanionModel:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant.Transparency = if isSolo then 0 else 1
			descendant.CanCollide = isSolo
		elseif descendant:IsA("BillboardGui") then
			descendant.Enabled = isSolo
		end
	end
end

local function applySurvivorToHumanoid(player: Player, survivor: SurvivalLogic.SurvivorState)
	local character = player.Character
	if not character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	humanoid.MaxHealth = survivor.MaxHealth
	if survivor.IsAlive then
		humanoid.Health = math.clamp(survivor.Health, 1, survivor.MaxHealth)
		local staminaRatio = survivor.MaxStamina / Config.Survival.BaseMaxStamina
		humanoid.WalkSpeed = if staminaRatio < 1 then 12 else 16
	else
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
		humanoid.Health = 0
	end
end

local function getPlayerRootPart(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if rootPart and rootPart:IsA("BasePart") then
		return rootPart
	end
	return nil
end

local function isWithinDistance(player: Player, targetPosition: Vector3, maxDist: number): boolean
	local rootPart = getPlayerRootPart(player)
	if not rootPart then
		return false
	end
	return (rootPart.Position - targetPosition).Magnitude <= maxDist
end

-- Unified container access validation (Section 10 & Section 15)
local function validateContainerAccess(
	player: Player,
	containerId: string,
	requireProximity: boolean
): (boolean, string)
	if not isInShelterPhase() then
		return false, "Containers are available once you arrive at the shelter."
	end
	if not isPlayerAliveAndActive(player) then
		return false, "Dead survivors cannot access shelter storage."
	end
	local accessible, reason = ShelterLogic.IsContainerAccessible(shelterState, containerId, matchState)
	if not accessible then
		return false, "Container inaccessible: " .. reason
	end
	if requireProximity then
		local rig = world.Containers[containerId]
		if not rig or not isWithinDistance(player, rig.Part.Position, Config.World.MaxInteractDistance) then
			return false, "Move closer to " .. (if rig then rig.DisplayName else containerId)
		end
	end
	return true, "OK"
end

local function teleportPlayerToCurrentArea(player: Player, index: number)
	local rootPart = getPlayerRootPart(player)
	if not rootPart then
		return
	end
	local spawnList = if matchState.Phase == Config.Phases.DayZero
		then world.SupermarketSpawns
		else world.ShelterSpawns
	local spawnIndex = ((index - 1) % #spawnList) + 1
	rootPart.CFrame = spawnList[spawnIndex]
end

local function teleportAllPlayersToCurrentArea()
	for i, player in ipairs(Players:GetPlayers()) do
		teleportPlayerToCurrentArea(player, i)
	end
end

local function serializeEntry(entry: InventoryLogic.ItemStack, containerId: string?)
	local def = ItemCatalog.Get(entry.ItemId)
	local reservedQty = if containerId
		then InventoryLogic.GetReservedQuantityForEntry(inventoryState, containerId, entry.EntryId)
		else 0
	return {
		EntryId = entry.EntryId,
		ItemId = entry.ItemId,
		DisplayName = if def then def.DisplayName else entry.ItemId,
		Category = if def then def.Category else "Unknown",
		Quantity = entry.Quantity,
		ReservedQty = reservedQty,
		AvailableQty = math.max(0, entry.Quantity - reservedQty),
		TopPortions = entry.TopPortions,
		UnitsPerItem = if def then def.ResourceUnits else 1,
		TotalUnits = InventoryLogic.GetEntryTotalUnits(entry, ItemCatalog),
		StackLimit = if def then def.StackLimit else 1,
		TradeValue = if def then def.TradeValue else 0,
		ConsumableKind = if def and def.Consumption then def.Consumption.Kind else nil,
		Tags = if def then def.Tags else {},
	}
end

local function buildShelterPayloadForPlayer(player: Player)
	local key = getPlayerKey(player)
	local humanCount = #Players:GetPlayers()
	local currentNpcCount = if humanCount <= 1 then 1 else 0 -- Solo companion placeholder
	local occupancy = ShelterLogic.GetOccupancySummary(shelterState, humanCount, currentNpcCount, Config, matchState)

	local hostName = "None"
	if shelterState.HostPlayerKey then
		for _, p in ipairs(Players:GetPlayers()) do
			if getPlayerKey(p) == shelterState.HostPlayerKey then
				hostName = p.Name
				break
			end
		end
	end

	local roomsList = {}
	for _, roomId in ipairs(shelterState.RoomOrder) do
		local room = shelterState.Rooms[roomId]
		if room then
			local isAvail, unavailReason = ShelterLogic.IsRoomFunctionallyAvailable(shelterState, roomId, matchState)
			table.insert(roomsList, {
				Id = room.Id,
				RoomType = room.RoomType,
				DisplayName = room.DisplayName,
				IsUnlocked = room.IsUnlocked,
				Condition = room.Condition,
				IsExposed = ShelterLogic.IsRoomExposed(shelterState, roomId, matchState),
				IsAvailable = isAvail,
				UnavailableReason = if isAvail then "" else unavailReason,
				ContainerIds = room.ContainerIds,
				Functions = room.Functions,
				RepairRequirements = ShelterLogic.GetRoomRepairRequirements(shelterState, roomId, Config),
			})
		end
	end

	local upgradesList = {}
	local upgradeIds = {}
	for uid in pairs(Config.Shelter.Upgrades) do
		table.insert(upgradeIds, uid)
	end
	table.sort(upgradeIds)

	for _, uid in ipairs(upgradeIds) do
		local def = Config.Shelter.Upgrades[uid]
		local currentLevel = shelterState.UpgradeLevels[uid] or 0
		local nextLevel = currentLevel + 1
		local nextReqs = if def.Levels and def.Levels[nextLevel] then def.Levels[nextLevel].Requirements else nil
		local canOk, statusReason = ShelterLogic.CanApplyUpgrade(
			shelterState,
			InventoryLogic,
			inventoryState,
			uid,
			key,
			ItemCatalog,
			Config,
			matchState
		)
		table.insert(upgradesList, {
			Id = def.Id,
			DisplayName = def.DisplayName,
			Description = def.Description,
			TargetRoomId = def.TargetRoomId,
			TargetContainerId = def.TargetContainerId,
			CurrentLevel = currentLevel,
			MaxLevel = def.MaxLevel,
			NextRequirements = nextReqs,
			CanApply = canOk,
			StatusReason = statusReason,
		})
	end

	return {
		ShelterId = shelterState.ShelterId,
		DisplayName = shelterState.DisplayName,
		HostPlayerKey = shelterState.HostPlayerKey,
		HostName = hostName,
		IsHost = ShelterLogic.IsHost(shelterState, key),
		Occupancy = occupancy,
		Rooms = roomsList,
		Upgrades = upgradesList,
	}
end

local function buildStatePayloadForPlayer(player: Player)
	local key = getPlayerKey(player)
	local bp = InventoryLogic.EnsurePlayer(inventoryState, key)
	local survivor = survivors[key]
	if not survivor then
		survivor = SurvivalLogic.NewSurvivor(Config.Survival)
		survivors[key] = survivor
	end

	local accessFilter = getContainerAccessFilter()

	local bpEntries = {}
	for _, entry in ipairs(bp.Entries) do
		table.insert(bpEntries, serializeEntry(entry, nil))
	end

	local containersList = {}
	for _, containerId in ipairs(inventoryState.ContainerOrder) do
		local container = inventoryState.Containers[containerId]
		if container then
			local cEntries = {}
			for _, entry in ipairs(container.Entries) do
				table.insert(cEntries, serializeEntry(entry, containerId))
			end
			local accessible, accReason = ShelterLogic.IsContainerAccessible(shelterState, containerId, matchState)
			table.insert(containersList, {
				Id = container.Id,
				DisplayName = container.DisplayName,
				RoomId = container.RoomId,
				Capacity = container.Capacity,
				UsedSlots = InventoryLogic.GetContainerUsedSlots(inventoryState, containerId, ItemCatalog),
				AllowedCategories = container.AllowedCategories,
				IsAccessible = accessible,
				InaccessibleReason = if accessible then "" else accReason,
				Entries = cEntries,
			})
		end
	end

	local reservationsList = {}
	for _, res in pairs(inventoryState.Reservations) do
		table.insert(reservationsList, {
			ReservationId = res.ReservationId,
			Label = res.Label,
			Allocations = res.Allocations,
		})
	end
	table.sort(reservationsList, function(a, b)
		return a.ReservationId < b.ReservationId
	end)

	local nearbyPlayers = {}
	local myRoot = getPlayerRootPart(player)
	if myRoot then
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= player and isPlayerAliveAndActive(other) then
				local otherRoot = getPlayerRootPart(other)
				if otherRoot and (otherRoot.Position - myRoot.Position).Magnitude <= Config.Security.MaxPlayerTransferDistance then
					table.insert(nearbyPlayers, {
						UserId = other.UserId,
						Name = other.Name,
					})
				end
			end
		end
	end

	local windowsSummary = {}
	for id, win in pairs(matchState.Windows) do
		windowsSummary[id] = {
			Id = win.Id,
			RoomName = win.RoomName,
			State = win.State,
		}
	end

	local overview = InventoryLogic.GetShelterOverview(inventoryState, ItemCatalog, accessFilter)

	return {
		Phase = matchState.Phase,
		DayNumber = matchState.DayNumber,
		PhaseTimeRemaining = math.ceil(matchState.PhaseTimeRemaining),
		PhaseTotalDuration = matchState.PhaseTotalDuration,
		DevFastMode = matchState.DevFastMode,
		IsDevAuthorized = isAuthorizedDev(player),
		Backpack = {
			Capacity = bp.Capacity,
			UsedSlots = InventoryLogic.GetBackpackUsedSlots(inventoryState, key, ItemCatalog),
			Entries = bpEntries,
		},
		Containers = containersList,
		ShelterOverview = overview,
		ShelterStock = overview.AccessibleByCategory,
		Shelter = buildShelterPayloadForPlayer(player),
		Reservations = reservationsList,
		NearbyPlayers = nearbyPlayers,
		Survivor = survivor,
		Windows = windowsSummary,
		ExposedRooms = MatchStateLogic.GetExposedRooms(matchState),
		Threat = matchState.Threat,
		Outcome = matchState.Outcome,
		OutcomeReason = matchState.OutcomeReason,
		PlayerCount = #Players:GetPlayers(),
	}
end

local function broadcastState()
	for _, player in ipairs(Players:GetPlayers()) do
		StateSyncRemote:FireClient(player, buildStatePayloadForPlayer(player))
	end
end

local function bindDroppedItemPrompt(part: BasePart, prompt: ProximityPrompt, dropId: string)
	prompt.Triggered:Connect(function(player: Player)
		if matchState.Phase == Config.Phases.MatchEnd or not isPlayerAliveAndActive(player) then
			return
		end
		if not isWithinDistance(player, part.Position, Config.World.MaxPickupDistance) then
			return
		end
		local ok, msg = InventoryLogic.PickupDroppedItem(inventoryState, getPlayerKey(player), dropId, ItemCatalog)
		if ok then
			part:Destroy()
			notifyPlayer(player, msg, "Success")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	end)
end

local function bindPickupPrompts()
	for _, itemPart in ipairs(world.PickupsFolder:GetChildren()) do
		if itemPart:IsA("BasePart") then
			local prompt = itemPart:FindFirstChild("CollectPrompt")
			if prompt and prompt:IsA("ProximityPrompt") then
				prompt.Triggered:Connect(function(player: Player)
					if matchState.Phase ~= Config.Phases.DayZero then
						notifyPlayer(player, "Collection phase has already ended.", "Warning")
						return
					end
					if not isPlayerAliveAndActive(player) then
						return
					end
					if not isWithinDistance(player, itemPart.Position, Config.World.MaxPickupDistance) then
						return
					end
					local ok, msg = InventoryLogic.TryPickupWorldItem(
						inventoryState,
						getPlayerKey(player),
						tostring(itemPart:GetAttribute("PickupId") or ""),
						tostring(itemPart:GetAttribute("ItemId") or ""),
						1,
						ItemCatalog
					)
					if ok then
						itemPart:Destroy()
						notifyPlayer(player, msg, "Success")
						broadcastState()
					else
						notifyPlayer(player, msg, "Warning")
					end
				end)
			end
		end
	end
end

local function resolveDailyBoundaryForAll(isSimulated: boolean)
	local anyAlive = false
	local totalPlayers = 0

	for _, player in ipairs(Players:GetPlayers()) do
		totalPlayers += 1
		local survivor = survivors[getPlayerKey(player)]
		if survivor then
			local summary = SurvivalLogic.ResolveDayBoundary(survivor, Config.Survival)
			applySurvivorToHumanoid(player, survivor)
			if summary.Died then
				notifyPlayer(player, "You perished: " .. (summary.DeathReason or "Neglect"), "Danger")
			elseif summary.MissedFood or summary.MissedWater then
				local parts = {}
				if summary.MissedFood then
					table.insert(parts, "Missed Food (-30% Max HP)")
				end
				if summary.MissedWater then
					table.insert(parts, "Missed Water (-40% Max Stamina)")
				end
				notifyPlayer(player, "Daily ration check: " .. table.concat(parts, ", "), "Warning")
			else
				notifyPlayer(player, "Daily ration check passed! You are fed and hydrated.", "Success")
			end
			if survivor.IsAlive then
				anyAlive = true
			end
		end
	end

	if totalPlayers > 0 and not anyAlive and matchState.Phase ~= Config.Phases.MatchEnd then
		local reason = if isSimulated
			then "All survivors perished during daily survival check (2 consecutive missed days)."
			else "All survivors perished from lack of food or water."
		MatchStateLogic.EndMatch(matchState, "Defeat", reason, Config)
		applyLightingForPhase(Config.Phases.MatchEnd)
		notifyAll(reason, "Danger")
	end
	broadcastState()
end

local function restartMatch(initiatedBy: Player?)
	MatchStateLogic.Reset(matchState, Config)
	InventoryLogic.Reset(inventoryState)
	ShelterLogic.Reset(shelterState, Config)
	world.DroppedItemsFolder:ClearAllChildren()

	for _, player in ipairs(Players:GetPlayers()) do
		local key = getPlayerKey(player)
		local survivor = survivors[key]
		if not survivor then
			survivor = SurvivalLogic.NewSurvivor(Config.Survival)
			survivors[key] = survivor
		else
			SurvivalLogic.ResetSurvivor(survivor, Config.Survival)
		end
		if
			not player.Character
			or (
				player.Character:FindFirstChildOfClass("Humanoid")
				and (player.Character:FindFirstChildOfClass("Humanoid") :: Humanoid).Health <= 0
			)
		then
			player:LoadCharacter()
		end
		applySurvivorToHumanoid(player, survivor)
	end

	local smOrigin = Vector3.new(
		Config.World.SupermarketOrigin.X,
		Config.World.SupermarketOrigin.Y,
		Config.World.SupermarketOrigin.Z
	)
	WorldBuilder.SpawnSupermarketPickups(world.PickupsFolder, smOrigin)
	bindPickupPrompts()
	syncWindowVisuals()
	syncShelterVisuals()
	updateThreatVisuals(0)
	applyLightingForPhase(matchState.Phase)
	teleportAllPlayersToCurrentArea()

	local who = if initiatedBy then initiatedBy.Name else "Server"
	notifyAll("Match restarted by " .. who .. "! Day 0 Supermarket collection begins.", "Info")
	broadcastState()
end

-- Bind Shelter Container ProximityPrompts (enforces room availability + proximity)
for containerId, rig in pairs(world.Containers) do
	rig.Prompt.Triggered:Connect(function(player: Player)
		local ok, reason = validateContainerAccess(player, containerId, true)
		if not ok then
			notifyPlayer(player, reason, "Warning")
			return
		end
		ContainerOpenedRemote:FireClient(player, containerId)
		notifyPlayer(player, "Opened " .. rig.DisplayName .. " in Storage Panel.", "Info")
		broadcastState()
	end)
end

-- Bind Shelter Window Prompts
for windowId, rig in pairs(world.Windows) do
	rig.Prompt.Triggered:Connect(function(player: Player)
		if not isPlayerAliveAndActive(player) then
			return
		end
		if not isWithinDistance(player, rig.GlassPart.Position, Config.World.MaxInteractDistance) then
			return
		end
		local ok, msg = MatchStateLogic.InteractWindow(matchState, windowId)
		if ok then
			syncWindowVisuals()
			syncShelterVisuals()
			notifyAll(player.Name .. ": " .. msg, "Info")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	end)
end

-- Helper to apply Food/Water consumption from a specific entry (Section 15: validates proximity & room availability)
local function consumeSpecificEntry(
	player: Player,
	sourceKind: "Backpack" | "Container",
	sourceId: string,
	entryId: string,
	expectedKind: "Food" | "Water",
	requireContainerProximity: boolean
)
	if not isInShelterPhase() then
		notifyPlayer(player, "You can consume rations after arriving at the shelter.", "Warning")
		return
	end
	if not isPlayerAliveAndActive(player) then
		return
	end

	local key = getPlayerKey(player)
	local survivor = survivors[key]
	if not survivor then
		return
	end

	if expectedKind == "Food" and survivor.FoodConsumedToday >= Config.Survival.DailyFoodRequirement then
		notifyPlayer(player, "You already ate today's food ration.", "Info")
		return
	end
	if expectedKind == "Water" and survivor.WaterConsumedToday >= Config.Survival.DailyWaterRequirement then
		notifyPlayer(player, "You already drank today's water ration.", "Info")
		return
	end

	if sourceKind == "Backpack" then
		if sourceId ~= key then
			return
		end
	else
		local accOk, accMsg = validateContainerAccess(player, sourceId, requireContainerProximity)
		if not accOk then
			notifyPlayer(player, accMsg, "Warning")
			return
		end
	end

	local okConsume, consumeMsg = InventoryLogic.ConsumeItemPortion(
		inventoryState,
		sourceKind,
		sourceId,
		entryId,
		expectedKind,
		ItemCatalog
	)
	if not okConsume then
		notifyPlayer(player, consumeMsg, "Warning")
		return
	end

	local survOk, survMsg
	if expectedKind == "Food" then
		survOk, survMsg = SurvivalLogic.ConsumeFood(survivor, Config.Survival)
	else
		survOk, survMsg = SurvivalLogic.ConsumeWater(survivor, Config.Survival)
	end
	applySurvivorToHumanoid(player, survivor)
	notifyPlayer(player, consumeMsg .. " — " .. survMsg, if survOk then "Success" else "Warning")
	broadcastState()
end

-- Quick Manual Consumption Remote (respects Kitchen/rationing availability & accessible containers)
RequestConsumeRemote.OnServerEvent:Connect(function(player: Player, category: unknown)
	if not checkRateLimit(player, "Consume") then
		return
	end
	if category ~= "Food" and category ~= "Water" then
		return
	end
	if not isInShelterPhase() then
		notifyPlayer(player, "You can consume rations after arriving at the shelter.", "Warning")
		return
	end
	if not ShelterLogic.IsShelterFunctionAvailable(shelterState, "rationing", matchState) then
		notifyPlayer(player, "Kitchen rationing is currently unavailable.", "Warning")
		return
	end
	local containerId, entryId = InventoryLogic.FindConsumableInShelter(
		inventoryState,
		category,
		ItemCatalog,
		getContainerAccessFilter()
	)
	if not containerId or not entryId then
		notifyPlayer(player, "No accessible " .. category .. " in shelter containers.", "Warning")
		return
	end
	-- Quick HUD button validates room & container availability (proximity checked on direct container consume)
	consumeSpecificEntry(player, "Container", containerId, entryId, category, false)
end)

-- Unified Validated Inventory Action Remote (Section 15: dev-only reservation debug, room-gated containers, rate limited)
RequestInventoryActionRemote.OnServerEvent:Connect(function(player: Player, payload: unknown)
	if not checkRateLimit(player, "Inventory") then
		return
	end
	if typeof(payload) ~= "table" or matchState.Phase == Config.Phases.MatchEnd then
		return
	end
	if not isPlayerAliveAndActive(player) then
		notifyPlayer(player, "Dead survivors cannot modify inventory.", "Warning")
		return
	end

	local action = (payload :: any).Action
	if typeof(action) ~= "string" then
		return
	end
	local key = getPlayerKey(player)

	if action == "Drop" then
		local entryId = (payload :: any).EntryId
		local qty = (payload :: any).Quantity
		if typeof(entryId) ~= "string" or typeof(qty) ~= "number" then
			return
		end
		local rootPart = getPlayerRootPart(player)
		if not rootPart then
			return
		end
		local ok, msg, dropped = InventoryLogic.DropFromBackpack(inventoryState, key, entryId, qty, ItemCatalog)
		if ok and dropped then
			local dropPos = rootPart.Position + rootPart.CFrame.LookVector * Config.Security.MaxDropOffset
			dropPos = Vector3.new(dropPos.X, math.max(2.0, rootPart.Position.Y - 1.5), dropPos.Z)
			local part, prompt = WorldBuilder.SpawnDroppedItem(
				world.DroppedItemsFolder,
				dropped.DropId,
				dropped.ItemId,
				dropped.Quantity,
				dropped.TopPortions,
				dropPos
			)
			if part and prompt then
				bindDroppedItemPrompt(part, prompt, dropped.DropId)
			end
			notifyPlayer(player, msg, "Info")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	elseif action == "Deposit" then
		local cid = (payload :: any).ContainerId
		local eid = (payload :: any).EntryId
		local qty = (payload :: any).Quantity
		if typeof(cid) ~= "string" or typeof(eid) ~= "string" or typeof(qty) ~= "number" then
			return
		end
		local accOk, accMsg = validateContainerAccess(player, cid, false)
		if not accOk then
			notifyPlayer(player, accMsg, "Warning")
			return
		end
		local ok, msg = InventoryLogic.TransferBackpackToContainer(inventoryState, key, cid, eid, qty, ItemCatalog)
		notifyPlayer(player, msg, if ok then "Success" else "Warning")
		if ok then
			broadcastState()
		end
	elseif action == "DepositAll" then
		local cid = (payload :: any).ContainerId
		if typeof(cid) ~= "string" then
			return
		end
		local accOk, accMsg = validateContainerAccess(player, cid, false)
		if not accOk then
			notifyPlayer(player, accMsg, "Warning")
			return
		end
		local deposited, _, msg = InventoryLogic.DepositAllBackpackToContainer(inventoryState, key, cid, ItemCatalog)
		notifyPlayer(player, msg, if deposited > 0 then "Success" else "Warning")
		if deposited > 0 then
			broadcastState()
		end
	elseif action == "Withdraw" then
		local cid = (payload :: any).ContainerId
		local eid = (payload :: any).EntryId
		local qty = (payload :: any).Quantity
		if typeof(cid) ~= "string" or typeof(eid) ~= "string" or typeof(qty) ~= "number" then
			return
		end
		local accOk, accMsg = validateContainerAccess(player, cid, false)
		if not accOk then
			notifyPlayer(player, accMsg, "Warning")
			return
		end
		local ok, msg = InventoryLogic.TransferContainerToBackpack(inventoryState, key, cid, eid, qty, ItemCatalog)
		notifyPlayer(player, msg, if ok then "Success" else "Warning")
		if ok then
			broadcastState()
		end
	elseif action == "TransferContainer" then
		local fid = (payload :: any).FromContainerId
		local tid = (payload :: any).ToContainerId
		local eid = (payload :: any).EntryId
		local qty = (payload :: any).Quantity
		if
			typeof(fid) ~= "string"
			or typeof(tid) ~= "string"
			or typeof(eid) ~= "string"
			or typeof(qty) ~= "number"
		then
			return
		end
		local fOk, fMsg = validateContainerAccess(player, fid, false)
		if not fOk then
			notifyPlayer(player, fMsg, "Warning")
			return
		end
		local tOk, tMsg = validateContainerAccess(player, tid, false)
		if not tOk then
			notifyPlayer(player, tMsg, "Warning")
			return
		end
		local ok, msg = InventoryLogic.TransferContainerToContainer(inventoryState, fid, tid, eid, qty, ItemCatalog)
		notifyPlayer(player, msg, if ok then "Success" else "Warning")
		if ok then
			broadcastState()
		end
	elseif action == "TransferPlayer" then
		local tuid = (payload :: any).TargetUserId
		local eid = (payload :: any).EntryId
		local qty = (payload :: any).Quantity
		if typeof(tuid) ~= "number" or typeof(eid) ~= "string" or typeof(qty) ~= "number" then
			return
		end
		local targetPlayer = Players:GetPlayerByUserId(tuid)
		if not targetPlayer or targetPlayer == player or not isPlayerAliveAndActive(targetPlayer) then
			notifyPlayer(player, "Target player unavailable.", "Warning")
			return
		end
		local targetRoot = getPlayerRootPart(targetPlayer)
		if not targetRoot or not isWithinDistance(player, targetRoot.Position, Config.Security.MaxPlayerTransferDistance) then
			notifyPlayer(player, "Target player is too far away.", "Warning")
			return
		end
		local ok, msg = InventoryLogic.TransferPlayerToPlayer(
			inventoryState,
			key,
			getPlayerKey(targetPlayer),
			eid,
			qty,
			ItemCatalog
		)
		if ok then
			notifyPlayer(player, msg .. " to " .. targetPlayer.Name, "Success")
			notifyPlayer(targetPlayer, player.Name .. " gave you an item.", "Info")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	elseif action == "ConsumeEntry" then
		local sk = (payload :: any).SourceKind
		local sid = (payload :: any).SourceId
		local eid = (payload :: any).EntryId
		local ek = (payload :: any).ExpectedKind
		if
			(sk ~= "Backpack" and sk ~= "Container")
			or typeof(sid) ~= "string"
			or typeof(eid) ~= "string"
			or (ek ~= "Food" and ek ~= "Water")
		then
			return
		end
		-- Enforce container proximity and room availability for direct container consumption (Section 15)
		consumeSpecificEntry(player, sk, sid, eid, ek, true)
	elseif action == "ReserveMaterialsTest" or action == "ReleaseReservation" or action == "CommitReservation" then
		-- Section 15 Security Fix: debug reservation operations strictly restricted to authorized devs
		if not isAuthorizedDev(player) then
			notifyPlayer(player, "Unauthorized: debug reservation actions require developer authorization.", "Warning")
			return
		end
		if action == "ReserveMaterialsTest" then
			if not isInShelterPhase() then
				notifyPlayer(player, "Reservations apply to shelter storage containers.", "Warning")
				return
			end
			local label = tostring((payload :: any).Label or "Dev Test Task")
			local rawReqs = (payload :: any).Requirements
			if typeof(rawReqs) ~= "table" or #rawReqs == 0 then
				return
			end
			local validatedReqs: { InventoryLogic.ReservationRequirement } = {}
			for _, r in ipairs(rawReqs) do
				if typeof(r) == "table" and typeof(r.Quantity) == "number" then
					table.insert(validatedReqs, {
						ItemId = if typeof(r.ItemId) == "string" then r.ItemId else nil,
						Category = if typeof(r.Category) == "string" then r.Category else nil,
						Tag = if typeof(r.Tag) == "string" then r.Tag else nil,
						Quantity = r.Quantity,
						Reusable = r.Reusable == true,
					})
				end
			end
			if #validatedReqs == 0 then
				return
			end
			local ok, msg = InventoryLogic.ReserveResources(
				inventoryState,
				label,
				validatedReqs,
				ItemCatalog,
				getContainerAccessFilter()
			)
			notifyPlayer(player, msg, if ok then "Success" else "Warning")
			if ok then
				broadcastState()
			end
		elseif action == "ReleaseReservation" then
			local rid = (payload :: any).ReservationId
			if typeof(rid) ~= "string" then
				return
			end
			local ok, msg = InventoryLogic.ReleaseReservation(inventoryState, rid)
			notifyPlayer(player, msg, if ok then "Info" else "Warning")
			if ok then
				broadcastState()
			end
		elseif action == "CommitReservation" then
			local rid = (payload :: any).ReservationId
			if typeof(rid) ~= "string" then
				return
			end
			local ok, msg = InventoryLogic.CommitReservation(
				inventoryState,
				rid,
				ItemCatalog,
				getContainerAccessFilter()
			)
			notifyPlayer(player, msg, if ok then "Success" else "Warning")
			if ok then
				broadcastState()
			end
		end
	end
end)

-- Shelter Management & Upgrades Remote (Version 0.3.0 — server-defined requirements, host-gated)
RequestShelterActionRemote.OnServerEvent:Connect(function(player: Player, payload: unknown)
	if not checkRateLimit(player, "Shelter") then
		return
	end
	if typeof(payload) ~= "table" or matchState.Phase == Config.Phases.MatchEnd then
		return
	end
	if not isPlayerAliveAndActive(player) then
		notifyPlayer(player, "Dead survivors cannot manage the shelter.", "Warning")
		return
	end

	local action = (payload :: any).Action
	if typeof(action) ~= "string" then
		return
	end
	local key = getPlayerKey(player)

	if action == "ApplyUpgrade" then
		if not isInShelterPhase() then
			notifyPlayer(player, "Shelter upgrades are available once inside the shelter.", "Warning")
			return
		end
		local upgradeId = (payload :: any).UpgradeId
		if typeof(upgradeId) ~= "string" then
			return
		end
		local ok, msg = ShelterLogic.ApplyUpgrade(
			shelterState,
			InventoryLogic,
			inventoryState,
			upgradeId,
			key,
			ItemCatalog,
			Config,
			matchState
		)
		if ok then
			syncShelterVisuals()
			notifyAll(player.Name .. ": " .. msg, "Success")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	elseif action == "DevSetRoomCondition" then
		if not isAuthorizedDev(player) then
			notifyPlayer(player, "Unauthorized: room condition simulation is dev-only.", "Warning")
			return
		end
		local roomId = (payload :: any).RoomId
		local condition = (payload :: any).Condition
		if typeof(roomId) ~= "string" or typeof(condition) ~= "string" then
			return
		end
		local ok, msg = ShelterLogic.SetRoomCondition(shelterState, roomId, condition)
		if ok then
			syncShelterVisuals()
			notifyAll("[Dev] " .. msg, "Warning")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	elseif action == "DevUnlockRoom" then
		if not isAuthorizedDev(player) then
			notifyPlayer(player, "Unauthorized: dev room unlock requires developer authorization.", "Warning")
			return
		end
		local roomId = (payload :: any).RoomId
		if typeof(roomId) ~= "string" then
			return
		end
		local ok, msg = ShelterLogic.UnlockRoom(shelterState, roomId)
		if ok then
			syncShelterVisuals()
			notifyAll("[Dev] " .. msg, "Success")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	end
end)

-- Restart Remote (Restricted to MatchEnd or Authorized Dev)
RequestRestartRemote.OnServerEvent:Connect(function(player: Player)
	if not checkRateLimit(player, "Restart") then
		return
	end
	local allowed = isAuthorizedDev(player)
		or (matchState.Phase == Config.Phases.MatchEnd and Config.Security.AllowRestartOnMatchEnd)
	if not allowed then
		notifyPlayer(player, "Match restart is only allowed at Match End or by an authorized developer.", "Warning")
		return
	end
	restartMatch(player)
end)

-- Dev Testing Remote (Server-side authorization required)
RequestDevActionRemote.OnServerEvent:Connect(function(player: Player, action: unknown)
	if not checkRateLimit(player, "Dev") then
		return
	end
	if not isAuthorizedDev(player) then
		notifyPlayer(player, "Unauthorized: developer controls are restricted.", "Warning")
		return
	end
	if typeof(action) ~= "string" then
		return
	end

	if action == "ToggleFastMode" then
		matchState.DevFastMode = not matchState.DevFastMode
		if matchState.Phase ~= Config.Phases.MatchEnd then
			local newDur = MatchStateLogic.GetPhaseDuration(matchState.Phase, matchState.DevFastMode, Config)
			matchState.PhaseTotalDuration = newDur
			matchState.PhaseTimeRemaining = math.min(matchState.PhaseTimeRemaining, newDur)
		end
		notifyAll(
			"Dev Fast Timers " .. (if matchState.DevFastMode then "ENABLED" else "DISABLED") .. " by " .. player.Name,
			"Info"
		)
		broadcastState()
	elseif action == "SkipPhase" then
		if matchState.Phase ~= Config.Phases.MatchEnd then
			matchState.PhaseTimeRemaining = 0.05
			notifyAll(player.Name .. " skipped remaining phase timer (Dev).", "Info")
		end
	elseif action == "SimulateDayBoundary" then
		if isInShelterPhase() then
			resolveDailyBoundaryForAll(true)
		else
			notifyPlayer(player, "Simulate Day End works while inside the shelter.", "Warning")
		end
	end
end)

-- Player lifecycle with Host Assignment & Deterministic Succession
local function onPlayerAdded(player: Player)
	local key = getPlayerKey(player)
	if not table.find(playerJoinOrder, key) then
		table.insert(playerJoinOrder, key)
	end
	ShelterLogic.AssignHostIfNeeded(shelterState, playerJoinOrder)

	InventoryLogic.EnsurePlayer(inventoryState, key)
	if not survivors[key] then
		survivors[key] = SurvivalLogic.NewSurvivor(Config.Survival)
	end

	local function handleCharacter()
		task.wait(0.1)
		local s = survivors[key]
		if s and not s.IsAlive then
			applySurvivorToHumanoid(player, s)
			broadcastState()
			return
		end
		local playerList = Players:GetPlayers()
		local idx = table.find(playerList, player) or 1
		teleportPlayerToCurrentArea(player, idx)
		if s then
			applySurvivorToHumanoid(player, s)
		end
		broadcastState()
	end

	player.CharacterAdded:Connect(handleCharacter)
	if player.Character then
		task.spawn(handleCharacter)
	end

	updateSoloCompanionVisibility()
	task.defer(broadcastState)
end

local function onPlayerRemoving(player: Player)
	local key = getPlayerKey(player)
	local idx = table.find(playerJoinOrder, key)
	if idx then
		table.remove(playerJoinOrder, idx)
	end
	local prevHost = shelterState.HostPlayerKey
	local newHost = ShelterLogic.OnPlayerDisconnected(shelterState, key, playerJoinOrder)
	if prevHost == key and newHost then
		notifyAll("Shelter host disconnected — host authority transferred.", "Info")
	end

	InventoryLogic.RemovePlayer(inventoryState, key)
	survivors[key] = nil
	task.defer(function()
		updateSoloCompanionVisibility()
		broadcastState()
	end)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, p in ipairs(Players:GetPlayers()) do
	onPlayerAdded(p)
end

-- Initial setup
bindPickupPrompts()
syncWindowVisuals()
syncShelterVisuals()
applyLightingForPhase(matchState.Phase)
updateSoloCompanionVisibility()

-- Main authoritative simulation loop
local syncAccumulator = 0
local elapsed = 0

RunService.Heartbeat:Connect(function(dt: number)
	elapsed += dt
	syncAccumulator += dt

	local events = MatchStateLogic.Step(matchState, dt, Config)

	if events.ResolveDailyBoundary then
		resolveDailyBoundaryForAll(false)
	end

	if events.PhaseChangedTo then
		applyLightingForPhase(events.PhaseChangedTo)
		syncShelterVisuals()
		if events.PhaseChangedTo == Config.Phases.Day then
			teleportAllPlayersToCurrentArea()
			notifyAll(
				"DAY 1 — SHELTER: Deposit items [I]/[E], manage rooms & upgrades [H], ration food/water, cover windows!",
				"Info"
			)
		elseif events.PhaseChangedTo == Config.Phases.Sunset then
			notifyAll(
				"SUNSET: Night is approaching! Cover windows and consume daily rations!",
				"Warning"
			)
		elseif events.PhaseChangedTo == Config.Phases.Night then
			notifyAll(
				"NIGHTFALL: Exposed rooms become unusable until covered! Survive until dawn!",
				"Danger"
			)
		end
		broadcastState()
	end

	if events.ThreatEvent then
		if events.ThreatEvent == "WarningStarted" then
			local roomName = matchState.Threat.TargetRoomName or "a"
			notifyAll(
				string.format("WARNING: Knocking and a silhouette at the exposed %s window! Cover it immediately!", roomName),
				"Danger"
			)
		elseif events.ThreatEvent == "KnockingBlocked" then
			local roomName = matchState.Threat.TargetRoomName or "Living Room"
			notifyAll(
				string.format("Something is knocking outside the %s window... Your covering is holding!", roomName),
				"Warning"
			)
		elseif events.ThreatEvent == "Repelled" then
			notifyAll("The knocking fades into the dark. The shelter holds.", "Success")
		elseif events.ThreatEvent == "Breached" then
			notifyAll(matchState.OutcomeReason, "Danger")
		end
		broadcastState()
	end

	if events.MatchEnded then
		applyLightingForPhase(Config.Phases.MatchEnd)
		notifyAll(matchState.OutcomeReason, if events.MatchEnded == "Victory" then "Success" else "Danger")
		broadcastState()
	end

	updateThreatVisuals(elapsed)

	if syncAccumulator >= 0.5 then
		syncAccumulator = 0
		broadcastState()
	end
end)
