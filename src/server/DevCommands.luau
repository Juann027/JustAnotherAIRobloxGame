--!strict
--[[
	DevCommands.luau (0.7.5 dev mode, docs/DEV_MODE.md)
	Server API to test any moment of any day without waiting for timers or restarting:
	pause / speed of the match clock, jump to a day and phase through the normal clock,
	in-memory save and load of the whole match, and giving items or Energy within the normal limits.

	Who calls it:
	- GameManager requires it and calls Bind(ctx) with its state and helpers.
	- The Dossier Dev page fires the RequestDevCommand remote (validated here, server side).
	- An AI or the owner from Studio (MCP execute_luau on the Server, or the command bar):
	      local Dev = require(game.ServerScriptService.Server.DevCommands)
	      print(Dev.GoTo(3, "Night"))
	  A require from that context can get its own copy of this module; the copy is not bound and
	  forwards every call to the bound copy through the `Bridge` BindableFunction.

	Every call returns (ok: boolean, message: string, data: any?) and is printed to Output
	with the "[DevMode]" prefix. Studio only by default (Config.DevMode).
]]

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Core = require(script.Parent:WaitForChild("DevCommandsCore"))

local DevCommands = {}

local ctx: any = nil
local timeScale = 1
local resumeScale = 1
local snapshots: { [string]: any } = {}

local function log(who: string, command: string, ok: boolean, message: string)
	print(string.format("[DevMode] %s %s%s: %s", who, command, if ok then "" else " REFUSED", message))
end

local function whoOf(player: Player?): string
	return if player then player.Name else "API"
end

local function countSaves(): number
	local n = 0
	for _ in pairs(snapshots) do
		n += 1
	end
	return n
end

local function status()
	local m = ctx.matchState
	local saves = {}
	for slot, s in pairs(snapshots) do
		table.insert(saves, { Slot = slot, Day = s.Day, Phase = s.Phase, SavedAt = s.SavedAt })
	end
	table.sort(saves, function(a, b)
		return a.Slot < b.Slot
	end)
	return {
		TimeScale = timeScale,
		Paused = timeScale == 0,
		DevFastMode = m.DevFastMode,
		Day = m.DayNumber,
		Phase = m.Phase,
		PhaseTimeRemaining = m.PhaseTimeRemaining,
		Saves = saves,
	}
end

local function setScale(scale: number): (boolean, string)
	timeScale = scale
	if scale > 0 then
		resumeScale = scale
	end
	ctx.broadcast()
	return true, if scale == 0 then "Clock paused." else string.format("Clock speed %sx.", tostring(scale))
end

-- Each handler: (args, player?) -> (ok, message, data?)
local handlers: { [string]: (any, Player?) -> (boolean, string, any?) } = {}

handlers.Status = function()
	local s = status()
	return true, string.format("Day %d %s, %.1fs left, speed %sx", s.Day, s.Phase, s.PhaseTimeRemaining, tostring(s.TimeScale)), s
end

-- Read only: a hash of every match state, to check that a load gave back the saved state.
handlers.Fingerprint = function()
	local fp = Core.Fingerprint(ctx.roots)
	return true, fp, fp
end

handlers.Pause = function()
	if timeScale == 0 then
		return true, "Clock already paused."
	end
	return setScale(0)
end

handlers.Resume = function()
	return setScale(if resumeScale > 0 then resumeScale else 1)
end

handlers.SetTimeScale = function(args)
	local ok, reason = Core.ValidateTimeScale(args.Scale, Config)
	if not ok then
		return false, reason :: string
	end
	return setScale(args.Scale)
end

handlers.GoTo = function(args)
	local m = ctx.matchState
	if args.Restart == true then
		ctx.restart()
	end
	local ok, reason = Core.ValidateTarget(m, args.Day, args.Phase, Config)
	if not ok then
		return false, reason :: string
	end
	local startedAt = os.clock()
	local fromText = string.format("Day %d %s", m.DayNumber, m.Phase)
	local result = Core.RunToTarget(m, args.Day, args.Phase, Config, ctx.advanceClock)
	ctx.broadcast()
	local msg = string.format(
		"%s -> Day %d %s: %s (%d s of match time in %d steps, %.2f s real)",
		fromText,
		m.DayNumber,
		m.Phase,
		result.Reason,
		math.floor(result.SimulatedSeconds),
		result.Steps,
		os.clock() - startedAt
	)
	return result.Reached, msg, result
end

handlers.SaveState = function(args)
	local ok, reason = Core.ValidateSlot(args.Slot)
	if not ok then
		return false, reason :: string
	end
	local max = Config.DevMode.MaxSnapshots or 8
	if snapshots[args.Slot] == nil and countSaves() >= max then
		return false, string.format("%d slots in use (Config.DevMode.MaxSnapshots); delete one first.", max)
	end
	local m = ctx.matchState
	snapshots[args.Slot] = {
		State = Core.Capture(ctx.roots),
		World = ctx.captureWorld(),
		Day = m.DayNumber,
		Phase = m.Phase,
		SavedAt = os.date("!%H:%M:%S"),
	}
	return true, string.format("Saved '%s' (Day %d %s, %.1fs left).", args.Slot, m.DayNumber, m.Phase, m.PhaseTimeRemaining)
end

handlers.LoadState = function(args)
	local s = snapshots[args.Slot]
	if typeof(args.Slot) ~= "string" or s == nil then
		return false, "No saved state named " .. tostring(args.Slot)
	end
	local ok, reason = ctx.canLoad(s.State)
	if not ok then
		return false, reason
	end
	local restored, why = Core.Restore(ctx.roots, s.State)
	if not restored then
		return false, why :: string
	end
	ctx.applyLoadedWorld(s.World)
	local m = ctx.matchState
	return true, string.format("Loaded '%s' (Day %d %s, %.1fs left).", args.Slot, m.DayNumber, m.Phase, m.PhaseTimeRemaining)
end

handlers.DeleteState = function(args)
	if typeof(args.Slot) ~= "string" or snapshots[args.Slot] == nil then
		return false, "No saved state named " .. tostring(args.Slot)
	end
	snapshots[args.Slot] = nil
	return true, "Deleted '" .. args.Slot .. "'."
end

handlers.ListStates = function()
	local list = status().Saves
	local names = {}
	for _, s in ipairs(list) do
		table.insert(names, string.format("%s (Day %d %s)", s.Slot, s.Day, s.Phase))
	end
	return true, if #names > 0 then table.concat(names, ", ") else "No saved states.", list
end

-- Args: ItemId, Quantity, and one target: ContainerId, UserId (that player's backpack);
-- from the Dev page with no target, the caller's backpack.
handlers.GiveItem = function(args, player)
	local target = {}
	if typeof(args.ContainerId) == "string" then
		target.ContainerId = args.ContainerId
	elseif typeof(args.UserId) == "number" then
		target.BackpackKey = tostring(args.UserId)
	elseif player then
		target.BackpackKey = tostring(player.UserId)
	else
		return false, "Give to ContainerId or UserId."
	end
	local ok, msg = Core.GiveItem(ctx.InventoryLogic, ctx.inventoryState, ctx.ItemCatalog, Config, target, args.ItemId, args.Quantity)
	if ok then
		ctx.broadcast()
	end
	return ok, msg
end

-- Args: Amount, and SurvivorId or UserId; from the Dev page with neither, the caller.
handlers.GiveEnergy = function(args, player)
	local reg = ctx.survivorRegistry
	local rec
	if typeof(args.SurvivorId) == "string" then
		rec = ctx.SurvivorRegistry.Get(reg, args.SurvivorId)
	elseif typeof(args.UserId) == "number" then
		rec = ctx.SurvivorRegistry.GetByUserId(reg, args.UserId)
	elseif player then
		rec = ctx.SurvivorRegistry.GetByUserId(reg, player.UserId)
	end
	local ok, msg = Core.GiveEnergy(rec, args.Amount, Config)
	if ok then
		ctx.broadcast()
	end
	return ok, msg
end

local function describe(args: any): string
	if type(args) ~= "table" then
		return ""
	end
	local parts = {}
	for k, v in pairs(args) do
		table.insert(parts, tostring(k) .. "=" .. tostring(v))
	end
	table.sort(parts)
	return if #parts > 0 then " {" .. table.concat(parts, ", ") .. "}" else ""
end

local function run(command: unknown, args: unknown, player: Player?): (boolean, string, any?)
	local name = if typeof(command) == "string" then command else "?"
	local label = name .. describe(args)
	local authorized = if player then ctx.isAuthorizedDev(player) else nil
	local allowed, reason = Core.CanUse(RunService:IsStudio(), Config, authorized)
	if not allowed then
		log(whoOf(player), label, false, reason :: string)
		return false, reason :: string
	end
	local handler = handlers[name]
	if not handler then
		log(whoOf(player), label, false, "unknown command")
		return false, "Unknown dev command: " .. name
	end
	if args ~= nil and type(args) ~= "table" then
		log(whoOf(player), label, false, "arguments must be a table")
		return false, "Arguments must be a table."
	end
	local ok, msg, data = handler((args or {}) :: any, player)
	log(whoOf(player), label, ok, msg)
	if ok and player and name ~= "Status" and name ~= "ListStates" and name ~= "Fingerprint" then
		ctx.notifyAll("[Dev] " .. player.Name .. ": " .. msg)
	end
	return ok, msg, data
end

-- Called once by GameManager.
function DevCommands.Bind(context: any)
	ctx = context
	local bridge = script:FindFirstChild("Bridge")
	if not bridge then
		bridge = Instance.new("BindableFunction")
		bridge.Name = "Bridge"
		bridge.Parent = script
	end
	;(bridge :: BindableFunction).OnInvoke = function(command, args)
		return run(command, args, nil)
	end
	context.remote.OnServerEvent:Connect(function(player: Player, command: unknown, args: unknown)
		if not context.checkRateLimit(player, "DevCommand") then
			return
		end
		local ok, msg = run(command, args, player)
		if not ok then
			context.notifyPlayer(player, msg, "Warning")
		end
	end)
end

function DevCommands.GetTimeScale(): number
	return timeScale
end

-- Public API (server, MCP, command bar). Unbound copies forward to the bound one.
function DevCommands.Run(command: string, args: any?): (boolean, string, any?)
	if ctx then
		return run(command, args, nil)
	end
	local bridge = script:FindFirstChild("Bridge")
	if not bridge then
		return false, "DevCommands is not bound yet (is the game running?)"
	end
	return (bridge :: BindableFunction):Invoke(command, args)
end

function DevCommands.Status()
	return DevCommands.Run("Status")
end
function DevCommands.Fingerprint()
	return DevCommands.Run("Fingerprint")
end
function DevCommands.Pause()
	return DevCommands.Run("Pause")
end
function DevCommands.Resume()
	return DevCommands.Run("Resume")
end
function DevCommands.SetSpeed(scale: number)
	return DevCommands.Run("SetTimeScale", { Scale = scale })
end
function DevCommands.GoTo(day: number, phase: string, restart: boolean?)
	return DevCommands.Run("GoTo", { Day = day, Phase = phase, Restart = restart })
end
function DevCommands.Save(slot: string)
	return DevCommands.Run("SaveState", { Slot = slot })
end
function DevCommands.Load(slot: string)
	return DevCommands.Run("LoadState", { Slot = slot })
end
function DevCommands.Delete(slot: string)
	return DevCommands.Run("DeleteState", { Slot = slot })
end
function DevCommands.ListSaves()
	return DevCommands.Run("ListStates")
end
-- target: a container id ("base_storage") or a player's UserId (their backpack)
function DevCommands.GiveItem(target: string | number, itemId: string, quantity: number)
	local args: any = { ItemId = itemId, Quantity = quantity }
	if typeof(target) == "number" then
		args.UserId = target
	else
		args.ContainerId = target
	end
	return DevCommands.Run("GiveItem", args)
end
-- who: a SurvivorId ("human_<UserId>", "npc_...") or a player's UserId
function DevCommands.GiveEnergy(who: string | number, amount: number)
	local args: any = { Amount = amount }
	if typeof(who) == "number" then
		args.UserId = who
	else
		args.SurvivorId = who
	end
	return DevCommands.Run("GiveEnergy", args)
end

return DevCommands
