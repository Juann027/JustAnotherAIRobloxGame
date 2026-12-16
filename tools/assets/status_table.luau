--[[
	status_table.luau (0.7.4a)
	Prints the per-model status table for docs/assets/OWNER_ASSET_STATUS.md.
	  lune run tools/assets/status_table.luau > /tmp/table.md
	Status words: disponível (FBX in the repo, no use yet), preparado (registered and wired, waiting for
	the Studio import), importado (a .rbxm with uploaded MeshParts is in assets/roblox/OwnerAssets; still
	needs a look in Studio before anyone calls it integrated). integrado / bloqueado come from LIVE below:
	the result of the last Play session in Studio, written by hand after that check. Update LIVE when you
	check again.
]]
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local Manifest = require("../../src/shared/Assets/OwnerAssetManifest")
local Registry = require("../../src/shared/Assets/AssetRegistry")
local Config = require("../../src/shared/Config")
local MapKit = require("../../src/server/Map/MapKit")
local ShelterMap = require("../../src/server/Map/ShelterMap")
local SupermarketMap = require("../../src/server/Map/SupermarketMap")
local AssembleMap = require("../../src/server/Map/AssembleMap")
local Kit = MapKit({ Instance = roblox.Instance, Vector3 = roblox.Vector3, CFrame = roblox.CFrame, Color3 = roblox.Color3, Enum = roblox.Enum, UDim2 = roblox.UDim2, Font = roblox.Font })
local map = AssembleMap(Kit, ShelterMap, SupermarketMap, Config.World)
local spots, pools = {}, {}
for _, d in map:GetDescendants() do
  local k = d:GetAttribute("OwnerPivot") and d:GetAttribute("AssetKey")
  if k then spots[k] = (spots[k] or 0) + 1 end
  local p = d:GetAttribute("DecorPool")
  if p then pools[p] = (pools[p] or 0) + 1 end
end
-- Last live check in Studio (Play, client view, build/owner_synced.rbxl). A model counts as integrated
-- when the client actually had it in the world: on a pickup, a map spot or a shelf.
local LIVE = {
  Date = "2026-12-16",
  Blocked = {
    A04_02_AdvancedBackpack = "1,97 stud de altura; as 6 prateleiras de equipamento com altura útil têm 1,90 (as outras 2 têm 0,55). Precisa de uma prateleira mais alta ou de outra escala.",
    A04_09_TravelerPack = "2,12 stud de altura; as 6 prateleiras de equipamento com altura útil têm 1,90 (as outras 2 têm 0,55). Precisa de uma prateleira mais alta ou de outra escala.",
  },
}
local kindPt = { Collectible = "Coletável", Decor = "Decoração", Furniture = "Móvel", Electronics = "Eletrônico", Equipment = "Equipamento" }
print("| Modelo | Lote | Tipo | Onde aparece no jogo | Status |")
print("|---|---|---|---|---|")
for _, a in Manifest do
  local e = Registry.Get(a.Name)
  local uses = {}
  if e.ItemIds then table.insert(uses, "item `" .. table.concat(e.ItemIds, "`, `") .. "` (onde o item aparece no mundo + prévia no inventário)") end
  for _, key in e.AssetKeys or {} do
    if spots[key] then table.insert(uses, string.format("`%s` (%d no mapa)", key, spots[key])) end
  end
  if e.Pools then
    local ps = {}
    for _, p in e.Pools do table.insert(ps, string.format("%s (%d)", p, pools[p] or 0)) end
    table.insert(uses, "prateleiras: " .. table.concat(ps, ", "))
  end
  if e.Motion then table.insert(uses, "suporte a animação: " .. e.Motion) end
  local status = #uses > 0 and "preparado" or "disponível"
  local dir = string.match(a.Source, "Survival_Horror_Assets_Roblox/([^/]+)/") or a.Batch
  if fs.isFile("assets/roblox/OwnerAssets/" .. dir .. "/" .. a.Name .. ".rbxm") then
    status = "importado (falta conferir no Studio)"
    if LIVE.Blocked[a.Name] then
      status = "**bloqueado**: " .. LIVE.Blocked[a.Name]
    elseif LIVE.Date then
      status = "integrado (visto no Studio em " .. LIVE.Date .. ")"
    end
  end
  print(string.format("| %s | %s | %s | %s | %s |", a.Name, a.Batch, kindPt[e.Kind], #uses > 0 and table.concat(uses, "; ") or "sem lugar no mapa ainda", status))
end
