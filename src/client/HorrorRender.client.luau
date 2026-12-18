-- Local presentation only. The server continues to own Lighting and match state.
local Run = game:GetService("RunService")
local Input = game:GetService("UserInputService")
local player = game:GetService("Players").LocalPlayer
local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local H = require(shared:WaitForChild("HREProfiles"))
local config = require(shared:WaitForChild("Config"))
local U = require(script.Parent:WaitForChild("DossierUI"))
local studio = Run:IsStudio()
local gui = Instance.new("ScreenGui")
gui.Name = "HREAnalog"
gui.DisplayOrder = -20
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local function strip(x,y,w,h)
    local f = Instance.new("Frame")
    f.BorderSizePixel = 0
    f.BackgroundColor3 = Color3.fromRGB(12,11,7)
    f.Position = UDim2.fromScale(x,y)
    f.Size = UDim2.fromScale(w,h)
    f.Parent = gui
    return f
end
local edges = {}
for _,v in ipairs({{0,0,0.2,1,0},{0.8,0,0.2,1,180},{0,0,1,0.2,90},{0,0.8,1,0.2,270}}) do
    local f = strip(v[1],v[2],v[3],v[4])
    local gradient = Instance.new("UIGradient")
    gradient.Rotation = v[5]
    gradient.Transparency = NumberSequence.new(0,1)
    gradient.Parent = f
    table.insert(edges,f)
end
local lines = {}
local function setLines(count)
    if #lines == count then return end
    for _,line in ipairs(lines) do line:Destroy() end
    lines = {}
    for i=1,count do
        local line = strip(0,(i-0.5)/count,1,0)
        line.Size = UDim2.new(1,0,0,1)
        line.BackgroundTransparency = 0.965
        lines[i] = line
    end
end

local Analog = require(shared:WaitForChild("HREAnalog"))
local grain,releaseGrain = require(script.Parent:WaitForChild("HREGrain")).new(gui)
local band = strip(0,0,1,0.08)
band.Name = "Tracking"
band.Visible = false
band.BackgroundTransparency = 0.95
local fade = Instance.new("UIGradient")
fade.Rotation = 90
fade.Transparency = NumberSequence.new({
    NumberSequenceKeypoint.new(0,1),
    NumberSequenceKeypoint.new(0.5,0),
    NumberSequenceKeypoint.new(1,1),
})
fade.Parent = band

local grade = Instance.new("ColorCorrectionEffect")
grade.Name = "HREGrade"
local bloom = Instance.new("BloomEffect")
bloom.Name = "HREBloom"
bloom.Size = 18
bloom.Threshold = 1.12
local anchor = Instance.new("Part")
anchor.Name = "HRELocalFill"
anchor.Size = Vector3.new(0.1,0.1,0.1)
anchor.Transparency = 1
anchor.Anchored = true
anchor.CanCollide = false
anchor.CanTouch = false
anchor.CanQuery = false
anchor.CastShadow = false
local lamp = Instance.new("PointLight")
lamp.Range = 15
lamp.Parent = anchor
-- Line of sight from a fixture to the player's head or chest. Invisible parts
-- (boundaries, glass trims) do not block; fixtures in the same folder never do.
local sight = RaycastParams.new()
sight.FilterType = Enum.RaycastFilterType.Exclude
sight.IgnoreWater = true
local function visible(part, p)
    local from = part.Position
    for _,lift in ipairs({1.5, 0}) do
        local skip = {part.Parent, player.Character}
        local origin = from
        local goal = Vector3.new(p.X, p.Y+lift, p.Z)
        local clear = false
        for _=1,4 do
            sight.FilterDescendantsInstances = skip
            local hit = workspace:Raycast(origin, goal-origin, sight)
            if not hit then clear = true break end
            if hit.Instance.Transparency < 0.95 then break end
            table.insert(skip, hit.Instance)
            origin = hit.Position
        end
        if clear then return true end
    end
    return false
end
local updateFixtures,clearFixtures = require(script.Parent:WaitForChild("HREFixtures")).new(
    require(shared:WaitForChild("HRELighting")), nil, nil, visible
)
local function disable()
    clearFixtures()
    releaseGrain()
    band.Visible = false
    gui.Enabled = false
    grade.Parent = nil
    bloom.Parent = nil
    anchor.Parent = nil
end

local origin = config.World.ShelterOrigin
local function center(room)
    local c = room.Bounds.CenterOffset
    return Vector3.new(origin.X+c.X,origin.Y+c.Y,origin.Z+c.Z)
end
local living
for _,room in ipairs(config.Shelter.Rooms) do
    if room.Id == "living_room" then living = room end
end
local lab, compare, index = false, true, 1
local names = {"Interior","Day","Night","Supermarket","Kitchen","Basement","Bedroom","Garage"}
local qualities = {"Low","Medium","High","Ultra"}
local saved
local function exitLab()
    if not lab then return end
    lab = false
    Run:UnbindFromRenderStep("HRETestView")
    if saved.camera == workspace.CurrentCamera then
        saved.camera.CFrame = saved.frame
        saved.camera.Focus = saved.focus
        saved.camera.CameraType = saved.kind
    end
    saved = nil
end
local function enterLab()
    local cam = workspace.CurrentCamera
    if not living or not cam or cam.CameraType == Enum.CameraType.Scriptable then return end
    local target = center(living)
    saved = {camera=cam,frame=cam.CFrame,focus=cam.Focus,kind=cam.CameraType}
    lab, compare = true, true
    cam.CameraType = Enum.CameraType.Scriptable
    Run:BindToRenderStep("HRETestView",Enum.RenderPriority.Camera.Value+1,function()
        cam.CFrame = CFrame.lookAt(target+Vector3.new(8,0,8),target+Vector3.new(-3,-1,-3))
        cam.Focus = CFrame.new(target)
    end)
end
local function quality()
    local name = player:GetAttribute("HREQuality")
    if H.quality[name] then return name end
    return Input.TouchEnabled and "Low" or "Medium"
end
local switches = {U="HREAccents",N="HREGrain",G="HRETracking",Y="HRELines",V="HREVignette"}
local function on(attr)
    local value = player:GetAttribute(attr)
    if value == nil then return attr ~= "HRETracking" end
    return value == true
end
local previewMotion = false
local keys
if studio then
    keys = Input.InputBegan:Connect(function(input,processed)
        if processed or Input:GetFocusedTextBox() then return end
        local key = input.KeyCode
        local attr = switches[key.Name]
        if key == Enum.KeyCode.M and lab then
            previewMotion = not previewMotion
            print("[HRE] Lab motion",previewMotion)
        elseif attr then
            player:SetAttribute(attr,not on(attr))
            print("[HRE]",attr,on(attr))
        elseif key == Enum.KeyCode.J then
            previewMotion = false
            if lab then exitLab() else enterLab() end
        elseif key == Enum.KeyCode.K then
            compare = not compare
        elseif key == Enum.KeyCode.L and lab then
            index = index % #names + 1
        elseif key == Enum.KeyCode.P then
            local i = table.find(qualities,quality())
            player:SetAttribute("HREQuality",qualities[i % #qualities + 1])
        else
            return
        end
        print("[HRE]",lab and names[index] or "Auto",compare and "B" or "A",quality())
    end)
end

local elapsed, t, analogTime = 0, 0, 0
local values, target = {}, {}
local heartbeat = Run.Heartbeat:Connect(function(dt)
    elapsed = elapsed + dt
    if not studio and not gui.Enabled and player:GetAttribute("HREEnabled") ~= true then
        elapsed = 0
        return
    end
    local preset = quality()
    local q = H.quality[preset]
    if elapsed < 1/q.hz then return end
    local step = elapsed
    elapsed = 0
    local cam = workspace.CurrentCamera
    if lab and cam ~= saved.camera then exitLab() end
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    local room, weight = H.room(config,root and root.Position)
    if lab then room, weight = living, 1 end
    local phase = player:GetAttribute("HREPhase")
    local name = lab and names[index] or H.resolve(phase,room)
    local enabled = player:GetAttribute("HREEnabled")
    if not cam or not name or (not lab and (enabled == false or (enabled == nil and not studio)))
        or not compare then
        if gui.Enabled then disable() end
        return
    end
    local reduced = U.reduced or player:GetAttribute("HREReducedMotion") == true
    if not reduced and not lab then t = t + step end
    if not room or name == "Supermarket" then weight = 1 end
    H.sample(phase,name,weight,target)
    H.blend(values,target,step,reduced or lab or not gui.Enabled)
    gui.Enabled = true
    grade.TintColor = Color3.fromRGB(values[1],values[2],values[3])
    grade.Brightness = values[4]
    grade.Contrast = values[5]
    grade.Saturation = values[6]
    grade.Parent = game:GetService("Lighting")
    bloom.Intensity = values[7]
    bloom.Parent = q.bloom and grade.Parent or nil
    if not reduced and (not lab or previewMotion) then analogTime = analogTime + step end
    local frame, y = Analog.sample(preset,analogTime,reduced,on("HREGrain"),on("HRETracking"))
    grain(frame,Analog)
    band.Visible = y ~= nil and (not lab or previewMotion)
    if y then band.Position = UDim2.fromScale(0,y) end
    setLines(on("HRELines") and q.lines or 0)
    local edgeOpacity = on("HREVignette") and values[9] or 0
    for _,edge in ipairs(edges) do edge.BackgroundTransparency = 1-edgeOpacity end

    local location
    local accents = on("HREAccents")
    local fill = math.min(values[8],target[8])
    if not lab and accents and root and fill>0 then
        updateFixtures(step,root.Position,name=="Supermarket",preset,t,reduced,fill)
    else
        clearFixtures()
    end
    -- A single reference light is reserved for reproducible comparisons.
    if lab and accents and fill>0 then
        location = center(living)+Vector3.new(0,living.Bounds.Size.Y/2-1,0)
    end
    if location then
        anchor.Position = location
        local warm = name == "Interior" or name == "Bedroom"
        lamp.Color = warm and Color3.fromRGB(255,207,135)
            or Color3.fromRGB(values[1],values[2],values[3])
        lamp.Brightness = math.min(values[8],target[8])*H.power(t,reduced or lab)
        lamp.Shadows = q.shadows
        anchor.Parent = workspace
    else
        anchor.Parent = nil
    end
end)

local removing = player.CharacterRemoving:Connect(exitLab)

script.Destroying:Connect(function()
    heartbeat:Disconnect()
    removing:Disconnect()
    if keys then keys:Disconnect() end
    exitLab()
    releaseGrain()
    gui:Destroy()
    grade:Destroy()
    bloom:Destroy()
    clearFixtures()
    anchor:Destroy()
end)
