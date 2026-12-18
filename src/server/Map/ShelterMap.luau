--!nocheck
--[[
	ShelterMap.luau (0.7.2)
	Authored three-floor suburban house + residential property, built in LOCAL coordinates
	(house centre at 0,0,0; +Z = street side). MapKit.translate moves it to Config.World.ShelterOrigin.

	Floor levels (walkable surfaces):  Basement -10.5 | Ground 1.5 | Upper 12.5 | Yard 0.5
	Footprint: house X[-32,32] Z[-24,24]; attached garage X[-56,-32] Z[-4,24]; property X/Z +-88/78.

	Output layout under the returned Model "Shelter":
	  Architecture/   walls, slabs, roof, stairs (static art)
	  Furniture/      static props
	  Exterior/       yard, fences, porch, street dressing
	  Lighting/       fixtures (LightGroup attributes drive runtime lighting profiles)
	  Gameplay/       anchors read by WorldBuilder: Doors, Windows, Barriers, RoomStates,
	                  StorageAnchors, NPCAnchors, Spawns, Interactables
]]

return function(Kit, parent)
	local R = Kit.R
	local Vector3, CFrame, Enum = R.Vector3, R.CFrame, R.Enum
	local C, P, M = Kit.C, Kit.Props, Enum.Material
	local V = Vector3.new
	local rad = math.rad

	local GY, UY, BY, YARD = 1.5, 12.5, -10.5, 0.5
	local GCEIL, UCEIL, BCEIL = 11.5, 23.5, 0.5
	local EXT_T, INT_T = 1, 0.6
	local DOOR_W, DOOR_H = 4.6, 8

	local root = Kit.model("Shelter", parent)
	local arch = Kit.folder("Architecture", root)
	local furn = Kit.folder("Furniture", root)
	local ext = Kit.folder("Exterior", root)
	local lights = Kit.folder("Lighting", root)
	local gp = Kit.folder("Gameplay", root)
	local doorsF = Kit.folder("Doors", gp)
	local windowsF = Kit.folder("Windows", gp)
	local barriersF = Kit.folder("Barriers", gp)
	local statesF = Kit.folder("RoomStates", gp)
	local storageF = Kit.folder("StorageAnchors", gp)
	local npcF = Kit.folder("NPCAnchors", gp)
	local spawnF = Kit.folder("Spawns", gp)
	local interF = Kit.folder("Interactables", gp)

	local function doorway(name, axis, fixed, c, floorY)
		return { c = c, w = DOOR_W, b = floorY, t = floorY + DOOR_H, name = name, axis = axis, fixed = fixed, floorY = floorY }
	end

	------------------------------------------------------------------------------------------
	-- SLABS (structure + finishes). Stair openings are real holes in the slabs.
	------------------------------------------------------------------------------------------
	local UP_STAIR = { x0 = 3.2, x1 = 7.7, zFoot = 6, steps = 14, tread = 1.3 } -- ascends toward -Z
	local UP_HOLE = { 3, 8, 6 - 14 * 1.3, 6 }
	local DN_STAIR = { x0 = -7.7, x1 = -3.2, zFoot = 8.2, steps = 15, tread = 1.2 } -- basement->ground, ascends toward -Z
	local DN_HOLE = { -8, -3, 8.2 - 15 * 1.2, 8.2 }

	-- basement floor
	Kit.slab(arch, "BasementFloor", -32.5, 32.5, -24.5, 24.5, BY - 1, BY, {}, C.ConcreteDark, M.Concrete)
	-- ground slab (basement ceiling) + ground finishes
	Kit.slab(arch, "GroundSlab", -32.5, 32.5, -24.5, 24.5, BCEIL, GY - 0.2, { DN_HOLE }, C.Ceiling, M.Concrete)
	local function finish(name, x0, x1, z0, z1, y, color, mat, holes)
		Kit.slab(arch, name, x0, x1, z0, z1, y - 0.2, y, holes or {}, color, mat)
	end
	finish("Floor_LivingRoom", -31.5, -8, 2, 23.5, GY, C.WoodFloor, M.WoodPlanks)
	finish("Floor_DiningRoom", -31.5, -8, -23.5, 2, GY, C.WoodFloor, M.WoodPlanks)
	finish("Floor_Hall", -8, 8, -23.5, 23.5, GY, C.WoodFloorDark, M.WoodPlanks, { DN_HOLE })
	finish("Floor_Kitchen", 8, 31.5, -23.5, -4, GY, C.Linoleum, M.CeramicTiles)
	finish("Floor_Nook", 8, 22, -4, 10, GY, C.Linoleum, M.CeramicTiles)
	finish("Floor_Pantry", 22, 31.5, -4, 10, GY, C.Linoleum, M.CeramicTiles)
	finish("Floor_Storage", 8, 31.5, 10, 23.5, GY, C.Concrete, M.Concrete)
	-- upper slab (ground ceiling) + upper finishes
	Kit.slab(arch, "UpperSlab", -32.5, 32.5, -24.5, 24.5, GCEIL, UY - 0.2, { UP_HOLE }, C.Ceiling, M.Plaster)
	finish("Floor_MainBedroom", -31.5, -8, -23.5, 0, UY, C.Carpet, M.Carpet)
	finish("Floor_Office", -31.5, -8, 0, 23.5, UY, C.CarpetBlue, M.Carpet)
	finish("Floor_UpperHall", -8, 8, -23.5, 23.5, UY, C.WoodFloor, M.WoodPlanks, { UP_HOLE })
	finish("Floor_SecondaryBedroom", 8, 31.5, -23.5, 0, UY, C.Carpet, M.Carpet)
	finish("Floor_GuestBedroom", 8, 31.5, 0, 23.5, UY, Kit.rgb(116, 104, 96), M.Carpet)
	-- upper ceiling / attic floor
	Kit.slab(arch, "AtticSlab", -32.5, 32.5, -24.5, 24.5, UCEIL, UCEIL + 0.7, {}, C.Ceiling, M.Plaster)

	------------------------------------------------------------------------------------------
	-- STAIRCASES (individual steps, closed stringers, railings, smoothing ramps)
	------------------------------------------------------------------------------------------
	Kit.stairsZ(arch, "StairsToUpperFloor", {
		x0 = UP_STAIR.x0, x1 = UP_STAIR.x1, zFoot = UP_STAIR.zFoot, dir = -1, yBottom = GY, yTop = UY,
		steps = UP_STAIR.steps, tread = UP_STAIR.tread, railX = { UP_STAIR.x0 + 0.2 }, body = C.Trim,
	})
	Kit.stairsZ(arch, "StairsToBasement", {
		x0 = DN_STAIR.x0, x1 = DN_STAIR.x1, zFoot = DN_STAIR.zFoot, dir = -1, yBottom = BY, yTop = GY,
		steps = DN_STAIR.steps, tread = DN_STAIR.tread, railX = { DN_STAIR.x1 - 0.2 }, body = C.Concrete, treadColor = C.WoodDark,
	})
	-- guard rails around the slab openings (entries left open at the -Z ends)
	Kit.rail(arch, "UpperLandingRail_W", V(3, UY, UP_HOLE[3] + 0.4), V(3, UY, UP_HOLE[4]), 3.2, C.WoodDark)
	Kit.rail(arch, "UpperLandingRail_S", V(3, UY, UP_HOLE[4]), V(7.7, UY, UP_HOLE[4]), 3.2, C.WoodDark)
	Kit.rail(arch, "BasementOpeningRail_E", V(-3, GY, DN_HOLE[3] + 0.4), V(-3, GY, DN_HOLE[4]), 3.2, C.WoodDark)
	Kit.rail(arch, "BasementOpeningRail_S", V(-7.7, GY, DN_HOLE[4]), V(-3, GY, DN_HOLE[4]), 3.2, C.WoodDark)
	-- stairwell skirt wall on the basement side of the basement stair (keeps the under-stair void closed)
	Kit.box(arch, "BasementStairSkirt", V(-3.2, BY, DN_HOLE[3]), V(-2.9, BY + 2.2, DN_HOLE[4]), C.Concrete, M.Concrete)

	------------------------------------------------------------------------------------------
	-- EXTERIOR WALLS (foundation band + siding per floor, all openings cut through)
	------------------------------------------------------------------------------------------
	local FRONT_DOOR = { c = 0, w = 4.2, b = GY, t = GY + 7.8 }
	local BACK_DOOR = { c = 26, w = 4.2, b = GY, t = GY + 7.8 }
	local LIVING_WIN = { c = -20, w = 7, b = GY + 3, t = GY + 8 }
	local BEDROOM_WIN = { c = -20, w = 6, b = UY + 3, t = UY + 8 }
	local GARAGE_PASS = { c = 6.5, w = DOOR_W, b = GY, t = GY + DOOR_H }

	local function win(c, w, floorY, sill, h)
		return { c = c, w = w, b = floorY + sill, t = floorY + sill + h }
	end
	local frontOpen = {
		FRONT_DOOR, LIVING_WIN, win(20, 6, GY, 3.5, 4.5), -- storage room
		win(-20, 6, UY, 3, 5), win(20, 6, UY, 3, 5), win(0, 3, UY, 4, 3.5),
	}
	local backOpen = {
		BACK_DOOR, win(16, 5, GY, 4, 4), win(-20, 7, GY, 3, 5),
		BEDROOM_WIN, win(20, 6, UY, 3, 5),
	}
	local westOpen = { GARAGE_PASS, win(-14, 5, GY, 3.5, 4.5), win(-12, 5, UY, 3.5, 4.5), win(12, 5, UY, 3.5, 4.5) }
	local eastOpen = { win(17, 5, GY, 3.5, 4.5), win(3, 3, GY, 5, 3), win(-14, 5, GY, 3.5, 4.5), win(-12, 5, UY, 3.5, 4.5), win(12, 5, UY, 3.5, 4.5) }

	local function copyList(list)
		local out = {}
		for i, o in ipairs(list) do
			out[i] = { c = o.c, w = o.w, b = o.b, t = o.t }
		end
		return out
	end
	local function extWall(name, axis, fixed, a0, a1, openings)
		Kit.wall(arch, name .. "_Basement", axis, fixed, a0, a1, BY - 1, BCEIL, EXT_T, {}, C.ConcreteDark, M.Concrete)
		Kit.wall(arch, name .. "_Foundation", axis, fixed, a0, a1, BCEIL, GY + 0.1, EXT_T + 0.2, copyList(openings), C.Foundation, M.Concrete)
		Kit.wall(arch, name .. "_Ground", axis, fixed, a0, a1, GY + 0.1, UY - 0.2, EXT_T, copyList(openings), C.Siding, M.WoodPlanks)
		Kit.wall(arch, name .. "_Band", axis, fixed, a0, a1, UY - 0.2, UY + 0.3, EXT_T + 0.25, copyList(openings), C.Trim, M.Wood)
		Kit.wall(arch, name .. "_Upper", axis, fixed, a0, a1, UY + 0.3, UCEIL + 0.7, EXT_T, copyList(openings), C.Siding, M.WoodPlanks)
	end
	extWall("ExtFront", "X", 24, -32.5, 32.5, frontOpen)
	extWall("ExtBack", "X", -24, -32.5, 32.5, backOpen)
	extWall("ExtWest", "Z", -32, -23.5, 23.5, westOpen)
	extWall("ExtEast", "Z", 32, -23.5, 23.5, eastOpen)
	-- corner boards
	for _, cx in ipairs({ -32, 32 }) do
		for _, cz in ipairs({ -24, 24 }) do
			Kit.box(arch, "CornerBoard", V(cx - 0.7, GY, cz - 0.7), V(cx + 0.7, UCEIL + 0.7, cz + 0.7), C.Trim, M.Wood)
		end
	end

	-- decorative static windows (everything except the two gameplay windows)
	local function decoWindows(list, axis, fixed, skip)
		for i, o in ipairs(list) do
			if not skip[o] then
				Kit.staticWindow(arch, string.format("Win_%s%d_%d", axis, math.floor(fixed), i), axis, fixed, o.c, o.b, EXT_T, o.w, o.t - o.b, (i % 4) == 0)
			end
		end
	end
	decoWindows(frontOpen, "X", 24, { [FRONT_DOOR] = true, [LIVING_WIN] = true })
	decoWindows(backOpen, "X", -24, { [BACK_DOOR] = true, [BEDROOM_WIN] = true })
	decoWindows(westOpen, "Z", -32, { [GARAGE_PASS] = true })
	decoWindows(eastOpen, "Z", 32, {})

	------------------------------------------------------------------------------------------
	-- INTERIOR WALLS & DOORWAYS
	------------------------------------------------------------------------------------------
	local doorways = {} -- roomId -> doorway spec used by barriers

	local function intWall(name, axis, fixed, a0, a1, y0, y1, openings, color)
		Kit.wall(arch, name, axis, fixed, a0, a1, y0, y1, INT_T, openings, color or C.InteriorWall, M.Plaster)
		for i, o in ipairs(openings) do
			Kit.casing(arch, name .. "_Casing" .. i, axis, fixed, o.c, o.w, o.b, o.t, INT_T, C.Trim)
		end
	end

	-- Ground floor
	doorways.living_room = doorway("Living", "Z", -8, 16.5, GY)
	doorways.blocked_room = doorway("Dining", "Z", -8, -19.5, GY)
	doorways.storage_room = doorway("Storage", "Z", 8, 14.5, GY)
	doorways.kitchen = doorway("Kitchen", "Z", 8, -19, GY)
	doorways.pantry = doorway("Pantry", "Z", 22, 3, GY)
	doorways.garage = { c = GARAGE_PASS.c, w = GARAGE_PASS.w, b = GY, t = GY + DOOR_H, axis = "Z", fixed = -32, floorY = GY }
	intWall("HallWall_W_Ground", "Z", -8, -23.5, 23.5, GY, GCEIL, { doorways.living_room, doorways.blocked_room }, C.Wallpaper)
	intWall("HallWall_E_Ground", "Z", 8, -23.5, 23.5, GY, GCEIL, { doorways.storage_room, doorways.kitchen }, C.Wallpaper)
	intWall("LivingDiningWall", "X", 2, -31.5, -8.3, GY, GCEIL, {}, C.InteriorWallGreen)
	intWall("StorageWall_S", "X", 10, 8.3, 31.5, GY, GCEIL, {}, C.InteriorWall)
	intWall("PantryWall_W", "Z", 22, -4, 9.7, GY, GCEIL, { doorways.pantry }, C.InteriorWall)
	intWall("PantryWall_N", "X", -4, 22.3, 31.5, GY, GCEIL, {}, C.InteriorWall)
	Kit.casing(arch, "GaragePassCasing", "Z", -32, GARAGE_PASS.c, GARAGE_PASS.w, GY, GY + DOOR_H, EXT_T, C.Trim)

	-- Upper floor
	doorways.bedroom = doorway("MainBedroom", "Z", -8, -17.5, UY)
	doorways.office = doorway("Office", "Z", -8, 16.5, UY)
	doorways.secondary_bedroom = doorway("SecondaryBedroom", "Z", 8, -19.5, UY)
	doorways.guest_bedroom = doorway("GuestBedroom", "Z", 8, 14.5, UY)
	intWall("HallWall_W_Upper", "Z", -8, -23.5, 23.5, UY, UCEIL, { doorways.bedroom, doorways.office }, C.InteriorWallRose)
	intWall("HallWall_E_Upper", "Z", 8, -23.5, 23.5, UY, UCEIL, { doorways.secondary_bedroom, doorways.guest_bedroom }, C.InteriorWallRose)
	intWall("UpperDivider_W", "X", 0, -31.5, -8.3, UY, UCEIL, {}, C.InteriorWallBlue)
	intWall("UpperDivider_E", "X", 0, 8.3, 31.5, UY, UCEIL, {}, C.InteriorWallGreen)

	-- Basement
	doorways.materials_storage = doorway("Materials", "Z", -8, 16, BY)
	doorways.electrical_room = doorway("Electrical", "Z", -8, -19, BY)
	doorways.workshop = doorway("Workshop", "X", 8, -20, BY)
	doorways.infirmary = doorway("Infirmary", "Z", 8, 16, BY)
	doorways.water_reservoir = doorway("Reservoir", "Z", 8, 0, BY)
	doorways.reinforced_shelter = doorway("Shelter", "Z", 8, -16, BY)
	intWall("BasementWall_W", "Z", -8, -23.5, 23.5, BY, BCEIL, { doorways.materials_storage, doorways.electrical_room }, C.Concrete)
	intWall("BasementWall_E", "Z", 8, -23.5, 23.5, BY, BCEIL, { doorways.infirmary, doorways.water_reservoir, doorways.reinforced_shelter }, C.Concrete)
	intWall("BasementDiv_W1", "X", 8, -31.5, -8.3, BY, BCEIL, { doorways.workshop }, C.Concrete)
	intWall("BasementDiv_W2", "X", -8, -31.5, -8.3, BY, BCEIL, {}, C.Concrete)
	intWall("BasementDiv_E1", "X", 8, 8.3, 31.5, BY, BCEIL, {}, C.Concrete)
	intWall("BasementDiv_E2", "X", -8, 8.3, 31.5, BY, BCEIL, {}, C.Concrete)

	------------------------------------------------------------------------------------------
	-- GARAGE (attached, single storey)
	------------------------------------------------------------------------------------------
	Kit.slab(arch, "GarageFloor", -56.5, -32.5, -4.5, 24.5, YARD, GY, {}, C.Concrete, M.Concrete)
	local garageDoor = { c = -44, w = 14, b = GY, t = GY + 9 }
	Kit.wall(arch, "GarageFront", "X", 24, -56.5, -32.5, YARD, 13.3, EXT_T, { garageDoor }, C.Siding, M.WoodPlanks)
	Kit.wall(arch, "GarageBack", "X", -4, -56.5, -32.5, YARD, 13.3, EXT_T, {}, C.Siding, M.WoodPlanks)
	Kit.wall(arch, "GarageWest", "Z", -56, -4, 24, YARD, 13.3, EXT_T, { win(10, 5, GY, 4, 3.5) }, C.Siding, M.WoodPlanks)
	Kit.staticWindow(arch, "GarageWindow", "Z", -56, 10, GY + 4, EXT_T, 5, 3.5, true)
	Kit.box(arch, "GarageRoof", V(-57.5, 13.3, -5.5), V(-32, 14.1, 25.5), C.Roof, M.RoofShingles)
	Kit.box(arch, "GarageCeiling", V(-55.5, 12.6, -3.5), V(-32.5, 13.3, 23.5), C.Ceiling, M.Plaster)
	-- closed, dented roll-up door (segmented)
	for i = 0, 5 do
		Kit.part(arch, "RollUpDoorPanel" .. i, V(14, 1.45, 0.3), CFrame.new(-44, GY + 0.75 + i * 1.5, 24.2) * CFrame.Angles(rad(if i == 2 then 3 else 0), 0, 0), C.White:Lerp(C.Metal, 0.3), M.Metal)
	end

	------------------------------------------------------------------------------------------
	-- ROOF (gable, ridge along X) + porch roof
	------------------------------------------------------------------------------------------
	local eaveY, ridgeY, eaveZ = UCEIL + 0.3, UCEIL + 9.3, 26.5
	for s = -1, 1, 2 do
		local a, b = V(0, eaveY, s * eaveZ), V(0, ridgeY, 0)
		local len = (b - a).Magnitude
		Kit.part(arch, "RoofPlane" .. (if s > 0 then "S" else "N"), V(68, 0.9, len), CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, 0.45, 0), C.Roof, M.RoofShingles)
		Kit.part(arch, "Fascia" .. s, V(68, 1.0, 0.4), CFrame.new(0, eaveY - 0.1, s * eaveZ), C.Trim, M.Wood)
	end
	Kit.part(arch, "RidgeCap", V(68.4, 0.6, 1.4), CFrame.new(0, ridgeY + 0.75, 0), C.Roof:Lerp(C.Black, 0.2), M.Slate)
	-- gable end triangles (WedgePart: high at local +Z)
	local gableH = ridgeY - (UCEIL + 0.7)
	for _, gx in ipairs({ -32, 32 }) do
		Kit.part(arch, "GableN", V(EXT_T, gableH, 24), CFrame.new(gx, UCEIL + 0.7 + gableH / 2, -12), C.Siding, M.WoodPlanks, { Class = "WedgePart" })
		Kit.part(arch, "GableS", V(EXT_T, gableH, 24), CFrame.new(gx, UCEIL + 0.7 + gableH / 2, 12) * CFrame.Angles(0, rad(180), 0), C.Siding, M.WoodPlanks, { Class = "WedgePart" })
	end
	-- storytelling: tarp nailed over storm damage on the north roof plane
	Kit.part(arch, "RoofTarp", V(12, 0.15, 9), CFrame.lookAt(V(14, eaveY + (eaveZ - 14.8) * (ridgeY - eaveY) / eaveZ, -14.8), V(14, ridgeY, 0)) * CFrame.new(0, 0.97, 0), Kit.rgb(62, 92, 120), M.Fabric)
	-- chimney
	Kit.box(arch, "Chimney", V(-26, UCEIL, -6), V(-22, ridgeY + 4, -2), C.Brick, M.Brick)

	------------------------------------------------------------------------------------------
	-- FRONT PORCH, BACK STOOP
	------------------------------------------------------------------------------------------
	Kit.box(ext, "FrontPorchDeck", V(-11, YARD, 24.5), V(11, GY, 32), C.WoodLight, M.WoodPlanks, { Attributes = { PropertyZone = "front_porch" } })
	Kit.box(ext, "FrontPorchStep", V(-3.5, YARD, 32), V(3.5, YARD + 0.5, 33.4), C.Concrete, M.Concrete)
	for _, px in ipairs({ -10.5, -3.5, 3.5, 10.5 }) do
		Kit.box(ext, "PorchPost", V(px - 0.35, GY, 31.2), V(px + 0.35, GY + 9.5, 31.9), C.Trim, M.Wood)
	end
	Kit.part(ext, "PorchRoof", V(23, 0.6, 9), CFrame.new(0, GY + 10, 28) * CFrame.Angles(rad(-8), 0, 0), C.Roof, M.RoofShingles)
	Kit.rail(ext, "PorchRail_W", V(-10.5, GY, 31.5), V(-3.5, GY, 31.5), 2.8, C.Trim)
	Kit.rail(ext, "PorchRail_E", V(3.5, GY, 31.5), V(10.5, GY, 31.5), 2.8, C.Trim)
	Kit.rail(ext, "PorchRail_SideW", V(-10.5, GY, 25), V(-10.5, GY, 31.5), 2.8, C.Trim)
	Kit.rail(ext, "PorchRail_SideE", V(10.5, GY, 25), V(10.5, GY, 31.5), 2.8, C.Trim)
	P.chair(ext, CFrame.new(7, GY, 27) * CFrame.Angles(0, rad(200), 0), C.TrimDirty, true)
	Kit.box(ext, "BackStoop", V(22, YARD, -28.5), V(30, GY, -24.5), C.Concrete, M.Concrete)
	Kit.box(ext, "BackStoopStep", V(23, YARD, -29.8), V(29, YARD + 0.5, -28.5), C.Concrete, M.Concrete)

	------------------------------------------------------------------------------------------
	-- PROPERTY: yard ground with house cut-out, paths, fences, invisible boundary
	------------------------------------------------------------------------------------------
	Kit.slab(ext, "YardGround", -180, 180, -120, 180, -0.5, YARD, {
		{ -32.5, 32.5, -24.5, 24.5 },
		{ -56.5, -32.5, -4.5, 24.5 },
	}, C.Grass, M.Grass, { Attributes = { PropertyZone = "residential_property" } })
	Kit.box(ext, "FrontPath", V(-2.5, YARD, 33.4), V(2.5, YARD + 0.08, 78), C.Pavement, M.Pavement)
	Kit.box(ext, "Driveway", V(-52, YARD, 24.5), V(-36, YARD + 0.08, 78), C.Pavement:Lerp(C.Asphalt, 0.35), M.Concrete)
	Kit.box(ext, "BackPath", V(23.5, YARD, -48), V(28.5, YARD + 0.08, -29.8), C.Pavement, M.Pavement)
	-- dry, patchy lawn sections for an abandoned look
	local seed = 11
	local function rnd()
		seed = (seed * 1103515245 + 12345) % 2147483648
		return seed / 2147483648
	end
	for i = 1, 26 do
		local x, z = -84 + rnd() * 168, -74 + rnd() * 148
		if not (x > -60 and x < 36 and z > -30 and z < 36) then
			Kit.part(ext, "DryPatch" .. i, V(4 + rnd() * 9, 0.06, 3 + rnd() * 8), CFrame.new(x, YARD + 0.03, z) * CFrame.Angles(0, rnd() * 3, 0), C.GrassDry, M.Ground, { CanCollide = false, CastShadow = false, CanQuery = false })
		end
	end
	-- the street (outside the property boundary; visible, not reachable)
	Kit.box(ext, "Street", V(-180, YARD, 84), V(180, YARD + 0.08, 104), C.Asphalt, M.Asphalt)
	Kit.box(ext, "Curb", V(-180, YARD, 82), V(180, YARD + 0.35, 84), C.Pavement, M.Concrete)
	for i = -7, 7 do
		Kit.part(ext, "LaneDash", V(5, 0.05, 0.5), CFrame.new(i * 20, YARD + 0.1, 94), C.Hazard:Lerp(C.Pavement, 0.4), M.SmoothPlastic, { CanCollide = false, CanQuery = false })
	end
	-- low picket fence with collapsed / missing sections (NOT supernatural-proof)
	local fenceIdx = 0
	local function fenceRun(a, b, gaps)
		local dir = (b - a)
		local len = dir.Magnitude
		local unit = dir.Unit
		local step = 1.2
		local n = math.floor(len / step)
		for i = 0, n do
			local t = i * step
			local skip = false
			for _, g in ipairs(gaps or {}) do
				if t >= g[1] and t <= g[2] then
					skip = true
				end
			end
			if not skip then
				local pos = a + unit * t
				local lean = if (i % 17) == 5 then 18 else 0
				Kit.part(ext, "Picket", V(0.45, 3.2, 0.2), CFrame.lookAt(pos + V(0, YARD + 1.6, 0), pos + V(0, YARD + 1.6, 0) + unit) * CFrame.Angles(0, rad(90), 0) * CFrame.Angles(rad(lean), 0, 0), C.Fence, M.Wood, { CanCollide = false })
			end
		end
		fenceIdx += 1
		for _, h in ipairs({ 1.0, 2.4 }) do
			local railStart = 0
			local cuts = gaps or {}
			local bounds = {}
			for _, g in ipairs(cuts) do
				table.insert(bounds, { railStart, g[1] })
				railStart = g[2]
			end
			table.insert(bounds, { railStart, len })
			for _, seg in ipairs(bounds) do
				local s0, s1 = seg[1], seg[2]
				if s1 - s0 > 0.5 then
					local p0, p1 = a + unit * s0, a + unit * s1
					local mid = (p0 + p1) / 2 + V(0, YARD + h, 0)
					local f = Kit.part(ext, "FenceRail" .. fenceIdx, V(0.25, 0.35, s1 - s0), CFrame.lookAt(mid, mid + unit), C.Fence:Lerp(C.Black, 0.1), M.Wood)
					f:SetAttribute("AssetKey", "prop_exterior_low_fence")
					f:SetAttribute("SupernaturalProof", false)
				end
			end
		end
	end
	fenceRun(V(-88, 0, -78), V(88, 0, -78), { { 70, 79 } })
	fenceRun(V(-88, 0, -78), V(-88, 0, 78), { { 40, 46 } })
	fenceRun(V(88, 0, -78), V(88, 0, 78), { { 100, 108 } })
	fenceRun(V(-88, 0, 78), V(-4, 0, 78), { { 35, 53 } }) -- driveway gap is the collapsed section
	fenceRun(V(4, 0, 78), V(88, 0, 78), {})
	-- invisible property boundary (keeps players on the property; expedition is gate-only)
	Kit.blocker(ext, "PropertyBoundary_N", V(-92, -1, -82), V(92, 40, -80))
	Kit.blocker(ext, "PropertyBoundary_S", V(-92, -1, 80), V(92, 40, 82))
	Kit.blocker(ext, "PropertyBoundary_W", V(-92, -1, -82), V(-90, 40, 82))
	Kit.blocker(ext, "PropertyBoundary_E", V(90, -1, -82), V(92, 40, 82))

	-- expedition departure gate (front walkway)
	local gate = Kit.model("ExpeditionGateModel", ext)
	for _, gx in ipairs({ -3.2, 3.2 }) do
		Kit.box(gate, "GatePost", V(gx - 0.4, YARD, 77.6), V(gx + 0.4, YARD + 4.6, 78.4), C.Fence:Lerp(C.Black, 0.2), M.Wood)
	end
	local gatePart = Kit.part(interF, "ExpeditionDepartureGate", V(5.8, 3.4, 0.3), CFrame.new(0, YARD + 2.0, 78), C.Fence, M.WoodPlanks, {
		Attributes = { Interactable = true, PropertyZone = "expedition_gate", AssetKey = "prop_exterior_expedition_gate" },
	})
	gatePart.Name = "ExpeditionDepartureGate"
	Kit.part(gate, "Mailbox", V(1.2, 1.2, 2.2), CFrame.new(5.6, YARD + 3.6, 79), C.MetalDark, M.Metal)
	Kit.box(gate, "MailboxPost", V(5.4, YARD, 78.8), V(5.8, YARD + 3, 79.2), C.Wood, M.Wood)

	------------------------------------------------------------------------------------------
	-- BACKYARD PRODUCTION AREAS, SIDE YARDS & STORYTELLING
	------------------------------------------------------------------------------------------
	local garden = Kit.model("GardenArea", ext)
	garden:SetAttribute("RoomId", "garden_area")
	for i = 0, 2 do
		local gz = -52 + i * 5
		Kit.box(garden, "RaisedBedFrame" .. i, V(-40, YARD, gz), V(-22, YARD + 1.2, gz + 3.4), C.WoodDark, M.WoodPlanks)
		Kit.box(garden, "RaisedBedSoil" .. i, V(-39.6, YARD + 0.4, gz + 0.4), V(-22.4, YARD + 1.3, gz + 3.0), C.Dirt, M.Ground)
		for j = 0, 5 do
			Kit.part(garden, "Sprout", V(0.7, 0.9 + (j % 3) * 0.3, 0.7), CFrame.new(-38 + j * 2.9, YARD + 1.75, gz + 1.7) * CFrame.Angles(0, j, 0), Kit.rgb(92, 118, 70), M.LeafyGrass, { CanCollide = false })
		end
	end
	Kit.box(garden, "ToolShed", V(-52, YARD, -60), V(-44, YARD + 7, -52), C.SidingDark, M.WoodPlanks)
	Kit.part(garden, "ShedRoof", V(9.5, 0.5, 9.5), CFrame.new(-48, YARD + 7.4, -56) * CFrame.Angles(rad(10), 0, 0), C.Roof, M.CorrodedMetal)
	Kit.part(garden, "WateringCan", V(1, 0.9, 0.6), CFrame.new(-21, YARD + 0.45, -46), C.Metal, M.Metal)

	local water = Kit.model("WaterCollectionArea", ext)
	water:SetAttribute("RoomId", "water_collection_area")
	for i = 0, 2 do
		P.barrel(water, CFrame.new(24 + i * 4, YARD, -48), Kit.rgb(72, 102, 132))
	end
	for _, pxz in ipairs({ { 21, -54 }, { 37, -54 }, { 21, -42 }, { 37, -42 } }) do
		Kit.box(water, "CatcherPost", V(pxz[1] - 0.3, YARD, pxz[2] - 0.3), V(pxz[1] + 0.3, YARD + 7, pxz[2] + 0.3), C.Wood, M.Wood)
	end
	Kit.part(water, "RainTarp", V(16.5, 0.15, 12.5), CFrame.new(29, YARD + 6.4, -48) * CFrame.Angles(rad(9), 0, 0), Kit.rgb(70, 96, 118), M.Fabric)
	Kit.box(water, "Downspout", V(31.2, YARD, -24.9), V(31.8, UCEIL, -24.3), C.Metal, M.Metal)

	-- side yards & dressing
	Kit.box(ext, "Woodpile", V(-70, YARD, -20), V(-62, YARD + 2.4, -16), C.WoodDark, M.WoodPlanks)
	Kit.box(ext, "ACUnit", V(33.5, YARD, -8), V(37, YARD + 3, -4), C.Metal, M.DiamondPlate)
	for i = 0, 1 do
		Kit.part(ext, "TrashCan", V(2.6, 3.6, 2.6), CFrame.new(-60 + i * 3.2, YARD + 1.8, 10 + i * 0.4) * CFrame.Angles(0, 0, rad(if i == 1 then 82 else 0)), C.MetalDark, M.CorrodedMetal, { Shape = Enum.PartType.Cylinder })
	end
	P.debris(ext, V(-58, YARD, 14), 4, 10, 3, { C.Cardboard, C.Plastic, C.MetalDark })
	-- abandoned sedan in the driveway (door left open)
	local car = Kit.model("AbandonedSedan", ext)
	Kit.part(car, "Body", V(7, 2.2, 15), CFrame.new(-44, YARD + 2.0, 46), Kit.rgb(98, 104, 92), M.Metal)
	Kit.part(car, "Cabin", V(6.4, 2.0, 7.5), CFrame.new(-44, YARD + 4.0, 45), Kit.rgb(70, 78, 82), M.Glass, { Transparency = 0.25 })
	for _, wxz in ipairs({ { -47.6, 41 }, { -40.4, 41 }, { -47.6, 51.5 }, { -40.4, 51.5 } }) do
		Kit.part(car, "Wheel", V(1.2, 2.6, 2.6), CFrame.new(wxz[1], YARD + 1.3, wxz[2]), C.Black, M.Rubber, { Shape = Enum.PartType.Cylinder })
	end
	Kit.part(car, "OpenDoor", V(0.3, 2.2, 3.6), CFrame.new(-49.4, YARD + 2.6, 42.6) * CFrame.Angles(0, rad(-50), 0), Kit.rgb(98, 104, 92), M.Metal)
	-- clothesline & toppled bicycle
	for _, cz in ipairs({ -66, -58 }) do
		Kit.box(ext, "ClothesPole", V(56.7, YARD, cz - 0.3), V(57.3, YARD + 6, cz + 0.3), C.Metal, M.Metal)
	end
	Kit.box(ext, "Clothesline", V(56.95, YARD + 5.8, -66), V(57.05, YARD + 5.9, -58), C.White, M.Fabric, { CanCollide = false })
	Kit.part(ext, "HangingSheet", V(0.08, 3, 3.5), CFrame.new(57, YARD + 4.3, -61), C.White:Lerp(C.Cardboard, 0.3), M.Fabric, { CanCollide = false })
	Kit.part(ext, "BikeFrame", V(4, 0.25, 1.4), CFrame.new(14, YARD + 0.15, 44) * CFrame.Angles(0, rad(30), 0), C.FabricRed, M.Metal, { CanCollide = false })
	-- dead tree
	Kit.box(ext, "DeadTreeTrunk", V(52, YARD, 40), V(54.4, YARD + 14, 42.4), C.WoodDark, M.Wood)
	Kit.part(ext, "DeadTreeBranch1", V(0.8, 7, 0.8), CFrame.new(55.5, YARD + 14.5, 41) * CFrame.Angles(0, 0, rad(-40)), C.WoodDark, M.Wood)
	Kit.part(ext, "DeadTreeBranch2", V(0.7, 6, 0.7), CFrame.new(50.6, YARD + 13, 41.4) * CFrame.Angles(rad(15), 0, rad(45)), C.WoodDark, M.Wood)

	-- low-detail neighbouring houses beyond the boundary (silhouettes only)
	local function neighbour(cx, cz, w, d, h, col)
		local n = Kit.model("NeighbourHouse", ext)
		Kit.box(n, "Body", V(cx - w / 2, YARD - 0.5, cz - d / 2), V(cx + w / 2, YARD + h, cz + d / 2), col, M.WoodPlanks)
		local a, b = V(cx, YARD + h, cz + d / 2 + 1.5), V(cx, YARD + h + 7, cz)
		Kit.part(n, "RoofS", V(w + 2, 0.8, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), C.Roof, M.RoofShingles)
		local a2 = V(cx, YARD + h, cz - d / 2 - 1.5)
		Kit.part(n, "RoofN", V(w + 2, 0.8, (b - a2).Magnitude), CFrame.lookAt((a2 + b) / 2, b), C.Roof, M.RoofShingles)
		for i = -1, 1, 2 do
			Kit.part(n, "BoardedWindow", V(5, 3, 0.3), CFrame.new(cx + i * w / 4, YARD + h * 0.55, cz + d / 2 + 0.1), C.Wood, M.WoodPlanks)
		end
	end
	neighbour(-140, 20, 40, 34, 13, Kit.rgb(140, 132, 118))
	neighbour(140, 10, 44, 36, 22, Kit.rgb(120, 130, 134))
	neighbour(-60, 140, 46, 32, 13, Kit.rgb(132, 120, 110))
	neighbour(60, 142, 42, 34, 22, Kit.rgb(150, 146, 132))

	------------------------------------------------------------------------------------------
	-- GAMEPLAY RIGS: exterior doors, gameplay windows
	------------------------------------------------------------------------------------------
	Kit.doorRig(doorsF, "Door_front_door", "X", 24, FRONT_DOOR.c, GY, EXT_T, {
		id = "front_door", w = 4.0, h = 7.6, inward = V(0, 0, -1), hingeSide = -1,
		color = Kit.rgb(92, 58, 46), assetKey = "prop_shelter_front_door", roomId = "living_room",
	})
	Kit.doorRig(doorsF, "Door_back_door", "X", -24, BACK_DOOR.c, GY, EXT_T, {
		id = "back_door", w = 4.0, h = 7.6, inward = V(0, 0, 1), hingeSide = 1,
		color = Kit.rgb(120, 112, 98), assetKey = "prop_shelter_back_door", roomId = "kitchen",
	})
	local livingWindow = Kit.windowRig(windowsF, "Window_living_room_window", "X", 24, LIVING_WIN.c, LIVING_WIN.b, EXT_T, {
		id = "living_room_window", w = LIVING_WIN.w, h = LIVING_WIN.t - LIVING_WIN.b, inward = V(0, 0, -1),
	})
	Kit.windowRig(windowsF, "Window_bedroom_window", "X", -24, BEDROOM_WIN.c, BEDROOM_WIN.b, EXT_T, {
		id = "bedroom_window", w = BEDROOM_WIN.w, h = BEDROOM_WIN.t - BEDROOM_WIN.b, inward = V(0, 0, 1),
	})

	------------------------------------------------------------------------------------------
	-- ROOM BARRIERS: boarded door exactly inside each locked room's doorway
	------------------------------------------------------------------------------------------
	local BARRIER_ROOMS = {
		{ "blocked_room", "DINING ROOM" }, { "pantry", "PANTRY" }, { "garage", "GARAGE" },
		{ "secondary_bedroom", "BEDROOM 2" }, { "guest_bedroom", "GUEST ROOM" }, { "office", "OFFICE" },
		{ "materials_storage", "MATERIALS" }, { "workshop", "WORKSHOP" }, { "electrical_room", "ELECTRICAL" },
		{ "infirmary", "INFIRMARY" }, { "water_reservoir", "RESERVOIR" }, { "reinforced_shelter", "SHELTER" },
	}
	for _, entry in ipairs(BARRIER_ROOMS) do
		local roomId, label = entry[1], entry[2]
		local d = doorways[roomId]
		local m = Kit.model("Barrier_" .. roomId, barriersF)
		m:SetAttribute("RoomId", roomId)
		local base = Kit.wallFrame(d.axis, d.fixed, d.c, d.floorY)
		local panel = Kit.part(m, "BoardedPanel", V(d.w - 0.1, DOOR_H - 0.1, 0.35), base * CFrame.new(0, DOOR_H / 2, 0), Kit.rgb(88, 70, 56), M.WoodPlanks)
		for i = 1, 3 do
			Kit.part(m, "Plank" .. i, V(d.w + 0.5, 0.8, 0.25), base * CFrame.new(0, 1.6 + i * 1.8, (if i == 2 then -1 else 1) * 0.32) * CFrame.Angles(0, 0, rad((i - 2) * 11 + 4)), Kit.rgb(136, 104, 72), M.WoodPlanks)
		end
		Kit.sign(m, "LockNote", V(2.2, 0.9, 0.05), base * CFrame.new(0, 5.6, 0.47), label .. "\nLOCKED", Kit.rgb(196, 188, 160), Kit.rgb(52, 40, 34), { ppu = 60, face = Enum.NormalId.Back })
		Kit.sign(m, "LockNoteB", V(2.2, 0.9, 0.05), base * CFrame.new(0, 5.6, -0.47), label .. "\nLOCKED", Kit.rgb(196, 188, 160), Kit.rgb(52, 40, 34), { ppu = 60, face = Enum.NormalId.Front })
		panel:SetAttribute("BarrierPanel", true)
	end

	------------------------------------------------------------------------------------------
	-- FURNITURE & ROOM STATES
	------------------------------------------------------------------------------------------
	local function states(roomId)
		local f = Kit.folder(roomId, statesF)
		return {
			Locked = Kit.model("Locked", f),
			Lv1 = Kit.model("Lv1", f),
			Lv2 = Kit.model("Lv2", f),
			Lv3 = Kit.model("Lv3", f),
			Damaged = Kit.model("Damaged", f),
		}
	end
	local function at(x, y, z, yaw)
		return CFrame.new(x, y, z) * CFrame.Angles(0, rad(yaw or 0), 0)
	end

	-- LIVING ROOM (ground, X[-32,-8] Z[2,24])
	P.couch(furn, at(-20, GY, 12, 180), C.Fabric)
	P.rug(furn, at(-20, GY, 16), 12, 8, C.FabricRed)
	P.table(furn, at(-20, GY, 16.5), 5, 3, 1.6, C.WoodDark)
	P.crt(furn, at(-20, GY + 2.4, 22.3, 0))
	Kit.box(furn, "TVStand", V(-23, GY, 21.3), V(-17, GY + 2.4, 23.3), C.WoodDark, M.Wood)
	-- 0.7.4a: owner electronics and lamp (empty spots until the models are imported)
	Kit.ownerSpot(furn, "VHSPlayerSpot", at(-22.1, GY + 2.4, 22.3, 0), "prop_electronics_vhs_player")
	Kit.ownerSpot(furn, "RadioSpot", at(-17.9, GY + 2.4, 22.3, 0), "prop_electronics_radio")
	Kit.ownerSpot(furn, "WallClockSpot", at(-20, GY + 6.2, 2.45, 180), "prop_electronics_wall_clock")
	Kit.ownerSpot(furn, "FloorLampSpot", at(-25.2, GY, 12.6, 180), "prop_furniture_floor_lamp")
	P.chair(furn, at(-12, GY, 20, 220), C.FabricBlue)
	local bookshelf = Kit.model("Bookshelf", furn)
	Kit.box(bookshelf, "Body", V(-31.4, GY, 14), V(-29.8, GY + 7, 20), C.WoodDark, M.Wood)
	Kit.ownerPivot(bookshelf, "prop_furniture_bookshelf", at(-30.8, GY, 17, -90), 6)
	P.boxStack(furn, at(-11, GY, 5), 2)
	Kit.part(furn, "FamilyPhoto", V(2, 1.6, 0.1), CFrame.new(-26, GY + 6, 2.35), C.Wood, M.Wood, { CanCollide = false })
	Kit.part(furn, "DrawnCalendar", V(1.6, 2.2, 0.08), CFrame.new(-14, GY + 5.5, 2.36), C.White, M.SmoothPlastic, { CanCollide = false })

	-- 0.7.4b texture pilot (living room only). The walls are shared with the hall, the dining room and
	-- the outside, so the wallpaper goes on a thin inner lining with the same openings. Floor and trims
	-- use the owner's MaterialVariants (assets/roblox/MaterialService). Visual only: the lining and the
	-- decal cards never collide and never block a focus raycast. Skipped when the builder passes no
	-- texture ids (Kit.R.Textures).
	local TX = R.Textures
	if TX then
		local white = Kit.rgb(255, 255, 255)
		local LT = 0.06
		local lining = Kit.model("LivingRoomLining", arch)
		local liningOpts = { CanCollide = false, CanQuery = false, CastShadow = false, MaterialVariant = "OwnerWallpaperOld" }
		local function hole(o)
			return { { c = o.c, w = o.w, b = o.b, t = o.t } }
		end
		Kit.wall(lining, "Front", "X", 24 - EXT_T / 2 - LT / 2, -31.5, -8.3, GY, GCEIL, LT, hole(LIVING_WIN), white, M.Plaster, liningOpts)
		Kit.wall(lining, "West", "Z", -32 + EXT_T / 2 + LT / 2, 2.3, 23.5, GY, GCEIL, LT, hole(GARAGE_PASS), white, M.Plaster, liningOpts)
		Kit.wall(lining, "Hall", "Z", -8 - INT_T / 2 - LT / 2, 2.3, 23.5, GY, GCEIL, LT, hole(doorways.living_room), white, M.Plaster, liningOpts)
		Kit.wall(lining, "Dining", "X", 2 + INT_T / 2 + LT / 2, -31.5, -8.3, GY, GCEIL, LT, {}, white, M.Plaster, liningOpts)

		local function dress(inst, variant, material)
			if inst:IsA("BasePart") and inst.Material == material then
				inst.MaterialVariant = variant
				inst.Color = white
			end
		end
		for _, p in ipairs(arch:GetChildren()) do
			local n = p.Name
			if string.sub(n, 1, 16) == "Floor_LivingRoom" then
				dress(p, "OwnerWoodFloorWorn", M.WoodPlanks)
			elseif string.sub(n, 1, 26) == "HallWall_W_Ground_Casing1_" or string.sub(n, 1, 17) == "GaragePassCasing_" then
				dress(p, "OwnerWoodPainted", M.Wood)
			end
		end
		for _, p in ipairs(livingWindow:GetChildren()) do
			if string.sub(p.Name, 1, 6) == "Frame_" or p.Name == "Sill" or p.Name == "MeetingRail" then
				dress(p, "OwnerWoodPainted", M.Wood)
			end
		end

		local decals = Kit.model("LivingRoomDecals", furn)
		-- emergency notice on the hall wall, between the doorway and the corner
		Kit.decalCard(decals, "NoticeEmergency", V(-8 - INT_T / 2 - LT - 0.012, GY + 5, 9.5), V(-1, 0, 0), 1.8, 1.8, TX.Decals.NoticeEmergency)
		-- no tape on the window: the owner rejected the XX on the panes (2026-12-17)
		-- water stain on the ceiling, in the corner by the window
		Kit.decalCard(decals, "WaterStain", V(-27.5, GCEIL - 0.015, 19.5), V(0, -1, 0), 3.4, 3.4, TX.Decals.WaterStain)
	end

	-- DINING ROOM (blocked_room, X[-32,-8] Z[-24,2])
	local dining = states("blocked_room")
	P.chair(dining.Locked, at(-22, GY, -8, 30), C.WoodDark, true)
	P.chair(dining.Locked, at(-16, GY, -16, 140), C.WoodDark, true)
	P.debris(dining.Locked, V(-20, GY, -10), 7, 18, 5)
	Kit.part(dining.Locked, "FallenCeilingBoard", V(8, 0.4, 3), CFrame.new(-24, GY + 1.2, -14) * CFrame.Angles(0, rad(20), rad(14)), C.Ceiling, M.Plaster)
	P.table(dining.Lv1, at(-20, GY, -11), 8, 4.5, 3, C.Wood)
	for _, cz in ipairs({ -13.5, -8.5 }) do
		for _, cx in ipairs({ -23, -17 }) do
			P.chair(dining.Lv1, at(cx, GY, cz, if cz < -11 then 180 else 0), C.WoodDark)
		end
	end
	P.shelf(dining.Lv2, at(-30.5, GY, -12, -90), 6, 6, 1.6, 4, C.WoodLight, M.Wood, "personal")
	Kit.box(dining.Lv3, "ReinforcedShutterInside", V(-31.4, GY + 3, -16.5), V(-31.0, GY + 8, -11.5), C.MetalDark, M.DiamondPlate)
	Kit.box(dining.Damaged, "SaggingCeiling", V(-26, GCEIL - 1.4, -10), V(-14, GCEIL - 0.9, -6), C.Ceiling, M.Plaster)

	-- KITCHEN (X[8,32] Z[-24,-4] + nook X[8,22] Z[-4,10]); back door at X=26 keeps a clear swing zone
	P.counter(furn, at(17, GY, -22.4, 180), 9, C.WoodLight)
	Kit.box(furn, "Sink", V(15, GY + 3.0, -23.2), V(18, GY + 3.3, -22), C.Metal, M.Metal)
	P.counter(furn, at(30.3, GY, -11, 90), 10, C.WoodLight)
	Kit.box(furn, "Stove", V(29.2, GY, -19), V(31.5, GY + 3.1, -16.1), C.White, M.Metal)
	P.table(furn, at(14, GY, 2), 4.5, 4.5, 2.9, C.WoodLight)
	P.chair(furn, at(14, GY, -0.6, 180))
	P.chair(furn, at(14, GY, 4.8, 0), nil, true)
	Kit.box(furn, "UpperCabinets", V(18.6, GY + 6, -23.5), V(21.5, GY + 8.5, -22.3), C.WoodLight, M.Wood)
	Kit.ownerSpot(furn, "TelephoneSpot", at(20.6, GY + 3.25, -22.7, 180), "prop_electronics_telephone")

	-- STORAGE ROOM (storage_room / base_storage, X[8,32] Z[10,24])
	local storage = states("storage_room")
	local STORAGE_SHELF_X = { 13, 26.5 }
	-- 8.2 studs tall (owner decision 2026-12-16): each level clears 2.3 studs, room for the tallest
	-- owner backpack (A04_09_TravelerPack, 2.12). The window between the two shelves is untouched.
	for _, sx in ipairs(STORAGE_SHELF_X) do
		P.shelf(storage.Lv1, at(sx, GY, 22.6, 0), 6, 8.2, 1.8, 4, C.Metal, nil, "equipment")
	end
	P.shelf(storage.Lv1, at(30.6, GY, 14.5, 90), 6, 7, 1.8, 4, C.Metal)
	P.crate(storage.Lv1, at(25, GY, 12.2), V(2.6, 2, 2.2))
	P.boxStack(storage.Lv1, at(28.5, GY, 12), 3)
	for i = 0, 1 do
		P.shelf(storage.Lv2, at(16 + i * 7, GY, 15.6, 180), 6, 5.5, 1.6, 3, C.WoodLight, M.Wood)
		Kit.part(storage.Lv2, "LabelledBin", V(5, 1.2, 1.3), CFrame.new(16 + i * 7, GY + 3.2, 15.6), Kit.rgb(92, 112, 96), M.Plastic, { CanCollide = false })
	end
	for i, sx in ipairs({ 11.5, 21.5 }) do
		Kit.box(storage.Lv3, "HighRackPostA" .. i, V(sx - 0.2, GY, 10.4), V(sx + 0.2, GY + 9.5, 12.2), C.Hazard:Lerp(C.Metal, 0.4), M.Metal)
	end
	Kit.box(storage.Lv3, "HighRackBoards", V(11, GY + 3, 10.4), V(22, GY + 3.2, 12.2), C.WoodLight, M.Wood)
	Kit.box(storage.Lv3, "HighRackBoards2", V(11, GY + 6.5, 10.4), V(22, GY + 6.7, 12.2), C.WoodLight, M.Wood)
	Kit.box(storage.Damaged, "CollapsedShelf", V(24, GY, 19), V(30, GY + 1.2, 21), C.MetalDark, M.CorrodedMetal)
	local container = Kit.part(interF, "Container_base_storage", V(5, 3.2, 3), CFrame.new(20, GY + 1.6, 18.6), C.Wood, M.WoodPlanks, {
		Attributes = { ContainerId = "base_storage", RoomId = "storage_room", AssetKey = "prop_container_base_storage", Interactable = true },
	})
	Kit.part(furn, "StorageLid", V(5.2, 0.3, 3.2), CFrame.new(20, GY + 3.35, 18.6), C.WoodDark, M.WoodPlanks, { CanCollide = false })
	-- anchor slots for future physical stored-resource props (no separate inventory!)
	local slot = 0
	for _, sx in ipairs(STORAGE_SHELF_X) do
		for lvl = 1, 3 do
			for k = -1, 1 do
				slot += 1
				Kit.anchor(storageF, string.format("Slot_%02d", slot), CFrame.new(sx + k * 1.8, GY + 0.5 + lvl * (6.4 / 3) + 0.1, 22.4), {
					ContainerId = "base_storage",
					SlotIndex = slot,
					RequiresRoomLevel = 1,
				}, V(1.4, 0.2, 1.2))
			end
		end
	end
	_ = container

	-- PANTRY (X[22,32] Z[-4,10])
	local pantry = states("pantry")
	P.debris(pantry.Locked, V(27, GY, 3), 3.5, 14, 9, { C.Cardboard, C.Plastic, C.MetalDark, C.Blood })
	Kit.part(pantry.Locked, "ToppledShelf", V(1.8, 6, 6), CFrame.new(28, GY + 0.95, 2) * CFrame.Angles(0, 0, rad(-72)), C.WoodDark, M.Wood)
	P.shelf(pantry.Lv1, at(30.6, GY, 3, 90), 8, 7, 1.6, 4, C.WoodLight, M.Wood)
	for lvl = 1, 3 do
		Kit.part(pantry.Lv1, "CannedRow" .. lvl, V(0.9, 0.9, 6), CFrame.new(30.5, GY + 0.95 + lvl * 2.13, 3), Kit.rgb(150, 120 + lvl * 10, 90), M.Metal, { CanCollide = false })
	end
	P.shelf(pantry.Lv2, at(25, GY, -3.1, 180), 5, 6, 1.4, 4, C.WoodLight, M.Wood)
	P.crate(pantry.Lv3, at(24, GY, 8), V(2.4, 1.6, 2))
	P.crate(pantry.Lv3, at(24, GY + 1.6, 8), V(2.2, 1.4, 1.8))
	P.barrel(pantry.Lv3, at(27.5, GY, 8.2), Kit.rgb(110, 96, 70))
	Kit.part(pantry.Damaged, "WaterStain", V(6, 0.05, 6), CFrame.new(27, GY + 0.03, 3), C.Dirt, M.SmoothPlastic, { CanCollide = false, Transparency = 0.4 })

	-- GARAGE (X[-56,-32] Z[-4,24])
	local garage = states("garage")
	P.boxStack(garage.Locked, at(-38, GY, 8), 4)
	P.debris(garage.Locked, V(-44, GY, 10), 6, 16, 13)
	Kit.box(garage.Lv1, "Workbench", V(-55.4, GY, -3), V(-53, GY + 3, 6), C.WoodDark, M.WoodPlanks)
	Kit.box(garage.Lv1, "Pegboard", V(-55.6, GY + 4, -3), V(-55.4, GY + 8, 6), C.Cardboard, M.Cardboard)
	P.shelf(garage.Lv2, at(-44, GY, -3.2, 180), 10, 7, 1.8, 4, C.Metal)
	Kit.box(garage.Lv3, "ReinforcedBay", V(-52, GY + 9.2, 23.4), V(-36, GY + 10, 23.8), C.MetalDark, M.DiamondPlate)

	-- UPPER: main bedroom (bedroom, X[-32,-8] Z[-24,0])
	P.bed(furn, at(-26, UY, -14, -90), 6, C.FabricBlue)
	local wardrobe = Kit.box(furn, "Wardrobe", V(-12, UY, -23.4), V(-8.4, UY + 8, -20), C.WoodDark, M.Wood)
	Kit.ownerPivot(wardrobe, "prop_furniture_wardrobe", at(-10.2, UY, -21.7, 180))
	Kit.box(furn, "Nightstand", V(-31.3, UY, -20), V(-29.3, UY + 2.2, -18), C.WoodDark, M.Wood)
	P.boxStack(furn, at(-12, UY, -4), 2)
	Kit.part(furn, "SleepingMat", V(3, 0.2, 7), CFrame.new(-18, UY + 0.1, -6), C.FabricRed, M.Fabric, { CanCollide = false })

	-- UPPER: office (X[-32,-8] Z[0,24])
	local office = states("office")
	P.debris(office.Locked, V(-20, UY, 12), 6, 20, 17, { C.White, C.Cardboard, C.White })
	Kit.box(office.Lv1, "Desk", V(-30, UY, 8), V(-26, UY + 2.8, 16), C.WoodDark, M.Wood)
	P.chair(office.Lv1, at(-24.8, UY, 12, 90), C.MetalDark)
	Kit.part(office.Lv1, "MapOnWall", V(0.1, 3.5, 5), CFrame.new(-31.4, UY + 5.5, 12), C.White:Lerp(C.Cardboard, 0.4), M.SmoothPlastic, { CanCollide = false })
	P.shelf(office.Lv2, at(-20, UY, 0.9, 180), 6, 7, 1.4, 4, C.WoodDark, M.Wood, "personal")
	Kit.box(office.Lv3, "RadioDesk", V(-14, UY, 20), V(-9, UY + 2.8, 23), C.MetalDark, M.Metal)

	-- UPPER: secondary bedroom (X[8,32] Z[-24,0]) & guest bedroom (X[8,32] Z[0,24])
	local sec = states("secondary_bedroom")
	P.debris(sec.Locked, V(20, UY, -12), 6, 16, 21)
	Kit.part(sec.Locked, "OverturnedMattress", V(5, 0.8, 7.6), CFrame.new(22, UY + 1.6, -14) * CFrame.Angles(0, rad(30), rad(70)), C.White:Lerp(C.Plastic, 0.4), M.Fabric)
	local sb = P.bed(sec.Lv1, at(26, UY, -14, 90), 4.6, C.FabricRed)
	_ = sb
	Kit.box(sec.Lv2, "Dresser", V(10, UY, -23.4), V(15, UY + 3.4, -21.6), C.WoodLight, M.Wood)
	local guest = states("guest_bedroom")
	P.debris(guest.Locked, V(20, UY, 12), 6, 16, 27)
	P.bed(guest.Lv1, at(26, UY, 12, 90), 4.6, C.Fabric)
	Kit.box(guest.Lv2, "Dresser", V(10, UY, 22), V(15, UY + 3.4, 23.4), C.WoodLight, M.Wood)

	-- BASEMENT rooms
	local mat = states("materials_storage")
	P.debris(mat.Locked, V(-20, BY, 16), 6, 14, 31, { C.Cardboard, C.WoodLight })
	P.shelf(mat.Lv1, at(-20, BY, 23, 0), 10, 7, 1.8, 4, C.Metal)
	P.crate(mat.Lv2, at(-28, BY, 12), V(3, 2, 2.4))
	local work = states("workshop")
	P.debris(work.Locked, V(-20, BY, 0), 6, 14, 37)
	Kit.box(work.Lv1, "Workbench", V(-31.4, BY, -6), V(-28.6, BY + 3, 6), C.WoodDark, M.WoodPlanks)
	Kit.box(work.Lv2, "Vise", V(-30.4, BY + 3, -2), V(-29.4, BY + 3.8, -0.6), C.MetalDark, M.Metal)
	local elec = states("electrical_room")
	P.debris(elec.Locked, V(-20, BY, -16), 5, 10, 41, { C.MetalDark, C.Plastic })
	Kit.box(elec.Lv1, "BreakerPanel", V(-31.4, BY + 3, -18), V(-30.8, BY + 7, -14), C.Metal, M.Metal)
	Kit.box(elec.Lv2, "BatteryBank", V(-26, BY, -23.2), V(-18, BY + 2.4, -21), C.MetalDark, M.Metal)
	local inf = states("infirmary")
	P.debris(inf.Locked, V(20, BY, 16), 5, 10, 43)
	Kit.box(inf.Lv1, "Cot", V(22, BY, 18), V(30, BY + 2, 21.5), C.Fabric, M.Fabric)
	Kit.box(inf.Lv2, "MedicalCabinet", V(10, BY, 22.6), V(14, BY + 6, 23.4), C.White, M.Metal)
	local res = states("water_reservoir")
	P.debris(res.Locked, V(20, BY, 0), 5, 10, 47)
	P.barrel(res.Lv1, at(26, BY, 0), Kit.rgb(70, 100, 130))
	P.barrel(res.Lv1, at(26, BY, 4), Kit.rgb(70, 100, 130))
	Kit.box(res.Lv2, "Cistern", V(14, BY, -6), V(22, BY + 5, -2), Kit.rgb(80, 98, 110), M.Plastic)
	local rsh = states("reinforced_shelter")
	P.debris(rsh.Locked, V(20, BY, -16), 5, 10, 53)
	Kit.box(rsh.Lv1, "Bunk", V(24, BY, -23.3), V(31.4, BY + 5, -19.5), C.MetalDark, M.Metal)
	Kit.box(rsh.Lv2, "SteelPlating", V(31.2, BY, -23.5), V(31.5, BY + 9, -8.5), C.MetalDark, M.DiamondPlate)

	-- basement utilities (always present)
	Kit.box(furn, "WaterHeater", V(-6, BY, 21), V(-3, BY + 6, 23.4), C.White:Lerp(C.Metal, 0.4), M.Metal)
	Kit.box(furn, "Furnace", V(2, BY, 21), V(6, BY + 6.5, 23.4), C.Metal, M.Metal)
	Kit.box(furn, "Ductwork", V(-6, BCEIL - 1.6, 18), V(6, BCEIL - 0.2, 20), C.Metal, M.Metal)

	-- infrastructure props preserving AssetKeys (refrigerator = unpowered ordinary storage)
	local fridge = Kit.part(interF, "Prop_Refrigerator", V(3.2, 6, 3), CFrame.new(20, GY + 3, -2.2), C.White, M.Metal, {
		Attributes = { AssetKey = "prop_shelter_refrigerator", RoomId = "kitchen", RequiresElectricity = true, RefrigerationActive = false, Interactable = true },
	})
	Kit.ownerPivot(fridge, "prop_shelter_refrigerator", at(20, GY, -2.2, 180))
	Kit.part(furn, "FridgeHandle", V(0.2, 2.4, 0.3), CFrame.new(18.3, GY + 3.6, -1.2), C.Metal, M.Metal, {
		CanCollide = false,
		Attributes = { OwnerReplacedBy = "prop_shelter_refrigerator" },
	})
	local foodCabinet = Kit.part(furn, "Prop_FoodCabinet", V(3.6, 4, 2.2), CFrame.new(12, GY + 2, 8.7), Kit.rgb(156, 126, 94), M.Wood, { Attributes = { AssetKey = "prop_shelter_food_cabinet" } })
	Kit.ownerPivot(foodCabinet, "prop_shelter_food_cabinet", at(12, GY, 8.7, 0))
	Kit.part(furn, "Prop_WaterContainer", V(2.6, 3.4, 2.6), CFrame.new(10.6, GY + 1.7, -6), Kit.rgb(76, 124, 166), M.Plastic, { Attributes = { AssetKey = "prop_shelter_water_container" } })
	Kit.part(furn, "Prop_ToolRack", V(3.6, 3, 1.4), CFrame.new(-12, GY + 1.5, 22.8), Kit.rgb(142, 74, 72), M.Metal, { Attributes = { AssetKey = "prop_shelter_tool_storage" } })

	------------------------------------------------------------------------------------------
	-- LIGHTING (no grid power: ceiling fixtures are dead; battery lanterns provide night light)
	------------------------------------------------------------------------------------------
	local function deadFixture(x, y, z)
		Kit.light(lights, "DeadCeilingFixture", V(x, y - 0.2, z), { on = false })
	end
	for _, p in ipairs({ { -20, 12 }, { -20, -11 }, { 0, 14 }, { 0, -14 }, { 20, -14 }, { 15, 3 }, { 20, 17 } }) do
		deadFixture(p[1], GCEIL, p[2])
	end
	for _, p in ipairs({ { -20, -12 }, { -20, 12 }, { -2, 0 }, { 20, -12 }, { 20, 12 } }) do
		deadFixture(p[1], UCEIL, p[2])
	end
	local lanterns = {
		{ -20, GY + 1.6 + 0.6, 16.5, "Living" }, { 14, GY + 2.9 + 0.6, 2, "Kitchen" }, { 0, GY + 0.6, 10, "Hall" },
		{ 20, GY + 3.2 + 0.6, 18.6, "Storage" }, { -30.3, UY + 2.2 + 0.6, -19, "Bedroom" }, { 4, UY + 0.6, -16, "UpperHall" },
		{ 0, BY + 0.6, 14, "Basement" }, { 0, BY + 0.6, -14, "Basement2" },
	}
	for _, l in ipairs(lanterns) do
		Kit.light(lights, "BatteryLantern_" .. l[4], V(l[1], l[2], l[3]), {
			kind = "Lamp", group = "ShelterLantern", brightness = 0.9, range = 18, color = Kit.rgb(255, 196, 140), shadows = true,
		})
	end
	-- dim daylight bounce fill inside the deepest rooms (keeps interiors readable without raising global Ambient)
	for _, p in ipairs({ { 0, GCEIL - 0.6, 0 }, { 0, UCEIL - 0.6, 0 }, { 0, BCEIL - 0.6, 0 }, { 20, BCEIL - 0.6, 0 }, { -20, BCEIL - 0.6, 0 } }) do
		local f = Kit.part(lights, "DaylightBounce", V(1, 0.2, 1), CFrame.new(p[1], p[2], p[3]), C.White, M.SmoothPlastic, {
			Transparency = 1, CanCollide = false, CanQuery = false, CastShadow = false, Attributes = { LightGroup = "DayFill" },
		})
		local pl = R.Instance.new("PointLight")
		pl.Range = 30
		pl.Brightness = 0.35
		pl.Shadows = false
		pl.Color = Kit.rgb(220, 214, 200)
		pl:SetAttribute("BaseBrightness", 0.35)
		pl.Parent = f
	end

	------------------------------------------------------------------------------------------
	-- ANCHORS: spawns & NPC placement (moved off furniture and away from barriers)
	------------------------------------------------------------------------------------------
	for i, p in ipairs({ { -16, 8 }, { -12, 8 }, { -16, 5 }, { -12, 5 } }) do
		Kit.anchor(spawnF, "Spawn_" .. i, CFrame.lookAt(V(p[1], GY + 3, p[2]), V(p[1] - 1, GY + 3, p[2] + 6)))
	end
	local NPC = {
		living_room = { -24, GY, 7 }, kitchen = { 18, GY, -12 }, blocked_room = { -20, GY, -4 }, pantry = { 25, GY, -2.5 },
		garage = { -44, GY, 4 }, storage_room = { 14, GY, 12.5 }, bedroom = { -18, UY, -10 }, secondary_bedroom = { 18, UY, -6 },
		guest_bedroom = { 18, UY, 6 }, office = { -18, UY, 6 }, materials_storage = { -20, BY, 14 }, workshop = { -20, BY, -2 },
		electrical_room = { -20, BY, -14 }, infirmary = { 18, BY, 14 }, water_reservoir = { 18, BY, 4 },
		reinforced_shelter = { 18, BY, -14 }, garden_area = { -31, YARD, -36 }, water_collection_area = { 29, YARD, -40 },
	}
	for roomId, p in pairs(NPC) do
		Kit.anchor(npcF, "NPC_" .. roomId, CFrame.new(p[1], p[2] + 2.5, p[3]), { RoomId = roomId })
	end

	-- 0.7.4c texture batch 2: the whole house, inside and out. Visual only. Interior walls are shared
	-- by the rooms on both sides, so every room gets the same peeling paint (the living room keeps its
	-- wallpaper lining); the basement walls read as painted block. Doors, gameplay windows and room
	-- barriers keep their look: they are not in Architecture or Exterior.
	if TX then
		local function inArch(p)
			return p:IsDescendantOf(arch)
		end
		local CEILINGS = { AtticSlab = true, UpperSlab = true, GarageCeiling = true, FallenCeilingBoard = true }
		local LINO = { Floor_Kitchen = true, Floor_Nook = true, Floor_Pantry = true }
		-- Each exterior wall is one part seen from both sides: it takes the interior paint, and a thin
		-- skin just outside it (same openings, no collision, no query) carries the siding.
		local skinOpts = { CanCollide = false, CanQuery = false, CastShadow = false, MaterialVariant = "OwnerSidingWeathered" }
		local SKIN_T = 0.06
		local white = Kit.rgb(255, 255, 255)
		for _, w in ipairs({
			{ "ExtFront", "X", 24, -32.5, 32.5, frontOpen }, { "ExtBack", "X", -24, -32.5, 32.5, backOpen },
			{ "ExtWest", "Z", -32, -23.5, 23.5, westOpen }, { "ExtEast", "Z", 32, -23.5, 23.5, eastOpen },
		}) do
			local out = w[3] + (if w[3] > 0 then 1 else -1) * (EXT_T / 2 + SKIN_T / 2 + 0.005)
			Kit.wall(arch, w[1] .. "_GroundSkin", w[2], out, w[4], w[5], GY + 0.1, UY - 0.2, SKIN_T, copyList(w[6]), white, M.WoodPlanks, skinOpts)
			Kit.wall(arch, w[1] .. "_UpperSkin", w[2], out, w[4], w[5], UY + 0.3, UCEIL + 0.7, SKIN_T, copyList(w[6]), white, M.WoodPlanks, skinOpts)
		end
		local function extInner(n)
			return string.sub(n, 1, 3) == "Ext" and (string.find(n, "_Ground_", 1, true) ~= nil or string.find(n, "_Upper_", 1, true) ~= nil)
		end
		local rules = {
			{ variant = "OwnerWallPaintPeeling", material = M.Plaster, match = function(p, n) return p.Material == M.WoodPlanks and inArch(p) and extInner(n) end },
			{ variant = "OwnerCeilingStained", material = M.Plaster, match = function(p, n) return p.Material == M.Plaster and CEILINGS[(string.gsub(n, "_%d+$", ""))] == true end },
			{ variant = "OwnerCinderblockPainted", material = M.Brick, match = function(p, n) return p.Material == M.Plaster and inArch(p) and string.sub(n, 1, 8) == "Basement" end },
			{ variant = "OwnerWallPaintPeeling", material = M.Plaster, match = function(p) return p.Material == M.Plaster and inArch(p) end },
			{ variant = "OwnerLinoleumKitchen", material = M.CeramicTiles, match = function(p, n) return p.Material == M.CeramicTiles and LINO[(string.gsub(n, "_%d+$", ""))] == true end },
			{ variant = "OwnerPlywood", material = M.WoodPlanks, match = function(p, n) return p.Material == M.WoodPlanks and (n == "BoardedWindow" or string.sub(n, -7) == "_Boards") end },
			{ variant = "OwnerSidingWeathered", material = M.WoodPlanks, match = function(p, n)
				if p.Material ~= M.WoodPlanks then
					return false
				end
				if inArch(p) then
					return string.sub(n, 1, 5) == "Gable" or string.sub(n, 1, 6) == "Garage"
				end
				return n == "Body" and p:IsDescendantOf(ext) -- the neighbours' houses
			end },
		}
		for _, r in ipairs(Kit.sharedSurfaceRules()) do
			table.insert(rules, r)
		end
		Kit.dressSurfaces(root, rules, { doorsF, windowsF, barriersF })

		-- decals: card sizes are the full 1024 square, from the visible area measured in each image
		local marks = Kit.model("ShelterDecals", furn)
		-- missing person poster on the front wall, beside the door (outside, on the porch, over the siding skin)
		Kit.decalCard(marks, "MissingPoster", V(3.6, GY + 5, 24 + EXT_T / 2 + 0.1), V(0, 0, 1), 1.95, 1.95, TX.Decals.MissingPoster)
		-- someone sprayed the barricaded dining room shut (hall side, beside its doorway)
		Kit.decalCard(marks, "SprayDoNotOpen", V(-8 + INT_T / 2 + 0.012, GY + 4.6, -14.6), V(1, 0, 0), 3.1, 3.1, TX.Decals.SprayDoNotOpen)
		-- muddy prints from the front door down the hall, walking in
		for i, z in ipairs({ 21.6, 18.4, 15.2, 12.0 }) do
			local x = if i % 2 == 0 then 0.25 else -0.25
			Kit.decalCard(marks, "FloorFootprints", V(x, GY + 0.012, z), V(0, 1, 0), 3.4, 3.4, TX.Decals.FloorFootprints, { up = V(0, 0, -1) })
		end
	end

	return root
end
