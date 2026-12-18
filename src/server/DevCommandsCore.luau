--!strict
--[[
	DevCommandsCore.luau (0.7.5 dev mode)
	Pure logic behind DevCommands: who may use the dev commands, clock speed, jumping to a day
	and phase through the normal clock, in-memory snapshots, and giving items or Energy within
	the normal limits. No Roblox services here, so Lune can test it. A testing tool only: when
	nobody uses it, nothing in the game changes.
]]

local Core = {}

-- Phase order inside one day (Day 0 has only DayZero).
Core.PhaseOrder = { "DawnRation", "Day", "Sunset", "Night" }

local function phaseIndex(phase: string): number?
	if phase == "DayZero" then
		return 0
	end
	return table.find(Core.PhaseOrder, phase)
end

-- Who may run a dev command.
--   isStudio: RunService:IsStudio()
--   authorized: GameManager's isAuthorizedDev(player); for a call without a player (the MCP
--     API, Studio command bar) pass nil: those are refused outside Studio.
function Core.CanUse(isStudio: boolean, config: any, authorized: boolean?): (boolean, string?)
	local dm = config.DevMode or {}
	if isStudio then
		if dm.EnabledInStudio == false then
			return false, "Dev mode is turned off in Config.DevMode.EnabledInStudio."
		end
		if authorized == false then
			return false, "Not an authorized developer."
		end
		return true, nil
	end
	if dm.AllowOutsideStudio ~= true then
		return false, "Dev mode only runs in Studio (Config.DevMode.AllowOutsideStudio is off)."
	end
	if authorized ~= true then
		return false, "Not an authorized developer."
	end
	return true, nil
end

function Core.ValidateTimeScale(scale: unknown, config: any): (boolean, string?)
	if typeof(scale) ~= "number" or scale ~= scale or scale == math.huge or scale == -math.huge then
		return false, "Speed must be a number."
	end
	local max = (config.DevMode and config.DevMode.MaxTimeScale) or 10
	if (scale :: number) < 0 or (scale :: number) > max then
		return false, string.format("Speed must be between 0 and %s.", tostring(max))
	end
	return true, nil
end

-- A comparable key for (day, phase); nil when the pair does not exist in a match.
function Core.TimelineKey(day: number, phase: string): number?
	local idx = phaseIndex(phase)
	if idx == nil then
		return nil
	end
	if (day == 0) ~= (phase == "DayZero") then
		return nil
	end
	return day * 10 + idx
end

function Core.ValidateTarget(matchState: any, day: unknown, phase: unknown, config: any): (boolean, string?)
	if typeof(day) ~= "number" or day ~= math.floor(day :: number) or (day :: number) < 0 then
		return false, "Day must be a whole number, 0 or more."
	end
	if typeof(phase) ~= "string" or phaseIndex(phase :: string) == nil then
		return false, "Phase must be DayZero, DawnRation, Day, Sunset or Night."
	end
	local target = Core.TimelineKey(day :: number, phase :: string)
	if target == nil then
		return false, "Day 0 has only the DayZero phase, and DayZero is only on Day 0."
	end
	if (day :: number) > matchState.TargetDays then
		return false, string.format("This match lasts %d days.", matchState.TargetDays)
	end
	if matchState.Phase == config.Phases.MatchEnd then
		return false, "The match has ended; restart first."
	end
	local current = Core.TimelineKey(matchState.DayNumber, matchState.Phase)
	if current == nil then
		return false, "The current phase is unknown."
	end
	if target < current then
		return false, "That moment is in the past; use Restart = true, or load a saved state."
	end
	return true, nil
end

export type RunResult = {
	Reached: boolean,
	Reason: string,
	SimulatedSeconds: number,
	Steps: number,
}

-- Runs the normal match clock forward until (day, phase) starts. `step(dt)` must be the same
-- function the server's Heartbeat uses (phase timers, dawn rations with their fallback,
-- production, consumption, NPC expeditions). Nothing is skipped: time just runs in big steps.
function Core.RunToTarget(matchState: any, day: number, phase: string, config: any, step: (number) -> ()): RunResult
	local dm = config.DevMode or {}
	local chunk = dm.GoToStepSeconds or 1
	local limit = dm.GoToMaxSimSeconds or 7200
	local target = Core.TimelineKey(day, phase) :: number
	local simulated, steps, stuck = 0, 0, 0
	local lastKey, lastRemaining = nil, nil
	while true do
		if matchState.Phase == config.Phases.MatchEnd then
			return { Reached = false, Reason = "The match ended on the way: " .. tostring(matchState.OutcomeReason), SimulatedSeconds = simulated, Steps = steps }
		end
		local key = Core.TimelineKey(matchState.DayNumber, matchState.Phase)
		if key == target then
			return { Reached = true, Reason = "Reached", SimulatedSeconds = simulated, Steps = steps }
		end
		if key == nil or key > target then
			return { Reached = false, Reason = "Passed the target (now Day " .. matchState.DayNumber .. " " .. matchState.Phase .. ")", SimulatedSeconds = simulated, Steps = steps }
		end
		if simulated >= limit then
			return { Reached = false, Reason = "Time limit reached (Config.DevMode.GoToMaxSimSeconds)", SimulatedSeconds = simulated, Steps = steps }
		end
		-- a phase that sits at zero without moving on (a dawn ration that cannot resolve) stops us
		if key == lastKey and matchState.PhaseTimeRemaining <= 0 and lastRemaining ~= nil and lastRemaining <= 0 then
			stuck += 1
			if stuck >= 3 then
				return { Reached = false, Reason = "Stuck in " .. matchState.Phase .. " (it does not resolve on its own)", SimulatedSeconds = simulated, Steps = steps }
			end
		else
			stuck = 0
		end
		lastKey, lastRemaining = key, matchState.PhaseTimeRemaining
		local dt = math.min(chunk, math.max(matchState.PhaseTimeRemaining, 0.01))
		step(dt)
		simulated += dt
		steps += 1
	end
end

-- Deep copy of plain data. `memo` maps already-copied tables to their copies, so tables shared
-- between the states stay shared in the copy. Non-table values (strings, numbers, Instances)
-- are kept as they are.
function Core.DeepCopy(value: any, memo: { [any]: any }): any
	if type(value) ~= "table" then
		return value
	end
	local done = memo[value]
	if done ~= nil then
		return done
	end
	local copy = {}
	memo[value] = copy
	for k, v in pairs(value) do
		copy[Core.DeepCopy(k, memo)] = Core.DeepCopy(v, memo)
	end
	local mt = getmetatable(value)
	if mt ~= nil and type(mt) == "table" then
		setmetatable(copy, mt)
	end
	return copy
end

-- Snapshot of every root state table (name -> table), copied together.
function Core.Capture(roots: { [string]: any }): { [string]: any }
	local memo = {}
	local snap = {}
	for name, root in pairs(roots) do
		snap[name] = Core.DeepCopy(root, memo)
	end
	return snap
end

-- Writes a snapshot back INTO the live root tables (other code keeps references to them).
-- The snapshot itself is not changed, so it can be loaded again.
function Core.Restore(roots: { [string]: any }, snap: { [string]: any }): (boolean, string?)
	for name in pairs(roots) do
		if type(snap[name]) ~= "table" then
			return false, "Snapshot has no " .. name
		end
	end
	local memo = {}
	for name, live in pairs(roots) do
		memo[snap[name]] = live
	end
	for name, live in pairs(roots) do
		local source = snap[name]
		for k in pairs(live) do
			live[k] = nil
		end
		for k, v in pairs(source) do
			live[Core.DeepCopy(k, memo)] = Core.DeepCopy(v, memo)
		end
	end
	return true, nil
end

-- Deterministic text of plain data (keys sorted), for comparing states.
function Core.Dump(value: any, seen: { [any]: boolean }?): string
	if type(value) ~= "table" then
		return tostring(value)
	end
	local s = seen or {}
	if s[value] then
		return "<cycle>"
	end
	s[value] = true
	local keys = {}
	for k in pairs(value) do
		table.insert(keys, k)
	end
	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)
	local parts = table.create(#keys)
	for _, k in ipairs(keys) do
		table.insert(parts, tostring(k) .. "=" .. Core.Dump(value[k], s))
	end
	s[value] = nil
	return "{" .. table.concat(parts, ",") .. "}"
end

-- Short fingerprint of every state (FNV-1a over Dump): equal fingerprints mean equal states.
function Core.Fingerprint(roots: { [string]: any }): string
	local text = Core.Dump(roots)
	local h = 2166136261
	for i = 1, #text do
		h = bit32.bxor(h, string.byte(text, i))
		h = (h * 16777619) % 4294967296
	end
	return string.format("%08x/%d", h, #text)
end

function Core.ValidateSlot(slot: unknown): (boolean, string?)
	if typeof(slot) ~= "string" or #(slot :: string) < 1 or #(slot :: string) > 32 then
		return false, "Slot name must be 1 to 32 characters."
	end
	if string.find(slot :: string, "[^%w_%- ]") then
		return false, "Slot name may use letters, digits, space, _ and -."
	end
	return true, nil
end

local function isPositiveInteger(n: unknown): boolean
	return typeof(n) == "number" and (n :: number) >= 1 and math.floor(n :: number) == n and n ~= math.huge
end

-- Gives `quantity` of an item into a backpack (`backpackKey`) or a container (`containerId`),
-- through the normal capacity and category checks. All or nothing.
function Core.GiveItem(
	InventoryLogic: any,
	inventoryState: any,
	catalog: any,
	config: any,
	target: { BackpackKey: string?, ContainerId: string? },
	itemId: unknown,
	quantity: unknown
): (boolean, string)
	if typeof(itemId) ~= "string" or catalog.Get(itemId) == nil then
		return false, "Unknown item: " .. tostring(itemId)
	end
	local max = (config.DevMode and config.DevMode.MaxGiveQuantity) or 50
	if not isPositiveInteger(quantity) or (quantity :: number) > max then
		return false, string.format("Quantity must be a whole number from 1 to %d.", max)
	end
	if target.ContainerId then
		if not inventoryState.Containers[target.ContainerId] then
			return false, "Unknown container: " .. target.ContainerId
		end
		return InventoryLogic.AddItemToContainer(inventoryState, target.ContainerId, itemId, quantity, catalog)
	elseif target.BackpackKey then
		if not inventoryState.PlayerBackpacks[target.BackpackKey] then
			return false, "No backpack for player " .. target.BackpackKey
		end
		return InventoryLogic.AddItemToBackpack(inventoryState, target.BackpackKey, itemId, quantity, catalog)
	end
	return false, "Give to a backpack or a container."
end

-- Adds Energy to a survivor's remaining Energy, never above today's maximum.
function Core.GiveEnergy(rec: any, amount: unknown, config: any): (boolean, string, number)
	if not rec then
		return false, "Unknown survivor.", 0
	end
	local max = (config.DevMode and config.DevMode.MaxGiveEnergy) or 10
	if not isPositiveInteger(amount) or (amount :: number) > max then
		return false, string.format("Energy must be a whole number from 1 to %d.", max), 0
	end
	if not rec.Survival.IsAlive then
		return false, rec.DisplayName .. " is dead.", 0
	end
	local before = rec.RemainingEnergy
	rec.RemainingEnergy = math.min(rec.MaxEnergy, before + (amount :: number))
	local added = rec.RemainingEnergy - before
	if added == 0 then
		return false, string.format("%s already has full Energy (%d/%d).", rec.DisplayName, rec.RemainingEnergy, rec.MaxEnergy), 0
	end
	return true, string.format("%s Energy %d -> %d (max %d).", rec.DisplayName, before, rec.RemainingEnergy, rec.MaxEnergy), added
end

return Core
