--!strict
--[[
	AssetRegistry.luau (0.7.4a)

	Single place that says what each of the owner's original models (A01-A06) is used for.
	The measured facts (size, parts, markers) come from the generated OwnerAssetManifest; this file
	only adds intent:

	  Kind        Collectible  shown for an inventory item (pickups, drops, inventory preview)
	              Decor        shelf / room dressing only, never collectible
	              Furniture    replaces a shelter furniture placeholder (real size)
	              Electronics  analog electronics (real size, may animate)
	              Equipment    survival equipment shown as room dressing (real size)
	  Scale       "Prop" = real size x Config.Assets.PropScale, "Native" = real size
	  ItemIds     inventory items drawn with this model (ItemCatalog ids)
	  AssetKeys   placeholder AssetKeys this model replaces (ItemCatalog / map attributes)
	  Pools       supermarket shelf pools this model may dress (decorative only)
	  Motion      "Hinges" (PropHinges markers), "Clock", "Vcr"
	  FrontYawDegrees  extra turn on top of Config.Assets.ImportFrontYawDegrees, for a model whose
	              front was modelled on the other side (seen live: the CRT faced the wall)
	  Screen      { Part = mesh part name, Image = TextureAssets.Screens key }: an unlit image shown on
	              that part's front face (visual only, 0.7.4b)

	Decorative use never creates loot: shelf dressing is built on each client from these pools and
	has no prompt, no ItemId and no collision.
]]

local Manifest = if script
	then require(script.Parent:WaitForChild("OwnerAssetManifest"))
	else require("./OwnerAssetManifest")

export type Kind = "Collectible" | "Decor" | "Furniture" | "Electronics" | "Equipment"
export type Entry = {
	ModelName: string,
	Kind: Kind,
	Scale: "Prop" | "Native",
	ItemIds: { string }?,
	AssetKeys: { string }?,
	Pools: { string }?,
	Motion: ("Hinges" | "Clock" | "Vcr")?,
	FrontYawDegrees: number?,
	Screen: { Part: string, Image: string }?,
	Note: string?,
}

local ENTRIES: { Entry } = {
	-- A01 Food and Water
	{ ModelName = "A01_01_CannedBeans", Kind = "Collectible", Scale = "Prop", ItemIds = { "canned_beans" }, AssetKeys = { "prop_food_canned_beans" }, Pools = { "canned" } },
	{ ModelName = "A01_02_WaterBottle", Kind = "Collectible", Scale = "Prop", ItemIds = { "water_bottle" }, AssetKeys = { "prop_water_bottle" }, Pools = { "beverages", "water" } },
	{ ModelName = "A01_03_CannedSoup", Kind = "Collectible", Scale = "Prop", ItemIds = { "canned_soup" }, AssetKeys = { "prop_food_canned_soup" }, Pools = { "canned", "soup_dry" } },
	{ ModelName = "A01_04_WaterGallon", Kind = "Collectible", Scale = "Prop", ItemIds = { "water_gallon" }, AssetKeys = { "prop_water_gallon" }, Pools = { "water" } },
	{ ModelName = "A01_05_CerealBox", Kind = "Decor", Scale = "Prop", Pools = { "soup_dry", "snacks" } },
	{ ModelName = "A01_06_CannedMeat", Kind = "Decor", Scale = "Prop", Pools = { "canned" } },
	{ ModelName = "A01_07_Bread", Kind = "Decor", Scale = "Prop", Pools = { "soup_dry", "bakery" } },
	{ ModelName = "A01_08_FoodRation", Kind = "Collectible", Scale = "Prop", ItemIds = { "emergency_ration" }, AssetKeys = { "prop_food_emergency_ration" }, Pools = { "pharmacy" } },
	-- A02 Personal Items
	{ ModelName = "A02_01_Chocolate", Kind = "Collectible", Scale = "Prop", ItemIds = { "chocolate_bar" }, AssetKeys = { "prop_luxury_chocolate_bar" }, Pools = { "snacks", "checkout" } },
	{ ModelName = "A02_02_Coffee", Kind = "Collectible", Scale = "Prop", ItemIds = { "coffee_tin" }, AssetKeys = { "prop_luxury_coffee_tin" }, Pools = { "snacks" } },
	{ ModelName = "A02_03_SodaCan", Kind = "Decor", Scale = "Prop", Pools = { "beverages", "checkout" } },
	{ ModelName = "A02_04_CandyBag", Kind = "Collectible", Scale = "Prop", ItemIds = { "candy_pack" }, AssetKeys = { "prop_luxury_candy_pack" }, Pools = { "snacks", "checkout" } },
	{ ModelName = "A02_05_TeddyBear", Kind = "Decor", Scale = "Native", Pools = { "household", "personal" }, Note = "Also dresses shelter shelves." },
	{ ModelName = "A02_06_Book", Kind = "Decor", Scale = "Prop", Pools = { "household", "personal" } },
	{ ModelName = "A02_07_PlayingCards", Kind = "Decor", Scale = "Prop", Pools = { "household", "checkout", "personal" }, Motion = "Hinges" },
	{ ModelName = "A02_08_CassetteTape", Kind = "Decor", Scale = "Prop", Pools = { "household", "personal" } },
	-- A03 Tools and Materials
	{ ModelName = "A03_01_Toolbox", Kind = "Collectible", Scale = "Prop", ItemIds = { "toolbox" }, AssetKeys = { "prop_tool_toolbox" }, Pools = { "hardware" }, Motion = "Hinges" },
	{ ModelName = "A03_02_Hammer", Kind = "Collectible", Scale = "Prop", ItemIds = { "hammer" }, AssetKeys = { "prop_tool_hammer" }, Pools = { "hardware" } },
	{ ModelName = "A03_03_Screwdriver", Kind = "Decor", Scale = "Prop", Pools = { "hardware" } },
	{ ModelName = "A03_04_Wrench", Kind = "Decor", Scale = "Prop", Pools = { "hardware" } },
	{ ModelName = "A03_05_Crowbar", Kind = "Decor", Scale = "Prop", Pools = { "hardware" }, Note = "No crowbar item exists; decor until the owner adds one." },
	{ ModelName = "A03_06_WoodenPlank", Kind = "Collectible", Scale = "Prop", ItemIds = { "wood_planks" }, AssetKeys = { "prop_material_wood_planks" } },
	{ ModelName = "A03_07_NailsBox", Kind = "Collectible", Scale = "Prop", ItemIds = { "nails_box" }, AssetKeys = { "prop_material_nails_box" }, Pools = { "hardware" }, Motion = "Hinges" },
	{ ModelName = "A03_08_DuctTape", Kind = "Decor", Scale = "Prop", Pools = { "hardware", "household" } },
	{ ModelName = "A03_09_MetalScrap", Kind = "Collectible", Scale = "Prop", ItemIds = { "metal_scrap" }, AssetKeys = { "prop_material_metal_scrap" } },
	{ ModelName = "A03_10_Rope", Kind = "Decor", Scale = "Prop", Pools = { "hardware", "household" } },
	-- A04 Survival Equipment (no matching items yet: room dressing only)
	{ ModelName = "A04_01_BasicBackpack", Kind = "Equipment", Scale = "Native", Pools = { "equipment" } },
	{ ModelName = "A04_02_AdvancedBackpack", Kind = "Equipment", Scale = "Native", Pools = { "equipment" } },
	{ ModelName = "A04_03_Flashlight", Kind = "Decor", Scale = "Prop", Pools = { "household" } },
	{ ModelName = "A04_04_Lantern", Kind = "Equipment", Scale = "Native", Motion = "Hinges", Pools = { "equipment" } },
	{ ModelName = "A04_05_FirstAidKit", Kind = "Decor", Scale = "Prop", Pools = { "pharmacy" }, Motion = "Hinges" },
	{ ModelName = "A04_06_Battery", Kind = "Decor", Scale = "Prop", Pools = { "household", "pharmacy" } },
	{ ModelName = "A04_07_WalkieTalkie", Kind = "Decor", Scale = "Prop", Pools = { "household", "equipment" } },
	{ ModelName = "A04_08_SleepingBag", Kind = "Equipment", Scale = "Native", Pools = { "equipment" } },
	{ ModelName = "A04_09_TravelerPack", Kind = "Equipment", Scale = "Native", Pools = { "equipment" } },
	{ ModelName = "A04_10_MilitaryBackpack", Kind = "Equipment", Scale = "Native", Pools = { "equipment" } },
	{ ModelName = "A04_11_GoldenBackpack", Kind = "Equipment", Scale = "Native", Pools = { "equipment" } },
	-- A05 Household Furniture
	{ ModelName = "A05_01_Sofa", Kind = "Furniture", Scale = "Native", AssetKeys = { "prop_furniture_couch" } },
	{ ModelName = "A05_02_DiningTable", Kind = "Furniture", Scale = "Native", AssetKeys = { "prop_furniture_dining_table" } },
	{ ModelName = "A05_03_WoodenChair", Kind = "Furniture", Scale = "Native", AssetKeys = { "prop_furniture_chair" } },
	{ ModelName = "A05_04_SingleBed", Kind = "Furniture", Scale = "Native", AssetKeys = { "prop_furniture_bed" } },
	{ ModelName = "A05_05_Bookshelf", Kind = "Furniture", Scale = "Native", AssetKeys = { "prop_furniture_bookshelf" } },
	{ ModelName = "A05_06_KitchenCabinet", Kind = "Furniture", Scale = "Native", AssetKeys = { "prop_furniture_kitchen_counter", "prop_shelter_food_cabinet" }, Motion = "Hinges" },
	{ ModelName = "A05_07_Refrigerator", Kind = "Furniture", Scale = "Native", AssetKeys = { "prop_shelter_refrigerator" }, Motion = "Hinges" },
	{ ModelName = "A05_08_Wardrobe", Kind = "Furniture", Scale = "Native", AssetKeys = { "prop_furniture_wardrobe" }, Motion = "Hinges" },
	{ ModelName = "A05_09_CoffeeTable", Kind = "Furniture", Scale = "Native", AssetKeys = { "prop_furniture_coffee_table" } },
	{ ModelName = "A05_10_FloorLamp", Kind = "Furniture", Scale = "Native", AssetKeys = { "prop_furniture_floor_lamp" } },
	-- A06 Analog Technology
	{ ModelName = "A06_01_CRTTelevision", Kind = "Electronics", Scale = "Native", AssetKeys = { "prop_electronics_crt_tv" }, FrontYawDegrees = 180, Screen = { Part = "A06_01_CRTTelevision_Screen", Image = "Broadcast" }, Note = "Its screen faced the wall with the global yaw (live check 2026-12-16)." },
	{ ModelName = "A06_02_AnalogRadio", Kind = "Electronics", Scale = "Native", AssetKeys = { "prop_electronics_radio" } },
	{ ModelName = "A06_03_VHSPlayer", Kind = "Electronics", Scale = "Native", AssetKeys = { "prop_electronics_vhs_player" }, Motion = "Vcr" },
	{ ModelName = "A06_04_VHSTape", Kind = "Decor", Scale = "Prop", Pools = { "household", "personal" } },
	{ ModelName = "A06_05_LandlineTelephone", Kind = "Electronics", Scale = "Native", AssetKeys = { "prop_electronics_telephone" } },
	{ ModelName = "A06_06_WallClock", Kind = "Electronics", Scale = "Native", AssetKeys = { "prop_electronics_wall_clock" }, Motion = "Clock" },
	{ ModelName = "A06_07_SecurityCamera", Kind = "Electronics", Scale = "Native", AssetKeys = { "prop_electronics_security_camera" } },
	{ ModelName = "A06_08_EmergencySpeaker", Kind = "Electronics", Scale = "Native", AssetKeys = { "prop_electronics_emergency_speaker" } },
}

local AssetRegistry = {}
AssetRegistry.Entries = ENTRIES
AssetRegistry.Manifest = Manifest

local byModel: { [string]: Entry } = {}
local byItem: { [string]: Entry } = {}
local byKey: { [string]: Entry } = {}
local pools: { [string]: { string } } = {}
local facts: { [string]: any } = {}

for _, asset in ipairs(Manifest) do
	facts[asset.Name] = asset
end
for _, e in ipairs(ENTRIES) do
	assert(facts[e.ModelName], "AssetRegistry: no owner model named " .. e.ModelName)
	assert(byModel[e.ModelName] == nil, "AssetRegistry: duplicate entry " .. e.ModelName)
	byModel[e.ModelName] = e
	for _, id in ipairs(e.ItemIds or {}) do
		assert(byItem[id] == nil, "AssetRegistry: item mapped twice " .. id)
		byItem[id] = e
	end
	for _, key in ipairs(e.AssetKeys or {}) do
		assert(byKey[key] == nil, "AssetRegistry: AssetKey mapped twice " .. key)
		byKey[key] = e
	end
	for _, pool in ipairs(e.Pools or {}) do
		pools[pool] = pools[pool] or {}
		table.insert(pools[pool], e.ModelName)
	end
end

function AssetRegistry.Get(modelName: string): Entry?
	return byModel[modelName]
end

function AssetRegistry.ForItem(itemId: string): Entry?
	return byItem[itemId]
end

function AssetRegistry.ForAssetKey(assetKey: string): Entry?
	return byKey[assetKey]
end

function AssetRegistry.Facts(modelName: string): any?
	return facts[modelName]
end

function AssetRegistry.Pool(pool: string): { string }
	return pools[pool] or {}
end

function AssetRegistry.PoolNames(): { string }
	local names = {}
	for name in pairs(pools) do
		table.insert(names, name)
	end
	table.sort(names)
	return names
end

-- Size in studs of a model as it will be drawn (scale policy applied), Roblox axes.
function AssetRegistry.SizeStuds(modelName: string, assetsConfig: { StudsPerMeter: number, PropScale: number }): (number, number, number)
	local f = facts[modelName]
	local e = byModel[modelName]
	assert(f and e, "unknown owner model " .. modelName)
	local k = assetsConfig.StudsPerMeter * (if e.Scale == "Prop" then assetsConfig.PropScale else 1)
	return f.SizeM.X * k, f.SizeM.Y * k, f.SizeM.Z * k
end

-- Scale applied to the imported template (which Studio already converted from metres to studs).
function AssetRegistry.TemplateScale(modelName: string, assetsConfig: { PropScale: number }): number
	local e = byModel[modelName]
	return if e and e.Scale == "Prop" then assetsConfig.PropScale else 1
end

return AssetRegistry
