--!strict
--[[
	HUDController.client.luau
	Minimal functional testing HUD for Version 0.2.0 (Inventory & Resource Management).
	Reuses the 0.1.0 HUD layout and adds functional bindings for inspecting backpack &
	shelter containers, depositing, withdrawing, dropping, container-to-container and
	player-to-player transfers, item-specific food/water consumption, aggregate available
	vs reserved stock, and resource reservation testing.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateSyncRemote = Remotes:WaitForChild("StateSync") :: RemoteEvent
local NotificationRemote = Remotes:WaitForChild("Notification") :: RemoteEvent
local RequestConsumeRemote = Remotes:WaitForChild("RequestConsume") :: RemoteEvent
local RequestRestartRemote = Remotes:WaitForChild("RequestRestart") :: RemoteEvent
local RequestDevActionRemote = Remotes:WaitForChild("RequestDevAction") :: RemoteEvent
local RequestInventoryActionRemote = Remotes:WaitForChild("RequestInventoryAction") :: RemoteEvent
local RequestShelterActionRemote = Remotes:WaitForChild("RequestShelterAction") :: RemoteEvent
local RequestSurvivorActionRemote = Remotes:WaitForChild("RequestSurvivorAction") :: RemoteEvent
local RequestProductionActionRemote = Remotes:WaitForChild("RequestProductionAction") :: RemoteEvent
local RequestExpeditionActionRemote = Remotes:WaitForChild("RequestExpeditionAction") :: RemoteEvent
local RequestTradeActionRemote = Remotes:WaitForChild("RequestTradeAction") :: RemoteEvent
local RequestSprintStateRemote = Remotes:WaitForChild("RequestSprintState") :: RemoteEvent
local ContainerOpenedRemote = Remotes:WaitForChild("ContainerOpened") :: RemoteEvent

-- Clean any existing HUD on respawn/reload
local existingGui = playerGui:FindFirstChild("VerticalSliceHUD")
if existingGui then
	existingGui:Destroy()
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "VerticalSliceHUD"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = false
screenGui.Parent = playerGui

local function addCorner(inst: GuiObject, radius: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 8)
	c.Parent = inst
end

local function makePanel(name: string, size: UDim2, pos: UDim2, anchor: Vector2?): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = size
	f.Position = pos
	f.AnchorPoint = anchor or Vector2.new(0, 0)
	f.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
	f.BackgroundTransparency = 0.16
	f.BorderSizePixel = 0
	f.Parent = screenGui
	addCorner(f, 8)
	return f
end

local function makeLabel(
	parent: Instance,
	text: string,
	size: UDim2,
	pos: UDim2,
	textSize: number,
	bold: boolean?,
	color: Color3?,
	alignX: Enum.TextXAlignment?
): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Size = size
	lbl.Position = pos
	lbl.BackgroundTransparency = 1
	lbl.Text = text
	lbl.TextSize = textSize
	lbl.Font = if bold then Enum.Font.GothamBold else Enum.Font.GothamMedium
	lbl.TextColor3 = color or Color3.fromRGB(238, 240, 244)
	lbl.TextXAlignment = alignX or Enum.TextXAlignment.Left
	lbl.TextWrapped = true
	lbl.Parent = parent
	return lbl
end

local function makeButton(parent: Instance, text: string, size: UDim2, pos: UDim2, bgColor: Color3): TextButton
	local btn = Instance.new("TextButton")
	btn.Size = size
	btn.Position = pos
	btn.BackgroundColor3 = bgColor
	btn.BorderSizePixel = 0
	btn.Text = text
	btn.TextSize = 12
	btn.Font = Enum.Font.GothamBold
	btn.TextColor3 = Color3.fromRGB(245, 245, 245)
	btn.AutoButtonColor = true
	btn.Parent = parent
	addCorner(btn, 6)
	return btn
end

-- 1. TOP CENTER: Phase & Timer Bar
local topPanel = makePanel("PhasePanel", UDim2.fromOffset(360, 62), UDim2.new(0.5, 0, 0, 10), Vector2.new(0.5, 0))
local phaseLabel = makeLabel(topPanel, "DAY 0 — SUPERMARKET", UDim2.new(1, -16, 0, 28), UDim2.fromOffset(8, 4), 18, true, Color3.fromRGB(255, 220, 120), Enum.TextXAlignment.Center)
local timerLabel = makeLabel(topPanel, "01:00", UDim2.new(1, -16, 0, 24), UDim2.fromOffset(8, 32), 20, true, Color3.fromRGB(245, 245, 245), Enum.TextXAlignment.Center)

-- 2. TOP LEFT: Survival Status & Quick Ration Buttons
local survivalPanel = makePanel("SurvivalPanel", UDim2.fromOffset(250, 322), UDim2.fromOffset(12, 12))
makeLabel(survivalPanel, "SURVIVOR STATUS", UDim2.new(1, -16, 0, 22), UDim2.fromOffset(8, 6), 13, true, Color3.fromRGB(175, 190, 210))
local hpLabel = makeLabel(survivalPanel, "Health: 100 / 100", UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, 30), 14, true, Color3.fromRGB(120, 230, 145))
local staminaLabel = makeLabel(survivalPanel, "Stamina: 100 / 100", UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, 52), 14, true, Color3.fromRGB(120, 195, 245))
local homeEnergyLabel = makeLabel(survivalPanel, "Home Energy: 4 / 4 E", UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, 74), 13, true, Color3.fromRGB(255, 225, 125))
local foodStatusLabel = makeLabel(survivalPanel, "Food Today: HUNGRY (0 missed)", UDim2.new(1, -16, 0, 18), UDim2.fromOffset(8, 96), 12, false, Color3.fromRGB(245, 210, 130))
local waterStatusLabel = makeLabel(survivalPanel, "Water Today: THIRSTY (0 missed)", UDim2.new(1, -16, 0, 18), UDim2.fromOffset(8, 114), 12, false, Color3.fromRGB(145, 205, 250))

local eatButton = makeButton(survivalPanel, "Eat Food (1)", UDim2.fromOffset(112, 28), UDim2.fromOffset(8, 138), Color3.fromRGB(168, 92, 58))
local drinkButton = makeButton(survivalPanel, "Drink Water (1)", UDim2.fromOffset(112, 28), UDim2.fromOffset(130, 138), Color3.fromRGB(58, 122, 178))
local toggleStorageBtn = makeButton(survivalPanel, "Inventory & Storage [I]", UDim2.fromOffset(234, 26), UDim2.fromOffset(8, 174), Color3.fromRGB(64, 92, 124))
local toggleShelterBtn = makeButton(survivalPanel, "Shelter & Upgrades [H]", UDim2.fromOffset(234, 26), UDim2.fromOffset(8, 206), Color3.fromRGB(78, 102, 74))
local toggleSurvivorsBtn = makeButton(survivalPanel, "Survivors & Labor [R]", UDim2.fromOffset(234, 26), UDim2.fromOffset(8, 238), Color3.fromRGB(108, 86, 62))
local toggleExpeditionBtn = makeButton(survivalPanel, "Expeditions & Barter [T]", UDim2.fromOffset(234, 26), UDim2.fromOffset(8, 270), Color3.fromRGB(84, 72, 118))

-- 3. TOP RIGHT: Backpack Summary & Derived Aggregate Shelter Stock
local inventoryPanel = makePanel("InventoryPanel", UDim2.fromOffset(276, 260), UDim2.new(1, -12, 0, 12), Vector2.new(1, 0))
local backpackHeader = makeLabel(inventoryPanel, "BACKPACK: 0 / 8 slots", UDim2.new(1, -16, 0, 22), UDim2.fromOffset(8, 6), 13, true, Color3.fromRGB(255, 220, 130))
local backpackItemsLabel = makeLabel(inventoryPanel, "(Empty — collect items [E])", UDim2.new(1, -16, 0, 74), UDim2.fromOffset(8, 28), 11, false, Color3.fromRGB(220, 222, 228))
backpackItemsLabel.TextYAlignment = Enum.TextYAlignment.Top

local divider = Instance.new("Frame")
divider.Size = UDim2.new(1, -16, 0, 1)
divider.Position = UDim2.fromOffset(8, 106)
divider.BackgroundColor3 = Color3.fromRGB(70, 76, 88)
divider.BorderSizePixel = 0
divider.Parent = inventoryPanel

makeLabel(inventoryPanel, "SHELTER STOCK (AVAIL / RES)", UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, 112), 12, true, Color3.fromRGB(145, 235, 175))
local foodWaterStockLabel = makeLabel(inventoryPanel, "Food: 0 (R:0)  |  Water: 0 (R:0)", UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, 134), 12, true, Color3.fromRGB(245, 245, 245))
local toolsWeapStockLabel = makeLabel(inventoryPanel, "Tools: 0 (R:0)  |  Weapons: 0 (R:0)", UDim2.new(1, -16, 0, 18), UDim2.fromOffset(8, 156), 11, false, Color3.fromRGB(205, 210, 220))
local luxMatStockLabel = makeLabel(inventoryPanel, "Luxury: 0 (R:0)  |  Materials: 0 (R:0)", UDim2.new(1, -16, 0, 18), UDim2.fromOffset(8, 176), 11, false, Color3.fromRGB(205, 210, 220))
local inaccessibleStockLabel = makeLabel(inventoryPanel, "Inaccessible Stock: 0", UDim2.new(1, -16, 0, 18), UDim2.fromOffset(8, 196), 11, true, Color3.fromRGB(255, 155, 125))
local windowsStatusLabel = makeLabel(inventoryPanel, "Windows: Checking...", UDim2.new(1, -16, 0, 32), UDim2.fromOffset(8, 218), 11, true, Color3.fromRGB(255, 185, 110))

-- 4. FUNCTIONAL INVENTORY & STORAGE TESTING DRAWER (Center, toggled via [I] or Container Prompt)
local storagePanel = makePanel("StorageManagementPanel", UDim2.fromOffset(720, 390), UDim2.new(0.5, 0, 0.5, 10), Vector2.new(0.5, 0.5))
storagePanel.BackgroundTransparency = 0.08
storagePanel.Visible = false

makeLabel(storagePanel, "INVENTORY, CONTAINERS & RESERVATIONS (0.2.0 TEST UI)", UDim2.new(1, -80, 0, 24), UDim2.fromOffset(10, 8), 13, true, Color3.fromRGB(255, 220, 130))
local closeStorageBtn = makeButton(storagePanel, "Close", UDim2.fromOffset(60, 24), UDim2.new(1, -70, 0, 8), Color3.fromRGB(120, 52, 52))

-- Left column: Player Backpack interactive list
local bpColHeader = makeLabel(storagePanel, "YOUR BACKPACK (0 / 8)", UDim2.fromOffset(220, 20), UDim2.fromOffset(10, 38), 12, true, Color3.fromRGB(245, 220, 145))
local bpScroll = Instance.new("ScrollingFrame")
bpScroll.Size = UDim2.fromOffset(220, 240)
bpScroll.Position = UDim2.fromOffset(10, 60)
bpScroll.BackgroundColor3 = Color3.fromRGB(24, 27, 34)
bpScroll.BorderSizePixel = 0
bpScroll.ScrollBarThickness = 6
bpScroll.CanvasSize = UDim2.fromOffset(0, 0)
bpScroll.Parent = storagePanel
addCorner(bpScroll, 6)

local bpListLayout = Instance.new("UIListLayout")
bpListLayout.Padding = UDim.new(0, 4)
bpListLayout.Parent = bpScroll

local depositAllBtn = makeButton(storagePanel, "Deposit All -> Selected Container", UDim2.fromOffset(220, 28), UDim2.fromOffset(10, 308), Color3.fromRGB(52, 118, 76))
local nearbyTransferLabel = makeLabel(storagePanel, "Nearby player: None", UDim2.fromOffset(220, 34), UDim2.fromOffset(10, 342), 11, false, Color3.fromRGB(175, 185, 200))

-- Middle column: Shelter Container selector & contents
local containerHeader = makeLabel(storagePanel, "CONTAINER: General Storage Crate", UDim2.fromOffset(265, 20), UDim2.fromOffset(240, 38), 12, true, Color3.fromRGB(150, 235, 180))

local containerTabBar = Instance.new("Frame")
containerTabBar.Size = UDim2.fromOffset(265, 52)
containerTabBar.Position = UDim2.fromOffset(240, 60)
containerTabBar.BackgroundTransparency = 1
containerTabBar.Parent = storagePanel

local tabGrid = Instance.new("UIGridLayout")
tabGrid.CellSize = UDim2.fromOffset(85, 24)
tabGrid.CellPadding = UDim2.fromOffset(4, 4)
tabGrid.Parent = containerTabBar

local containerScroll = Instance.new("ScrollingFrame")
containerScroll.Size = UDim2.fromOffset(265, 224)
containerScroll.Position = UDim2.fromOffset(240, 116)
containerScroll.BackgroundColor3 = Color3.fromRGB(24, 27, 34)
containerScroll.BorderSizePixel = 0
containerScroll.ScrollBarThickness = 6
containerScroll.CanvasSize = UDim2.fromOffset(0, 0)
containerScroll.Parent = storagePanel
addCorner(containerScroll, 6)

local containerListLayout = Instance.new("UIListLayout")
containerListLayout.Padding = UDim.new(0, 4)
containerListLayout.Parent = containerScroll

local moveTargetBtn = makeButton(storagePanel, "Move Target: General Crate", UDim2.fromOffset(265, 28), UDim2.fromOffset(240, 348), Color3.fromRGB(68, 82, 108))

-- Right column: Reservations testing
makeLabel(storagePanel, "RESERVATIONS", UDim2.fromOffset(195, 20), UDim2.fromOffset(515, 38), 12, true, Color3.fromRGB(255, 190, 120))
local resMatBtn = makeButton(storagePanel, "Reserve 1 Material", UDim2.fromOffset(195, 26), UDim2.fromOffset(515, 60), Color3.fromRGB(116, 86, 48))
local resToolMatBtn = makeButton(storagePanel, "Reserve Tool + 1 Wood", UDim2.fromOffset(195, 26), UDim2.fromOffset(515, 90), Color3.fromRGB(98, 76, 118))

local resScroll = Instance.new("ScrollingFrame")
resScroll.Size = UDim2.fromOffset(195, 254)
resScroll.Position = UDim2.fromOffset(515, 122)
resScroll.BackgroundColor3 = Color3.fromRGB(24, 27, 34)
resScroll.BorderSizePixel = 0
resScroll.ScrollBarThickness = 6
resScroll.CanvasSize = UDim2.fromOffset(0, 0)
resScroll.Parent = storagePanel
addCorner(resScroll, 6)

local resListLayout = Instance.new("UIListLayout")
resListLayout.Padding = UDim.new(0, 4)
resListLayout.Parent = resScroll

-- 4B. FUNCTIONAL SHELTER MANAGEMENT & UPGRADES DRAWER (Version 0.3.0 — toggled via [H])
local shelterPanel = makePanel("ShelterManagementPanel", UDim2.fromOffset(720, 390), UDim2.new(0.5, 0, 0.5, 10), Vector2.new(0.5, 0.5))
shelterPanel.BackgroundTransparency = 0.08
shelterPanel.Visible = false

makeLabel(shelterPanel, "SHELTER MANAGEMENT, OCCUPANCY & UPGRADES (0.3.0 TEST UI)", UDim2.new(1, -80, 0, 24), UDim2.fromOffset(10, 8), 13, true, Color3.fromRGB(165, 235, 180))
local closeShelterBtn = makeButton(shelterPanel, "Close", UDim2.fromOffset(60, 24), UDim2.new(1, -70, 0, 8), Color3.fromRGB(120, 52, 52))

local shelterMetaLabel = makeLabel(shelterPanel, "Host: - | Occupancy: -", UDim2.new(1, -20, 0, 30), UDim2.fromOffset(10, 34), 11, true, Color3.fromRGB(220, 232, 245))

makeLabel(shelterPanel, "ROOMS BY FLOOR (Lv 0-3)", UDim2.fromOffset(370, 18), UDim2.fromOffset(10, 66), 11, true, Color3.fromRGB(255, 220, 135))
local floorTabBar = Instance.new("Frame")
floorTabBar.Size = UDim2.fromOffset(370, 24)
floorTabBar.Position = UDim2.fromOffset(10, 86)
floorTabBar.BackgroundTransparency = 1
floorTabBar.Parent = shelterPanel
local floorGrid = Instance.new("UIGridLayout")
floorGrid.CellSize = UDim2.fromOffset(89, 22)
floorGrid.CellPadding = UDim2.fromOffset(4, 2)
floorGrid.Parent = floorTabBar

local roomsScroll = Instance.new("ScrollingFrame")
roomsScroll.Size = UDim2.fromOffset(370, 268)
roomsScroll.Position = UDim2.fromOffset(10, 112)
roomsScroll.BackgroundColor3 = Color3.fromRGB(24, 27, 34)
roomsScroll.BorderSizePixel = 0
roomsScroll.ScrollBarThickness = 6
roomsScroll.CanvasSize = UDim2.fromOffset(0, 0)
roomsScroll.Parent = shelterPanel
addCorner(roomsScroll, 6)
local roomsListLayout = Instance.new("UIListLayout")
roomsListLayout.Padding = UDim.new(0, 6)
roomsListLayout.Parent = roomsScroll

makeLabel(shelterPanel, "PROJECTS, UPGRADES & PRODUCTION", UDim2.fromOffset(320, 20), UDim2.fromOffset(390, 66), 11, true, Color3.fromRGB(150, 235, 185))
local upgradesScroll = Instance.new("ScrollingFrame")
upgradesScroll.Size = UDim2.fromOffset(320, 294)
upgradesScroll.Position = UDim2.fromOffset(390, 86)
upgradesScroll.BackgroundColor3 = Color3.fromRGB(24, 27, 34)
upgradesScroll.BorderSizePixel = 0
upgradesScroll.ScrollBarThickness = 6
upgradesScroll.CanvasSize = UDim2.fromOffset(0, 0)
upgradesScroll.Parent = shelterPanel
addCorner(upgradesScroll, 6)
local upgradesListLayout = Instance.new("UIListLayout")
upgradesListLayout.Padding = UDim.new(0, 6)
upgradesListLayout.Parent = upgradesScroll

-- 4C. FUNCTIONAL SURVIVORS, LABOR & RECRUITMENT DRAWER (Version 0.4.0 — toggled via [R])
local survivorsPanel = makePanel("SurvivorsManagementPanel", UDim2.fromOffset(720, 390), UDim2.new(0.5, 0, 0.5, 10), Vector2.new(0.5, 0.5))
survivorsPanel.BackgroundTransparency = 0.08
survivorsPanel.Visible = false

makeLabel(survivorsPanel, "SURVIVORS, RATIONS, LABOR & RECRUITMENT (0.4.0 TEST UI)", UDim2.new(1, -80, 0, 24), UDim2.fromOffset(10, 8), 13, true, Color3.fromRGB(255, 215, 145))
local closeSurvivorsBtn = makeButton(survivorsPanel, "Close", UDim2.fromOffset(60, 24), UDim2.new(1, -70, 0, 8), Color3.fromRGB(120, 52, 52))
local survivorsMetaLabel = makeLabel(survivorsPanel, "Mode: - | Home Energy: - | Selected Labor: -", UDim2.new(1, -20, 0, 28), UDim2.fromOffset(10, 34), 11, true, Color3.fromRGB(220, 232, 245))

makeLabel(survivorsPanel, "SURVIVOR ROSTER (Select contributors for Shelter Upgrades/Repairs)", UDim2.fromOffset(470, 20), UDim2.fromOffset(10, 66), 11, true, Color3.fromRGB(255, 225, 140))
local rosterScroll = Instance.new("ScrollingFrame")
rosterScroll.Size = UDim2.fromOffset(470, 294)
rosterScroll.Position = UDim2.fromOffset(10, 88)
rosterScroll.BackgroundColor3 = Color3.fromRGB(24, 27, 34)
rosterScroll.BorderSizePixel = 0
rosterScroll.ScrollBarThickness = 6
rosterScroll.CanvasSize = UDim2.fromOffset(0, 0)
rosterScroll.Parent = survivorsPanel
addCorner(rosterScroll, 6)
local rosterListLayout = Instance.new("UIListLayout")
rosterListLayout.Padding = UDim.new(0, 6)
rosterListLayout.Parent = rosterScroll

makeLabel(survivorsPanel, "DAYTIME RECRUITMENT (HOST)", UDim2.fromOffset(220, 20), UDim2.fromOffset(490, 66), 11, true, Color3.fromRGB(150, 235, 185))
local recruitBox = Instance.new("Frame")
recruitBox.Size = UDim2.fromOffset(220, 294)
recruitBox.Position = UDim2.fromOffset(490, 88)
recruitBox.BackgroundColor3 = Color3.fromRGB(24, 27, 34)
recruitBox.BorderSizePixel = 0
recruitBox.Parent = survivorsPanel
addCorner(recruitBox, 6)

local recruitOccLabel = makeLabel(recruitBox, "NPC Cap: 0 / 0", UDim2.new(1, -12, 0, 40), UDim2.fromOffset(6, 6), 11, true, Color3.fromRGB(220, 235, 245))
local candidateLabel = makeLabel(recruitBox, "No candidate waiting.", UDim2.new(1, -12, 0, 60), UDim2.fromOffset(6, 52), 11, false, Color3.fromRGB(245, 225, 165))
local acceptCandBtn = makeButton(recruitBox, "Accept Survivor", UDim2.fromOffset(204, 28), UDim2.fromOffset(8, 122), Color3.fromRGB(52, 128, 82))
local refuseCandBtn = makeButton(recruitBox, "Refuse Survivor", UDim2.fromOffset(204, 28), UDim2.fromOffset(8, 156), Color3.fromRGB(132, 62, 58))
local devSpawnCandBtn = makeButton(recruitBox, "Dev: Spawn Candidate", UDim2.fromOffset(204, 26), UDim2.fromOffset(8, 256), Color3.fromRGB(72, 86, 118))

-- 5. NIGHTTIME THREAT WARNING BANNER
local threatBanner = makePanel("ThreatBanner", UDim2.fromOffset(520, 56), UDim2.new(0.5, 0, 0, 82), Vector2.new(0.5, 0))
threatBanner.BackgroundColor3 = Color3.fromRGB(145, 24, 24)
threatBanner.BackgroundTransparency = 0.08
threatBanner.Visible = false
local threatTextLabel = makeLabel(threatBanner, "", UDim2.new(1, -16, 1, -8), UDim2.fromOffset(8, 4), 16, true, Color3.fromRGB(255, 240, 240), Enum.TextXAlignment.Center)

-- 6. BOTTOM CENTER: Objective Bar + Toast
local objectivePanel = makePanel("ObjectivePanel", UDim2.fromOffset(520, 44), UDim2.new(0.5, 0, 1, -14), Vector2.new(0.5, 1))
local objectiveLabel = makeLabel(objectivePanel, "Collect supplies in the supermarket before time runs out!", UDim2.new(1, -16, 1, -8), UDim2.fromOffset(8, 4), 14, true, Color3.fromRGB(235, 240, 245), Enum.TextXAlignment.Center)

local toastPanel = makePanel("ToastPanel", UDim2.fromOffset(480, 34), UDim2.new(0.5, 0, 1, -66), Vector2.new(0.5, 1))
toastPanel.Visible = false
local toastLabel = makeLabel(toastPanel, "", UDim2.new(1, -16, 1, -4), UDim2.fromOffset(8, 2), 13, true, Color3.fromRGB(255, 255, 255), Enum.TextXAlignment.Center)

-- 7. BOTTOM RIGHT: Dev Testing Strip (hidden if not server-authorized)
local devPanel = makePanel("DevTestPanel", UDim2.fromOffset(220, 144), UDim2.new(1, -12, 1, -14), Vector2.new(1, 1))
makeLabel(devPanel, "DEV TEST CONTROLS (0.5.0)", UDim2.new(1, -12, 0, 18), UDim2.fromOffset(6, 4), 11, true, Color3.fromRGB(165, 175, 190))
local fastModeBtn = makeButton(devPanel, "Fast Timers: OFF", UDim2.fromOffset(100, 26), UDim2.fromOffset(6, 24), Color3.fromRGB(68, 76, 94))
local skipPhaseBtn = makeButton(devPanel, "Skip Phase", UDim2.fromOffset(100, 26), UDim2.fromOffset(112, 24), Color3.fromRGB(82, 86, 108))
local simDayBtn = makeButton(devPanel, "Sim Dusk", UDim2.fromOffset(100, 26), UDim2.fromOffset(6, 54), Color3.fromRGB(122, 82, 58))
local advDayBtn = makeButton(devPanel, "Next Day (Dawn)", UDim2.fromOffset(100, 26), UDim2.fromOffset(112, 54), Color3.fromRGB(58, 108, 86))
local devRestartBtn = makeButton(devPanel, "Restart Match", UDim2.fromOffset(206, 26), UDim2.fromOffset(6, 84), Color3.fromRGB(130, 56, 56))
makeLabel(devPanel, "[I] Storage | [H] Shelter | [R] Labor", UDim2.new(1, -12, 0, 18), UDim2.fromOffset(6, 118), 10, false, Color3.fromRGB(155, 165, 178))

-- 8. CENTER MODAL: Match End
local endModal = makePanel("MatchEndModal", UDim2.fromOffset(440, 220), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
endModal.BackgroundColor3 = Color3.fromRGB(16, 18, 24)
endModal.BackgroundTransparency = 0.05
endModal.Visible = false
local endTitleLabel = makeLabel(endModal, "VICTORY", UDim2.new(1, -24, 0, 44), UDim2.fromOffset(12, 16), 30, true, Color3.fromRGB(120, 240, 150), Enum.TextXAlignment.Center)
local endReasonLabel = makeLabel(endModal, "", UDim2.new(1, -32, 0, 74), UDim2.fromOffset(16, 68), 16, false, Color3.fromRGB(230, 234, 240), Enum.TextXAlignment.Center)
local restartMatchBtn = makeButton(endModal, "Restart Match (Day 0)", UDim2.fromOffset(220, 44), UDim2.new(0.5, -110, 1, -60), Color3.fromRGB(66, 138, 92))
restartMatchBtn.TextSize = 16

-- Client UI State
local latestState: any = nil
local selectedContainerId = "general_crate"
local moveTargetContainerId = "food_cabinet"
local selectedFloorId = "ground"
local selectedContributors: { [string]: boolean } = {}

local function getSelectedContributorList(): { string }
	local out = {}
	if latestState and latestState.Survivors then
		for _, s in ipairs(latestState.Survivors) do
			if selectedContributors[s.SurvivorId] and s.Survival and s.Survival.IsAlive then
				table.insert(out, s.SurvivorId)
			end
		end
	end
	if #out == 0 and latestState and latestState.LocalSurvivorId then
		table.insert(out, latestState.LocalSurvivorId)
	end
	return out
end

local SHORT_CONTAINER_NAMES = {
	general_crate = "General",
	food_cabinet = "Food",
	water_container = "Water",
	refrigerator = "Fridge",
	tool_storage = "Tools",
	weapon_storage = "Weapons",
}

local function clearListChildren(parent: Instance)
	for _, child in ipairs(parent:GetChildren()) do
		if not child:IsA("UIListLayout") and not child:IsA("UIGridLayout") then
			child:Destroy()
		end
	end
end

local function formatEntryTitle(entry: any): string
	local portionSuffix = if entry.TopPortions ~= nil
		then string.format(" (%d/%d left)", entry.TopPortions, entry.UnitsPerItem or 1)
		else ""
	local resSuffix = if (entry.ReservedQty or 0) > 0
		then string.format(" [R:%d]", entry.ReservedQty)
		else ""
	return string.format("%s x%d%s%s", tostring(entry.DisplayName), entry.Quantity or 1, portionSuffix, resSuffix)
end

local function renderStorageDrawer()
	if not latestState or not storagePanel.Visible then
		return
	end

	local bp = latestState.Backpack or { Capacity = 8, UsedSlots = 0, Entries = {} }
	local containers = latestState.Containers or {}
	local nearby = latestState.NearbyPlayers or {}
	local inShelter = (latestState.Phase == "Day" or latestState.Phase == "Sunset" or latestState.Phase == "Night")

	bpColHeader.Text = string.format("YOUR BACKPACK (%d / %d slots)", bp.UsedSlots or 0, bp.Capacity or 8)
	if #nearby > 0 then
		nearbyTransferLabel.Text = "Nearby player for Give: " .. tostring(nearby[1].Name)
	else
		nearbyTransferLabel.Text = "Nearby player: None (move close to Give)"
	end

	-- 1. Render Backpack entries
	clearListChildren(bpScroll)
	local bpEntries = bp.Entries or {}
	for _, entry in ipairs(bpEntries) do
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -8, 0, 52)
		row.BackgroundColor3 = Color3.fromRGB(32, 36, 46)
		row.BorderSizePixel = 0
		row.Parent = bpScroll
		addCorner(row, 4)

		makeLabel(row, formatEntryTitle(entry), UDim2.new(1, -8, 0, 20), UDim2.fromOffset(4, 2), 11, true, Color3.fromRGB(240, 240, 245))

		local btnX = 4
		local dropBtn = makeButton(row, "Drop 1", UDim2.fromOffset(48, 22), UDim2.fromOffset(btnX, 25), Color3.fromRGB(132, 74, 54))
		dropBtn.TextSize = 10
		dropBtn.MouseButton1Click:Connect(function()
			RequestInventoryActionRemote:FireServer({
				Action = "Drop",
				EntryId = entry.EntryId,
				Quantity = 1,
			})
		end)
		btnX += 52

		if inShelter then
			local depBtn = makeButton(row, "Dep 1", UDim2.fromOffset(44, 22), UDim2.fromOffset(btnX, 25), Color3.fromRGB(54, 118, 76))
			depBtn.TextSize = 10
			depBtn.MouseButton1Click:Connect(function()
				RequestInventoryActionRemote:FireServer({
					Action = "Deposit",
					ContainerId = selectedContainerId,
					EntryId = entry.EntryId,
					Quantity = 1,
				})
			end)
			btnX += 48
		end

		if inShelter and entry.ConsumableKind then
			local useBtn = makeButton(row, "Use", UDim2.fromOffset(38, 22), UDim2.fromOffset(btnX, 25), Color3.fromRGB(148, 92, 52))
			useBtn.TextSize = 10
			useBtn.MouseButton1Click:Connect(function()
				RequestInventoryActionRemote:FireServer({
					Action = "ConsumeEntry",
					SourceKind = "Backpack",
					SourceId = tostring(localPlayer.UserId),
					EntryId = entry.EntryId,
					ExpectedKind = entry.ConsumableKind,
				})
			end)
			btnX += 42
		end

		if #nearby > 0 then
			local targetId = nearby[1].UserId
			local giveBtn = makeButton(row, "Give 1", UDim2.fromOffset(46, 22), UDim2.fromOffset(btnX, 25), Color3.fromRGB(64, 98, 146))
			giveBtn.TextSize = 10
			giveBtn.MouseButton1Click:Connect(function()
				RequestInventoryActionRemote:FireServer({
					Action = "TransferPlayer",
					TargetUserId = targetId,
					EntryId = entry.EntryId,
					Quantity = 1,
				})
			end)
		end
	end
	bpScroll.CanvasSize = UDim2.fromOffset(0, #bpEntries * 56)

	-- 2. Render Container selector tabs
	clearListChildren(containerTabBar)
	local selectedContainer: any = nil
	local targetContainerName = moveTargetContainerId
	for _, c in ipairs(containers) do
		if c.Id == selectedContainerId then
			selectedContainer = c
		end
		if c.Id == moveTargetContainerId then
			targetContainerName = SHORT_CONTAINER_NAMES[c.Id] or c.DisplayName
		end
		local shortName = SHORT_CONTAINER_NAMES[c.Id] or c.DisplayName
		local tabLabel = if c.IsAccessible == false
			then (shortName .. " [LOCK]")
			else string.format("%s (%d/%d)", shortName, c.UsedSlots or 0, c.Capacity or 0)
		local tabColor = if c.IsAccessible == false
			then Color3.fromRGB(110, 48, 48)
			elseif c.Id == selectedContainerId then Color3.fromRGB(58, 122, 88)
			else Color3.fromRGB(48, 54, 68)
		local tabBtn = makeButton(
			containerTabBar,
			tabLabel,
			UDim2.fromOffset(85, 24),
			UDim2.new(),
			tabColor
		)
		tabBtn.TextSize = 10
		tabBtn.MouseButton1Click:Connect(function()
			selectedContainerId = c.Id
			renderStorageDrawer()
		end)
	end

	moveTargetBtn.Text = "Move Target: " .. tostring(targetContainerName) .. " (Click to cycle)"

	-- 3. Render Selected Container contents
	clearListChildren(containerScroll)
	if selectedContainer then
		local restrictStr = if selectedContainer.AllowedCategories
			then table.concat(selectedContainer.AllowedCategories, "/")
			else "All"
		containerHeader.Text = string.format(
			"%s [%s | %d/%d]",
			tostring(selectedContainer.DisplayName),
			restrictStr,
			selectedContainer.UsedSlots or 0,
			selectedContainer.Capacity or 0
		)
		local cEntries = selectedContainer.Entries or {}
		for _, entry in ipairs(cEntries) do
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -8, 0, 52)
			row.BackgroundColor3 = Color3.fromRGB(32, 36, 46)
			row.BorderSizePixel = 0
			row.Parent = containerScroll
			addCorner(row, 4)

			makeLabel(row, formatEntryTitle(entry), UDim2.new(1, -8, 0, 20), UDim2.fromOffset(4, 2), 11, true, Color3.fromRGB(235, 245, 235))

			local takeBtn = makeButton(row, "Take 1", UDim2.fromOffset(54, 22), UDim2.fromOffset(4, 25), Color3.fromRGB(64, 108, 152))
			takeBtn.TextSize = 10
			takeBtn.MouseButton1Click:Connect(function()
				RequestInventoryActionRemote:FireServer({
					Action = "Withdraw",
					ContainerId = selectedContainer.Id,
					EntryId = entry.EntryId,
					Quantity = 1,
				})
			end)

			local moveBtn = makeButton(row, "Move 1", UDim2.fromOffset(54, 22), UDim2.fromOffset(62, 25), Color3.fromRGB(84, 86, 128))
			moveBtn.TextSize = 10
			moveBtn.MouseButton1Click:Connect(function()
				RequestInventoryActionRemote:FireServer({
					Action = "TransferContainer",
					FromContainerId = selectedContainer.Id,
					ToContainerId = moveTargetContainerId,
					EntryId = entry.EntryId,
					Quantity = 1,
				})
			end)

			if entry.ConsumableKind then
				local useBtn = makeButton(row, "Consume 1", UDim2.fromOffset(74, 22), UDim2.fromOffset(120, 25), Color3.fromRGB(156, 92, 54))
				useBtn.TextSize = 10
				useBtn.MouseButton1Click:Connect(function()
					RequestInventoryActionRemote:FireServer({
						Action = "ConsumeEntry",
						SourceKind = "Container",
						SourceId = selectedContainer.Id,
						EntryId = entry.EntryId,
						ExpectedKind = entry.ConsumableKind,
					})
				end)
			end
		end
		containerScroll.CanvasSize = UDim2.fromOffset(0, #cEntries * 56)
	end

	-- 4. Render Active Reservations (dev test controls hidden for non-devs)
	local isDev = latestState.IsDevAuthorized == true
	resMatBtn.Visible = isDev
	resToolMatBtn.Visible = isDev
	clearListChildren(resScroll)
	local reservations = latestState.Reservations or {}
	for _, res in ipairs(reservations) do
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -8, 0, 52)
		row.BackgroundColor3 = Color3.fromRGB(44, 38, 32)
		row.BorderSizePixel = 0
		row.Parent = resScroll
		addCorner(row, 4)

		makeLabel(row, string.format("%s (%s)", tostring(res.Label), tostring(res.ReservationId)), UDim2.new(1, -8, 0, 20), UDim2.fromOffset(4, 2), 10, true, Color3.fromRGB(255, 215, 145))

		if isDev then
			local relBtn = makeButton(row, "Release", UDim2.fromOffset(82, 22), UDim2.fromOffset(4, 25), Color3.fromRGB(88, 96, 114))
			relBtn.TextSize = 10
			relBtn.MouseButton1Click:Connect(function()
				RequestInventoryActionRemote:FireServer({
					Action = "ReleaseReservation",
					ReservationId = res.ReservationId,
				})
			end)

			local commitBtn = makeButton(row, "Commit", UDim2.fromOffset(82, 22), UDim2.fromOffset(92, 25), Color3.fromRGB(64, 128, 82))
			commitBtn.TextSize = 10
			commitBtn.MouseButton1Click:Connect(function()
				RequestInventoryActionRemote:FireServer({
					Action = "CommitReservation",
					ReservationId = res.ReservationId,
				})
			end)
		end
	end
	resScroll.CanvasSize = UDim2.fromOffset(0, #reservations * 56)
end

local function formatRequirementsText(reqs: any): string
	if typeof(reqs) ~= "table" or #reqs == 0 then
		return "None"
	end
	local parts = {}
	for _, r in ipairs(reqs) do
		local target = r.ItemId or (if r.Tag then ("tag:" .. tostring(r.Tag)) else tostring(r.Category or "item"))
		local suffix = if r.Reusable then " (kept)" else ""
		table.insert(parts, string.format("%dx %s%s", r.Quantity or 1, tostring(target), suffix))
	end
	return table.concat(parts, ", ")
end

local function renderShelterDrawer()
	if not latestState or not shelterPanel.Visible then
		return
	end
	local sh = latestState.Shelter
	if not sh then
		return
	end
	local occ = sh.Occupancy or {}
	local hostTag = if sh.IsHost then (tostring(sh.HostName) .. " (YOU)") else tostring(sh.HostName)
	shelterMetaLabel.Text = string.format(
		"Host: %s  |  Humans: %d  |  NPCs: %d / %d (Solo:%d + Exp:%d from %d rooms)",
		hostTag,
		occ.HumanPlayers or 0,
		occ.CurrentNpcs or 0,
		occ.TotalNpcCapacity or 0,
		occ.SoloCompanionAllowance or 0,
		occ.AdditionalNpcCapacity or 0,
		occ.QualifyingUnlockedRooms or 0
	)

	local isDev = latestState.IsDevAuthorized == true
	-- Render Floor Selector Tabs
	clearListChildren(floorTabBar)
	for _, fl in ipairs(sh.Floors or { { Id = "ground", DisplayName = "Ground" }, { Id = "upper", DisplayName = "Upper" }, { Id = "basement", DisplayName = "Basement" }, { Id = "exterior", DisplayName = "Exterior" } }) do
		local shortFl = string.gsub(tostring(fl.DisplayName), " Floor", "")
		shortFl = string.gsub(shortFl, " Yard", "")
		local fBtn = makeButton(
			floorTabBar,
			shortFl,
			UDim2.fromOffset(89, 22),
			UDim2.new(),
			if fl.Id == selectedFloorId then Color3.fromRGB(58, 122, 88) else Color3.fromRGB(48, 54, 68)
		)
		fBtn.TextSize = 10
		fBtn.MouseButton1Click:Connect(function()
			selectedFloorId = fl.Id
			renderShelterDrawer()
		end)
	end

	clearListChildren(roomsScroll)
	local rooms = sh.Rooms or {}
	local visibleRoomCount = 0
	for _, r in ipairs(rooms) do
		if (r.FloorId or "ground") ~= selectedFloorId then
			continue
		end
		visibleRoomCount += 1
		local rowH = if isDev then 104 else 78
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -8, 0, rowH)
		row.BackgroundColor3 = if r.IsAvailable then Color3.fromRGB(30, 36, 44) else Color3.fromRGB(52, 30, 32)
		row.BorderSizePixel = 0
		row.Parent = roomsScroll
		addCorner(row, 4)

		makeLabel(
			row,
			string.format("%s [Lv%d/3 | %s | %s]", tostring(r.DisplayName), r.Level or 0, tostring(r.Condition), if r.IsExposed then "EXPOSED" else "Safe"),
			UDim2.new(1, -8, 0, 18),
			UDim2.fromOffset(6, 3),
			11,
			true,
			if r.IsAvailable then Color3.fromRGB(230, 245, 235) else Color3.fromRGB(255, 165, 165)
		)

		local nextSpec = r.NextLevelSpec
		local subText = if nextSpec
			then string.format("Next Lv%d (%dE): %s%s", nextSpec.TargetLevel, nextSpec.LaborCost or 0, tostring(nextSpec.Benefit or ""), if nextSpec.FutureOnly then " [FUTURE]" else "")
			else "Max Level 3 reached"
		makeLabel(row, subText, UDim2.new(1, -8, 0, 26), UDim2.fromOffset(6, 20), 10, false, Color3.fromRGB(205, 212, 224))

		local ax = 6
		if nextSpec and not nextSpec.FutureOnly then
			local projBtn = makeButton(
				row,
				if (r.Level or 0) == 0 then "Start Unlock" else ("Start Lv" .. tostring(nextSpec.TargetLevel)),
				UDim2.fromOffset(92, 22),
				UDim2.fromOffset(ax, 50),
				Color3.fromRGB(52, 118, 82)
			)
			projBtn.TextSize = 10
			projBtn.MouseButton1Click:Connect(function()
				RequestShelterActionRemote:FireServer({ Action = "StartProject", ProjectKind = "RoomUpgrade", TargetId = r.Id })
			end)
			ax += 96
		end

		if r.Condition ~= "Intact" and r.IsUnlocked then
			local repBtn = makeButton(row, "Repair (1E)", UDim2.fromOffset(78, 22), UDim2.fromOffset(ax, 50), Color3.fromRGB(132, 92, 46))
			repBtn.TextSize = 10
			repBtn.MouseButton1Click:Connect(function()
				RequestShelterActionRemote:FireServer({ Action = "ApplyMaintenance", RoomId = r.Id, ContributorIds = getSelectedContributorList() })
			end)
		end

		if isDev then
			local bx = 6
			local dmgBtn = makeButton(row, "Damaged", UDim2.fromOffset(68, 22), UDim2.fromOffset(bx, 76), Color3.fromRGB(132, 92, 46))
			dmgBtn.TextSize = 10
			dmgBtn.MouseButton1Click:Connect(function()
				RequestShelterActionRemote:FireServer({ Action = "DevSetRoomCondition", RoomId = r.Id, Condition = "Damaged" })
			end)
			bx += 72

			local unBtn = makeButton(row, "Unusable", UDim2.fromOffset(68, 22), UDim2.fromOffset(bx, 76), Color3.fromRGB(142, 48, 48))
			unBtn.TextSize = 10
			unBtn.MouseButton1Click:Connect(function()
				RequestShelterActionRemote:FireServer({ Action = "DevSetRoomCondition", RoomId = r.Id, Condition = "Unusable" })
			end)
			bx += 72

			local okBtn = makeButton(row, "Restore", UDim2.fromOffset(64, 22), UDim2.fromOffset(bx, 76), Color3.fromRGB(52, 118, 76))
			okBtn.TextSize = 10
			okBtn.MouseButton1Click:Connect(function()
				RequestShelterActionRemote:FireServer({ Action = "DevSetRoomCondition", RoomId = r.Id, Condition = "Intact" })
			end)
			bx += 68

			if not r.IsUnlocked then
				local unlBtn = makeButton(row, "Dev Unlock", UDim2.fromOffset(74, 22), UDim2.fromOffset(bx, 76), Color3.fromRGB(72, 96, 148))
				unlBtn.TextSize = 10
				unlBtn.MouseButton1Click:Connect(function()
					RequestShelterActionRemote:FireServer({ Action = "DevUnlockRoom", RoomId = r.Id })
				end)
			end
		end
	end
	roomsScroll.CanvasSize = UDim2.fromOffset(0, visibleRoomCount * (if isDev then 110 else 84))

	clearListChildren(upgradesScroll)
	local totalRightHeight = 0

	-- A. Active Construction Projects
	for _, p in ipairs(sh.Projects or {}) do
		if p.Status == "Planned" or p.Status == "InProgress" or p.Status == "Paused" then
			local prow = Instance.new("Frame")
			prow.Size = UDim2.new(1, -8, 0, 74)
			prow.BackgroundColor3 = Color3.fromRGB(36, 44, 54)
			prow.BorderSizePixel = 0
			prow.Parent = upgradesScroll
			addCorner(prow, 4)

			makeLabel(prow, string.format("[PROJECT] %s (%s)", tostring(p.DisplayName), tostring(p.Status)), UDim2.new(1, -10, 0, 18), UDim2.fromOffset(6, 4), 11, true, Color3.fromRGB(255, 225, 135))
			makeLabel(prow, string.format("Labor: %d / %d E", p.CompletedLabor or 0, p.TotalLabor or 1), UDim2.new(1, -10, 0, 18), UDim2.fromOffset(6, 22), 10, false, Color3.fromRGB(210, 225, 240))

			local workBtn = makeButton(prow, "Contribute Labor", UDim2.fromOffset(130, 24), UDim2.fromOffset(6, 44), Color3.fromRGB(52, 128, 82))
			workBtn.TextSize = 10
			workBtn.MouseButton1Click:Connect(function()
				RequestShelterActionRemote:FireServer({ Action = "ContributeProject", ProjectId = p.ProjectId, ContributorIds = getSelectedContributorList() })
			end)

			local canBtn = makeButton(prow, "Cancel", UDim2.fromOffset(74, 24), UDim2.fromOffset(142, 44), Color3.fromRGB(132, 58, 54))
			canBtn.TextSize = 10
			canBtn.MouseButton1Click:Connect(function()
				RequestShelterActionRemote:FireServer({ Action = "CancelProject", ProjectId = p.ProjectId })
			end)
			totalRightHeight += 80
		end
	end

	-- B. Renewable Production Panel (Garden & Water Collector)
	local prod = latestState.Production or {}
	local prodCard = Instance.new("Frame")
	prodCard.Size = UDim2.new(1, -8, 0, 118)
	prodCard.BackgroundColor3 = Color3.fromRGB(28, 40, 36)
	prodCard.BorderSizePixel = 0
	prodCard.Parent = upgradesScroll
	addCorner(prodCard, 4)

	local plots = prod.GardenPlots or {}
	local readyPlotId: string? = nil
	for _, pl in ipairs(plots) do
		if pl.Status == "Ready" then readyPlotId = pl.PlotId; break end
	end
	makeLabel(
		prodCard,
		string.format("GARDEN (Lv%d | Plots: %d/%d) & WATER (Lv%d | %d/%dW)", prod.GardenLevel or 0, #plots, prod.GardenMaxPlots or 0, prod.WaterCollectorLevel or 0, prod.WaterStored or 0, prod.WaterCapacity or 0),
		UDim2.new(1, -10, 0, 28),
		UDim2.fromOffset(6, 4),
		10,
		true,
		Color3.fromRGB(165, 240, 180)
	)

	local plantBtn = makeButton(prodCard, "Plant Garden (1E)", UDim2.fromOffset(142, 24), UDim2.fromOffset(6, 36), Color3.fromRGB(64, 124, 72))
	plantBtn.TextSize = 10
	plantBtn.MouseButton1Click:Connect(function()
		RequestProductionActionRemote:FireServer({ Action = "PlantGarden", ContributorIds = getSelectedContributorList() })
	end)

	local harvBtn = makeButton(prodCard, if readyPlotId then "Harvest -> Food" else "No Ready Crop", UDim2.fromOffset(142, 24), UDim2.fromOffset(154, 36), if readyPlotId then Color3.fromRGB(142, 108, 48) else Color3.fromRGB(68, 72, 82))
	harvBtn.TextSize = 10
	harvBtn.MouseButton1Click:Connect(function()
		if readyPlotId then
			RequestProductionActionRemote:FireServer({ Action = "HarvestGarden", PlotId = readyPlotId, TargetContainerId = "food_cabinet" })
		end
	end)

	local colWaterBtn = makeButton(prodCard, "Collect Water -> Tank", UDim2.fromOffset(290, 24), UDim2.fromOffset(6, 66), Color3.fromRGB(54, 108, 158))
	colWaterBtn.TextSize = 10
	colWaterBtn.MouseButton1Click:Connect(function()
		local amt = math.max(1, prod.WaterStored or 1)
		RequestProductionActionRemote:FireServer({ Action = "CollectWater", TargetContainerId = "water_container", Amount = amt })
	end)

	makeLabel(prodCard, "Build Garden/Collector under Exterior tab.", UDim2.new(1, -10, 0, 18), UDim2.fromOffset(6, 94), 9, false, Color3.fromRGB(185, 210, 195))
	totalRightHeight += 124

	-- C. Named Shelter Upgrades
	local upgrades = sh.Upgrades or {}
	for _, u in ipairs(upgrades) do
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -8, 0, 108)
		row.BackgroundColor3 = Color3.fromRGB(30, 35, 44)
		row.BorderSizePixel = 0
		row.Parent = upgradesScroll
		addCorner(row, 4)

		makeLabel(
			row,
			string.format("%s (Lv %d / %d | %dE Labor)", tostring(u.DisplayName), u.CurrentLevel or 0, u.MaxLevel or 1, u.LaborCost or 0),
			UDim2.new(1, -10, 0, 18),
			UDim2.fromOffset(6, 4),
			11,
			true,
			Color3.fromRGB(165, 235, 185)
		)
		makeLabel(row, "Cost: " .. formatRequirementsText(u.NextRequirements), UDim2.new(1, -10, 0, 26), UDim2.fromOffset(6, 24), 10, false, Color3.fromRGB(230, 220, 175))
		makeLabel(row, "Status: " .. tostring(u.StatusReason or ""), UDim2.new(1, -10, 0, 22), UDim2.fromOffset(6, 50), 10, false, if u.CanApply then Color3.fromRGB(130, 235, 150) else Color3.fromRGB(220, 165, 130))

		local applyBtn = makeButton(
			row,
			if (u.CurrentLevel or 0) >= (u.MaxLevel or 1) then "MAX LEVEL" else "Apply Upgrade",
			UDim2.fromOffset(130, 24),
			UDim2.fromOffset(6, 76),
			if u.CanApply then Color3.fromRGB(52, 128, 82) else Color3.fromRGB(72, 76, 86)
		)
		applyBtn.TextSize = 11
		applyBtn.MouseButton1Click:Connect(function()
			RequestShelterActionRemote:FireServer({ Action = "ApplyUpgrade", UpgradeId = u.Id, ContributorIds = getSelectedContributorList() })
		end)
		totalRightHeight += 114
	end
	upgradesScroll.CanvasSize = UDim2.fromOffset(0, totalRightHeight)
end

local function renderSurvivorsDrawer()
	if not latestState or not survivorsPanel.Visible then
		return
	end
	local sh = latestState.Shelter or {}
	local rec = sh.Recruitment or {}
	local occ = rec.Occupancy or sh.Occupancy or {}
	local homeE = (latestState.TeamEnergy and latestState.TeamEnergy.Home) or { TotalRemainingEnergy = 0, TotalMaxEnergy = 0 }
	local selList = getSelectedContributorList()

	survivorsMetaLabel.Text = string.format(
		"Mode: %s  |  Home Energy: %d / %d E  |  Selected Labor Contributors: %d",
		tostring(rec.MatchMode or "Undecided"),
		homeE.TotalRemainingEnergy or 0,
		homeE.TotalMaxEnergy or 0,
		#selList
	)

	-- Recruitment box
	local overStr = if rec.IsOvercrowded then (" [OVERCROWDED +" .. tostring(rec.OvercrowdedBy) .. "]") else ""
	recruitOccLabel.Text = string.format(
		"NPCs: %d / %d (Rem Cap: %d)%s",
		rec.LivingNpcs or 0,
		occ.TotalNpcCapacity or 0,
		rec.RemainingNpcCapacity or 0,
		overStr
	)
	recruitOccLabel.TextColor3 = if rec.IsOvercrowded then Color3.fromRGB(255, 120, 110) else Color3.fromRGB(220, 235, 245)

	local cand = rec.PendingCandidate
	if cand then
		candidateLabel.Text = string.format("Candidate waiting:\n%s [%s]\nJoins with 2E today.", tostring(cand.DisplayName), tostring(cand.Profession))
		acceptCandBtn.Visible = true
		refuseCandBtn.Visible = true
	else
		candidateLabel.Text = "No candidate waiting."
		acceptCandBtn.Visible = false
		refuseCandBtn.Visible = false
	end
	devSpawnCandBtn.Visible = latestState.IsDevAuthorized == true

	-- Roster list
	clearListChildren(rosterScroll)
	local roster = latestState.Survivors or {}
	for _, s in ipairs(roster) do
		local surv = s.Survival or {}
		local alive = surv.IsAlive == true
		local isSel = selectedContributors[s.SurvivorId] == true

		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -8, 0, 74)
		row.BackgroundColor3 = if not alive
			then Color3.fromRGB(50, 28, 30)
			elseif isSel then Color3.fromRGB(34, 52, 46)
			else Color3.fromRGB(30, 35, 44)
		row.BorderSizePixel = 0
		row.Parent = rosterScroll
		addCorner(row, 4)

		local title = string.format(
			"%s [%s | %s]  |  Energy: %d/%dE",
			tostring(s.DisplayName),
			tostring(s.SurvivorType),
			tostring(s.Profession),
			s.RemainingEnergy or 0,
			s.MaxEnergy or 0
		)
		makeLabel(row, title, UDim2.new(1, -10, 0, 18), UDim2.fromOffset(6, 3), 11, true, if alive then Color3.fromRGB(240, 245, 240) else Color3.fromRGB(255, 125, 125))

		local ate = (surv.FoodConsumedToday or 0) >= 1
		local drank = (surv.WaterConsumedToday or 0) >= 1
		local info = string.format(
			"HP: %d/%d | Food: %s | Water: %s | %s (%s)",
			math.floor(surv.Health or 0),
			math.floor(surv.MaxHealth or 100),
			if ate then "FED" else "HUNGRY",
			if drank then "HYDR" else "THIRST",
			tostring(s.Assignment or "Idle"),
			tostring(s.BehaviorState or "Idle")
		)
		makeLabel(row, info, UDim2.new(1, -10, 0, 18), UDim2.fromOffset(6, 22), 10, false, Color3.fromRGB(195, 208, 220))

		if alive then
			local feedBtn = makeButton(row, "Feed", UDim2.fromOffset(58, 24), UDim2.fromOffset(6, 44), Color3.fromRGB(156, 88, 54))
			feedBtn.TextSize = 10
			feedBtn.MouseButton1Click:Connect(function()
				RequestSurvivorActionRemote:FireServer({ Action = "RationSurvivor", TargetSurvivorId = s.SurvivorId, Category = "Food" })
			end)

			local waterBtn = makeButton(row, "Water", UDim2.fromOffset(58, 24), UDim2.fromOffset(68, 44), Color3.fromRGB(54, 114, 168))
			waterBtn.TextSize = 10
			waterBtn.MouseButton1Click:Connect(function()
				RequestSurvivorActionRemote:FireServer({ Action = "RationSurvivor", TargetSurvivorId = s.SurvivorId, Category = "Water" })
			end)

			local selBtn = makeButton(
				row,
				if isSel then "Selected" else "Select Labor",
				UDim2.fromOffset(92, 24),
				UDim2.fromOffset(130, 44),
				if isSel then Color3.fromRGB(54, 132, 86) else Color3.fromRGB(68, 78, 98)
			)
			selBtn.TextSize = 10
			selBtn.MouseButton1Click:Connect(function()
				selectedContributors[s.SurvivorId] = not (selectedContributors[s.SurvivorId] == true)
				renderSurvivorsDrawer()
			end)

			local idleBtn = makeButton(row, "Idle", UDim2.fromOffset(52, 24), UDim2.fromOffset(226, 44), Color3.fromRGB(74, 80, 96))
			idleBtn.TextSize = 10
			idleBtn.MouseButton1Click:Connect(function()
				RequestSurvivorActionRemote:FireServer({ Action = "SetAssignment", TargetSurvivorId = s.SurvivorId, Assignment = "Idle" })
			end)
		end
	end
	rosterScroll.CanvasSize = UDim2.fromOffset(0, #roster * 80)
end

-- Wire top-level buttons
eatButton.MouseButton1Click:Connect(function()
	RequestConsumeRemote:FireServer("Food")
end)
drinkButton.MouseButton1Click:Connect(function()
	RequestConsumeRemote:FireServer("Water")
end)
toggleStorageBtn.MouseButton1Click:Connect(function()
	shelterPanel.Visible = false
	survivorsPanel.Visible = false
	storagePanel.Visible = not storagePanel.Visible
	renderStorageDrawer()
end)
closeStorageBtn.MouseButton1Click:Connect(function()
	storagePanel.Visible = false
end)
toggleShelterBtn.MouseButton1Click:Connect(function()
	storagePanel.Visible = false
	survivorsPanel.Visible = false
	shelterPanel.Visible = not shelterPanel.Visible
	renderShelterDrawer()
end)
closeShelterBtn.MouseButton1Click:Connect(function()
	shelterPanel.Visible = false
end)
toggleSurvivorsBtn.MouseButton1Click:Connect(function()
	storagePanel.Visible = false
	shelterPanel.Visible = false
	survivorsPanel.Visible = not survivorsPanel.Visible
	renderSurvivorsDrawer()
end)
closeSurvivorsBtn.MouseButton1Click:Connect(function()
	survivorsPanel.Visible = false
end)
acceptCandBtn.MouseButton1Click:Connect(function()
	RequestSurvivorActionRemote:FireServer({ Action = "AcceptCandidate" })
end)
refuseCandBtn.MouseButton1Click:Connect(function()
	RequestSurvivorActionRemote:FireServer({ Action = "RefuseCandidate" })
end)
devSpawnCandBtn.MouseButton1Click:Connect(function()
	RequestSurvivorActionRemote:FireServer({ Action = "DevSpawnCandidate" })
end)
depositAllBtn.MouseButton1Click:Connect(function()
	RequestInventoryActionRemote:FireServer({
		Action = "DepositAll",
		ContainerId = selectedContainerId,
	})
end)
moveTargetBtn.MouseButton1Click:Connect(function()
	if not latestState or not latestState.Containers then
		return
	end
	local containers = latestState.Containers
	local currentIdx = 1
	for i, c in ipairs(containers) do
		if c.Id == moveTargetContainerId then
			currentIdx = i
			break
		end
	end
	local nextIdx = (currentIdx % #containers) + 1
	moveTargetContainerId = containers[nextIdx].Id
	renderStorageDrawer()
end)
resMatBtn.MouseButton1Click:Connect(function()
	RequestInventoryActionRemote:FireServer({
		Action = "ReserveMaterialsTest",
		Label = "Material Reserve",
		Requirements = {
			{ Category = "Materials", Quantity = 1, Reusable = false },
		},
	})
end)
resToolMatBtn.MouseButton1Click:Connect(function()
	RequestInventoryActionRemote:FireServer({
		Action = "ReserveMaterialsTest",
		Label = "Repair Task",
		Requirements = {
			{ Tag = "tool", Quantity = 1, Reusable = true },
			{ ItemId = "wood_planks", Quantity = 1, Reusable = false },
		},
	})
end)

fastModeBtn.MouseButton1Click:Connect(function()
	RequestDevActionRemote:FireServer("ToggleFastMode")
end)
skipPhaseBtn.MouseButton1Click:Connect(function()
	RequestDevActionRemote:FireServer("SkipPhase")
end)
simDayBtn.MouseButton1Click:Connect(function()
	RequestDevActionRemote:FireServer("SimulateDayBoundary")
end)
advDayBtn.MouseButton1Click:Connect(function()
	RequestDevActionRemote:FireServer("AdvanceDevDay")
end)
devRestartBtn.MouseButton1Click:Connect(function()
	RequestRestartRemote:FireServer()
end)
restartMatchBtn.MouseButton1Click:Connect(function()
	RequestRestartRemote:FireServer()
end)

-- 4D. EXPEDITIONS, AUTO-RATION & BASIC BARTER PANEL (Version 0.6.0 — toggled via [T])
local expeditionPanel = makePanel("ExpeditionTradePanel", UDim2.fromOffset(720, 390), UDim2.new(0.5, 0, 0.5, 10), Vector2.new(0.5, 0.5))
expeditionPanel.BackgroundTransparency = 0.08
expeditionPanel.Visible = false

makeLabel(expeditionPanel, "EXPEDITIONS, SANDBOX SETTINGS & BARTER (0.6.0)", UDim2.new(1, -80, 0, 24), UDim2.fromOffset(10, 8), 13, true, Color3.fromRGB(195, 180, 255))
local closeExpBtn = makeButton(expeditionPanel, "Close", UDim2.fromOffset(60, 24), UDim2.new(1, -70, 0, 8), Color3.fromRGB(120, 52, 52))
local expMetaLabel = makeLabel(expeditionPanel, "Mode: 3-Day Sandbox | Auto-Ration: OFF | Home Attendants: 0", UDim2.new(1, -20, 0, 22), UDim2.fromOffset(10, 34), 11, true, Color3.fromRGB(220, 232, 245))

local autoRationBtn = makeButton(expeditionPanel, "Auto-Ration: OFF", UDim2.fromOffset(150, 26), UDim2.fromOffset(10, 60), Color3.fromRGB(76, 84, 102))
local mode3Btn = makeButton(expeditionPanel, "3-Day Mode", UDim2.fromOffset(96, 26), UDim2.fromOffset(168, 60), Color3.fromRGB(64, 108, 92))
local mode7Btn = makeButton(expeditionPanel, "7-Day Mode", UDim2.fromOffset(96, 26), UDim2.fromOffset(270, 60), Color3.fromRGB(68, 76, 94))
local departReturnBtn = makeButton(expeditionPanel, "Depart: Abandoned Suburb", UDim2.fromOffset(220, 26), UDim2.fromOffset(380, 60), Color3.fromRGB(82, 118, 168))

-- Left: NPC Expeditions
makeLabel(expeditionPanel, "NPC SCAVENGING RUNS (2E, Finite Pool)", UDim2.fromOffset(330, 18), UDim2.fromOffset(10, 94), 11, true, Color3.fromRGB(255, 220, 135))
local npcExpScroll = Instance.new("ScrollingFrame")
npcExpScroll.Size = UDim2.fromOffset(330, 262)
npcExpScroll.Position = UDim2.fromOffset(10, 116)
npcExpScroll.BackgroundColor3 = Color3.fromRGB(24, 27, 34)
npcExpScroll.BorderSizePixel = 0
npcExpScroll.ScrollBarThickness = 6
npcExpScroll.CanvasSize = UDim2.fromOffset(0, 0)
npcExpScroll.Parent = expeditionPanel
addCorner(npcExpScroll, 6)
local npcExpLayout = Instance.new("UIListLayout")
npcExpLayout.Padding = UDim.new(0, 4)
npcExpLayout.Parent = npcExpScroll

-- Right: Basic Barter Trader
makeLabel(expeditionPanel, "BARTER TRADER (Luxury -> Supplies)", UDim2.fromOffset(350, 18), UDim2.fromOffset(355, 94), 11, true, Color3.fromRGB(165, 235, 180))
local tradeScroll = Instance.new("ScrollingFrame")
tradeScroll.Size = UDim2.fromOffset(350, 262)
tradeScroll.Position = UDim2.fromOffset(355, 116)
tradeScroll.BackgroundColor3 = Color3.fromRGB(24, 27, 34)
tradeScroll.BorderSizePixel = 0
tradeScroll.ScrollBarThickness = 6
tradeScroll.CanvasSize = UDim2.fromOffset(0, 0)
tradeScroll.Parent = expeditionPanel
addCorner(tradeScroll, 6)
local tradeLayout = Instance.new("UIListLayout")
tradeLayout.Padding = UDim.new(0, 4)
tradeLayout.Parent = tradeScroll

local function renderExpeditionDrawer()
	if not latestState then return end
	local exp = latestState.Expedition or {}
	local tr = latestState.Trading or {}
	local teamE = latestState.TeamEnergy or {}
	local homeE = teamE.Home or { TotalRemainingEnergy = 0, TotalMaxEnergy = 0 }
	local expE = teamE.Expedition or { TotalRemainingEnergy = 0, TotalMaxEnergy = 0 }

	local threatTag = if latestState.SupernaturalThreatsEnabled then "HORROR" else "SANDBOX"
	expMetaLabel.Text = string.format(
		"Mode: %d-Day %s | Home E: %d | Exp E: %d | Home Attendants: %d | NPC Pool: %d items",
		latestState.TargetDays or 3,
		threatTag,
		homeE.TotalRemainingEnergy or 0,
		expE.TotalRemainingEnergy or 0,
		exp.HomeAttendantCount or 0,
		exp.RemainingNpcLoot or 0
	)
	autoRationBtn.Text = if latestState.AutoRationEnabled then "Auto-Ration: ON" else "Auto-Ration: OFF"
	autoRationBtn.BackgroundColor3 = if latestState.AutoRationEnabled then Color3.fromRGB(48, 128, 76) else Color3.fromRGB(76, 84, 102)
	mode3Btn.BackgroundColor3 = if (latestState.TargetDays or 3) == 3 then Color3.fromRGB(64, 126, 92) else Color3.fromRGB(68, 76, 94)
	mode7Btn.BackgroundColor3 = if (latestState.TargetDays or 3) == 7 then Color3.fromRGB(64, 126, 92) else Color3.fromRGB(68, 76, 94)

	if exp.IsLocalOnExpedition then
		departReturnBtn.Text = "Return to Shelter"
		departReturnBtn.BackgroundColor3 = Color3.fromRGB(52, 132, 86)
	else
		departReturnBtn.Text = "Depart: Abandoned Suburb"
		departReturnBtn.BackgroundColor3 = Color3.fromRGB(82, 118, 168)
	end

	for _, c in ipairs(npcExpScroll:GetChildren()) do
		if not c:IsA("UIListLayout") then c:Destroy() end
	end
	local npcY = 0
	for _, run in ipairs(exp.ActiveNpcRuns or {}) do
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -6, 0, 34)
		row.BackgroundColor3 = Color3.fromRGB(42, 48, 66)
		row.BorderSizePixel = 0
		row.Parent = npcExpScroll
		addCorner(row, 5)
		makeLabel(row, string.format("%s [%s] — Returning in %ds", run.DisplayName, run.Profession, run.TimeRemaining or 0), UDim2.new(1, -12, 1, 0), UDim2.fromOffset(6, 0), 11, true, Color3.fromRGB(255, 225, 130))
		npcY += 38
	end
	for _, s in ipairs(latestState.Survivors or {}) do
		if s.SurvivorType == "NPC" and s.IsAlive and s.Team == "Home" then
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -6, 0, 40)
			row.BackgroundColor3 = Color3.fromRGB(34, 38, 48)
			row.BorderSizePixel = 0
			row.Parent = npcExpScroll
			addCorner(row, 5)
			makeLabel(row, string.format("%s [%s] (%dE)", s.DisplayName, s.Profession, s.RemainingEnergy or 0), UDim2.fromOffset(180, 36), UDim2.fromOffset(6, 2), 11, true)
			local sendBtn = makeButton(row, "Send Scavenging (2E)", UDim2.fromOffset(130, 26), UDim2.fromOffset(188, 7), Color3.fromRGB(76, 116, 152))
			local sid = s.SurvivorId
			sendBtn.MouseButton1Click:Connect(function()
				RequestExpeditionActionRemote:FireServer({ Action = "StartNpcExpedition", SurvivorId = sid })
			end)
			npcY += 44
		end
	end
	npcExpScroll.CanvasSize = UDim2.fromOffset(0, npcY + 8)

	for _, c in ipairs(tradeScroll:GetChildren()) do
		if not c:IsA("UIListLayout") then c:Destroy() end
	end
	local trY = 0
	for _, o in ipairs(tr.Offers or {}) do
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -6, 0, 42)
		row.BackgroundColor3 = Color3.fromRGB(34, 38, 48)
		row.BorderSizePixel = 0
		row.Parent = tradeScroll
		addCorner(row, 5)
		makeLabel(row, string.format("%s (Stock: %d/%d)", o.DisplayName, o.RemainingStock or 0, o.MaxStock or 1), UDim2.fromOffset(255, 36), UDim2.fromOffset(6, 3), 11, true, if (o.RemainingStock or 0) > 0 then Color3.fromRGB(235, 240, 245) else Color3.fromRGB(145, 145, 150))
		local tBtn = makeButton(row, "Trade", UDim2.fromOffset(72, 26), UDim2.fromOffset(266, 8), if (o.RemainingStock or 0) > 0 then Color3.fromRGB(52, 128, 78) else Color3.fromRGB(70, 74, 84))
		local oid = o.OfferId
		tBtn.MouseButton1Click:Connect(function()
			RequestTradeActionRemote:FireServer({ Action = "ExecuteTrade", OfferId = oid })
		end)
		trY += 46
	end
	tradeScroll.CanvasSize = UDim2.fromOffset(0, trY + 8)
end

closeExpBtn.MouseButton1Click:Connect(function() expeditionPanel.Visible = false end)
toggleExpeditionBtn.MouseButton1Click:Connect(function()
	storagePanel.Visible = false
	shelterPanel.Visible = false
	survivorsPanel.Visible = false
	expeditionPanel.Visible = not expeditionPanel.Visible
	if expeditionPanel.Visible then renderExpeditionDrawer() end
end)
autoRationBtn.MouseButton1Click:Connect(function()
	if not latestState then return end
	RequestShelterActionRemote:FireServer({ Action = "SetAutoRation", Enabled = not latestState.AutoRationEnabled })
end)
mode3Btn.MouseButton1Click:Connect(function()
	RequestShelterActionRemote:FireServer({ Action = "SetEpisodeMode", Mode = "ThreeDay" })
end)
mode7Btn.MouseButton1Click:Connect(function()
	RequestShelterActionRemote:FireServer({ Action = "SetEpisodeMode", Mode = "SevenDay" })
end)
departReturnBtn.MouseButton1Click:Connect(function()
	if not latestState then return end
	local onExp = latestState.Expedition and latestState.Expedition.IsLocalOnExpedition
	RequestExpeditionActionRemote:FireServer({ Action = if onExp then "ReturnHuman" else "DepartHuman" })
end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	if input.KeyCode == Enum.KeyCode.LeftShift then
		RequestSprintStateRemote:FireServer(true)
	elseif input.KeyCode == Enum.KeyCode.I then
		shelterPanel.Visible = false
		survivorsPanel.Visible = false
		expeditionPanel.Visible = false
		storagePanel.Visible = not storagePanel.Visible
		renderStorageDrawer()
	elseif input.KeyCode == Enum.KeyCode.H then
		storagePanel.Visible = false
		survivorsPanel.Visible = false
		expeditionPanel.Visible = false
		shelterPanel.Visible = not shelterPanel.Visible
		renderShelterDrawer()
	elseif input.KeyCode == Enum.KeyCode.R then
		storagePanel.Visible = false
		shelterPanel.Visible = false
		expeditionPanel.Visible = false
		survivorsPanel.Visible = not survivorsPanel.Visible
		renderSurvivorsDrawer()
	elseif input.KeyCode == Enum.KeyCode.T then
		storagePanel.Visible = false
		shelterPanel.Visible = false
		survivorsPanel.Visible = false
		expeditionPanel.Visible = not expeditionPanel.Visible
		renderExpeditionDrawer()
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.LeftShift then
		RequestSprintStateRemote:FireServer(false)
	end
end)

ContainerOpenedRemote.OnClientEvent:Connect(function(containerId)
	if typeof(containerId) == "string" then
		selectedContainerId = containerId
		storagePanel.Visible = true
		renderStorageDrawer()
	end
end)

-- Helpers
local function formatTime(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	local mins = math.floor(s / 60)
	local rem = s % 60
	return string.format("%02d:%02d", mins, rem)
end

local PHASE_DISPLAY = {
	DayZero = { Title = "DAY 0 — SUPERMARKET", Color = Color3.fromRGB(255, 215, 110) },
	Day = { Title = "DAY 1 — SHELTER", Color = Color3.fromRGB(150, 225, 255) },
	Sunset = { Title = "SUNSET — PREPARE SHELTER", Color = Color3.fromRGB(255, 155, 85) },
	Night = { Title = "NIGHT — SURVIVE", Color = Color3.fromRGB(240, 105, 105) },
	MatchEnd = { Title = "MATCH COMPLETE", Color = Color3.fromRGB(220, 220, 230) },
}

-- Toast notification handler
local toastCounter = 0
NotificationRemote.OnClientEvent:Connect(function(payload)
	if typeof(payload) ~= "table" then
		return
	end
	toastCounter += 1
	local currentId = toastCounter
	local level = payload.Level or "Info"
	toastLabel.Text = tostring(payload.Message or "")
	if level == "Danger" then
		toastPanel.BackgroundColor3 = Color3.fromRGB(145, 28, 28)
	elseif level == "Warning" then
		toastPanel.BackgroundColor3 = Color3.fromRGB(148, 94, 24)
	elseif level == "Success" then
		toastPanel.BackgroundColor3 = Color3.fromRGB(34, 112, 64)
	else
		toastPanel.BackgroundColor3 = Color3.fromRGB(32, 42, 60)
	end
	toastPanel.Visible = true

	task.delay(4.5, function()
		if toastCounter == currentId then
			toastPanel.Visible = false
		end
	end)
end)

-- State sync handler
StateSyncRemote.OnClientEvent:Connect(function(state)
	if typeof(state) ~= "table" then
		return
	end
	latestState = state

	-- Phase & Timer
	local pInfo = PHASE_DISPLAY[state.Phase] or { Title = tostring(state.Phase), Color = Color3.fromRGB(240, 240, 240) }
	local dayNum = math.max(1, tonumber(state.DayNumber) or 1)
	local targetDays = math.max(1, tonumber(state.TargetDays) or 3)
	if state.Phase == "Day" then
		phaseLabel.Text = string.format("DAY %d / %d — SHELTER", dayNum, targetDays)
	elseif state.Phase == "Sunset" then
		phaseLabel.Text = string.format("DAY %d / %d — SUNSET", dayNum, targetDays)
	elseif state.Phase == "Night" then
		phaseLabel.Text = string.format("NIGHT %d / %d%s", dayNum, targetDays, if state.SupernaturalThreatsEnabled then "" else " (SANDBOX)")
	else
		phaseLabel.Text = pInfo.Title
	end
	phaseLabel.TextColor3 = pInfo.Color
	timerLabel.Text = if state.Phase == "MatchEnd" then "--:--" else formatTime(state.PhaseTimeRemaining or 0)

	-- Dev controls visibility & state
	devPanel.Visible = state.IsDevAuthorized == true
	fastModeBtn.Text = if state.DevFastMode then "Fast Timers: ON" else "Fast Timers: OFF"
	fastModeBtn.BackgroundColor3 = if state.DevFastMode then Color3.fromRGB(52, 126, 86) else Color3.fromRGB(68, 76, 94)

	-- Survival Status
	local surv = state.Survivor
	local overview = state.ShelterOverview or {}
	local avail = overview.AvailableByCategory or state.ShelterStock or {}
	local resv = overview.ReservedByCategory or {}

	if surv then
		hpLabel.Text = string.format("Health: %d / %d", math.floor(surv.Health), math.floor(surv.MaxHealth))
		hpLabel.TextColor3 = if surv.MaxHealth < 100 then Color3.fromRGB(255, 130, 110) else Color3.fromRGB(120, 230, 145)
		local exhaustTag = if surv.IsExhausted then " [EXHAUSTED]" elseif surv.MaxStamina < 100 then " [DEHYDRATED]" else " [Shift]"
		staminaLabel.Text = string.format("Stamina: %d / %d%s", math.floor(surv.Stamina), math.floor(surv.MaxStamina), exhaustTag)
		staminaLabel.TextColor3 = if surv.IsExhausted
			then Color3.fromRGB(255, 115, 115)
			elseif surv.MaxStamina < 100 then Color3.fromRGB(255, 195, 100)
			else Color3.fromRGB(120, 195, 245)

		local ate = (surv.FoodConsumedToday or 0) >= 1
		local drank = (surv.WaterConsumedToday or 0) >= 1
		foodStatusLabel.Text = string.format(
			"Food Today: %s (%d missed)",
			if ate then "FED" else "HUNGRY",
			surv.ConsecutiveMissedFoodDays or 0
		)
		foodStatusLabel.TextColor3 = if ate then Color3.fromRGB(125, 235, 145) else Color3.fromRGB(255, 195, 110)

		waterStatusLabel.Text = string.format(
			"Water Today: %s (%d missed)",
			if drank then "HYDRATED" else "THIRSTY",
			surv.ConsecutiveMissedWaterDays or 0
		)
		waterStatusLabel.TextColor3 = if drank then Color3.fromRGB(125, 235, 145) else Color3.fromRGB(145, 205, 250)

		local inShelter = (state.Phase == "Day" or state.Phase == "Sunset" or state.Phase == "Night")
		local canEat = inShelter and surv.IsAlive and (not ate) and ((avail.Food or 0) >= 1)
		local canDrink = inShelter and surv.IsAlive and (not drank) and ((avail.Water or 0) >= 1)
		eatButton.BackgroundTransparency = if canEat then 0 else 0.55
		drinkButton.BackgroundTransparency = if canDrink then 0 else 0.55
	end

	-- Backpack Summary
	local bp = state.Backpack or { Capacity = 8, UsedSlots = 0, Entries = {} }
	local entries = bp.Entries or {}
	backpackHeader.Text = string.format("BACKPACK: %d / %d slots", bp.UsedSlots or 0, bp.Capacity or 8)
	if #entries == 0 then
		backpackItemsLabel.Text = if state.Phase == "DayZero"
			then "(Empty — collect items [E], press [I] to drop/inspect)"
			else "(Empty — press [I] to manage shelter containers)"
	else
		local lines = {}
		for i, entry in ipairs(entries) do
			if i <= 5 then
				table.insert(lines, "• " .. formatEntryTitle(entry))
			end
		end
		if #entries > 5 then
			table.insert(lines, string.format("... +%d more (press [I])", #entries - 5))
		end
		backpackItemsLabel.Text = table.concat(lines, "\n")
	end

	-- Derived Shelter Aggregate Overview (Available vs Reserved)
	foodWaterStockLabel.Text = string.format(
		"Food: %d (R:%d)  |  Water: %d (R:%d)",
		avail.Food or 0,
		resv.Food or 0,
		avail.Water or 0,
		resv.Water or 0
	)
	toolsWeapStockLabel.Text = string.format(
		"Tools: %d (R:%d)  |  Weapons: %d (R:%d)",
		avail.Tools or 0,
		resv.Tools or 0,
		avail.Weapons or 0,
		resv.Weapons or 0
	)
	luxMatStockLabel.Text = string.format(
		"Luxury: %d (R:%d)  |  Materials: %d (R:%d)",
		avail.Luxury or 0,
		resv.Luxury or 0,
		avail.Materials or 0,
		resv.Materials or 0
	)

	local inacc = overview.InaccessibleByCategory or {}
	local totalInacc = 0
	for _, v in pairs(inacc) do
		totalInacc += v
	end
	inaccessibleStockLabel.Text = string.format("Inaccessible Stock: %d units", totalInacc)
	inaccessibleStockLabel.TextColor3 = if totalInacc > 0 then Color3.fromRGB(255, 130, 110) else Color3.fromRGB(165, 175, 190)
	local exposed = state.ExposedRooms or {}
	if state.Phase == "DayZero" then
		windowsStatusLabel.Text = "Shelter Windows: Arrive on Day 1"
		windowsStatusLabel.TextColor3 = Color3.fromRGB(170, 178, 190)
	elseif #exposed == 0 then
		windowsStatusLabel.Text = "Windows: ALL COVERED (SAFE)"
		windowsStatusLabel.TextColor3 = Color3.fromRGB(115, 235, 145)
	else
		windowsStatusLabel.Text = "EXPOSED: " .. table.concat(exposed, ", ")
		windowsStatusLabel.TextColor3 = Color3.fromRGB(255, 110, 110)
	end

	-- Nighttime Threat Banner
	local threat = state.Threat
	if threat and threat.Status == "Warning" then
		threatBanner.Visible = true
		threatBanner.BackgroundColor3 = Color3.fromRGB(155, 24, 24)
		threatTextLabel.Text = string.format(
			"THREAT AT %s WINDOW! Close & Cover it within %ds!",
			string.upper(tostring(threat.TargetRoomName or "EXPOSED")),
			math.ceil(threat.TimeRemaining or 0)
		)
	elseif threat and threat.Status == "KnockingBlocked" then
		threatBanner.Visible = true
		threatBanner.BackgroundColor3 = Color3.fromRGB(120, 74, 24)
		threatTextLabel.Text = string.format(
			"Something is knocking outside the %s window... Your cover holds!",
			tostring(threat.TargetRoomName or "Living Room")
		)
	else
		threatBanner.Visible = false
	end

	-- Contextual Objective Hint (Actionable Status: Expeditions, Shortages, Projects, Phase)
	local onExp = state.Expedition and state.Expedition.IsLocalOnExpedition == true
	local livingCount = 0
	for _, s in ipairs(state.Survivors or {}) do
		if s.IsAlive and s.IsPresent ~= false then livingCount += 1 end
	end
	local availFood = avail.Food or 0
	local availWater = avail.Water or 0
	local shortageParts = {}
	if livingCount > 0 and availFood < livingCount then
		table.insert(shortageParts, string.format("Need %d Food", livingCount - availFood))
	end
	if livingCount > 0 and availWater < livingCount then
		table.insert(shortageParts, string.format("Need %d Water", livingCount - availWater))
	end
	local shortageText = if #shortageParts > 0 then (" | SHORTAGE: " .. table.concat(shortageParts, ", ")) else ""

	if state.Phase == "DayZero" then
		objectiveLabel.Text = "DAY 0: Scavenge supplies [E] (Hold Shift to Sprint). Press [I] to manage backpack."
	elseif onExp and state.Phase ~= "MatchEnd" then
		objectiveLabel.Text = "EXPEDITION (Abandoned Suburb): Scavenge [E] and return via Exit Gate or [T] before Night!"
	elseif state.Phase == "Day" then
		if #entries > 0 then
			objectiveLabel.Text = "SHELTER: Deposit backpack items [E]/[I]." .. shortageText
		else
			objectiveLabel.Text = "SHELTER: [H] Build/Produce | [R] Ration/Recruit | [T] Expeditions/Barter" .. shortageText
		end
	elseif state.Phase == "Sunset" then
		objectiveLabel.Text = string.format(
			"SUNSET: %s before Nightfall!%s",
			if state.AutoRationEnabled then "Auto-Ration will feed Home team" else "Allocate rations [R] or enable Auto-Ration [T]",
			shortageText
		)
	elseif state.Phase == "Night" then
		if state.SupernaturalThreatsEnabled then
			objectiveLabel.Text = if #exposed > 0
				then "NIGHT: Warning — you have exposed windows! Close & Cover them immediately!"
				else "NIGHT: All windows covered. Stay inside and survive until dawn."
		else
			objectiveLabel.Text = string.format("NIGHT %d / %d (SANDBOX): Resting until Dawn...", dayNum, targetDays)
		end
	else
		objectiveLabel.Text = "Match ended. Click 'Restart Match' to play again."
	end

	-- Match End Modal
	if state.Phase == "MatchEnd" then
		endModal.Visible = true
		if state.Outcome == "Victory" then
			endTitleLabel.Text = string.format("SURVIVED ALL %d DAYS", targetDays)
			endTitleLabel.TextColor3 = Color3.fromRGB(115, 240, 145)
		else
			endTitleLabel.Text = "DEFEAT"
			endTitleLabel.TextColor3 = Color3.fromRGB(255, 95, 95)
		end
		endReasonLabel.Text = tostring(state.OutcomeReason or "")
	else
		endModal.Visible = false
	end

	local homeE = (state.TeamEnergy and state.TeamEnergy.Home) or { TotalRemainingEnergy = 0, TotalMaxEnergy = 0 }
	homeEnergyLabel.Text = string.format("Home Energy: %d / %d E", homeE.TotalRemainingEnergy or 0, homeE.TotalMaxEnergy or 0)

	if storagePanel.Visible then
		renderStorageDrawer()
	end
	if shelterPanel.Visible then
		renderShelterDrawer()
	end
	if expeditionPanel.Visible then
		renderExpeditionDrawer()
	end
	if survivorsPanel.Visible then
		renderSurvivorsDrawer()
	end
end)
