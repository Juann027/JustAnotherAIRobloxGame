--!strict
--[[
	GameManager.server.luau
	Server-authoritative game loop for Version 0.1.0 vertical slice.
	Manages 1-4 players, Day Zero supermarket collection, shelter transition,
	shared storage, manual food/water rationing, Day/Sunset/Night phases,
	window safety, the telegraphed nighttime threat, match end, and clean restart.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ItemCatalog = require(Shared:WaitForChild("ItemCatalog"))
local InventoryLogic = require(Shared:WaitForChild("InventoryLogic"))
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

-- Authoritative State
local world = WorldBuilder.BuildAll()
local matchState = MatchStateLogic.New(Config, Config.DefaultDevFastMode)
local inventoryState = InventoryLogic.New(Config.BackpackCapacity, ItemCatalog.Categories)
local survivors: { [string]: SurvivalLogic.SurvivorState } = {}

local function getPlayerKey(player: Player): string
	return tostring(player.UserId)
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
		-- Reflect stamina cap subtly in walk speed so thirst penalty is physically felt
		local staminaRatio = survivor.MaxStamina / Config.Survival.BaseMaxStamina
		humanoid.WalkSpeed = if staminaRatio < 1 then 12 else 16
	else
		humanoid.Health = 0
	end
end

local function teleportPlayerToCurrentArea(player: Player, index: number)
	local character = player.Character
	if not character then
		return
	end
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not rootPart or not rootPart:IsA("BasePart") then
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

local function buildStatePayloadForPlayer(player: Player)
	local key = getPlayerKey(player)
	local backpack = InventoryLogic.EnsurePlayer(inventoryState, key)
	local survivor = survivors[key]
	if not survivor then
		survivor = SurvivalLogic.NewSurvivor(Config.Survival)
		survivors[key] = survivor
	end

	local windowsSummary = {}
	for id, win in pairs(matchState.Windows) do
		windowsSummary[id] = {
			Id = win.Id,
			RoomName = win.RoomName,
			State = win.State,
		}
	end

	return {
		Phase = matchState.Phase,
		DayNumber = matchState.DayNumber,
		PhaseTimeRemaining = math.ceil(matchState.PhaseTimeRemaining),
		PhaseTotalDuration = matchState.PhaseTotalDuration,
		DevFastMode = matchState.DevFastMode,
		Backpack = backpack,
		BackpackCapacity = inventoryState.MaxSlots,
		ShelterStock = inventoryState.ShelterStock,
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

local function isWithinDistance(player: Player, targetPosition: Vector3, maxDist: number): boolean
	local character = player.Character
	if not character then
		return false
	end
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not rootPart or not rootPart:IsA("BasePart") then
		return false
	end
	return (rootPart.Position - targetPosition).Magnitude <= maxDist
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
					local key = getPlayerKey(player)
					local survivor = survivors[key]
					if survivor and not survivor.IsAlive then
						return
					end
					if not isWithinDistance(player, itemPart.Position, Config.World.MaxPickupDistance) then
						return
					end

					local pickupId = tostring(itemPart:GetAttribute("PickupId") or "")
					local itemId = tostring(itemPart:GetAttribute("ItemId") or "")
					local ok, msg = InventoryLogic.TryPickup(inventoryState, key, pickupId, itemId, ItemCatalog)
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
		local key = getPlayerKey(player)
		local survivor = survivors[key]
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
	InventoryLogic.Reset(inventoryState, ItemCatalog.Categories)

	for _, player in ipairs(Players:GetPlayers()) do
		local key = getPlayerKey(player)
		local survivor = survivors[key]
		if not survivor then
			survivor = SurvivalLogic.NewSurvivor(Config.Survival)
			survivors[key] = survivor
		else
			SurvivalLogic.ResetSurvivor(survivor, Config.Survival)
		end
		if not player.Character or (player.Character:FindFirstChildOfClass("Humanoid") and (player.Character:FindFirstChildOfClass("Humanoid") :: Humanoid).Health <= 0) then
			player:LoadCharacter()
		end
		applySurvivorToHumanoid(player, survivor)
	end

	-- Respawn supermarket pickups and reset window/threat visuals
	local smOrigin = Vector3.new(
		Config.World.SupermarketOrigin.X,
		Config.World.SupermarketOrigin.Y,
		Config.World.SupermarketOrigin.Z
	)
	WorldBuilder.SpawnSupermarketPickups(world.PickupsFolder, smOrigin)
	bindPickupPrompts()
	syncWindowVisuals()
	updateThreatVisuals(0)
	applyLightingForPhase(matchState.Phase)
	teleportAllPlayersToCurrentArea()

	local who = if initiatedBy then initiatedBy.Name else "Server"
	notifyAll("Match restarted by " .. who .. "! Day 0 Supermarket collection begins.", "Info")
	broadcastState()
end

-- Bind Shelter Storage Deposit Prompt
world.StoragePrompt.Triggered:Connect(function(player: Player)
	if matchState.Phase == Config.Phases.DayZero or matchState.Phase == Config.Phases.MatchEnd then
		return
	end
	local key = getPlayerKey(player)
	local parentPart = world.StoragePrompt.Parent
	if parentPart and parentPart:IsA("BasePart") then
		if not isWithinDistance(player, parentPart.Position, Config.World.MaxInteractDistance) then
			return
		end
	end

	local count, addedByCat = InventoryLogic.TransferBackpackToShelter(inventoryState, key)
	if count > 0 then
		local summaryParts = {}
		for _, cat in ipairs(ItemCatalog.Categories) do
			local amt = addedByCat[cat]
			if amt and amt > 0 then
				table.insert(summaryParts, string.format("+%d %s", amt, cat))
			end
		end
		notifyAll(
			string.format("%s deposited %d items (%s)", player.Name, count, table.concat(summaryParts, ", ")),
			"Success"
		)
		broadcastState()
	else
		notifyPlayer(player, "Your backpack is empty.", "Info")
	end
end)

-- Bind Shelter Window Prompts
for windowId, rig in pairs(world.Windows) do
	rig.Prompt.Triggered:Connect(function(player: Player)
		local key = getPlayerKey(player)
		local survivor = survivors[key]
		if survivor and not survivor.IsAlive then
			return
		end
		if not isWithinDistance(player, rig.GlassPart.Position, Config.World.MaxInteractDistance) then
			return
		end

		local ok, msg = MatchStateLogic.InteractWindow(matchState, windowId)
		if ok then
			syncWindowVisuals()
			notifyAll(player.Name .. ": " .. msg, "Info")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	end)
end

-- Bind Manual Consumption Remote
RequestConsumeRemote.OnServerEvent:Connect(function(player: Player, category: unknown)
	if typeof(category) ~= "string" then
		return
	end
	if matchState.Phase == Config.Phases.DayZero or matchState.Phase == Config.Phases.MatchEnd then
		notifyPlayer(player, "You can consume shelter rations after arriving at the shelter.", "Warning")
		return
	end

	local key = getPlayerKey(player)
	local survivor = survivors[key]
	if not survivor or not survivor.IsAlive then
		return
	end

	if category == "Food" then
		if survivor.FoodConsumedToday >= Config.Survival.DailyFoodRequirement then
			notifyPlayer(player, "You already ate today's food ration.", "Info")
			return
		end
		local stockOk, stockMsg = InventoryLogic.ConsumeShelterResource(inventoryState, "Food", 1)
		if not stockOk then
			notifyPlayer(player, stockMsg, "Warning")
			return
		end
		local ok, msg = SurvivalLogic.ConsumeFood(survivor, Config.Survival)
		applySurvivorToHumanoid(player, survivor)
		notifyPlayer(player, msg, if ok then "Success" else "Warning")
		broadcastState()
	elseif category == "Water" then
		if survivor.WaterConsumedToday >= Config.Survival.DailyWaterRequirement then
			notifyPlayer(player, "You already drank today's water ration.", "Info")
			return
		end
		local stockOk, stockMsg = InventoryLogic.ConsumeShelterResource(inventoryState, "Water", 1)
		if not stockOk then
			notifyPlayer(player, stockMsg, "Warning")
			return
		end
		local ok, msg = SurvivalLogic.ConsumeWater(survivor, Config.Survival)
		applySurvivorToHumanoid(player, survivor)
		notifyPlayer(player, msg, if ok then "Success" else "Warning")
		broadcastState()
	end
end)

-- Bind Restart Remote
RequestRestartRemote.OnServerEvent:Connect(function(player: Player)
	restartMatch(player)
end)

-- Bind Dev Testing Remote (allows quick verification in Studio)
RequestDevActionRemote.OnServerEvent:Connect(function(player: Player, action: unknown)
	if typeof(action) ~= "string" then
		return
	end

	if action == "ToggleFastMode" then
		matchState.DevFastMode = not matchState.DevFastMode
		-- Scale remaining time down if switching into fast mode and remaining exceeds fast duration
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
		if matchState.Phase ~= Config.Phases.DayZero and matchState.Phase ~= Config.Phases.MatchEnd then
			resolveDailyBoundaryForAll(true)
		else
			notifyPlayer(player, "Simulate Day End works while inside the shelter.", "Warning")
		end
	end
end)

-- Player lifecycle
local function onPlayerAdded(player: Player)
	local key = getPlayerKey(player)
	InventoryLogic.EnsurePlayer(inventoryState, key)
	if not survivors[key] then
		survivors[key] = SurvivalLogic.NewSurvivor(Config.Survival)
	end

	local function handleCharacter()
		task.wait(0.1)
		local playerList = Players:GetPlayers()
		local idx = table.find(playerList, player) or 1
		teleportPlayerToCurrentArea(player, idx)
		local s = survivors[key]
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
	task.defer(function()
		broadcastState()
	end)
end

local function onPlayerRemoving(player: Player)
	local key = getPlayerKey(player)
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
		if events.PhaseChangedTo == Config.Phases.Day then
			teleportAllPlayersToCurrentArea()
			notifyAll(
				"DAY 1 — SHELTER: Deposit your backpack at the Kitchen Storage Crate, ration food/water, and check the windows!",
				"Info"
			)
		elseif events.PhaseChangedTo == Config.Phases.Sunset then
			notifyAll(
				"SUNSET: Night is approaching! Close AND Cover all windows before nightfall and eat/drink your daily rations!",
				"Warning"
			)
		elseif events.PhaseChangedTo == Config.Phases.Night then
			notifyAll(
				"NIGHTFALL: Stay inside. Watch for exposed windows and survive until dawn!",
				"Danger"
			)
		end
		broadcastState()
	end

	if events.ThreatEvent then
		if events.ThreatEvent == "WarningStarted" then
			local roomName = matchState.Threat.TargetRoomName or "a"
			notifyAll(
				string.format(
					"WARNING: Knocking and a silhouette at the exposed %s window! Cover it immediately!",
					roomName
				),
				"Danger"
			)
		elseif events.ThreatEvent == "KnockingBlocked" then
			local roomName = matchState.Threat.TargetRoomName or "Living Room"
			notifyAll(
				string.format(
					"Something is knocking outside the %s window... Your covering is holding!",
					roomName
				),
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

	-- Periodic HUD timer sync (~2Hz)
	if syncAccumulator >= 0.5 then
		syncAccumulator = 0
		broadcastState()
	end
end)
