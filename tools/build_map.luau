--[[
	tools/build_map.luau (0.7.2)
	Regenerates map/AuthoredMap.rbxm from the Luau map modules in src/server/Map.
	Rojo maps that file to Workspace.AuthoredMap (see default.project.json).

	Usage (from the repository root):
	  lune run tools/build_map.luau
]]

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local Config = require("../src/shared/Config")
local MapKit = require("../src/server/Map/MapKit")
local ShelterMap = require("../src/server/Map/ShelterMap")
local SupermarketMap = require("../src/server/Map/SupermarketMap")
local AssembleMap = require("../src/server/Map/AssembleMap")
local TextureAssets = require("../src/shared/Assets/TextureAssets")

local Kit = MapKit({
	Instance = roblox.Instance,
	Vector3 = roblox.Vector3,
	CFrame = roblox.CFrame,
	Color3 = roblox.Color3,
	Enum = roblox.Enum,
	UDim2 = roblox.UDim2,
	Font = roblox.Font,
	Textures = TextureAssets, -- 0.7.4b: owner texture ids (living room pilot)
})

local map = AssembleMap(Kit, ShelterMap, SupermarketMap, Config.World)

local parts, lightsOn = 0, 0
for _, d in map:GetDescendants() do
	if d:IsA("BasePart") then
		parts += 1
	elseif d:IsA("Light") then
		lightsOn += 1
	end
end

if not fs.isDir("map") then
	fs.writeDir("map")
end
fs.writeFile("map/AuthoredMap.rbxm", roblox.serializeModel({ map }))
print(string.format("Wrote map/AuthoredMap.rbxm (%d parts, %d lights)", parts, lightsOn))
