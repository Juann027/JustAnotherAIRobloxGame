-- Client-side wardrobe for posed classic R6 models, +Z facing the viewer.
local Cast={}
local C,R,V=CFrame.new,CFrame.Angles,Vector2.new
local ink,ivory,gold,navy="28262A","EADAB9","DAA455","28394A"
-- Role, haircut, outerwear, fabric, trim, pants, expression, accessory
Cast.profiles={
 {"Dispatch","Crop","Service","33716D",ivory,navy,"Alert","Tie"},
 {"TicketAgent","Bob","Service","316568",ivory,navy,"Tired","Glasses"},
 {"Deputy","Campaign","Uniform","977957","594534","433D36","Stern","Mustache"},
 {"MillHand","Part","Flannel","994634","532C2C","394E60","Worried","Watch"},
 {"Student","Puffs","Varsity","325649","E6CF98","39465D","Alert","Letter"},
 {"Nurse","Pony","Windbreaker","3D797C","D1CCBD","34465D","Tired","Bag"},
 {"Retiree","Part","Cardigan","576183","B3AD98","514840","Worried","Glasses"},
 {"Hiker","Knit","Puffer","6E713D","B0975D","464044","Alert","Scarf"},
 {"Reporter","Bob","Denim","44617B","D7BE98","6D5142","Worried","Camera"},
 {"Mechanic","Crop","Work","AB763B","5F412B","333B46","Stern","Patch"},
 {"Courier","Cap","Work","4B654C","DFB359","4B4133","Tired","Patch"},
 {"Rancher","Western","Denim","4C6679","BB7750","534438","Stern","Mustache"},
 {"Backpacker","Knit","Windbreaker","B48636","374E67","334559","Alert","Bag"},
 {"Commuter","Pony","Cardigan","783E49","BC9274","333748","Worried","Scarf"},
 {"Driver","Cap","Flannel","435570","202E3B","454642","Tired","Glasses"},
}
local cache={}
local atlas=assert(game:GetService("AssetService"):CreateEditableImage({Size=V(1024,1024)}))
local nextTile=0
local function face(mood,detail,closed)
 local key=mood..((detail=="Glasses" or detail=="Mustache") and detail or "")..tostring(closed)
 if cache[key] then return cache[key] end
 local image=assert(game:GetService("AssetService"):CreateEditableImage({Size=V(256,256)}))
 local function line(x,y,a,b,w,col)
  for i=-w,w do image:DrawLine(V(x,y+i),V(a,b+i),Color3.fromHex(col or ink),0,Enum.ImageCombineType.Overwrite) end
 end
 local function rect(x,y,w,h)
  image:DrawRectangle(V(x,y),V(w,h),Color3.fromHex(ink),0,Enum.ImageCombineType.Overwrite)
 end
 for _,s in {-1,1} do
  local x=128+s*44
  local stern=mood=="Stern"
  line(128+s*18,stern and 93 or 69,128+s*74,stern and 75 or (mood=="Alert" and 76 or 88),5)
  if closed then line(x-14,128,x+14,128,4)
  else rect(x-8,mood=="Tired" and 118 or 105,16,mood=="Tired" and 19 or 32) end
  if detail=="Glasses" then
   rect(x-34,96,68,5) rect(x-34,147,68,5) rect(x-34,96,5,53) rect(x+29,96,5,53) rect(116,110,24,5)
  elseif detail=="Mustache" then line(128,159,128+s*42,169,7,"49352B") end
  if mood=="Alert" then rect(111,166,34,21)
  elseif stern then line(128,187,128+s*30,186,4)
  else line(128,172,128+s*35,mood=="Tired" and 178 or 186,5) end
 end
 local offset=V(nextTile%4,math.floor(nextTile/4))
 atlas:WritePixelsBuffer(offset*256,V(256,256),image:ReadPixelsBuffer(V(0,0),V(256,256)))
 image:Destroy()
 cache[key]=offset/4
 nextTile+=1
 return cache[key]
end

function Cast.new(index,rig,decal,hair)
 local name,cut,style,cloth,trim,pants,mood,detail=unpack(Cast.profiles[index])
 -- Classic Shirt and Pants are composited by Roblox.
 local open,blink=face(mood,detail,false),face(mood,detail,true)
 decal.ColorMapContent=Content.fromObject(atlas)
 decal.UVScale=V(.25,.25)
 -- Face animation only.
 local speaking=face("Alert","Tie",false)
 local self={}
 function self:pose(t)
  local shut=(t+index*1.72)%(3.25+index%5*.42)<.145
  local chat=(index==4 or index==6 or index==9 or index==10) and (t+index*3)%11<2.2 and math.sin(t*16+index)>.15
  local offset=shut and blink or chat and speaking or open
  if decal.UVOffset~=offset then decal.UVOffset=offset end
 end
 return self
end
return Cast
