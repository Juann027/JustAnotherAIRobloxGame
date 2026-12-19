-- L01 • Last Dispatch. Client-only adaptation of HRE 0.4 / 79b0ac5.
local Run=game:GetService("RunService")
if not Run:IsStudio() then return end
local player=game.Players.LocalPlayer
local shared=script.Parent
local H=require(shared:WaitForChild("HREProfiles"))
local policy=require(shared:WaitForChild("HRELighting"))
local L=game:GetService("Lighting")
local Input=game:GetService("UserInputService")
local rgb=Color3.fromRGB
local room=workspace:WaitForChild("L01_Studio")
repeat task.wait() until room:GetAttribute("Ready")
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
bloom.Threshold = 1.18

local values=H.sample("Lobby","Lobby",1,{})
local settings={
 ClockTime=18.33,Brightness=1.05,GlobalShadows=true,
 Ambient=rgb(78,87,91),OutdoorAmbient=rgb(88,99,108),
 EnvironmentDiffuseScale=.26,EnvironmentSpecularScale=.18,ExposureCompensation=-.055,
 FogColor=rgb(62,79,84),FogStart=48,FogEnd=161
}
local restore={}
for k in pairs(settings) do restore[k]=L[k] end
local function lens(p)
 local q=Instance.new("Part")
 q.Name="HRE_PrismaticLens" q.Size=Vector3.new(3.91,.055,.98)
 q.CFrame=p.CFrame*CFrame.new(0,-.133,0)
 q.Anchored=true q.CanCollide=false q.CanQuery=false q.CanTouch=false q.CastShadow=false
 q.Material=Enum.Material.Neon q.Color=rgb(184,215,204)
 q.Parent=p
 return q
end
local entries={}
local function source(part,kind,tint,power,reach)
 local lamp=Instance.new(kind)
 lamp.Name="L01Source"
 lamp.Enabled=false lamp.Brightness=power lamp.Range=reach lamp.Color=tint
 if kind=="SurfaceLight" then lamp.Face=Enum.NormalId.Bottom lamp.Angle=kind=="SurfaceLight" and (part.Name:match("_Diffusers$") and 124 or 135) or 120 end
 lamp.Parent=part
 local extra=lamp:Clone() extra.Name="HREAccent" extra.Brightness=0 extra.Parent=part
 table.insert(entries,{id=#entries+1,seed=#entries,part=part,position=part.Position,market=true,
 enabled=true,brightness=power,base=lamp,extra=extra,material=part.Material,color=part.Color,tint=tint,
 lens=part.Name:match("_Diffusers$") and lens(part) or nil})
end
for _,m in room:GetChildren() do
 local id=m.Name:sub(5,6)
 for _,p in m:GetChildren() do
  if p.Name:match("_Diffusers$") then
   source(p,"SurfaceLight",rgb(204,232,226),.78,24)
  elseif id=="27" and p.Name:match("_Lens$") then
   local warm=p.Position.Z>20 and math.abs(p.Position.X)<30
   source(p,"SurfaceLight",warm and rgb(255,189,116) or rgb(198,228,237),warm and 1.14 or .92,warm and 16 or 19)
  elseif id=="28" and p.Name:match("_Lens$") then
   source(p,"PointLight",rgb(255,59,32),.72,8)
  elseif p.Name:match("_LintelLights$") then
   source(p,"SurfaceLight",rgb(255,230,175),.48,13)
  end
 end
end
local sight=RaycastParams.new()
sight.FilterType=Enum.RaycastFilterType.Exclude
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
            if hit.Instance.Name=="QA_Collider" or hit.Instance.Transparency < 0.95 then break end
            table.insert(skip, hit.Instance)
            origin = hit.Position
        end
        if clear then return true end
    end
    return false
end

local function on(key) return player:GetAttribute(key)~=false end
local function preset() return H.quality[player:GetAttribute("HREQuality")] and player:GetAttribute("HREQuality") or "High" end
local function active() return on("HREEnabled") end
local function apply()
 local enabled=active()
 local q=H.quality[preset()]
 for k,v in pairs(settings) do if enabled then L[k]=v else L[k]=restore[k] end end
 grade.TintColor=rgb(values[1],values[2],values[3])
 grade.Brightness=values[4] grade.Contrast=values[5] grade.Saturation=values[6]
 grade.Parent=enabled and L or nil
 bloom.Intensity=values[7] bloom.Parent=enabled and q.bloom and L or nil
 gui.Enabled=enabled
 if not enabled then releaseGrain() end
 for _,edge in edges do edge.BackgroundTransparency=1-(on("HREVignette") and values[9] or 0) end
 setLines(enabled and on("HRELines") and q.lines or 0)
 for _,e in entries do
  e.part.Material=enabled and Enum.Material.Neon or e.material
  e.part.Color=enabled and e.tint or e.color
  if e.lens then e.lens.Transparency=enabled and 0 or 1 end
  e.base.Enabled=enabled
  e.extra.Enabled=false e.active=false e.extra.Brightness=0
 end
 room:SetAttribute("HREProfile",enabled and "Last Dispatch" or "A")
end
local function accents()
 local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
 local point=root and root.Position or workspace.CurrentCamera.CFrame.Position
 local chosen={}
 if on("HREAccents") then
  for _,e in entries do e.enabled=(point-e.position).Magnitude<34 and visible(e.part,point) end
  for _,e in policy.rank(entries,point,true,preset()) do chosen[e]=true end
 end
 for _,e in entries do
  e.active=chosen[e]==true
  e.extra.Enabled=e.active
  if e.active then e.extra.Brightness=policy.intensity(e,os.clock(),true,values[8]) end
 end
end
local keys={K="HREEnabled",U="HREAccents",N="HREGrain",V="HREVignette",Y="HRELines",G="HRETracking",M="HREReducedMotion"}
local function flip(k)
 local default=k~="HRETracking" and k~="HREReducedMotion"
 local old=player:GetAttribute(k)
 if old==nil then old=default end
 player:SetAttribute(k,not old)
end
for _,key in keys do player:GetAttributeChangedSignal(key):Connect(apply) end
player:GetAttributeChangedSignal("HREQuality"):Connect(apply)
local levels={"Low","Medium","High","Ultra"}
Input.InputBegan:Connect(function(input,used)
 if used or Input:GetFocusedTextBox() then return end
 local name=input.KeyCode.Name
 if keys[name] then flip(keys[name]) elseif name=="P" then player:SetAttribute("HREQuality",levels[table.find(levels,preset())%4+1]) end
end)
apply()
local since,slow=0,1
Run.Heartbeat:Connect(function(dt)
 if not active() then return end
 since+=dt slow+=dt
 if slow>=.5 then slow=0 accents() end
 if since<1/H.quality[preset()].hz then return end
 since=0
 local reduced=player:GetAttribute("HREReducedMotion")==true
 local frame,y=Analog.sample(preset(),os.clock(),reduced,on("HREGrain"),player:GetAttribute("HRETracking")==true)
 grain(frame,Analog)
 band.Visible=y~=nil
 if y then band.Position=UDim2.fromScale(0,y) end
end)
