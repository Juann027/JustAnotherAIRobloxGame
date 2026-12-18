-- Integration harness for the fixture adapter. Bind mock services through injection.
local policy = require("../src/shared/HRELighting")
local adapter = require("../src/client/HREFixtures")
local root, area, folder = {}, {}, {}
local part = {Name="FluorescentTube",Position={X=0,Y=10,Z=0}}
local original = {Name="SurfaceLight",ClassName="SurfaceLight",Enabled=true,
    Brightness=1.1,Parent=part,Range=22,Face="Bottom",Angle=120,Color="white"}
local attached, available = true, true
function root:FindFirstChild(name)
    if name=="AuthoredMap" then return self end
    if name=="Supermarket" and available then return area end
end
function area:FindFirstChild(name) assert(name=="Lighting") return folder end
function folder:GetChildren() return {part} end
function part:GetChildren() return {original} end
function part:GetAttribute(k) if k=="LightGroup" then return "Supermarket" end return true end
function part:IsA(k) return k=="BasePart" end
function part:IsDescendantOf(r) return r==root and attached end
function original:IsA(k) return k==self.ClassName end
function original:GetAttribute(k) if k=="BaseBrightness" then return 1.1 end end
local live, created = 0,0
local last
local function make(kind)
    assert(kind=="SurfaceLight")
    live,created=live+1,created+1
    last={Destroy=function(self) assert(not self.gone) self.gone=true live=live-1 end}
    return last
end
local update,clear=adapter.new(policy,root,make)
local function tick()
    update(0.1,{X=0,Y=3,Z=0},true,"High",2,false,0.38)
    assert(original.Brightness==1.1 and original.Parent==part)
end
for i=1,15 do tick() end
assert(created==1 and live==1 and last.Parent==part and last.Brightness>0)
assert(last.Face=="Bottom" and last.Angle==120 and last.Shadows==false)
original.Enabled=false
tick()
assert(live==0 and not original.Enabled)
original.Enabled=true
tick()
assert(live==1)
attached=false
tick()
assert(live==0)
attached=true
tick()
assert(live==1)
available=false
for i=1,7 do tick() end
assert(live==0)
available=true
for i=1,7 do tick() end
assert(live==1)
clear()
clear()
assert(live==0)
print("Fixture lifecycle OK")

-- INC-17: a fixture behind a wall is not reinforced; the check follows the 0.5 s index.
local wall, asked = false, 0
local function see(fixture, at)
    asked = asked+1
    assert(fixture==part and at.Y==3)
    return not wall
end
local update2,clear2 = adapter.new(policy,root,make,see)
local function tick2() update2(0.1,{X=0,Y=3,Z=0},true,"High",2,false,0.38) end
for i=1,6 do tick2() end
assert(live==1 and asked>0)
wall = true
for i=1,6 do tick2() end
assert(live==0)
wall = false
for i=1,6 do tick2() end
assert(live==1)
local before = asked
for i=1,4 do tick2() end
assert(asked-before<=1) -- not every frame
part.Position = {X=200,Y=10,Z=0}
before = asked
for i=1,6 do tick2() end
assert(asked==before and live==0) -- far fixtures are not ray-tested
part.Position = {X=0,Y=10,Z=0}
clear2()
assert(live==0)
print("Fixture line of sight OK")
