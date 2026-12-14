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
local survivalPanel = makePanel("SurvivalPanel", UDim2.fromOffset(250, 206), UDim2.fromOffset(12, 12))
makeLabel(survivalPanel, "SURVIVOR STATUS", UDim2.new(1, -16, 0, 22), UDim2.fromOffset(8, 6), 13, true, Color3.fromRGB(175, 190, 210))
local hpLabel = makeLabel(survivalPanel, "Health: 100 / 100", UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, 30), 14, true, Color3.fromRGB(120, 230, 145))
local staminaLabel = makeLabel(survivalPanel, "Stamina: 100 / 100", UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, 52), 14, true, Color3.fromRGB(120, 195, 245))
local foodStatusLabel = makeLabel(survivalPanel, "Food Today: HUNGRY (0 missed)", UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, 78), 12, false, Color3.fromRGB(245, 210, 130))
local waterStatusLabel = makeLabel(survivalPanel, "Water Today: THIRSTY (0 missed)", UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, 98), 12, false, Color3.fromRGB(145, 205, 250))

local eatButton = makeButton(survivalPanel, "Eat Food (1)", UDim2.fromOffset(112, 30), UDim2.fromOffset(8, 126), Color3.fromRGB(168, 92, 58))
local drinkButton = makeButton(survivalPanel, "Drink Water (1)", UDim2.fromOffset(112, 30), UDim2.fromOffset(130, 126), Color3.fromRGB(58, 122, 178))
local toggleStorageBtn = makeButton(survivalPanel, "Open Inventory & Storage [I]", UDim2.fromOffset(234, 28), UDim2.fromOffset(8, 166), Color3.fromRGB(64, 92, 124))

-- 3. TOP RIGHT: Backpack Summary & Derived Aggregate Shelter Stock
local inventoryPanel = makePanel("InventoryPanel", UDim2.fromOffset(272, 242), UDim2.new(1, -12, 0, 12), Vector2.new(1, 0))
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
local windowsStatusLabel = makeLabel(inventoryPanel, "Windows: Checking...", UDim2.new(1, -16, 0, 32), UDim2.fromOffset(8, 200), 11, true, Color3.fromRGB(255, 185, 110))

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
local devPanel = makePanel("DevTestPanel", UDim2.fromOffset(220, 116), UDim2.new(1, -12, 1, -14), Vector2.new(1, 1))
makeLabel(devPanel, "DEV TEST CONTROLS (0.2.0)", UDim2.new(1, -12, 0, 18), UDim2.fromOffset(6, 4), 11, true, Color3.fromRGB(165, 175, 190))
local fastModeBtn = makeButton(devPanel, "Fast Timers: OFF", UDim2.fromOffset(100, 28), UDim2.fromOffset(6, 26), Color3.fromRGB(68, 76, 94))
local skipPhaseBtn = makeButton(devPanel, "Skip Phase", UDim2.fromOffset(100, 28), UDim2.fromOffset(112, 26), Color3.fromRGB(82, 86, 108))
local simDayBtn = makeButton(devPanel, "Sim Day End", UDim2.fromOffset(100, 28), UDim2.fromOffset(6, 60), Color3.fromRGB(122, 82, 58))
local devRestartBtn = makeButton(devPanel, "Restart", UDim2.fromOffset(100, 28), UDim2.fromOffset(112, 60), Color3.fromRGB(130, 56, 56))
makeLabel(devPanel, "Press [I] for Inventory/Storage UI", UDim2.new(1, -12, 0, 18), UDim2.fromOffset(6, 92), 10, false, Color3.fromRGB(155, 165, 178))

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
		local tabBtn = makeButton(
			containerTabBar,
			string.format("%s (%d/%d)", shortName, c.UsedSlots or 0, c.Capacity or 0),
			UDim2.fromOffset(85, 24),
			UDim2.new(),
			if c.Id == selectedContainerId then Color3.fromRGB(58, 122, 88) else Color3.fromRGB(48, 54, 68)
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

	-- 4. Render Active Reservations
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
	resScroll.CanvasSize = UDim2.fromOffset(0, #reservations * 56)
end

-- Wire top-level buttons
eatButton.MouseButton1Click:Connect(function()
	RequestConsumeRemote:FireServer("Food")
end)
drinkButton.MouseButton1Click:Connect(function()
	RequestConsumeRemote:FireServer("Water")
end)
toggleStorageBtn.MouseButton1Click:Connect(function()
	storagePanel.Visible = not storagePanel.Visible
	renderStorageDrawer()
end)
closeStorageBtn.MouseButton1Click:Connect(function()
	storagePanel.Visible = false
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
devRestartBtn.MouseButton1Click:Connect(function()
	RequestRestartRemote:FireServer()
end)
restartMatchBtn.MouseButton1Click:Connect(function()
	RequestRestartRemote:FireServer()
end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	if input.KeyCode == Enum.KeyCode.I then
		storagePanel.Visible = not storagePanel.Visible
		renderStorageDrawer()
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
	phaseLabel.Text = pInfo.Title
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
		staminaLabel.Text = string.format("Stamina: %d / %d", math.floor(surv.Stamina), math.floor(surv.MaxStamina))
		staminaLabel.TextColor3 = if surv.MaxStamina < 100 then Color3.fromRGB(255, 195, 100) else Color3.fromRGB(120, 195, 245)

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

	-- Windows / Exposed Rooms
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

	-- Contextual Objective Hint
	if state.Phase == "DayZero" then
		objectiveLabel.Text = "DAY 0: Collect supplies [E]. Press [I] to inspect/drop items if backpack fills!"
	elseif state.Phase == "Day" then
		if #entries > 0 then
			objectiveLabel.Text = "SHELTER: Open any storage container [E] or press [I] to deposit items."
		else
			objectiveLabel.Text = "SHELTER: Press [I] to manage containers/reservations, ration food/water, cover windows."
		end
	elseif state.Phase == "Sunset" then
		objectiveLabel.Text = "SUNSET: Cover exposed windows before Nightfall and consume daily rations."
	elseif state.Phase == "Night" then
		if #exposed > 0 then
			objectiveLabel.Text = "NIGHT: Warning — you have exposed windows! Close & Cover them immediately!"
		else
			objectiveLabel.Text = "NIGHT: All windows covered. Stay inside and survive until dawn."
		end
	else
		objectiveLabel.Text = "Match ended. Click 'Restart Match' to play again."
	end

	-- Match End Modal
	if state.Phase == "MatchEnd" then
		endModal.Visible = true
		if state.Outcome == "Victory" then
			endTitleLabel.Text = "SURVIVED THE NIGHT"
			endTitleLabel.TextColor3 = Color3.fromRGB(115, 240, 145)
		else
			endTitleLabel.Text = "DEFEAT"
			endTitleLabel.TextColor3 = Color3.fromRGB(255, 95, 95)
		end
		endReasonLabel.Text = tostring(state.OutcomeReason or "")
	else
		endModal.Visible = false
	end

	if storagePanel.Visible then
		renderStorageDrawer()
	end
end)
