-- County storm controller. All effects are client-local.
local Run=game:GetService("RunService")
if not Run:IsStudio() then return end
local player=game.Players.LocalPlayer
local life=workspace:WaitForChild("DepotLife")
local mix=life:WaitForChild("CountyAudio")
local room=workspace:WaitForChild("L01_Studio")
local rng=Random.new()
local V,C=Vector3.new,CFrame.new
local scene=Instance.new("Folder",life) scene.Name="Storm"
local function prop(name,pos,size,col)
 local p=Instance.new("Part")
 p.Name=name p.Anchored=true p.Size=size p.Position=pos
 p.CanCollide=false p.CanQuery=false p.CanTouch=false p.CastShadow=false
 p.Color=Color3.fromHex(col) p.Material=Enum.Material.SmoothPlastic p.Parent=scene
 return p
end
local back=prop("CloudBank",V(0,22,-117),V(278,62,1),"A5BDD7")
back.Transparency=1 back.Material=Enum.Material.Neon
local lamps={}
for _,x in {-60,-30,0,30,60} do
 for _,z in {-81,-43} do
  local a=prop("CloudLight",V(x,17,z),V(.1,.1,.1),"B6D0FF") a.Transparency=1
  local l=Instance.new("PointLight",a) l.Color=a.Color l.Range=z==-81 and 37 or 28 l.Brightness=0
  table.insert(lamps,l)
 end
end
local silhouette={}
local function limb(from,to,width)
 local p=prop("Shadow",V(),V(width,width,(from-to).Magnitude),"070F14")
 p.CFrame=CFrame.lookAt((from+to)*.5,to)
 p.Transparency=1 table.insert(silhouette,p)
end
local origin=V(-22,-.22,-80)
limb(origin+V(0,5.9,0),origin+V(.19,9.4,0),1.02)
limb(origin+V(.19,9.3,0),origin+V(.32,10.55,.25),.49)
limb(origin+V(.32,10.26,.25),origin+V(.63,11.66,.53),.91)
for _,s in {-1,1} do
 limb(origin+V(s*.28,6.4,0),origin+V(s*.63,0,0),.41)
 limb(origin+V(.2+s*.6,9.25,0),origin+V(s*1.13,6.1,.13),.36)
 limb(origin+V(s*1.13,6.1,.13),origin+V(s*1.3,3.16,.47),.27)
end
local thunder=Instance.new("AudioPlayer",scene)
thunder.Name="Thunder" thunder.Asset="rbxassetid://3158894371" thunder.Volume=.34
local emitter=Instance.new("AudioEmitter",lamps[5].Parent)
emitter.AudioInteractionGroup="CountyDepot"
emitter:SetDistanceAttenuation({[0]=1,[55]=.87,[150]=.52})
local wire=Instance.new("Wire",emitter) wire.SourceInstance=thunder wire.TargetInstance=emitter
local function reduced() return player:GetAttribute("HREReducedMotion")==true end
local function failedBank()
 if reduced() then return end
 local bank=rng:NextInteger(-1,1)*40
 local chosen={}
 for _,p in room:GetDescendants() do
  if p.Name=="HRE_PrismaticLens" and math.abs(p.Position.X-bank)<19 then
   local b=p.Parent
   table.insert(chosen,{b,p,b.Color,p.Color,b.Material,p.Material,b.L01Source.Brightness})
  end
 end
 scene:SetAttribute("Affected",#chosen)
 local function change(dim)
  for _,row in chosen do
   local b,l=row[1],row[2]
   b.L01Source.Brightness=row[7]*(dim and .065 or 1)
   if dim then b.HREAccent.Brightness=0 end
   b.Color=dim and Color3.fromRGB(72,77,75) or row[3]
   l.Color=dim and Color3.fromRGB(61,71,66) or row[4]
   b.Material=dim and Enum.Material.SmoothPlastic or row[5]
   l.Material=dim and Enum.Material.SmoothPlastic or row[6]
  end
 end
 for j=1,rng:NextInteger(1,3) do
  if reduced() then break end
  change(true) task.wait(rng:NextNumber(.16,.39)) change(false)
  task.wait(rng:NextNumber(.41,.96))
 end
end
local function flash(rare)
 if reduced() then return end
 local elapsed=0
 local peak=rng:NextNumber(.66,1)
 local delayTime=rng:NextNumber(.9,3.3)
 scene:SetAttribute("LastDelay",delayTime)
 task.delay(delayTime,function()
  if thunder.IsReady then thunder.PlaybackSpeed=rng:NextNumber(.83,1.03) thunder.TimePosition=0 thunder:Play() end
 end)
 if rare then for _,p in silhouette do p.Transparency=.11 end end
 while elapsed<1.45 and not reduced() do
  local level=peak*math.min(1,elapsed/.1)*math.exp(-elapsed*2.9)
  back.Transparency=1-.72*level
  for _,l in lamps do l.Brightness=level*6.3 end
  elapsed+=Run.Heartbeat:Wait()
 end
 for _,p in silhouette do p.Transparency=1 end
 for _,l in lamps do l.Brightness=0 end
 back.Transparency=1
end
local rotor=workspace.TestFloor.CountyStreet.RevolvingDoor
local angle=0
local drops={}
for i=1,144 do
 local d=prop("StreetRain",V(),V(.037,rng:NextNumber(.7,1.4),.037),"B2D9DC")
 d.Material=Enum.Material.Neon d.Transparency=.48
 table.insert(drops,{d,rng:NextNumber(-42,42),rng:NextNumber(0,20),rng:NextNumber(78,107)})
end
local acc=0
Run.Heartbeat:Connect(function(dt)
 if reduced() then return end
 acc+=dt if acc<.04 then return end
 angle+=acc acc=0
 rotor:PivotTo(C(0,0,64)*CFrame.Angles(0,.22*angle,0))
 for _,row in drops do
  local y=(row[3]-angle*28)%20
  row[1].CFrame=C(row[2]+.17*y,y,row[4])*CFrame.Angles(0,0,-.17)
 end
end)
local nextFault=time()+rng:NextNumber(30,50)
local nextStrike=time()+rng:NextNumber(13,23)
-- Only natural storms reveal the figure.
while task.wait(.15) do
 local now=time()
 local fault=now>=nextFault
 local strike=now>=nextStrike
 if fault then
  nextFault=now+rng:NextNumber(30,50)
  scene:SetAttribute("FaultTime",now)
  if now-nextStrike > -23 and rng:NextNumber()<.43 then strike=true end
  task.delay(.21,failedBank)
 end
 if strike then
  nextStrike=now+rng:NextNumber(26,54)
  task.spawn(flash,rng:NextNumber()<.16)
 end
end
