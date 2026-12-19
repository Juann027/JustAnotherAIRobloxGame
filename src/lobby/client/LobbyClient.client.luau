--!strict
--[[
	LobbyClient.client.luau (0.8.0)
	Shows the local player's room (mode, counter, countdown) and a Start button for the first
	player in a room. Decides nothing: the lobby server owns every queue and room.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("LobbyRemotes")
local requestStart = remotes:WaitForChild("RequestStart") :: RemoteEvent
local notice = remotes:WaitForChild("Notice") :: RemoteEvent
local pads = workspace:WaitForChild("LobbyHub"):WaitForChild("LobbyPads")

local gui = Instance.new("ScreenGui")
gui.Name = "LobbyUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false

local panel = Instance.new("Frame")
panel.Name = "RoomPanel"
panel.AnchorPoint = Vector2.new(0.5, 1)
panel.Position = UDim2.new(0.5, 0, 1, -24)
panel.Size = UDim2.fromOffset(320, 104)
panel.BackgroundColor3 = Color3.fromRGB(28, 26, 24)
panel.BackgroundTransparency = 0.15
panel.Visible = false
panel.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 8)
corner.Parent = panel

local roomLabel = Instance.new("TextLabel")
roomLabel.Name = "Room"
roomLabel.BackgroundTransparency = 1
roomLabel.Position = UDim2.fromOffset(12, 8)
roomLabel.Size = UDim2.new(1, -24, 0, 40)
roomLabel.Font = Enum.Font.GothamBold
roomLabel.TextSize = 20
roomLabel.TextColor3 = Color3.fromRGB(235, 225, 205)
roomLabel.TextXAlignment = Enum.TextXAlignment.Left
roomLabel.TextWrapped = true
roomLabel.Parent = panel

local startButton = Instance.new("TextButton")
startButton.Name = "Start"
startButton.AnchorPoint = Vector2.new(0.5, 1)
startButton.Position = UDim2.new(0.5, 0, 1, -10)
startButton.Size = UDim2.fromOffset(180, 44)
startButton.BackgroundColor3 = Color3.fromRGB(196, 150, 70)
startButton.Font = Enum.Font.GothamBold
startButton.TextSize = 22
startButton.TextColor3 = Color3.fromRGB(28, 26, 24)
startButton.Text = "Start"
startButton.Visible = false
startButton.Parent = panel
local bc = Instance.new("UICorner")
bc.CornerRadius = UDim.new(0, 8)
bc.Parent = startButton

local toast = Instance.new("TextLabel")
toast.Name = "Notice"
toast.AnchorPoint = Vector2.new(0.5, 0)
toast.Position = UDim2.new(0.5, 0, 0, 16)
toast.Size = UDim2.fromOffset(520, 48)
toast.BackgroundColor3 = Color3.fromRGB(28, 26, 24)
toast.BackgroundTransparency = 0.15
toast.Font = Enum.Font.Gotham
toast.TextSize = 18
toast.TextColor3 = Color3.fromRGB(235, 225, 205)
toast.TextWrapped = true
toast.Visible = false
toast.Parent = gui
local tc = Instance.new("UICorner")
tc.CornerRadius = UDim.new(0, 8)
tc.Parent = toast

gui.Parent = player:WaitForChild("PlayerGui")

startButton.Activated:Connect(function()
	requestStart:FireServer()
end)

local toastToken = 0
notice.OnClientEvent:Connect(function(message: unknown)
	if typeof(message) ~= "string" then
		return
	end
	toastToken += 1
	local mine = toastToken
	toast.Text = message
	toast.Visible = true
	task.delay(5, function()
		if toastToken == mine then
			toast.Visible = false
		end
	end)
end)

RunService.RenderStepped:Connect(function()
	local padId = player:GetAttribute("LobbyPadId")
	local pad = if typeof(padId) == "string" then pads:FindFirstChild(padId) else nil
	if not pad then
		panel.Visible = false
		return
	end
	local mode = pad:GetAttribute("Mode") or "?"
	local count = pad:GetAttribute("Count") or 0
	local capacity = pad:GetAttribute("Capacity") or 0
	local status = pad:GetAttribute("Status")
	local leader = pad:GetAttribute("LeaderUserId")
	local line = string.format("%s room  %d/%d", tostring(mode), count, capacity)
	if status == "Countdown" then
		local endsAt = pad:GetAttribute("CountdownEndsAt") or 0
		line ..= string.format("  ·  starting in %d", math.max(0, math.ceil(endsAt - workspace:GetServerTimeNow())))
	elseif status == "Launching" then
		line ..= "  ·  teleporting..."
	elseif leader == player.UserId then
		line ..= "  ·  you lead this room"
	else
		line ..= "  ·  waiting for the leader"
	end
	roomLabel.Text = line
	startButton.Visible = status == "Open" and leader == player.UserId and count >= 1
	panel.Visible = true
end)
