local data = game:GetService("ReplicatedStorage"):WaitForChild("L01Data")
while #data.Value<1000 do task.wait() end
workspace:WaitForChild("TestFloor")
local A=game:GetService("AssetService")
local d=game:GetService("HttpService"):JSONDecode(game.ReplicatedStorage.L01Data.Value)
local V=Vector3.new
local function pose(x,y,z,a) return CFrame.new(x,y,z)*CFrame.Angles(0,math.rad(a),0) end
local out=Instance.new("Folder") out.Name="L01_Studio"
local atlas=assert(A:CreateEditableImage({Size=Vector2.new(256,128)}))
for j,h in ipairs(d.pixels) do
 atlas:DrawRectangle(Vector2.new(((j-1)%8)*32,(3-math.floor((j-1)/8))*32),Vector2.new(32,32),Color3.fromHex(h),0,Enum.ImageCombineType.Overwrite)
end
local buf=atlas:ReadPixelsBuffer(Vector2.zero,atlas.Size)
local checks={}
local templates={}
local refs={atlas}
local solid={[1]=true,[5]=true,[6]=true,[7]=true,[11]=true,[13]=true,[14]=true,[15]=true,[20]=true,[21]=true,[22]=true,[23]=true,[24]=true,[25]=true}
for k,m in ipairs(d.mesh) do
 local i,n,org,vs,fs=table.unpack(m)
 local meta=d.meta[tostring(i)]
 local model=templates[i]
 if not model then
  model=Instance.new("Model") model.Name=meta.name model.WorldPivot=CFrame.identity templates[i]=model
  checks[i]={name=meta.name,tri=0,meshes=0,uvErrors=0,pivot=0,tex=0,solid=0}
 end
 local ck=checks[i]
 local em=assert(A:CreateEditableMesh(),n)
 local lo,hi=V(1e5,1e5,1e5),V(-1e5,-1e5,-1e5)
 for _,v in ipairs(vs) do local p=V(unpack(v)) lo=lo:Min(p) hi=hi:Max(p) end
 local mid=(lo+hi)/2
 local verts={}
 for j,v in ipairs(vs) do verts[j]=em:AddVertex(V(unpack(v))-mid) end
 local uvs={}
 for _,f in ipairs(fs) do
  local face=em:AddTriangle(verts[f[1]],verts[f[2]],verts[f[3]])
  local ids={}
  local cell=nil
  for j=4,8,2 do
   local uv=Vector2.new(f[j],1-f[j+1])
   local x,y=math.floor(256*uv.X),math.floor(128*uv.Y)
   local ix=math.floor(x/32)+8*(3-math.floor(y/32))+1
   local off=4*(y*256+x)
   if (cell and cell~=ix) or string.format("%02X%02X%02X",buffer.readu8(buf,off),buffer.readu8(buf,off+1),buffer.readu8(buf,off+2))~=d.pixels[ix] then ck.uvErrors+=1 end
   cell=ix
   if not uvs[uv] then uvs[uv]=em:AddUV(uv) end
   table.insert(ids,uvs[uv])
  end
  em:SetFaceUVs(face,ids)
  local normal=em:AddNormal()
  em:SetFaceNormals(face,{normal,normal,normal})
 end
 local fixed=assert(A:CreateEditableMeshAsync(Content.fromObject(em),{FixedSize=true}),n)
 em:Destroy()
 em=fixed
 table.insert(refs,em)
 local o=A:CreateMeshPartAsync(Content.fromObject(em),{CollisionFidelity=Enum.CollisionFidelity.Box})
 o.Name=n o.TextureContent=Content.fromObject(atlas) o.Anchored=true o.Color=Color3.new(1,1,1)
 o.CanCollide=solid[i]==true or (i==3 and n:find("Jamb")~=nil)
 o.CanTouch=false o.CanQuery=o.CanCollide
 o.CFrame=CFrame.new(mid) o.PivotOffset=CFrame.new(V(unpack(org))-mid)
 o.Parent=model
 local p=meta.pivots[n] local expected=p and V(p[1],p[3],-p[2])/.28 or Vector3.zero
 ck.pivot=math.max(ck.pivot,(o:GetPivot().Position-expected).Magnitude)
 ck.tri+=#em:GetFaces() ck.meshes+=1
 if o.TextureContent.Object==atlas then ck.tex+=1 end
 if o.CanCollide then ck.solid+=1 end
end
for i,model in ipairs(templates) do
 local meta=d.meta[tostring(i)] local c=checks[i] local q=meta.dim
 local cf,sz=model:GetBoundingBox()
 c.scale=(sz-V(q[1],q[3],q[2])/.28).Magnitude
 c.origin=(cf.Position-V(0,sz.Y/2,0)).Magnitude
 c.swing=0
 for _,part in ipairs(model:GetChildren()) do
  if meta.pivots[part.Name] then
   local pivot=part:GetPivot() local orig=part.CFrame
   local rot=i==29 and CFrame.Angles(.6,0,0) or CFrame.Angles(0,1.22,0)
   part:PivotTo(pivot*rot)
   assert((part:GetPivot().Position-pivot.Position).Magnitude<.0001)
   part:PivotTo(pivot)
   assert((part.Position-orig.Position).Magnitude<.0001)
   c.swing+=1
  end
 end
 c.pass=c.scale<.001 and c.origin<.001 and c.pivot<.001 and c.tri==meta.tris and c.meshes==meta.meshes and c.uvErrors==0 and c.tex==c.meshes
end
local layout={}
local function set(i,x,y,z,a,s) table.insert(layout,{i,x,y,z,a or 0,s or 1}) end
for z=-22,38,12 do
 for _,x in {-50,-30,-10,10,30,50} do
  if not (x==-30 and z==14) then set(26,x,14.09,z) end
 end
end
for _,x in {-40,-26} do
 set(1,x,0,20)
 set(2,x-1.7,4.04,20.81,0,.72)
 set(19,x+2.43,4.04,20.83,0,.69)
 set(7,x,0,15.6)
end
set(16,-39,4.6,9.7) set(18,-26,4.3,9.7)
set(14,-44,0,11) set(15,-21,0,11)
set(13,-53,0,30,90)
set(27,-53,11.1,30)
for _,x in {-42,-24,-15} do set(5,x,0,25,90) end
for _,x in {18,27,42,51} do
 set(6,x,0,7,180)
 set(6,x,0,13)
end
for _,x in {-55,-46,-37} do set(6,x,0,35,180) end
set(17,61.1,4.4,22,-90)
set(20,21,0,59,180)
set(30,26,4.2,62.95,180)
set(22,32,0,63.12,180)
set(28,38.4,8.32,62.8,180)
set(29,38.4,4.2,62.75,180)
set(11,8,0,20,-34)
set(6,48,0,61,180)
set(6,13,0,61,180)
set(16,46,4.65,63.07,180)
d.layout=layout
for _,p in ipairs(d.layout) do
 local o=templates[p[1]]:Clone()
 if p[6]~=1 then o:ScaleTo(p[6]) end
 o:PivotTo(pose(p[2],p[3],p[4],p[5])) o.Parent=out
end
out:SetAttribute("Metrics",game:GetService("HttpService"):JSONEncode(checks))
out.Parent=workspace
for _,o in out:GetChildren() do
 local i=tonumber(o.Name:sub(5,6))
 if i==21 or i==22 or i==25 then
  for _,p in o:GetChildren() do if p.Name==o.Name or p.Name:find("Glass") then p.CanCollide=false p.CanQuery=false end end
  local function box(x,y,a,h,depth)
   local p=Instance.new("Part") p.Name="QA_Collider" p.Size=V(a,h,depth)/.28
   p.CFrame=o:GetPivot()*CFrame.new(x/.28,y/.28,0)
   p.Transparency=1 p.Anchored=true p.CanTouch=false p.Parent=o
  end
  if i==25 then
   box(0,.558,3.36,1.116,.595) box(0,2.862,3.36,.996,.22)
   for _,sign in {-1,1} do box(sign*1.185,1.74,.99,1.248,.22) end
  else
   local width=i==21 and 1.68 or 2.8
   for _,sign in {-1,1} do box(sign*(width-.11)/2,1.14,.11,2.28,.225) end
   box(0,2.82,width,1.08,.225)
  end
 end
end

out:SetAttribute("Ready",true)
print("L01 Studio QA",#checks,#out:GetChildren())
