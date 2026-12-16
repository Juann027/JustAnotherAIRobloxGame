--[[
	PropHinges (ModuleScript) — opens/closes the doors, lids, latches and
	carry handles of the Survival_Horror_Assets props.

	How it finds the moving parts
	  Every moving part has two small marker meshes:
	    <PartName>_Hinge  (or <PartName>_Hinge_Open if it is modelled open, like the nails box lid)
	      * position     = hinge point
	      * longest side = rotation axis
	    <PartName>_HingeDir  tiny cube showing which way the part moves (opens, or closes if _Open)
	  Parts follow a moving part by name: "..._Door_L_Handle" follows "..._Door_L",
	  "..._Lid_Handle" follows "..._Lid". So it works even if the importer flattens
	  the hierarchy. Markers are hidden at runtime.

	Usage (Script in ServerScriptService):
		local PropHinges = require(game.ServerScriptService.PropHinges)
		PropHinges.setup(workspace.A05_08_Wardrobe)          -- one prop
		-- or every prop in a folder:
		for _, prop in ipairs(workspace.Props:GetChildren()) do PropHinges.setup(prop) end

	Each moving part gets a ProximityPrompt. From code:
		local ctrl = PropHinges.setup(model)
		ctrl.toggle("A05_08_Wardrobe_Door_L")   -- or ctrl.set(name, true/false)
]]

local TweenService = game:GetService("TweenService")

local PropHinges = {}

-- opening angle (degrees) by part type
local ANGLES = { Door = 100, Lid = 105, Latch = 85, Handle = 90 }
local TWEEN = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)

local function openAngle(name)
	if string.find(name, "Handle$") then return ANGLES.Handle end
	for key, deg in pairs(ANGLES) do
		if string.find(name, key) then return deg end
	end
	return 90
end

local function startsWith(s, prefix)
	return string.sub(s, 1, #prefix) == prefix
end

local function longestAxis(marker)
	local s, cf = marker.Size, marker.CFrame
	if s.X >= s.Y and s.X >= s.Z then return cf.RightVector end
	if s.Y >= s.Z then return cf.UpVector end
	return cf.LookVector
end

local function rotation(pos, axis, angle)
	return CFrame.new(pos) * CFrame.fromAxisAngle(axis, angle) * CFrame.new(-pos)
end

local function labels(h)
	-- isOpen = moved away from the modelled pose
	if h.isHandle then return h.isOpen and "Raise" or "Fold" end
	if h.startsOpen then return h.isOpen and "Open" or "Close" end
	return h.isOpen and "Close" or "Open"
end

function PropHinges.setup(root)
	local parts, byName = {}, {}
	if root:IsA("BasePart") then table.insert(parts, root) end
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") then table.insert(parts, d) end
	end
	for _, p in ipairs(parts) do byName[p.Name] = p end

	local rest = {}
	for _, p in ipairs(parts) do
		rest[p] = p.CFrame
		p.Anchored = true
	end

	-- one record per hinged part
	local hinges = {}
	for _, marker in ipairs(parts) do
		if string.find(marker.Name, "_Hinge") then
			marker.Transparency = 1
			marker.CanCollide = false
			marker.CanQuery = false
			marker.CanTouch = false
		end
		local partName = string.match(marker.Name, "^(.-)_Hinge_Open$") or string.match(marker.Name, "^(.-)_Hinge$")
		local part = partName and byName[partName]
		local dirMarker = partName and byName[partName .. "_HingeDir"]
		if part and dirMarker then

			local h = {
				name = partName,
				part = part,
				pos = marker.Position,
				axis = longestAxis(marker),
				startsOpen = string.find(marker.Name, "_Open") ~= nil,
				isHandle = string.find(partName, "Handle$") ~= nil,
				isOpen = false,
				value = Instance.new("NumberValue"),
				followers = {},
			}
			-- direction: the <Part>_HingeDir marker sits where the part's centre
			-- heads when it starts to move, so pick the sign that goes towards it
			local a = math.rad(openAngle(partName))
			local c = part.Position
			local step = (rotation(h.pos, h.axis, 0.01) * CFrame.new(c)).Position - c
			local sign = (step:Dot(dirMarker.Position - c) > 0) and 1 or -1
			h.target = sign * a
			hinges[partName] = h
		end
	end

	-- for every part: the hinges that move it, innermost (longest name) first
	local chains = {}
	for _, p in ipairs(parts) do
		local chain = {}
		for hName, h in pairs(hinges) do
			if p.Name == hName or startsWith(p.Name, hName .. "_") then
				table.insert(chain, h)
				table.insert(h.followers, p)
			end
		end
		table.sort(chain, function(x, y) return #x.name > #y.name end)
		chains[p] = chain
	end

	local function refresh(h)
		for _, p in ipairs(h.followers) do
			local cf = rest[p]
			for _, hh in ipairs(chains[p]) do
				cf = rotation(hh.pos, hh.axis, hh.value.Value) * cf
			end
			p.CFrame = cf
		end
	end

	local ctrl = { hinges = hinges }

	function ctrl.set(name, open)
		local h = hinges[name]
		if not h or h.isOpen == open then return end
		h.isOpen = open
		TweenService:Create(h.value, TWEEN, { Value = open and h.target or 0 }):Play()
		if h.prompt then h.prompt.ActionText = labels(h) end
	end

	function ctrl.toggle(name)
		local h = hinges[name]
		if h then ctrl.set(name, not h.isOpen) end
	end

	for name, h in pairs(hinges) do
		h.value.Changed:Connect(function() refresh(h) end)
		local prompt = Instance.new("ProximityPrompt")
		prompt.ObjectText = name
		prompt.ActionText = labels(h)
		prompt.MaxActivationDistance = 8
		prompt.RequiresLineOfSight = false
		prompt.HoldDuration = 0
		prompt.Parent = h.part
		h.prompt = prompt
		prompt.Triggered:Connect(function() ctrl.toggle(name) end)
	end

	return ctrl
end

return PropHinges
