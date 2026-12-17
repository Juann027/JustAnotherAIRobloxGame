local H = require("../src/shared/HREProfiles")
local room = {RoomType="LivingRoom", Bounds={CenterOffset={X=-20,Y=6,Z=13},Size={X=24,Y=10,Z=22}}}
local config = {World={ShelterOrigin={X=0,Y=0,Z=260}},Shelter={Rooms={room}}}
local pos = {X=-20,Y=6,Z=273}
assert(H.room(config,pos)==room)
pos.Y = 12
assert(H.room(config,pos)==nil)
pos.Y = 6
room.RoomType="Garden"
assert(H.room(config,pos)==nil)
assert(H.resolve("DayZero",room)=="Supermarket")
assert(H.resolve("Night",room)=="Interior")
assert(H.resolve("Night")=="Night" and H.resolve("Day")=="Day")
assert(H.resolve("MatchEnd",room)==nil and H.resolve(nil)==nil)
local a,b = {0},{0}
for i=1,30 do H.blend(a,{1},1/30,false) end
H.blend(b,{1},1,false)
assert(math.abs(a[1]-b[1])<0.000001 and a[1]<1 and a[1]>0.98)
assert(H.blend(a,{0},0,true)[1]==0)
for i=1,500 do
    local v = H.power(i/10,false)
    assert(v>=0.94 and v<=1 and H.power(i,true)==1)
end
for _,p in pairs(H.profiles) do assert(#p==9 and p[9]<0.25) end
assert(H.quality.Low.lines==0 and not H.quality.Low.bloom and H.quality.Ultra.shadows)
print("HRE logic OK")

room.RoomType="Kitchen"
local function sample(x,y)
    local r,w = H.room(config,{X=x,Y=y,Z=273})
    return r,w
end
local r,w=sample(-9,6)
assert(r==room and w==0.5)
local _,edge=sample(-8,6)
assert(edge==0 and sample(-7.99,6)==nil)
local _,full=sample(-20,6)
assert(full==1)
assert(H.resolve("Night",room)=="Kitchen")
local mid=H.sample("Night","Kitchen",w,{})
for i,v in ipairs(mid) do
    assert(math.abs(v-(H.profiles.Night[i]+H.profiles.Kitchen[i])/2)<1e-6)
end
local lower={FloorId="basement",RoomType="Workshop",Bounds={
    CenterOffset={X=-20,Y=-6,Z=13},Size={X=24,Y=10,Z=22}}}
table.insert(config.Shelter.Rooms,lower)
assert(sample(-20,-6)==lower and sample(-20,0)==nil and sample(-20,6)==room)
assert(H.resolve("Day",lower)=="Basement")
assert(H.resolve("Day",{RoomType="MainBedroom"})=="Bedroom")
assert(H.resolve("Day",{RoomType="Garage"})=="Garage")
assert(H.resolve("DayZero",lower)=="Supermarket")
print("Volume boundaries OK")
local c=require("../src/shared/Config")
local o=c.World.ShelterOrigin
for _,r in ipairs(c.Shelter.Rooms) do
 if r.Bounds then
 local b=r.Bounds.CenterOffset
 local found,w=H.room(c,{X=o.X+b.X,Y=o.Y+b.Y,Z=o.Z+b.Z})
 if r.FloorId~="exterior" then assert(r==found) else assert(not found) end
 end
end

local A = require("../src/shared/HREAnalog")
for _,q in ipairs({"Low","Medium","High","Ultra"}) do
    local f,b=A.sample(q,1,true,true,true)
    assert(f==nil and b==nil)
    f,b=A.sample(q,1,false,false,false)
    assert(f==nil and b==nil)
end
local f,b=A.sample("Low",1,false,true,true)
assert(f==nil and b==nil)
f,b=A.sample("Medium",1,false,true,true)
assert(f==6 and b==nil)
f,b=A.sample("High",1,false,true,true)
assert(f==9 and b>0 and b<1)
f,b=A.sample("Ultra",2,false,true,true)
assert(f==24 and b==nil)
for i=0,2048 do
    local x,y=A.offset(i)
    assert(x<=0 and y<=0 and x>-128 and y>-128)
    assert(x~=A.offset(i+1))
end
print("HRE analog OK")
