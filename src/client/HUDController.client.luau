--!strict
--[[
	HUDController.client.luau
	Clean, readable prototype HUD for Version 0.1.0 vertical slice.
	Displays phase & timer, backpack capacity, shelter shared stock,
	individual survival status with manual ration buttons, room exposure,
	nighttime threat warnings, toast notifications, dev testing controls,
	and the Match End victory/defeat modal with clean restart.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateSyncRemote = Remotes:WaitForChild("StateSync") :: RemoteEvent
local NotificationRemote = Remotes:WaitForChild("Notification") :: RemoteEvent
local RequestConsumeRemote = Remotes:WaitForChild("RequestConsume") :: RemoteEvent
local RequestRestartRemote = Remotes:WaitForChild("RequestRestart") :: RemoteEvent
local RequestDevActionRemote = Remotes:WaitForChild("RequestDevAction") :: RemoteEvent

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
	f.BackgroundTransparency = 0.18
	f.BorderSizePixel = 0
	f.Parent = screenGui
	addCorner(f, 8)
	return f
end

local function makeLabel(parent: Instance, text: string, size: UDim2, pos: UDim2, textSize: number, bold: boolean?, color: Color3?, alignX: Enum.TextXAlignment?): TextLabel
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
	btn.TextSize = 14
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

-- 2. TOP LEFT: Survival Status & Manual Ration Buttons
local survivalPanel = makePanel("SurvivalPanel", UDim2.fromOffset(250, 198), UDim2.fromOffset(12, 12))
makeLabel(survivalPanel, "SURVIVOR STATUS", UDim2.new(1, -16, 0, 22), UDim2.fromOffset(8, 6), 13, true, Color3.fromRGB(175, 190, 210))
local hpLabel = makeLabel(survivalPanel, "Health: 100 / 100", UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, 30), 14, true, Color3.fromRGB(120, 230, 145))
local staminaLabel = makeLabel(survivalPanel, "Stamina: 100 / 100", UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, 52), 14, true, Color3.fromRGB(120, 195, 245))
local foodStatusLabel = makeLabel(survivalPanel, "Food Today: Not Eaten (0 missed)", UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, 78), 12, false, Color3.fromRGB(245, 210, 130))
local waterStatusLabel = makeLabel(survivalPanel, "Water Today: Not Drunk (0 missed)", UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, 98), 12, false, Color3.fromRGB(145, 205, 250))

local eatButton = makeButton(survivalPanel, "Eat Food (1)", UDim2.fromOffset(112, 34), UDim2.fromOffset(8, 126), Color3.fromRGB(168, 92, 58))
local drinkButton = makeButton(survivalPanel, "Drink Water (1)", UDim2.fromOffset(112, 34), UDim2.fromOffset(130, 126), Color3.fromRGB(58, 122, 178))
local rationHintLabel = makeLabel(survivalPanel, "Rations resolve at Sunset -> Night", UDim2.new(1, -16, 0, 24), UDim2.fromOffset(8, 166), 11, false, Color3.fromRGB(170, 175, 185))

-- 3. TOP RIGHT: Backpack & Shared Shelter Stock
local inventoryPanel = makePanel("InventoryPanel", UDim2.fromOffset(250, 224), UDim2.new(1, -12, 0, 12), Vector2.new(1, 0))
local backpackHeader = makeLabel(inventoryPanel, "BACKPACK: 0 / 8", UDim2.new(1, -16, 0, 22), UDim2.fromOffset(8, 6), 13, true, Color3.fromRGB(255, 220, 130))
local backpackItemsLabel = makeLabel(inventoryPanel, "(Empty — collect items on shelves)", UDim2.new(1, -16, 0, 74), UDim2.fromOffset(8, 28), 12, false, Color3.fromRGB(220, 222, 228))
backpackItemsLabel.TextYAlignment = Enum.TextYAlignment.Top

local divider = Instance.new("Frame")
divider.Size = UDim2.new(1, -16, 0, 1)
divider.Position = UDim2.fromOffset(8, 108)
divider.BackgroundColor3 = Color3.fromRGB(70, 76, 88)
divider.BorderSizePixel = 0
divider.Parent = inventoryPanel

makeLabel(inventoryPanel, "SHELTER SHARED STOCK", UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, 114), 13, true, Color3.fromRGB(145, 235, 175))
local foodStockLabel = makeLabel(inventoryPanel, "Food: 0   |   Water: 0", UDim2.new(1, -16, 0, 22), UDim2.fromOffset(8, 136), 15, true, Color3.fromRGB(245, 245, 245))
local otherStockLabel = makeLabel(inventoryPanel, "Tools: 0  |  Weapons: 0  |  Luxury: 0", UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, 160), 12, false, Color3.fromRGB(195, 200, 210))
local windowsStatusLabel = makeLabel(inventoryPanel, "Windows: Checking...", UDim2.new(1, -16, 0, 32), UDim2.fromOffset(8, 184), 12, true, Color3.fromRGB(255, 185, 110))

-- 4. NIGHTTIME THREAT WARNING BANNER (Center-Top below Phase)
local threatBanner = makePanel("ThreatBanner", UDim2.fromOffset(520, 56), UDim2.new(0.5, 0, 0, 82), Vector2.new(0.5, 0))
threatBanner.BackgroundColor3 = Color3.fromRGB(145, 24, 24)
threatBanner.BackgroundTransparency = 0.08
threatBanner.Visible = false
local threatTextLabel = makeLabel(threatBanner, "", UDim2.new(1, -16, 1, -8), UDim2.fromOffset(8, 4), 16, true, Color3.fromRGB(255, 240, 240), Enum.TextXAlignment.Center)

-- 5. BOTTOM CENTER: Objective / Interaction Prompt Bar + Toast
local objectivePanel = makePanel("ObjectivePanel", UDim2.fromOffset(520, 44), UDim2.new(0.5, 0, 1, -14), Vector2.new(0.5, 1))
local objectiveLabel = makeLabel(objectivePanel, "Collect supplies in the supermarket before time runs out!", UDim2.new(1, -16, 1, -8), UDim2.fromOffset(8, 4), 14, true, Color3.fromRGB(235, 240, 245), Enum.TextXAlignment.Center)

local toastPanel = makePanel("ToastPanel", UDim2.fromOffset(480, 34), UDim2.new(0.5, 0, 1, -66), Vector2.new(0.5, 1))
toastPanel.Visible = false
local toastLabel = makeLabel(toastPanel, "", UDim2.new(1, -16, 1, -4), UDim2.fromOffset(8, 2), 13, true, Color3.fromRGB(255, 255, 255), Enum.TextXAlignment.Center)

-- 6. BOTTOM RIGHT: Compact Dev Testing Strip (for 0.1.0 vertical slice testing)
local devPanel = makePanel("DevTestPanel", UDim2.fromOffset(220, 116), UDim2.new(1, -12, 1, -14), Vector2.new(1, 1))
makeLabel(devPanel, "DEV TEST CONTROLS (0.1.0)", UDim2.new(1, -12, 0, 18), UDim2.fromOffset(6, 4), 11, true, Color3.fromRGB(165, 175, 190))
local fastModeBtn = makeButton(devPanel, "Fast Timers: OFF", UDim2.fromOffset(100, 28), UDim2.fromOffset(6, 26), Color3.fromRGB(68, 76, 94))
local skipPhaseBtn = makeButton(devPanel, "Skip Phase", UDim2.fromOffset(100, 28), UDim2.fromOffset(112, 26), Color3.fromRGB(82, 86, 108))
local simDayBtn = makeButton(devPanel, "Sim Day End", UDim2.fromOffset(100, 28), UDim2.fromOffset(6, 60), Color3.fromRGB(122, 82, 58))
local devRestartBtn = makeButton(devPanel, "Restart", UDim2.fromOffset(100, 28), UDim2.fromOffset(112, 60), Color3.fromRGB(130, 56, 56))
makeLabel(devPanel, "Use ProximityPrompts [E] on props", UDim2.new(1, -12, 0, 18), UDim2.fromOffset(6, 92), 10, false, Color3.fromRGB(155, 165, 178))

-- 7. CENTER MODAL: Match End (Victory / Defeat + Restart)
local endModal = makePanel("MatchEndModal", UDim2.fromOffset(440, 220), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
endModal.BackgroundColor3 = Color3.fromRGB(16, 18, 24)
endModal.BackgroundTransparency = 0.05
endModal.Visible = false
local endTitleLabel = makeLabel(endModal, "VICTORY", UDim2.new(1, -24, 0, 44), UDim2.fromOffset(12, 16), 30, true, Color3.fromRGB(120, 240, 150), Enum.TextXAlignment.Center)
local endReasonLabel = makeLabel(endModal, "", UDim2.new(1, -32, 0, 74), UDim2.fromOffset(16, 68), 16, false, Color3.fromRGB(230, 234, 240), Enum.TextXAlignment.Center)
local restartMatchBtn = makeButton(endModal, "Restart Match (Day 0)", UDim2.fromOffset(220, 44), UDim2.new(0.5, -110, 1, -60), Color3.fromRGB(66, 138, 92))
restartMatchBtn.TextSize = 16

-- Wire button events
eatButton.MouseButton1Click:Connect(function()
	RequestConsumeRemote:FireServer("Food")
end)
drinkButton.MouseButton1Click:Connect(function()
	RequestConsumeRemote:FireServer("Water")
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

	-- Phase & Timer
	local pInfo = PHASE_DISPLAY[state.Phase] or { Title = tostring(state.Phase), Color = Color3.fromRGB(240, 240, 240) }
	phaseLabel.Text = pInfo.Title
	phaseLabel.TextColor3 = pInfo.Color
	timerLabel.Text = if state.Phase == "MatchEnd" then "--:--" else formatTime(state.PhaseTimeRemaining or 0)

	-- Dev mode label
	fastModeBtn.Text = if state.DevFastMode then "Fast Timers: ON" else "Fast Timers: OFF"
	fastModeBtn.BackgroundColor3 = if state.DevFastMode then Color3.fromRGB(52, 126, 86) else Color3.fromRGB(68, 76, 94)

	-- Survival Status
	local surv = state.Survivor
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
		local stock = state.ShelterStock or {}
		local canEat = inShelter and surv.IsAlive and (not ate) and ((stock.Food or 0) >= 1)
		local canDrink = inShelter and surv.IsAlive and (not drank) and ((stock.Water or 0) >= 1)
		eatButton.BackgroundTransparency = if canEat then 0 else 0.55
		drinkButton.BackgroundTransparency = if canDrink then 0 else 0.55
	end

	-- Backpack
	local backpack = state.Backpack or {}
	local cap = state.BackpackCapacity or 8
	backpackHeader.Text = string.format("BACKPACK: %d / %d", #backpack, cap)
	if #backpack == 0 then
		backpackItemsLabel.Text = if state.Phase == "DayZero"
			then "(Empty — walk up to shelves & press [E])"
			else "(Empty)"
	else
		local names = {}
		for _, slot in ipairs(backpack) do
			table.insert(names, "• " .. tostring(slot.DisplayName))
		end
		backpackItemsLabel.Text = table.concat(names, "\n")
	end

	-- Shelter Shared Stock
	local stock = state.ShelterStock or {}
	foodStockLabel.Text = string.format("Food: %d   |   Water: %d", stock.Food or 0, stock.Water or 0)
	otherStockLabel.Text = string.format(
		"Tools: %d  |  Weapons: %d  |  Luxury: %d",
		stock.Tools or 0,
		stock.Weapons or 0,
		stock.Luxury or 0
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

	-- Nighttime Threat Warning Banner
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
		objectiveLabel.Text = "DAY 0: Collect Food & Water from the shelves [E]. Max 8 slots!"
	elseif state.Phase == "Day" then
		if #backpack > 0 then
			objectiveLabel.Text = "SHELTER: Deposit your backpack at the Kitchen Shared Storage Crate [E]."
		else
			objectiveLabel.Text = "SHELTER: Eat/Drink rations (left panel) and Close & Cover all windows [E]."
		end
	elseif state.Phase == "Sunset" then
		objectiveLabel.Text = "SUNSET: Cover every exposed window before Nightfall! Daily rations resolve at dusk."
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
end)
