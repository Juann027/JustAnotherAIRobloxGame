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
