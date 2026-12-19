--!strict
--[[
	LobbyServer.server.luau (0.8.0)
	Lobby place server. Builds a plain hub with room pads, decides every queue and room with
	LobbyQueue, and teleports full or started rooms to a new reserved server of the Match place.
	The client only shows counters, the Start button and the countdown.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")

local Shared = ReplicatedStorage:WaitForChild("LobbyShared")
local LobbyConfig = require(Shared:WaitForChild("LobbyConfig"))
local LobbyQueue = require(Shared:WaitForChild("LobbyQueue"))

local state = LobbyQueue.New(LobbyConfig.Pads, LobbyConfig)

-- Remotes --------------------------------------------------------------------------------------
local remotes = Instance.new("Folder")
remotes.Name = "LobbyRemotes"
local requestStartRemote = Instance.new("RemoteEvent")
requestStartRemote.Name = "RequestStart"
requestStartRemote.Parent = remotes
local noticeRemote = Instance.new("RemoteEvent")
noticeRemote.Name = "Notice"
noticeRemote.Parent = remotes
remotes.Parent = ReplicatedStorage

local function notify(player: Player, message: string)
	noticeRemote:FireClient(player, message)
end

local function notifyUser(userId: number, message: string)
	local p = Players:GetPlayerByUserId(userId)
	if p then
		notify(p, message)
	end
end

-- Hub (plain placeholder geometry; art comes later) --------------------------------------------
local MODE_COLOR = {
	Solo = Color3.fromRGB(196, 150, 70),
	Duo = Color3.fromRGB(110, 140, 90),
	Squad = Color3.fromRGB(80, 120, 160),
}

local hub = Instance.new("Folder")
hub.Name = "LobbyHub"

local floor = Instance.new("Part")
floor.Name = "Floor"
floor.Anchored = true
floor.Size = Vector3.new(180, 2, 180)
floor.CFrame = CFrame.new(0, -1, 0)
floor.Material = Enum.Material.Concrete
floor.Color = Color3.fromRGB(70, 70, 74)
floor.Parent = hub

local spawn = Instance.new("SpawnLocation")
spawn.Name = "Spawn"
spawn.Anchored = true
spawn.Size = Vector3.new(16, 1, 16)
spawn.CFrame = CFrame.new(0, 0.5, 10)
spawn.Neutral = true
spawn.Duration = 0
spawn.Material = Enum.Material.SmoothPlastic
spawn.Color = Color3.fromRGB(120, 120, 120)
spawn.Parent = hub

-- Low walls so nobody walks off the hub.
for i, spec in ipairs({
	{ Vector3.new(180, 6, 2), Vector3.new(0, 3, -91) },
	{ Vector3.new(180, 6, 2), Vector3.new(0, 3, 91) },
	{ Vector3.new(2, 6, 180), Vector3.new(-91, 3, 0) },
	{ Vector3.new(2, 6, 180), Vector3.new(91, 3, 0) },
}) do
	local wall = Instance.new("Part")
	wall.Name = "Wall" .. i
	wall.Anchored = true
	wall.Size = spec[1]
	wall.CFrame = CFrame.new(spec[2])
	wall.Material = Enum.Material.Concrete
	wall.Color = Color3.fromRGB(55, 55, 58)
	wall.Parent = hub
end

local padsFolder = Instance.new("Folder")
padsFolder.Name = "LobbyPads"
padsFolder.Parent = hub

type PadView = { Part: BasePart, Title: TextLabel, Count: TextLabel, Status: TextLabel }
local padViews: { [string]: PadView } = {}

for _, spec in ipairs(LobbyConfig.Pads) do
	local part = Instance.new("Part")
	part.Name = spec.Id
	part.Anchored = true
	part.CanCollide = true
	part.Size = Vector3.new(LobbyConfig.PadSize, 0.4, LobbyConfig.PadSize)
	part.CFrame = CFrame.new(spec.X, 0.2, spec.Z)
	part.Material = Enum.Material.Neon
	part.Color = MODE_COLOR[spec.Mode] or Color3.new(1, 1, 1)
	part.Transparency = 0.35
	part:SetAttribute("PadId", spec.Id)
	part:SetAttribute("Mode", spec.Mode)
	part.Parent = padsFolder

	local gui = Instance.new("BillboardGui")
	gui.Name = "Counter"
	gui.Size = UDim2.fromOffset(220, 110)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 8, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 140
	gui.LightInfluence = 0
	gui.Adornee = part
	gui.Parent = part

	local function label(name: string, y: number, h: number, size: number): TextLabel
		local t = Instance.new("TextLabel")
		t.Name = name
		t.BackgroundTransparency = 1
		t.Position = UDim2.fromOffset(0, y)
		t.Size = UDim2.new(1, 0, 0, h)
		t.Font = Enum.Font.GothamBold
		t.TextSize = size
		t.TextColor3 = Color3.new(1, 1, 1)
		t.TextStrokeTransparency = 0.3
		t.Text = ""
		t.Parent = gui
		return t
	end
	local title = label("Title", 0, 32, 28)
	title.Text = string.upper(spec.Mode)
	padViews[spec.Id] = {
		Part = part,
		Title = title,
		Count = label("Count", 32, 44, 40),
		Status = label("Status", 76, 30, 20),
	}
end

hub.Parent = workspace

-- Display ----------------------------------------------------------------------------------------
local function refreshPad(padId: string)
	local d = LobbyQueue.Describe(state, padId)
	local view = padViews[padId]
	view.Count.Text = string.format("%d/%d", d.Count, d.Capacity)
	local status = ""
	if d.Status == "Countdown" and d.CountdownEndsAt then
		status = string.format("Starting in %d", math.max(0, math.ceil(d.CountdownEndsAt - os.clock())))
	elseif d.Status == "Launching" then
		status = "Teleporting..."
	elseif d.Count >= d.Capacity then
		status = "Full"
	elseif d.Count > 0 then
		status = "Waiting"
	end
	view.Status.Text = status
	-- Attributes the client reads for its own Start button and countdown.
	view.Part:SetAttribute("Count", d.Count)
	view.Part:SetAttribute("Capacity", d.Capacity)
	view.Part:SetAttribute("Status", d.Status)
	view.Part:SetAttribute("LeaderUserId", d.LeaderUserId)
	view.Part:SetAttribute(
		"CountdownEndsAt",
		if d.CountdownEndsAt then workspace:GetServerTimeNow() + (d.CountdownEndsAt - os.clock()) else 0
	)
	-- Which pad each member is queued on, for the client panel.
	for _, uid in ipairs(state.Pads[padId].Members) do
		local p = Players:GetPlayerByUserId(uid)
		if p then
			p:SetAttribute("LobbyPadId", padId)
		end
	end
end

local function refreshAll()
	for _, padId in ipairs(state.PadOrder) do
		refreshPad(padId)
	end
end

local function clearPlayerPadAttribute(userId: number)
	local p = Players:GetPlayerByUserId(userId)
	if p and state.PlayerPad[userId] == nil then
		p:SetAttribute("LobbyPadId", nil)
	end
end

-- Teleport ---------------------------------------------------------------------------------------
type Pending = { Options: TeleportOptions, PadId: string, Retries: number, GroupCallDone: boolean }
local pending: { [number]: Pending } = {}

local function teleportGroup(launch: LobbyQueue.Launch)
	local players: { Player } = {}
	for _, uid in ipairs(launch.Members) do
		local p = Players:GetPlayerByUserId(uid)
		if p then
			table.insert(players, p)
		end
	end
	if #players == 0 then
		LobbyQueue.LaunchFailed(state, launch.PadId)
		refreshPad(launch.PadId)
		return
	end

	local options = Instance.new("TeleportOptions")
	options.ReservedServerId = HttpService:GenerateGUID(false) -- a new GUID is a new reserved server
	-- Visible to the clients: nothing secret. The Match place checks mode, ticket and Members.
	options:SetTeleportData({ source = "lobby", mode = launch.Mode, ticket = HttpService:GenerateGUID(false) })
	for _, p in ipairs(players) do
		pending[p.UserId] = { Options = options, PadId = launch.PadId, Retries = 0, GroupCallDone = false }
	end

	local lastError = "unknown error"
	for attempt = 1, LobbyConfig.TeleportAttempts do
		local ok, err = pcall(function()
			return TeleportService:TeleportAsync(LobbyConfig.MatchPlaceId, players, options)
		end)
		if ok then
			print(string.format("[Lobby] %s room %s: teleport started for %d player(s) (attempt %d)", launch.Mode, launch.PadId, #players, attempt))
			for _, p in ipairs(players) do
				local pend = pending[p.UserId]
				if pend then
					pend.GroupCallDone = true
				end
			end
			return
		end
		lastError = tostring(err)
		warn(string.format("[Lobby] %s room %s: teleport attempt %d/%d failed: %s", launch.Mode, launch.PadId, attempt, LobbyConfig.TeleportAttempts, lastError))
		if attempt < LobbyConfig.TeleportAttempts then
			task.wait(LobbyConfig.TeleportRetryDelaySeconds * attempt)
		end
	end

	-- Every attempt failed: the room goes back to Open with the same members, and each is told.
	for _, p in ipairs(players) do
		pending[p.UserId] = nil
	end
	local back = LobbyQueue.LaunchFailed(state, launch.PadId)
	warn(string.format("[Lobby] %s room %s: teleport failed, %d player(s) returned to the room", launch.Mode, launch.PadId, #back))
	for _, uid in ipairs(back) do
		notifyUser(uid, "Could not start the match (teleport failed). You are still in the room: press Start to try again.")
	end
	refreshPad(launch.PadId)
end

-- A teleport can fail after TeleportAsync returned, one player at a time.
TeleportService.TeleportInitFailed:Connect(function(player: Player, result: Enum.TeleportResult, message: string)
	local pend = pending[player.UserId]
	if not pend or not pend.GroupCallDone then
		return -- the group call itself failed; teleportGroup handles it
	end
	warn(string.format("[Lobby] TeleportInitFailed for %s: %s %s", player.Name, tostring(result), message))
	local retryable = result ~= Enum.TeleportResult.Unauthorized and result ~= Enum.TeleportResult.GameNotFound
	if retryable and pend.Retries < LobbyConfig.TeleportInitFailedRetries then
		pend.Retries += 1
		task.delay(LobbyConfig.TeleportRetryDelaySeconds * pend.Retries, function()
			if pending[player.UserId] ~= pend or player.Parent ~= Players then
				return
			end
			-- Same options, same ReservedServerId: the player joins the rest of the room.
			local ok, err = pcall(function()
				return TeleportService:TeleportAsync(LobbyConfig.MatchPlaceId, { player }, pend.Options)
			end)
			if not ok then
				warn("[Lobby] retry failed for " .. player.Name .. ": " .. tostring(err))
			end
		end)
		return
	end
	pending[player.UserId] = nil
	local padId = LobbyQueue.ReleaseFromLaunch(state, player.UserId)
	clearPlayerPadAttribute(player.UserId)
	if padId then
		refreshPad(padId)
	end
	notify(player, "Could not join your group's match (teleport failed). You are back in the lobby: step on a room to queue again.")
end)

-- Requests ---------------------------------------------------------------------------------------
local lastRequest: { [Player]: number } = {}
requestStartRemote.OnServerEvent:Connect(function(player: Player)
	local now = os.clock()
	if lastRequest[player] and now - lastRequest[player] < LobbyConfig.RemoteRateLimitSeconds then
		return
	end
	lastRequest[player] = now
	local ok, reason = LobbyQueue.RequestStart(state, player.UserId, now)
	if not ok then
		notify(player, reason or "Cannot start.")
		return
	end
	print(string.format("[Lobby] %s started room %s early", player.Name, tostring(state.PlayerPad[player.UserId])))
	refreshAll()
end)

Players.PlayerRemoving:Connect(function(player: Player)
	lastRequest[player] = nil
	pending[player.UserId] = nil
	local padId = LobbyQueue.Leave(state, player.UserId, true)
	if padId then
		refreshPad(padId)
	end
end)

-- Pad detection (server polling of positions, not Touched) ---------------------------------------
local half = LobbyConfig.PadSize / 2
local function padUnder(position: Vector3): string?
	for _, spec in ipairs(LobbyConfig.Pads) do
		if math.abs(position.X - spec.X) <= half and math.abs(position.Z - spec.Z) <= half
			and position.Y >= 0 and position.Y <= LobbyConfig.PadHeightTolerance then
			return spec.Id
		end
	end
	return nil
end

local lastRefusal: { [Player]: number } = {}

local function poll()
	local now = os.clock()
	for _, player in ipairs(Players:GetPlayers()) do
		local uid = player.UserId
		local queued = state.PlayerPad[uid]
		if queued and state.Pads[queued].Status == "Launching" then
			continue
		end
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local humanoid = char and char:FindFirstChildOfClass("Humanoid")
		local under = if root and humanoid and humanoid.Health > 0 then padUnder(root.Position) else nil
		if queued and queued ~= under then
			local _, cancelled = LobbyQueue.Leave(state, uid)
			clearPlayerPadAttribute(uid)
			if cancelled then
				for _, m in ipairs(state.Pads[queued].Members) do
					notifyUser(m, player.DisplayName .. " left the room: countdown cancelled.")
				end
			end
			queued = nil
		end
		if under and queued == nil then
			local ok, reason = LobbyQueue.Join(state, under, uid, now)
			if not ok and (lastRefusal[player] == nil or now - lastRefusal[player] > 3) then
				lastRefusal[player] = now
				notify(player, reason or "Cannot join this room.")
			end
		end
	end

	for _, launch in ipairs(LobbyQueue.Step(state, now)) do
		print(string.format("[Lobby] %s room %s launching with %d player(s)", launch.Mode, launch.PadId, #launch.Members))
		task.spawn(teleportGroup, launch)
	end
	refreshAll()
end

refreshAll()
print(string.format("[Lobby] build 0.8.0 ready: %d pads, match place %d", #state.PadOrder, LobbyConfig.MatchPlaceId))

while true do
	task.wait(LobbyConfig.PollSeconds)
	local ok, err = pcall(poll)
	if not ok then
		warn("[Lobby] poll error: " .. tostring(err))
	end
end
