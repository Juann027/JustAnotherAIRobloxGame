-- Depot 17 | local spatial soundscape
local Run=game:GetService("RunService")
if not Run:IsStudio() then return end
local scene=workspace:WaitForChild("DepotLife")
repeat task.wait() until scene:GetAttribute("Ready")
local function create(class,name,parent)
 local x=Instance.new(class) x.Name=name x.Parent=parent return x
end
local mix=create("Folder","CountyAudio",scene)
local function wire(a,b)
 local w=create("Wire","Route",b) w.SourceInstance=a w.TargetInstance=b
end
local listener=create("AudioListener","CountyListener",workspace.CurrentCamera)
listener.AudioInteractionGroup="CountyDepot"
local out=create("AudioDeviceOutput","TerminalOutput",mix)
wire(listener,out)
local meter=create("AudioAnalyzer","OutputMeter",mix)
meter.SpectrumEnabled=false wire(listener,meter)
local function emitter(name,x,y,z,curve)
 local a=create("Attachment",name,workspace.Terrain)
 a.WorldPosition=Vector3.new(x,y,z)
 local e=create("AudioEmitter",name,a)
 e.AudioInteractionGroup="CountyDepot" e:SetDistanceAttenuation(curve)
 mix.Destroying:Once(function() a:Destroy() end)
 return e
end
local function source(name,id,loop,rate)
 local p=create("AudioPlayer",name,mix)
 p.Looping=loop p.PlaybackSpeed=rate p.Asset="rbxassetid://"..id
 return p
end
local layers={}
local function bed(name,id,volume,rate,pos,curve,offset)
 local p=source(name,id,true,rate)
 local e=emitter(name,pos[1],pos[2],pos[3],curve)
 wire(p,e) p.Volume=0
 table.insert(layers,{p,volume})
 task.spawn(function()
  for _=1,200 do if p.IsReady then break end task.wait(.1) end
  if p.IsReady then p.TimePosition=offset%p.TimeLength p:Play() else warn("Unavailable audio",name) end
 end)
end
local roof={[0]=1,[18]=.95,[55]=.58,[106]=.14}
bed("RoofRain",9112853422,.34,.97,{-21,17,6},roof,6)
bed("CanopyRain",9112857764,.92,1.05,{30,16,-6},roof,16)
local street={[0]=1,[15]=.92,[30]=.54,[52]=.16,[86]=0}
for i,x in {-43,4,44} do
 bed("Diesel"..i,93894279029996,.285,.88+.04*i,{x,3,-42},street,1.5*i)
end
local seats={[0]=1,[7]=.94,[18]=.53,[38]=.1,[60]=0}
bed("WaitingRoom",9114012248,2.65,.98,{24,4,13},seats,7)
bed("TicketLine",9114012278,2.75,1.03,{-24,4,19},seats,22)
bed("BenchVoices",9114012248,2.1,1.04,{48,4,10},seats,25)
for i,pos in {{-15,9.6,12},{16,9.6,16},{48,9.6,22}} do
 bed("CRT"..i,85775672653646,.07,1+.015*i,pos,{[0]=1,[6]=.8,[12]=.24,[21]=0},i*.6)
end
local pa=create("AudioEqualizer","PublicAddress",mix)
pa.MidRange=NumberRange.new(370,3250)
pa.LowGain=-25 pa.MidGain=2 pa.HighGain=-18
-- All bulletin audio originates at the three CRTs.
local tvBus=create("AudioFader","TVReturn",mix)
tvBus.Volume=1.05
wire(pa,tvBus)
for i,pos in {{-15,9.6,12},{16,9.6,16},{48,9.6,22}} do
 wire(tvBus,emitter("TVSpeaker"..i,pos[1],pos[2],pos[3],{[0]=1,[8]=.97,[17]=.73,[32]=.42,[64]=.15,[94]=0}))
end
local filter=create("AudioDistortion","RadioPreamp",mix)
filter.Level=.12
wire(filter,pa)
local gui=create("ScreenGui","CountyBroadcast",game.Players.LocalPlayer:WaitForChild("PlayerGui"))
gui.ResetOnSpawn=false gui.DisplayOrder=16 gui.Enabled=false
local panel=create("Frame","EBS",gui)
panel.AnchorPoint=Vector2.new(.5,0) panel.Position=UDim2.new(.5,0,0,8)
panel.Size=UDim2.new(.9,0,0,59) panel.BackgroundColor3=Color3.fromHex("161D20") panel.BorderSizePixel=0
create("UISizeConstraint","Bounds",panel).MaxSize=Vector2.new(550,59)
local function label(name,y,h,fg,bg)
 local t=create("TextLabel",name,panel)
 t.Position=UDim2.fromOffset(0,y) t.Size=UDim2.new(1,0,0,h)
 t.BackgroundColor3=Color3.fromHex(bg) t.TextColor3=Color3.fromHex(fg)
 t.BorderSizePixel=0 t.TextScaled=true t.Font=Enum.Font.Code
 create("UITextSizeConstraint","Type",t).MaxTextSize=17
 return t
end
local header=label("Channel",0,23,"FFF2D6","93382B")
header.Text="■  EMERGENCY BROADCAST SYSTEM   /   CEDAR COUNTY"
local copy=label("Message",24,32,"FFE7AF","161D20")
local line=create("Frame","Signal",panel)
line.BorderSizePixel=0 line.BackgroundColor3=Color3.fromHex("DDA54E")
line.Position=UDim2.fromOffset(0,56) line.Size=UDim2.new(1,0,0,3)
local notices={
 "SEVERE WEATHER  •  STAY INSIDE AND AWAY FROM WINDOWS",
 "KEEP AISLES CLEAR  •  WAIT FOR STAFF INSTRUCTIONS",
 "REMAIN INSIDE  •  REPORT EMERGENCIES AT THE COUNTER"
}
mix.Destroying:Once(function() gui:Destroy() end)
local bell=source("Chime",138718776377217,false,1)
bell.Volume=.34 wire(bell,pa)
local hiss=source("Carrier",85775672653646,true,.84)
hiss.Volume=.055 wire(hiss,pa)
local speech={}
for i,line in {
 "Attention please. A severe weather warning is in effect for Cedar County. Remain inside the terminal and stay away from the windows.",
 "This is a public safety announcement. Keep the center aisle clear. Please wait for instructions from county transit staff.",
 "Attention all passengers. For your safety, remain inside until your bus is called. Report any emergency to the ticket counter."
} do
 local voice=create("AudioTextToSpeech","Bulletin"..i,mix)
 voice.Volume=.66
 wire(voice,filter) speech[i]=voice
 task.delay((i-1)*9,function()
  voice.VoiceId="9" voice.Pitch=-1 voice.Speed=.94 voice.Text=line
  task.wait(1)
  if not voice.IsLoaded then voice:LoadAsync() end
 end)
end
local duck=1
local start=time()
local connection=Run.Heartbeat:Connect(function(dt)
 local busy=bell.IsPlaying
 for _,v in speech do busy=busy or v.IsPlaying end
 duck+=((busy and .39 or 1)-duck)*math.min(1,dt*(busy and 6 or 1.6))
 local fade=math.min(1,(time()-start)/2)
 for _,layer in layers do
  local p,level=layer[1],layer[2]
  if p.Name:sub(1,3)=="CRT" then
   local t=(scene:GetAttribute("StationTime") or 0)%7
   level*=t==0 and 1.7 or .68
  end
  p.Volume=level*duck*fade
 end
end)
mix.Destroying:Once(function() connection:Disconnect() listener:Destroy() end)
local index=1
task.wait(7)
while mix.Parent do
 local v=speech[index]
 if v.IsLoaded then
  gui.Enabled=true copy.Text=notices[index] scene:SetAttribute("Broadcast",index)
  if hiss.IsReady then hiss:Play() end
  if bell.IsReady then bell:Play() task.wait(bell.TimeLength+.2) end
  v.TimePosition=0 v:Play()
  mix:SetAttribute("LastAnnouncement",index)
  task.wait(v.TimeLength+.32)
  hiss:Stop() gui.Enabled=false scene:SetAttribute("Broadcast",nil)
 end
 index=index%#speech+1
 task.wait(44+index*4)
end
