--[[
	AnalogProps (ModuleScript) — animations for the A06_Analog_Technology props.

	  * Wall clock: hour, minute and second hands follow the time
	    (the player's real local time, or the in-game Lighting.ClockTime).
	  * VHS player: "Play"/"Stop" and "Eject"/"Insert" prompts. Eject opens the
	    tape flap and slides the tape out; Play inserts it, closes the flap, presses
	    the play button and lights up the display.

	Everything is driven by small marker meshes exported with the models (the
	Roblox importer moves mesh origins, so the markers carry the pivots):
	  Clock : ..._WallClock_Pivot (centre), ..._Mark12, ..._Mark3, ..._Hand_Hour/_Minute/_Second
	  VCR   : ..._Flap + _Flap_Pivot (hinge axis = longest side) + _Flap_PivotDir (opening side)
	          ..._Tape + _Tape_Eject (where the tape sits when ejected)
	          ..._Button_Play + _Button_Play_Press (pressed position)
	          ..._Display
	Markers are hidden at runtime.

	Usage
	  -- LocalScript (StarterPlayerScripts): smooth, uses each player's local time
	  local AnalogProps = require(game.ReplicatedStorage.AnalogProps)
	  AnalogProps.clock(workspace.A06_06_WallClock)                    -- real local time
	  AnalogProps.clock(workspace.OtherClock, { source = "Lighting" }) -- follows game time

	  -- Script (ServerScriptService): shared VCR state for everyone
	  local AnalogProps = require(game.ReplicatedStorage.AnalogProps)
	  local vcr = AnalogProps.vcr(workspace.A06_03_VHSPlayer)
	  -- vcr.play(), vcr.stop(), vcr.eject(), vcr.insert() from code if needed
]]

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")

local AnalogProps = {}

local function endsWith(s, suffix)
	return string.sub(s, -#suffix) == suffix
end

local function find(root, suffix)
	if root:IsA("BasePart") and endsWith(root.Name, suffix) then return root end
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") and endsWith(d.Name, suffix) then return d end
	end
	return nil
end

local function hide(part)
	if part then
		part.Transparency = 1
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
	end
end

local function anchorAll(root)
	if root:IsA("BasePart") then root.Anchored = true end
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") then d.Anchored = true end
	end
end

local function rotation(pos, axis, angle)
	return CFrame.new(pos) * CFrame.fromAxisAngle(axis, angle) * CFrame.new(-pos)
end

local function longestAxis(p)
	local s, cf = p.Size, p.CFrame
	if s.X >= s.Y and s.X >= s.Z then return cf.RightVector end
	if s.Y >= s.Z then return cf.UpVector end
	return cf.LookVector
end

-- tween a number from its current value to `goal`, calling apply(v) every step
local function animate(state, key, goal, seconds, apply)
	local nv = state[key]
	if not nv then
		nv = Instance.new("NumberValue")
		nv.Value = 0
		nv.Changed:Connect(function(v) apply(v) end)
		state[key] = nv
	end
	local tw = TweenService:Create(nv, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Value = goal })
	tw:Play()
	tw.Completed:Wait()
end

------------------------------------------------------------------ clock
function AnalogProps.clock(root, opts)
	opts = opts or {}
	local pivotM = find(root, "Clock_Pivot")
	local m12 = find(root, "_Mark12")
	local m3 = find(root, "_Mark3")
	assert(pivotM and m12 and m3, "AnalogProps.clock: markers not found in " .. root:GetFullName())
	anchorAll(root)
	local pivot = pivotM.Position
	local u12 = (m12.Position - pivot).Unit
	local u3 = (m3.Position - pivot).Unit
	local axis = u12:Cross(u3).Unit -- positive rotation = clockwise on the dial
	hide(pivotM); hide(m12); hide(m3)

	local hands = {}
	for _, key in ipairs({ "Hour", "Minute", "Second" }) do
		local p = find(root, "_Hand_" .. key)
		if p then
			local d = p.Position - pivot
			d = d - axis * d:Dot(axis)
			hands[key] = { part = p, rest = p.CFrame, a0 = math.atan2(d:Dot(u3), d:Dot(u12)) }
		end
	end

	local function secondsOfDay()
		if opts.source == "Lighting" then
			return Lighting.ClockTime * 3600
		end
		local t = os.date("*t")
		return t.hour * 3600 + t.min * 60 + t.sec + (os.clock() % 1)
	end

	local conn = RunService.Heartbeat:Connect(function()
		local s = secondsOfDay()
		local angles = {
			Hour = (s % 43200) / 43200 * 2 * math.pi,
			Minute = (s % 3600) / 3600 * 2 * math.pi,
			Second = math.floor(s % 60) / 60 * 2 * math.pi, -- ticks once per second
		}
		for key, h in pairs(hands) do
			h.part.CFrame = rotation(pivot, axis, angles[key] - h.a0) * h.rest
		end
	end)
	return { stop = function() conn:Disconnect() end }
end

------------------------------------------------------------------ VHS player
function AnalogProps.vcr(root)
	local flap = find(root, "_Flap")
	local flapPivot = find(root, "_Flap_Pivot")
	local flapDir = find(root, "_Flap_PivotDir")
	local tape = find(root, "_Tape")
	local tapeOut = find(root, "_Tape_Eject")
	local button = find(root, "_Button_Play")
	local press = find(root, "_Button_Play_Press")
	local display = find(root, "_Display")
	local body = find(root, "_Body") or root:FindFirstChildWhichIsA("BasePart", true)
	assert(flap and flapPivot and flapDir and tape and tapeOut and button and press and display,
		"AnalogProps.vcr: parts/markers not found in " .. root:GetFullName())
	anchorAll(root)

	-- flap hinge
	local hingePos, hingeAxis = flapPivot.Position, longestAxis(flapPivot)
	local c = flap.Position
	local step = (rotation(hingePos, hingeAxis, 0.01) * CFrame.new(c)).Position - c
	local flapOpen = ((step:Dot(flapDir.Position - c) > 0) and 1 or -1) * math.rad(80)
	local flapRest = flap.CFrame

	local tapeRest, tapeOffset = tape.CFrame, tapeOut.Position - tape.Position
	local btnRest, btnOffset = button.CFrame, press.Position - button.Position
	local dispColor, dispMaterial = display.Color, display.Material

	hide(flapPivot); hide(flapDir); hide(tapeOut); hide(press)

	local st = { inserted = true, playing = false, busy = false }
	local anim = {}
	local function setFlap(v) flap.CFrame = rotation(hingePos, hingeAxis, flapOpen * v) * flapRest end
	local function setTape(v) tape.CFrame = tapeRest + tapeOffset * v end
	local function setBtn(v) button.CFrame = btnRest + btnOffset * v end

	local playPrompt, ejectPrompt
	local function refreshPrompts()
		playPrompt.ActionText = st.playing and "Stop" or "Play"
		ejectPrompt.ActionText = st.inserted and "Eject" or "Insert"
	end
	local function pressButton()
		animate(anim, "btn", 1, 0.08, setBtn)
		animate(anim, "btn", 0, 0.12, setBtn)
	end
	local function displayOn(on)
		if on then
			display.Material = Enum.Material.Neon
			display.Color = Color3.fromRGB(110, 255, 120)
		else
			display.Material = dispMaterial
			display.Color = dispColor
		end
	end

	local ctrl = {}
	function ctrl.stop()
		if not st.playing then return end
		pressButton()
		displayOn(false)
		st.playing = false
	end
	function ctrl.eject()
		if not st.inserted then return end
		ctrl.stop()
		animate(anim, "flap", 1, 0.35, setFlap)
		animate(anim, "tape", 1, 0.6, setTape)
		st.inserted = false -- flap stays open, resting on the tape
	end
	function ctrl.insert()
		if st.inserted then return end
		animate(anim, "flap", 1, 0.2, setFlap)
		animate(anim, "tape", 0, 0.6, setTape)
		animate(anim, "flap", 0, 0.3, setFlap)
		st.inserted = true
	end
	function ctrl.play()
		if st.playing then return end
		if not st.inserted then ctrl.insert() end
		pressButton()
		displayOn(true)
		st.playing = true
	end

	local function run(fn)
		if st.busy then return end
		st.busy = true
		fn()
		st.busy = false
		refreshPrompts()
	end

	playPrompt = Instance.new("ProximityPrompt")
	playPrompt.ObjectText = "VCR"
	playPrompt.MaxActivationDistance = 8
	playPrompt.RequiresLineOfSight = false
	playPrompt.Parent = body
	ejectPrompt = Instance.new("ProximityPrompt")
	ejectPrompt.ObjectText = "VCR"
	ejectPrompt.KeyboardKeyCode = Enum.KeyCode.F
	ejectPrompt.UIOffset = Vector2.new(0, 60)
	ejectPrompt.MaxActivationDistance = 8
	ejectPrompt.RequiresLineOfSight = false
	ejectPrompt.Parent = body
	refreshPrompts()

	playPrompt.Triggered:Connect(function()
		run(function() if st.playing then ctrl.stop() else ctrl.play() end end)
	end)
	ejectPrompt.Triggered:Connect(function()
		run(function() if st.inserted then ctrl.eject() else ctrl.insert() end end)
	end)
	return ctrl
end

return AnalogProps
