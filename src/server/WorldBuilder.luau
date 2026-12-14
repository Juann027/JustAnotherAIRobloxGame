--!strict
--[[
	WorldBuilder.luau
	Procedurally builds the temporary graybox Supermarket (Day Zero) and
	Suburban House Shelter (Day One) inside Workspace so the project runs
	cleanly from a fresh Git/Rojo checkout with zero external mesh dependencies.
	All interactive props carry stable IDs/AssetKeys for future low-poly replacement.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ItemCatalog = require(Shared:WaitForChild("ItemCatalog"))

local WorldBuilder = {}

export type WindowRig = {
	Id: string,
	RoomName: string,
	Prompt: ProximityPrompt,
	GlassPart: BasePart,
	CoverModel: Model,
	StatusLabel: TextLabel,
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
	StatusLabel: TextLabel,
}

export type BuiltWorld = {
	RootFolder: Folder,
	SupermarketSpawns: { CFrame },
	ShelterSpawns: { CFrame },
	PickupsFolder: Folder,
	DroppedItemsFolder: Folder,
	NPCsFolder: Folder,
	ShelterOrigin: Vector3,
	Containers: { [string]: ContainerRig },
	StoragePrompt: ProximityPrompt,
	Windows: { [string]: WindowRig },
	BlockedRoomBarrierParts: { BasePart },
	BlockedRoomLabel: TextLabel,
	RoomBarriers: { [string]: { Parts: { BasePart }, Label: TextLabel, DisplayName: string } },
	SoloCompanionModel: Model?, -- Legacy field kept optional for compatibility
	ExpeditionPickupsFolder: Folder,
	ExpeditionSpawns: { CFrame },
	ExpeditionReturnPrompt: ProximityPrompt,
}

local function makePart(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Parent: Instance,
	Transparency: number?,
	CanCollide: boolean?,
	Shape: Enum.PartType?,
}): Part
	local part = Instance.new("Part")
	part.Name = props.Name
	part.Size = props.Size
	part.CFrame = props.CFrame
	part.Color = props.Color
	part.Material = Enum.Material.SmoothPlastic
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
	billboard.Size = size or UDim2.fromOffset(180, 44)
	billboard.StudsOffset = Vector3.new(0, offsetY or 2.4, 0)
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 48
	billboard.Parent = parent

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(20, 22, 26)
	bg.BackgroundTransparency = 0.25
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

local function addCeilingLight(parent: Instance, position: Vector3, brightness: number, range: number, color: Color3?)
	local fixture = makePart({
		Name = "LightFixture",
		Size = Vector3.new(2, 0.3, 2),
		CFrame = CFrame.new(position),
		Color = Color3.fromRGB(235, 232, 220),
		Parent = parent,
		CanCollide = false,
	})
	local light = Instance.new("PointLight")
	light.Brightness = brightness
	light.Range = range
	light.Color = color or Color3.fromRGB(255, 246, 230)
	light.Parent = fixture
	return light
end

-- Helper to create a wall segment with a doorway or window cutout
local function buildWallWithOpening(
	parent: Instance,
	name: string,
	center: Vector3,
	totalLength: number,
	wallHeight: number,
	thickness: number,
	alongAxis: "X" | "Z",
	openingOffset: number,
	openingWidth: number,
	openingBottom: number,
	openingTop: number,
	color: Color3
)
	local halfLen = totalLength / 2
	local openStart = openingOffset - openingWidth / 2
	local openEnd = openingOffset + openingWidth / 2

	local leftLen = openStart - (-halfLen)
	local rightLen = halfLen - openEnd

	local function makeSeg(segName: string, axisOffset: number, segLen: number, yBottom: number, yTop: number)
		if segLen <= 0.05 or (yTop - yBottom) <= 0.05 then
			return
		end
		local segH = yTop - yBottom
		local yCenter = center.Y - wallHeight / 2 + yBottom + segH / 2
		local pos: Vector3
		local sz: Vector3
		if alongAxis == "X" then
			pos = Vector3.new(center.X + axisOffset, yCenter, center.Z)
			sz = Vector3.new(segLen, segH, thickness)
		else
			pos = Vector3.new(center.X, yCenter, center.Z + axisOffset)
			sz = Vector3.new(thickness, segH, segLen)
		end
		makePart({
			Name = segName,
			Size = sz,
			CFrame = CFrame.new(pos),
			Color = color,
			Parent = parent,
		})
	end

	-- Left and right full-height sections
	makeSeg(name .. "_Left", -halfLen + leftLen / 2, leftLen, 0, wallHeight)
	makeSeg(name .. "_Right", openEnd + rightLen / 2, rightLen, 0, wallHeight)
	-- Sill below opening and header above opening
	makeSeg(name .. "_Bottom", openingOffset, openingWidth, 0, openingBottom)
	makeSeg(name .. "_Top", openingOffset, openingWidth, openingTop, wallHeight)
end

-- Supermarket pickup layout (predominantly Food and Water, plus representative Tools, Weapons, Luxury, Materials)
local SUPERMARKET_SPAWN_PLAN = {
	-- Shelf 1 (X = -26, east side X = -23.8)
	{ ItemId = "canned_beans", Pos = Vector3.new(-23.8, 3.8, -16) },
	{ ItemId = "canned_soup", Pos = Vector3.new(-23.8, 3.8, -9) },
	{ ItemId = "canned_beans", Pos = Vector3.new(-23.8, 3.8, -2) },
	{ ItemId = "emergency_ration", Pos = Vector3.new(-23.8, 3.8, 5) },
	-- Shelf 2 (X = -9, west side X = -11.2, east side X = -6.8)
	{ ItemId = "water_bottle", Pos = Vector3.new(-11.2, 3.8, -16) },
	{ ItemId = "water_gallon", Pos = Vector3.new(-11.2, 3.8, -8) },
	{ ItemId = "water_bottle", Pos = Vector3.new(-11.2, 3.8, 0) },
	{ ItemId = "seed_packet", Pos = Vector3.new(-6.8, 3.8, -14) },
	{ ItemId = "coffee_tin", Pos = Vector3.new(-6.8, 3.8, -5) },
	{ ItemId = "chocolate_bar", Pos = Vector3.new(-6.8, 3.8, 4) },
	-- Shelf 3 (X = 9, west side X = 6.8, east side X = 11.2)
	{ ItemId = "seed_packet", Pos = Vector3.new(6.8, 3.8, -16) },
	{ ItemId = "water_gallon", Pos = Vector3.new(6.8, 3.8, -7) },
	{ ItemId = "candy_pack", Pos = Vector3.new(6.8, 3.8, 2) },
	{ ItemId = "wood_planks", Pos = Vector3.new(11.2, 3.8, -15) },
	{ ItemId = "emergency_ration", Pos = Vector3.new(11.2, 3.8, -6) },
	{ ItemId = "nails_box", Pos = Vector3.new(11.2, 3.8, 3) },
	-- Shelf 4 (X = 26, west side X = 23.8)
	{ ItemId = "metal_scrap", Pos = Vector3.new(23.8, 3.8, -16) },
	{ ItemId = "wood_planks", Pos = Vector3.new(23.8, 3.8, -9) },
	{ ItemId = "toolbox", Pos = Vector3.new(23.8, 3.8, -1) },
	{ ItemId = "baseball_bat", Pos = Vector3.new(23.8, 4.2, 5) },
	-- Back wall bonus table & checkout area
	{ ItemId = "hammer", Pos = Vector3.new(-16, 3.8, -29) },
	{ ItemId = "kitchen_knife", Pos = Vector3.new(16, 4.0, -29) },
	{ ItemId = "chocolate_bar", Pos = Vector3.new(-18, 4.2, 19) },
	{ ItemId = "water_bottle", Pos = Vector3.new(18, 4.5, 19) },
}

function WorldBuilder.SpawnSupermarketPickups(pickupsFolder: Folder, origin: Vector3)
	pickupsFolder:ClearAllChildren()

	for index, entry in ipairs(SUPERMARKET_SPAWN_PLAN) do
		local itemDef = ItemCatalog.Get(entry.ItemId)
		if itemDef then
			local pickupId = string.format("supermarket_pickup_%02d", index)
			local shape = if itemDef.Shape == "Cylinder" then Enum.PartType.Cylinder else Enum.PartType.Block
			local sizeVec = Vector3.new(
				itemDef.PlaceholderSize[1],
				itemDef.PlaceholderSize[2],
				itemDef.PlaceholderSize[3]
			)
			local cframe = CFrame.new(origin + entry.Pos)
			if shape == Enum.PartType.Cylinder then
				-- Stand cylinders upright (Roblox cylinders align along X by default)
				cframe = cframe * CFrame.Angles(0, 0, math.rad(90))
				sizeVec = Vector3.new(itemDef.PlaceholderSize[2], itemDef.PlaceholderSize[1], itemDef.PlaceholderSize[3])
			end

			local part = makePart({
				Name = pickupId,
				Size = sizeVec,
				CFrame = cframe,
				Color = Color3.fromRGB(
					itemDef.PlaceholderColor[1],
					itemDef.PlaceholderColor[2],
					itemDef.PlaceholderColor[3]
				),
				Parent = pickupsFolder,
				Shape = shape,
			})
			part:SetAttribute("PickupId", pickupId)
			part:SetAttribute("ItemId", itemDef.Id)
			part:SetAttribute("AssetKey", itemDef.AssetKey)

			local catTag = string.format("%s\n[%s +%d]", itemDef.DisplayName, itemDef.Category, itemDef.Units)
			addLabel(part, catTag, 1.8, Color3.fromRGB(245, 245, 235), UDim2.fromOffset(140, 38))

			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "CollectPrompt"
			prompt.ActionText = "Collect"
			prompt.ObjectText = itemDef.DisplayName
			prompt.HoldDuration = 0.15
			prompt.MaxActivationDistance = 10
			prompt.RequiresLineOfSight = false
			prompt.Parent = part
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

	local shape = if itemDef.Shape == "Cylinder" then Enum.PartType.Cylinder else Enum.PartType.Block
	local sizeVec = Vector3.new(
		itemDef.PlaceholderSize[1],
		itemDef.PlaceholderSize[2],
		itemDef.PlaceholderSize[3]
	)
	local cframe = CFrame.new(worldPosition)
	if shape == Enum.PartType.Cylinder then
		cframe = cframe * CFrame.Angles(0, 0, math.rad(90))
		sizeVec = Vector3.new(itemDef.PlaceholderSize[2], itemDef.PlaceholderSize[1], itemDef.PlaceholderSize[3])
	end

	local part = makePart({
		Name = dropId,
		Size = sizeVec,
		CFrame = cframe,
		Color = Color3.fromRGB(
			itemDef.PlaceholderColor[1],
			itemDef.PlaceholderColor[2],
			itemDef.PlaceholderColor[3]
		),
		Parent = droppedFolder,
		Shape = shape,
		CanCollide = false,
	})
	part:SetAttribute("DropId", dropId)
	part:SetAttribute("ItemId", itemDef.Id)
	part:SetAttribute("AssetKey", itemDef.AssetKey)

	local portionText = if topPortions ~= nil
		then string.format(" (%d/%d left)", topPortions, itemDef.ResourceUnits)
		else ""
	local tag = string.format("%s x%d%s\n[Dropped]", itemDef.DisplayName, quantity, portionText)
	addLabel(part, tag, 1.8, Color3.fromRGB(255, 232, 160), UDim2.fromOffset(155, 40))

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PickupDroppedPrompt"
	prompt.ActionText = "Pick Up"
	prompt.ObjectText = string.format("%s x%d", itemDef.DisplayName, quantity)
	prompt.HoldDuration = 0.15
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = part

	return part, prompt
end

local function buildSupermarket(root: Folder, origin: Vector3): (Folder, { CFrame })
	local smFolder = Instance.new("Folder")
	smFolder.Name = "DayZero_Supermarket"
	smFolder.Parent = root

	local wallColor = Color3.fromRGB(196, 194, 186)
	local floorColor = Color3.fromRGB(148, 150, 152)
	local shelfColor = Color3.fromRGB(112, 118, 124)

	-- Floor & Roof
	makePart({
		Name = "Floor",
		Size = Vector3.new(80, 1, 70),
		CFrame = CFrame.new(origin + Vector3.new(0, 0, 0)),
		Color = floorColor,
		Parent = smFolder,
	})
	local spawnLoc = Instance.new("SpawnLocation")
	spawnLoc.Name = "SupermarketSpawn"
	spawnLoc.Size = Vector3.new(8, 0.5, 6)
	spawnLoc.CFrame = CFrame.new(origin + Vector3.new(0, 0.75, 28))
	spawnLoc.Anchored = true
	spawnLoc.CanCollide = true
	spawnLoc.Transparency = 0.5
	spawnLoc.Color = Color3.fromRGB(95, 130, 110)
	spawnLoc.Material = Enum.Material.SmoothPlastic
	spawnLoc.Duration = 0
	spawnLoc.Parent = smFolder
	makePart({
		Name = "Roof",
		Size = Vector3.new(82, 1, 72),
		CFrame = CFrame.new(origin + Vector3.new(0, 15, 0)),
		Color = Color3.fromRGB(130, 130, 134),
		Parent = smFolder,
	})

	-- Exterior Walls
	makePart({
		Name = "NorthWall",
		Size = Vector3.new(80, 14, 1),
		CFrame = CFrame.new(origin + Vector3.new(0, 7.5, -35)),
		Color = wallColor,
		Parent = smFolder,
	})
	makePart({
		Name = "WestWall",
		Size = Vector3.new(1, 14, 70),
		CFrame = CFrame.new(origin + Vector3.new(-40, 7.5, 0)),
		Color = wallColor,
		Parent = smFolder,
	})
	makePart({
		Name = "EastWall",
		Size = Vector3.new(1, 14, 70),
		CFrame = CFrame.new(origin + Vector3.new(40, 7.5, 0)),
		Color = wallColor,
		Parent = smFolder,
	})
	-- Front wall with entrance archway (closed off slightly behind spawn so players stay inside)
	buildWallWithOpening(
		smFolder,
		"SouthWall",
		origin + Vector3.new(0, 7.5, 35),
		80,
		14,
		1,
		"X",
		0,
		14,
		0,
		10,
		wallColor
	)
	-- Glass doors at entrance (non-escapably sealed during chaos)
	local entranceGlass = makePart({
		Name = "EntranceSignGlass",
		Size = Vector3.new(14, 10, 0.5),
		CFrame = CFrame.new(origin + Vector3.new(0, 5.5, 35.2)),
		Color = Color3.fromRGB(120, 150, 165),
		Transparency = 0.65,
		Parent = smFolder,
	})
	addLabel(entranceGlass, "SUPERMARKET ENTRANCE\nGRAB SUPPLIES!", 3.5, Color3.fromRGB(255, 220, 120), UDim2.fromOffset(220, 52))

	-- Checkout Counters
	for _, xPos in ipairs({ -18, 18 }) do
		local counter = makePart({
			Name = "CheckoutCounter",
			Size = Vector3.new(12, 3.2, 3),
			CFrame = CFrame.new(origin + Vector3.new(xPos, 2.1, 19)),
			Color = Color3.fromRGB(92, 108, 122),
			Parent = smFolder,
		})
		makePart({
			Name = "CashRegister",
			Size = Vector3.new(2, 1.4, 1.8),
			CFrame = CFrame.new(origin + Vector3.new(xPos - 3, 4.4, 19)),
			Color = Color3.fromRGB(64, 68, 72),
			Parent = smFolder,
		})
		addLabel(counter, "CHECKOUT", 2.6, Color3.fromRGB(220, 220, 220), UDim2.fromOffset(120, 30))
	end

	-- 4 Navigable Shelf Rows
	local shelfXs = { -26, -9, 9, 26 }
	for i, xPos in ipairs(shelfXs) do
		makePart({
			Name = "ShelfRow_" .. tostring(i),
			Size = Vector3.new(3, 6, 28),
			CFrame = CFrame.new(origin + Vector3.new(xPos, 3.5, -6)),
			Color = shelfColor,
			Parent = smFolder,
		})
		-- Mid-shelf visual ledges
		makePart({
			Name = "ShelfLedge_" .. tostring(i),
			Size = Vector3.new(3.8, 0.35, 28),
			CFrame = CFrame.new(origin + Vector3.new(xPos, 2.9, -6)),
			Color = Color3.fromRGB(138, 142, 146),
			Parent = smFolder,
		})
	end

	-- Back Supply Tables
	for _, xPos in ipairs({ -16, 16 }) do
		makePart({
			Name = "BackTable",
			Size = Vector3.new(8, 2.8, 3),
			CFrame = CFrame.new(origin + Vector3.new(xPos, 1.9, -29)),
			Color = Color3.fromRGB(122, 108, 92),
			Parent = smFolder,
		})
	end

	-- Overhead Lights
	for _, lx in ipairs({ -20, 0, 20 }) do
		for _, lz in ipairs({ -18, 8, 25 }) do
			addCeilingLight(smFolder, origin + Vector3.new(lx, 14.3, lz), 1.4, 42)
		end
	end

	local pickupsFolder = Instance.new("Folder")
	pickupsFolder.Name = "Pickups"
	pickupsFolder.Parent = smFolder
	WorldBuilder.SpawnSupermarketPickups(pickupsFolder, origin)

	local spawns = {
		CFrame.new(origin + Vector3.new(0, 3.5, 28), origin + Vector3.new(0, 3.5, 0)),
		CFrame.new(origin + Vector3.new(-4, 3.5, 28), origin + Vector3.new(-4, 3.5, 0)),
		CFrame.new(origin + Vector3.new(4, 3.5, 28), origin + Vector3.new(4, 3.5, 0)),
		CFrame.new(origin + Vector3.new(0, 3.5, 31), origin + Vector3.new(0, 3.5, 0)),
	}

	return pickupsFolder, spawns
end

local function createSilhouette(parent: Instance, position: Vector3, lookAtPos: Vector3): (Model, PointLight)
	local model = Instance.new("Model")
	model.Name = "NightThreatSilhouette"
	model.Parent = parent

	local cf = CFrame.new(position, lookAtPos)
	local torso = makePart({
		Name = "Body",
		Size = Vector3.new(2.2, 5.2, 1.2),
		CFrame = cf,
		Color = Color3.fromRGB(12, 12, 16),
		Transparency = 1,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "Head",
		Size = Vector3.new(1.5, 1.6, 1.5),
		CFrame = cf * CFrame.new(0, 3.4, 0),
		Color = Color3.fromRGB(10, 10, 14),
		Transparency = 1,
		CanCollide = false,
		Parent = model,
	})
	-- Faint eerie eyes
	for _, ex in ipairs({ -0.32, 0.32 }) do
		local eye = makePart({
			Name = "Eye",
			Size = Vector3.new(0.22, 0.16, 0.22),
			CFrame = cf * CFrame.new(ex, 3.5, -0.75),
			Color = Color3.fromRGB(235, 65, 65),
			Transparency = 1,
			CanCollide = false,
			Parent = model,
		})
		eye.Material = Enum.Material.Neon
	end

	local warnLight = Instance.new("PointLight")
	warnLight.Name = "ThreatWarningLight"
	warnLight.Color = Color3.fromRGB(220, 45, 45)
	warnLight.Brightness = 0
	warnLight.Range = 22
	warnLight.Parent = torso

	return model, warnLight
end

local function buildWindowRig(
	parent: Instance,
	id: string,
	roomName: string,
	centerPos: Vector3,
	alongAxis: "X" | "Z",
	outsideOffset: Vector3
): WindowRig
	local winFolder = Instance.new("Folder")
	winFolder.Name = "Window_" .. id
	winFolder.Parent = parent

	local glassSize = if alongAxis == "X" then Vector3.new(7.8, 4.8, 0.35) else Vector3.new(0.35, 4.8, 7.8)
	local glassPart = makePart({
		Name = "WindowGlass",
		Size = glassSize,
		CFrame = CFrame.new(centerPos),
		Color = Color3.fromRGB(150, 185, 205),
		Transparency = 0.65,
		CanCollide = true,
		Parent = winFolder,
	})
	glassPart:SetAttribute("WindowId", id)
	glassPart:SetAttribute("AssetKey", "prop_shelter_window")

	-- Wooden boards / cover model (hidden until Covered)
	local coverModel = Instance.new("Model")
	coverModel.Name = "WindowCover"
	coverModel.Parent = winFolder

	for i = -1, 1 do
		local plankSize = if alongAxis == "X" then Vector3.new(8.2, 1.2, 0.45) else Vector3.new(0.45, 1.2, 8.2)
		local insetDir = -outsideOffset.Unit * 0.45
		makePart({
			Name = "Plank_" .. tostring(i + 2),
			Size = plankSize,
			CFrame = CFrame.new(centerPos + insetDir + Vector3.new(0, i * 1.5, 0)),
			Color = Color3.fromRGB(118, 88, 62),
			Transparency = 1,
			CanCollide = false,
			Parent = coverModel,
		})
	end

	-- Interaction anchor inside the room
	local insidePos = centerPos - outsideOffset.Unit * 1.4
	local interactAnchor = makePart({
		Name = "InteractAnchor",
		Size = Vector3.new(1, 1, 1),
		CFrame = CFrame.new(insidePos),
		Color = Color3.fromRGB(255, 255, 255),
		Transparency = 1,
		CanCollide = false,
		Parent = winFolder,
	})

	local statusLabel = addLabel(
		interactAnchor,
		roomName .. " Window\n[OPEN - EXPOSED]",
		2.6,
		Color3.fromRGB(255, 110, 110),
		UDim2.fromOffset(190, 48)
	)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "WindowPrompt"
	prompt.ActionText = "Close Window"
	prompt.ObjectText = roomName .. " Window"
	prompt.HoldDuration = 0.25
	prompt.MaxActivationDistance = 11
	prompt.RequiresLineOfSight = false
	prompt.Parent = interactAnchor

	-- Exterior silhouette for nighttime horror encounter
	local silhouettePos = centerPos + outsideOffset + Vector3.new(0, -1.2, 0)
	local silhouetteModel, warnLight = createSilhouette(winFolder, silhouettePos, centerPos)

	return {
		Id = id,
		RoomName = roomName,
		Prompt = prompt,
		GlassPart = glassPart,
		CoverModel = coverModel,
		StatusLabel = statusLabel,
		SilhouetteModel = silhouetteModel,
		WarningLight = warnLight,
	}
end

function WorldBuilder.ApplyWindowVisual(rig: WindowRig, windowState: string)
	if windowState == "Open" then
		rig.GlassPart.Transparency = 0.92
		rig.GlassPart.CanCollide = false
		for _, p in ipairs(rig.CoverModel:GetChildren()) do
			if p:IsA("BasePart") then
				p.Transparency = 1
				p.CanCollide = false
			end
		end
		rig.StatusLabel.Text = rig.RoomName .. " Window\n[OPEN - EXPOSED]"
		rig.StatusLabel.TextColor3 = Color3.fromRGB(255, 95, 95)
		rig.Prompt.ActionText = "Close Window"
	elseif windowState == "Closed" then
		rig.GlassPart.Transparency = 0.55
		rig.GlassPart.CanCollide = true
		for _, p in ipairs(rig.CoverModel:GetChildren()) do
			if p:IsA("BasePart") then
				p.Transparency = 1
				p.CanCollide = false
			end
		end
		rig.StatusLabel.Text = rig.RoomName .. " Window\n[CLOSED - UNCOVERED]"
		rig.StatusLabel.TextColor3 = Color3.fromRGB(255, 200, 90)
		rig.Prompt.ActionText = "Cover Window"
	else -- Covered
		rig.GlassPart.Transparency = 0.55
		rig.GlassPart.CanCollide = true
		for _, p in ipairs(rig.CoverModel:GetChildren()) do
			if p:IsA("BasePart") then
				p.Transparency = 0
				p.CanCollide = true
			end
		end
		rig.StatusLabel.Text = rig.RoomName .. " Window\n[COVERED - SAFE]"
		rig.StatusLabel.TextColor3 = Color3.fromRGB(110, 235, 140)
		rig.Prompt.ActionText = "Uncover (Day Only)"
	end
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
	local restrictText = if rig.AllowedCategories
		then table.concat(rig.AllowedCategories, "/")
		else "All Items"
	if isAccessible then
		rig.StatusLabel.Text = string.format("%s\n[%s | %d slots]", rig.DisplayName, restrictText, capacity)
		rig.Prompt.Enabled = true
	else
		rig.StatusLabel.Text = string.format("%s\n[ROOM UNAVAILABLE]", rig.DisplayName)
		rig.Prompt.Enabled = false
	end
end

function WorldBuilder.ApplyBlockedRoomVisual(world: BuiltWorld, isUnlocked: boolean)
	for _, p in ipairs(world.BlockedRoomBarrierParts) do
		p.Transparency = if isUnlocked then 1 else 0
		p.CanCollide = not isUnlocked
	end
	if isUnlocked then
		world.BlockedRoomLabel.Text = "DINING ROOM\n(UNLOCKED)"
		world.BlockedRoomLabel.TextColor3 = Color3.fromRGB(120, 235, 145)
	else
		world.BlockedRoomLabel.Text = "DINING ROOM\n(LOCKED)"
		world.BlockedRoomLabel.TextColor3 = Color3.fromRGB(255, 185, 110)
	end
end

function WorldBuilder.SyncRoomBarriers(world: BuiltWorld, shelterState: any)
	for roomId, barrier in pairs(world.RoomBarriers) do
		local room = shelterState.Rooms[roomId]
		local unlocked = room ~= nil and room.IsUnlocked and room.Level >= 1
		for _, p in ipairs(barrier.Parts) do
			p.Transparency = if unlocked then 1 else 0.15
			p.CanCollide = not unlocked
		end
		if unlocked then
			barrier.Label.Text = string.format("%s\n(Lv%d UNLOCKED)", barrier.DisplayName, room.Level)
			barrier.Label.TextColor3 = Color3.fromRGB(120, 235, 145)
		else
			barrier.Label.Text = string.format("%s\n(LOCKED — Lv0)", barrier.DisplayName)
			barrier.Label.TextColor3 = Color3.fromRGB(255, 185, 110)
		end
	end
end

local ROOM_NPC_ANCHORS: { [string]: Vector3 } = {
	living_room = Vector3.new(-6, 3.6, 5),
	kitchen = Vector3.new(8, 3.6, 12),
	blocked_room = Vector3.new(12, 3.6, -10),
	pantry = Vector3.new(30, 3.6, 12),
	garage = Vector3.new(-32, 3.6, 12),
	bedroom = Vector3.new(-10, 17.2, -10),
	secondary_bedroom = Vector3.new(10, 17.2, -10),
	guest_bedroom = Vector3.new(10, 17.2, 10),
	office = Vector3.new(-10, 17.2, 10),
	materials_storage = Vector3.new(-14, -8.8, 10),
	workshop = Vector3.new(0, -8.8, 10),
	electrical_room = Vector3.new(14, -8.8, 10),
	infirmary = Vector3.new(-14, -8.8, -10),
	water_reservoir = Vector3.new(0, -8.8, -10),
	reinforced_shelter = Vector3.new(14, -8.8, -10),
	garden_area = Vector3.new(-14, 3.6, -34),
	water_collection_area = Vector3.new(14, 3.6, -34),
}

function WorldBuilder.SyncNPCVisuals(world: BuiltWorld, npcRecords: { any })
	local activeIds: { [string]: boolean } = {}
	local roomOffsets: { [string]: number } = {}

	for _, rec in ipairs(npcRecords) do
		activeIds[rec.SurvivorId] = true
		local roomKey = if ROOM_NPC_ANCHORS[rec.Location] then rec.Location else "living_room"
		local idxInRoom = roomOffsets[roomKey] or 0
		roomOffsets[roomKey] = idxInRoom + 1

		local baseAnchor = ROOM_NPC_ANCHORS[roomKey]
		local pos = world.ShelterOrigin + baseAnchor + Vector3.new(idxInRoom * 3.0, 0, 0)

		local model = world.NPCsFolder:FindFirstChild(rec.SurvivorId) :: Model?
		if not model then
			model = Instance.new("Model")
			model.Name = rec.SurvivorId
			model.Parent = world.NPCsFolder

			local torso = makePart({
				Name = "Torso",
				Size = Vector3.new(2, 3, 1),
				CFrame = CFrame.new(pos),
				Color = Color3.fromRGB(120, 134, 150),
				Parent = model,
			})
			makePart({
				Name = "Head",
				Size = Vector3.new(1.4, 1.4, 1.4),
				CFrame = CFrame.new(pos + Vector3.new(0, 2.3, 0)),
				Color = Color3.fromRGB(186, 172, 156),
				Parent = model,
			})
			addLabel(torso, rec.DisplayName, 3.8, Color3.fromRGB(190, 225, 245), UDim2.fromOffset(195, 48))
		end

		local torso = model:FindFirstChild("Torso") :: BasePart?
		local head = model:FindFirstChild("Head") :: BasePart?
		if torso and head then
			if rec.Survival.IsAlive then
				torso.CFrame = CFrame.new(pos)
				torso.Color = Color3.fromRGB(120, 134, 150)
				head.CFrame = CFrame.new(pos + Vector3.new(0, 2.3, 0))
			else
				-- Visual indicator for dead NPC
				torso.CFrame = CFrame.new(pos - Vector3.new(0, 1.4, 0)) * CFrame.Angles(math.rad(90), 0, 0)
				torso.Color = Color3.fromRGB(75, 58, 58)
				head.CFrame = CFrame.new(pos + Vector3.new(0, -1.4, -2.0))
			end
			local bb = torso:FindFirstChild("WorldLabel")
			local lbl = bb and bb:FindFirstChild("Frame") and bb.Frame:FindFirstChildOfClass("TextLabel")
			if lbl then
				if rec.Survival.IsAlive then
					lbl.Text = string.format(
						"%s [%s]\n%d/%dE | %s",
						rec.DisplayName,
						rec.Profession,
						rec.RemainingEnergy,
						rec.MaxEnergy,
						rec.BehaviorState
					)
					lbl.TextColor3 = Color3.fromRGB(190, 230, 250)
				else
					lbl.Text = string.format("%s [DEAD]\n(%s)", rec.DisplayName, tostring(rec.Survival.DeathReason or "Perished"))
					lbl.TextColor3 = Color3.fromRGB(255, 110, 110)
				end
			end
		end
	end

	-- Remove NPC models no longer in registry (e.g. after match reset)
	for _, child in ipairs(world.NPCsFolder:GetChildren()) do
		if not activeIds[child.Name] then
			child:Destroy()
		end
	end
end

local function buildShelter(root: Folder, origin: Vector3): ({ [string]: ContainerRig }, ProximityPrompt, { [string]: WindowRig }, { CFrame }, Model?, { BasePart }, TextLabel, { [string]: { Parts: { BasePart }, Label: TextLabel, DisplayName: string } })
	local shFolder = Instance.new("Folder")
	shFolder.Name = "DayOne_Shelter"
	shFolder.Parent = root

	local wallH = 12
	local wallCenterY = 1.1 + wallH / 2 -- 7.1
	local extWallColor = Color3.fromRGB(172, 168, 158)
	local intWallColor = Color3.fromRGB(192, 188, 178)

	-- Exterior Yard
	makePart({
		Name = "YardGround",
		Size = Vector3.new(110, 1, 110),
		CFrame = CFrame.new(origin + Vector3.new(0, 0, 0)),
		Color = Color3.fromRGB(64, 78, 58),
		Parent = shFolder,
	})

	-- House Floor & Roof (48 x 40)
	makePart({
		Name = "HouseFloor",
		Size = Vector3.new(48, 0.6, 40),
		CFrame = CFrame.new(origin + Vector3.new(0, 0.8, 0)),
		Color = Color3.fromRGB(128, 108, 86),
		Parent = shFolder,
	})
	makePart({
		Name = "HouseRoof",
		Size = Vector3.new(50, 1, 42),
		CFrame = CFrame.new(origin + Vector3.new(0, 13.6, 0)),
		Color = Color3.fromRGB(78, 74, 72),
		Parent = shFolder,
	})

	-- Exterior South Wall (Z = +20) with Front Door at X = -12
	buildWallWithOpening(
		shFolder,
		"ExtSouthWall",
		origin + Vector3.new(0, wallCenterY, 20),
		48,
		wallH,
		1,
		"X",
		-12,
		5,
		0,
		8,
		extWallColor
	)
	local frontDoor = makePart({
		Name = "FrontExteriorDoor",
		Size = Vector3.new(4.8, 7.9, 0.5),
		CFrame = CFrame.new(origin + Vector3.new(-12, 5.05, 20)),
		Color = Color3.fromRGB(98, 70, 52),
		Parent = shFolder,
	})
	addLabel(frontDoor, "FRONT DOOR\n(LOCKED)", 1.5, Color3.fromRGB(220, 220, 220), UDim2.fromOffset(140, 38))

	-- Exterior East Wall (X = +24) with Back Door at Z = +10
	buildWallWithOpening(
		shFolder,
		"ExtEastWall",
		origin + Vector3.new(24, wallCenterY, 0),
		40,
		wallH,
		1,
		"Z",
		10,
		5,
		0,
		8,
		extWallColor
	)
	local backDoor = makePart({
		Name = "BackExteriorDoor",
		Size = Vector3.new(0.5, 7.9, 4.8),
		CFrame = CFrame.new(origin + Vector3.new(24, 5.05, 10)),
		Color = Color3.fromRGB(98, 70, 52),
		Parent = shFolder,
	})
	addLabel(backDoor, "BACK DOOR\n(LOCKED)", 1.5, Color3.fromRGB(220, 220, 220), UDim2.fromOffset(140, 38))

	-- Exterior West Wall (X = -24) with Living Room Window at Z = +10
	buildWallWithOpening(
		shFolder,
		"ExtWestWall",
		origin + Vector3.new(-24, wallCenterY, 0),
		40,
		wallH,
		1,
		"Z",
		10,
		8,
		3,
		8,
		extWallColor
	)

	-- Exterior North Wall (Z = -20) with Bedroom Window at X = -12
	buildWallWithOpening(
		shFolder,
		"ExtNorthWall",
		origin + Vector3.new(0, wallCenterY, -20),
		48,
		wallH,
		1,
		"X",
		-12,
		8,
		3,
		8,
		extWallColor
	)

	-- Interior Divider Walls (X = 0 and Z = 0)
	-- Living Room <-> Kitchen doorway at X = 0, Z = +10
	buildWallWithOpening(
		shFolder,
		"IntDivider_NS",
		origin + Vector3.new(0, wallCenterY, 0),
		40,
		wallH,
		0.8,
		"Z",
		10,
		7,
		0,
		8.5,
		intWallColor
	)
	-- Living Room <-> Bedroom doorway at X = -12, Z = 0
	-- Kitchen <-> Blocked Room sealed door at X = +12, Z = 0
	buildWallWithOpening(
		shFolder,
		"IntDivider_EW_West",
		origin + Vector3.new(-12, wallCenterY, 0),
		24,
		wallH,
		0.8,
		"X",
		0,
		7,
		0,
		8.5,
		intWallColor
	)
	buildWallWithOpening(
		shFolder,
		"IntDivider_EW_East",
		origin + Vector3.new(12, wallCenterY, 0),
		24,
		wallH,
		0.8,
		"X",
		0,
		5,
		0,
		8,
		intWallColor
	)

	-- Blocked / Locked Room Barricaded Door (X = +12, Z = 0)
	local blockedDoor = makePart({
		Name = "BlockedRoomDoor",
		Size = Vector3.new(4.8, 7.9, 0.5),
		CFrame = CFrame.new(origin + Vector3.new(12, 5.05, 0)),
		Color = Color3.fromRGB(84, 72, 64),
		Parent = shFolder,
	})
	local plank1 = makePart({
		Name = "BarricadePlank1",
		Size = Vector3.new(6.2, 0.9, 0.35),
		CFrame = CFrame.new(origin + Vector3.new(12, 6.0, 0.45)) * CFrame.Angles(0, 0, math.rad(14)),
		Color = Color3.fromRGB(132, 98, 66),
		Parent = shFolder,
	})
	local plank2 = makePart({
		Name = "BarricadePlank2",
		Size = Vector3.new(6.2, 0.9, 0.35),
		CFrame = CFrame.new(origin + Vector3.new(12, 4.1, 0.45)) * CFrame.Angles(0, 0, math.rad(-12)),
		Color = Color3.fromRGB(132, 98, 66),
		Parent = shFolder,
	})
	local blockedRoomBarrierParts: { BasePart } = { blockedDoor, plank1, plank2 }
	local blockedRoomLabel = addLabel(blockedDoor, "BLOCKED ROOM\n(LOCKED)", 2.2, Color3.fromRGB(255, 185, 110), UDim2.fromOffset(175, 44))

	-- Room Floor Markers / Simple Low-Poly Furniture Placeholders
	-- Living Room (SW)
	local couch = makePart({
		Name = "LivingRoomCouch",
		Size = Vector3.new(8, 2.2, 3.2),
		CFrame = CFrame.new(origin + Vector3.new(-10, 2.2, 14)),
		Color = Color3.fromRGB(96, 108, 116),
		Parent = shFolder,
	})
	addLabel(couch, "LIVING ROOM", 3.5, Color3.fromRGB(215, 225, 235), UDim2.fromOffset(140, 30))

	-- Kitchen (SE)
	local kitchenCounter = makePart({
		Name = "KitchenCounter",
		Size = Vector3.new(10, 3.0, 3.2),
		CFrame = CFrame.new(origin + Vector3.new(15, 2.6, 17.5)),
		Color = Color3.fromRGB(146, 148, 142),
		Parent = shFolder,
	})
	addLabel(kitchenCounter, "KITCHEN", 3.2, Color3.fromRGB(215, 225, 235), UDim2.fromOffset(120, 30))

	-- Logical Shelter Storage Containers across Ground, Upper, and Basement floors
	local containerPlacements = {
		general_crate = {
			Pos = Vector3.new(10, 2.6, 8),
			Size = Vector3.new(4.2, 3.0, 3.2),
			Color = Color3.fromRGB(136, 104, 68),
			LabelColor = Color3.fromRGB(150, 240, 175),
		},
		food_cabinet = {
			Pos = Vector3.new(20, 3.1, 17.2),
			Size = Vector3.new(3.6, 4.0, 2.4),
			Color = Color3.fromRGB(156, 126, 94),
			LabelColor = Color3.fromRGB(255, 215, 130),
		},
		water_container = {
			Pos = Vector3.new(4.2, 2.8, 17.2),
			Size = Vector3.new(3.0, 3.4, 2.8),
			Color = Color3.fromRGB(76, 124, 166),
			LabelColor = Color3.fromRGB(145, 210, 255),
		},
		refrigerator = {
			Pos = Vector3.new(21.4, 3.8, 3.2),
			Size = Vector3.new(3.0, 5.4, 3.0),
			Color = Color3.fromRGB(214, 218, 222),
			LabelColor = Color3.fromRGB(185, 235, 255),
		},
		tool_storage = {
			Pos = Vector3.new(-3.2, 2.6, 17.4),
			Size = Vector3.new(3.6, 3.0, 2.4),
			Color = Color3.fromRGB(142, 74, 72),
			LabelColor = Color3.fromRGB(255, 190, 150),
		},
		pantry_shelves = {
			Pos = Vector3.new(32, 2.8, 12),
			Size = Vector3.new(3.4, 3.8, 2.4),
			Color = Color3.fromRGB(160, 134, 98),
			LabelColor = Color3.fromRGB(255, 215, 130),
		},
		garage_rack = {
			Pos = Vector3.new(-32, 2.8, 12),
			Size = Vector3.new(3.6, 3.4, 2.4),
			Color = Color3.fromRGB(132, 86, 78),
			LabelColor = Color3.fromRGB(255, 190, 150),
		},
		weapon_storage = {
			Pos = Vector3.new(-3.2, 16.5, -17.2),
			Size = Vector3.new(3.4, 4.0, 2.2),
			Color = Color3.fromRGB(82, 88, 96),
			LabelColor = Color3.fromRGB(240, 165, 165),
		},
		basement_materials_rack = {
			Pos = Vector3.new(-14, -9.8, 10),
			Size = Vector3.new(4.0, 3.4, 2.6),
			Color = Color3.fromRGB(130, 114, 92),
			LabelColor = Color3.fromRGB(235, 205, 155),
		},
		basement_water_tank = {
			Pos = Vector3.new(0, -9.6, -10),
			Size = Vector3.new(3.8, 4.0, 3.8),
			Color = Color3.fromRGB(68, 116, 162),
			LabelColor = Color3.fromRGB(145, 210, 255),
		},
	}

	-- Minimal 3-Floor Graybox Extensions (Upper Floor Y=14, Basement Y=-12, Exterior Yard, Stairs & Locked Barriers)
	local roomBarriers: { [string]: { Parts: { BasePart }, Label: TextLabel, DisplayName: string } } = {}
	local function addRoomZone(roomId: string, displayName: string, floorPos: Vector3, floorSize: Vector3, barrierPos: Vector3?, floorColor: Color3)
		local fl = makePart({
			Name = "Floor_" .. roomId,
			Size = floorSize,
			CFrame = CFrame.new(origin + floorPos),
			Color = floorColor,
			Parent = shFolder,
		})
		addLabel(fl, displayName, 4.5, Color3.fromRGB(215, 228, 240), UDim2.fromOffset(170, 34))
		if barrierPos then
			local bPart = makePart({
				Name = "Barrier_" .. roomId,
				Size = Vector3.new(6, 7.5, 0.8),
				CFrame = CFrame.new(origin + barrierPos),
				Color = Color3.fromRGB(96, 74, 58),
				Transparency = 0.15,
				Parent = shFolder,
			})
			local bLbl = addLabel(bPart, displayName .. "\n(LOCKED — Lv0)", 1.5, Color3.fromRGB(255, 185, 110), UDim2.fromOffset(175, 42))
			roomBarriers[roomId] = { Parts = { bPart }, Label = bLbl, DisplayName = displayName }
		end
	end

	-- Ground floor unlockable side rooms (Pantry East, Garage West)
	addRoomZone("pantry", "Pantry", Vector3.new(31, 0.8, 12), Vector3.new(12, 0.6, 14), Vector3.new(25, 4.6, 12), Color3.fromRGB(134, 118, 96))
	addRoomZone("garage", "Garage", Vector3.new(-31, 0.8, 12), Vector3.new(12, 0.6, 14), Vector3.new(-25, 4.6, 12), Color3.fromRGB(108, 110, 114))

	-- Functional Stairs Up (Ground -> Upper Floor Y=14.0) & Down (Ground -> Basement Y=-12.0)
	local stairsUp = makePart({
		Name = "StairsToUpperFloor",
		Size = Vector3.new(5, 0.8, 18),
		CFrame = CFrame.new(origin + Vector3.new(-18, 7.4, -2)) * CFrame.Angles(math.rad(-36), 0, 0),
		Color = Color3.fromRGB(122, 102, 82),
		Parent = shFolder,
	})
	addLabel(stairsUp, "STAIRS -> UPPER FLOOR", 3.0, Color3.fromRGB(220, 235, 250), UDim2.fromOffset(175, 32))

	local stairsDown = makePart({
		Name = "StairsToBasement",
		Size = Vector3.new(5, 0.8, 18),
		CFrame = CFrame.new(origin + Vector3.new(18, -5.6, -2)) * CFrame.Angles(math.rad(36), 0, 0),
		Color = Color3.fromRGB(98, 98, 102),
		Parent = shFolder,
	})
	addLabel(stairsDown, "STAIRS -> BASEMENT", 3.0, Color3.fromRGB(220, 235, 250), UDim2.fromOffset(175, 32))

	-- Upper Floor Slab (Y = 14.0): Main Bedroom (unlocked), Secondary Bedroom, Guest Bedroom, Office
	makePart({
		Name = "UpperFloorSlab",
		Size = Vector3.new(48, 0.8, 40),
		CFrame = CFrame.new(origin + Vector3.new(0, 14.0, 0)),
		Color = Color3.fromRGB(126, 110, 90),
		Parent = shFolder,
	})
	addRoomZone("secondary_bedroom", "Secondary Bedroom", Vector3.new(12, 14.5, -10), Vector3.new(20, 0.2, 16), Vector3.new(12, 18.2, -2), Color3.fromRGB(118, 122, 134))
	addRoomZone("guest_bedroom", "Guest Bedroom", Vector3.new(12, 14.5, 10), Vector3.new(20, 0.2, 16), Vector3.new(2, 18.2, 10), Color3.fromRGB(118, 128, 130))
	addRoomZone("office", "Office", Vector3.new(-12, 14.5, 10), Vector3.new(18, 0.2, 16), Vector3.new(-12, 18.2, 2), Color3.fromRGB(128, 120, 108))

	-- Basement Slab (Y = -12.0): Materials Storage, Workshop, Electrical, Infirmary, Water Reservoir, Reinforced Shelter
	makePart({
		Name = "BasementFloorSlab",
		Size = Vector3.new(52, 0.8, 40),
		CFrame = CFrame.new(origin + Vector3.new(0, -12.0, 0)),
		Color = Color3.fromRGB(88, 90, 94),
		Parent = shFolder,
	})
	addRoomZone("materials_storage", "Materials Storage", Vector3.new(-14, -11.5, 10), Vector3.new(14, 0.2, 16), Vector3.new(-14, -7.8, 2), Color3.fromRGB(102, 96, 86))
	addRoomZone("workshop", "Workshop", Vector3.new(0, -11.5, 10), Vector3.new(12, 0.2, 16), Vector3.new(0, -7.8, 2), Color3.fromRGB(106, 92, 84))
	addRoomZone("electrical_room", "Electrical Room (Future)", Vector3.new(14, -11.5, 10), Vector3.new(14, 0.2, 16), Vector3.new(14, -7.8, 2), Color3.fromRGB(96, 98, 106))
	addRoomZone("infirmary", "Infirmary (Future)", Vector3.new(-14, -11.5, -10), Vector3.new(14, 0.2, 16), Vector3.new(-14, -7.8, -2), Color3.fromRGB(108, 118, 120))
	addRoomZone("water_reservoir", "Water Reservoir", Vector3.new(0, -11.5, -10), Vector3.new(12, 0.2, 16), Vector3.new(0, -7.8, -2), Color3.fromRGB(78, 102, 124))
	addRoomZone("reinforced_shelter", "Reinforced Shelter", Vector3.new(14, -11.5, -10), Vector3.new(14, 0.2, 16), Vector3.new(14, -7.8, -2), Color3.fromRGB(84, 86, 92))

	-- Exterior Yard Production Zones (North Yard)
	addRoomZone("garden_area", "Garden Area", Vector3.new(-14, 0.8, -34), Vector3.new(14, 0.5, 12), Vector3.new(-14, 4.0, -28), Color3.fromRGB(82, 104, 68))
	addRoomZone("water_collection_area", "Water Collector", Vector3.new(14, 0.8, -34), Vector3.new(14, 0.5, 12), Vector3.new(14, 4.0, -28), Color3.fromRGB(68, 96, 118))

	local containers: { [string]: ContainerRig } = {}
	local defaultStoragePrompt: ProximityPrompt? = nil

	for _, spec in ipairs(Config.Containers) do
		local place = containerPlacements[spec.Id]
		if place then
			local cPart = makePart({
				Name = "Container_" .. spec.Id,
				Size = place.Size,
				CFrame = CFrame.new(origin + place.Pos),
				Color = place.Color,
				Parent = shFolder,
			})
			cPart:SetAttribute("ContainerId", spec.Id)
			cPart:SetAttribute("AssetKey", spec.AssetKey)

			local restrictText = if spec.AllowedCategories
				then table.concat(spec.AllowedCategories, "/")
				else "All Items"
			local statusLabel = addLabel(
				cPart,
				string.format("%s\n[%s | %d slots]", spec.DisplayName, restrictText, spec.Capacity),
				place.Size.Y / 2 + 1.1,
				place.LabelColor,
				UDim2.fromOffset(195, 46)
			)

			local cPrompt = Instance.new("ProximityPrompt")
			cPrompt.Name = "ContainerPrompt"
			cPrompt.ActionText = "Open / Deposit"
			cPrompt.ObjectText = spec.DisplayName
			cPrompt.HoldDuration = 0.15
			cPrompt.MaxActivationDistance = 12
			cPrompt.RequiresLineOfSight = false
			cPrompt.Parent = cPart

			containers[spec.Id] = {
				Id = spec.Id,
				DisplayName = spec.DisplayName,
				RoomId = spec.RoomId,
				AllowedCategories = spec.AllowedCategories,
				Part = cPart,
				Prompt = cPrompt,
				StatusLabel = statusLabel,
			}
			if spec.Id == "general_crate" then
				defaultStoragePrompt = cPrompt
			end
		end
	end

	assert(defaultStoragePrompt ~= nil, "general_crate container must be configured in Config.Containers")
	local storagePrompt = defaultStoragePrompt :: ProximityPrompt

	-- Bedroom (NW)
	local bed = makePart({
		Name = "BedroomBed",
		Size = Vector3.new(5.5, 2.0, 8),
		CFrame = CFrame.new(origin + Vector3.new(-19, 2.1, -11)),
		Color = Color3.fromRGB(118, 128, 144),
		Parent = shFolder,
	})
	addLabel(bed, "BEDROOM", 3.2, Color3.fromRGB(215, 225, 235), UDim2.fromOffset(120, 30))

	-- NPC placeholder container (populated dynamically by WorldBuilder.SyncNPCVisuals from SurvivorRegistry)
	local companionModel: Model? = nil

	-- Interactable Windows
	local windows: { [string]: WindowRig } = {}
	windows.living_room_window = buildWindowRig(
		shFolder,
		"living_room_window",
		"Living Room",
		origin + Vector3.new(-24, 6.6, 10),
		"Z",
		Vector3.new(-4, 0, 0)
	)
	windows.bedroom_window = buildWindowRig(
		shFolder,
		"bedroom_window",
		"Bedroom",
		origin + Vector3.new(-12, 6.6, -20),
		"X",
		Vector3.new(0, 0, -4)
	)

	-- Soft interior house lights
	addCeilingLight(shFolder, origin + Vector3.new(-12, 12.8, 10), 1.0, 30, Color3.fromRGB(255, 234, 198))
	addCeilingLight(shFolder, origin + Vector3.new(12, 12.8, 10), 1.0, 30, Color3.fromRGB(255, 238, 206))
	addCeilingLight(shFolder, origin + Vector3.new(-12, 12.8, -10), 0.9, 28, Color3.fromRGB(255, 232, 195))

	local spawns = {
		CFrame.new(origin + Vector3.new(-12, 3.5, 10), origin + Vector3.new(-20, 3.5, 10)),
		CFrame.new(origin + Vector3.new(-8, 3.5, 10), origin + Vector3.new(-20, 3.5, 10)),
		CFrame.new(origin + Vector3.new(-12, 3.5, 6), origin + Vector3.new(-20, 3.5, 10)),
		CFrame.new(origin + Vector3.new(-8, 3.5, 6), origin + Vector3.new(-20, 3.5, 10)),
	}

	return containers, storagePrompt, windows, spawns, companionModel, blockedRoomBarrierParts, blockedRoomLabel, roomBarriers
end

-- Version 0.6.0: Minimal Graybox Physical Expedition Site (Abandoned Suburban Property)
local EXPEDITION_LOOT_PLAN = {
	-- Inside abandoned house (Food, Water, Luxury)
	{ ItemId = "canned_beans", Offset = Vector3.new(-10, 2.2, -6) },
	{ ItemId = "canned_beans", Offset = Vector3.new(-8, 2.2, -6) },
	{ ItemId = "canned_soup", Offset = Vector3.new(-10, 2.2, -2) },
	{ ItemId = "canned_soup", Offset = Vector3.new(-8, 2.2, -2) },
	{ ItemId = "emergency_ration", Offset = Vector3.new(-6, 2.2, -6) },
	{ ItemId = "emergency_ration", Offset = Vector3.new(-4, 2.2, -6) },
	{ ItemId = "water_bottle", Offset = Vector3.new(-12, 2.2, 4) },
	{ ItemId = "water_bottle", Offset = Vector3.new(-10, 2.2, 4) },
	{ ItemId = "water_bottle", Offset = Vector3.new(-8, 2.2, 4) },
	{ ItemId = "water_bottle", Offset = Vector3.new(-6, 2.2, 4) },
	{ ItemId = "water_gallon", Offset = Vector3.new(-12, 2.2, 8) },
	{ ItemId = "water_gallon", Offset = Vector3.new(-10, 2.2, 8) },
	{ ItemId = "chocolate_bar", Offset = Vector3.new(-4, 2.2, 8) },
	{ ItemId = "coffee_tin", Offset = Vector3.new(-2, 2.2, 8) },
	-- Detached garage & yard (Materials, Seeds, Tool)
	{ ItemId = "wood_planks", Offset = Vector3.new(12, 2.2, -8) },
	{ ItemId = "wood_planks", Offset = Vector3.new(15, 2.2, -8) },
	{ ItemId = "wood_planks", Offset = Vector3.new(12, 2.2, -4) },
	{ ItemId = "wood_planks", Offset = Vector3.new(15, 2.2, -4) },
	{ ItemId = "metal_scrap", Offset = Vector3.new(12, 2.2, 2) },
	{ ItemId = "metal_scrap", Offset = Vector3.new(15, 2.2, 2) },
	{ ItemId = "metal_scrap", Offset = Vector3.new(18, 2.2, 2) },
	{ ItemId = "nails_box", Offset = Vector3.new(12, 2.2, 6) },
	{ ItemId = "nails_box", Offset = Vector3.new(15, 2.2, 6) },
	{ ItemId = "toolbox", Offset = Vector3.new(18, 2.2, 6) },
	{ ItemId = "seed_packet", Offset = Vector3.new(0, 2.2, -16) },
	{ ItemId = "seed_packet", Offset = Vector3.new(3, 2.2, -16) },
	{ ItemId = "seed_packet", Offset = Vector3.new(6, 2.2, -16) },
}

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
	addLabel(returnGate, "RETURN TO SHELTER [E]", 3.6, Color3.fromRGB(165, 255, 185))
	local returnPrompt = Instance.new("ProximityPrompt")
	returnPrompt.ActionText = "Return to Shelter"
	returnPrompt.ObjectText = "Expedition Exit"
	returnPrompt.KeyboardKeyCode = Enum.KeyCode.E
	returnPrompt.MaxActivationDistance = 12
	returnPrompt.HoldDuration = 0.2
	returnPrompt.RequiresLineOfSight = false
	returnPrompt.Parent = returnGate

	-- Finite physical loot pickups
	local pickupsFolder = Instance.new("Folder")
	pickupsFolder.Name = "ExpeditionPickups"
	pickupsFolder.Parent = expFolder

	for idx, entry in ipairs(EXPEDITION_LOOT_PLAN) do
		local def = ItemCatalog.Get(entry.ItemId)
		if def then
			local pickupId = string.format("suburb_%02d_%s", idx, def.Id)
			local c = def.PlaceholderColor
			local sz = def.PlaceholderSize
			local part = makePart({
				Name = pickupId,
				Size = Vector3.new(sz[1], sz[2], sz[3]),
				CFrame = CFrame.new(origin + entry.Offset),
				Color = Color3.fromRGB(c[1], c[2], c[3]),
				Parent = pickupsFolder,
			})
			part:SetAttribute("PickupId", pickupId)
			part:SetAttribute("ItemId", def.Id)
			part:SetAttribute("AssetKey", def.AssetKey)
			part:SetAttribute("IsExpeditionPickup", true)

			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Scavenge"
			prompt.ObjectText = def.DisplayName
			prompt.KeyboardKeyCode = Enum.KeyCode.E
			prompt.MaxActivationDistance = 10
			prompt.HoldDuration = 0.15
			prompt.RequiresLineOfSight = false
			prompt.Parent = part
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

	local smOrigin = Vector3.new(
		Config.World.SupermarketOrigin.X,
		Config.World.SupermarketOrigin.Y,
		Config.World.SupermarketOrigin.Z
	)
	local shOrigin = Vector3.new(
		Config.World.ShelterOrigin.X,
		Config.World.ShelterOrigin.Y,
		Config.World.ShelterOrigin.Z
	)
	local expOrigin = Vector3.new(
		Config.World.ExpeditionOrigin.X,
		Config.World.ExpeditionOrigin.Y,
		Config.World.ExpeditionOrigin.Z
	)

	local pickupsFolder, smSpawns = buildSupermarket(root, smOrigin)
	local containers, storagePrompt, windows, shSpawns, soloCompanion, blockedParts, blockedLabel, roomBarriers = buildShelter(root, shOrigin)
	local expPickupsFolder, expSpawns, expReturnPrompt = buildExpeditionSuburb(root, expOrigin)

	return {
		RootFolder = root,
		SupermarketSpawns = smSpawns,
		ShelterSpawns = shSpawns,
		PickupsFolder = pickupsFolder,
		DroppedItemsFolder = droppedItemsFolder,
		NPCsFolder = npcsFolder,
		ShelterOrigin = shOrigin,
		Containers = containers,
		StoragePrompt = storagePrompt,
		Windows = windows,
		BlockedRoomBarrierParts = blockedParts,
		BlockedRoomLabel = blockedLabel,
		RoomBarriers = roomBarriers,
		SoloCompanionModel = soloCompanion,
		ExpeditionPickupsFolder = expPickupsFolder,
		ExpeditionSpawns = expSpawns,
		ExpeditionReturnPrompt = expReturnPrompt,
	}
end

return WorldBuilder
