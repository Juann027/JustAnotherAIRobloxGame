--!nocheck
--[[
	SupermarketMap.luau (0.7.2)
	Authored abandoned suburban supermarket ("Fairview Market") for the 60-second Day Zero run.
	Local coordinates: building X[-96,96] Z[-84,84] (192 x 168 = 32,256 sq studs, ~5.8x the old 80 x 70 graybox).
	Entrance on +Z. Floor surface Y = 0.5.

	Departments (front -> back):  checkouts | produce (W), aisles A1-A6 (centre), pharmacy (E-front),
	hardware & garden (E) | refrigerated dairy/frozen wall | stockroom & loading dock.

	Gameplay anchors under Gameplay/:
	  Spawns/Spawn_1..4, LootSlots/LootSlot_01..24 (ItemId attribute; surface point the item rests on).
	The loot budget is the SAME 24 items as 0.7.1 - only redistributed by department.
]]

return function(Kit, parent)
	local R = Kit.R
	local Vector3, CFrame, Enum = R.Vector3, R.CFrame, R.Enum
	local C, P, M = Kit.C, Kit.Props, Enum.Material
	local V = Vector3.new
	local rad = math.rad
	local rgb = Kit.rgb

	local FY = 0.5 -- floor surface
	local CEIL = 16.5
	local X0, X1, Z0, Z1 = -96, 96, -84, 84
	local BACK_WALL_Z = -58

	local root = Kit.model("Supermarket", parent)
	local arch = Kit.folder("Architecture", root)
	local fix = Kit.folder("Fixtures", root)
	local ext = Kit.folder("Exterior", root)
	local lights = Kit.folder("Lighting", root)
	local gp = Kit.folder("Gameplay", root)
	local spawnF = Kit.folder("Spawns", gp)
	local lootF = Kit.folder("LootSlots", gp)

	local TX = R.Textures -- 0.7.4c: owner texture ids; nil keeps the 0.7.4b look
	local seed = 101
	local function rnd()
		seed = (seed * 1103515245 + 12345) % 2147483648
		return seed / 2147483648
	end

	------------------------------------------------------------------------------------------
	-- LOOT PLAN (24 items, identical item budget to 0.7.1)
	------------------------------------------------------------------------------------------
	local L1, L2 = 2.875, 4.675 -- gondola shelf top surfaces
	local DECK = 1.3
	local LOOT = {
		{ "canned_beans", V(-50.6, L1, 8), "Canned Goods" },
		{ "canned_soup", V(-38.6, L1, -6), "Soup & Dry Goods" },
		{ "canned_beans", V(-41.4, L2, -24), "Canned Goods" },
		{ "emergency_ration", V(74, 3.9, 24.2), "Pharmacy" },
		{ "water_bottle", V(29.4, L1, 6), "Water & Juice" },
		{ "water_gallon", V(38.6, DECK, -14), "Water & Juice" },
		{ "water_bottle", V(-28, 3.5, 57), "Checkout" },
		{ "seed_packet", V(84, 1.6, -30), "Garden Centre" },
		{ "coffee_tin", V(-26.6, L2, 2), "Snacks & Coffee" },
		{ "chocolate_bar", V(-17.4, L1, -18), "Snacks & Coffee" },
		{ "seed_packet", V(-75, 3.0, 36), "Produce" },
		{ "water_gallon", V(36, 1.6, -68), "Stockroom" },
		{ "candy_pack", V(-17.4, L1, 12), "Snacks & Coffee" },
		{ "wood_planks", V(-70, 2.1, -72), "Stockroom" },
		{ "emergency_ration", V(-40, 3.0, -79.4), "Stockroom" },
		{ "nails_box", V(72, 3.4, -10), "Hardware" },
		{ "metal_scrap", V(60, 1.6, -72), "Stockroom" },
		{ "wood_planks", V(-64, 1.6, -66), "Stockroom" },
		{ "toolbox", V(74, 3.4, -66), "Stockroom" },
		{ "baseball_bat", V(46, 1.5, 24.5), "Household & Sports" },
		{ "hammer", V(77, 3.4, -10), "Hardware" },
		{ "kitchen_knife", V(41.4, L2, 4), "Household & Sports" },
		{ "chocolate_bar", V(-44, 3.5, 57), "Checkout" },
		{ "water_bottle", V(44, 3.5, 57), "Checkout" },
	}
	-- 0.7.4a: items on a gondola shelf face the aisle they sit on (owner models have a front)
	local GONDOLA_X = { -52, -40, -28, -16, 16, 28, 40, 52 }
	local GZ0, GZ1 = -40, 20
	local function facingYaw(pos)
		for _, gx in ipairs(GONDOLA_X) do
			if math.abs(pos.X - gx) <= 2.2 and pos.Z >= GZ0 and pos.Z <= GZ1 then
				return if pos.X > gx then -90 else 90
			end
		end
		return 0
	end
	for i, entry in ipairs(LOOT) do
		Kit.anchor(lootF, string.format("LootSlot_%02d", i), CFrame.new(entry[2]), {
			ItemId = entry[1],
			Department = entry[3],
			SlotIndex = i,
			FacingYaw = facingYaw(entry[2]),
		}, V(0.6, 0.1, 0.6))
	end
	local function lootNear(x, z, rx, rz)
		for _, entry in ipairs(LOOT) do
			if math.abs(entry[2].X - x) <= rx and math.abs(entry[2].Z - z) <= rz then
				return true
			end
		end
		return false
	end

	------------------------------------------------------------------------------------------
	-- SHELL: floor, walls, ceiling
	------------------------------------------------------------------------------------------
	Kit.slab(arch, "SalesFloor", X0, X1, BACK_WALL_Z, Z1, FY - 1, FY, {}, rgb(170, 166, 152), M.CeramicTiles)
	Kit.slab(arch, "StockroomFloor", X0, X1, Z0, BACK_WALL_Z, FY - 1, FY, {}, C.Concrete, M.Concrete)
	for i = 1, 22 do
		local x, z = -88 + rnd() * 176, -54 + rnd() * 130
		Kit.part(arch, "FloorStain" .. i, V(3 + rnd() * 6, 0.04, 2 + rnd() * 5), CFrame.new(x, FY + 0.02, z) * CFrame.Angles(0, rnd() * 3, 0), rgb(120, 112, 96), M.SmoothPlastic, {
			Transparency = 0.45, CanCollide = false, CanQuery = false, CastShadow = false,
		})
	end
	local WALL_TOP = CEIL + 3
	local outer = rgb(176, 164, 140)
	local inner = rgb(196, 192, 178)
	-- storefront (+Z): big glass bays and the entrance
	local entrance = { c = 0, w = 16, b = FY, t = 11 }
	local bays = { entrance }
	for _, bx in ipairs({ -72, -52, -32, 32, 52, 72 }) do
		table.insert(bays, { c = bx, w = 16, b = FY + 2.5, t = 13 })
	end
	Kit.wall(arch, "StoreFront", "X", Z1, X0, X1, FY - 1, WALL_TOP, 1.4, bays, outer, M.Brick)
	for _, b in ipairs(bays) do
		if b ~= entrance then
			local broken = b.c == -52 or b.c == 72
			for k = 0, 1 do
				local cx = b.c - 4 + k * 8
				if broken and k == 0 then
					Kit.part(arch, "ShatteredGlass", V(7.6, 4, 0.2), CFrame.new(cx, b.t - 2, Z1) * CFrame.Angles(0, 0, rad(6)), C.Glass, M.Glass, { Transparency = 0.55 })
					P.debris(fix, V(cx, FY, Z1 - 3), 3, 10, 5 + k, { C.Glass, C.Glass, C.White })
					Kit.blocker(arch, "BrokenBayBlocker", V(cx - 4, FY, Z1 - 0.2), V(cx + 4, b.t, Z1 + 0.2))
				else
					Kit.part(arch, "StoreGlass", V(7.8, b.t - b.b, 0.2), CFrame.new(cx, (b.t + b.b) / 2, Z1), C.Glass, M.Glass, { Transparency = 0.6 })
				end
			end
			Kit.part(arch, "Mullion", V(0.4, b.t - b.b, 0.6), CFrame.new(b.c, (b.t + b.b) / 2, Z1), C.MetalDark, M.Metal)
		end
	end
	-- sliding entrance doors: jammed, one shattered; invisible blocker keeps the run inside
	Kit.part(arch, "SlidingDoorL", V(7.6, 10, 0.3), CFrame.new(-6.5, FY + 5, Z1 - 0.2), C.Glass, M.Glass, { Transparency = 0.6 })
	Kit.part(arch, "SlidingDoorR_Shattered", V(7.6, 3.2, 0.3), CFrame.new(5.5, FY + 8.4, Z1 - 0.2) * CFrame.Angles(0, 0, rad(-4)), C.Glass, M.Glass, { Transparency = 0.6 })
	Kit.part(arch, "DoorTrack", V(16, 0.6, 1.2), CFrame.new(0, 11.3, Z1), C.MetalDark, M.Metal)
	Kit.blocker(arch, "EntranceBlocker", V(-8, FY, Z1 - 0.6), V(8, 11, Z1 + 0.6))
	Kit.wall(arch, "WestWall", "Z", X0, Z0, Z1, FY - 1, WALL_TOP, 1.4, {}, outer, M.Brick)
	Kit.wall(arch, "EastWall", "Z", X1, Z0, Z1, FY - 1, WALL_TOP, 1.4, {}, outer, M.Brick)
	Kit.wall(arch, "RearWall", "X", Z0, X0, X1, FY - 1, WALL_TOP, 1.4, { { c = 0, w = 18, b = FY, t = 12 } }, outer, M.Brick)
	for i = 0, 7 do
		Kit.part(arch, "LoadingDoorSlat" .. i, V(18, 1.45, 0.3), CFrame.new(0, FY + 0.75 + i * 1.5, Z0 + 0.3), rgb(120, 124, 120), M.CorrodedMetal)
	end
	-- interior wall to the stockroom, two doorways with strip curtains
	local stockDoors = { { c = -30, w = 8, b = FY, t = FY + 10 }, { c = 30, w = 8, b = FY, t = FY + 10 } }
	Kit.wall(arch, "StockroomWall", "X", BACK_WALL_Z, X0, X1, FY, CEIL, 1, stockDoors, inner, M.Concrete)
	for _, d in ipairs(stockDoors) do
		for s = -3, 3 do
			Kit.part(arch, "StripCurtain", V(1.0, 9.6, 0.05), CFrame.new(d.c + s * 1.1, FY + 5.2, BACK_WALL_Z) * CFrame.Angles(0, 0, rad((s % 2) * 3)), rgb(190, 200, 196), M.Plastic, {
				Transparency = 0.55, CanCollide = false, CanQuery = false, CastShadow = false,
			})
		end
		Kit.sign(arch, "EmployeesOnly", V(5, 0.9, 0.1), CFrame.new(d.c, FY + 11, BACK_WALL_Z + 0.6) * CFrame.Angles(0, rad(180), 0), "EMPLOYEES ONLY", rgb(170, 60, 50), C.White, { ppu = 30 })
	end
	-- drop ceiling with a few collapsed tiles (dark plenum shows through)
	local holes = {}
	for _, h in ipairs({ { -44, -36, -20, -14 }, { 10, 16, 30, 36 }, { 60, 68, -30, -24 }, { -70, -64, 40, 46 } }) do
		table.insert(holes, h)
		P.debris(fix, V((h[1] + h[2]) / 2, FY, (h[3] + h[4]) / 2), 4, 6, math.floor(h[1]), { C.Ceiling, C.Ceiling, C.Cardboard })
		Kit.part(fix, "DanglingTile", V(5.6, 0.25, 5.6), CFrame.new((h[1] + h[2]) / 2, CEIL - 2.6, (h[3] + h[4]) / 2) * CFrame.Angles(rad(52), 0, 0), C.Ceiling, M.Plaster, { CanCollide = false })
	end
	Kit.slab(arch, "DropCeiling", X0, X1, Z0, Z1, CEIL, CEIL + 0.5, holes, rgb(190, 188, 178), M.Plaster)
	Kit.slab(arch, "Roof", X0 - 1, X1 + 1, Z0 - 1, Z1 + 1, WALL_TOP, WALL_TOP + 1, {}, rgb(70, 70, 72), M.Concrete)

	------------------------------------------------------------------------------------------
	-- FRONT END: checkouts, carts, service desk
	------------------------------------------------------------------------------------------
	for _, lx in ipairs({ -60, -44, -28, 28, 44, 60 }) do
		local lane = Kit.model("CheckoutLane", fix)
		Kit.box(lane, "Counter", V(lx - 1.5, FY, 50), V(lx + 1.5, 3.4, 62), rgb(96, 104, 112), M.Plastic)
		Kit.box(lane, "Belt", V(lx - 1.2, 3.4, 51), V(lx + 1.2, 3.5, 58), C.Black, M.Rubber)
		Kit.box(lane, "Register", V(lx - 1.4, 3.5, 59.4), V(lx + 0.4, 4.8, 61.4), rgb(60, 62, 64), M.Plastic)
		Kit.box(lane, "LaneLightPole", V(lx + 1.1, 3.4, 61.4), V(lx + 1.4, 9.5, 61.7), C.MetalDark, M.Metal)
		Kit.sign(lane, "LaneNumber", V(1.6, 1.4, 0.2), CFrame.new(lx + 1.25, 10, 61.55), tostring(math.floor((lx + 76) / 16)), rgb(40, 60, 90), C.White, { ppu = 40 })
		Kit.box(lane, "ImpulseRack", V(lx + 1.6, FY, 52), V(lx + 2.6, 5, 58), C.Metal, M.Metal)
		Kit.decorVolume(lane, "ImpulseDecor", CFrame.new(lx + 2.1, 5.5, 55), V(1, 1, 5.6), "checkout", "-X", 0.95)
		if not lootNear(lx, 57, 3, 2) then
			Kit.part(lane, "SpilledBags", V(2, 0.3, 3), CFrame.new(lx - 3, FY + 0.15, 56), C.White:Lerp(C.Plastic, 0.4), M.Plastic, { CanCollide = false, CastShadow = false })
		end
	end
	Kit.sign(fix, "LimitSign", V(4, 2.2, 0.1), CFrame.new(-28, 7, 61.8) * CFrame.Angles(0, rad(180), 0), "LIMIT 2\nWATER PER\nCUSTOMER", C.White, rgb(150, 40, 36), { ppu = 30, font = Enum.Font.Arcade })
	-- customer service desk
	Kit.box(fix, "ServiceDesk", V(66, FY, 62), V(88, 4, 66), rgb(110, 96, 82), M.Wood)
	Kit.sign(fix, "ServiceSign", V(14, 2, 0.3), CFrame.new(77, 12, 66.5) * CFrame.Angles(0, rad(180), 0), "CUSTOMER SERVICE", rgb(46, 70, 90), C.White, { ppu = 24 })
	-- shopping carts (some toppled) — a believable panic, not random clutter
	local function cart(cf, toppled)
		local m = Kit.model("ShoppingCart", fix)
		local base = if toppled then cf * CFrame.new(0, 1.4, 0) * CFrame.Angles(0, 0, rad(88)) * CFrame.new(0, -1.4, 0) else cf
		Kit.part(m, "Basket", V(2.4, 1.8, 3.6), base * CFrame.new(0, 2.6, 0), C.Metal, M.DiamondPlate, { Transparency = 0.25 })
		Kit.part(m, "Handle", V(2.4, 0.2, 0.2), base * CFrame.new(0, 3.8, 2.0), rgb(150, 50, 44), M.Plastic, { CanCollide = false })
		Kit.part(m, "Chassis", V(2.0, 0.2, 3.4), base * CFrame.new(0, 0.7, 0), C.MetalDark, M.Metal)
		for sx = -1, 1, 2 do
			for sz = -1, 1, 2 do
				Kit.part(m, "Wheel", V(0.4, 0.5, 0.5), base * CFrame.new(sx * 0.9, 0.25, sz * 1.5), C.Black, M.Rubber, { CanCollide = false })
			end
		end
	end
	for i = 0, 3 do
		cart(CFrame.new(14 + i * 0.3, FY, 72 + i * 1.1) * CFrame.Angles(0, rad(90), 0), false)
	end
	cart(CFrame.new(-14, FY, 70) * CFrame.Angles(0, rad(30), 0), true)
	cart(CFrame.new(6, FY, 40) * CFrame.Angles(0, rad(-70), 0), true)
	cart(CFrame.new(-70, FY, 10) * CFrame.Angles(0, rad(10), 0), false)
	cart(CFrame.new(22, FY, -44) * CFrame.Angles(0, rad(120), 0), true)
	cart(CFrame.new(-34, FY, 30) * CFrame.Angles(0, rad(200), 0), false)

	------------------------------------------------------------------------------------------
	-- GONDOLA AISLES (A1-A6) with product facings; gaps are left where loot rests
	------------------------------------------------------------------------------------------
	local SHELF_Y = { 2.8, 4.6, 6.4 }
	-- 0.7.4a: the shelf pool each gondola face shows (by the aisle it faces), for owner-model dressing
	local AISLE_POOL = { [-46] = "canned", [-34] = "soup_dry", [-22] = "snacks", [22] = "beverages", [34] = "water", [46] = "household" }
	local function poolFor(gx, side)
		return AISLE_POOL[gx + side * 6] or AISLE_POOL[gx - side * 6]
	end
	local DEPT = {
		[-52] = { rgb(150, 92, 70), rgb(176, 150, 96), rgb(120, 116, 80) }, -- canned
		[-40] = { rgb(160, 110, 84), rgb(130, 140, 96), rgb(170, 160, 120) },
		[-28] = { rgb(130, 80, 96), rgb(176, 128, 70), rgb(110, 84, 64) }, -- snacks / coffee
		[-16] = { rgb(150, 96, 120), rgb(180, 150, 90), rgb(96, 110, 140) },
		[16] = { rgb(80, 120, 150), rgb(150, 60, 56), rgb(170, 150, 70) }, -- beverages
		[28] = { rgb(110, 150, 176), rgb(140, 170, 190), rgb(96, 130, 160) }, -- water
		[40] = { rgb(110, 150, 176), rgb(180, 140, 70), rgb(140, 170, 120) },
		[52] = { rgb(120, 130, 150), rgb(170, 170, 160), rgb(140, 90, 90) }, -- household
	}
	for gi, gx in ipairs(GONDOLA_X) do
		local g = Kit.model("Gondola_" .. gi, fix)
		Kit.box(g, "Base", V(gx - 2, FY, GZ0), V(gx + 2, DECK, GZ1), rgb(84, 90, 96), M.Metal)
		Kit.box(g, "Spine", V(gx - 0.15, DECK, GZ0), V(gx + 0.15, 8.5, GZ1), rgb(120, 126, 130), M.Metal)
		Kit.box(g, "EndCapN", V(gx - 2, FY, GZ0 - 0.4), V(gx + 2, 8.5, GZ0), rgb(110, 116, 120), M.Metal)
		Kit.box(g, "EndCapS", V(gx - 2, FY, GZ1), V(gx + 2, 8.5, GZ1 + 0.4), rgb(110, 116, 120), M.Metal)
		local palette = DEPT[gx]
		for li, sy in ipairs(SHELF_Y) do
			for side = -1, 1, 2 do
				local x0 = gx + side * 0.15
				local x1 = gx + side * 2
				Kit.box(g, "Shelf", V(x0, sy - 0.075, GZ0), V(x1, sy + 0.075, GZ1), rgb(140, 144, 146), M.Metal)
				-- product facings in irregular runs (ransacked gaps), skipping loot spots
				local z = GZ0 + 0.6
				while z < GZ1 - 1 do
					local runLen = 2 + rnd() * 5
					local gap = rnd() < 0.35
					local zEnd = math.min(z + runLen, GZ1 - 0.6)
					local faceX = gx + side * 1.4
					local blocked = lootNear(faceX, (z + zEnd) / 2, 1.0, (zEnd - z) / 2 + 1.3)
					if not gap and not blocked then
						local h = 0.7 + rnd() * 0.8
						local col = palette[((li + math.floor(z)) % #palette) + 1]
						Kit.box(g, "Products", V(gx + side * 0.3, sy + 0.075, z), V(gx + side * (0.6 + 1.0 + rnd() * 0.3), sy + 0.075 + h, zEnd), col, M.SmoothPlastic, {
							CastShadow = false,
							Attributes = {
								DecorPool = poolFor(gx, side),
								DecorFront = if side > 0 then "+X" else "-X",
								DecorClearance = if li < #SHELF_Y then SHELF_Y[li + 1] - sy - 0.2 else 1.9,
							},
						})
					end
					z = zEnd + 0.3
				end
			end
		end
	end
	-- department hanging signs over the aisle mouths
	local AISLES = {
		{ -46, "1  CANNED GOODS" }, { -34, "2  SOUP & DRY GOODS" }, { -22, "3  SNACKS & COFFEE" },
		{ 22, "4  BEVERAGES" }, { 34, "5  WATER & JUICE" }, { 46, "6  HOUSEHOLD & SPORTS" },
	}
	-- 0.7.4c: the owner's sign images, each over the aisle with the same goods (the image numbers are
	-- the store's own and do not follow the aisle order). Soup and water lost their signs: only the
	-- wire is left. Two-sided: readable from the entrance and from inside the aisle. The chains are in
	-- the image, so the card hangs from the ceiling by itself. They hang above the emergency lights, so
	-- they are partly self-lit to stay readable (seen live: as plain decals they were near black).
	local SIGN_IMAGE = { [-46] = "AisleSign3", [-22] = "AisleSign2", [22] = "AisleSign1", [46] = "AisleSign4" }
	for _, a in ipairs(AISLES) do
		if not TX then
			Kit.sign(fix, "AisleSign", V(9, 2.2, 0.25), CFrame.new(a[1], 12.5, GZ1 + 1) * CFrame.Angles(0, rad(180), 0), a[2], rgb(40, 66, 84), rgb(230, 226, 210), { ppu = 30 })
			Kit.box(fix, "SignWire", V(a[1] - 0.05, 13.6, GZ1 + 0.95), V(a[1] + 0.05, CEIL, GZ1 + 1.05), C.MetalDark, M.Metal, { CanCollide = false })
		elseif SIGN_IMAGE[a[1]] then
			Kit.decalCard(fix, "AisleSign", V(a[1], 13.2, GZ1 + 1), V(0, 0, 1), 8.3, 8.3, TX.Decals[SIGN_IMAGE[a[1]]], { twoSided = true, lightInfluence = 0.55 })
		else
			Kit.box(fix, "SignWire", V(a[1] - 0.05, 13.6, GZ1 + 0.95), V(a[1] + 0.05, CEIL, GZ1 + 1.05), C.MetalDark, M.Metal, { CanCollide = false })
		end
	end
	-- spilled product piles in aisles
	for i, p in ipairs({ { -46, -10 }, { -22, -30 }, { 34, -2 }, { 46, -20 }, { -34, 14 } }) do
		P.debris(fix, V(p[1], FY, p[2]), 2.2, 9, 200 + i, DEPT[-52])
	end
	-- toppled endcap display + pallet stacks in the centre promenade
	Kit.part(fix, "ToppledDisplay", V(6, 2, 3), CFrame.new(-4, FY + 1, 10) * CFrame.Angles(0, rad(25), rad(80)), rgb(150, 60, 56), M.Cardboard)
	P.debris(fix, V(-2, FY, 13), 3, 12, 77, { rgb(150, 60, 56), C.Cardboard, C.White })
	for i, p in ipairs({ { 6, -14 }, { -6, -30 } }) do
		Kit.box(fix, "Pallet" .. i, V(p[1] - 2.2, FY, p[2] - 2.2), V(p[1] + 2.2, FY + 0.5, p[2] + 2.2), C.WoodLight, M.WoodPlanks)
		P.boxStack(fix, CFrame.new(p[1], FY + 0.5, p[2]), 2 + i)
	end
	-- sporting goods bin at the A6 mouth (baseball bat stands in it)
	Kit.box(fix, "SportsBin", V(44.5, FY, 23.2), V(47.5, 1.5, 25.8), rgb(120, 60, 50), M.Plastic)

	------------------------------------------------------------------------------------------
	-- WEST: produce & bakery
	------------------------------------------------------------------------------------------
	-- 0.7.4c: Day 0 is the first day of the collapse, so the produce is still fresh (was rotten)
	local PRODUCE = { rgb(104, 136, 64), rgb(160, 70, 52), rgb(196, 150, 60), rgb(86, 120, 56), rgb(150, 96, 48), rgb(120, 140, 70) }
	for row = 0, 2 do
		for col = 0, 1 do
			local cx, cz = -86 + col * 13, 36 - row * 15
			local t = Kit.model("ProduceTable", fix)
			Kit.box(t, "Bin", V(cx - 4, FY, cz - 5), V(cx + 4, 3.0, cz + 5), C.WoodLight, M.WoodPlanks)
			if not lootNear(cx, cz, 5, 6) then
				Kit.part(t, "Produce", V(7, 0.5, 9), CFrame.new(cx, 3.2, cz), PRODUCE[(row * 2 + col) % #PRODUCE + 1], M.Fabric, { CanCollide = false })
			else
				Kit.part(t, "Produce", V(3, 0.4, 9), CFrame.new(cx + 2, 3.2, cz), PRODUCE[(row * 2 + col) % #PRODUCE + 1], M.Fabric, { CanCollide = false })
			end
		end
	end
	Kit.sign(fix, "ProduceSign", V(14, 2.4, 0.3), CFrame.new(-80, 12.5, 46) * CFrame.Angles(0, rad(180), 0), "FRESH PRODUCE", rgb(60, 84, 54), rgb(230, 226, 210), { ppu = 24 })
	for i = 0, 2 do
		P.shelf(fix, CFrame.new(-93.5, FY, -44 + i * 9) * CFrame.Angles(0, rad(-90), 0), 8, 7, 2, 4, C.WoodLight, M.Wood)
	end
	Kit.box(fix, "BakeryCase", V(-84, FY, -46), V(-70, 4.2, -42), C.Glass, M.Glass, { Transparency = 0.3 })
	Kit.decorVolume(fix, "BakeryDecor", CFrame.new(-77, 4.85, -44), V(13.4, 1.3, 3.4), "bakery", "+Z", 1.25)
	Kit.sign(fix, "BakerySign", V(10, 2.2, 0.3), CFrame.new(-80, 12.5, -16) * CFrame.Angles(0, rad(180), 0), "BAKERY", rgb(110, 76, 50), rgb(230, 226, 210), { ppu = 24 })

	------------------------------------------------------------------------------------------
	-- EAST: pharmacy (front), hardware & garden centre
	------------------------------------------------------------------------------------------
	Kit.box(fix, "PharmacyCounter", V(64, FY, 22.8), V(84, 3.9, 25.6), C.White:Lerp(C.Plastic, 0.3), M.Plastic)
	for i = 0, 2 do
		P.shelf(fix, CFrame.new(68 + i * 8, FY, 43.5), 7.5, 8, 1.8, 5, C.White:Lerp(C.Metal, 0.3), nil, "pharmacy")
	end
	if TX then
		-- 0.7.4c: the owner's "AISLE 5 · PHARMACY" sign, in front of the half-closed shutter
		Kit.decalCard(fix, "PharmacySign", V(74, 14, 23.5), V(0, 0, 1), 8.3, 8.3, TX.Decals.AisleSign5, { twoSided = true, lightInfluence = 0.55 })
	else
		Kit.sign(fix, "PharmacySign", V(12, 2.2, 0.3), CFrame.new(74, 12.5, 22.6) * CFrame.Angles(0, rad(180), 0), "PHARMACY", rgb(52, 92, 84), rgb(230, 226, 210), { ppu = 24 })
	end
	Kit.part(fix, "PharmacyShutterHalf", V(20, 4, 0.2), CFrame.new(74, 10, 23.2), C.Metal, M.CorrodedMetal)
	-- hardware
	for i = 0, 4 do
		P.shelf(fix, CFrame.new(93.4, FY, -44 + i * 9) * CFrame.Angles(0, rad(90), 0), 8, 8, 2, 5, C.Metal, nil, "hardware")
	end
	Kit.box(fix, "HardwareTable", V(68, FY, -13), V(80, 3.4, -7), C.WoodDark, M.WoodPlanks)
	-- 0.7.4a: wall electronics (owner models A06_07 / A06_08; empty until imported)
	Kit.ownerSpot(fix, "SecurityCameraSpot_W", CFrame.new(-60, CEIL - 2.6, BACK_WALL_Z + 0.9) * CFrame.Angles(0, rad(180), 0), "prop_electronics_security_camera")
	Kit.ownerSpot(fix, "SecurityCameraSpot_E", CFrame.new(60, CEIL - 2.6, BACK_WALL_Z + 0.9) * CFrame.Angles(0, rad(180), 0), "prop_electronics_security_camera")
	Kit.ownerSpot(fix, "EmergencySpeakerSpot_W", CFrame.new(X0 + 0.9, CEIL - 4, -10) * CFrame.Angles(0, rad(-90), 0), "prop_electronics_emergency_speaker")
	Kit.box(fix, "Pegboard", V(68, 3.4, -13.2), V(80, 8, -12.9), C.Cardboard, M.Cardboard)
	Kit.sign(fix, "HardwareSign", V(16, 2.4, 0.3), CFrame.new(76, 12.5, 2) * CFrame.Angles(0, rad(180), 0), "HARDWARE & GARDEN", rgb(120, 92, 42), rgb(230, 226, 210), { ppu = 24 })
	for i, p in ipairs({ { 84, -30 }, { 76, -38 }, { 84, -44 } }) do
		Kit.box(fix, "GardenPallet" .. i, V(p[1] - 2.5, FY, p[2] - 2.5), V(p[1] + 2.5, 1.6, p[2] + 2.5), C.WoodLight, M.WoodPlanks)
		if not lootNear(p[1], p[2], 2, 2) then
			Kit.box(fix, "SoilBags" .. i, V(p[1] - 2, 1.6, p[2] - 2), V(p[1] + 2, 3, p[2] + 2), rgb(96, 80, 60), M.Fabric)
		end
	end

	------------------------------------------------------------------------------------------
	-- REFRIGERATION: dead dairy/frozen wall + beverage coolers
	------------------------------------------------------------------------------------------
	for _, seg in ipairs({ { -84, -36 }, { -24, 24 }, { 36, 84 } }) do
		local x = seg[1]
		while x < seg[2] - 0.1 do
			local w = math.min(6, seg[2] - x)
			local unit = Kit.model("ReachInCooler", fix)
			Kit.box(unit, "Case", V(x, FY, -57.4), V(x + w, 9, -53.6), rgb(176, 178, 176), M.Metal)
			Kit.part(unit, "GlassDoor", V(w - 0.4, 7, 0.2), CFrame.new(x + w / 2, FY + 4.4, -53.45), C.Glass, M.Glass, { Transparency = 0.35 })
			Kit.box(unit, "Interior", V(x + 0.3, FY + 1, -57), V(x + w - 0.3, 8.4, -54), rgb(60, 66, 70), M.SmoothPlastic, { CanCollide = false })
			if rnd() < 0.5 then
				Kit.box(unit, "SpoiledStock", V(x + 0.6, FY + 1.2, -56.6), V(x + w - 0.6, FY + 2.4, -54.4), rgb(160, 150, 120), M.SmoothPlastic, { CanCollide = false })
			end
			x += w
		end
	end
	Kit.sign(fix, "DairySign", V(20, 2.4, 0.3), CFrame.new(-60, 12.5, -53.2) * CFrame.Angles(0, rad(180), 0), "DAIRY & FROZEN", rgb(60, 84, 110), rgb(230, 226, 210), { ppu = 24 })
	Kit.part(fix, "CoolerPuddle", V(14, 0.04, 5), CFrame.new(-4, FY + 0.02, -50), rgb(110, 120, 124), M.Glass, { Transparency = 0.5, CanCollide = false, CanQuery = false, CastShadow = false })

	------------------------------------------------------------------------------------------
	-- STOCKROOM & LOADING DOCK (materials and tools live here: the long, risky run)
	------------------------------------------------------------------------------------------
	for i = 0, 7 do
		local rx = -84 + i * 22
		local rack = Kit.model("PalletRack", fix)
		for s = -1, 1, 2 do
			Kit.box(rack, "Upright", V(rx + s * 9 - 0.3, FY, -83), V(rx + s * 9 + 0.3, 13, -78.5), rgb(60, 90, 140), M.Metal)
		end
		for _, by in ipairs({ 2.6, 7 }) do
			Kit.box(rack, "Beam", V(rx - 9, by, -83), V(rx + 9, by + 0.4, -78.5), rgb(196, 110, 50), M.Metal)
			if not lootNear(rx, -79.4, 9, 2) or by > 3 then
				P.boxStack(rack, CFrame.new(rx - 4, by + 0.4, -80.8), 2)
				P.boxStack(rack, CFrame.new(rx + 4, by + 0.4, -80.8), 1 + (i % 2))
			end
		end
	end
	Kit.box(fix, "LumberRack", V(-74, FY, -76), V(-60, 1.6, -62), C.WoodDark, M.WoodPlanks)
	Kit.box(fix, "PlankStackA", V(-73, 1.6, -75), V(-68, 2.1, -62.5), C.WoodLight, M.WoodPlanks)
	Kit.box(fix, "ScrapBin", V(56, FY, -76), V(66, 1.6, -68), C.Rust, M.CorrodedMetal)
	Kit.box(fix, "Workbench", V(70, FY, -68), V(80, 3.4, -64), C.WoodDark, M.WoodPlanks)
	Kit.box(fix, "WaterPallet", V(32, FY, -71), V(40, 1.6, -65), C.WoodLight, M.WoodPlanks)
	Kit.box(fix, "ShrinkWrappedCases", V(33, 1.6, -71), V(39, 3.4, -69), rgb(90, 130, 160), M.Plastic, { Transparency = 0.2 })
	Kit.box(fix, "Baler", V(-20, FY, -82), V(-12, 9, -76), rgb(120, 124, 60), M.Metal)
	P.boxStack(fix, CFrame.new(10, FY, -66), 4)
	P.boxStack(fix, CFrame.new(-44, FY, -64), 3)
	P.debris(fix, V(0, FY, -68), 6, 14, 311, { C.Cardboard, C.Cardboard, C.Plastic })

	------------------------------------------------------------------------------------------
	-- LIGHTING: emergency fluorescent strips (most dead, a few flickering), exit signs
	------------------------------------------------------------------------------------------
	local n = 0
	for x = -84, 84, 21 do
		for z = -70, 76, 16 do
			n += 1
			local on = (n % 3 == 0) or (n % 7 == 1)
			local flick = on and (n % 11 == 0)
			Kit.light(lights, "FluorescentTube", V(x, CEIL - 0.3, z), {
				kind = "Tube",
				on = on,
				group = "Supermarket",
				flicker = flick,
				brightness = if z < BACK_WALL_Z then 0.8 else 1.1,
				range = 22,
				angle = 120,
				color = rgb(214, 232, 226),
				shadows = (n % 4 == 0),
			})
		end
	end
	-- 0.7.4c: the ceiling grid lights the floor between the aisles, not the shelves. Tubes hung low over
	-- the middle of each aisle spread down to both shelf faces, where the products and the loot are, and
	-- leave the ceiling dark (seen live: a PointLight lit the whole ceiling and lost the mood). One in
	-- four is dead, a different one in each aisle, so the aisles stay uneven. The stockroom (7 of the 24
	-- items) gets bare warm work bulbs over the loot piles only; its corners stay dark.
	for ai, ax in ipairs({ -46, -34, -22, 22, 34, 46 }) do
		for zi, z in ipairs({ -32, -17, -2, 13 }) do
			local on = zi ~= ((ai * 3) % 4) + 1
			Kit.light(lights, "AisleTube", V(ax, 12.5, z), {
				kind = "Tube",
				spread = 150,
				on = on,
				group = "Supermarket",
				brightness = 1,
				range = 14,
				color = rgb(214, 232, 226),
				shadows = zi == 2,
			})
			Kit.box(fix, "AisleTubeWire", V(ax - 0.05, 12.65, z - 0.05), V(ax + 0.05, CEIL, z + 0.05), C.MetalDark, M.Metal, { CanCollide = false, CanQuery = false, CastShadow = false })
		end
	end
	for _, b in ipairs({ { -67, -69 }, { 64, -69 }, { 36, -66 }, { -40, -76 } }) do
		Kit.light(lights, "WorkBulb", V(b[1], 10, b[2]), {
			kind = "Lamp",
			size = V(0.45, 0.6, 0.45),
			group = "Supermarket",
			brightness = 1.1,
			range = 16,
			color = rgb(255, 196, 128),
			shadows = true,
		})
		Kit.box(fix, "WorkBulbCord", V(b[1] - 0.04, 10.6, b[2] - 0.04), V(b[1] + 0.04, CEIL, b[2] + 0.04), C.MetalDark, M.Rubber, { CanCollide = false, CanQuery = false, CastShadow = false })
	end
	for _, ex in ipairs({ { -30, BACK_WALL_Z + 0.7 }, { 30, BACK_WALL_Z + 0.7 }, { 0, Z1 - 1 } }) do
		local s = Kit.sign(fix, "ExitSign", V(3, 1, 0.3), CFrame.new(ex[1], FY + 12.2, ex[2]) * CFrame.Angles(0, rad(if ex[2] > 0 then 0 else 180), 0), "EXIT", rgb(40, 16, 14), rgb(255, 90, 70), { ppu = 30 })
		local pl = R.Instance.new("PointLight")
		pl.Color = rgb(255, 80, 60)
		pl.Brightness = 0.5
		pl.Range = 9
		pl.Shadows = false
		pl:SetAttribute("BaseBrightness", 0.5)
		pl.Parent = s
		s:SetAttribute("LightGroup", "Supermarket")
	end

	------------------------------------------------------------------------------------------
	-- EXTERIOR: parking lot seen through the glass, facade signage
	------------------------------------------------------------------------------------------
	Kit.box(ext, "ParkingLot", V(-140, FY - 1, Z1), V(140, FY - 0.05, 160), C.Asphalt, M.Asphalt)
	for i = -6, 6 do
		Kit.part(ext, "ParkingLine", V(0.4, 0.05, 16), CFrame.new(i * 12, FY - 0.02, 112), C.White:Lerp(C.Asphalt, 0.4), M.SmoothPlastic, { CanCollide = false, CanQuery = false })
	end
	for i, p in ipairs({ { -30, 110, 20, rgb(120, 60, 56) }, { 18, 116, -10, rgb(90, 104, 110) }, { 54, 108, 80, rgb(150, 146, 130) } }) do
		local car = Kit.model("ParkedCar", ext)
		local cf = CFrame.new(p[1], FY, p[2]) * CFrame.Angles(0, rad(p[3]), 0)
		Kit.part(car, "Body", V(6.6, 2.2, 14), cf * CFrame.new(0, 1.6, 0), p[4], M.Metal)
		Kit.part(car, "Cabin", V(6, 2, 7), cf * CFrame.new(0, 3.6, 0.5), rgb(60, 66, 70), M.Glass, { Transparency = 0.3 })
		_ = i
	end
	for _, lx in ipairs({ -60, 0, 60 }) do
		Kit.box(ext, "LampPost", V(lx - 0.4, FY, 128), V(lx + 0.4, 24, 128.8), C.MetalDark, M.Metal)
		Kit.box(ext, "LampHead", V(lx - 2, 24, 127.4), V(lx + 2, 24.8, 129.4), C.MetalDark, M.Metal)
	end
	Kit.sign(ext, "StoreSign", V(44, 6, 0.6), CFrame.new(0, WALL_TOP - 3.5, Z1 + 1.2) * CFrame.Angles(0, rad(180), 0), "FAIRVIEW MARKET", rgb(150, 54, 46), rgb(236, 226, 200), { ppu = 12, font = Enum.Font.SourceSansBold })
	-- 0.7.4c Day 0: the store is open and the card machines are down (was "CLOSED - NO WATER")
	Kit.sign(ext, "PaintedWarning", V(16, 3, 0.1), CFrame.new(-40, 15, Z1 + 0.8) * CFrame.Angles(0, rad(180), 0), "CASH ONLY", outer, rgb(40, 40, 40), { ppu = 14, font = Enum.Font.Arcade })

	------------------------------------------------------------------------------------------
	-- SPAWNS (inside the entrance, facing the aisles)
	------------------------------------------------------------------------------------------
	for i, x in ipairs({ -6, -2, 2, 6 }) do
		Kit.anchor(spawnF, "Spawn_" .. i, CFrame.lookAt(V(x, FY + 3, 68), V(x, FY + 3, 0)))
	end
	local spawnLoc = R.Instance.new("SpawnLocation")
	spawnLoc.Name = "SupermarketSpawn"
	spawnLoc.Size = V(10, 0.2, 6)
	spawnLoc.CFrame = CFrame.new(0, FY + 0.1, 70)
	spawnLoc.Anchored = true
	spawnLoc.Transparency = 1
	spawnLoc.CanCollide = false
	spawnLoc.CanQuery = false
	spawnLoc.Duration = 0
	spawnLoc.Parent = gp

	------------------------------------------------------------------------------------------
	-- 0.7.4c TEXTURE BATCH 2 (visual only): painted block walls, drop ceiling tiles, and the shared
	-- asphalt, rust and cardboard; decal cards. Placed without rnd() so the rest of the layout keeps
	-- its seed.
	------------------------------------------------------------------------------------------
	if TX then
		local rules = {
			{ variant = "OwnerCinderblockPainted", material = M.Brick, match = function(p, n)
				return p:IsDescendantOf(arch) and (p.Material == M.Brick or (p.Material == M.Concrete and string.sub(n, 1, 13) == "StockroomWall"))
			end },
			{ variant = "OwnerCeilingTiles", material = M.Plaster, match = function(p, n) return string.sub(n, 1, 11) == "DropCeiling" or n == "DanglingTile" end },
		}
		for _, r in ipairs(Kit.sharedSurfaceRules()) do
			table.insert(rules, r)
		end
		Kit.dressSurfaces(root, rules)

		local marks = Kit.model("StoreDecals", fix)
		-- a price strip on every gondola shelf edge, at a different spot on each
		for gi, gx in ipairs(GONDOLA_X) do
			for li, sy in ipairs(SHELF_Y) do
				for _, side in ipairs({ -1, 1 }) do
					local slot = (gi * 3 + li * 5 + (side + 1)) % 7
					local z = GZ0 + 4 + slot * ((GZ1 - GZ0 - 8) / 6)
					Kit.decalCard(marks, "PriceStrip", V(gx + side * 2.012, sy, z), V(side, 0, 0), 3.1, 3.1, TX.Decals.PriceStrip)
				end
			end
		end
		-- Day 0 logic (owner, 2026-12-17): the store is seen on the first day of the collapse, so nothing
		-- here tells of a later time. The missing posters and the DO NOT OPEN spray were removed; the
		-- handprints (panic at the glass) stay.
		-- handprints on the inside of three storefront panes
		for _, p in ipairs({ { -30, 5.2 }, { 34, 5.8 }, { 54, 4.6 } }) do
			Kit.decalCard(marks, "HandprintsGlass", V(p[1], p[2], Z1 - 0.112), V(0, 0, -1), 2.6, 2.6, TX.Decals.HandprintsGlass)
		end
	end

	return root
end
