local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local ProximityPromptService = game:GetService("ProximityPromptService")

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateSyncRemote = Remotes:WaitForChild("StateSync") :: RemoteEvent
local NotificationRemote = Remotes:WaitForChild("Notification") :: RemoteEvent
local RequestSprintStateRemote = Remotes:WaitForChild("RequestSprintState") :: RemoteEvent
local ContainerOpenedRemote = Remotes:WaitForChild("ContainerOpened") :: RemoteEvent
local RequestWorldInteractionRemote = Remotes:WaitForChild("RequestWorldInteraction") :: RemoteEvent

-- Client presentation hooks folder for Claude/Astra custom prompts, highlights & camera transitions
local clientHooksFolder = ReplicatedStorage:FindFirstChild("ClientHooks")
if not clientHooksFolder then
	clientHooksFolder = Instance.new("Folder")
	clientHooksFolder.Name = "ClientHooks"
	clientHooksFolder.Parent = ReplicatedStorage
end
local InteractionPromptHook = clientHooksFolder:FindFirstChild("InteractionPromptEvent")
if not InteractionPromptHook then
	local ev = Instance.new("BindableEvent")
	ev.Name = "InteractionPromptEvent"
	ev.Parent = clientHooksFolder
	InteractionPromptHook = ev
end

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

screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
local U = require(script.Parent.DossierUI)
local render = require(script.Parent.DossierViews)
local GuiService = game:GetService("GuiService")
local latestState
local v = { floor = "Ground", crew = {}, category = "All" }
local px = UDim2.fromOffset
local function blocked()
	return v.page ~= nil or latestState and not latestState.Survivor.IsAlive
end
-- 7B. FOCUS-BASED INTERACTION (0.7.2)
-- Replaces the 0.7.1 "last shown prompt" behaviour. Every frame the client raycasts from the camera
-- through the pointer (mouse / screen centre on gamepad / last tap on touch). Only the Interactable
-- that is actually targeted (in range, not behind a wall) gets the golden outline and the action list,
-- and only its prompts can be triggered. Prompts are keyed to an unused key (Config.World.NativePromptKeyboardKey),
-- so E / F can never fire an unselected object. Server validation is unchanged (Triggered remote path).
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local promptFallbackPanel = U.box(screenGui, 0, 0, 310, 50, U.ink)
promptFallbackPanel.Position = UDim2.new(0.5, 0, 1, -80)
promptFallbackPanel.AnchorPoint = Vector2.new(0.5, 1)
promptFallbackPanel.Visible = false
U.box(promptFallbackPanel, 0, 0, 3, 50, U.amber)
local promptKeyBadge = U.badge(promptFallbackPanel, "E", 9, 14, 38, U.amber)
-- Set approved image URIs here when assets/prompts has been uploaded.
local glyphs = { E = "", F = "", X = "", Y = "" }
local glyph = U.box(promptKeyBadge, 6, -2, 26, 26, nil, "ImageLabel")
local promptActionLbl = U.label(promptFallbackPanel, "", 56, 5, 0, 21, 16, U.paper, U.bold)
local promptObjectLbl = U.label(promptFallbackPanel, "", 56, 25, 0, 19, 14, U.muted)
promptActionLbl.Size = UDim2.new(1, -62, 0, 21)
promptObjectLbl.Size = UDim2.new(1, -62, 0, 19)
local promptScale = Instance.new("UIScale")
promptScale.Parent = promptFallbackPanel

-- small centre reticle (gamepad / touch aim reference; hidden for mouse)
local reticle = Instance.new("Frame")
reticle.Name = "FocusReticle"
reticle.Size = UDim2.fromOffset(6, 6)
reticle.AnchorPoint = Vector2.new(0.5, 0.5)
reticle.Position = UDim2.fromScale(0.5, 0.5)
reticle.BackgroundColor3 = Color3.fromRGB(240, 236, 220)
reticle.BackgroundTransparency = 0.45
reticle.BorderSizePixel = 0
reticle.Visible = false
reticle.Parent = screenGui
Instance.new("UICorner", reticle).CornerRadius = UDim.new(1, 0)

local activePromptHighlight = Instance.new("Highlight")
activePromptHighlight.Name = "InteractableHighlight"
activePromptHighlight.FillColor = Color3.fromRGB(255, 225, 140)
activePromptHighlight.FillTransparency = 1
activePromptHighlight.OutlineColor = Color3.fromRGB(255, 232, 165)
activePromptHighlight.OutlineTransparency = 1
activePromptHighlight.DepthMode = Enum.HighlightDepthMode.Occluded
activePromptHighlight.Enabled = false
activePromptHighlight.Parent = screenGui

-- prompts the engine currently considers in range (ProximityPromptService still does the distance work)
local shownPrompts: { [ProximityPrompt]: boolean } = {}
local focusedRoot: Instance? = nil
local focusedPrompts: { Primary: ProximityPrompt?, Secondary: ProximityPrompt? } = {}
local lastTapPosition: Vector2? = nil

local FOCUS_TWEEN = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local function fadeHighlight(on: boolean)
	TweenService:Create(activePromptHighlight, FOCUS_TWEEN, {
		OutlineTransparency = if on then 0.23 else 1,
		FillTransparency = if on then 0.94 else 1,
	}):Play()
end

local function interactableRootOf(inst: Instance?): Instance?
	local node = inst
	while node and node ~= workspace do
		if node:GetAttribute("Interactable") == true then
			return node
		end
		if node:IsA("BasePart") and node:FindFirstChildOfClass("ProximityPrompt") then
			return node
		end
		node = node.Parent
	end
	return nil
end

local function promptsUnder(root: Instance): (ProximityPrompt?, ProximityPrompt?)
	local primary, secondary = nil, nil
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("ProximityPrompt") and d.Enabled and shownPrompts[d] then
			if d:GetAttribute("InputSlot") == "Secondary" then
				secondary = secondary or d
			else
				primary = primary or d
			end
		end
	end
	if root:IsA("ProximityPrompt") then
		return nil, nil
	end
	return primary, secondary
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function pointerScreenPosition(): Vector2
	local camera = workspace.CurrentCamera
	local preferred = UserInputService.PreferredInput
	if preferred == Enum.PreferredInput.Gamepad then
		return camera.ViewportSize / 2
	elseif preferred == Enum.PreferredInput.Touch then
		return lastTapPosition or camera.ViewportSize / 2
	end
	return UserInputService:GetMouseLocation()
end

-- Raycast that ignores invisible non-colliding helpers (room zones, ramps' guards, etc.)
local function castFocus(origin: Vector3, direction: Vector3, ignore: { Instance }): RaycastResult?
	local list = table.clone(ignore)
	for _ = 1, 8 do
		rayParams.FilterDescendantsInstances = list
		local hit = workspace:Raycast(origin, direction, rayParams)
		if not hit then
			return nil
		end
		local part = hit.Instance
		if part.Transparency >= 0.98 and not part.CanCollide and not interactableRootOf(part) then
			table.insert(list, part)
		else
			return hit
		end
	end
	return nil
end

local function resolveFocus(): Instance?
	local camera = workspace.CurrentCamera
	local character = localPlayer.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not camera or not hrp then
		return nil
	end
	local screenPos = pointerScreenPosition()
	local ray = camera:ViewportPointToRay(screenPos.X, screenPos.Y)
	local ignore: { Instance } = { character :: Instance }
	local hit = castFocus(ray.Origin, ray.Direction * 60, ignore)
	if hit then
		local root = interactableRootOf(hit.Instance)
		if root then
			local p, s = promptsUnder(root)
			if p or s then
				return root
			end
		end
	end
	-- small screen-space tolerance for thin objects (cans, keys); requires line of sight from the camera
	local best: Instance? = nil
	local bestDist = 42
	for prompt in pairs(shownPrompts) do
		local root = interactableRootOf(prompt.Parent)
		local part = root
			and (if root:IsA("BasePart") then root else (root :: Instance):FindFirstChildWhichIsA("BasePart", true))
		if root and part then
			local sp, onScreen = camera:WorldToViewportPoint((part :: BasePart).Position)
			if onScreen then
				local d = (Vector2.new(sp.X, sp.Y) - screenPos).Magnitude
				if d < bestDist then
					local toTarget = (part :: BasePart).Position - ray.Origin
					local los = castFocus(ray.Origin, toTarget, ignore)
					if not los or interactableRootOf(los.Instance) == root then
						best, bestDist = root, d
					end
				end
			end
		end
	end
	return best
end

local function labelFor(prompt: ProximityPrompt): string
	return tostring(prompt:GetAttribute("ActionLabel") or prompt.ActionText)
end

local function fireHook(kind: string, prompt: ProximityPrompt)
	if not (InteractionPromptHook and InteractionPromptHook:IsA("BindableEvent")) then
		return
	end
	if kind == "Shown" then
		InteractionPromptHook:Fire("Shown", {
			Prompt = prompt,
			InteractionId = prompt:GetAttribute("InteractionId"),
			InteractionKind = prompt:GetAttribute("InteractionKind"),
			ActionLabel = labelFor(prompt),
			ObjectLabel = prompt:GetAttribute("ObjectLabel") or prompt.ObjectText,
			InputKey = prompt:GetAttribute("InputKey"),
			RequiresMinigame = prompt:GetAttribute("RequiresMinigame") == true,
			CameraFocusTag = prompt:GetAttribute("CameraFocusTag"),
			TargetInstance = prompt.Parent,
		})
	else
		InteractionPromptHook:Fire("Hidden", { Prompt = prompt, InteractionId = prompt:GetAttribute("InteractionId") })
	end
end

local function keyLabel(slot: string): string
	local preferred = UserInputService.PreferredInput
	if preferred == Enum.PreferredInput.Gamepad then
		return if slot == "Secondary" then "Y" else "X"
	elseif preferred == Enum.PreferredInput.Touch then
		return if slot == "Secondary" then "2" else "TAP"
	end
	return if slot == "Secondary" then "F" else "E"
end

local function renderFocusPanel()
	local p, s = focusedPrompts.Primary, focusedPrompts.Secondary
	local lead = p or s
	if not lead then
		promptFallbackPanel.Visible = false
		return
	end
	local key = keyLabel(if p then "Primary" else "Secondary")
	glyph.Image = glyphs[key] or ""
	glyph.Visible = glyph.Image ~= "" and glyph.IsLoaded
	promptKeyBadge.Text = if glyph.Visible then "" else key
	local action = labelFor(lead)
	if p and s then
		action = string.format("%s    [%s] %s", labelFor(p), keyLabel("Secondary"), labelFor(s))
	end
	promptActionLbl.Text = action
	promptObjectLbl.Text = tostring(lead:GetAttribute("ObjectLabel") or lead.ObjectText)
	promptFallbackPanel.Size =
		UDim2.fromOffset(if p and s then math.min(screenGui.AbsoluteSize.X - 10, 370) else 300, 50)
	if not promptFallbackPanel.Visible then
		promptFallbackPanel.Visible = true
		promptScale.Scale = U.reduced and 1 or 0.92
		TweenService:Create(promptScale, FOCUS_TWEEN, { Scale = 1 }):Play()
	end
end

local function setFocus(root: Instance?)
	local p, s = nil, nil
	if root then
		p, s = promptsUnder(root)
	end
	local changed = root ~= focusedRoot or p ~= focusedPrompts.Primary or s ~= focusedPrompts.Secondary
	if not changed then
		renderFocusPanel() -- labels may change (Open -> Close)
		return
	end
	for _, old in pairs({ focusedPrompts.Primary, focusedPrompts.Secondary }) do
		if old and old ~= p and old ~= s then
			fireHook("Hidden", old)
		end
	end
	for _, new in pairs({ p, s }) do
		if new and new ~= focusedPrompts.Primary and new ~= focusedPrompts.Secondary then
			fireHook("Shown", new)
		end
	end
	focusedRoot = root
	focusedPrompts = { Primary = p, Secondary = s }
	if root and (p or s) then
		local adornee: Instance = root
		if
			root:IsA("BasePart")
			and root.Parent
			and root.Parent:IsA("Model")
			and root.Parent:GetAttribute("Interactable") == true
		then
			adornee = root.Parent
		end
		-- 0.7.4a: an invisible proxy carrying the owner's model highlights the model itself
		local ownerVisual = root:FindFirstChild("OwnerVisual")
		if ownerVisual and ownerVisual:IsA("Model") then
			adornee = ownerVisual
		end
		activePromptHighlight.Adornee = adornee
		activePromptHighlight.Enabled = true
		fadeHighlight(true)
	else
		fadeHighlight(false)
		task.delay(0.15, function()
			if focusedRoot == nil then
				activePromptHighlight.Enabled = false
				activePromptHighlight.Adornee = nil
			end
		end)
	end
	renderFocusPanel()
end

ProximityPromptService.PromptShown:Connect(function(prompt: ProximityPrompt, _inputType: Enum.ProximityPromptInputType)
	shownPrompts[prompt] = true
end)
ProximityPromptService.PromptHidden:Connect(function(prompt: ProximityPrompt)
	shownPrompts[prompt] = nil
end)
-- 0.7.4a diagnostics (INC-2026-12-16-13): a native prompt trigger should never happen, because every
-- game prompt is Custom, keyed to an unused key and not clickable. If one does, say which prompt and which input did it.
ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt)
	warn(string.format("[InteractionDiagnostics] client saw a native prompt trigger: %s (last input %s)", prompt:GetFullName(), UserInputService:GetLastInputType().Name))
end)

local focusAccumulator = 0
RunService.RenderStepped:Connect(function(dt)
	focusAccumulator += dt
	if focusAccumulator < 1 / 30 then
		return
	end
	focusAccumulator = 0
	for prompt in pairs(shownPrompts) do
		if not prompt.Parent then
			shownPrompts[prompt] = nil
		end
	end
	reticle.Visible = UserInputService.PreferredInput ~= Enum.PreferredInput.KeyboardAndMouse
		and next(shownPrompts) ~= nil
	if blocked() then
		reticle.Visible = false
		setFocus(nil)
	else
		setFocus(resolveFocus())
	end
end)

local function triggerFocused(slot: string)
	if blocked() or not focusedRoot or resolveFocus() ~= focusedRoot then
		return
	end
	local prompt = if slot == "Secondary" then focusedPrompts.Secondary else focusedPrompts.Primary
	if prompt and prompt.Parent and prompt.Enabled and shownPrompts[prompt] then
		-- 0.7.3.1 (M1): never activate the native prompt. The server ignores ProximityPrompt.Triggered
		-- and re-validates this request (slot, distance, line of sight, player state) before acting.
		RequestWorldInteractionRemote:FireServer(prompt, slot)
		promptScale.Scale = U.reduced and 1 or 0.94
		TweenService:Create(promptScale, FOCUS_TWEEN, { Scale = 1 }):Play()
	end
end

-- Input Action System context (keyboard / gamepad / touch) for interaction + sprint
local inputsFolder = ReplicatedStorage:FindFirstChild("Inputs")
if not inputsFolder then
	inputsFolder = Instance.new("Folder")
	inputsFolder.Name = "Inputs"
	inputsFolder.Parent = ReplicatedStorage
end
local oldContext = (inputsFolder :: Instance):FindFirstChild("SurvivalGameplay")
if oldContext then
	oldContext:Destroy()
end
local gameplayContext = Instance.new("InputContext")
gameplayContext.Name = "SurvivalGameplay"
gameplayContext.Priority = 100
gameplayContext.Sink = false

local touchButtons = screenGui
local function touchButton(name: string, text: string, pos: UDim2): ImageButton
	local b = Instance.new("ImageButton")
	b.Name = name
	b.Size = UDim2.fromOffset(64, 64)
	b.AnchorPoint = Vector2.new(0.5, 0.5)
	b.Position = pos
	b.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
	b.BackgroundTransparency = 0.35
	b.Visible = false
	b.Parent = touchButtons
	Instance.new("UICorner", b).CornerRadius = UDim.new(1, 0)
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = text
	t.TextColor3 = Color3.fromRGB(255, 226, 150)
	t.Font = Enum.Font.GothamBold
	t.TextSize = 14
	t.Parent = b
	return b
end
local touchInteract = touchButton("Interact", "USE", UDim2.new(1, -150, 1, -200))
local touchAlt = touchButton("InteractAlt", "LOCK", UDim2.new(1, -80, 1, -250))
local touchSprint = touchButton("Sprint", "RUN", UDim2.new(1, -220, 1, -140))

local function makeAction(name: string, bindings: { any }): InputAction
	local action = Instance.new("InputAction")
	action.Name = name
	action.Type = Enum.InputActionType.Bool
	for i, b in ipairs(bindings) do
		local binding = Instance.new("InputBinding")
		binding.Name = name .. "Binding" .. i
		if typeof(b) == "EnumItem" then
			binding.KeyCode = b
		else
			binding.UIButton = b
		end
		binding.Parent = action
	end
	action.Parent = gameplayContext
	return action
end
local interactAction = makeAction("Interact", { Enum.KeyCode.E, Enum.KeyCode.ButtonX, touchInteract })
local interactAltAction = makeAction("InteractAlt", { Enum.KeyCode.F, Enum.KeyCode.ButtonY, touchAlt })
local sprintAction = makeAction("Sprint", { Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3, touchSprint })
gameplayContext.Parent = inputsFolder

local function typingInTextBox(): boolean
	return UserInputService:GetFocusedTextBox() ~= nil
end
interactAction.Pressed:Connect(function()
	if not typingInTextBox() then
		triggerFocused("Primary")
	end
end)
interactAltAction.Pressed:Connect(function()
	if not typingInTextBox() then
		triggerFocused("Secondary")
	end
end)
local sprintHeld = false
sprintAction.StateChanged:Connect(function(state)
	local want = not blocked() and state == true and not typingInTextBox()
	if want ~= sprintHeld then
		sprintHeld = want
		RequestSprintStateRemote:FireServer(want)
	end
end)

UserInputService.TouchTapInWorld:Connect(function(position: Vector2, processedByUI: boolean)
	if not processedByUI then
		lastTapPosition = position
	end
end)
local function refreshTouchButtons()
	local touch = not blocked() and UserInputService.PreferredInput == Enum.PreferredInput.Touch
	touchSprint.Visible = touch
	touchInteract.Visible = touch and focusedPrompts.Primary ~= nil
	touchAlt.Visible = touch and focusedPrompts.Secondary ~= nil
end
RunService.Heartbeat:Connect(refreshTouchButtons)
local function formatTime(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	local mins = math.floor(s / 60)
	local rem = s % 60
	return string.format("%02d:%02d", mins, rem)
end

local shade, page = U.dialog(screenGui)
local header = U.box(page, 0, 0, 1, 1, U.ink)
local content = U.box(page, 0, 0, 1, 1, nil, "ScrollingFrame", "Records")
content.ScrollBarThickness = 4
content.ScrollBarImageColor3 = U.amber
content.ScrollingDirection = Enum.ScrollingDirection.Y
local clock = U.box(screenGui, 14, 10, 206, 56, U.ink)
clock.BackgroundTransparency = 0.1
U.box(clock, 0, 0, 4, 56, U.amber)
local date = U.label(clock, "", 15, 4, 103, 24, 17, U.paper, U.title)
local phase = U.label(clock, "", 15, 26, 108, 22, 15, U.amber, U.mono)
local timer = U.label(clock, "", 112, 4, 92, 46, 27, U.paper, U.mono)
local elapsed = U.bar(clock, 4, 53, 202, 3, 1, U.amber)
local hp = U.badge(screenGui, "", 14, 72, 140, U.rust)
hp.BackgroundColor3 = U.ink
hp.BackgroundTransparency = 0.12
local bag = U.box(screenGui, 0, 0, 202, 48, U.ink)
bag.AnchorPoint = Vector2.new(1, 0)
bag.Position = UDim2.new(1, -14, 0, 10)
U.stamp(bag, "pack", 8, 8, U.amber)
local capacity = U.label(bag, "", 48, 2, 154, 26, 16, U.paper, U.bold)
local slots = {}
for i = 1, 8 do
	slots[i] = U.box(bag, 48 + (i - 1) * 18, 32, 15, 5, U.line)
end
local trip = U.label(bag, "", 0, 52, 202, 56, 15, U.amber, U.bold, Enum.TextXAlignment.Center)
trip.TextWrapped = true
trip.BackgroundTransparency = 0.1
local open
local toggle = U.button(screenGui, "", 0, 0, 152, 46, function()
	if latestState and latestState.InventoryContext == "ShelterBase" then
		v.pack = false
	end
	open("Inventory")
end)
toggle.Name = "Dossier"
toggle.Position = UDim2.new(1, -90, 1, -36)
toggle.BackgroundColor3 = U.ink
U.stamp(toggle, "pack", 9, 7, U.amber)
local access = U.label(toggle, "[I]  DOSSIER", 49, 0, 100, 46, 16, U.paper, U.bold)
U.notification(screenGui)
local sound = Instance.new("Sound")
sound.SoundId = "rbxasset://sounds/electronicpingshort.wav"
sound.Volume = 0.18
sound.Parent = screenGui
local arrivals = {}
local function send(channel, action, data)
	if channel == "Restart" then
		Remotes.RequestRestart:FireServer()
		return
	end
	if channel == "Dev" then
		Remotes.RequestDevAction:FireServer(action)
		return
	end
	if channel == "DevCommand" then -- 0.7.5 dev mode; the server validates everything
		Remotes.RequestDevCommand:FireServer(action, data)
		return
	end
	local payload = data or {}
	payload.Action = action
	if action == "UpdateDraft" then
		v.changed = data.TargetSurvivorId .. data.Category
	end
	Remotes["Request" .. channel .. "Action"]:FireServer(payload)
end
local titles = {
	Inventory = "Supplies",
	Shelter = "Shelter works",
	People = "Survivors",
	Travel = "Expeditions",
	Dev = "Studio tools",
}
local pages = { "Inventory", "People", "Shelter", "Travel" }
local shortcuts = { B = "Inventory", R = "People", H = "Shelter", T = "Travel", F8 = "Dev" }
local function mandatory()
	if latestState.Phase == "DawnRation" and latestState.DawnRation.Active then
		return "Dawn"
	end
	if latestState.Phase == "MatchEnd" then
		return "End"
	end
end
local stamp
local function updateTimer()
	local s = latestState
	local seconds = s.PhaseTimeRemaining
	timer.Text = formatTime(seconds)
	timer.TextColor3 = seconds <= 10 and U.rust or s.Phase == "DayZero" and U.amber or U.paper
	local target = seconds / math.max(1, s.PhaseTotalDuration)
	if elapsed:GetAttribute("Time") ~= seconds then
		elapsed:SetAttribute("Time", seconds)
		U.tween(elapsed, { Size = UDim2.fromScale(math.clamp(target, 0, 1), 1) }, 0.38)
	end
	if stamp and stamp.Parent then
		stamp.Text = formatTime(seconds)
	end
	for _, run in s.Expedition.ActiveNpcRuns do
		local t = content:FindFirstChild("Run_" .. run.SurvivorId)
		if t then
			t.Text = run.DisplayName .. " returns in " .. run.TimeRemaining .. "s"
		end
	end
end
local function draw()
	if not v.page then
		return
	end
	local s = latestState
	local old = GuiService.SelectedObject
	local name = old and old.Name
	local keep = content.CanvasPosition
	local width = math.min(940, screenGui.AbsoluteSize.X - 22)
	local height = math.min(660, screenGui.AbsoluteSize.Y - 20)
	local narrow = width < 540 or height < 410
	local pad = narrow and 10 or 24
	local nav = not mandatory() and s.Phase ~= "DayZero" and v.page ~= "Dev"
	local top = (narrow and 66 or 84) + (nav and 50 or 0)
	page.Size = px(width, height)
	header:ClearAllChildren()
	content:ClearAllChildren()
	header.Size = px(width, top)
	U.box(header, 0, 0, width, 3, U.amber)
	local dawn = v.page == "Dawn"
	local title = dawn and ("Day %02d   /   Rations"):format(s.DayNumber)
		or v.page == "End" and s.Outcome
		or titles[v.page]
	U.label(
		header,
		dawn and "FIRST LIGHT    //    SHELTER" or ("FIELD LOG   /   DAY %02d"):format(s.DayNumber),
		pad,
		9,
		width - 140,
		20,
		14,
		U.amber,
		U.mono
	)
	U.label(
		header,
		title,
		pad,
		27,
		width - (narrow and 112 or 240),
		narrow and 34 or 45,
		narrow and 22 or 34,
		U.paper,
		U.title
	)
	if mandatory() then
		stamp = U.label(header, "", width - 101, 11, 94, 50, 26, U.amber, U.mono)
	else
		local motion = U.button(
			header,
			narrow and "≈" or U.reduced and "Motion: low" or "Motion: full",
			width - (narrow and 104 or 200),
			12,
			narrow and 44 or 120,
			44,
			function()
				U.reduced = not U.reduced
				draw()
			end
		)
		U.tooltip(motion, "Toggle motion")
		U.iconButton(header, "×", "Close", width - 54, 12, function()
			open(nil)
		end)
	end
	if nav then
		local bw = (width - 2 * pad - 12) / 4
		for i, k in pages do
			local titleText = narrow and ({ "Items", "People", "Rooms", "Trips" })[i]
				or ({ "[I]  Supplies", "[R]  People", "[H]  Shelter", "[T]  Travel" })[i]
			U.tab(header, titleText, pad + (i - 1) * (bw + 4), top - 49, bw, function()
				open(k)
			end, k == v.page)
		end
	end
	content.Position = px(pad, top + 10)
	content.Size = px(width - 2 * pad, height - top - 18)
	local h = render(content, width - 2 * pad - 8, s, v, draw, open, send, arrivals)
	content.CanvasSize = px(0, h + 8)
	content.CanvasPosition = keep
	table.clear(arrivals)
	updateTimer()
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = (name and page:FindFirstChild(name, true))
			or content:FindFirstChildWhichIsA("TextButton", true)
			or header:FindFirstChildWhichIsA("TextButton", true)
	end
end
local controls = require(localPlayer:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule")):GetControls()
local previousCursor, previousMouse, previousSelection, previousPrompts
local generation = 0
open = function(key)
	if not latestState then
		return
	end
	key = mandatory() or key
	if key == "Dev" and not latestState.IsDevAuthorized then
		return
	end
	if
		not mandatory()
		and key
		and key ~= "Dev"
		and (not latestState.Survivor.IsAlive or latestState.Phase == "DayZero" and key ~= "Inventory")
	then
		return
	end
	local was = v.page
	if was == key then
		return
	end
	if key == "Inventory" and not v.loadout then
		v.pack = false
	end
	v.loadout = nil
	generation += 1
	local ticket = generation
	v.page = key
	toggle.Visible = not key and latestState.Survivor.IsAlive
	if key then
		if not was then
			previousCursor = UserInputService.MouseIconEnabled
			previousMouse = UserInputService.MouseBehavior
			previousSelection = GuiService.SelectedObject
			previousPrompts = ProximityPromptService.Enabled
			ProximityPromptService.Enabled = false
			table.clear(shownPrompts)
			controls:Disable()
			gameplayContext.Enabled = false
			if sprintHeld then
				sprintHeld = false
				RequestSprintStateRemote:FireServer(false)
			end
			setFocus(nil)
			UserInputService.MouseIconEnabled = true
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end
		shade.Visible = true
		page.Position = UDim2.new(0.5, 0, 0.5, 14)
		U.tween(page, { Position = UDim2.fromScale(0.5, 0.5) })
		content.CanvasPosition = Vector2.zero
		draw()
	else
		ProximityPromptService.Enabled = previousPrompts
		controls:Enable()
		gameplayContext.Enabled = true
		GuiService.SelectedObject = previousSelection
		UserInputService.MouseIconEnabled = previousCursor
		UserInputService.MouseBehavior = previousMouse
		U.tween(page, { Position = UDim2.new(0.5, 0, 0.5, 18) }, 0.09)
		task.delay(U.reduced and 0 or 0.09, function()
			if generation == ticket then
				shade.Visible = false
				header:ClearAllChildren()
				content:ClearAllChildren()
			end
		end)
	end
end
shade.Activated:Connect(function()
	open(nil)
end)
-- I is also Roblox camera zoom. Claim it above the default camera context.
local actions = game:GetService("ContextActionService")
actions:BindActionAtPriority("DossierInventory", function(_, state)
	if typingInTextBox() or GuiService.MenuIsOpen then
		return Enum.ContextActionResult.Pass
	end
	if state == Enum.UserInputState.Begin then
		if v.page == "Inventory" then
			open(nil)
		else
			v.pack = false
			open("Inventory")
		end
	end
	return Enum.ContextActionResult.Sink
end, false, 4000, Enum.KeyCode.I)
UserInputService.InputBegan:Connect(function(input, processed)
	if not latestState or typingInTextBox() then
		return
	end
	local key = input.KeyCode.Name
	if v.page and (key == "ButtonB" or key == "Escape" or key == "Backspace") then
		open(nil)
		return
	end
	if processed then
		return
	end
	local target = shortcuts[key]
	if target == "Inventory" then
		v.pack = false
	end
	if key == "ButtonSelect" or key == "DPadUp" then
		target = "Inventory"
	end
	if target then
		if v.page == target then
			open(nil)
		else
			open(target)
		end
	end
end)
ContainerOpenedRemote.OnClientEvent:Connect(function()
	v.pack = false
	v.category = "All"
	open("Inventory")
end)
NotificationRemote.OnClientEvent:Connect(function(p)
	if typeof(p) == "table" then
		U.notify(p.Message, p.Level == "Warning" and U.rust or U.amber)
	end
end)

-- Ignore ticking vitals and countdowns when deciding whether to rebuild the open record.
local ignored =
	{ Stamina = true, IsExhausted = true, TimeRemaining = true, LastSprintTime = true, RecoveryCooldown = true }
local function differs(a, b)
	if a == b then
		return false
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return true
	end
	for k, value in a do
		if not ignored[k] and differs(value, b[k]) then
			return true
		end
	end
	for k in b do
		if a[k] == nil and not ignored[k] then
			return true
		end
	end
	return false
end
local fields = {
	"DawnRation",
	"Shelter",
	"Survivors",
	"Backpack",
	"Containers",
	"Reservations",
	"NearbyPlayers",
	"Production",
	"Trading",
	"Expedition",
}
local function refresh()
	local s = latestState
	local small = screenGui.AbsoluteSize.X < 480
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local away = s.InventoryContext == "Expedition"
	local zero = s.Phase == "DayZero"
	local life = s.Survivor
	local bp = s.Backpack
	clock.Visible = not mandatory()
	date.Text = zero and "DAY  00" or ("DAY  %02d"):format(s.DayNumber)
	phase.Text = zero and "MARKET" or away and "FIELD" or s.Phase:upper()
	hp.Visible = life.Health < 100 and clock.Visible
	hp.Text = life.IsAlive and ("HP  %d / %d"):format(life.Health, life.MaxHealth) or "DECEASED"
	bag.Visible = zero or away
	bag.Position = UDim2.new(1, -14, 0, small and 104 or 10)
	capacity.Text = ("PACK    %d / %d"):format(bp.UsedSlots, bp.Capacity)
	capacity.TextColor3 = bp.UsedSlots >= bp.Capacity and U.rust or U.paper
	for i, slot in slots do
		slot.BackgroundColor3 = i <= bp.UsedSlots and U.amber or U.line
	end
	trip.Visible = away
	if away then
		local names = {}
		for _, e in bp.Entries do
			table.insert(names, e.DisplayName .. " ×" .. e.Quantity)
		end
		trip.Text = (s.Phase == "Night" and "Return now" or s.Expedition.SiteName)
			.. "\n"
			.. table.concat(names, "  ·  ")
	end
	access.Text = touch and "DOSSIER"
		or UserInputService.PreferredInput == Enum.PreferredInput.Gamepad and "↑  FILES"
		or "[I] DOSSIER"
	toggle.Position = touch and UDim2.new(1, -90, 0, small and 76 or (away and 150 or 90)) or UDim2.new(1, -90, 1, -36)
	toggle.Visible = not v.page and life.IsAlive
	updateTimer()
end
screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	if latestState then
		refresh()
		draw()
	end
end)
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
	if latestState then
		refresh()
		draw()
	end
end)
StateSyncRemote.OnClientEvent:Connect(function(s)
	local old = latestState
	latestState = s
	local reset = not old
		or s.Phase == "DayZero" and (old.Phase ~= s.Phase or s.PhaseTimeRemaining > old.PhaseTimeRemaining + 1)
	if reset then
		table.clear(arrivals)
		v.crew = { [s.LocalSurvivorId] = true }
		v.person = s.LocalSurvivorId
		v.entry = nil
		v.pack = false
		v.changed = nil
		v.room = nil
		v.floor = "Ground"
		v.category = "All"
	end
	if old and not reset then
		for i, list in { s.Backpack.Entries, s.Containers[1] and s.Containers[1].Entries or {} } do
			local before = i == 1 and old.Backpack.Entries or old.Containers[1] and old.Containers[1].Entries or {}
			for _, e in list do
				local gained = e.Quantity
				for _, other in before do
					if other.EntryId == e.EntryId then
						gained -= other.Quantity
						break
					end
				end
				if gained > 0 then
					if v.page == "Inventory" then
						arrivals[e.EntryId] = true
					end
					if i == 1 then
						U.notify("+" .. gained .. "   " .. e.DisplayName, U.olive, e.ItemId)
					end
				end
			end
		end
	end
	if old and old.Phase == "DawnRation" and s.Phase == "Day" then
		sound:Play()
		U.notify("Rations recorded   /   Day " .. s.DayNumber, U.olive, "canned_beans")
	end
	local required = mandatory()
	if required and required ~= v.page then
		open(required)
	elseif
		not required
		and (
			reset
			or old.Phase ~= s.Phase
			or old.InventoryContext ~= s.InventoryContext
			or old.Survivor.IsAlive ~= s.Survivor.IsAlive
		)
	then
		open(nil)
	elseif v.page then
		for _, k in fields do
			if not old or differs(old[k], s[k]) then
				draw()
				break
			end
		end
	end
	refresh()
end)
-- 8. MOVEMENT FEEDBACK (0.7.2): restrained sprint FOV, contextual stamina meter, exhaustion hooks.
-- Presentation only — WalkSpeed and Stamina remain server-authoritative (GameManager + SurvivalLogic).
do
	local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
	local staminaCfg = Config.Stamina
	local BASE_FOV = workspace.CurrentCamera.FieldOfView
	local boost = staminaCfg.SprintFovBoost or 6
	local restoringUntil = 0

	local StaminaFeedbackHook = clientHooksFolder:FindFirstChild("StaminaFeedbackEvent")
	if not StaminaFeedbackHook then
		local ev = Instance.new("BindableEvent")
		ev.Name = "StaminaFeedbackEvent" -- Astra: ("SprintStart" | "SprintStop" | "Exhausted" | "Recovered", data)
		ev.Parent = clientHooksFolder
		StaminaFeedbackHook = ev
	end

	-- compact meter above the interaction prompt; fades out when stamina is full and idle
	local meter = Instance.new("Frame")
	meter.Name = "StaminaMeter"
	meter.AnchorPoint = Vector2.new(0.5, 1)
	meter.Position = UDim2.new(0.5, 0, 1, -170)
	meter.Size = UDim2.fromOffset(180, 5)
	meter.BackgroundColor3 = Color3.fromRGB(18, 20, 24)
	meter.BackgroundTransparency = 1
	meter.BorderSizePixel = 0
	meter.Parent = screenGui
	Instance.new("UICorner", meter).CornerRadius = UDim.new(1, 0)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(214, 206, 180)
	fill.BackgroundTransparency = 1
	fill.BorderSizePixel = 0
	fill.Parent = meter
	Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

	local wasSprinting, wasExhausted = false, false
	local visibleAlpha = 0
	local displayed = 1
	RunService.RenderStepped:Connect(function(dt)
		local character = localPlayer.Character
		local hum = character and character:FindFirstChildOfClass("Humanoid")
		local surv = latestState and latestState.Survivor
		if not hum or not surv then
			return
		end
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local vel = if root then root.AssemblyLinearVelocity else Vector3.zero
		local moving = Vector3.new(vel.X, 0, vel.Z).Magnitude > 2
		local sprinting = not blocked() and moving and hum.WalkSpeed >= staminaCfg.SprintSpeed - 0.05
		local camera = workspace.CurrentCamera
		if camera and sprinting ~= wasSprinting then
			if sprinting and os.clock() > restoringUntil then
				BASE_FOV = camera.FieldOfView
			elseif not sprinting then
				restoringUntil = os.clock() + 0.36
			end
			U.tween(camera, { FieldOfView = if sprinting and not U.reduced then BASE_FOV + boost else BASE_FOV }, 0.35)
			StaminaFeedbackHook:Fire(if sprinting then "SprintStart" else "SprintStop", { Stamina = surv.Stamina })
			wasSprinting = sprinting
		end
		if surv.IsExhausted ~= wasExhausted then
			wasExhausted = surv.IsExhausted
			StaminaFeedbackHook:Fire(if wasExhausted then "Exhausted" else "Recovered", { Stamina = surv.Stamina })
		end

		local maxS = math.max(1, surv.MaxStamina)
		if not sprinting and not surv.IsExhausted and surv.Stamina >= maxS and visibleAlpha < 0.01 then
			meter.Visible = false
			return
		end
		meter.Visible = not v.page
		local target = math.clamp(surv.Stamina / maxS, 0, 1)
		displayed += (target - displayed) * math.min(1, dt * 8)
		fill.Size = UDim2.fromScale(displayed, 1)
		fill.BackgroundColor3 = if surv.IsExhausted
			then Color3.fromRGB(200, 96, 82)
			elseif maxS < 100 then Color3.fromRGB(214, 170, 96)
			else Color3.fromRGB(214, 206, 180)
		local wantVisible = sprinting or surv.IsExhausted or surv.Stamina < maxS - 0.5
		visibleAlpha += ((if wantVisible then 1 else 0) - visibleAlpha) * math.min(
			1,
			dt * (if wantVisible then 10 else 2.5)
		)
		meter.BackgroundTransparency = 1 - visibleAlpha * 0.55
		fill.BackgroundTransparency = 1 - visibleAlpha * 0.9
	end)
end
