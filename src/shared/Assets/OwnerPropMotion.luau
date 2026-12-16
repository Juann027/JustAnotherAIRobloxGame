--!strict
--[[
	OwnerPropMotion.luau (0.7.4a)
	Hinge and analog-clock animation for the owner's models, ported from the owner's own
	assets/source/owner/Survival_Horror_Assets_Roblox/Scripts/PropHinges.lua and AnalogProps.lua.

	Same marker rules and maths as the originals, with one deliberate difference: no
	ProximityPrompt and no prompt-trigger handler is ever created here. The originals give every door,
	lid and VCR its own native prompt, which bypasses the game's focus + server-validated input path
	(INC-2026-12-15-09). Gameplay code decides when something opens and calls ctrl.set(...).

	Hinges(root)  -> { Names: {string}, set(name, open), toggle(name), isOpen(name) }
	  * <Part>_Hinge (or <Part>_Hinge_Open): hinge point, longest side = axis
	  * <Part>_HingeDir: which way the part moves
	  * parts named "<Part>_..." follow their hinge (handles follow doors, lid handles follow lids)
	Clock(root)   -> { stop() } hands follow Lighting.ClockTime (in-game time), client side only
]]

local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

local OwnerPropMotion = {}

local ANGLES = { Door = 100, Lid = 105, Latch = 85, Handle = 90 }
local TWEEN = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)

local function openAngle(name: string): number
	if string.find(name, "Handle$") then
		return ANGLES.Handle
	end
	for key, deg in pairs(ANGLES) do
		if string.find(name, key) then
			return deg
		end
	end
	return 90
end

local function longestAxis(marker: BasePart): Vector3
	local s, cf = marker.Size, marker.CFrame
	if s.X >= s.Y and s.X >= s.Z then
		return cf.RightVector
	end
	if s.Y >= s.Z then
		return cf.UpVector
	end
	return cf.LookVector
end

local function rotation(pos: Vector3, axis: Vector3, angle: number): CFrame
	return CFrame.new(pos) * CFrame.fromAxisAngle(axis, angle) * CFrame.new(-pos)
end

local function hide(p: BasePart?)
	if p then
		p.Transparency = 1
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
	end
end

local function endsWith(s: string, suffix: string): boolean
	return string.sub(s, -#suffix) == suffix
end

local function findSuffix(root: Instance, suffix: string): BasePart?
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") and endsWith(d.Name, suffix) then
			return d
		end
	end
	return nil
end

export type HingeController = {
	Names: { string },
	set: (name: string, open: boolean) -> (),
	toggle: (name: string) -> (),
	isOpen: (name: string) -> boolean,
}

function OwnerPropMotion.Hinges(root: Instance): HingeController
	local parts: { BasePart } = {}
	local byName: { [string]: BasePart } = {}
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(parts, d)
			byName[d.Name] = d
		end
	end
	local rest: { [BasePart]: CFrame } = {}
	for _, p in ipairs(parts) do
		rest[p] = p.CFrame
		p.Anchored = true
	end

	type Hinge = { name: string, pos: Vector3, axis: Vector3, target: number, isOpen: boolean, value: NumberValue, followers: { BasePart } }
	local hinges: { [string]: Hinge } = {}
	for _, marker in ipairs(parts) do
		if string.find(marker.Name, "_Hinge", 1, true) then
			hide(marker)
		end
		local partName = string.match(marker.Name, "^(.-)_Hinge_Open$") or string.match(marker.Name, "^(.-)_Hinge$")
		local part = partName and byName[partName]
		local dirMarker = partName and byName[partName .. "_HingeDir"]
		if partName and part and dirMarker then
			hide(dirMarker)
			local pos, axis = marker.Position, longestAxis(marker)
			local c = part.Position
			local step = (rotation(pos, axis, 0.01) * CFrame.new(c)).Position - c
			local sign = if step:Dot(dirMarker.Position - c) > 0 then 1 else -1
			hinges[partName] = {
				name = partName,
				pos = pos,
				axis = axis,
				target = sign * math.rad(openAngle(partName)),
				isOpen = false,
				value = Instance.new("NumberValue"),
				followers = {},
			}
		end
	end

	local chains: { [BasePart]: { Hinge } } = {}
	for _, p in ipairs(parts) do
		local chain = {}
		for hName, h in pairs(hinges) do
			if p.Name == hName or string.sub(p.Name, 1, #hName + 1) == hName .. "_" then
				table.insert(chain, h)
				table.insert(h.followers, p)
			end
		end
		table.sort(chain, function(x, y)
			return #x.name > #y.name
		end)
		chains[p] = chain
	end

	local function refresh(h: Hinge)
		for _, p in ipairs(h.followers) do
			local cf = rest[p]
			for _, hh in ipairs(chains[p]) do
				cf = rotation(hh.pos, hh.axis, hh.value.Value) * cf
			end
			p.CFrame = cf
		end
	end

	local names = {}
	for name, h in pairs(hinges) do
		table.insert(names, name)
		h.value.Changed:Connect(function()
			refresh(h)
		end)
	end
	table.sort(names)

	local ctrl = {} :: HingeController
	ctrl.Names = names
	function ctrl.set(name: string, open: boolean)
		local h = hinges[name]
		if not h or h.isOpen == open then
			return
		end
		h.isOpen = open
		TweenService:Create(h.value, TWEEN, { Value = if open then h.target else 0 }):Play()
	end
	function ctrl.toggle(name: string)
		local h = hinges[name]
		if h then
			ctrl.set(name, not h.isOpen)
		end
	end
	function ctrl.isOpen(name: string): boolean
		local h = hinges[name]
		return h ~= nil and h.isOpen
	end
	return ctrl
end

function OwnerPropMotion.Clock(root: Instance): { stop: () -> () }?
	local pivotM = findSuffix(root, "Clock_Pivot")
	local m12 = findSuffix(root, "_Mark12")
	local m3 = findSuffix(root, "_Mark3")
	if not (pivotM and m12 and m3) then
		return nil
	end
	local pivot = pivotM.Position
	local u12 = (m12.Position - pivot).Unit
	local u3 = (m3.Position - pivot).Unit
	local axis = u12:Cross(u3).Unit
	hide(pivotM)
	hide(m12)
	hide(m3)
	local hands = {}
	for _, key in ipairs({ "Hour", "Minute", "Second" }) do
		local p = findSuffix(root, "_Hand_" .. key)
		if p then
			local d = p.Position - pivot
			d = d - axis * d:Dot(axis)
			hands[key] = { part = p, rest = p.CFrame, a0 = math.atan2(d:Dot(u3), d:Dot(u12)) }
		end
	end
	local conn = RunService.Heartbeat:Connect(function()
		local s = Lighting.ClockTime * 3600
		local angles = {
			Hour = (s % 43200) / 43200 * 2 * math.pi,
			Minute = (s % 3600) / 3600 * 2 * math.pi,
			Second = math.floor(s % 60) / 60 * 2 * math.pi,
		}
		for key, h in pairs(hands) do
			h.part.CFrame = rotation(pivot, axis, angles[key] - h.a0) * h.rest
		end
	end)
	return {
		stop = function()
			conn:Disconnect()
		end,
	}
end

return OwnerPropMotion
