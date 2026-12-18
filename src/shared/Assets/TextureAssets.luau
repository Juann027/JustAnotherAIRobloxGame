--!strict
--[[
	TextureAssets.luau (0.7.4b texture pilot)
	Image asset ids for the owner's textures, imported by the owner with Studio's Asset Manager
	importer on 2026-12-16. Never type an id by hand: import the file and copy the id Studio shows.
	Images uploaded through the Assistant's image upload did not render as textures or decals (seen
	live 2026-12-16) although their files loaded: use the Asset Manager importer.
	Sources: assets/source/textures/ (owner, generated externally); processed files that were uploaded:
	assets/textures/pilot/. MaterialVariants using these ids live in assets/roblox/MaterialService/.
]]

local TextureAssets = {
	Materials = {
		WallpaperOld = {
			Color = "rbxassetid://87656999916144",
			Normal = "rbxassetid://106079318203450",
			Roughness = "rbxassetid://122790259228176",
		},
		WoodFloorWorn = {
			Color = "rbxassetid://71344231307227",
			Normal = "rbxassetid://125194347430242",
			Roughness = "rbxassetid://123003729565173",
		},
		WoodPainted = {
			Color = "rbxassetid://116362780347972",
			Normal = "rbxassetid://132880785488493",
			Roughness = "rbxassetid://135995237330358",
		},
	},
	-- Batch 2 (2026-12-17): the owner imported the generated originals (one colour image per material,
	-- no normal or roughness map yet) through the Asset Manager. Ids copied from the owner's Asset Manager
	-- list; files in assets/textures/batch2/ (normal/rough maps there are processed but not imported).
	-- Applied in 0.7.4c: MaterialVariants assets/roblox/MaterialService/Owner<Key>.model.json, decal cards in the map modules.
	ColorOnly = {
		LinoleumKitchen = "rbxassetid://112576181048980",
		WallPaintPeeling = "rbxassetid://139333887400424",
		CeilingStained = "rbxassetid://129970699953182",
		SidingWeathered = "rbxassetid://110620606091962",
		RoofShingles = "rbxassetid://74725145350089",
		AsphaltCracked = "rbxassetid://124471256475750", -- unused: rejected by the owner on the map (2026-12-17)
		CinderblockPainted = "rbxassetid://89222003298728",
		CeilingTiles = "rbxassetid://125561341991634",
		MetalRusty = "rbxassetid://131079839135218",
		Plywood = "rbxassetid://135537293427468",
		Cardboard = "rbxassetid://76013034835836",
		DirtDeadGrass = "rbxassetid://112823666958082", -- unused: rejected by the owner on the map (2026-12-17)
	},
	Decals = {
		NoticeEmergency = "rbxassetid://79150163456522",
		TapeX = "rbxassetid://94706217150074",
		WaterStain = "rbxassetid://107883951675181",
		-- batch 2, imported as the full 1024 square (transparent margins kept)
		AisleSign1 = "rbxassetid://113164536957114",
		AisleSign2 = "rbxassetid://131149230345603",
		AisleSign3 = "rbxassetid://82329690277491",
		AisleSign4 = "rbxassetid://92600630710932",
		AisleSign5 = "rbxassetid://124705190445757",
		PriceStrip = "rbxassetid://73524229304704",
		MissingPoster = "rbxassetid://131623813245244",
		SprayDoNotOpen = "rbxassetid://70922637597251",
		FloorFootprints = "rbxassetid://93058308009869",
		HandprintsGlass = "rbxassetid://103472519744186",
	},
	Screens = {
		Broadcast = "rbxassetid://73087593060920",
	},
}

return TextureAssets
