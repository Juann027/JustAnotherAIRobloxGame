-- Survival dossier primitives. All coordinates are in safe-area pixels.
local TS = game:GetService("TweenService")
local U = { gap = 8, beat = 0.14, reduced = false }
local rgb = Color3.fromHex
U.ink = rgb("141614")
U.paper = rgb("F3ECDB")
U.muted = rgb("C0BEB0")
U.amber = rgb("F2BB64")
U.olive = rgb("B6CA91")
U.rust = rgb("FF9781")
U.water = rgb("9BCAD1")
U.panel = rgb("212420")
U.tile = rgb("30332D")
U.line = rgb("4A4C41")
U.bold = Enum.Font.BuilderSansBold
U.mono = Enum.Font.Code
U.title = Enum.Font.BuilderSansExtraBold
U.body = Enum.Font.BuilderSans
local px = UDim2.fromOffset
function U.tween(obj, props, duration)
	if U.reduced then
		for k, v in props do
			obj[k] = v
		end
		return
	end
	TS:Create(obj, TweenInfo.new(duration or U.beat, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end
function U.box(p, x, y, w, h, color, class, name)
	local f = Instance.new(class or "Frame")
	f.Name = name or class or "Paper"
	f.BorderSizePixel = 0
	f.Size = px(w, h)
	f.Position = px(x, y)
	f.BackgroundTransparency = color and 0 or 1
	f.BackgroundColor3 = color or U.ink
	f.Parent = p
	return f
end
function U.label(p, s, x, y, w, h, size, color, font, align)
	local t = U.box(p, x, y, w, h, nil, "TextLabel")
	t.Text = tostring(s)
	t.TextColor3 = color or U.paper
	t.TextSize = size or 16
	t.Font = font or U.body
	t.TextXAlignment = align or Enum.TextXAlignment.Left
	t.TextTruncate = Enum.TextTruncate.AtEnd
	return t
end
local center = Enum.TextXAlignment.Center
function U.badge(p, s, x, y, w, color)
	local b = U.label(p, s, x, y, w, 22, 14, color, U.mono, center)
	b.BackgroundColor3 = color
	b.BackgroundTransparency = 0.87
	return b
end
function U.bar(p, x, y, w, h, fraction, color)
	local track = U.box(p, x, y, w, h, U.line)
	local fill = U.box(track, 0, 0, 0, h, color)
	U.tween(fill, { Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1) }, 0.26)
	return fill
end
function U.tooltip(b, s)
	local t = U.label(b, s, 0, 0, math.max(b.Size.X.Offset, 112), 26, 14, U.paper, U.bold, center)
	t.AnchorPoint = Vector2.new(0.5, 1)
	t.Position = UDim2.new(0.5, b.Text == "×" and -30 or 0, 1, 27)
	t.BackgroundTransparency = 0
	t.ZIndex = 12
	t.Visible = false
	local function show()
		t.Visible = true
	end
	local function hide()
		t.Visible = false
	end
	b.MouseEnter:Connect(show)
	b.MouseLeave:Connect(hide)
	b.SelectionGained:Connect(show)
	b.SelectionLost:Connect(hide)
end
function U.button(p, s, x, y, w, h, fn, active, reason, tint)
	local bg = tint or reason and U.panel or active and U.amber or U.tile
	local b = U.box(p, x + w / 2, y + h / 2, w, h, bg, "TextButton", s ~= "" and s or "Select")
	b.AnchorPoint = Vector2.new(0.5, 0.5)
	b.Text = s
	b.Font = U.bold
	b.TextSize = 16
	b.TextWrapped = true
	b.TextColor3 = tint and active and U.ink or reason and U.muted or active and U.ink or U.paper
	b.AutoButtonColor = false
	local scale = Instance.new("UIScale", b)
	local function hover()
		U.tween(b, { BackgroundColor3 = bg:Lerp(U.paper, 0.12) })
		U.tween(scale, { Scale = 1.025 })
	end
	local function leave()
		U.tween(b, { BackgroundColor3 = bg })
		U.tween(scale, { Scale = 1 })
	end
	b.MouseEnter:Connect(hover)
	b.SelectionGained:Connect(hover)
	b.MouseLeave:Connect(leave)
	b.SelectionLost:Connect(leave)
	b.MouseButton1Down:Connect(function()
		U.tween(scale, { Scale = 0.955 }, 0.055)
	end)
	b.MouseButton1Up:Connect(leave)
	b.Activated:Connect(function()
		leave()
		if reason then
			U.notify(reason, U.rust)
		else
			fn()
		end
	end)
	return b
end
function U.iconButton(p, s, hint, x, y, fn)
	local b = U.button(p, s, x, y, 44, 44, fn)
	b.TextSize = 24
	U.tooltip(b, hint)
	return b
end
function U.tab(p, s, x, y, w, fn, active)
	local t = U.button(p, s, x, y, w, 42, fn)
	t.TextColor3 = active and U.amber or U.muted
	t.BackgroundTransparency = active and 0 or 0.65
	if active then
		U.bar(t, 0, 39, w, 3, 1, U.amber)
	end
	return t
end
function U.counter(p, name, value, x, y, w, color, changed)
	local f = U.box(p, x, y, w, 64, U.tile)
	U.box(f, 0, 0, 3, 64, color)
	U.label(f, name, 12, 5, w - 18, 19, 14, color, U.mono)
	local t = U.label(f, value, 12, 23, w - 16, 36, 24, changed and color or U.paper, U.title)
	if changed then
		U.tween(t, { TextColor3 = U.paper, Position = px(12, 26) }, 0.35)
	end
end
-- Vector stamps use a 32px grid. Rectangles are x,y,width,height,rotation,cutout.
local can = { { 6, 4, 20, 24 }, { 5, 6, 22, 2, 0, 1 }, { 5, 24, 22, 2, 0, 1 }, { 11, 12, 10, 8, 0, 1 } }
local bottle = { { 12, 1, 8, 4 }, { 13, 6, 6, 4 }, { 8, 10, 16, 20 }, { 9, 15, 14, 8, 0, 1 }, { 12, 18, 8, 2 } }
local stamps = {
	canned_beans = can,
	canned_soup = can,
	coffee_tin = can,
	water_bottle = bottle,
	collected_water = bottle,
	water_gallon = { { 6, 8, 21, 22 }, { 7, 3, 9, 4 }, { 18, 3, 8, 2 }, { 24, 5, 2, 4 }, { 11, 13, 12, 11, 0, 1 } },
	toolbox = { { 2, 10, 28, 17 }, { 10, 5, 12, 6 }, { 12, 7, 8, 3, 0, 1 }, { 2, 16, 28, 2, 0, 1 }, { 14, 15, 4, 5 } },
	hammer = { { 14, 7, 5, 24, 30 }, { 13, 5, 17, 7, 30 } },
	chocolate_bar = { { 7, 2, 18, 28 }, { 15, 2, 2, 28, 0, 1 }, { 7, 10, 18, 2, 0, 1 }, { 7, 20, 18, 2, 0, 1 } },
	wood_planks = { { 3, 8, 25, 6, -25 }, { 6, 17, 25, 6, -25 }, { 13, 24, 17, 4, -25 } },
	nails_box = { { 8, 6, 3, 22 }, { 4, 5, 11, 3 }, { 20, 6, 3, 22, 20 }, { 19, 5, 11, 3, 20 } },
	seed_packet = { { 6, 3, 20, 26 }, { 6, 8, 20, 2, 0, 1 }, { 13, 14, 6, 10, 34, 1 } },
	fresh_vegetables = { { 8, 7, 8, 17, -33 }, { 18, 7, 8, 17, 33 }, { 15, 13, 3, 17 } },
	candy_pack = { { 10, 10, 12, 12, 45 }, { 2, 11, 5, 10 }, { 25, 11, 5, 10 } },
	emergency_ration = { { 3, 6, 26, 20 }, { 13, 9, 6, 14, 0, 1 }, { 9, 13, 14, 6, 0, 1 } },
	metal_scrap = { { 3, 5, 20, 20, 12 }, { 11, 11, 18, 18, -12, 1 }, { 13, 13, 14, 14, -12 } },
	baseball_bat = { { 12, 1, 8, 20, 30 }, { 7, 18, 4, 13, 30 } },
	kitchen_knife = { { 15, 2, 7, 18, 36 }, { 7, 18, 4, 12, 36 } },
	pack = { { 6, 6, 20, 24 }, { 10, 2, 12, 4 }, { 9, 17, 14, 9, 0, 1 }, { 10, 19, 12, 6 } },
	person = { { 11, 3, 10, 12 }, { 6, 18, 20, 10 }, { 10, 16, 12, 4 } },
}
function U.stamp(p, id, x, y, color, scale)
	local f = U.box(p, x, y, 32, 32)
	Instance.new("UIScale", f).Scale = scale or 1
	for _, r in stamps[id] or stamps.pack do
		U.box(f, r[1], r[2], r[3], r[4], r[6] and U.tile or color).Rotation = r[5] or 0
	end
	return f
end
-- 0.7.4a: the owner's 3D model in a ViewportFrame; nil (keep the stamp) until the model is imported
local ownerModels = nil
function U.ownerPreview(itemId, size)
	if ownerModels == nil then
		local ok, mod = pcall(function()
			local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
			local config = require(shared:WaitForChild("Config"))
			if not (config.Assets and config.Assets.InventoryPreviews) then
				return false
			end
			return require(shared:WaitForChild("Assets"):WaitForChild("OwnerModels"))
		end)
		ownerModels = ok and mod or false
	end
	if not ownerModels then
		return nil
	end
	return ownerModels.CreateViewport(itemId, size)
end
function U.slot(p, e, x, y, w, selected, fn, arrived)
	local b = U.button(p, "", x, y, w, 96, fn)
	b.Name = e.ItemId
	local tint = e.Category == "Water" and U.water or e.Category == "Food" and U.olive or U.amber
	local preview = U.ownerPreview(e.ItemId, 44)
	if preview then
		preview.Position = px(w / 2 - 22, 4)
		preview.Parent = b
	else
		U.stamp(b, e.ItemId, w / 2 - 19, 8, tint, 1.2)
	end
	U.label(b, "×" .. e.Quantity, w - 32, 2, 30, 20, 15, U.paper, U.bold, center)
	local t = U.label(b, e.DisplayName, 3, 49, w - 6, 40, 14, U.paper, U.bold, center)
	t.TextWrapped = true
	if e.ReservedQty > 0 then
		U.badge(b, "R" .. e.ReservedQty, 2, 2, 26, U.rust)
	end
	if selected then
		U.bar(b, 0, 93, w, 3, 1, U.amber)
	end
	if arrived then
		b.BackgroundColor3 = tint
		U.tween(b, { BackgroundColor3 = U.tile }, 0.42)
	end
end
function U.card(p, s, x, y, w, extra)
	local f = U.box(p, x, y, w, 78 + extra, U.tile)
	local v = s.Survival or s
	local col = not v.IsAlive and U.rust or v.Health < 100 and U.amber or U.olive
	local portrait = U.box(f, 10, 10, 48, 56, U.panel)
	local fallback = U.stamp(portrait, "person", 3, 7, col, 1.3)
	if s.UserId and s.UserId > 0 and s.SurvivorType == "Human" then
		local face = U.box(portrait, 0, 4, 48, 48, nil, "ImageLabel")
		face.BackgroundColor3 = U.panel
		face.BackgroundTransparency = 0
		local function loaded()
			if face.IsLoaded then
				fallback.Visible = false
			end
		end
		face:GetPropertyChangedSignal("IsLoaded"):Connect(loaded)
		face.Image = "rbxthumb://type=AvatarHeadShot&id=" .. s.UserId .. "&w=150&h=150"
		loaded()
	end
	U.box(f, 0, 0, 3, 78 + extra, col)
	U.label(f, s.DisplayName, 70, 5, w - 146, 24, 18, U.paper, U.bold)
	U.badge(f, s.SurvivorType:upper(), w - 74, 7, 66, col)
	U.label(
		f,
		s.Profession .. "   /   " .. (v.IsAlive and ("%d/%d HP"):format(v.Health, v.MaxHealth) or "DEAD"),
		70,
		30,
		w - 77,
		22,
		15,
		U.muted
	)
	U.bar(f, 70, 58, w - 84, 4, v.Health / math.max(1, v.MaxHealth), col)
	return f
end
function U.dialog(p)
	local shade = U.box(p, 0, 0, 0, 0, Color3.new(), "TextButton", "Modal")
	shade.Size = UDim2.fromScale(1, 1)
	shade.BackgroundTransparency = 0.38
	shade.Text = ""
	shade.AutoButtonColor = false
	shade.Modal = true
	shade.Selectable = false
	shade.Visible = false
	shade.ZIndex = 5
	local page = U.box(shade, 0, 0, 0, 0, U.panel, "Frame", "Dossier")
	page.Active = true
	page.AnchorPoint = Vector2.new(0.5, 0.5)
	page.Position = UDim2.fromScale(0.5, 0.5)
	local shadow = U.box(page, 6, 7, 0, 0, Color3.new())
	shadow.Size = UDim2.fromScale(1, 1)
	shadow.ZIndex = 0
	shadow.BackgroundTransparency = 0.86
	return shade, page
end
function U.notification(p)
	local n = U.box(p, 0, 0, 320, 60, U.ink, "Frame", "Dispatch")
	n.AnchorPoint = Vector2.new(0.5, 0)
	n.ZIndex = 9
	n.Visible = false
	local msg = U.label(n, "", 50, 3, 262, 54, 16, U.paper, U.bold)
	msg.TextWrapped = true
	local token = 0
	U.notify = function(s, color, id)
		token += 1
		local seq = token
		if n:FindFirstChild("Icon") then
			n.Icon:Destroy()
		end
		U.stamp(n, id or "pack", 10, 14, color or U.amber).Name = "Icon"
		msg.Text = s
		n.Visible = true
		n.Position = UDim2.new(0.5, 0, 0, 0)
		U.tween(n, { Position = UDim2.new(0.5, 0, 0, 10) })
		task.delay(2.65, function()
			if seq == token then
				n.Visible = false
			end
		end)
	end
	return n
end
return U
