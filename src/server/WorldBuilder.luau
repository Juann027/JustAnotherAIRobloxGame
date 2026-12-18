--!strict
--[[
	WorldBuilder.luau (0.7.2)

	World architecture is split into three layers:
	  1. Workspace.AuthoredMap   — persistent artistic geometry + gameplay anchors. Generated from the
	                               Luau modules in src/server/Map by `lune run tools/build_map.luau`
	                               into map/AuthoredMap.rbxm and synced by Rojo. Never destroyed at runtime.
	  2. Gameplay anchors        — invisible parts/models inside AuthoredMap.*.Gameplay (doors, windows,
	                               barriers, room states, loot slots, spawns, NPC anchors, interactables).
	  3. Workspace.VerticalSliceWorld — dynamic state only (pickups, dropped items, NPC models, room zones,
	                               window silhouettes, expedition site). Rebuilt freely at server start.

	If AuthoredMap is missing (e.g. an old place file), it is regenerated from the same modules.
	All interactive props keep their stable IDs / AssetKeys for the owner's final low-poly assets.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ItemCatalog = require(Shared:WaitForChild("ItemCatalog"))
local LootTables = require(Shared:WaitForChild("LootTables"))
-- 0.7.4a: draws the owner's imported models on the map and inside pickups (visual only)
local OwnerAssetDresser = require(script.Parent:WaitForChild("OwnerAssetDresser"))

local WorldBuilder = {}

export type DoorRig = {
	Id: string,
	RoomId: string,
	DisplayName: string,
	Part: BasePart,
	ClosedCFrame: CFrame,
	OpenCFrame: CFrame,
	Prompt: ProximityPrompt,
	LockPrompt: ProximityPrompt,
}

export type WindowRig = {
	Id: string,
	RoomName: string,
	Prompt: ProximityPrompt,
	LockPrompt: ProximityPrompt,
	GlassPart: BasePart,
	CoverModel: Model,
	SilhouetteModel: Model,
	WarningLight: PointLight,
}

export type ContainerRig = {
	Id: string,
	DisplayName: string,
	RoomId: string?,
	AllowedCategories: { string }?,
	Part: BasePart,
	Prompt: ProximityPrompt,
}

export type BarrierRig = { Parts: { BasePart }, Label: TextLabel, DisplayName: string, Model: Instance? }

export type BuiltWorld = {
	RootFolder: Folder,
	AuthoredMap: Model,
	SupermarketSpawns: { CFrame },
	ShelterSpawns: { CFrame },
	PickupsFolder: Folder,
	DroppedItemsFolder: Folder,
	NPCsFolder: Folder,
	RoomZonesFolder: Folder,
	ShelterOrigin: Vector3,
	Containers: { [string]: ContainerRig },
	StoragePrompt: ProximityPrompt,
	RefrigeratorPrompt: ProximityPrompt?,
	Doors: { [string]: DoorRig },
	Windows: { [string]: WindowRig },
	ExpeditionDepartPrompt: ProximityPrompt,
	BlockedRoomBarrierParts: { BasePart },
	BlockedRoomLabel: TextLabel,
	RoomBarriers: { [string]: BarrierRig },
	RoomStates: { [string]: { [string]: Instance } },
	SoloCompanionModel: Model?, -- Legacy field kept optional for compatibility
	ExpeditionPickupsFolder: Folder,
	ExpeditionSpawns: { CFrame },
	ExpeditionReturnPrompt: ProximityPrompt,
}

-- 0.7.2 focus interaction: prompts are always "shown" in range, but the client only ever triggers the
-- prompt that belongs to the object the player is actually targeting (raycast). Native key triggering is
-- disabled so pressing E can never activate an unrelated nearby object.
local function createCustomPrompt(props: {
	Name: string,
	Parent: Instance,
	ActionText: string,
	ObjectText: string,
	InteractionId: string,
	InteractionKind: string,
	TargetId: string?,
	AssetKey: string?,
	KeyCode: Enum.KeyCode?,
	MaxDistance: number?,
	RequiresMinigame: boolean?,
	CameraFocusTag: string?,
	UIOffset: Vector2?,
}): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = props.Name
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.ActionText = props.ActionText
	prompt.ObjectText = props.ObjectText
	prompt.HoldDuration = 0 -- Immediate activation for ordinary interactions
	-- INC-13: never Unknown, which every mouse click matches; see Config.World.NativePrompt*Key
	prompt.KeyboardKeyCode = (Enum.KeyCode :: any)[Config.World.NativePromptKeyboardKey]
	prompt.GamepadKeyCode = (Enum.KeyCode :: any)[Config.World.NativePromptGamepadKey]
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.AlwaysShow
	prompt.ClickablePrompt = false
	prompt.MaxActivationDistance = props.MaxDistance or 11
	prompt.RequiresLineOfSight = false
	if props.UIOffset then
		prompt.UIOffset = props.UIOffset
	end
	local isSecondary = props.KeyCode == Enum.KeyCode.F
	prompt:SetAttribute("InputSlot", if isSecondary then "Secondary" else "Primary")
	prompt:SetAttribute("InputKey", if isSecondary then "F" else "E")
	prompt:SetAttribute("InteractionId", props.InteractionId)
	prompt:SetAttribute("InteractionKind", props.InteractionKind)
	prompt:SetAttribute("ActionLabel", props.ActionText)
	prompt:SetAttribute("ObjectLabel", props.ObjectText)
	prompt:SetAttribute("RequiresMinigame", props.RequiresMinigame == true)
	if props.TargetId then
		prompt:SetAttribute("TargetId", props.TargetId)
	end
	if props.AssetKey then
		prompt:SetAttribute("AssetKey", props.AssetKey)
	end
	if props.CameraFocusTag then
		prompt:SetAttribute("CameraFocusTag", props.CameraFocusTag)
	end
	prompt.Parent = props.Parent
	return prompt
end

local function makePart(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Parent: Instance,
	Transparency: number?,
	CanCollide: boolean?,
	Shape: Enum.PartType?,
	Material: Enum.Material?,
}): Part
	local part = Instance.new("Part")
	part.Name = props.Name
	part.Size = props.Size
	part.CFrame = props.CFrame
	part.Color = props.Color
	part.Material = props.Material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Anchored = true
	part.CanCollide = if props.CanCollide ~= nil then props.CanCollide else true
	part.Transparency = props.Transparency or 0
	if props.Shape then
		part.Shape = props.Shape
	end
	part.Parent = props.Parent
	return part
end

local function addLabel(parent: BasePart, text: string, offsetY: number?, textColor: Color3?, size: UDim2?): TextLabel
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "WorldLabel"
	billboard.Size = size or UDim2.fromOffset(150, 36)
	billboard.StudsOffset = Vector3.new(0, offsetY or 2.4, 0)
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 32
	billboard.Parent = parent

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(20, 22, 26)
	bg.BackgroundTransparency = 0.35
	bg.BorderSizePixel = 0
	bg.Parent = billboard

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = bg

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -8, 1, -4)
	label.Position = UDim2.fromOffset(4, 2)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = textColor or Color3.fromRGB(240, 240, 240)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Parent = bg

	return label
end

------------------------------------------------------------------------------------------------
-- Authored map access
------------------------------------------------------------------------------------------------
local function ensureAuthoredMap(): Model
	local existing = workspace:FindFirstChild("AuthoredMap")
	if existing and existing:IsA("Model") then
		return existing
	end
	warn("[WorldBuilder] Workspace.AuthoredMap missing — regenerating from src/server/Map (run `lune run tools/build_map.luau` + Rojo to persist it).")
	local mapFolder = script.Parent:WaitForChild("Map")
	local MapKit = require(mapFolder:WaitForChild("MapKit")) :: any
	local ShelterMap = require(mapFolder:WaitForChild("ShelterMap")) :: any
	local SupermarketMap = require(mapFolder:WaitForChild("SupermarketMap")) :: any
	local AssembleMap = require(mapFolder:WaitForChild("AssembleMap")) :: any
	local Kit = MapKit({ Instance = Instance, Vector3 = Vector3, CFrame = CFrame, Color3 = Color3, Enum = Enum, UDim2 = UDim2, Font = Font, Textures = require(Shared:WaitForChild("Assets"):WaitForChild("TextureAssets")) })
	local map = AssembleMap(Kit, ShelterMap, SupermarketMap, Config.World)
	map.Parent = workspace
	return map
end

local function req(parent: Instance, path: string): Instance
	local node: Instance = parent
	for name in string.gmatch(path, "[^%.]+") do
		local child = node:FindFirstChild(name)
		assert(child, "AuthoredMap is missing " .. path)
		node = child
	end
	return node
end

local lootSlotsFolder: Instance? = nil
local npcAnchorPositions: { [string]: Vector3 } = {}
local roomStateCache: Folder? = nil
local stateHome: { [Instance]: Instance } = {}

local function getStateCache(): Folder
	if roomStateCache and roomStateCache.Parent then
		return roomStateCache
	end
	local f = ServerStorage:FindFirstChild("RoomStateCache")
	if not f then
		f = Instance.new("Folder")
		f.Name = "RoomStateCache"
		f.Parent = ServerStorage
	end
	roomStateCache = f :: Folder
	return f :: Folder
end

------------------------------------------------------------------------------------------------
-- Pickups
------------------------------------------------------------------------------------------------
local function spawnPickupPart(parent: Instance, name: string, itemDef: any, restPos: Vector3, canCollide: boolean): BasePart
	local shape = if itemDef.Shape == "Cylinder" then Enum.PartType.Cylinder else Enum.PartType.Block
	local sizeVec = Vector3.new(itemDef.PlaceholderSize[1], itemDef.PlaceholderSize[2], itemDef.PlaceholderSize[3])
	local height = itemDef.PlaceholderSize[2]
	local cframe = CFrame.new(restPos + Vector3.new(0, height / 2, 0))
	if shape == Enum.PartType.Cylinder then
		cframe = cframe * CFrame.Angles(0, 0, math.rad(90))
		sizeVec = Vector3.new(itemDef.PlaceholderSize[2], itemDef.PlaceholderSize[1], itemDef.PlaceholderSize[3])
	end
	return makePart({
		Name = name,
		Size = sizeVec,
		CFrame = cframe,
		Color = Color3.fromRGB(itemDef.PlaceholderColor[1], itemDef.PlaceholderColor[2], itemDef.PlaceholderColor[3]),
		Parent = parent,
		Shape = shape,
		CanCollide = canCollide,
	})
end

-- Spawns the Day Zero loot on the authored LootSlot anchors (same 24-item budget as 0.7.1).
function WorldBuilder.SpawnSupermarketPickups(pickupsFolder: Folder, _origin: Vector3?)
	pickupsFolder:ClearAllChildren()
	local slots = lootSlotsFolder
	if not slots then
		return
	end
	local ordered = slots:GetChildren()
	table.sort(ordered, function(a, b)
		return a.Name < b.Name
	end)
	for index, slot in ipairs(ordered) do
		local itemDef = if slot:IsA("BasePart") then ItemCatalog.Get(tostring(slot:GetAttribute("ItemId"))) else nil
		if itemDef and slot:IsA("BasePart") then
			local pickupId = string.format("supermarket_pickup_%02d", index)
			local part = spawnPickupPart(pickupsFolder, pickupId, itemDef, slot.Position, true)
			local yaw = slot:GetAttribute("FacingYaw")
			OwnerAssetDresser.DressPickup(part, itemDef.Id, slot.Position, if typeof(yaw) == "number" then yaw else 0)
			part:SetAttribute("PickupId", pickupId)
			part:SetAttribute("ItemId", itemDef.Id)
			part:SetAttribute("AssetKey", itemDef.AssetKey)
			part:SetAttribute("Department", slot:GetAttribute("Department"))
			part:SetAttribute("Interactable", true)

			local portionNote = if (itemDef.ResourceUnits or 1) > 1
				then string.format("%s (%d portions)", itemDef.DisplayName, itemDef.ResourceUnits)
				else itemDef.DisplayName
			createCustomPrompt({
				Name = "CollectPrompt",
				Parent = part,
				ActionText = "Collect",
				ObjectText = portionNote,
				InteractionId = "pickup:" .. pickupId,
				InteractionKind = "Pickup",
				TargetId = pickupId,
				AssetKey = itemDef.AssetKey,
				MaxDistance = 10,
			})
		end
	end
end

function WorldBuilder.SpawnDroppedItem(
	droppedFolder: Folder,
	dropId: string,
	itemId: string,
	quantity: number,
	topPortions: number?,
	worldPosition: Vector3
): (BasePart?, ProximityPrompt?)
	local itemDef = ItemCatalog.Get(itemId)
	if not itemDef then
		return nil, nil
	end
	local restPos = worldPosition - Vector3.new(0, itemDef.PlaceholderSize[2] / 2, 0)
	local part = spawnPickupPart(droppedFolder, dropId, itemDef, restPos, false)
	OwnerAssetDresser.DressPickup(part, itemDef.Id, restPos, 0)
	part:SetAttribute("DropId", dropId)
	part:SetAttribute("ItemId", itemDef.Id)
	part:SetAttribute("AssetKey", itemDef.AssetKey)
	part:SetAttribute("Interactable", true)

	local portionText = if topPortions ~= nil then string.format(" (%d/%d left)", topPortions, itemDef.ResourceUnits) else ""
	local prompt = createCustomPrompt({
		Name = "PickupDroppedPrompt",
		Parent = part,
		ActionText = "Pick Up",
		ObjectText = string.format("%s x%d%s", itemDef.DisplayName, quantity, portionText),
		InteractionId = "drop:" .. dropId,
		InteractionKind = "Pickup",
		TargetId = dropId,
		AssetKey = itemDef.AssetKey,
		MaxDistance = 10,
	})
	return part, prompt
end

------------------------------------------------------------------------------------------------
-- Windows, doors, silhouettes
------------------------------------------------------------------------------------------------
local function createSilhouette(parent: Instance, position: Vector3, lookAtPos: Vector3): (Model, PointLight)
	local model = Instance.new("Model")
	model.Name = "NightThreatSilhouette"
	model.Parent = parent

	local cf = CFrame.new(position, Vector3.new(lookAtPos.X, position.Y, lookAtPos.Z))
	local torso = makePart({ Name = "Body", Size = Vector3.new(2.2, 5.2, 1.2), CFrame = cf, Color = Color3.fromRGB(12, 12, 16), Transparency = 1, CanCollide = false, Parent = model })
	makePart({ Name = "Head", Size = Vector3.new(1.5, 1.6, 1.5), CFrame = cf * CFrame.new(0, 3.4, 0), Color = Color3.fromRGB(10, 10, 14), Transparency = 1, CanCollide = false, Parent = model })
	for _, ex in ipairs({ -0.32, 0.32 }) do
		local eye = makePart({ Name = "Eye", Size = Vector3.new(0.22, 0.16, 0.22), CFrame = cf * CFrame.new(ex, 3.5, -0.75), Color = Color3.fromRGB(235, 65, 65), Transparency = 1, CanCollide = false, Parent = model })
		eye.Material = Enum.Material.Neon
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CanQuery = false
		end
	end
	local warnLight = Instance.new("PointLight")
	warnLight.Name = "ThreatWarningLight"
	warnLight.Color = Color3.fromRGB(220, 45, 45)
	warnLight.Brightness = 0
	warnLight.Range = 22
	warnLight.Parent = torso
	return model, warnLight
end

local MOVE_TWEEN = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function moveTo(part: BasePart, target: CFrame)
	if (part.CFrame.Position - target.Position).Magnitude < 0.01 and part.CFrame.LookVector:Dot(target.LookVector) > 0.9999 then
		return
	end
	TweenService:Create(part, MOVE_TWEEN, { CFrame = target }):Play()
end

-- 0.7.3.1: geometry follows the single window record + WindowProtection evaluation.
-- Glass follows OpenState; cover boards appear ONLY when a window_barricade defense is built.
function WorldBuilder.ApplyWindowVisual(rig: WindowRig, openState: string, lockState: string?, barricadeLevel: number?)
	local isLocked = lockState == "Locked"
	local barricaded = (barricadeLevel or 0) >= 1
	local closedCF = rig.GlassPart:GetAttribute("ClosedCFrame") :: CFrame?
	local openCF = rig.GlassPart:GetAttribute("OpenCFrame") :: CFrame?
	local isOpen = openState == "Open" and not barricaded
	if isOpen then
		if openCF then
			moveTo(rig.GlassPart, openCF)
		end
	elseif closedCF then
		moveTo(rig.GlassPart, closedCF)
	end
	rig.Prompt.ActionText = if isOpen
		then "Close Window"
		elseif barricaded then "Barricaded"
		elseif isLocked then "Locked"
		else "Open Window"
	rig.GlassPart.CanCollide = true
	for _, p in ipairs(rig.CoverModel:GetChildren()) do
		if p:IsA("BasePart") then
			p.Transparency = if barricaded then 0 else 1
			p.CanCollide = barricaded
			p.CanQuery = barricaded
		end
	end
	rig.Prompt:SetAttribute("ActionLabel", rig.Prompt.ActionText)
	local lockLabel = if isLocked then "Unlock Window" else "Lock Window"
	rig.LockPrompt.ActionText = lockLabel
	rig.LockPrompt:SetAttribute("ActionLabel", lockLabel)
	rig.GlassPart:SetAttribute("WindowState", if isOpen then "Open" else "Closed")
	rig.GlassPart:SetAttribute("LockState", lockState or "Unlocked")
	rig.GlassPart:SetAttribute("BarricadeLevel", barricadeLevel or 0)
end

function WorldBuilder.ApplyDoorVisual(rig: DoorRig, openState: string, lockState: string)
	local isOpen = openState == "Open"
	local isLocked = lockState == "Locked"
	if rig.Part:GetAttribute("OpenState") ~= openState then
		moveTo(rig.Part, if isOpen then rig.OpenCFrame else rig.ClosedCFrame)
	end
	-- the panel keeps colliding while it swings; it is clear of walls and furniture by layout
	rig.Part.CanCollide = true
	rig.Part:SetAttribute("OpenState", openState)
	rig.Part:SetAttribute("LockState", lockState)

	local openAction = if isOpen then "Close Door" elseif isLocked then "Locked" else "Open Door"
	rig.Prompt.ActionText = openAction
	rig.Prompt:SetAttribute("ActionLabel", openAction)

	local lockAction = if isLocked then "Unlock Door" else "Lock Door"
	rig.LockPrompt.ActionText = lockAction
	rig.LockPrompt:SetAttribute("ActionLabel", lockAction)
end

function WorldBuilder.SetSilhouetteVisible(rig: WindowRig, visible: boolean, lightBrightness: number)
	for _, p in ipairs(rig.SilhouetteModel:GetChildren()) do
		if p:IsA("BasePart") then
			p.Transparency = if visible then 0 else 1
		end
	end
	rig.WarningLight.Brightness = lightBrightness
end

function WorldBuilder.UpdateContainerVisual(rig: ContainerRig, capacity: number, isAccessible: boolean)
	if isAccessible then
		rig.Prompt.Enabled = true
		rig.Prompt.ObjectText = string.format("%s (%d slots)", rig.DisplayName, capacity)
		rig.Prompt:SetAttribute("ObjectLabel", rig.Prompt.ObjectText)
	else
		rig.Prompt.Enabled = false
	end
end

------------------------------------------------------------------------------------------------
-- Room barriers & visible room states (Locked / Lv1-3 / Damaged)
------------------------------------------------------------------------------------------------
-- Kept for API compatibility; the dining room (blocked_room) is a regular room barrier since 0.7.2.
function WorldBuilder.ApplyBlockedRoomVisual(_world: BuiltWorld, _isUnlocked: boolean) end

local function setBarrierVisible(barrier: BarrierRig, visible: boolean)
	for _, p in ipairs(barrier.Parts) do
		p.Transparency = if visible then 0 else 1
		p.CanCollide = visible
		p.CanQuery = visible
		p.CastShadow = visible
		for _, g in ipairs(p:GetChildren()) do
			if g:IsA("SurfaceGui") then
				g.Enabled = visible
			end
		end
	end
end

function WorldBuilder.SyncRoomStates(world: BuiltWorld, shelterState: any)
	local cache = getStateCache()
	for roomId, states in pairs(world.RoomStates) do
		local room = shelterState.Rooms[roomId]
		local level = if room and room.IsUnlocked then room.Level else 0
		local damaged = room ~= nil and room.Condition ~= nil and room.Condition ~= "Intact"
		for stateName, model in pairs(states) do
			local visible: boolean
			if stateName == "Locked" then
				visible = level <= 0
			elseif stateName == "Damaged" then
				visible = damaged
			else
				local n = tonumber(string.match(stateName, "^Lv(%d)$")) or 99
				visible = level >= n
			end
			local homeParent = stateHome[model]
			if visible and model.Parent ~= homeParent then
				model.Parent = homeParent
			elseif not visible and model.Parent ~= cache then
				model.Parent = cache
			end
		end
	end
end

function WorldBuilder.SyncRoomBarriers(world: BuiltWorld, shelterState: any)
	for roomId, barrier in pairs(world.RoomBarriers) do
		local room = shelterState.Rooms[roomId]
		local unlocked = room ~= nil and room.IsUnlocked and room.Level >= 1
		setBarrierVisible(barrier, not unlocked)
		if unlocked then
			barrier.Label.Text = string.format("%s\nLv%d", string.upper(barrier.DisplayName), room.Level)
		else
			barrier.Label.Text = string.format("%s\nLOCKED", string.upper(barrier.DisplayName))
		end
	end
	WorldBuilder.SyncRoomStates(world, shelterState)
end

function WorldBuilder.SyncNPCVisuals(world: BuiltWorld, npcRecords: { any })
	local activeIds: { [string]: boolean } = {}
	local roomOffsets: { [string]: number } = {}

	for _, rec in ipairs(npcRecords) do
		activeIds[rec.SurvivorId] = true
		local roomKey = if npcAnchorPositions[rec.Location] then rec.Location else "living_room"
		local idxInRoom = roomOffsets[roomKey] or 0
		roomOffsets[roomKey] = idxInRoom + 1

		local baseAnchor = npcAnchorPositions[roomKey] or (world.ShelterOrigin + Vector3.new(-20, 4, 7))
		local pos = baseAnchor + Vector3.new((idxInRoom % 3) * 3.0, 0, math.floor(idxInRoom / 3) * 3.0)

		local model = world.NPCsFolder:FindFirstChild(rec.SurvivorId) :: Model?
		if not model then
			local newModel = Instance.new("Model")
			newModel.Name = rec.SurvivorId
			newModel.Parent = world.NPCsFolder
			local torso = makePart({ Name = "Torso", Size = Vector3.new(2, 3, 1), CFrame = CFrame.new(pos), Color = Color3.fromRGB(120, 134, 150), Parent = newModel })
			makePart({ Name = "Head", Size = Vector3.new(1.4, 1.4, 1.4), CFrame = CFrame.new(pos + Vector3.new(0, 2.3, 0)), Color = Color3.fromRGB(186, 172, 156), Parent = newModel })
			addLabel(torso, rec.DisplayName, 3.4, Color3.fromRGB(190, 225, 245), UDim2.fromOffset(170, 40))
			model = newModel
		end

		local torso = (model :: Model):FindFirstChild("Torso") :: BasePart?
		local head = (model :: Model):FindFirstChild("Head") :: BasePart?
		if torso and head then
			if rec.Survival.IsAlive then
				torso.CFrame = CFrame.new(pos)
				torso.Color = Color3.fromRGB(120, 134, 150)
				head.CFrame = CFrame.new(pos + Vector3.new(0, 2.3, 0))
			else
				torso.CFrame = CFrame.new(pos - Vector3.new(0, 1.4, 0)) * CFrame.Angles(math.rad(90), 0, 0)
				torso.Color = Color3.fromRGB(75, 58, 58)
				head.CFrame = CFrame.new(pos + Vector3.new(0, -1.4, -2.0))
			end
			local bb = torso:FindFirstChild("WorldLabel")
			local frame = bb and bb:FindFirstChild("Frame")
			local lbl = frame and frame:FindFirstChildOfClass("TextLabel")
			if lbl then
				if rec.Survival.IsAlive then
					lbl.Text = string.format("%s [%s]\n%d/%dE | %s", rec.DisplayName, rec.Profession, rec.RemainingEnergy, rec.MaxEnergy, rec.BehaviorState)
					lbl.TextColor3 = Color3.fromRGB(190, 230, 250)
				else
					lbl.Text = string.format("%s [DEAD]\n(%s)", rec.DisplayName, tostring(rec.Survival.DeathReason or "Perished"))
					lbl.TextColor3 = Color3.fromRGB(255, 110, 110)
				end
			end
		end
	end

	for _, child in ipairs(world.NPCsFolder:GetChildren()) do
		if not activeIds[child.Name] then
			child:Destroy()
		end
	end
end

------------------------------------------------------------------------------------------------
-- Shelter gameplay wiring (reads anchors from AuthoredMap.Shelter.Gameplay)
------------------------------------------------------------------------------------------------
local DOOR_INFO = {
	front_door = { RoomId = "living_room", DisplayName = "Front Door", AssetKey = "prop_shelter_front_door" },
	back_door = { RoomId = "kitchen", DisplayName = "Back Door", AssetKey = "prop_shelter_back_door" },
}
local WINDOW_ROOMS = { living_room_window = "Living Room", bedroom_window = "Main Bedroom" }

local function cframesOf(folder: Instance): { CFrame }
	local list = folder:GetChildren()
	table.sort(list, function(a, b)
		return a.Name < b.Name
	end)
	local out = {}
	for _, a in ipairs(list) do
		if a:IsA("BasePart") then
			table.insert(out, a.CFrame)
		end
	end
	return out
end

local function wireShelter(map: Model, shFolder: Folder)
	local shelter = req(map, "Shelter")
	local gameplay = req(shelter, "Gameplay")
	local origin = Vector3.new(Config.World.ShelterOrigin.X, Config.World.ShelterOrigin.Y, Config.World.ShelterOrigin.Z)

	-- Selectable RoomZone volumes for the architectural upgrade camera (dynamic, derived from Config)
	local roomZonesFolder = Instance.new("Folder")
	roomZonesFolder.Name = "RoomZones"
	roomZonesFolder.Parent = shFolder
	for _, rSpec in ipairs(Config.Shelter.Rooms) do
		if rSpec.Bounds then
			local cOff, sz = rSpec.Bounds.CenterOffset, rSpec.Bounds.Size
			local zonePart = makePart({
				Name = "RoomZone_" .. rSpec.Id,
				Size = Vector3.new(sz.X, sz.Y, sz.Z),
				CFrame = CFrame.new(origin + Vector3.new(cOff.X, cOff.Y, cOff.Z)),
				Color = Color3.fromRGB(120, 170, 210),
				Transparency = 1,
				CanCollide = false,
				Parent = roomZonesFolder,
			})
			zonePart.CanQuery = false
			zonePart.CanTouch = false
			zonePart.CastShadow = false
			zonePart:SetAttribute("RoomId", rSpec.Id)
			zonePart:SetAttribute("FloorId", rSpec.FloorId)
			zonePart:SetAttribute("RoomType", rSpec.RoomType)
			zonePart:SetAttribute("DisplayName", rSpec.DisplayName)
		end
	end

	-- Doors
	local doors: { [string]: DoorRig } = {}
	for doorId, info in pairs(DOOR_INFO) do
		local model = req(gameplay, "Doors.Door_" .. doorId)
		local panel = req(model, "Panel") :: BasePart
		local openPrompt = createCustomPrompt({
			Name = "DoorOpenPrompt", Parent = panel, ActionText = "Open Door", ObjectText = info.DisplayName,
			InteractionId = "door:" .. doorId, InteractionKind = "Door", TargetId = doorId, AssetKey = info.AssetKey, MaxDistance = 10,
		})
		local lockPrompt = createCustomPrompt({
			Name = "DoorLockPrompt", Parent = panel, ActionText = "Lock Door", ObjectText = info.DisplayName .. " Lock",
			InteractionId = "door_lock:" .. doorId, InteractionKind = "DoorLock", TargetId = doorId, AssetKey = info.AssetKey,
			KeyCode = Enum.KeyCode.F, MaxDistance = 10, RequiresMinigame = true, CameraFocusTag = "door_lock_closeup_" .. doorId,
		})
		doors[doorId] = {
			Id = doorId,
			RoomId = info.RoomId,
			DisplayName = info.DisplayName,
			Part = panel,
			ClosedCFrame = panel:GetAttribute("ClosedCFrame") :: CFrame,
			OpenCFrame = panel:GetAttribute("OpenCFrame") :: CFrame,
			Prompt = openPrompt,
			LockPrompt = lockPrompt,
		}
	end

	-- Windows (+ runtime silhouettes outside)
	local windows: { [string]: WindowRig } = {}
	local silhouettes = Instance.new("Folder")
	silhouettes.Name = "WindowSilhouettes"
	silhouettes.Parent = shFolder
	for windowId, roomName in pairs(WINDOW_ROOMS) do
		local model = req(gameplay, "Windows.Window_" .. windowId)
		local glass = req(model, "WindowGlass") :: BasePart
		local cover = req(model, "WindowCover") :: Model
		local prompt = createCustomPrompt({
			Name = "WindowPrompt", Parent = glass, ActionText = "Close Window", ObjectText = roomName .. " Window",
			InteractionId = "window:" .. windowId, InteractionKind = "Window", TargetId = windowId, AssetKey = "prop_shelter_window",
			MaxDistance = 11, CameraFocusTag = "window_closeup_" .. windowId,
		})
		local lockPrompt = createCustomPrompt({
			Name = "WindowLockPrompt", Parent = glass, ActionText = "Lock Window", ObjectText = roomName .. " Window Latch",
			InteractionId = "window_lock:" .. windowId, InteractionKind = "WindowLock", TargetId = windowId, AssetKey = "prop_shelter_window",
			KeyCode = Enum.KeyCode.F, MaxDistance = 11, RequiresMinigame = true, CameraFocusTag = "window_lock_closeup_" .. windowId,
		})
		local closedCF = glass:GetAttribute("ClosedCFrame") :: CFrame
		local inside = closedCF.Position
		local outward = -(closedCF.LookVector)
		-- the rig's local +Z faces the room; pick the side that is outside the house footprint
		local rel = inside - origin
		if Vector3.new(rel.X, 0, rel.Z):Dot(Vector3.new(outward.X, 0, outward.Z)) < 0 then
			outward = -outward
		end
		local silModel, warnLight = createSilhouette(silhouettes, inside + outward * 4 + Vector3.new(0, -1.2, 0), inside)
		silModel.Name = "Silhouette_" .. windowId
		windows[windowId] = {
			Id = windowId,
			RoomName = roomName,
			Prompt = prompt,
			LockPrompt = lockPrompt,
			GlassPart = glass,
			CoverModel = cover,
			SilhouetteModel = silModel,
			WarningLight = warnLight,
		}
	end

	-- Room barriers
	local roomBarriers: { [string]: BarrierRig } = {}
	for _, bModel in ipairs(req(gameplay, "Barriers"):GetChildren()) do
		local roomId = bModel:GetAttribute("RoomId")
		if typeof(roomId) == "string" then
			local parts: { BasePart } = {}
			local label: TextLabel? = nil
			for _, d in ipairs(bModel:GetDescendants()) do
				if d:IsA("BasePart") then
					table.insert(parts, d)
				elseif d:IsA("TextLabel") and not label then
					label = d
				end
			end
			local display = roomId
			for _, rSpec in ipairs(Config.Shelter.Rooms) do
				if rSpec.Id == roomId then
					display = rSpec.DisplayName
				end
			end
			-- keep both note faces in sync through one label proxy
			local labels = {}
			for _, d in ipairs(bModel:GetDescendants()) do
				if d:IsA("TextLabel") then
					table.insert(labels, d)
				end
			end
			local primary = label :: TextLabel
			primary:GetPropertyChangedSignal("Text"):Connect(function()
				for _, l in ipairs(labels) do
					if l ~= primary then
						l.Text = primary.Text
					end
				end
			end)
			roomBarriers[roomId] = { Parts = parts, Label = primary, DisplayName = display, Model = bModel }
		end
	end
	local blocked = roomBarriers.blocked_room

	-- Room state models (moved in/out of the world by SyncRoomStates)
	local roomStates: { [string]: { [string]: Instance } } = {}
	for _, roomFolder in ipairs(req(gameplay, "RoomStates"):GetChildren()) do
		local states: { [string]: Instance } = {}
		for _, stateModel in ipairs(roomFolder:GetChildren()) do
			stateHome[stateModel] = roomFolder
			states[stateModel.Name] = stateModel
		end
		roomStates[roomFolder.Name] = states
	end

	-- NPC anchors
	for _, a in ipairs(req(gameplay, "NPCAnchors"):GetChildren()) do
		local roomId = a:GetAttribute("RoomId")
		if a:IsA("BasePart") and typeof(roomId) == "string" then
			npcAnchorPositions[roomId] = a.Position
		end
	end

	-- Containers (centralised base_storage in the storage room)
	local interactables = req(gameplay, "Interactables")
	local containers: { [string]: ContainerRig } = {}
	local defaultStoragePrompt: ProximityPrompt? = nil
	for _, spec in ipairs(Config.Containers) do
		local cPart = interactables:FindFirstChild("Container_" .. spec.Id)
		if cPart and cPart:IsA("BasePart") then
			cPart:SetAttribute("ContainerId", spec.Id)
			cPart:SetAttribute("RoomId", spec.RoomId)
			cPart:SetAttribute("AssetKey", spec.AssetKey)
			local cPrompt = createCustomPrompt({
				Name = "ContainerPrompt", Parent = cPart, ActionText = "Open Base Storage",
				ObjectText = string.format("%s (%d slots)", spec.DisplayName, spec.Capacity),
				InteractionId = "storage:" .. spec.Id, InteractionKind = "Storage", TargetId = spec.Id, AssetKey = spec.AssetKey, MaxDistance = 12,
			})
			containers[spec.Id] = { Id = spec.Id, DisplayName = spec.DisplayName, RoomId = spec.RoomId, AllowedCategories = spec.AllowedCategories, Part = cPart, Prompt = cPrompt }
			if spec.Id == Config.PrimaryStorageContainerId or not defaultStoragePrompt then
				defaultStoragePrompt = cPrompt
			end
		end
	end
	assert(defaultStoragePrompt ~= nil, "base_storage container must exist in AuthoredMap.Shelter.Gameplay.Interactables")

	local fridge = req(interactables, "Prop_Refrigerator")
	local refrigeratorPrompt = createCustomPrompt({
		Name = "RefrigeratorPrompt", Parent = fridge, ActionText = "Open Storage (No Power)", ObjectText = "Refrigerator (Ordinary Storage)",
		InteractionId = "storage:refrigerator", InteractionKind = "Storage", TargetId = "base_storage", AssetKey = "prop_shelter_refrigerator", MaxDistance = 10,
	})

	local gate = req(interactables, "ExpeditionDepartureGate")
	local expeditionDepartPrompt = createCustomPrompt({
		Name = "ExpeditionDepartPrompt", Parent = gate, ActionText = "Depart on Expedition", ObjectText = "Neighborhood Road (Abandoned Suburb)",
		InteractionId = "expedition:depart_gate", InteractionKind = "ExpeditionGate", TargetId = "abandoned_suburb", AssetKey = "prop_exterior_expedition_gate", MaxDistance = 12,
	})

	return {
		RoomZonesFolder = roomZonesFolder,
		Doors = doors,
		Windows = windows,
		RoomBarriers = roomBarriers,
		BlockedParts = if blocked then blocked.Parts else {},
		BlockedLabel = if blocked then blocked.Label else Instance.new("TextLabel"),
		RoomStates = roomStates,
		Containers = containers,
		StoragePrompt = defaultStoragePrompt :: ProximityPrompt,
		RefrigeratorPrompt = refrigeratorPrompt,
		ExpeditionDepartPrompt = expeditionDepartPrompt,
		Spawns = cframesOf(req(gameplay, "Spawns")),
	}
end

-- Version 0.6.0: Minimal Graybox Physical Expedition Site (Abandoned Suburban Property)
-- 0.7.3.1: the loot list lives in Shared/LootTables so the economy simulator reads the same data.
local EXPEDITION_LOOT_PLAN = LootTables.AbandonedSuburb

local function buildExpeditionSuburb(root: Folder, origin: Vector3): (Folder, { CFrame }, ProximityPrompt)
	local expFolder = Instance.new("Folder")
	expFolder.Name = "Expedition_AbandonedSuburb"
	expFolder.Parent = root

	-- Yard ground slab
	makePart({
		Name = "SuburbYardFloor",
		Size = Vector3.new(64, 1, 56),
		CFrame = CFrame.new(origin + Vector3.new(0, 0, 0)),
		Color = Color3.fromRGB(92, 108, 86),
		Material = Enum.Material.Grass,
		Parent = expFolder,
	})

	-- Abandoned House floor & basic graybox walls (west side)
	makePart({
		Name = "AbandonedHouseFloor",
		Size = Vector3.new(22, 0.4, 24),
		CFrame = CFrame.new(origin + Vector3.new(-10, 0.7, 1)),
		Color = Color3.fromRGB(132, 122, 112),
		Parent = expFolder,
	})
	local houseSign = makePart({
		Name = "HouseSign",
		Size = Vector3.new(10, 1, 0.4),
		CFrame = CFrame.new(origin + Vector3.new(-10, 9, -11)),
		Color = Color3.fromRGB(70, 74, 82),
		Parent = expFolder,
	})
	addLabel(houseSign, "ABANDONED HOUSE (Food / Water / Luxury)", 1.5, Color3.fromRGB(255, 225, 160))

	-- Detached Garage floor & sign (east side)
	makePart({
		Name = "AbandonedGarageFloor",
		Size = Vector3.new(18, 0.4, 22),
		CFrame = CFrame.new(origin + Vector3.new(15, 0.7, 0)),
		Color = Color3.fromRGB(115, 118, 122),
		Parent = expFolder,
	})
	local garageSign = makePart({
		Name = "GarageSign",
		Size = Vector3.new(10, 1, 0.4),
		CFrame = CFrame.new(origin + Vector3.new(15, 9, -11)),
		Color = Color3.fromRGB(70, 74, 82),
		Parent = expFolder,
	})
	addLabel(garageSign, "ABANDONED GARAGE (Materials / Tools)", 1.5, Color3.fromRGB(185, 215, 255))

	-- Shed/Planter sign (north yard: Seeds)
	local yardSign = makePart({
		Name = "YardSeedBench",
		Size = Vector3.new(10, 1.2, 3),
		CFrame = CFrame.new(origin + Vector3.new(3, 1.1, -16)),
		Color = Color3.fromRGB(112, 92, 72),
		Parent = expFolder,
	})
	addLabel(yardSign, "OVERGROWN PLANTER (Seeds)", 2.2, Color3.fromRGB(155, 235, 165))

	-- Return-to-Shelter Exit Gate (south side)
	local returnGate = makePart({
		Name = "ReturnToShelterGate",
		Size = Vector3.new(6, 5, 1.5),
		CFrame = CFrame.new(origin + Vector3.new(0, 3, 22)),
		Color = Color3.fromRGB(58, 118, 86),
		Parent = expFolder,
	})
	returnGate:SetAttribute("Interactable", true)
	local returnPrompt = createCustomPrompt({
		Name = "ReturnToShelterPrompt",
		Parent = returnGate,
		ActionText = "Return to Shelter",
		ObjectText = "Expedition Exit",
		InteractionId = "expedition:return_gate",
		InteractionKind = "ExpeditionGate",
		TargetId = "shelter_return",
		MaxDistance = 12,
	})

	-- Finite physical loot pickups
	local pickupsFolder = Instance.new("Folder")
	pickupsFolder.Name = "ExpeditionPickups"
	pickupsFolder.Parent = expFolder

	for idx, entry in ipairs(EXPEDITION_LOOT_PLAN) do
		local def = ItemCatalog.Get(entry.ItemId)
		if not def then
			warn("[WorldBuilder] Unknown suburb loot item: " .. tostring(entry.ItemId))
		end
		if def then
			local pickupId = string.format("suburb_%02d_%s", idx, def.Id)
			local c = def.PlaceholderColor
			local sz = def.PlaceholderSize
			local part = makePart({
				Name = pickupId,
				Size = Vector3.new(sz[1], sz[2], sz[3]),
				CFrame = CFrame.new(origin + Vector3.new(entry.Offset.X, entry.Offset.Y, entry.Offset.Z)),
				Color = Color3.fromRGB(c[1], c[2], c[3]),
				Parent = pickupsFolder,
			})
			OwnerAssetDresser.DressPickup(part, def.Id, part.Position - Vector3.new(0, sz[2] / 2, 0), 0)
			part:SetAttribute("PickupId", pickupId)
			part:SetAttribute("ItemId", def.Id)
			part:SetAttribute("AssetKey", def.AssetKey)
			part:SetAttribute("IsExpeditionPickup", true)
			part:SetAttribute("Interactable", true)

			local portionNote = if (def.ResourceUnits or 1) > 1
				then string.format("%s (%d portions)", def.DisplayName, def.ResourceUnits)
				else def.DisplayName
			createCustomPrompt({
				Name = "ScavengePrompt",
				Parent = part,
				ActionText = "Scavenge",
				ObjectText = portionNote,
				InteractionId = "exp_pickup:" .. pickupId,
				InteractionKind = "Pickup",
				TargetId = pickupId,
				AssetKey = def.AssetKey,
				MaxDistance = 10,
			})
		end
	end

	local expSpawns = {
		CFrame.new(origin + Vector3.new(0, 3.5, 17), origin + Vector3.new(0, 3.5, 0)),
		CFrame.new(origin + Vector3.new(4, 3.5, 17), origin + Vector3.new(0, 3.5, 0)),
		CFrame.new(origin + Vector3.new(-4, 3.5, 17), origin + Vector3.new(0, 3.5, 0)),
		CFrame.new(origin + Vector3.new(0, 3.5, 14), origin + Vector3.new(0, 3.5, 0)),
	}

	return pickupsFolder, expSpawns, returnPrompt
end

function WorldBuilder.BuildAll(): BuiltWorld
	local map = ensureAuthoredMap()
	-- 0.7.4a: owner models go on before room states move furniture into ServerStorage
	local dressed = OwnerAssetDresser.Dress(map)
	local missing = {}
	for modelName in pairs(dressed.Missing) do
		table.insert(missing, modelName)
	end
	table.sort(missing)
	print(string.format("[OwnerAssets] %d map spots dressed; %d registered models not imported yet%s", dressed.Dressed, #missing,
		if #missing > 0 then " (" .. table.concat(missing, ", ") .. ")" else ""))

	-- dynamic state root (safe to rebuild; the authored map is never touched here)
	local existing = workspace:FindFirstChild("VerticalSliceWorld")
	if existing then
		existing:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "VerticalSliceWorld"
	root.Parent = workspace

	local droppedItemsFolder = Instance.new("Folder")
	droppedItemsFolder.Name = "DroppedItems"
	droppedItemsFolder.Parent = root

	local npcsFolder = Instance.new("Folder")
	npcsFolder.Name = "ShelterNPCs"
	npcsFolder.Parent = root

	local smFolder = Instance.new("Folder")
	smFolder.Name = "DayZero_Supermarket"
	smFolder.Parent = root
	local pickupsFolder = Instance.new("Folder")
	pickupsFolder.Name = "Pickups"
	pickupsFolder.Parent = smFolder

	local shFolder = Instance.new("Folder")
	shFolder.Name = "DayOne_Shelter"
	shFolder.Parent = root

	local smGameplay = req(map, "Supermarket.Gameplay")
	lootSlotsFolder = req(smGameplay, "LootSlots")
	local smSpawns = cframesOf(req(smGameplay, "Spawns"))
	local smOrigin = Vector3.new(Config.World.SupermarketOrigin.X, Config.World.SupermarketOrigin.Y, Config.World.SupermarketOrigin.Z)
	WorldBuilder.SpawnSupermarketPickups(pickupsFolder, smOrigin)

	local sh = wireShelter(map, shFolder)
	local shOrigin = Vector3.new(Config.World.ShelterOrigin.X, Config.World.ShelterOrigin.Y, Config.World.ShelterOrigin.Z)
	local expOrigin = Vector3.new(Config.World.ExpeditionOrigin.X, Config.World.ExpeditionOrigin.Y, Config.World.ExpeditionOrigin.Z)
	local expPickupsFolder, expSpawns, expReturnPrompt = buildExpeditionSuburb(root, expOrigin)

	return {
		RootFolder = root,
		AuthoredMap = map,
		SupermarketSpawns = smSpawns,
		ShelterSpawns = sh.Spawns,
		PickupsFolder = pickupsFolder,
		DroppedItemsFolder = droppedItemsFolder,
		NPCsFolder = npcsFolder,
		RoomZonesFolder = sh.RoomZonesFolder,
		ShelterOrigin = shOrigin,
		Containers = sh.Containers,
		StoragePrompt = sh.StoragePrompt,
		RefrigeratorPrompt = sh.RefrigeratorPrompt,
		Doors = sh.Doors,
		Windows = sh.Windows,
		ExpeditionDepartPrompt = sh.ExpeditionDepartPrompt,
		BlockedRoomBarrierParts = sh.BlockedParts,
		BlockedRoomLabel = sh.BlockedLabel,
		RoomBarriers = sh.RoomBarriers,
		RoomStates = sh.RoomStates,
		SoloCompanionModel = nil,
		ExpeditionPickupsFolder = expPickupsFolder,
		ExpeditionSpawns = expSpawns,
		ExpeditionReturnPrompt = expReturnPrompt,
	}
end

return WorldBuilder
