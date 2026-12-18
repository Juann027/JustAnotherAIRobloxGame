--!nocheck
--[[
	MapKit.luau (0.7.2)
	Pure geometry helpers for the authored environment.

	This module never touches game services, so the exact same code runs:
	  * offline in Lune (tools/build_map.luau) to produce map/AuthoredMap.rbxm, which Rojo
	    places at Workspace.AuthoredMap, and
	  * in Roblox (fallback only) if Workspace.AuthoredMap is missing at server start.

	Usage: local Kit = require(MapKit)({ Instance = Instance, Vector3 = Vector3, CFrame = CFrame,
		Color3 = Color3, Enum = Enum, UDim2 = UDim2, Font = Font })
]]

return function(R)
	local Instance, Vector3, CFrame, Color3, Enum, UDim2 = R.Instance, R.Vector3, R.CFrame, R.Color3, R.Enum, R.UDim2

	local Kit = {}
	Kit.R = R

	local rgb = Color3.fromRGB
	Kit.rgb = rgb

	-- Moderately desaturated late-90s suburban palette
	Kit.C = {
		Siding = rgb(150, 156, 146),
		SidingDark = rgb(112, 118, 110),
		Trim = rgb(206, 200, 184),
		TrimDirty = rgb(170, 164, 148),
		Foundation = rgb(118, 114, 108),
		Brick = rgb(124, 82, 68),
		Roof = rgb(66, 62, 64),
		InteriorWall = rgb(196, 186, 162),
		InteriorWallGreen = rgb(150, 160, 136),
		InteriorWallBlue = rgb(140, 152, 162),
		InteriorWallRose = rgb(176, 150, 140),
		Wallpaper = rgb(170, 150, 120),
		Ceiling = rgb(208, 204, 194),
		WoodFloor = rgb(122, 92, 66),
		WoodFloorDark = rgb(92, 70, 52),
		Carpet = rgb(110, 98, 88),
		CarpetBlue = rgb(78, 88, 104),
		Tile = rgb(176, 174, 164),
		Linoleum = rgb(160, 152, 128),
		Concrete = rgb(128, 128, 124),
		ConcreteDark = rgb(96, 96, 94),
		Wood = rgb(124, 96, 70),
		WoodDark = rgb(84, 64, 48),
		WoodLight = rgb(164, 136, 100),
		Metal = rgb(128, 132, 136),
		MetalDark = rgb(72, 76, 80),
		Rust = rgb(120, 78, 56),
		Fabric = rgb(108, 118, 110),
		FabricRed = rgb(120, 70, 64),
		FabricBlue = rgb(84, 96, 118),
		Glass = rgb(150, 176, 186),
		Grass = rgb(84, 98, 66),
		GrassDry = rgb(118, 116, 80),
		Dirt = rgb(98, 82, 64),
		Asphalt = rgb(58, 58, 60),
		Pavement = rgb(132, 130, 124),
		Fence = rgb(122, 104, 84),
		White = rgb(214, 212, 204),
		Black = rgb(28, 28, 30),
		Cardboard = rgb(156, 126, 90),
		Plastic = rgb(176, 172, 160),
		Hazard = rgb(186, 150, 52),
		Blood = rgb(84, 36, 32),
	}
	local C = Kit.C
	local M = Enum.Material

	function Kit.folder(name: string, parent: Instance)
		local f = Instance.new("Folder")
		f.Name = name
		f.Parent = parent
		return f
	end

	function Kit.model(name: string, parent: Instance)
		local m = Instance.new("Model")
		m.Name = name
		m.Parent = parent
		return m
	end

	-- opts: Transparency, CanCollide, CanQuery, CastShadow, Shape, Class, Attributes, Reflectance
	function Kit.part(parent, name, size, cf, color, material, opts)
		opts = opts or {}
		local p = Instance.new(opts.Class or "Part")
		p.Name = name
		p.Anchored = true
		p.Size = size
		p.CFrame = cf
		p.Color = color or C.Concrete
		p.Material = material or M.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		if opts.Shape then
			p.Shape = opts.Shape
		end
		if opts.Transparency then
			p.Transparency = opts.Transparency
		end
		if opts.Reflectance then
			p.Reflectance = opts.Reflectance
		end
		if opts.CanCollide == false then
			p.CanCollide = false
		end
		if opts.CanQuery == false then
			p.CanQuery = false
			p.CanTouch = false
		end
		if opts.CastShadow == false then
			p.CastShadow = false
		end
		if opts.Attributes then
			for k, v in pairs(opts.Attributes) do
				p:SetAttribute(k, v)
			end
		end
		if opts.MaterialVariant then
			p.MaterialVariant = opts.MaterialVariant -- a MaterialVariant in MaterialService with this part's Material
		end
		p.Parent = parent
		return p
	end

	-- 0.7.4b: an image stuck on a surface. A thin invisible card carries the Decal on its Front face,
	-- which points along `normal`. Never collides, never blocks a focus raycast.
	-- 0.7.4c opts: up = the direction the top of the image points to; twoSided = also on the Back face
	-- (a decal on the Back face reads the right way round from behind); lightInfluence = draw it on a
	-- SurfaceGui that is partly self-lit (0 = full glow, 1 = lit like a decal).
	function Kit.decalCard(parent, name, center: Vector3, normal: Vector3, width, height, image: string, opts)
		opts = opts or {}
		local up = opts.up or (if math.abs(normal.Y) > 0.9 then Vector3.new(0, 0, 1) else Vector3.new(0, 1, 0))
		local card = Kit.part(parent, name, Vector3.new(width, height, 0.02), CFrame.lookAt(center, center + normal, up), C.White, M.SmoothPlastic, {
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
		local faces = { { "Image", Enum.NormalId.Front } }
		if opts.twoSided then
			table.insert(faces, { "ImageBack", Enum.NormalId.Back })
		end
		for _, f in ipairs(faces) do
			if opts.lightInfluence then
				-- partly self-lit (signs hung above the emergency lights): an image on a SurfaceGui
				local sg = Instance.new("SurfaceGui")
				sg.Name = f[1]
				sg.Face = f[2]
				sg.LightInfluence = opts.lightInfluence
				sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
				sg.PixelsPerStud = 32
				local img = Instance.new("ImageLabel")
				img.Name = "Picture"
				img.BackgroundTransparency = 1
				img.Size = UDim2.fromScale(1, 1)
				img.Image = image
				img.Parent = sg
				sg.Parent = card
			else
				local decal = Instance.new("Decal")
				decal.Name = f[1]
				decal.Texture = image
				decal.Face = f[2]
				decal.Parent = card
			end
		end
		return card
	end

	-- 0.7.4c: put the owner's MaterialVariants on parts that already exist. `rules` is a list of
	-- { variant, material, match = function(part, name) }; the first rule that matches wins. The part
	-- takes the variant's base material (walls only: shape, size and collision do not change) and turns
	-- white, because the part colour tints the map. Parts that already carry a variant (the living room
	-- pilot) are left alone, and so is anything under the `skip` instances. Returns how many parts each variant got.
	function Kit.dressSurfaces(root: Instance, rules, skip)
		local counts = {}
		local function skipped(p)
			for _, s in ipairs(skip or {}) do
				if p:IsDescendantOf(s) then
					return true
				end
			end
			return false
		end
		for _, p in ipairs(root:GetDescendants()) do
			if p:IsA("BasePart") and p.MaterialVariant == "" and p.Transparency < 1 and not skipped(p) then
				for _, rule in ipairs(rules) do
					if rule.match(p, p.Name) then
						p.Material = rule.material
						p.MaterialVariant = rule.variant
						p.Color = Color3.fromRGB(255, 255, 255)
						counts[rule.variant] = (counts[rule.variant] or 0) + 1
						break
					end
				end
			end
		end
		return counts
	end

	-- 0.7.4c: surfaces that look the same in the shelter and the supermarket. The cracked asphalt and the
	-- dead-grass yard were tried and removed by owner decision (2026-12-17): the outdoor ground keeps the
	-- engine materials.
	function Kit.sharedSurfaceRules()
		return {
			{ variant = "OwnerMetalRusty", material = M.CorrodedMetal, match = function(p) return p.Material == M.CorrodedMetal end },
			{ variant = "OwnerRoofShingles", material = M.RoofShingles, match = function(p) return p.Material == M.RoofShingles end },
			{ variant = "OwnerCardboard", material = M.Cardboard, match = function(p, n) return p.Material == M.Cardboard and n ~= "Pegboard" end },
		}
	end

	-- Axis-aligned box from two corners (any order)
	function Kit.box(parent, name, a: Vector3, b: Vector3, color, material, opts)
		local lo = Vector3.new(math.min(a.X, b.X), math.min(a.Y, b.Y), math.min(a.Z, b.Z))
		local hi = Vector3.new(math.max(a.X, b.X), math.max(a.Y, b.Y), math.max(a.Z, b.Z))
		local size = hi - lo
		if size.X < 0.05 or size.Y < 0.05 or size.Z < 0.05 then
			return nil
		end
		return Kit.part(parent, name, size, CFrame.new((lo + hi) / 2), color, material, opts)
	end

	-- Invisible, non-colliding, non-queryable marker used by gameplay code
	function Kit.anchor(parent, name, cf, attrs, size)
		return Kit.part(parent, name, size or Vector3.new(1, 1, 1), cf, C.White, M.SmoothPlastic, {
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Attributes = attrs,
		})
	end

	-- Invisible collision blocker (property boundary, guard rails)
	function Kit.blocker(parent, name, a, b)
		return Kit.box(parent, name, a, b, C.White, M.SmoothPlastic, {
			Transparency = 1,
			CanQuery = false,
			CastShadow = false,
		})
	end

	--[[
		Wall with any number of rectangular openings.
		axis "X": wall runs along X between a0..a1 at Z = fixed.  axis "Z": runs along Z at X = fixed.
		openings: { { c = center along axis, w = width, b = bottom Y, t = top Y } }
	]]
	function Kit.wall(parent, name, axis, fixed, a0, a1, y0, y1, thickness, openings, color, material, opts)
		-- Only openings that cross this wall band cut it; the others (e.g. an upper-floor window above a
		-- ground-floor door in a stacked exterior wall) leave the band solid. Filtering first avoids a
		-- non-crossing opening's solid span covering a crossing opening that overlaps it in plan.
		local crossing = {}
		for _, o in ipairs(openings or {}) do
			if o.b < y1 and o.t > y0 then
				table.insert(crossing, o)
			end
		end
		openings = crossing
		table.sort(openings, function(o1, o2)
			return o1.c < o2.c
		end)
		local half = thickness / 2
		local function seg(s0, s1, sy0, sy1, suffix)
			if s1 - s0 < 0.05 or sy1 - sy0 < 0.05 then
				return
			end
			if axis == "X" then
				Kit.box(parent, name .. suffix, Vector3.new(s0, sy0, fixed - half), Vector3.new(s1, sy1, fixed + half), color, material, opts)
			else
				Kit.box(parent, name .. suffix, Vector3.new(fixed - half, sy0, s0), Vector3.new(fixed + half, sy1, s1), color, material, opts)
			end
		end
		local cursor = a0
		for i, o in ipairs(openings) do
			local o0, o1 = o.c - o.w / 2, o.c + o.w / 2
			o0 = math.max(o0, cursor)
			seg(cursor, o0, y0, y1, "_S" .. i)
			seg(o0, o1, y0, math.min(o.b, y1), "_Sill" .. i)
			seg(o0, o1, math.max(o.t, y0), y1, "_Head" .. i)
			cursor = math.max(cursor, o1)
		end
		seg(cursor, a1, y0, y1, "_End")
	end

	-- Horizontal slab with rectangular holes: holes = { {x0, x1, z0, z1} }
	function Kit.slab(parent, name, x0, x1, z0, z1, y0, y1, holes, color, material, opts)
		holes = holes or {}
		local xs, zs = { x0, x1 }, { z0, z1 }
		for _, h in ipairs(holes) do
			table.insert(xs, h[1])
			table.insert(xs, h[2])
			table.insert(zs, h[3])
			table.insert(zs, h[4])
		end
		table.sort(xs)
		table.sort(zs)
		local function inHole(cx, cz)
			for _, h in ipairs(holes) do
				if cx > h[1] and cx < h[2] and cz > h[3] and cz < h[4] then
					return true
				end
			end
			return false
		end
		local n = 0
		for zi = 1, #zs - 1 do
			local za, zb = zs[zi], zs[zi + 1]
			if zb - za > 0.01 then
				local runStart = nil
				for xi = 1, #xs - 1 do
					local xa, xb = xs[xi], xs[xi + 1]
					if xb - xa > 0.01 then
						local solid = not inHole((xa + xb) / 2, (za + zb) / 2) and xa >= x0 and xb <= x1
						if solid and not runStart then
							runStart = xa
						elseif not solid and runStart then
							n += 1
							Kit.box(parent, name .. "_" .. n, Vector3.new(runStart, y0, za), Vector3.new(xa, y1, zb), color, material, opts)
							runStart = nil
						end
					end
				end
				if runStart then
					n += 1
					Kit.box(parent, name .. "_" .. n, Vector3.new(runStart, y0, za), Vector3.new(x1, y1, zb), color, material, opts)
				end
			end
		end
	end

	-- Straight rail between two points with posts/balusters underneath
	function Kit.rail(parent, name, a: Vector3, b: Vector3, height, color, opts)
		opts = opts or {}
		local top0, top1 = a + Vector3.new(0, height, 0), b + Vector3.new(0, height, 0)
		local len = (top1 - top0).Magnitude
		if len < 0.1 then
			return
		end
		Kit.part(parent, name .. "_Rail", Vector3.new(0.35, 0.3, len), CFrame.lookAt((top0 + top1) / 2, top1), color, M.Wood)
		local spacing = opts.Spacing or 1.6
		local count = math.max(1, math.floor(len / spacing))
		for i = 0, count do
			local t = i / count
			local base = a:Lerp(b, t)
			local isPost = (i == 0 or i == count)
			local w = if isPost then 0.45 else 0.18
			Kit.part(parent, name .. (if isPost then "_Post" else "_Baluster") .. i, Vector3.new(w, height, w), CFrame.new(base + Vector3.new(0, height / 2, 0)), color, M.Wood, { CanCollide = isPost })
		end
		-- invisible guard so avatars cannot slip between balusters
		local mid = (a + b) / 2 + Vector3.new(0, height / 2 + 0.5, 0)
		Kit.part(parent, name .. "_Guard", Vector3.new(0.3, height + 1, len), CFrame.lookAt(mid, mid + (b - a)), C.White, M.SmoothPlastic, {
			Transparency = 1,
			CanQuery = false,
			CastShadow = false,
		})
	end

	--[[
		Straight staircase with individual steps (solid stepped mass, closed underneath),
		tread boards, and an invisible smoothing ramp.
		p = { x0, x1, zFoot, dir (+1/-1 along Z while ascending), yBottom, yTop, steps, body, tread,
		      railX = { x values to place sloped handrails on } }
	]]
	function Kit.stairsZ(parent, name, p)
		local folder = Kit.model(name, parent)
		local rise = (p.yTop - p.yBottom) / p.steps
		local tread = p.tread or 1.3
		local dir = p.dir
		for i = 1, p.steps do
			local zA = p.zFoot + dir * (i - 1) * tread
			local zB = p.zFoot + dir * i * tread
			local topY = p.yBottom + i * rise
			Kit.box(folder, "StepBody_" .. i, Vector3.new(p.x0, p.yBottom, zA), Vector3.new(p.x1, topY - 0.18, zB), p.body or C.TrimDirty, M.SmoothPlastic)
			-- tread board with small nosing overhang toward the foot
			Kit.box(folder, "Tread_" .. i, Vector3.new(p.x0, topY - 0.18, zA - dir * 0.15), Vector3.new(p.x1, topY, zB), p.treadColor or C.Wood, M.WoodPlanks)
		end
		-- invisible smoothing ramp through the nosings
		local a = Vector3.new((p.x0 + p.x1) / 2, p.yBottom, p.zFoot - dir * tread)
		local b = Vector3.new((p.x0 + p.x1) / 2, p.yTop, p.zFoot + dir * (p.steps - 1) * tread)
		local len = (b - a).Magnitude
		local cf = CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, -0.2, 0)
		Kit.part(folder, "SmoothRamp", Vector3.new(math.abs(p.x1 - p.x0), 0.4, len), cf, C.White, M.SmoothPlastic, {
			Transparency = 1,
			CanQuery = false,
			CastShadow = false,
		})
		for idx, rx in ipairs(p.railX or {}) do
			local ra = Vector3.new(rx, p.yBottom + rise, p.zFoot + dir * 0.5 * tread)
			local rb = Vector3.new(rx, p.yTop, p.zFoot + dir * (p.steps - 0.5) * tread)
			Kit.rail(folder, "Handrail" .. idx, ra, rb, 3.0, p.railColor or C.WoodDark, { Spacing = 1.3 })
		end
		folder:SetAttribute("StepCount", p.steps)
		folder:SetAttribute("RiserHeight", rise)
		folder:SetAttribute("TreadDepth", tread)
		return folder
	end

	-- Door / window casing trims around an opening on a wall
	function Kit.casing(parent, name, axis, fixed, c, w, b, t, thickness, color)
		local depth = thickness + 0.3
		local trim = 0.35
		if axis == "X" then
			Kit.box(parent, name .. "_JambL", Vector3.new(c - w / 2 - trim, b, fixed - depth / 2), Vector3.new(c - w / 2, t, fixed + depth / 2), color, M.Wood)
			Kit.box(parent, name .. "_JambR", Vector3.new(c + w / 2, b, fixed - depth / 2), Vector3.new(c + w / 2 + trim, t, fixed + depth / 2), color, M.Wood)
			Kit.box(parent, name .. "_Header", Vector3.new(c - w / 2 - trim, t, fixed - depth / 2), Vector3.new(c + w / 2 + trim, t + trim, fixed + depth / 2), color, M.Wood)
		else
			Kit.box(parent, name .. "_JambL", Vector3.new(fixed - depth / 2, b, c - w / 2 - trim), Vector3.new(fixed + depth / 2, t, c - w / 2), color, M.Wood)
			Kit.box(parent, name .. "_JambR", Vector3.new(fixed - depth / 2, b, c + w / 2), Vector3.new(fixed + depth / 2, t, c + w / 2 + trim), color, M.Wood)
			Kit.box(parent, name .. "_Header", Vector3.new(fixed - depth / 2, t, c - w / 2 - trim), Vector3.new(fixed + depth / 2, t + trim, c + w / 2 + trim), color, M.Wood)
		end
	end

	-- Wall-aligned frame: local X runs along the wall, local Z is the wall normal, origin on the wall line at floor
	local function wallFrame(axis, fixed, c, yFloor)
		if axis == "X" then
			return CFrame.new(c, yFloor, fixed)
		end
		return CFrame.new(fixed, yFloor, c) * CFrame.Angles(0, math.rad(90), 0)
	end
	Kit.wallFrame = wallFrame

	--[[
		Hinged door rig: Frame (casing), Panel (moves), Handle + LockPlate (welded to panel), hinge pivot.
		opts = { id, w, h, inward = Vector3 (direction the door swings into), hingeSide = -1|1, color, assetKey, roomId }
		The Panel stores ClosedCFrame / OpenCFrame attributes used by WorldBuilder.ApplyDoorVisual.
	]]
	function Kit.doorRig(parent, name, axis, fixed, c, yFloor, wallThickness, opts)
		local model = Kit.model(name, parent)
		local w, h = opts.w or 4, opts.h or 7.6
		Kit.casing(model, "Frame", axis, fixed, c, w + 0.1, yFloor, yFloor + h + 0.1, wallThickness, opts.frameColor or C.Trim)
		local base = wallFrame(axis, fixed, c, yFloor)
		local localZWorld = base:VectorToWorldSpace(Vector3.new(0, 0, 1))
		local swing = if opts.inward and localZWorld:Dot(opts.inward) < 0 then -1 else 1
		local hingeSide = opts.hingeSide or -1
		local hingeX = hingeSide * w / 2
		local closed = base * CFrame.new(0, h / 2 + 0.05, 0)
		-- RotY(theta) maps local (x,0,0) to (x cos, 0, -x sin): to push the free edge toward swing*Z use theta = swing*sign*95deg
		local theta = math.rad(95) * swing * hingeSide
		local open = base * CFrame.new(hingeX, 0, 0) * CFrame.Angles(0, theta, 0) * CFrame.new(-hingeX, h / 2 + 0.05, 0)
		local panel = Kit.part(model, "Panel", Vector3.new(w - 0.1, h, 0.3), closed, opts.color or C.WoodDark, M.Wood, {
			Attributes = { ClosedCFrame = closed, OpenCFrame = open, Interactable = true },
		})
		-- panel inset details (late-90s six-panel look)
		for row = 0, 1 do
			local det = Kit.part(model, "PanelInset" .. row, Vector3.new(w * 0.62, h * 0.32, 0.36), closed * CFrame.new(0, (row - 0.5) * h * 0.42, 0), (opts.color or C.WoodDark):Lerp(C.Black, 0.12), M.Wood, { CanCollide = false })
			det.Anchored = false
			local wc = Instance.new("WeldConstraint")
			wc.Part0 = panel
			wc.Part1 = det
			wc.Parent = det
		end
		local handleSide = -hingeSide * (w / 2 - 0.45)
		for side = -1, 1, 2 do
			local handle = Kit.part(model, "Handle", Vector3.new(0.3, 0.3, 0.5), closed * CFrame.new(handleSide, -0.4, side * 0.3), C.Metal, M.Metal, { CanCollide = false })
			handle.Anchored = false
			local wc = Instance.new("WeldConstraint")
			wc.Part0 = panel
			wc.Part1 = handle
			wc.Parent = handle
		end
		local lock = Kit.part(model, "LockPlate", Vector3.new(0.3, 0.45, 0.42), closed * CFrame.new(handleSide, 0.35, 0), C.MetalDark, M.Metal, { CanCollide = false })
		lock.Anchored = false
		local lw = Instance.new("WeldConstraint")
		lw.Part0 = panel
		lw.Part1 = lock
		lw.Parent = lock
		local hinge = Instance.new("Attachment")
		hinge.Name = "HingePivot"
		hinge.CFrame = CFrame.new(hingeX, 0, 0)
		hinge.Parent = panel
		model:SetAttribute("Interactable", true)
		if opts.id then
			model:SetAttribute("DoorId", opts.id)
			panel:SetAttribute("DoorId", opts.id)
		end
		if opts.assetKey then
			model:SetAttribute("AssetKey", opts.assetKey)
			panel:SetAttribute("AssetKey", opts.assetKey)
		end
		if opts.roomId then
			panel:SetAttribute("RoomId", opts.roomId)
		end
		return model, panel
	end

	--[[
		Double-hung window: frame, sill, fixed upper sash, movable lower sash (WindowGlass), latch,
		barricade mount attachments and hidden cover planks.
	]]
	function Kit.windowRig(parent, name, axis, fixed, c, sillY, wallThickness, opts)
		opts = opts or {}
		local model = Kit.model(name, parent)
		local w, h = opts.w or 6, opts.h or 5
		Kit.casing(model, "Frame", axis, fixed, c, w, sillY, sillY + h, wallThickness, opts.frameColor or C.Trim)
		local base = wallFrame(axis, fixed, c, sillY)
		local inward = opts.inward or base:VectorToWorldSpace(Vector3.new(0, 0, 1))
		local localZWorld = base:VectorToWorldSpace(Vector3.new(0, 0, 1))
		local inSign = if localZWorld:Dot(inward) >= 0 then 1 else -1
		Kit.part(model, "Sill", Vector3.new(w + 0.9, 0.3, wallThickness + 0.9), base * CFrame.new(0, -0.15, 0), opts.frameColor or C.Trim, M.Wood)
		Kit.part(model, "MeetingRail", Vector3.new(w, 0.25, 0.3), base * CFrame.new(0, h / 2, 0), opts.frameColor or C.Trim, M.Wood, { CanCollide = false })
		Kit.part(model, "UpperSash", Vector3.new(w - 0.1, h / 2 - 0.1, 0.2), base * CFrame.new(0, h * 0.75, -inSign * 0.12), C.Glass, M.Glass, {
			Transparency = 0.55,
		})
		local closed = base * CFrame.new(0, h * 0.25, inSign * 0.12)
		local open = base * CFrame.new(0, h * 0.25 + h * 0.42, inSign * 0.26)
		local glass = Kit.part(model, "WindowGlass", Vector3.new(w - 0.1, h / 2 - 0.1, 0.2), closed, C.Glass, M.Glass, {
			Transparency = 0.5,
			Attributes = { ClosedCFrame = closed, OpenCFrame = open, Interactable = true },
		})
		if opts.id then
			glass:SetAttribute("WindowId", opts.id)
			model:SetAttribute("WindowId", opts.id)
		end
		glass:SetAttribute("AssetKey", opts.assetKey or "prop_shelter_window")
		model:SetAttribute("Interactable", true)
		local latch = Kit.part(model, "Latch", Vector3.new(0.6, 0.18, 0.3), base * CFrame.new(0, h / 2 + 0.2, inSign * 0.3), C.Metal, M.Metal, { CanCollide = false })
		latch:SetAttribute("Role", "WindowLatch")
		-- barricade attachment points (inside face)
		for i = 1, 3 do
			local a = Instance.new("Attachment")
			a.Name = "BarricadeMount_" .. i
			a.CFrame = CFrame.new(0, (i - 2) * 1.5 - h * 0.25, inSign * 0.55)
			a.Parent = glass
		end
		local cover = Kit.model("WindowCover", model)
		for i = 1, 3 do
			local rot = CFrame.Angles(0, 0, math.rad((i - 2) * 6))
			Kit.part(cover, "Plank_" .. i, Vector3.new(w + 0.8, 1.0, 0.35), base * CFrame.new(0, h / 2 + (i - 2) * 1.5, inSign * 0.6) * rot, C.Wood, M.WoodPlanks, {
				Transparency = 1,
				CanCollide = false,
			})
		end
		return model, glass
	end

	-- Decorative static window (no gameplay id): frame + glass, optional broken glass
	function Kit.staticWindow(parent, name, axis, fixed, c, sillY, wallThickness, w, h, broken)
		Kit.casing(parent, name, axis, fixed, c, w, sillY, sillY + h, wallThickness, C.TrimDirty)
		local base = wallFrame(axis, fixed, c, sillY)
		Kit.part(parent, name .. "_Sill", Vector3.new(w + 0.8, 0.3, wallThickness + 0.8), base * CFrame.new(0, -0.15, 0), C.TrimDirty, M.Wood)
		Kit.part(parent, name .. "_Mullion", Vector3.new(0.2, h, 0.3), base * CFrame.new(0, h / 2, 0), C.TrimDirty, M.Wood, { CanCollide = false })
		if broken then
			Kit.part(parent, name .. "_GlassShard", Vector3.new(w * 0.45, h * 0.4, 0.15), base * CFrame.new(-w * 0.25, h * 0.3, 0) * CFrame.Angles(0, 0, math.rad(8)), C.Glass, M.Glass, { Transparency = 0.5 })
			Kit.part(parent, name .. "_Boards", Vector3.new(w + 0.6, 0.9, 0.3), base * CFrame.new(0, h * 0.6, 0.55) * CFrame.Angles(0, 0, math.rad(-7)), C.Wood, M.WoodPlanks)
		else
			Kit.part(parent, name .. "_Glass", Vector3.new(w, h, 0.15), base * CFrame.new(0, h / 2, 0), C.Glass, M.Glass, { Transparency = 0.55 })
		end
	end

	-- Ceiling light fixture; group attribute lets runtime lighting profiles toggle it
	function Kit.light(parent, name, pos: Vector3, opts)
		opts = opts or {}
		local kind = opts.kind or "Bulb"
		local size = if opts.size then opts.size elseif kind == "Tube" then Vector3.new(1.2, 0.3, 5) elseif kind == "Lamp" then Vector3.new(1.4, 1.2, 1.4) else Vector3.new(1.6, 0.4, 1.6)
		local fixture = Kit.part(parent, name, size, CFrame.new(pos), opts.fixtureColor or C.White, if opts.on == false then M.SmoothPlastic else M.Neon, {
			CanCollide = false,
			CastShadow = false,
			Attributes = { LightGroup = opts.group or "Interior", Flicker = opts.flicker == true },
		})
		if opts.on == false then
			fixture.Color = C.MetalDark
			return fixture
		end
		-- opts.spread (degrees): a SpotLight pointing down that also reaches the sides but never the
		-- ceiling, for shelves beside an aisle light (0.7.4c)
		local light = Instance.new(if opts.spread then "SpotLight" elseif kind == "Lamp" then "PointLight" else "SurfaceLight")
		light.Brightness = opts.brightness or 1
		light.Range = opts.range or 18
		light.Color = opts.color or rgb(255, 228, 188)
		light.Shadows = opts.shadows ~= false
		if light:IsA("SurfaceLight") or light:IsA("SpotLight") then
			light.Face = Enum.NormalId.Bottom
			light.Angle = opts.spread or opts.angle or 120
		end
		light:SetAttribute("BaseBrightness", light.Brightness)
		light.Parent = fixture
		fixture.Color = (opts.color or rgb(255, 228, 188)):Lerp(C.White, 0.5)
		return fixture, light
	end

	-- Flat sign with a SurfaceGui text (diegetic signage instead of floating billboards)
	function Kit.sign(parent, name, size, cf, text, bg, fg, opts)
		opts = opts or {}
		local p = Kit.part(parent, name, size, cf, bg or C.White, opts.material or M.SmoothPlastic, { CanCollide = opts.CanCollide or false })
		local sg = Instance.new("SurfaceGui")
		sg.Face = opts.face or Enum.NormalId.Front
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = opts.ppu or 40
		sg.LightInfluence = 1
		sg.Parent = p
		local t = Instance.new("TextLabel")
		t.Name = "Text"
		t.BackgroundTransparency = 1
		t.Size = UDim2.fromScale(1, 1)
		t.Text = text
		t.TextScaled = true
		t.TextColor3 = fg or C.Black
		if R.Font then
			t.FontFace = R.Font.fromEnum(opts.font or Enum.Font.GothamBold)
		end
		t.Parent = sg
		return p, t
	end

	-- Move an authored subtree built at local origin to its world origin (parts + CFrame attributes)
	function Kit.translate(root: Instance, offset: Vector3)
		local shift = CFrame.new(offset)
		local function fix(inst)
			if inst:IsA("BasePart") then
				inst.CFrame = shift * inst.CFrame
			end
			for key, value in pairs(inst:GetAttributes()) do
				if typeof(value) == "CFrame" then
					inst:SetAttribute(key, shift * value)
				end
			end
		end
		fix(root)
		for _, d in ipairs(root:GetDescendants()) do
			fix(d)
		end
	end

	--------------------------------------------------------------------------------------------
	-- Low-poly furniture & props. All take a base CFrame at floor level (local -Z = front).
	--------------------------------------------------------------------------------------------
	local P = {}
	Kit.Props = P

	-- 0.7.4a: where an owner model stands in for this placeholder. `cf` is the floor point under the
	-- prop, facing the prop's front (LookVector). The server's OwnerAssetDresser reads these attributes;
	-- the placeholder stays as-is until the owner's model is imported (docs/ASSET_IMPORT.md).
	function Kit.ownerPivot(inst: Instance, assetKey: string, cf, span: number?)
		inst:SetAttribute("AssetKey", assetKey)
		inst:SetAttribute("OwnerPivot", cf)
		if span then
			inst:SetAttribute("OwnerSpan", span)
		end
		return inst
	end

	-- 0.7.4a: invisible volume that each client fills with decorative owner models from a shelf pool
	-- (AssetRegistry pools). Decor has no prompt, no ItemId and no collision: it is never loot.
	-- front: which local face the products face ("-Z", "+Z", "-X", "+X"); items stand on the bottom face.
	function Kit.decorVolume(parent, name, cf, size, pool: string, front: string?, clearance: number?)
		return Kit.part(parent, name, size, cf, C.White, M.SmoothPlastic, {
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Attributes = { DecorPool = pool, DecorFront = front or "-Z", DecorClearance = clearance or size.Y },
		})
	end

	-- An empty spot for an owner model that has no placeholder (decor, electronics, equipment).
	function Kit.ownerSpot(parent, name, cf, assetKey: string)
		local a = Kit.anchor(parent, name, cf * CFrame.new(0, 0.5, 0), { OwnerSpot = true }, Vector3.new(0.5, 0.5, 0.5))
		return Kit.ownerPivot(a, assetKey, cf)
	end

	function P.couch(parent, cf, color)
		local m = Kit.model("Couch", parent)
		Kit.ownerPivot(m, "prop_furniture_couch", cf)
		color = color or C.Fabric
		Kit.part(m, "Base", Vector3.new(7, 1.3, 3), cf * CFrame.new(0, 0.95, 0), color, M.Fabric)
		Kit.part(m, "Back", Vector3.new(7, 2.2, 0.8), cf * CFrame.new(0, 2, 1.1), color, M.Fabric)
		for s = -1, 1, 2 do
			Kit.part(m, "Arm", Vector3.new(0.7, 1.9, 3), cf * CFrame.new(s * 3.5, 1.25, 0), color:Lerp(C.Black, 0.1), M.Fabric)
		end
		for i = -1, 1 do
			Kit.part(m, "Cushion", Vector3.new(2.1, 0.45, 2.3), cf * CFrame.new(i * 2.15, 1.8, -0.25), color:Lerp(C.White, 0.08), M.Fabric, { CanCollide = false })
		end
		return m
	end

	function P.table(parent, cf, w, d, h, color)
		local m = Kit.model("Table", parent)
		Kit.ownerPivot(m, if h >= 2.5 then "prop_furniture_dining_table" else "prop_furniture_coffee_table", cf)
		color = color or C.Wood
		Kit.part(m, "Top", Vector3.new(w, 0.3, d), cf * CFrame.new(0, h - 0.15, 0), color, M.Wood)
		for sx = -1, 1, 2 do
			for sz = -1, 1, 2 do
				Kit.part(m, "Leg", Vector3.new(0.35, h - 0.3, 0.35), cf * CFrame.new(sx * (w / 2 - 0.35), (h - 0.3) / 2, sz * (d / 2 - 0.35)), color:Lerp(C.Black, 0.15), M.Wood)
			end
		end
		return m
	end

	function P.chair(parent, cf, color, toppled)
		local m = Kit.model("Chair", parent)
		color = color or C.WoodDark
		local base = if toppled then cf * CFrame.new(0, 0.9, 0) * CFrame.Angles(math.rad(-90), 0, math.rad(20)) * CFrame.new(0, -0.9, 0) else cf
		Kit.ownerPivot(m, "prop_furniture_chair", base)
		Kit.part(m, "Seat", Vector3.new(1.8, 0.25, 1.8), base * CFrame.new(0, 1.9, 0), color, M.Wood)
		Kit.part(m, "Back", Vector3.new(1.8, 2.0, 0.22), base * CFrame.new(0, 3.0, 0.8), color, M.Wood)
		for sx = -1, 1, 2 do
			for sz = -1, 1, 2 do
				Kit.part(m, "Leg", Vector3.new(0.22, 1.8, 0.22), base * CFrame.new(sx * 0.75, 0.9, sz * 0.75), color, M.Wood)
			end
		end
		return m
	end

	function P.bed(parent, cf, w, color)
		local m = Kit.model("Bed", parent)
		Kit.ownerPivot(m, "prop_furniture_bed", cf)
		w = w or 5
		Kit.part(m, "Frame", Vector3.new(w + 0.4, 1.0, 8), cf * CFrame.new(0, 0.6, 0), C.WoodDark, M.Wood)
		Kit.part(m, "Mattress", Vector3.new(w, 0.8, 7.6), cf * CFrame.new(0, 1.5, 0), C.White:Lerp(C.Plastic, 0.4), M.Fabric)
		Kit.part(m, "Blanket", Vector3.new(w + 0.1, 0.3, 5), cf * CFrame.new(0, 1.95, -1.1), color or C.FabricBlue, M.Fabric, { CanCollide = false })
		Kit.part(m, "Pillow", Vector3.new(w * 0.7, 0.45, 1.4), cf * CFrame.new(0, 2.05, 2.9), C.White, M.Fabric, { CanCollide = false })
		Kit.part(m, "Headboard", Vector3.new(w + 0.4, 3.2, 0.4), cf * CFrame.new(0, 1.6, 4.0), C.WoodDark, M.Wood)
		return m
	end

	-- decorPool (0.7.4a, optional): fill each level with decorative owner models from that pool
	function P.shelf(parent, cf, w, h, d, levels, color, material, decorPool: string?)
		local m = Kit.model("ShelfUnit", parent)
		color = color or C.Metal
		material = material or M.Metal
		for s = -1, 1, 2 do
			Kit.part(m, "Upright", Vector3.new(0.25, h, d), cf * CFrame.new(s * (w / 2 - 0.125), h / 2, 0), color:Lerp(C.Black, 0.2), material)
		end
		local step = (h - 0.6) / math.max(1, levels - 1)
		for i = 0, levels - 1 do
			local y = 0.4 + i * step
			Kit.part(m, "Board" .. i, Vector3.new(w, 0.18, d), cf * CFrame.new(0, y, 0), color, material)
			if decorPool then
				local clearance = if i < levels - 1 then step - 0.18 else math.max(0.6, h - y - 0.09)
				Kit.decorVolume(m, "DecorVolume" .. i, cf * CFrame.new(0, y + 0.09 + clearance / 2, -0.05),
					Vector3.new(w - 0.5, clearance, d - 0.2), decorPool, "-Z", clearance - 0.05)
			end
		end
		Kit.part(m, "BackPanel", Vector3.new(w, h, 0.1), cf * CFrame.new(0, h / 2, d / 2 - 0.05), color:Lerp(C.Black, 0.3), material, { CanCollide = false })
		return m
	end

	function P.crate(parent, cf, s, color, material)
		s = s or Vector3.new(2, 2, 2)
		return Kit.part(parent, "Crate", s, cf * CFrame.new(0, s.Y / 2, 0), color or C.Wood, material or M.WoodPlanks)
	end

	function P.boxStack(parent, cf, n)
		local m = Kit.model("CardboardBoxes", parent)
		for i = 0, n - 1 do
			local s = Vector3.new(1.8 - (i % 2) * 0.3, 1.3, 1.5)
			Kit.part(m, "Box" .. i, s, cf * CFrame.new(((i % 3) - 1) * 0.15, 0.65 + i * 1.3, 0) * CFrame.Angles(0, math.rad((i * 37) % 20 - 10), 0), C.Cardboard, M.Cardboard)
		end
		return m
	end

	function P.barrel(parent, cf, color)
		return Kit.part(parent, "Barrel", Vector3.new(3.2, 2.4, 2.4), cf * CFrame.new(0, 1.6, 0) * CFrame.Angles(0, 0, math.rad(90)), color or C.FabricBlue, M.Plastic, { Shape = Enum.PartType.Cylinder })
	end

	function P.counter(parent, cf, len, color, topColor)
		local m = Kit.model("Counter", parent)
		Kit.ownerPivot(m, "prop_furniture_kitchen_counter", cf, len)
		Kit.part(m, "Cabinets", Vector3.new(len, 3.0, 2.2), cf * CFrame.new(0, 1.5, 0), color or C.WoodLight, M.Wood)
		Kit.part(m, "Top", Vector3.new(len + 0.2, 0.25, 2.5), cf * CFrame.new(0, 3.1, -0.1), topColor or C.Tile, M.CeramicTiles)
		local doors = math.max(1, math.floor(len / 2))
		for i = 1, doors do
			local x = -len / 2 + (i - 0.5) * (len / doors)
			Kit.part(m, "Knob", Vector3.new(0.2, 0.2, 0.2), cf * CFrame.new(x + 0.6, 2.3, -1.15), C.Metal, M.Metal, { CanCollide = false })
			Kit.part(m, "DoorLine", Vector3.new(0.06, 2.4, 0.05), cf * CFrame.new(x - len / doors / 2 + 0.03, 1.5, -1.12), C.WoodDark, M.Wood, { CanCollide = false })
		end
		return m
	end

	function P.crt(parent, cf)
		local m = Kit.model("CRT_TV", parent)
		Kit.ownerPivot(m, "prop_electronics_crt_tv", cf)
		Kit.part(m, "Body", Vector3.new(2.6, 2.2, 2.2), cf * CFrame.new(0, 1.1, 0), rgb(54, 52, 50), M.Plastic)
		Kit.part(m, "Screen", Vector3.new(2.0, 1.6, 0.1), cf * CFrame.new(0, 1.2, -1.11), rgb(36, 44, 42), M.Glass, { CanCollide = false })
		return m
	end

	function P.debris(parent, center: Vector3, radius, count, seed, palette)
		local m = Kit.model("Debris", parent)
		palette = palette or { C.Cardboard, C.Plastic, C.WoodLight, C.MetalDark }
		local s = seed or 7
		local function rnd()
			s = (s * 1103515245 + 12345) % 2147483648
			return s / 2147483648
		end
		for i = 1, count do
			local ang, r = rnd() * math.pi * 2, rnd() * radius
			local size = Vector3.new(0.3 + rnd() * 1.1, 0.12 + rnd() * 0.3, 0.3 + rnd() * 0.9)
			local pos = center + Vector3.new(math.cos(ang) * r, size.Y / 2, math.sin(ang) * r)
			Kit.part(m, "Piece" .. i, size, CFrame.new(pos) * CFrame.Angles(0, rnd() * 6.28, (rnd() - 0.5) * 0.3), palette[(i % #palette) + 1], M.SmoothPlastic, {
				CanCollide = false,
				CastShadow = false,
				CanQuery = false,
			})
		end
		return m
	end

	function P.rug(parent, cf, w, d, color)
		return Kit.part(parent, "Rug", Vector3.new(w, 0.06, d), cf * CFrame.new(0, 0.03, 0), color or C.FabricRed, M.Fabric, { CanCollide = false, CastShadow = false })
	end

	return Kit
end
