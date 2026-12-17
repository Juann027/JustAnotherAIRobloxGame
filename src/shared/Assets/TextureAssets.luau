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
	Decals = {
		NoticeEmergency = "rbxassetid://79150163456522",
		TapeX = "rbxassetid://94706217150074",
		WaterStain = "rbxassetid://107883951675181",
	},
	Screens = {
		Broadcast = "rbxassetid://73087593060920",
	},
}

return TextureAssets
