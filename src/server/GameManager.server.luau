--!strict
--[[
	GameManager.server.luau
	Server-authoritative game loop for Version 0.4.0 (Survivors & Labor).
	Integrates unified SurvivorRegistry (Human + NPC survivors, daily Energy,
	professions, individual ration allocation, daytime recruitment, match composition
	lock, and labor assignments) with ShelterLogic, InventoryLogic, SurvivalLogic,
	and MatchStateLogic.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ItemCatalog = require(Shared:WaitForChild("ItemCatalog"))
local InventoryLogic = require(Shared:WaitForChild("InventoryLogic"))
local ShelterLogic = require(Shared:WaitForChild("ShelterLogic"))
local ProductionLogic = require(Shared:WaitForChild("ProductionLogic"))
local ExpeditionLogic = require(Shared:WaitForChild("ExpeditionLogic"))
local TradeLogic = require(Shared:WaitForChild("TradeLogic"))
local SurvivalLogic = require(Shared:WaitForChild("SurvivalLogic"))
local SurvivorRegistry = require(Shared:WaitForChild("SurvivorRegistry"))
local MatchStateLogic = require(Shared:WaitForChild("MatchStateLogic"))
local RationLogic = require(Shared:WaitForChild("RationLogic"))
local DoorWindowLogic = require(Shared:WaitForChild("DoorWindowLogic"))
local MatchRoster = require(Shared:WaitForChild("MatchRoster"))
local ProxyVisibility = require(Shared:WaitForChild("Assets"):WaitForChild("ProxyVisibility"))

local WorldBuilder = require(script.Parent:WaitForChild("WorldBuilder"))
local DevCommands = require(script.Parent:WaitForChild("DevCommands"))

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
local RequestDevCommandRemote = getOrCreateRemote("RequestDevCommand") -- 0.7.5 dev mode (DevCommands)
local RequestInventoryActionRemote = getOrCreateRemote("RequestInventoryAction")
local RequestShelterActionRemote = getOrCreateRemote("RequestShelterAction")
local RequestSurvivorActionRemote = getOrCreateRemote("RequestSurvivorAction")
local RequestProductionActionRemote = getOrCreateRemote("RequestProductionAction")
local RequestExpeditionActionRemote = getOrCreateRemote("RequestExpeditionAction")
local RequestTradeActionRemote = getOrCreateRemote("RequestTradeAction")
local RequestSprintStateRemote = getOrCreateRemote("RequestSprintState")
local RequestRationActionRemote = getOrCreateRemote("RequestRationAction")
local RequestDoorWindowActionRemote = getOrCreateRemote("RequestDoorWindowAction")
local ContainerOpenedRemote = getOrCreateRemote("ContainerOpened")

-- Authoritative State (Single Source of Truth)
local world = WorldBuilder.BuildAll()
-- 0.7.4a: read-only scan for scripts, ClickDetectors and native prompts outside the repository's
-- input path (owner report: mouse buttons collect items). Prints to Output, changes nothing.
require(script.Parent:WaitForChild("InteractionDiagnostics")).Run(Config.Version)
local matchState = MatchStateLogic.New(Config, Config.DefaultDevFastMode)
local inventoryState = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
local shelterState = ShelterLogic.New(Config)
local productionState = ProductionLogic.New(Config)
local expeditionState = ExpeditionLogic.New(Config, os.time())
local tradeState = TradeLogic.New(Config)
local survivorRegistry = SurvivorRegistry.New()
local rationSession = RationLogic.New()
local doorWindowState = DoorWindowLogic.New()
local playerJoinOrder: { string } = {}
local rateLimitTimestamps: { [string]: number } = {}
local playerSprintIntent: { [number]: boolean } = {}

local function getPlayerKey(player: Player): string
	return tostring(player.UserId)
end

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

-- 0.7.3.1: players refused by match admission (lobby model). They are kicked at once; this set
-- keeps the short window before removal from touching match state.
local refusedPlayers: { [Player]: boolean } = {}

-- 0.8.0 lobby entry: the group teleported from the lobby (GetJoinData Members + TeleportData).
-- Empty in Studio without a lobby, where the match works as before.
local matchRoster = MatchRoster.New()
local groupHoldAnnounced = false

local function isPlayerAliveAndActive(player: Player): boolean
	local rec = SurvivorRegistry.GetByUserId(survivorRegistry, player.UserId)
	if not rec or not rec.Survival.IsAlive then
		return false
	end
	local character = player.Character
	if not character then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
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
	return matchState.Phase == Config.Phases.DawnRation
		or matchState.Phase == Config.Phases.Day
		or matchState.Phase == Config.Phases.Sunset
		or matchState.Phase == Config.Phases.Night
end

-- 0.7.2 lighting profiles (Future lighting, no Compatibility mode). Each phase tweens global lighting,
-- post effects and the authored LightGroup fixtures (battery lanterns, daylight fill) instead of
-- pushing Ambient/OutdoorAmbient up. Supermarket strip lights stay on (emergency circuit).
local LIGHT_TWEEN = TweenInfo.new(3, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end
local LIGHTING_PROFILES: { [string]: any } = {
	SupermarketCollection = {
		Lighting = { ClockTime = 16.8, Brightness = 1.6, Ambient = rgb(44, 46, 50), OutdoorAmbient = rgb(92, 94, 100), ExposureCompensation = -0.1, EnvironmentDiffuseScale = 0.35, EnvironmentSpecularScale = 0.2 },
		Atmosphere = { Density = 0.32, Offset = 0.1, Haze = 1.2, Glare = 0, Color = rgb(190, 192, 196), Decay = rgb(110, 108, 104) },
		ColorCorrection = { Saturation = -0.22, Contrast = 0.1, Brightness = -0.02, TintColor = rgb(236, 240, 242) },
		Bloom = { Intensity = 0.25, Size = 18, Threshold = 1.6 },
		Groups = { ShelterLantern = 0, DayFill = 0.35, Supermarket = 1 },
	},
	ShelterDawn = {
		Lighting = { ClockTime = 6.6, Brightness = 1.4, Ambient = rgb(56, 52, 54), OutdoorAmbient = rgb(120, 108, 104), ExposureCompensation = -0.05, EnvironmentDiffuseScale = 0.4, EnvironmentSpecularScale = 0.25 },
		Atmosphere = { Density = 0.38, Offset = 0.15, Haze = 2, Glare = 0.2, Color = rgb(210, 190, 180), Decay = rgb(140, 110, 100) },
		ColorCorrection = { Saturation = -0.18, Contrast = 0.06, Brightness = 0, TintColor = rgb(250, 240, 232) },
		Bloom = { Intensity = 0.2, Size = 20, Threshold = 1.7 },
		Groups = { ShelterLantern = 0.6, DayFill = 0.25, Supermarket = 1 },
	},
	ShelterDay = {
		Lighting = { ClockTime = 12.5, Brightness = 2.2, Ambient = rgb(62, 60, 58), OutdoorAmbient = rgb(122, 120, 116), ExposureCompensation = 0, EnvironmentDiffuseScale = 0.45, EnvironmentSpecularScale = 0.3 },
		Atmosphere = { Density = 0.28, Offset = 0.1, Haze = 1, Glare = 0, Color = rgb(200, 202, 204), Decay = rgb(120, 120, 118) },
		ColorCorrection = { Saturation = -0.2, Contrast = 0.06, Brightness = 0, TintColor = rgb(245, 244, 240) },
		Bloom = { Intensity = 0.15, Size = 18, Threshold = 1.8 },
		Groups = { ShelterLantern = 0, DayFill = 1, Supermarket = 1 },
	},
	ShelterSunset = {
		Lighting = { ClockTime = 17.9, Brightness = 1.5, Ambient = rgb(58, 46, 42), OutdoorAmbient = rgb(128, 90, 72), ExposureCompensation = 0, EnvironmentDiffuseScale = 0.35, EnvironmentSpecularScale = 0.3 },
		Atmosphere = { Density = 0.36, Offset = 0.15, Haze = 2.2, Glare = 0.4, Color = rgb(220, 170, 140), Decay = rgb(160, 100, 80) },
		ColorCorrection = { Saturation = -0.1, Contrast = 0.08, Brightness = 0, TintColor = rgb(255, 236, 220) },
		Bloom = { Intensity = 0.25, Size = 22, Threshold = 1.5 },
		Groups = { ShelterLantern = 0.8, DayFill = 0.35, Supermarket = 1 },
	},
	ShelterNight = {
		Lighting = { ClockTime = 0.6, Brightness = 0.25, Ambient = rgb(14, 15, 22), OutdoorAmbient = rgb(28, 30, 42), ExposureCompensation = 0.15, EnvironmentDiffuseScale = 0.2, EnvironmentSpecularScale = 0.2 },
		Atmosphere = { Density = 0.42, Offset = 0.2, Haze = 0.5, Glare = 0, Color = rgb(70, 78, 96), Decay = rgb(30, 34, 48) },
		ColorCorrection = { Saturation = -0.3, Contrast = 0.1, Brightness = 0, TintColor = rgb(214, 222, 240) },
		Bloom = { Intensity = 0.3, Size = 22, Threshold = 1.4 },
		Groups = { ShelterLantern = 1, DayFill = 0, Supermarket = 1 },
	},
	Defeat = {
		Lighting = { ClockTime = 0.5, Brightness = 0.2, Ambient = rgb(34, 16, 18), OutdoorAmbient = rgb(30, 14, 16), ExposureCompensation = 0, EnvironmentDiffuseScale = 0.2, EnvironmentSpecularScale = 0.2 },
		Atmosphere = { Density = 0.45, Offset = 0.2, Haze = 1, Glare = 0, Color = rgb(80, 50, 50), Decay = rgb(40, 20, 20) },
		ColorCorrection = { Saturation = -0.35, Contrast = 0.12, Brightness = -0.02, TintColor = rgb(240, 210, 210) },
		Bloom = { Intensity = 0.2, Size = 20, Threshold = 1.6 },
		Groups = { ShelterLantern = 0.5, DayFill = 0, Supermarket = 1 },
	},
}

local function getLightingEffect(className: string): Instance
	local name = "Profile" .. className
	local effect = Lighting:FindFirstChild(name)
	if not effect then
		effect = Instance.new(className)
		effect.Name = name
		effect.Parent = Lighting
	end
	return effect :: Instance
end

local authoredLights: { Light } = {}
for _, d in ipairs(world.AuthoredMap:GetDescendants()) do
	if d:IsA("Light") then
		table.insert(authoredLights, d)
	end
end

local function applyLightingProfile(profileName: string)
	local profile = LIGHTING_PROFILES[profileName]
	if not profile then
		return
	end
	-- ClockTime only tweens forward over short spans so the sun never swings backwards across the sky
	local props = table.clone(profile.Lighting)
	local delta = props.ClockTime - Lighting.ClockTime
	if delta <= 0 or delta > 8 then
		Lighting.ClockTime = props.ClockTime
	end
	TweenService:Create(Lighting, LIGHT_TWEEN, props):Play()
	TweenService:Create(getLightingEffect("Atmosphere"), LIGHT_TWEEN, profile.Atmosphere):Play()
	TweenService:Create(getLightingEffect("ColorCorrectionEffect"), LIGHT_TWEEN, profile.ColorCorrection):Play()
	TweenService:Create(getLightingEffect("BloomEffect"), LIGHT_TWEEN, profile.Bloom):Play()
	for _, light in ipairs(authoredLights) do
		local holder = light.Parent
		local group = holder and holder:GetAttribute("LightGroup")
		local scale = if typeof(group) == "string" then profile.Groups[group] else nil
		if scale ~= nil then
			local base = (light:GetAttribute("BaseBrightness") or light.Brightness) :: number
			light.Enabled = scale > 0
			TweenService:Create(light, LIGHT_TWEEN, { Brightness = base * scale }):Play()
			if holder and holder:IsA("BasePart") and holder.Material == Enum.Material.Neon and scale <= 0 then
				holder.Material = Enum.Material.SmoothPlastic
			elseif holder and holder:IsA("BasePart") and scale > 0 and holder.Material == Enum.Material.SmoothPlastic and group == "ShelterLantern" then
				holder.Material = Enum.Material.Neon
			end
		end
	end
	Lighting:SetAttribute("LightingProfile", profileName)
end

local function applyLightingForPhase(phase: string)
	if phase == Config.Phases.DayZero then
		applyLightingProfile("SupermarketCollection")
	elseif phase == Config.Phases.DawnRation then
		applyLightingProfile("ShelterDawn")
	elseif phase == Config.Phases.Day then
		applyLightingProfile("ShelterDay")
	elseif phase == Config.Phases.Sunset then
		applyLightingProfile("ShelterSunset")
	elseif phase == Config.Phases.Night then
		applyLightingProfile("ShelterNight")
	elseif phase == Config.Phases.MatchEnd then
		applyLightingProfile(if matchState.Outcome == "Victory" then "ShelterDawn" else "Defeat")
	end
end

local function getContainerAccessFilter(): (string) -> boolean
	return ShelterLogic.MakeContainerAccessFilter(shelterState, matchState)
end

local function syncWindowVisuals()
	for windowId, rig in pairs(world.Windows) do
		local eval = DoorWindowLogic.EvaluateWindow(matchState, shelterState, windowId)
		if eval then
			WorldBuilder.ApplyWindowVisual(rig, eval.OpenState, eval.LockState, eval.BarricadeLevel)
		end
	end
	for doorId, rig in pairs(world.Doors) do
		local doorInfo = doorWindowState.Doors[doorId]
		if doorInfo then
			WorldBuilder.ApplyDoorVisual(rig, doorInfo.OpenState, doorInfo.LockState)
		end
	end
end

local function syncNPCVisuals()
	local npcs = {}
	for _, id in ipairs(survivorRegistry.SurvivorOrder) do
		local rec = survivorRegistry.Survivors[id]
		if rec and rec.SurvivorType == "NPC" then
			table.insert(npcs, rec)
		end
	end
	WorldBuilder.SyncNPCVisuals(world, npcs)
end

local function syncShelterVisuals()
	local blockedRoom = shelterState.Rooms.blocked_room
	if blockedRoom then
		WorldBuilder.ApplyBlockedRoomVisual(world, blockedRoom.IsUnlocked)
	end
	WorldBuilder.SyncRoomBarriers(world, shelterState)
	for containerId, rig in pairs(world.Containers) do
		local container = inventoryState.Containers[containerId]
		if container then
			local accessible = ShelterLogic.IsContainerAccessible(shelterState, containerId, matchState)
			WorldBuilder.UpdateContainerVisual(rig, container.Capacity, accessible)
		end
	end
	ExpeditionLogic.CleanupDeadNpcRuns(expeditionState, survivorRegistry)
	syncNPCVisuals()
end

local function updateThreatVisuals(elapsedTime: number)
	for windowId, rig in pairs(world.Windows) do
		local isTarget = (matchState.Threat.TargetWindowId == windowId)
		if isTarget and matchState.Threat.Status == "Warning" then
			WorldBuilder.SetSilhouetteVisible(rig, true, 1.5 + math.abs(math.sin(elapsedTime * 7)) * 3.0)
		elseif isTarget and matchState.Threat.Status == "KnockingBlocked" then
			WorldBuilder.SetSilhouetteVisible(rig, false, 0.4 + math.abs(math.sin(elapsedTime * 5)) * 0.8)
		elseif isTarget and matchState.Threat.Status == "Breached" then
			WorldBuilder.SetSilhouetteVisible(rig, true, 5.0)
		else
			WorldBuilder.SetSilhouetteVisible(rig, false, 0)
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
		humanoid.WalkSpeed = Config.Stamina.WalkSpeed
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
	return if rootPart and rootPart:IsA("BasePart") then rootPart else nil
end

local function isWithinDistance(player: Player, targetPosition: Vector3, maxDist: number): boolean
	local rootPart = getPlayerRootPart(player)
	return rootPart ~= nil and (rootPart.Position - targetPosition).Magnitude <= maxDist
end

-- C1 (0.7.3.1): base resources and shelter work require being physically at home:
-- a living Home-team survivor who is not on an expedition and stands inside the residential property.
local function validateAtHomeBase(player: Player): (boolean, string)
	if not isInShelterPhase() then
		return false, "Available once you arrive at the shelter."
	end
	if not isPlayerAliveAndActive(player) then
		return false, "Dead survivors cannot use the shelter."
	end
	local rec = SurvivorRegistry.GetByUserId(survivorRegistry, player.UserId)
	if not rec or rec.Team ~= "Home" or expeditionState.ActiveHumanExpeditions[rec.SurvivorId] then
		return false, "You are away on an expedition. Return through the return point first."
	end
	local root = getPlayerRootPart(player)
	if not root or not ShelterLogic.IsPositionInsideProperty(root.Position, Config) then
		return false, "You must be on the shelter property to do that."
	end
	return true, "OK"
end

local function validateContainerAccess(player: Player, containerId: string, requireProximity: boolean): (boolean, string)
	local homeOk, homeMsg = validateAtHomeBase(player)
	if not homeOk then
		return false, homeMsg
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

------------------------------------------------------------------------------------------------
-- M1 (0.7.3.1): world interactions no longer use ProximityPrompt.Triggered.
-- Native prompt activation fired on mouse buttons while prompts were keyed to KeyCode.Unknown (INC-13,
-- now keyed to an unused key); the server still ignores native triggers entirely. The client's validated E/F
-- input (raycast focus + golden outline) fires RequestWorldInteraction(prompt, slot) and the
-- server re-validates identity, slot, distance, line of sight and player state before dispatch.
------------------------------------------------------------------------------------------------
local RequestWorldInteractionRemote = getOrCreateRemote("RequestWorldInteraction")
local worldInteractions: { [Instance]: (Player) -> () } = {}

local function bindInteraction(prompt: ProximityPrompt, handler: (Player) -> ())
	worldInteractions[prompt] = handler
	prompt.Destroying:Once(function()
		worldInteractions[prompt] = nil
	end)
end

local function getPromptWorldPosition(prompt: ProximityPrompt): Vector3?
	local parent = prompt.Parent
	if parent and parent:IsA("BasePart") then
		return parent.Position
	elseif parent and parent:IsA("Attachment") then
		return parent.WorldPosition
	elseif parent and parent:IsA("Model") then
		return parent:GetPivot().Position
	end
	return nil
end

local function hasLineOfSightTo(player: Player, prompt: ProximityPrompt, targetPos: Vector3): boolean
	local character = player.Character
	if not character then
		return false
	end
	local head = character:FindFirstChild("Head")
	local eye = if head and head:IsA("BasePart") then head.Position else (getPlayerRootPart(player) :: BasePart).Position
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local result = workspace:Raycast(eye, targetPos - eye, params)
	if not result then
		return true
	end
	local target = prompt.Parent
	if target and (result.Instance == target or result.Instance:IsDescendantOf(target)) then
		return true
	end
	-- anything hit right at the target (frame, boards, the item's own mesh) still counts as visible
	return (result.Position - targetPos).Magnitude <= Config.Security.InteractionLineOfSightTolerance
end

RequestWorldInteractionRemote.OnServerEvent:Connect(function(player: Player, promptArg: unknown, slotArg: unknown)
	if not checkRateLimit(player, "WorldInteraction") then
		return
	end
	if typeof(promptArg) ~= "Instance" or not (promptArg :: Instance):IsA("ProximityPrompt") then
		return
	end
	local prompt = promptArg :: ProximityPrompt
	local handler = worldInteractions[prompt]
	if not handler or not prompt.Enabled or not prompt:IsDescendantOf(workspace) then
		return
	end
	if slotArg ~= prompt:GetAttribute("InputSlot") then
		return
	end
	if not isPlayerAliveAndActive(player) then
		return
	end
	local targetPos = getPromptWorldPosition(prompt)
	if not targetPos then
		return
	end
	if not isWithinDistance(player, targetPos, prompt.MaxActivationDistance + Config.Security.InteractionDistanceTolerance) then
		notifyPlayer(player, "Move closer to interact.", "Warning")
		return
	end
	if not hasLineOfSightTo(player, prompt, targetPos) then
		notifyPlayer(player, "You can't reach that from here.", "Warning")
		return
	end
	handler(player)
end)

local function teleportPlayerToCurrentArea(player: Player, index: number)
	local rootPart = getPlayerRootPart(player)
	if not rootPart then
		return
	end
	local spawnList = if matchState.Phase == Config.Phases.DayZero
		then world.SupermarketSpawns
		else world.ShelterSpawns
	rootPart.CFrame = spawnList[((index - 1) % #spawnList) + 1]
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

local function buildRosterPayload()
	local roster = {}
	for _, sid in ipairs(survivorRegistry.SurvivorOrder) do
		local rec = survivorRegistry.Survivors[sid]
		-- 0.7.3.1: disconnected participants stay in the People roster, marked offline.
		if rec then
			table.insert(roster, {
				IsPresent = rec.IsPresent,
				SurvivorId = rec.SurvivorId,
				SurvivorType = rec.SurvivorType,
				UserId = rec.UserId,
				DisplayName = rec.DisplayName,
				Profession = rec.Profession,
				Survival = rec.Survival,
				MaxEnergy = rec.MaxEnergy,
				RemainingEnergy = rec.RemainingEnergy,
				Team = rec.Team,
				Assignment = rec.Assignment,
				AssignedRoomId = rec.AssignedRoomId,
				Location = rec.Location,
				BehaviorState = rec.BehaviorState,
			})
		end
	end
	return roster
end

local function buildShelterPayloadForPlayer(player: Player)
	local key = getPlayerKey(player)
	local recStatus = SurvivorRegistry.GetRecruitmentStatus(survivorRegistry, shelterState, ShelterLogic, Config, matchState)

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
			local nextLv = room.Level + 1
			local nextSpec = nil
			local roomSpec = nil
			for _, rs in ipairs(Config.Shelter.Rooms) do
				if rs.Id == roomId then
					roomSpec = rs
					if rs.LevelUpgrades and rs.LevelUpgrades[nextLv] then
						nextSpec = rs.LevelUpgrades[nextLv]
					end
					break
				end
			end
			local activeProjInfo = nil
			for _, pid in ipairs(shelterState.ProjectOrder) do
				local p = shelterState.Projects[pid]
				if p and p.TargetId == roomId and (p.Status == "Planned" or p.Status == "InProgress" or p.Status == "Paused") then
					activeProjInfo = {
						ProjectId = p.ProjectId,
						Status = p.Status,
						CompletedLabor = p.CompletedLabor,
						TotalLabor = p.TotalLabor,
					}
					break
				end
			end
			local worldBounds = nil
			if roomSpec and roomSpec.Bounds then
				local cOff = roomSpec.Bounds.CenterOffset
				local sz = roomSpec.Bounds.Size
				worldBounds = {
					Center = {
						X = world.ShelterOrigin.X + cOff.X,
						Y = world.ShelterOrigin.Y + cOff.Y,
						Z = world.ShelterOrigin.Z + cOff.Z,
					},
					Size = { X = sz.X, Y = sz.Y, Z = sz.Z },
				}
			end
			local requiredTools = {}
			if nextSpec and nextSpec.Requirements then
				for _, req in ipairs(nextSpec.Requirements) do
					if req.Reusable or req.Tag == "tool" then
						table.insert(requiredTools, req.ItemId or req.Tag or "tool")
					end
				end
			end
			-- 0.7.3.1: per-window state for the Dossier barricade section (one evaluation, WindowProtection)
			local roomWindows = {}
			for _, winId in ipairs(room.Windows) do
				local eval = DoorWindowLogic.EvaluateWindow(matchState, shelterState, winId)
				local win = matchState.Windows[winId]
				if eval and win and world.Windows[winId] then
					local busy = false
					for _, pid in ipairs(shelterState.ProjectOrder) do
						local p = shelterState.Projects[pid]
						if p and p.ProjectKind == "Defense" and p.TargetId == winId
							and (p.Status == "Planned" or p.Status == "InProgress" or p.Status == "Paused") then
							busy = true
						end
					end
					table.insert(roomWindows, {
						Id = winId,
						DisplayName = win.DisplayName,
						OpenState = eval.OpenState,
						LockState = eval.LockState,
						BarricadeLevel = eval.BarricadeLevel,
						Protection = eval.Protection,
						HasActiveProject = busy,
					})
				end
			end
			table.insert(roomsList, {
				Id = room.Id,
				Windows = roomWindows,
				FloorId = room.FloorId,
				RoomType = room.RoomType,
				DisplayName = room.DisplayName,
				IsUnlocked = room.IsUnlocked,
				Level = room.Level,
				MaxLevel = 3,
				Condition = room.Condition,
				DefenseLevel = room.DefenseLevel,
				OccupancyBonus = room.OccupancyBonus,
				IsExposed = ShelterLogic.IsRoomExposed(shelterState, roomId, matchState),
				IsAvailable = isAvail,
				UnavailableReason = if isAvail then "" else unavailReason,
				Bounds = worldBounds,
				GeometryZoneName = "RoomZone_" .. room.Id,
				ActiveProject = activeProjInfo,
				ContainerIds = room.ContainerIds,
				Functions = room.Functions,
				RepairRequirements = ShelterLogic.GetRoomRepairRequirements(shelterState, roomId, Config),
				NextLevelSpec = if nextSpec
					then {
						TargetLevel = nextLv,
						LaborCost = nextSpec.LaborCost,
						Requirements = nextSpec.Requirements,
						RequiredTools = requiredTools,
						Benefit = nextSpec.Benefit,
						FutureOnly = nextSpec.FutureOnly == true,
					}
					else nil,
			})
		end
	end

	local projectsList = {}
	for _, pid in ipairs(shelterState.ProjectOrder) do
		local proj = shelterState.Projects[pid]
		if proj then
			table.insert(projectsList, {
				ProjectId = proj.ProjectId,
				ProjectKind = proj.ProjectKind,
				TargetId = proj.TargetId,
				TargetLevel = proj.TargetLevel,
				DisplayName = proj.DisplayName,
				Status = proj.Status,
				TotalLabor = proj.TotalLabor,
				CompletedLabor = proj.CompletedLabor,
				AssignedSurvivorIds = proj.AssignedSurvivorIds,
			})
		end
	end

	local defensesList = {}
	for _, d in pairs(shelterState.Defenses) do
		table.insert(defensesList, {
			Id = d.Id,
			DefenseKind = d.DefenseKind,
			TargetId = d.TargetId,
			Level = d.Level,
			Condition = d.Condition,
		})
	end

	local upgradeIds = {}
	for uid in pairs(Config.Shelter.Upgrades) do
		table.insert(upgradeIds, uid)
	end
	table.sort(upgradeIds)

	local upgradesList = {}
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
			LaborCost = def.LaborCost or def.FutureLaborCost or 0,
			NextRequirements = nextReqs,
			CanApply = canOk,
			StatusReason = statusReason,
		})
	end

	return {
		ShelterId = shelterState.ShelterId,
		DisplayName = shelterState.DisplayName,
		ShelterOrigin = { X = world.ShelterOrigin.X, Y = world.ShelterOrigin.Y, Z = world.ShelterOrigin.Z },
		Floors = Config.Shelter.Floors,
		PropertyBounds = Config.Shelter.PropertyBounds,
		RefrigerationActive = false,
		HostPlayerKey = shelterState.HostPlayerKey,
		HostName = hostName,
		IsHost = ShelterLogic.IsHost(shelterState, key),
		Occupancy = recStatus.Occupancy,
		Recruitment = recStatus,
		Rooms = roomsList,
		Projects = projectsList,
		Defenses = defensesList,
		Upgrades = upgradesList,
	}
end

local function buildProductionPayload()
	local gSpec, gLv = ProductionLogic.GetGardenSpec(shelterState, Config)
	local wcSpec, wcLv = ProductionLogic.GetWaterCollectorSpec(shelterState, Config)
	return {
		GardenLevel = gLv,
		GardenMaxPlots = if gSpec then gSpec.MaxPlots else 0,
		GardenBaseYield = if gSpec then gSpec.BaseYield else 0,
		GardenPlots = productionState.GardenPlots,
		WaterCollectorLevel = wcLv,
		WaterStored = productionState.WaterCollector.StoredWater,
		WaterCapacity = if wcSpec then wcSpec.InternalCapacity else 0,
		WaterDailyYield = if wcSpec then wcSpec.DailyYield else 0,
		WaterCollectionActive = productionState.WaterCollector.CollectionActive,
	}
end

local function buildStatePayloadForPlayer(player: Player)
	if refusedPlayers[player] then
		return nil
	end
	-- 0.7.3.1: only admitted participants have a survivor record (see CheckMatchAdmission).
	local humanRec = SurvivorRegistry.EnsureHumanSurvivor(survivorRegistry, player.UserId, player.Name, Config, matchState.DayNumber)
	if humanRec == nil then
		return nil
	end
	local key = getPlayerKey(player)
	local bp = InventoryLogic.EnsurePlayer(inventoryState, key)
	local localSurvivorId = humanRec.SurvivorId
	local localSurvival = humanRec.Survival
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
					table.insert(nearbyPlayers, { UserId = other.UserId, Name = other.Name })
				end
			end
		end
	end

	local windowsSummary = {}
	for id, win in pairs(matchState.Windows) do
		local eval = DoorWindowLogic.EvaluateWindow(matchState, shelterState, id)
		windowsSummary[id] = {
			Id = win.Id,
			RoomName = win.RoomName,
			OpenState = win.OpenState,
			LockState = win.LockState,
			Protection = if eval then eval.Protection else "Exposed",
		}
	end

	local overview = InventoryLogic.GetShelterOverview(inventoryState, ItemCatalog, accessFilter)
	local homeEnergy = SurvivorRegistry.GetTeamEnergySummary(survivorRegistry, "Home")
	local expeditionEnergy = SurvivorRegistry.GetTeamEnergySummary(survivorRegistry, "Expedition")
	local isLocalOnExp = expeditionState.ActiveHumanExpeditions[localSurvivorId] ~= nil
	local invContext = if matchState.Phase == Config.Phases.DayZero
		then "DayZero"
		elseif isLocalOnExp then "Expedition"
		else "ShelterBase"

	return {
		Version = Config.Version,
		Phase = matchState.Phase,
		DayNumber = matchState.DayNumber,
		TargetDays = matchState.TargetDays,
		EpisodeMode = matchState.EpisodeMode,
		SupernaturalThreatsEnabled = matchState.SupernaturalThreatsEnabled,
		AutoRationEnabled = matchState.AutoRationEnabled,
		PhaseTimeRemaining = math.ceil(matchState.PhaseTimeRemaining),
		PhaseTotalDuration = matchState.PhaseTotalDuration,
		DevFastMode = matchState.DevFastMode,
		IsDevAuthorized = isAuthorizedDev(player),
		DevTimeScale = DevCommands.GetTimeScale(),
		InventoryContext = invContext,
		PrimaryStorageContainerId = Config.PrimaryStorageContainerId,
		DawnRation = RationLogic.BuildPayload(
			rationSession, survivorRegistry, InventoryLogic, inventoryState, ShelterLogic, shelterState, ItemCatalog, matchState
		),
		DoorWindow = DoorWindowLogic.BuildPayload(doorWindowState, matchState, shelterState, MatchStateLogic.WindowOrder),
		Backpack = {
			Capacity = bp.Capacity,
			UsedSlots = InventoryLogic.GetBackpackUsedSlots(inventoryState, key, ItemCatalog),
			Entries = bpEntries,
		},
		Containers = containersList,
		ShelterOverview = overview,
		ShelterStock = overview.AccessibleByCategory,
		Shelter = buildShelterPayloadForPlayer(player),
		Production = buildProductionPayload(),
		Expedition = {
			SiteName = Config.Expedition.SiteName,
			IsLocalOnExpedition = expeditionState.ActiveHumanExpeditions[localSurvivorId] ~= nil,
			HomeAttendantCount = ExpeditionLogic.GetHomeAttendantCount(survivorRegistry, nil),
			RemainingNpcLoot = ExpeditionLogic.GetRemainingNpcLootCount(expeditionState),
			ActiveNpcRuns = (function()
				local list = {}
				for _, r in pairs(expeditionState.ActiveNpcExpeditions) do
					table.insert(list, {
						SurvivorId = r.SurvivorId,
						DisplayName = r.DisplayName,
						Profession = r.Profession,
						TimeRemaining = math.ceil(r.TimeRemaining),
						TotalDuration = r.TotalDuration,
					})
				end
				return list
			end)(),
		},
		Trading = {
			Offers = TradeLogic.GetOffersSummary(tradeState, Config),
		},
		Survivors = buildRosterPayload(),
		LocalSurvivorId = localSurvivorId,
		TeamEnergy = {
			Home = homeEnergy,
			Expedition = expeditionEnergy,
		},
		Reservations = reservationsList,
		NearbyPlayers = nearbyPlayers,
		Survivor = localSurvival,
		Windows = windowsSummary,
		ExposedRooms = MatchStateLogic.GetExposedRooms(matchState, shelterState.Defenses),
		Threat = matchState.Threat,
		Outcome = matchState.Outcome,
		OutcomeReason = matchState.OutcomeReason,
		PlayerCount = #Players:GetPlayers(),
	}
end

local function broadcastState()
	for _, player in ipairs(Players:GetPlayers()) do
		local payload = buildStatePayloadForPlayer(player)
		if payload then
			StateSyncRemote:FireClient(player, payload)
		end
	end
end

local function bindDroppedItemPrompt(part: BasePart, prompt: ProximityPrompt, dropId: string)
	bindInteraction(prompt, function(player: Player)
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
				bindInteraction(prompt, function(player: Player)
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
	local result = SurvivorRegistry.ResolveDailyBoundary(survivorRegistry, Config)

	for _, player in ipairs(Players:GetPlayers()) do
		local rec = SurvivorRegistry.GetByUserId(survivorRegistry, player.UserId)
		if rec then
			applySurvivorToHumanoid(player, rec.Survival)
			local sum = result.Summaries[rec.SurvivorId]
			if sum then
				if sum.Died then
					notifyPlayer(player, "You perished: " .. (sum.DeathReason or "Neglect"), "Danger")
				elseif sum.MissedFood or sum.MissedWater then
					local parts = {}
					if sum.MissedFood then table.insert(parts, "Missed Food (-30% Max HP, -1E)") end
					if sum.MissedWater then table.insert(parts, "Missed Water (-40% Max Stamina, -1E)") end
					notifyPlayer(player, "Daily ration check: " .. table.concat(parts, ", "), "Warning")
				else
					notifyPlayer(player, "Daily ration check passed! You are fed and hydrated.", "Success")
				end
			end
		end
	end

	-- Notify about any NPC deaths or deprivation
	for sid, sum in pairs(result.Summaries) do
		local rec = SurvivorRegistry.Get(survivorRegistry, sid)
		if rec and rec.SurvivorType == "NPC" then
			if sum.Died then
				notifyAll(string.format("%s (%s) perished: %s", rec.DisplayName, rec.Profession, tostring(sum.DeathReason or "Neglect")), "Danger")
			elseif sum.MissedFood or sum.MissedWater then
				notifyAll(string.format("%s missed daily rations (productivity reduced to %dE).", rec.DisplayName, rec.MaxEnergy), "Warning")
			end
		end
	end

	ExpeditionLogic.CleanupDeadNpcRuns(expeditionState, survivorRegistry)
	syncNPCVisuals()

	if result.TotalHumans > 0 and not result.AnyHumanAlive and matchState.Phase ~= Config.Phases.MatchEnd then
		local reason = if isSimulated
			then "All human survivors perished during daily survival check (2 consecutive missed days)."
			else "All human survivors perished from lack of food or water."
		MatchStateLogic.EndMatch(matchState, "Defeat", reason, Config)
		applyLightingForPhase(Config.Phases.MatchEnd)
		notifyAll(reason, "Danger")
	end
	broadcastState()
end

local function bindExpeditionPrompts()
	for _, child in ipairs(world.ExpeditionPickupsFolder:GetChildren()) do
		if child:IsA("BasePart") then
			local pr = child:FindFirstChildOfClass("ProximityPrompt")
			local pickupId = child:GetAttribute("PickupId")
			local itemId = child:GetAttribute("ItemId")
			if pr and typeof(pickupId) == "string" and typeof(itemId) == "string" then
				bindInteraction(pr, function(player: Player)
					if matchState.Phase == Config.Phases.MatchEnd or not isPlayerAliveAndActive(player) then
						return
					end
					local humanSid = SurvivorRegistry.MakeHumanId(player.UserId)
					if not expeditionState.ActiveHumanExpeditions[humanSid] then
						notifyPlayer(player, "You must be on an active expedition to scavenge here.", "Warning")
						return
					end
					if not isWithinDistance(player, child.Position, Config.World.MaxPickupDistance) then
						return
					end
					local ok, msg = ExpeditionLogic.TryCollectSitePickup(
						expeditionState, InventoryLogic, inventoryState, getPlayerKey(player), pickupId, itemId, 1, ItemCatalog
					)
					if ok then
						pr.Enabled = false
						-- hides the owner model too (it stayed visible after collection before)
						ProxyVisibility.SetShown(child, false)
						notifyPlayer(player, "Scavenged: " .. msg, "Success")
						broadcastState()
					else
						notifyPlayer(player, msg, "Warning")
					end
				end)
			end
		end
	end

	bindInteraction(world.ExpeditionReturnPrompt, function(player: Player)
		if not isInShelterPhase() or not isPlayerAliveAndActive(player) then
			return
		end
		local humanSid = SurvivorRegistry.MakeHumanId(player.UserId)
		local ok, msg = ExpeditionLogic.ReturnHuman(expeditionState, survivorRegistry, humanSid)
		if ok then
			local idx = table.find(Players:GetPlayers(), player) or 1
			teleportPlayerToCurrentArea(player, idx)
			local xfer = InventoryLogic.TransferAllBackpackToBaseWithOverflow(
				inventoryState, getPlayerKey(player), Config.PrimaryStorageContainerId, ItemCatalog
			)
			if xfer.TransferredStacks > 0 or xfer.OverflowStacks > 0 then
				notifyPlayer(player, xfer.Message, if xfer.OverflowStacks > 0 then "Warning" else "Success")
			end
			notifyAll(msg, "Success")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	end)

	-- Designated Expedition Departure Gate on the residential property edge
	bindInteraction(world.ExpeditionDepartPrompt, function(player: Player)
		if matchState.Phase == Config.Phases.MatchEnd or not isPlayerAliveAndActive(player) then
			return
		end
		local homeOk, homeMsg = validateAtHomeBase(player)
		if not homeOk then
			notifyPlayer(player, homeMsg, "Warning")
			return
		end
		if matchState.Phase == Config.Phases.DawnRation then
			notifyPlayer(player, "Complete Dawn Rationing before departing on an expedition.", "Warning")
			return
		end
		if matchState.Phase == Config.Phases.Night then
			notifyPlayer(player, "Wait until Dawn to depart on an expedition.", "Warning")
			return
		end
		local humanSid = SurvivorRegistry.MakeHumanId(player.UserId)
		local ok, msg = ExpeditionLogic.DepartHuman(expeditionState, survivorRegistry, humanSid, matchState.DayNumber, Config)
		if ok then
			local rp = getPlayerRootPart(player)
			if rp then
				local idx = table.find(Players:GetPlayers(), player) or 1
				rp.CFrame = world.ExpeditionSpawns[((idx - 1) % #world.ExpeditionSpawns) + 1]
			end
			notifyAll(msg, "Info")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	end)
end

local function resetExpeditionSiteVisuals()
	for _, child in ipairs(world.ExpeditionPickupsFolder:GetChildren()) do
		if child:IsA("BasePart") then
			-- the placeholder stays hidden when an owner model is drawn inside it
			ProxyVisibility.SetShown(child, true)
			local pr = child:FindFirstChildOfClass("ProximityPrompt")
			if pr then
				pr.Enabled = true
			end
		end
	end
end

local function restartMatch(initiatedBy: Player?)
	MatchStateLogic.Reset(matchState, Config)
	InventoryLogic.Reset(inventoryState)
	ShelterLogic.Reset(shelterState, Config)
	ProductionLogic.Reset(productionState, Config)
	ExpeditionLogic.Reset(expeditionState, Config)
	TradeLogic.Reset(tradeState, Config)
	SurvivorRegistry.Reset(survivorRegistry, Config)
	RationLogic.Reset(rationSession)
	DoorWindowLogic.Reset(doorWindowState)
	world.DroppedItemsFolder:ClearAllChildren()
	resetExpeditionSiteVisuals()

	for _, player in ipairs(Players:GetPlayers()) do
		-- Composition is unlocked after Reset; every connected player is an admitted participant.
		if refusedPlayers[player] then
			continue
		end
		local rec = SurvivorRegistry.EnsureHumanSurvivor(survivorRegistry, player.UserId, player.Name, Config, 0) :: any
		local pk = getPlayerKey(player)
		if not table.find(playerJoinOrder, pk) then
			table.insert(playerJoinOrder, pk)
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
		applySurvivorToHumanoid(player, rec.Survival)
	end
	ShelterLogic.AssignHostIfNeeded(shelterState, playerJoinOrder)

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

	notifyAll("Match restarted by " .. (if initiatedBy then initiatedBy.Name else "Server") .. "! Day 0 Supermarket collection begins.", "Info")
	broadcastState()
end

-- Helper to apply Dawn Ration confirmation consequences & transition to Day
local function executeDawnRationConfirm(actorPlayer: Player?, isFallback: boolean)
	local actorKey = if actorPlayer then getPlayerKey(actorPlayer) else nil
	local res = RationLogic.ConfirmDistribution(
		rationSession,
		actorKey,
		isFallback,
		SurvivorRegistry,
		survivorRegistry,
		InventoryLogic,
		inventoryState,
		ShelterLogic,
		shelterState,
		ItemCatalog,
		Config,
		matchState
	)
	if not res.Success then
		if actorPlayer then
			notifyPlayer(actorPlayer, res.Message, "Warning")
		end
		return
	end

	local boundary = res.BoundaryResult
	if boundary then
		for _, player in ipairs(Players:GetPlayers()) do
			local rec = SurvivorRegistry.GetByUserId(survivorRegistry, player.UserId)
			if rec then
				applySurvivorToHumanoid(player, rec.Survival)
				local sum = boundary.Summaries[rec.SurvivorId]
				if sum then
					if sum.Died then
						notifyPlayer(player, "You perished: " .. (sum.DeathReason or "Neglect"), "Danger")
					elseif sum.MissedFood or sum.MissedWater then
						local parts = {}
						if sum.MissedFood then table.insert(parts, "Missed Food (-30% Max HP, -1E)") end
						if sum.MissedWater then table.insert(parts, "Missed Water (-40% Max Stamina, -1E)") end
						notifyPlayer(player, "Dawn ration status: " .. table.concat(parts, ", "), "Warning")
					else
						notifyPlayer(player, "Dawn rations received! Energy renewed.", "Success")
					end
				end
			end
		end

		for sid, sum in pairs(boundary.Summaries) do
			local rec = SurvivorRegistry.Get(survivorRegistry, sid)
			if rec and rec.SurvivorType == "NPC" then
				if sum.Died then
					notifyAll(string.format("%s (%s) perished: %s", rec.DisplayName, rec.Profession, tostring(sum.DeathReason or "Neglect")), "Danger")
				elseif sum.MissedFood or sum.MissedWater then
					notifyAll(string.format("%s missed dawn rations (Energy: %dE).", rec.DisplayName, rec.MaxEnergy), "Warning")
				end
			end
		end

		ExpeditionLogic.CleanupDeadNpcRuns(expeditionState, survivorRegistry)
		syncNPCVisuals()

		if boundary.TotalHumans > 0 and not boundary.AnyHumanAlive and matchState.Phase ~= Config.Phases.MatchEnd then
			local reason = "All human survivors perished from lack of food or water."
			MatchStateLogic.EndMatch(matchState, "Defeat", reason, Config)
			applyLightingForPhase(Config.Phases.MatchEnd)
			notifyAll(reason, "Danger")
			broadcastState()
			return
		end
	end

	MatchStateLogic.CompleteDawnRation(matchState, Config)
	applyLightingForPhase(Config.Phases.Day)
	syncShelterVisuals()
	notifyAll(res.Message .. " Daytime begins!", if res.Failures and #res.Failures > 0 then "Warning" else "Success")
	broadcastState()
end

-- Container, Refrigerator, Door & Window Prompts
for containerId, rig in pairs(world.Containers) do
	bindInteraction(rig.Prompt, function(player: Player)
		local ok, reason = validateContainerAccess(player, containerId, true)
		if not ok then
			notifyPlayer(player, reason, "Warning")
			return
		end
		ContainerOpenedRemote:FireClient(player, containerId)
		notifyPlayer(player, "Opened " .. rig.DisplayName .. ".", "Info")
		broadcastState()
	end)
end

if world.RefrigeratorPrompt then
	bindInteraction(world.RefrigeratorPrompt, function(player: Player)
		local ok, reason = validateContainerAccess(player, Config.PrimaryStorageContainerId, false)
		if not ok then
			notifyPlayer(player, reason, "Warning")
			return
		end
		ContainerOpenedRemote:FireClient(player, Config.PrimaryStorageContainerId)
		notifyPlayer(player, "Refrigerator has no power (acts as ordinary shared Base Storage while electricity is unavailable).", "Info")
		broadcastState()
	end)
end

-- C6 (0.7.3.1): server-owned lock lifecycle. F starts a Lock/Unlock with a token; the server
-- completes it itself after Config.DoorWindow.LockDurationSeconds, re-validating that the same
-- survivor is still alive, close by and that the interaction was not cancelled or replaced.
local function getDoorWindowTargetPosition(targetType: string, targetId: string): Vector3?
	if targetType == "Door" and world.Doors[targetId] then
		return world.Doors[targetId].Part.Position
	elseif targetType == "Window" and world.Windows[targetId] then
		return world.Windows[targetId].GlassPart.Position
	end
	return nil
end

local function finishLockInteraction(player: Player, targetType: "Door" | "Window", targetId: string, token: number)
	local key = getPlayerKey(player)
	local targetPos = getDoorWindowTargetPosition(targetType, targetId)
	local stillValid = player.Parent == Players
		and isPlayerAliveAndActive(player)
		and targetPos ~= nil
		and isWithinDistance(player, targetPos :: Vector3, Config.World.MaxInteractDistance)
	if not stillValid then
		DoorWindowLogic.CancelInteraction(doorWindowState, key, targetType, targetId, matchState)
		if player.Parent == Players then
			notifyPlayer(player, "Lock interaction interrupted.", "Warning")
		end
		broadcastState()
		return
	end
	local ok, msg = DoorWindowLogic.CompleteInteraction(
		doorWindowState, key, targetType, targetId, os.clock(), Config.DoorWindow.LockDurationSeconds, matchState, token
	)
	if ok then
		syncWindowVisuals()
		syncShelterVisuals()
		notifyAll(player.Name .. ": " .. msg, "Info")
	end
	broadcastState()
end

local function beginLockInteraction(player: Player, targetType: "Door" | "Window", targetId: string, action: DoorWindowLogic.LockAction)
	local ok, msg, token = DoorWindowLogic.StartInteraction(doorWindowState, getPlayerKey(player), targetType, targetId, action, os.clock(), matchState)
	notifyPlayer(player, msg, if ok then "Info" else "Warning")
	if not ok or not token then
		return
	end
	broadcastState()
	local t = token :: number
	task.delay(Config.DoorWindow.LockDurationSeconds, function()
		finishLockInteraction(player, targetType, targetId, t)
	end)
end

for doorId, rig in pairs(world.Doors) do
	bindInteraction(rig.Prompt, function(player: Player)
		if not isPlayerAliveAndActive(player) then
			return
		end
		local ok, msg = DoorWindowLogic.ToggleDoorOpen(doorWindowState, doorId, matchState)
		if ok then
			syncWindowVisuals()
			notifyPlayer(player, msg, "Info")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	end)

	bindInteraction(rig.LockPrompt, function(player: Player)
		local door = doorWindowState.Doors[doorId]
		if not door or not isPlayerAliveAndActive(player) then
			return
		end
		beginLockInteraction(player, "Door", doorId, if door.LockState == "Locked" then "Unlock" else "Lock")
	end)
end

for windowId, rig in pairs(world.Windows) do
	-- E: open/close only (locked, barricaded or busy windows cannot be opened)
	bindInteraction(rig.Prompt, function(player: Player)
		if not isPlayerAliveAndActive(player) then
			return
		end
		local ok, msg = DoorWindowLogic.ToggleWindowOpen(matchState, shelterState, windowId)
		if ok then
			syncWindowVisuals()
			syncShelterVisuals()
			notifyAll(player.Name .. ": " .. msg, "Info")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	end)

	-- F: lock/unlock only
	bindInteraction(rig.LockPrompt, function(player: Player)
		local win = matchState.Windows[windowId]
		if not win or not isPlayerAliveAndActive(player) then
			return
		end
		beginLockInteraction(player, "Window", windowId, if win.LockState == "Locked" then "Unlock" else "Lock")
	end)
end

-- Dawn Ration Distribution Remote (0.7.1: Mandatory host-controlled dawn allocation)
RequestRationActionRemote.OnServerEvent:Connect(function(player: Player, payload: unknown)
	if not checkRateLimit(player, "Ration") or typeof(payload) ~= "table" or matchState.Phase ~= Config.Phases.DawnRation then
		return
	end
	local action = (payload :: any).Action
	if typeof(action) ~= "string" then
		return
	end
	local key = getPlayerKey(player)
	if action == "UpdateDraft" then
		local targetSid = (payload :: any).TargetSurvivorId
		local category = (payload :: any).Category
		local assigned = (payload :: any).Assigned == true
		if typeof(targetSid) ~= "string" or (category ~= "Food" and category ~= "Water") then
			return
		end
		local ok, msg = RationLogic.UpdateDraft(rationSession, key, targetSid, category, assigned, ShelterLogic, shelterState, survivorRegistry)
		if not ok then
			notifyPlayer(player, msg, "Warning")
		end
		broadcastState()
	elseif action == "SuggestAll" then
		if not ShelterLogic.IsHost(shelterState, key) then
			notifyPlayer(player, "Only the shelter host can modify daily ration distribution.", "Warning")
			return
		end
		local f, w = RationLogic.ApplySuggestedDistribution(
			rationSession, survivorRegistry, InventoryLogic, inventoryState, ShelterLogic, shelterState, ItemCatalog, matchState
		)
		notifyPlayer(player, string.format("Suggested allocation: %d Food, %d Water (review and confirm).", f, w), "Info")
		broadcastState()
	elseif action == "Confirm" then
		executeDawnRationConfirm(player, false)
	end
end)

-- Door & Window Locking / Minigame Lifecycle Remote (0.7.1 foundation for Claude/Astra)
RequestDoorWindowActionRemote.OnServerEvent:Connect(function(player: Player, payload: unknown)
	if not checkRateLimit(player, "DoorWindow") or typeof(payload) ~= "table" or matchState.Phase == Config.Phases.MatchEnd then
		return
	end
	if not isPlayerAliveAndActive(player) then
		return
	end
	local action = (payload :: any).Action
	local targetType = (payload :: any).TargetType
	local targetId = (payload :: any).TargetId
	if typeof(action) ~= "string" or (targetType ~= "Door" and targetType ~= "Window") or typeof(targetId) ~= "string" then
		return
	end
	local targetPos: Vector3? = nil
	if targetType == "Door" and world.Doors[targetId] then
		targetPos = world.Doors[targetId].Part.Position
	elseif targetType == "Window" and world.Windows[targetId] then
		targetPos = world.Windows[targetId].GlassPart.Position
	end
	if not targetPos or not isWithinDistance(player, targetPos, Config.World.MaxInteractDistance) then
		notifyPlayer(player, "Move closer to interact.", "Warning")
		return
	end

	local key = getPlayerKey(player)
	if not isPlayerAliveAndActive(player) then
		return
	end
	if action == "Start" then
		local lockAction = (payload :: any).LockAction
		if lockAction ~= "Lock" and lockAction ~= "Unlock" then
			return
		end
		beginLockInteraction(player, targetType, targetId, lockAction)
	elseif action == "Complete" then
		-- Client "Success" is never trusted: a failed minigame is a cancel; a success only commits
		-- once the server-side minimum duration has elapsed (the server also auto-completes).
		if (payload :: any).Success ~= true then
			if DoorWindowLogic.CancelInteraction(doorWindowState, key, targetType, targetId, matchState) then
				broadcastState()
			end
			return
		end
		local ok, msg = DoorWindowLogic.CompleteInteraction(
			doorWindowState, key, targetType, targetId, os.clock(), Config.DoorWindow.LockDurationSeconds, matchState
		)
		if ok then
			syncWindowVisuals()
			syncShelterVisuals()
			notifyAll(player.Name .. ": " .. msg, "Info")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	elseif action == "Cancel" then
		local ok, msg = DoorWindowLogic.CancelInteraction(doorWindowState, key, targetType, targetId, matchState)
		if ok then
			notifyPlayer(player, msg, "Info")
			broadcastState()
		end
	end
end)

-- Ordinary manual Eat/Drink disabled in 0.7.1 (food & water consumption happens strictly via Dawn Rationing)
RequestConsumeRemote.OnServerEvent:Connect(function(player: Player, _category: unknown)
	if not checkRateLimit(player, "Consume") then
		return
	end
	notifyPlayer(player, "Food and water are distributed by the host during Dawn Rationing.", "Warning")
end)

-- Inventory Action Remote
RequestInventoryActionRemote.OnServerEvent:Connect(function(player: Player, payload: unknown)
	if not checkRateLimit(player, "Inventory") or typeof(payload) ~= "table" or matchState.Phase == Config.Phases.MatchEnd then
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
		local eid, qty = (payload :: any).EntryId, (payload :: any).Quantity
		if typeof(eid) ~= "string" or typeof(qty) ~= "number" then return end
		local rp = getPlayerRootPart(player)
		if not rp then return end
		-- C5: find a real floor (downward raycast) BEFORE removing anything from the backpack
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { player.Character :: Instance, world.DroppedItemsFolder }
		params.RespectCanCollide = true
		local look = rp.CFrame.LookVector
		local dx, dy, dz = InventoryLogic.ComputeDropPosition(
			{ X = rp.Position.X, Y = rp.Position.Y, Z = rp.Position.Z },
			{ X = look.X, Z = look.Z },
			Config.Security.MaxDropOffset,
			Config.Security.DropFloorSearchUp,
			Config.Security.DropFloorSearchDown,
			function(fx, fy, fz, tx, ty, tz)
				local from = Vector3.new(fx, fy, fz)
				return workspace:Raycast(from, Vector3.new(tx, ty, tz) - from, params) == nil
			end,
			function(x, fromY, z, length)
				local hit = workspace:Raycast(Vector3.new(x, fromY, z), Vector3.new(0, -length, 0), params)
				return if hit then hit.Position.Y else nil
			end
		)
		if not dx then
			notifyPlayer(player, "There is no floor here to put that down.", "Warning")
			return
		end
		local ok, msg, dropped = InventoryLogic.DropFromBackpack(inventoryState, key, eid, qty, ItemCatalog)
		if ok and dropped then
			local dropPos = Vector3.new(dx :: number, dy :: number, dz :: number)
			local part, pr = WorldBuilder.SpawnDroppedItem(world.DroppedItemsFolder, dropped.DropId, dropped.ItemId, dropped.Quantity, dropped.TopPortions, dropPos)
			if part and pr then bindDroppedItemPrompt(part, pr, dropped.DropId) end
			notifyPlayer(player, msg, "Info")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	elseif action == "Deposit" then
		local cid, eid, qty = (payload :: any).ContainerId, (payload :: any).EntryId, (payload :: any).Quantity
		if typeof(cid) ~= "string" or typeof(eid) ~= "string" or typeof(qty) ~= "number" then return end
		local aOk, aMsg = validateContainerAccess(player, cid, false)
		if not aOk then notifyPlayer(player, aMsg, "Warning"); return end
		local ok, msg = InventoryLogic.TransferBackpackToContainer(inventoryState, key, cid, eid, qty, ItemCatalog)
		notifyPlayer(player, msg, if ok then "Success" else "Warning")
		if ok then broadcastState() end
	elseif action == "DepositAll" then
		local cid = (payload :: any).ContainerId
		if typeof(cid) ~= "string" then return end
		local aOk, aMsg = validateContainerAccess(player, cid, false)
		if not aOk then notifyPlayer(player, aMsg, "Warning"); return end
		local dep, _, msg = InventoryLogic.DepositAllBackpackToContainer(inventoryState, key, cid, ItemCatalog)
		notifyPlayer(player, msg, if dep > 0 then "Success" else "Warning")
		if dep > 0 then broadcastState() end
	elseif action == "Withdraw" then
		local cid, eid, qty = (payload :: any).ContainerId, (payload :: any).EntryId, (payload :: any).Quantity
		if typeof(cid) ~= "string" or typeof(eid) ~= "string" or typeof(qty) ~= "number" then return end
		local aOk, aMsg = validateContainerAccess(player, cid, false)
		if not aOk then notifyPlayer(player, aMsg, "Warning"); return end
		local ok, msg = InventoryLogic.TransferContainerToBackpack(inventoryState, key, cid, eid, qty, ItemCatalog)
		notifyPlayer(player, msg, if ok then "Success" else "Warning")
		if ok then broadcastState() end
	elseif action == "TransferContainer" then
		local fid, tid, eid, qty = (payload :: any).FromContainerId, (payload :: any).ToContainerId, (payload :: any).EntryId, (payload :: any).Quantity
		if typeof(fid) ~= "string" or typeof(tid) ~= "string" or typeof(eid) ~= "string" or typeof(qty) ~= "number" then return end
		local fOk, fMsg = validateContainerAccess(player, fid, false)
		if not fOk then notifyPlayer(player, fMsg, "Warning"); return end
		local tOk, tMsg = validateContainerAccess(player, tid, false)
		if not tOk then notifyPlayer(player, tMsg, "Warning"); return end
		local ok, msg = InventoryLogic.TransferContainerToContainer(inventoryState, fid, tid, eid, qty, ItemCatalog)
		notifyPlayer(player, msg, if ok then "Success" else "Warning")
		if ok then broadcastState() end
	elseif action == "TransferPlayer" then
		local tuid, eid, qty = (payload :: any).TargetUserId, (payload :: any).EntryId, (payload :: any).Quantity
		if typeof(tuid) ~= "number" or typeof(eid) ~= "string" or typeof(qty) ~= "number" then return end
		local tp = Players:GetPlayerByUserId(tuid)
		if not tp or tp == player or not isPlayerAliveAndActive(tp) then notifyPlayer(player, "Target player unavailable.", "Warning"); return end
		local tr = getPlayerRootPart(tp)
		if not tr or not isWithinDistance(player, tr.Position, Config.Security.MaxPlayerTransferDistance) then notifyPlayer(player, "Target player is too far away.", "Warning"); return end
		local ok, msg = InventoryLogic.TransferPlayerToPlayer(inventoryState, key, getPlayerKey(tp), eid, qty, ItemCatalog)
		if ok then
			notifyPlayer(player, msg .. " to " .. tp.Name, "Success")
			notifyPlayer(tp, player.Name .. " gave you an item.", "Info")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	elseif action == "ConsumeEntry" then
		notifyPlayer(player, "Food and water cannot be consumed manually outside Dawn Rationing.", "Warning")
		return
	elseif action == "ReserveMaterialsTest" or action == "ReleaseReservation" or action == "CommitReservation" then
		if not isAuthorizedDev(player) then
			notifyPlayer(player, "Unauthorized: debug reservation actions require developer authorization.", "Warning")
			return
		end
		if action == "ReserveMaterialsTest" then
			if not isInShelterPhase() then return end
			local rawReqs = (payload :: any).Requirements
			if typeof(rawReqs) ~= "table" or #rawReqs == 0 then return end
			local reqs: { InventoryLogic.ReservationRequirement } = {}
			for _, r in ipairs(rawReqs) do
				if typeof(r) == "table" and typeof(r.Quantity) == "number" then
					table.insert(reqs, { ItemId = if typeof(r.ItemId) == "string" then r.ItemId else nil, Category = if typeof(r.Category) == "string" then r.Category else nil, Tag = if typeof(r.Tag) == "string" then r.Tag else nil, Quantity = r.Quantity, Reusable = r.Reusable == true })
				end
			end
			if #reqs == 0 then return end
			local ok, msg = InventoryLogic.ReserveResources(inventoryState, tostring((payload :: any).Label or "Dev Test Task"), reqs, ItemCatalog, getContainerAccessFilter())
			notifyPlayer(player, msg, if ok then "Success" else "Warning")
			if ok then broadcastState() end
		elseif action == "ReleaseReservation" then
			local rid = (payload :: any).ReservationId
			if typeof(rid) ~= "string" then return end
			local ok, msg = InventoryLogic.ReleaseReservation(inventoryState, rid)
			notifyPlayer(player, msg, if ok then "Info" else "Warning")
			if ok then broadcastState() end
		elseif action == "CommitReservation" then
			local rid = (payload :: any).ReservationId
			if typeof(rid) ~= "string" then return end
			local ok, msg = InventoryLogic.CommitReservation(inventoryState, rid, ItemCatalog, getContainerAccessFilter())
			notifyPlayer(player, msg, if ok then "Success" else "Warning")
			if ok then broadcastState() end
		end
	end
end)

-- Shelter Management, Upgrades & Maintenance Remote (with Labor & Energy)
-- C7 (0.7.3.1, owner decision): every player controls their own labor; nobody spends another
-- human's Energy. NPC labor is directed by the host only. An invalid selection (another player,
-- an offline, dead or absent survivor) is refused with a reason; nothing is substituted.
local function resolveContributors(player: Player, raw: unknown): { string }?
	local isHost = ShelterLogic.IsHost(shelterState, getPlayerKey(player))
	local ids, err = SurvivorRegistry.ValidateLaborContributors(survivorRegistry, player.UserId, isHost, raw)
	if not ids then
		notifyPlayer(player, "Crew refused: " .. (err or "invalid selection") .. ".", "Warning")
	end
	return ids
end

-- Shelter actions that touch base resources or shelter labor need physical presence at home (C1).
local SHELTER_ACTIONS_REQUIRING_HOME = {
	ApplyUpgrade = true,
	StartProject = true,
	ContributeProject = true,
	CancelProject = true,
	ApplyMaintenance = true,
	RemoveDefense = true,
}

RequestShelterActionRemote.OnServerEvent:Connect(function(player: Player, payload: unknown)
	if not checkRateLimit(player, "Shelter") or typeof(payload) ~= "table" or matchState.Phase == Config.Phases.MatchEnd then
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
	if SHELTER_ACTIONS_REQUIRING_HOME[action] then
		local homeOk, homeMsg = validateAtHomeBase(player)
		if not homeOk then
			notifyPlayer(player, homeMsg, "Warning")
			return
		end
	end

	if action == "ApplyUpgrade" then
		local upgradeId = (payload :: any).UpgradeId
		if typeof(upgradeId) ~= "string" then return end
		local contributors = resolveContributors(player, (payload :: any).ContributorIds)
		if not contributors then return end
		local ok, msg = ShelterLogic.ApplyUpgrade(
			shelterState,
			InventoryLogic,
			inventoryState,
			upgradeId,
			key,
			ItemCatalog,
			Config,
			matchState,
			SurvivorRegistry,
			survivorRegistry,
			contributors
		)
		if ok then
			syncShelterVisuals()
			notifyAll(player.Name .. ": " .. msg, "Success")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	elseif action == "StartProject" then
		if not isInShelterPhase() then return end
		local pKind = (payload :: any).ProjectKind
		local targetId = (payload :: any).TargetId
		local defenseKind = if typeof((payload :: any).DefenseKind) == "string" then (payload :: any).DefenseKind else nil
		if typeof(pKind) ~= "string" or typeof(targetId) ~= "string" then return end
		local ok, msg = ShelterLogic.StartConstructionProject(
			shelterState, InventoryLogic, inventoryState, pKind :: any, targetId, key, ItemCatalog, Config, matchState, defenseKind
		)
		if ok then
			syncShelterVisuals()
			notifyAll(player.Name .. ": " .. msg, "Success")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	elseif action == "ContributeProject" then
		if not isInShelterPhase() then return end
		local projectId = (payload :: any).ProjectId
		local laborAmt = if typeof((payload :: any).LaborAmount) == "number" then (payload :: any).LaborAmount else nil
		if typeof(projectId) ~= "string" then return end
		local contributors = resolveContributors(player, (payload :: any).ContributorIds)
		if not contributors then return end
		local ok, msg = ShelterLogic.ContributeProjectLabor(
			shelterState, InventoryLogic, inventoryState, projectId, contributors, laborAmt,
			ItemCatalog, Config, matchState, SurvivorRegistry, survivorRegistry
		)
		if ok then
			syncWindowVisuals()
			syncShelterVisuals()
			notifyAll(player.Name .. ": " .. msg, "Success")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	elseif action == "CancelProject" then
		if not isInShelterPhase() then return end
		local projectId = (payload :: any).ProjectId
		if typeof(projectId) ~= "string" then return end
		local ok, msg = ShelterLogic.CancelConstructionProject(
			shelterState, InventoryLogic, inventoryState, projectId, key, SurvivorRegistry, survivorRegistry
		)
		if ok then
			syncShelterVisuals()
			notifyAll(player.Name .. ": " .. msg, "Info")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	elseif action == "RemoveDefense" then
		local defenseKind = (payload :: any).DefenseKind
		local targetId = (payload :: any).TargetId
		if typeof(defenseKind) ~= "string" or typeof(targetId) ~= "string" then return end
		local ok, msg = ShelterLogic.RemoveDefense(shelterState, defenseKind, targetId, key)
		if ok then
			syncWindowVisuals()
			syncShelterVisuals()
			notifyAll(player.Name .. ": " .. msg, "Info")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	elseif action == "ApplyMaintenance" then
		if not isInShelterPhase() then return end
		local roomId = (payload :: any).RoomId
		if typeof(roomId) ~= "string" then return end
		local contributors = resolveContributors(player, (payload :: any).ContributorIds)
		if not contributors then return end
		local ok, msg = ShelterLogic.ApplyRoomMaintenance(
			shelterState,
			InventoryLogic,
			inventoryState,
			roomId,
			key,
			ItemCatalog,
			Config,
			matchState,
			SurvivorRegistry,
			survivorRegistry,
			contributors
		)
		if ok then
			syncShelterVisuals()
			notifyAll(player.Name .. ": " .. msg, "Success")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	elseif action == "DevSetRoomCondition" then
		if not isAuthorizedDev(player) then notifyPlayer(player, "Unauthorized: dev-only action.", "Warning"); return end
		local rid, cond = (payload :: any).RoomId, (payload :: any).Condition
		if typeof(rid) ~= "string" or typeof(cond) ~= "string" then return end
		local ok, msg = ShelterLogic.SetRoomCondition(shelterState, rid, cond)
		if ok then syncShelterVisuals(); notifyAll("[Dev] " .. msg, "Warning"); broadcastState()
		else notifyPlayer(player, msg, "Warning") end
	elseif action == "DevUnlockRoom" then
		if not isAuthorizedDev(player) then notifyPlayer(player, "Unauthorized: dev-only action.", "Warning"); return end
		local rid = (payload :: any).RoomId
		if typeof(rid) ~= "string" then return end
		local ok, msg = ShelterLogic.UnlockRoom(shelterState, rid)
		if ok then syncShelterVisuals(); notifyAll("[Dev] " .. msg, "Success"); broadcastState()
		else notifyPlayer(player, msg, "Warning") end
	elseif action == "SetAutoRation" then
		if not ShelterLogic.IsHost(shelterState, key) then
			notifyPlayer(player, "Only the shelter host can toggle Auto-Rationing.", "Warning")
			return
		end
		matchState.AutoRationEnabled = (payload :: any).Enabled == true
		notifyAll("Auto-Rationing " .. (if matchState.AutoRationEnabled then "ENABLED" else "DISABLED") .. " by " .. player.Name, "Info")
		broadcastState()
	elseif action == "SetEpisodeMode" then
		if not ShelterLogic.IsHost(shelterState, key) then
			notifyPlayer(player, "Only the shelter host can change episode duration.", "Warning")
			return
		end
		local mode = (payload :: any).Mode
		if typeof(mode) ~= "string" then return end
		local ok, msg = MatchStateLogic.SetEpisodeMode(matchState, mode, Config)
		notifyAll(msg, if ok then "Info" else "Warning")
		if ok then broadcastState() end
	elseif action == "SetThreatsEnabled" then
		if not isAuthorizedDev(player) then notifyPlayer(player, "Unauthorized: dev-only action.", "Warning"); return end
		matchState.SupernaturalThreatsEnabled = (payload :: any).Enabled == true
		notifyAll("[Dev] Supernatural Threats: " .. (if matchState.SupernaturalThreatsEnabled then "ENABLED" else "DISABLED (Sandbox)"), "Info")
		broadcastState()
	end
end)

-- Survivors, Individual Rationing, Labor Assignments & Recruitment Remote (Version 0.4.0)
RequestSurvivorActionRemote.OnServerEvent:Connect(function(player: Player, payload: unknown)
	if not checkRateLimit(player, "Survivor") or typeof(payload) ~= "table" or matchState.Phase == Config.Phases.MatchEnd then
		return
	end
	if not isPlayerAliveAndActive(player) then
		notifyPlayer(player, "Dead survivors cannot perform survivor management.", "Warning")
		return
	end
	local action = (payload :: any).Action
	if typeof(action) ~= "string" then
		return
	end
	local key = getPlayerKey(player)

	if action == "RationSurvivor" then
		notifyPlayer(player, "Food and water are distributed by the host during Dawn Rationing.", "Warning")
		return
	elseif action == "SetAssignment" then
		if not isInShelterPhase() then return end
		local targetSid = (payload :: any).TargetSurvivorId
		local assignment = (payload :: any).Assignment
		local roomId = if typeof((payload :: any).RoomId) == "string" then (payload :: any).RoomId else nil
		if typeof(targetSid) ~= "string" or typeof(assignment) ~= "string" then return end
		local permOk, permMsg = SurvivorRegistry.CanDirectSurvivor(
			survivorRegistry, player.UserId, targetSid, ShelterLogic.IsHost(shelterState, key)
		)
		if not permOk then
			notifyPlayer(player, permMsg, "Warning")
			return
		end
		local ok, msg = SurvivorRegistry.SetAssignment(
			survivorRegistry,
			targetSid,
			assignment,
			roomId,
			shelterState,
			ShelterLogic,
			matchState
		)
		if ok then
			ExpeditionLogic.CleanupDeadNpcRuns(expeditionState, survivorRegistry)
	syncNPCVisuals()
			notifyAll(msg, "Info")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	elseif action == "AcceptCandidate" then
		if not isInShelterPhase() then return end
		local ok, msg = SurvivorRegistry.AcceptCandidate(survivorRegistry, key, shelterState, ShelterLogic, Config, matchState)
		if ok then
			ExpeditionLogic.CleanupDeadNpcRuns(expeditionState, survivorRegistry)
	syncNPCVisuals()
			notifyAll(player.Name .. ": " .. msg, "Success")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	elseif action == "RefuseCandidate" then
		if not isInShelterPhase() then return end
		local ok, msg = SurvivorRegistry.RefuseCandidate(survivorRegistry, key, shelterState, ShelterLogic)
		notifyAll(player.Name .. ": " .. msg, "Info")
		if ok then broadcastState() end
	elseif action == "DevSpawnCandidate" then
		if not isAuthorizedDev(player) then
			notifyPlayer(player, "Unauthorized: dev candidate spawn is restricted.", "Warning")
			return
		end
		local ok, msg = SurvivorRegistry.SpawnCandidate(survivorRegistry, matchState.DayNumber, Config)
		notifyAll(msg, if ok then "Info" else "Warning")
		if ok then broadcastState() end
	end
end)

-- Production Remote (Garden planting/harvesting & Water Collector transfer — Version 0.5.0)
RequestProductionActionRemote.OnServerEvent:Connect(function(player: Player, payload: unknown)
	if not checkRateLimit(player, "Production") or typeof(payload) ~= "table" or matchState.Phase == Config.Phases.MatchEnd then
		return
	end
	local homeOk, homeMsg = validateAtHomeBase(player) -- C1: base resources only at home
	if not homeOk then
		if isInShelterPhase() then
			notifyPlayer(player, homeMsg, "Warning")
		end
		return
	end
	local action = (payload :: any).Action
	if typeof(action) ~= "string" then return end

	if action == "PlantGarden" then
		local contributors = resolveContributors(player, (payload :: any).ContributorIds)
		if not contributors then return end
		local ok, msg = ProductionLogic.PlantGardenPlot(
			productionState, shelterState, ShelterLogic, InventoryLogic, inventoryState,
			SurvivorRegistry, survivorRegistry, contributors, ItemCatalog, Config, matchState
		)
		if ok then
			syncShelterVisuals()
			notifyAll(player.Name .. ": " .. msg, "Success")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	elseif action == "HarvestGarden" then
		local plotId = (payload :: any).PlotId
		local targetCid = (payload :: any).TargetContainerId
		if typeof(plotId) ~= "string" or typeof(targetCid) ~= "string" then return end
		local ok, msg = ProductionLogic.HarvestGardenPlot(
			productionState, plotId, targetCid, shelterState, ShelterLogic, InventoryLogic, inventoryState,
			ItemCatalog, Config, matchState
		)
		if ok then
			notifyAll(player.Name .. ": " .. msg, "Success")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	elseif action == "CollectWater" then
		local targetCid = (payload :: any).TargetContainerId
		local amount = (payload :: any).Amount
		if typeof(targetCid) ~= "string" or typeof(amount) ~= "number" then return end
		local ok, msg = ProductionLogic.CollectWaterToContainer(
			productionState, targetCid, amount, shelterState, ShelterLogic, InventoryLogic, inventoryState,
			ItemCatalog, Config, matchState
		)
		if ok then
			notifyAll(player.Name .. ": " .. msg, "Success")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	end
end)

-- Expedition Remote (Physical travel + Timed NPC scavenging — Version 0.6.0)
RequestExpeditionActionRemote.OnServerEvent:Connect(function(player: Player, payload: unknown)
	if not checkRateLimit(player, "Expedition") or typeof(payload) ~= "table" or matchState.Phase == Config.Phases.MatchEnd then
		return
	end
	if not isInShelterPhase() or not isPlayerAliveAndActive(player) then
		return
	end
	local action = (payload :: any).Action
	if typeof(action) ~= "string" then return end
	local humanSid = SurvivorRegistry.MakeHumanId(player.UserId)

	-- C2 (0.7.3.1): the Dossier gives information and directions only. Human departure and
	-- return happen exclusively by physically using the gate / return point (see bindExpeditionPrompts).
	if action == "DepartHuman" then
		notifyPlayer(player, "Walk to the Expedition Departure Gate at the front edge of the property and press E there to depart.", "Info")
	elseif action == "ReturnHuman" then
		notifyPlayer(player, "Walk to the return point at the expedition site and press E there to come home.", "Info")
	elseif action == "StartNpcExpedition" then
		-- C7 (0.7.3.1): only the host sends NPC survivors on expeditions
		if not ShelterLogic.IsHost(shelterState, getPlayerKey(player)) then
			notifyPlayer(player, "Only the shelter host can send survivors on expeditions.", "Warning")
			return
		end
		local npcId = (payload :: any).SurvivorId
		if typeof(npcId) ~= "string" then return end
		local ok, msg = ExpeditionLogic.StartNpcExpedition(
			expeditionState, SurvivorRegistry, survivorRegistry, npcId, matchState.DayNumber, matchState.DevFastMode, Config
		)
		if ok then
			ExpeditionLogic.CleanupDeadNpcRuns(expeditionState, survivorRegistry)
	syncNPCVisuals()
			notifyAll(player.Name .. ": " .. msg, "Success")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	end
end)

-- Basic Barter Trading Remote (Luxury -> Survival Supplies — Version 0.6.0)
RequestTradeActionRemote.OnServerEvent:Connect(function(player: Player, payload: unknown)
	if not checkRateLimit(player, "Trade") or typeof(payload) ~= "table" or matchState.Phase == Config.Phases.MatchEnd then
		return
	end
	local homeOk, homeMsg = validateAtHomeBase(player) -- C1: base resources only at home
	if not homeOk then
		if isInShelterPhase() then
			notifyPlayer(player, homeMsg, "Warning")
		end
		return
	end
	local action = (payload :: any).Action
	if action == "ExecuteTrade" then
		local offerId = (payload :: any).OfferId
		if typeof(offerId) ~= "string" then return end
		local ok, msg = TradeLogic.ExecuteTrade(
			tradeState, offerId, InventoryLogic, inventoryState, ShelterLogic, shelterState, ItemCatalog, Config, matchState
		)
		if ok then
			notifyAll(player.Name .. ": " .. msg, "Success")
			broadcastState()
		else
			notifyPlayer(player, msg, "Warning")
		end
	end
end)

-- Restart & Dev Remotes
RequestRestartRemote.OnServerEvent:Connect(function(player: Player)
	if not checkRateLimit(player, "Restart") then return end
	local allowed = isAuthorizedDev(player)
		or (matchState.Phase == Config.Phases.MatchEnd and Config.Security.AllowRestartOnMatchEnd)
	if not allowed then
		notifyPlayer(player, "Match restart is only allowed at Match End or by an authorized developer.", "Warning")
		return
	end
	restartMatch(player)
end)

RequestDevActionRemote.OnServerEvent:Connect(function(player: Player, action: unknown)
	if not checkRateLimit(player, "Dev") or not isAuthorizedDev(player) or typeof(action) ~= "string" then
		if not isAuthorizedDev(player) then
			notifyPlayer(player, "Unauthorized: developer controls are restricted.", "Warning")
		end
		return
	end
	if action == "ToggleFastMode" then
		matchState.DevFastMode = not matchState.DevFastMode
		if matchState.Phase ~= Config.Phases.MatchEnd then
			local newDur = MatchStateLogic.GetPhaseDuration(matchState.Phase, matchState.DevFastMode, Config, matchState.SupernaturalThreatsEnabled)
			matchState.PhaseTotalDuration = newDur
			matchState.PhaseTimeRemaining = math.min(matchState.PhaseTimeRemaining, newDur)
		end
		notifyAll("Dev Fast Timers " .. (if matchState.DevFastMode then "ENABLED" else "DISABLED") .. " by " .. player.Name, "Info")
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
	elseif action == "AdvanceDevDay" then
		-- Authorized dev multi-day testing: advances to next Dawn Ration phase cleanly without double-charging!
		if isInShelterPhase() then
			matchState.DayNumber += 1
			local prodSum = ProductionLogic.AdvanceDayAtDawn(
				productionState, matchState.DayNumber, shelterState, ShelterLogic, Config, matchState
			)
			MatchStateLogic.SetPhase(matchState, Config.Phases.DawnRation, Config)
			RationLogic.BeginSession(
				rationSession, matchState.DayNumber, survivorRegistry, InventoryLogic, inventoryState, ShelterLogic, shelterState, ItemCatalog, matchState
			)
			applyLightingForPhase(Config.Phases.DawnRation)
			syncShelterVisuals()
			notifyAll(
				string.format(
					"[Dev] Dawn of Day %d! Garden ready: +%d, Water collected: +%d. Confirm Dawn Rations.",
					matchState.DayNumber,
					prodSum.ReadyPlots,
					prodSum.WaterAdded
				),
				"Info"
			)
			broadcastState()
		else
			notifyPlayer(player, "Advance Dev Day works while inside the shelter.", "Warning")
		end
	end
end)

-- Sprint Intent Remote (Server-authoritative physical Stamina — Version 0.7.0)
RequestSprintStateRemote.OnServerEvent:Connect(function(player: Player, wantsSprint: unknown)
	if typeof(wantsSprint) ~= "boolean" then return end
	playerSprintIntent[player.UserId] = wantsSprint
end)

-- Player lifecycle (preserves survivor Energy, Survival, Team & Backpack inventory on disconnect/rejoin!)
local function onPlayerAdded(player: Player)
	local key = getPlayerKey(player)

	-- 0.8.0: only the lobby group enters (outside Studio a player without lobby TeleportData is
	-- refused). Checked before CheckMatchAdmission, which still guards the composition lock.
	local okJoin, joinData = pcall(function()
		return player:GetJoinData()
	end)
	local inGroup, groupRefusal = MatchRoster.Admit(
		matchRoster, player.UserId, if okJoin then joinData else nil, RunService:IsStudio(), os.clock()
	)
	if not inGroup then
		refusedPlayers[player] = true
		player:Kick(groupRefusal)
		return
	end

	-- 0.7.3.1 (owner decision, lobby model): admission is enforced here, before any state is
	-- created. A player who was not a participant when the match composition locked is refused and
	-- removed; original participants reconnect with their saved survivor, backpack and team.
	local admitted, refusal = SurvivorRegistry.CheckMatchAdmission(survivorRegistry, player.UserId)
	if not admitted then
		refusedPlayers[player] = true
		player:Kick(refusal)
		return
	end
	local existingRec = SurvivorRegistry.GetByUserId(survivorRegistry, player.UserId)

	if not table.find(playerJoinOrder, key) then
		table.insert(playerJoinOrder, key)
	end
	ShelterLogic.AssignHostIfNeeded(shelterState, playerJoinOrder)
	InventoryLogic.EnsurePlayer(inventoryState, key)

	local wasOnExpedition = existingRec ~= nil and existingRec.Team == "Expedition"
	local rec = SurvivorRegistry.EnsureHumanSurvivor(survivorRegistry, player.UserId, player.Name, Config, matchState.DayNumber)
	if rec and not wasOnExpedition then
		rec.Location = if matchState.Phase == Config.Phases.DayZero then "Supermarket" else "living_room"
	end

	local function handleCharacter()
		task.wait(0.1)
		local r = SurvivorRegistry.GetByUserId(survivorRegistry, player.UserId)
		if r and not r.Survival.IsAlive then
			applySurvivorToHumanoid(player, r.Survival)
			broadcastState()
			return
		end
		local idx = table.find(Players:GetPlayers(), player) or 1
		if r and r.Team == "Expedition" and matchState.Phase ~= Config.Phases.DayZero and matchState.Phase ~= Config.Phases.MatchEnd then
			local rp = getPlayerRootPart(player)
			if rp then
				rp.CFrame = world.ExpeditionSpawns[((idx - 1) % #world.ExpeditionSpawns) + 1]
			end
		else
			teleportPlayerToCurrentArea(player, idx)
		end
		if r then
			applySurvivorToHumanoid(player, r.Survival)
		end
		broadcastState()
	end

	player.CharacterAdded:Connect(handleCharacter)
	if player.Character then
		task.spawn(handleCharacter)
	end
	task.defer(broadcastState)
end

local function onPlayerRemoving(player: Player)
	playerSprintIntent[player.UserId] = nil
	if refusedPlayers[player] then
		refusedPlayers[player] = nil
		return
	end
	local key = getPlayerKey(player)
	local idx = table.find(playerJoinOrder, key)
	if idx then
		table.remove(playerJoinOrder, idx)
	end
	local prevHost = shelterState.HostPlayerKey
	-- Prefer living connected players for host succession
	local livingOrder: { string } = {}
	for _, pk in ipairs(playerJoinOrder) do
		local uid = tonumber(pk)
		local r = if uid then SurvivorRegistry.GetByUserId(survivorRegistry, uid) else nil
		if r and r.Survival.IsAlive then
			table.insert(livingOrder, pk)
		end
	end
	local candidates = if #livingOrder > 0 then livingOrder else playerJoinOrder
	local newHost = ShelterLogic.OnPlayerDisconnected(shelterState, key, candidates)
	if prevHost == key and newHost then
		notifyAll("Shelter host disconnected — host authority transferred.", "Info")
	end

	-- Cancel any in-progress door/window lock interaction owned by this player
	DoorWindowLogic.CancelAllForPlayer(doorWindowState, key, matchState)

	-- Preserve BOTH SurvivorRegistry record AND Backpack inventory in case the player rejoins mid-match!
	-- (Prevents item loss AND prevents duplicate re-collection; cleared cleanly on Match Reset.)
	SurvivorRegistry.MarkHumanDisconnected(survivorRegistry, player.UserId)
	task.defer(broadcastState)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, p in ipairs(Players:GetPlayers()) do
	onPlayerAdded(p)
end

-- Initial setup
bindPickupPrompts()
bindExpeditionPrompts()
syncWindowVisuals()
syncShelterVisuals()
applyLightingForPhase(matchState.Phase)

-- One step of the match clock: NPC expeditions, phase timers and every phase change (dawn
-- rations with their fallback, production, consumption, night threats, match end). The
-- Heartbeat runs it with real time; 0.7.5 dev mode runs it with paused, faster or jumped time.
local function advanceMatchClock(dt: number)
	-- Step timed NPC expeditions
	if isInShelterPhase() then
		local completedRuns = ExpeditionLogic.StepNpcExpeditions(
			expeditionState, dt, survivorRegistry, InventoryLogic, inventoryState,
			ShelterLogic, shelterState, ItemCatalog, Config, matchState
		)
		if #completedRuns > 0 then
			ExpeditionLogic.CleanupDeadNpcRuns(expeditionState, survivorRegistry)
	syncNPCVisuals()
			for _, run in ipairs(completedRuns) do
				local lootStr = if #run.CollectedItems > 0 then table.concat(run.CollectedItems, ", ") else "nothing"
				local extra = if run.ReturnedToPoolCount > 0 then " (some items left behind: storage full)" else ""
				notifyAll(string.format("%s returned from scavenging with: %s%s", run.DisplayName, lootStr, extra), "Success")
			end
			broadcastState()
		end
	end

	local events = MatchStateLogic.Step(matchState, dt, Config, shelterState.Defenses)

	if events.DawnRationFallbackTriggered then
		executeDawnRationConfirm(nil, true)
	end

	if events.DawnRationStarted then
		local dayNum = events.NewDayNumber or matchState.DayNumber
		if dayNum == 1 and not survivorRegistry.CompositionLocked then
			-- Day 0 -> Day 1 arrival: lock composition, transfer Day 0 backpacks safely to Base Storage, teleport to shelter
			-- S4: composition counts every Day 0 participant (a disconnect at the boundary no longer
			-- grants a Solo companion), and every Day 0 backpack is unloaded, connected or not.
			local mode, companion = SurvivorRegistry.LockMatchComposition(
				survivorRegistry,
				math.max(#Players:GetPlayers(), SurvivorRegistry.GetHumanParticipantCount(survivorRegistry)),
				Config
			)
			for _, sid in ipairs(survivorRegistry.SurvivorOrder) do
				local r = survivorRegistry.Survivors[sid]
				if r and r.SurvivorType == "Human" and r.UserId then
					r.Location = "living_room"
					local xfer = InventoryLogic.TransferAllBackpackToBaseWithOverflow(
						inventoryState, tostring(r.UserId), Config.PrimaryStorageContainerId, ItemCatalog
					)
					local p = Players:GetPlayerByUserId(r.UserId)
					if p and (xfer.TransferredStacks > 0 or xfer.OverflowStacks > 0) then
						notifyPlayer(p, xfer.Message, if xfer.OverflowStacks > 0 then "Warning" else "Info")
					end
				end
			end
			SurvivorRegistry.SpawnCandidate(survivorRegistry, dayNum, Config)
			teleportAllPlayersToCurrentArea()
			if mode == "Solo" and companion then
				notifyAll(string.format("DAY 1 / %d — SHELTER (SOLO): %s joined. Host must confirm Dawn Rations!", matchState.TargetDays, companion.DisplayName), "Info")
			else
				notifyAll(string.format("DAY 1 / %d — SHELTER (CO-OP): Supplies transferred to Base Storage. Host must confirm Dawn Rations!", matchState.TargetDays), "Info")
			end
		elseif events.DawnStarted then
			-- Natural multi-day Dawn (Day 2+): advance single-clock production & resolve overdue expeditions BEFORE Dawn Rationing
			local prodSum = ProductionLogic.AdvanceDayAtDawn(
				productionState, dayNum, shelterState, ShelterLogic, Config, matchState
			)
			local overdueWarnings, overdueIds = ExpeditionLogic.ResolveOverdueHumansAtDawn(
				expeditionState, survivorRegistry, dayNum, Config
			)
			for _, w in ipairs(overdueWarnings) do
				notifyAll(w, "Danger")
			end
			-- C4: only the overdue participants are brought home and unloaded (connected or not)
			for _, sid in ipairs(overdueIds) do
				local r = SurvivorRegistry.Get(survivorRegistry, sid)
				local uid = r and r.UserId
				if uid then
					local p = Players:GetPlayerByUserId(uid)
					if p then
						applySurvivorToHumanoid(p, (r :: any).Survival)
						teleportPlayerToCurrentArea(p, table.find(Players:GetPlayers(), p) or 1)
					end
					InventoryLogic.TransferAllBackpackToBaseWithOverflow(
						inventoryState, tostring(uid), Config.PrimaryStorageContainerId, ItemCatalog
					)
				end
			end
			notifyAll(
				string.format(
					"DAWN OF DAY %d / %d: Garden ready: +%d, Water collected: +%d. Host must confirm Dawn Rations!",
					dayNum,
					matchState.TargetDays,
					prodSum.ReadyPlots,
					prodSum.WaterAdded
				),
				"Info"
			)
		end

		RationLogic.BeginSession(
			rationSession, dayNum, survivorRegistry, InventoryLogic, inventoryState, ShelterLogic, shelterState, ItemCatalog, matchState
		)
		applyLightingForPhase(Config.Phases.DawnRation)
		syncShelterVisuals()
		broadcastState()
	elseif events.PhaseChangedTo then
		applyLightingForPhase(events.PhaseChangedTo)
		if events.PhaseChangedTo == Config.Phases.Sunset then
			syncShelterVisuals()
			local awayNames = {}
			for sid, _ in pairs(expeditionState.ActiveHumanExpeditions) do
				local rec = SurvivorRegistry.Get(survivorRegistry, sid)
				if rec then table.insert(awayNames, rec.DisplayName) end
			end
			if #awayNames > 0 then
				notifyAll("SUNSET WARNING: Return from expedition before night ends (" .. table.concat(awayNames, ", ") .. ")!", "Danger")
			else
				notifyAll("SUNSET: Finish outdoor tasks and check doors & windows before Nightfall.", "Warning")
			end
		elseif events.PhaseChangedTo == Config.Phases.Night then
			syncShelterVisuals()
			if matchState.SupernaturalThreatsEnabled then
				notifyAll("NIGHTFALL: Stay vigilant — monitor doors, windows, and the exterior property!", "Danger")
			else
				notifyAll(string.format("NIGHT %d / %d (SANDBOX): Resting until Dawn...", matchState.DayNumber, matchState.TargetDays), "Info")
			end
		end
		broadcastState()
	end

	if events.ThreatEvent then
		if events.ThreatEvent == "WarningStarted" then
			notifyAll(string.format("WARNING: Knocking and a silhouette at the exposed %s window! Cover it immediately!", matchState.Threat.TargetRoomName or "a"), "Danger")
		elseif events.ThreatEvent == "KnockingBlocked" then
			notifyAll(string.format("Something is knocking outside the %s window... Your covering is holding!", matchState.Threat.TargetRoomName or "Living Room"), "Warning")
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

end

-- 0.7.5 dev mode: DevCommands gets the live state and the same helpers the game uses.
-- Load rebuilds the world from the restored state so every client sees the same thing.
local function captureDevWorld()
	local drops = {}
	for _, part in ipairs(world.DroppedItemsFolder:GetChildren()) do
		local id = part:GetAttribute("DropId")
		if part:IsA("BasePart") and typeof(id) == "string" then
			drops[id] = part.Position
		end
	end
	local positions = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local rp = getPlayerRootPart(p)
		if rp then
			positions[tostring(p.UserId)] = rp.CFrame
		end
	end
	return { DropPositions = drops, PlayerCFrames = positions }
end

local function canLoadDevState(snapState: any): (boolean, string)
	local reg = snapState.Survivors
	for _, p in ipairs(Players:GetPlayers()) do
		if not refusedPlayers[p] and reg.CompositionLocked and reg.Survivors[SurvivorRegistry.MakeHumanId(p.UserId)] == nil then
			return false, p.Name .. " is not a survivor in that saved match, so it cannot be loaded with them here."
		end
	end
	return true, ""
end

local function applyLoadedDevWorld(saved: any)
	-- presence follows who is connected now
	local connected: { [number]: boolean } = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if not refusedPlayers[p] then
			connected[p.UserId] = true
		end
	end
	for _, sid in ipairs(survivorRegistry.SurvivorOrder) do
		local r = survivorRegistry.Survivors[sid]
		if r and r.SurvivorType == "Human" and r.UserId and not connected[r.UserId] then
			SurvivorRegistry.MarkHumanDisconnected(survivorRegistry, r.UserId)
		end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if connected[p.UserId] then
			SurvivorRegistry.EnsureHumanSurvivor(survivorRegistry, p.UserId, p.Name, Config, matchState.DayNumber)
			InventoryLogic.EnsurePlayer(inventoryState, getPlayerKey(p))
		end
	end
	ShelterLogic.AssignHostIfNeeded(shelterState, playerJoinOrder)
	-- a lock in progress belongs to the moment it started
	for _, door in pairs(doorWindowState.Doors) do
		door.ActiveInteraction = nil
	end
	for _, win in pairs(matchState.Windows) do
		win.ActiveInteraction = nil
	end
	-- supermarket shelves: every pickup not yet claimed in the loaded state
	WorldBuilder.SpawnSupermarketPickups(world.PickupsFolder)
	for _, part in ipairs(world.PickupsFolder:GetChildren()) do
		local id = part:GetAttribute("PickupId")
		if typeof(id) == "string" and inventoryState.ClaimedPickups[id] then
			part:Destroy()
		end
	end
	bindPickupPrompts()
	-- expedition site
	for _, child in ipairs(world.ExpeditionPickupsFolder:GetChildren()) do
		if child:IsA("BasePart") then
			local id = child:GetAttribute("PickupId")
			local shown = not (typeof(id) == "string" and expeditionState.CollectedSitePickups[id] == true)
			ProxyVisibility.SetShown(child, shown)
			local pr = child:FindFirstChildOfClass("ProximityPrompt")
			if pr then
				pr.Enabled = shown
			end
		end
	end
	-- items on the floor
	world.DroppedItemsFolder:ClearAllChildren()
	for dropId, d in pairs(inventoryState.DroppedItems) do
		local pos = saved.DropPositions[dropId] or world.ShelterSpawns[1].Position
		local part, pr = WorldBuilder.SpawnDroppedItem(world.DroppedItemsFolder, d.DropId, d.ItemId, d.Quantity, d.TopPortions, pos)
		if part and pr then
			bindDroppedItemPrompt(part, pr, d.DropId)
		end
	end
	-- characters: saved position, else the area their team is in
	for i, p in ipairs(Players:GetPlayers()) do
		local rec = SurvivorRegistry.GetByUserId(survivorRegistry, p.UserId)
		if rec and connected[p.UserId] then
			local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
			if rec.Survival.IsAlive and (not hum or hum.Health <= 0) then
				p:LoadCharacter()
			end
			applySurvivorToHumanoid(p, rec.Survival)
			local rp = getPlayerRootPart(p)
			local cf = saved.PlayerCFrames[tostring(p.UserId)]
			if rp and cf then
				rp.CFrame = cf
			elseif rp and rec.Team == "Expedition" then
				rp.CFrame = world.ExpeditionSpawns[((i - 1) % #world.ExpeditionSpawns) + 1]
			else
				teleportPlayerToCurrentArea(p, i)
			end
		end
	end
	syncWindowVisuals()
	syncShelterVisuals()
	syncNPCVisuals()
	applyLightingForPhase(matchState.Phase)
	broadcastState()
end

DevCommands.Bind({
	remote = RequestDevCommandRemote,
	matchState = matchState,
	inventoryState = inventoryState,
	survivorRegistry = survivorRegistry,
	InventoryLogic = InventoryLogic,
	SurvivorRegistry = SurvivorRegistry,
	ItemCatalog = ItemCatalog,
	roots = {
		Match = matchState,
		Inventory = inventoryState,
		Shelter = shelterState,
		Production = productionState,
		Expedition = expeditionState,
		Trade = tradeState,
		Survivors = survivorRegistry,
		Ration = rationSession,
		DoorWindow = doorWindowState,
	},
	advanceClock = advanceMatchClock,
	restart = function()
		restartMatch(nil)
	end,
	captureWorld = captureDevWorld,
	canLoad = canLoadDevState,
	applyLoadedWorld = applyLoadedDevWorld,
	isAuthorizedDev = isAuthorizedDev,
	checkRateLimit = checkRateLimit,
	broadcast = broadcastState,
	notifyAll = function(msg: string)
		notifyAll(msg, "Info")
	end,
	notifyPlayer = notifyPlayer,
})

-- Main simulation loop
local syncAccumulator = 0
local elapsed = 0

RunService.Heartbeat:Connect(function(dt: number)
	elapsed += dt
	if DoorWindowLogic.ExpireStale(doorWindowState, matchState, os.clock(), Config.DoorWindow.MaxInteractionAgeSeconds) > 0 then
		broadcastState()
	end
	syncAccumulator += dt

	-- Step server-authoritative physical Stamina & Sprint WalkSpeed (independent of daily labor Energy!)
	if matchState.Phase ~= Config.Phases.MatchEnd then
		for _, p in ipairs(Players:GetPlayers()) do
			local rec = SurvivorRegistry.GetByUserId(survivorRegistry, p.UserId)
			local char = p.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if rec and hum and rec.Survival.IsAlive then
				-- 0.7.2: Humanoid.MoveDirection is not replicated to the server (always 0 here), which kept
				-- sprint from ever engaging; use the replicated horizontal velocity instead.
				local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
				local v = if root then root.AssemblyLinearVelocity else Vector3.zero
				local moving = Vector3.new(v.X, 0, v.Z).Magnitude > 2
				local wantsSprint = (playerSprintIntent[p.UserId] == true) and moving
				local isSprinting = SurvivalLogic.StepStamina(rec.Survival, dt, wantsSprint, Config.Stamina)
				hum.WalkSpeed = if isSprinting then Config.Stamina.SprintSpeed else Config.Stamina.WalkSpeed
			end
		end
	end

	-- 0.8.0: Day 0 waits for the lobby group (all in, or Config.Lobby.GroupWaitSeconds after the
	-- first arrival) so the composition at the Day 1 lock counts the whole group.
	local holding = matchState.Phase == Config.Phases.DayZero
		and MatchRoster.IsHolding(matchRoster, os.clock(), Config.Lobby.GroupWaitSeconds)
	if holding then
		if not groupHoldAnnounced then
			groupHoldAnnounced = true
			notifyAll(string.format("Waiting for your group (%d/%d)...", MatchRoster.ArrivedCount(matchRoster), #matchRoster.ExpectedOrder), "Info")
		end
	else
		if groupHoldAnnounced and matchRoster.HoldReleased then
			groupHoldAnnounced = false
			notifyAll(string.format("Group ready (%d/%d). Day 0 begins.", MatchRoster.ArrivedCount(matchRoster), #matchRoster.ExpectedOrder), "Info")
		end
		advanceMatchClock(dt * DevCommands.GetTimeScale())
	end

	updateThreatVisuals(elapsed)

	if syncAccumulator >= 0.5 then
		syncAccumulator = 0
		broadcastState()
	end
end)
