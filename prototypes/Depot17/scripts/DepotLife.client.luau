local Run=game:GetService("RunService")
if not Run:IsStudio() then return end
local player=game.Players.LocalPlayer
local V,C,R=Vector3.new,CFrame.new,CFrame.Angles
local room=workspace:WaitForChild("L01_Studio")
repeat task.wait() until room:GetAttribute("Ready")
local station=workspace:WaitForChild("CedarCountyTransit")
local yard=workspace:WaitForChild("CedarCountyYard")
local function group(n,p) local g=Instance.new("Model") g.Name=n g.Parent=p return g end
local show=group("DepotLife",workspace)
local black,white,cream,amber,rust,teal="252932","FEF0C7","D6C6A1","FFBD57","AC523C","2C635F"
local function box(g,n,cf,w,h,d,col)
 local p=Instance.new("Part") p.Name=n p.Size=V(w,h,d) p.CFrame=cf
 p.Anchored=true p.CanCollide=false p.CanTouch=false p.CanQuery=false p.CastShadow=false
 p.Material=Enum.Material.SmoothPlastic p.Color=Color3.fromHex(col) p.Parent=g return p
end
local function glow(p,col,r,power)
 local l=Instance.new("PointLight") l.Color=Color3.fromHex(col) l.Range=r l.Brightness=power l.Parent=p return l
end
local function canvas(p,w,h)
 local gui=Instance.new("SurfaceGui") gui.Face=Enum.NormalId.Back gui.LightInfluence=0 gui.Brightness=1.32
 gui.CanvasSize=Vector2.new(w,h) gui.Parent=p
 return gui
end
local function text(g,str,y,h,fg,bg)
 local l=Instance.new("TextLabel") l.BorderSizePixel=0 l.Text=str l.Size=UDim2.fromScale(1,h) l.Position=UDim2.fromScale(0,y)
 l.Font=Enum.Font.Code l.TextColor3=Color3.fromHex(fg) l.TextScaled=true
 if bg then l.BackgroundColor3=Color3.fromHex(bg) else l.BackgroundTransparency=1 end
 l.Parent=g return l
end
local A=game:GetService("AssetService")
local data=require(script.Parent:WaitForChild("OwnerCRT"))
local img=A:CreateEditableImage({Size=Vector2.new(64,12)})
local bufferTV=buffer.create(64*12*4)
for j,v in data[2] do
 local o=4*((11-math.floor((j-1)/64))*64+(j-1)%64)
 buffer.writeu32(bufferTV,o,4278190080+v[1]+256*v[2]+65536*v[3])
end
img:WritePixelsBuffer(Vector2.zero,img.Size,bufferTV)
local tv=group("A06_01_CRTTelevision")
for _,m in data[1] do
 local em=assert(A:CreateEditableMesh())
 local indices={}
 local lo,hi=V(100,100,100),V(-100,-100,-100)
 for _,v in m[2] do local pt=V(unpack(v)) lo=lo:Min(pt) hi=hi:Max(pt) end
 local center=(lo+hi)*.5
 for j,v in m[2] do indices[j]=em:AddVertex(V(unpack(v))-center) end
 for _,f in m[3] do
  local id=em:AddTriangle(indices[f[1]],indices[f[2]],indices[f[3]])
  local u={}
  for j=4,8,2 do table.insert(u,em:AddUV(Vector2.new(f[j],1-f[j+1]))) end
  em:SetFaceUVs(id,u)
  local normal=em:AddNormal() em:SetFaceNormals(id,{normal,normal,normal})
 end
 local fixed=A:CreateEditableMeshAsync(Content.fromObject(em),{FixedSize=true}) em:Destroy()
 local p=A:CreateMeshPartAsync(Content.fromObject(fixed))
 p.Name=m[1] p.Position=center p.TextureContent=Content.fromObject(img)
 p.Anchored=true p.CanCollide=false p.CanTouch=false p.CanQuery=false p.Parent=tv
end
tv.WorldPivot=C()
local screens={}
for i,a in {{-15,7.05,12,32},{16,7.05,16,-32},{48,7.05,22,-125}} do
 local cf=C(a[1],a[2],a[3])*R(0,math.rad(a[4]),0)
 local g=tv:Clone() g:PivotTo(cf) g.Parent=show
 box(g,"Bracket",cf*C(0,-.15,0),5.32,.3,4.85,black)
 for _,j in {-1,1} do box(g,"Hanger",cf*C(j*2.53,7.22,-.5),.13,14.52,.19,black) end
 local screen=box(g,"Bulletin",cf*C(0,2.55,2.245),3.72,2.44,.04,black)
 local gui=canvas(screen,480,320)
 local title=text(gui," EMERGENCY ALERT ",0,.24,white,"A32F22")
 local copy=text(gui,"STAY INSIDE",.31,.28,white,black)
 local lower=text(gui,"AWAIT INSTRUCTIONS",.64,.16,amber,black)
 text(gui," CEDAR CO.   •   EBS  7 ",.84,.16,black,cream)
 for k=1,22 do local l=text(gui,"",k/23,.008,black,black) l.BackgroundTransparency=.83 end
 local tracking=text(gui,"",0,.017,white,white)
 tracking.BackgroundTransparency=.75
 local scan=text(gui,"",0,.04,white,white) scan.BackgroundTransparency=.86
 table.insert(screens,{title,copy,lower,scan,glow(screen,"FF6C45",7,.58),tracking})
end
tv:Destroy()
local clocks={}
for _,n in {"Hour","Minute","Second"} do local hand=station.StationClock[n] clocks[n]={hand,hand:GetPivot()} end
local fans,wipers,lamps={},{},{}
for _,p in station:GetDescendants() do if p.Name=="Rotor" then table.insert(fans,{p,p:GetPivot()}) end end
for _,p in yard:GetDescendants() do
 if p.Name=="Wiper" then table.insert(wipers,{p,p:GetPivot()*R(0,0,.96)}) end
 if p.Name=="Indicator" then table.insert(lamps,p) end
end
local rain={}
local rng=Random.new(172)
for i=1,240 do
 local p=box(show,"Rain",C(),.043,rng:NextNumber(.7,1.71),.043,"B4D7DC")
 p.Transparency=.32 p.Material=Enum.Material.Neon
 table.insert(rain,{p,rng:NextNumber(-65,65),rng:NextNumber(0,22),rng:NextNumber(-36,-25),rng:NextNumber(21,35)})
end
local reflections={}
for _,light in yard:GetDescendants() do
 if light.Name=="Headlight" and light:IsA("BasePart") then
  for j=1,11 do
   local distance=j*.57
   local pos=light.Position+light.CFrame.ZVector*distance
   if pos.Z < -34.28 and pos.Z>light.Position.Z then
    local r=box(show,"WetAsphalt",C(pos.X+rng:NextNumber(-.22,.22),-.246,pos.Z),
      rng:NextNumber(.45,1.65),.018,rng:NextNumber(.14,.46),"F6D8A1")
    r.Material=Enum.Material.Neon
    table.insert(reflections,{r,.58+j*.028})
   end
  end
 end
end
local boards={}
for i=1,3 do boards[i]=station.SplitFlap["Status"..i].Paint.Copy end
local people={}
local Cast=require(script.Parent:WaitForChild("CountyCast"))
local flip=R(0,math.pi,0)
local function passenger(name,x,z,yaw,skin,hair,coat,kind,span)
 local g=game.ReplicatedStorage.StandardR6["Actor"..(#people+1)]:Clone()
 local index=#people+1
 g.Name=Cast.profiles[index][1]
 local h=g.Humanoid
 h.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None
 h.AutoRotate=false h.EvaluateStateMachine=false
 g.PrimaryPart=g.HumanoidRootPart
 local n={g=g,base=C(x,kind=="staff" and .57 or 0,z)*R(0,math.rad(yaw),0),kind=kind,span=span or 0,
  y=kind=="sit" and 2.06 or 2,legs={g["Right Leg"],g["Left Leg"]},arms={g["Right Arm"],g["Left Arm"]}}
 local colors=g["Body Colors"]
 colors.HeadColor3=Color3.fromHex(skin) colors.RightArmColor3=colors.HeadColor3 colors.LeftArmColor3=colors.HeadColor3
 colors.TorsoColor3=colors.HeadColor3
 colors.LeftLegColor3=Color3.fromHex(Cast.profiles[index][6]) colors.RightLegColor3=colors.LeftLegColor3
 for _,p in g:GetChildren() do
  if p:IsA("BasePart") then
   p.Anchored=p==g.PrimaryPart p.CanCollide=false p.CanTouch=false p.CanQuery=false
   p.TopSurface=Enum.SurfaceType.Smooth p.BottomSurface=Enum.SurfaceType.Smooth
  end
 end
 local function prop(label,cf,w,height,d,col)
  local p=box(g,label,C(),w,height,d,col)
  p.Massless=true p.Anchored=false
  local joint=Instance.new("Weld") joint.Part0=g.Torso joint.Part1=p joint.C0=flip*C(0,-n.y-1,0)*cf joint.Parent=p
 end
 if kind=="walk" then
  prop("CarryOn",C(1.5,.98,0),.74,1.54,2,"7D5035")
  prop("Handle",C(1.5,1.9,0),.22,.32,.72,black)
  prop("Latch",C(1.5,1.34,1.03),.28,.2,.06,amber)
 elseif kind=="radio" then
  prop("Radio",C(1.5,n.y+2.43,.94),.39,.89,.35,black)
  prop("Aerial",C(1.59,n.y+3.19,.94),.07,.73,.07,black)
 end
 -- Render expressions outside the Humanoid's cached avatar texture.
 local mask=Instance.new("Part")
 mask.Name="FaceLayer" mask.Size=g.Head.Size mask.Transparency=1 mask.Massless=true
 mask.CanCollide=false mask.CanQuery=false mask.CanTouch=false mask.CastShadow=false
 local mesh=g.Head.Mesh:Clone() mesh.Scale*=1.01 mesh.Parent=mask
 local f=g.Head.face f.Parent=mask
 local w=Instance.new("Weld") w.Part0=g.Head w.Part1=mask w.Parent=mask
 mask.Parent=show
 g.Destroying:Once(function() mask:Destroy() end)
 n.look=Cast.new(index,g,f,hair)
 g.PrimaryPart.CFrame=n.base*C(0,n.y+1,0)*flip
 g.Parent=show
 table.insert(people,n)
end
local function pose(joint,relative)
 joint.Transform=joint.C0:Inverse()*flip*relative*flip*joint.C1
end
show:SetAttribute("Cast","Roblox R6")
passenger("Dispatcher",-24.7,17.36,0,"AB7153","302725",teal,"staff")
passenger("Clerk",-38.7,17.36,10,"D09B70","54372A",teal,"staff")
passenger("CountyDeputy",-18,19,32,"D9A373","4D3929","87684D","radio")
passenger("Traveler",18,13,0,"CE9470","4A3027",rust,"sit")
passenger("Traveler",29.07,13,0,"895740","241F1C","BC8B3D","sit")
passenger("Traveler",42,7,180,"D6A37D","61402C",teal,"sit")
passenger("Traveler",51,13,0,"DCB38D","9A998B","515E77","sit")
passenger("Traveler",-37,35,180,"B58160","372F28","827A4E","sit")
passenger("Waiting",13.9,18.3,-136,"C89268","593D2D","8B603F","worry")
passenger("Waiting",-12,15,-45,"86513E","2C2520","C79348","worry")
passenger("Courier",-55,12,0,"AD734E","352522","6D7857","walk",14)
passenger("Traveler",8,3,90,"D0A27B","412C25","9E5743","walk",15)
passenger("Traveler",-48,1,90,"BC865E","2A2422","B99C6C","walk",22)
passenger("Traveler",57,3,0,"E2BA92","533B27","607A7B","walk",14)
passenger("Traveler",-8,35,90,"B06F52","252524","60697C","walk",17)
local messages={{"EMERGENCY ALERT","STAY INSIDE","AWAIT INSTRUCTIONS"},{"WEATHER WARNING","HEAVY RAIN","KEEP AISLES CLEAR"},{"CIVIL DEFENSE","DO NOT TRAVEL","REPORT TO DISPATCH"}}
local states={"BOARDING","HOLD","ON TIME"}
local elapsed,acc,last=0,0,-1
local previousCast
local style=1
local function tickScene(dt)
 local still=player:GetAttribute("HREReducedMotion")==true
 if still and previousCast==style then return end
 local low=player:GetAttribute("HREQuality")=="Low"
 acc+=dt
 if acc<(low and .083 or .041) then return end
 previousCast=still and style or nil
 if not still then elapsed+=acc end
 acc=0
 local t=elapsed
 local sec=math.floor(t)
 if sec~=last then
  last=sec
  local stamp=19*3600+42*60+sec
  for name,pr in clocks do
   local unit=if name=="Second" then 60 elseif name=="Minute" then 3600 else 43200
   pr[1]:PivotTo(pr[2]*R(0,0,-2*math.pi*stamp/unit))
  end
  local active=show:GetAttribute("Broadcast")
  local live={{"WEATHER WARNING","STAY INSIDE","AVOID WINDOWS"},{"PUBLIC SAFETY","CLEAR AISLES","WAIT FOR STAFF"},{"EMERGENCY ALERT","STAY INSIDE","REPORT TO DISPATCH"}}
  local message=live[active] or messages[math.floor(t/7)%3+1]
  for _,a in screens do for j=1,3 do a[j].Text=message[j] end end
  for j,l in boards do l.Text=states[(j-1+math.floor(t/12))%3+1] end
  for _,lamp in lamps do lamp.Color=Color3.fromHex(sec%2==0 and "C67938" or "995D36") end
  show:SetAttribute("StationTime",sec)
 end
 for i,a in screens do
  local phase=(t+.37*i)%7
  a[6].Visible=phase<.48
  a[6].Position=UDim2.fromScale(0,phase*1.95)
  a[4].Position=UDim2.fromScale(0,(t*.39+i*.17)%.95)
  local v=.94+.045*math.sin(t*4+i)-.18*math.exp(-(((t+i)%7-.5)*6)^2)
  a[1].Parent.Brightness=v*1.4 a[5].Brightness=v*.7
 end
 for _,a in fans do a[1]:PivotTo(a[2]*R(0,-t*1.47,0)) end
 for i,a in wipers do a[1]:PivotTo(a[2]*R(0,0,-.97+1.93*math.sin(math.min(1,((t+math.floor((i-1)/2)*.55)%3.8)/1.86)*math.pi)^2)) end
 for i,pr in reflections do
  pr[1].Transparency=pr[2]+.085*math.sin(t*6+i*4)
 end
 for i,a in rain do
  local y=(a[3]-t*a[5])%22
  a[1].CFrame=C(a[2]+y*(.17+.073*math.sin(.68*t)),y,a[4])*R(0,0,-.165)
 end
 for i,n in people do
  local cycle=t*3.7+i local k=n.kind local y=n.y local cf=n.base local stride=0
  if k=="walk" then
   local u=(t*3.4+i*4)%(n.span*2+4)
   local back=u>n.span+2
   local dist=if back then math.max(0,n.span*2+2-u) else math.min(n.span,u)
   local turn=if back then 1+math.clamp((u-2*n.span-2)/2,0,1) else math.clamp((u-n.span)/2,0,1)
   stride=if dist>0 and dist<n.span then math.sin(cycle*1.93)*.43 else 0
   cf=cf*C(0,math.abs(stride)*.29,dist)*R(0,turn*math.pi,0)
  elseif k=="worry" then cf=cf*C(.15*math.sin(cycle*.61),0,0)*R(0,.24*math.sin(cycle*.36),0)
  else cf=cf*C(0,.035*math.sin(cycle*.64),0) end
  local torso=n.g.Torso
  n.g.PrimaryPart.CFrame=cf*C(0,y+1,0)*flip
  local glance=math.max(0,math.cos(t*.73+i*2))^5
  local tilt=(k=="sit" and .23 or .06)+.08*math.sin(cycle*.54)-glance*.31+(i==4 and .26*math.max(0,math.sin(.68*t))^4 or 0)
  pose(torso.Neck,C(0,1,0)*R(tilt,.35*math.sin(cycle*.33)+.22*glance,.045*math.sin(cycle*.4))*C(0,.5,0))
  for j,side in {-1,1} do
   local prefix=j==1 and "Right " or "Left "
   local ang=side*stride-.1
   if k=="sit" then ang=-1.02-.16*math.cos(cycle*.45)
    if i==4 and j==1 then ang-=.94*math.max(0,math.sin(.68*t))^4 end
   elseif k=="worry" and j==2 then ang=-1.5-.81*math.sin(cycle*.34)
   elseif k=="radio" and j==2 then ang=-2.65
   elseif k=="staff" then ang=-.79-.32*math.sin(cycle+j)
   elseif k=="walk" and j==2 then ang=0 end
   pose(torso[prefix.."Hip"],C(side*.5,-1,0)*R(k=="sit" and -math.pi/2 or side*stride,0,0)*C(0,-1,0))
   pose(torso[prefix.."Shoulder"],C(side*1.5,.5,0)*R(ang,0,0)*C(0,-.5,0))
  end
  n.look:pose(t)
 end
end
tickScene(.2)
Run.PreSimulation:Connect(tickScene)
show:SetAttribute("Ready",true)
