local U = require(script.Parent.DossierUI)
local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(shared.Config)
local Catalog = require(shared.ItemCatalog)
local function item(id)
	return Catalog.Get(id).DisplayName
end
local function available(s, req)
	local count = 0
	for _, c in s.Containers do
		if c.IsAccessible then
			for _, e in c.Entries do
				if
					e.ItemId == req.ItemId
					or e.Category == req.Category
					or (req.Tag and table.find(e.Tags, req.Tag))
				then
					count += e.AvailableQty
				end
			end
		end
	end
	return count
end
local function column(root, x, w, y)
	local c = { x = x, w = w, y = y }
	function c:take(h)
		local top = self.y
		self.y += h + U.gap
		return top
	end
	function c:text(s, color, h, font, size)
		local t = U.label(root, s, x, self:take(h or 24), w, h or 24, size or 16, color, font)
		t.TextWrapped = true
		return t
	end
	function c:section(s)
		self:text(s:upper(), U.amber, 22, U.mono, 15)
	end
	function c:button(s, fn, active, reason)
		return U.button(root, s, x, self:take(44), w, 44, fn, active, reason)
	end
	function c:tabs(options, selected, selectOne)
		local n = math.min(#options, math.max(2, math.floor(w / (#options == 6 and 116 or 94))))
		local bw = math.floor((w + 4) / n) - 4
		local top = self:take(math.ceil(#options / n) * 46 - 4)
		for i, opt in options do
			U.tab(root, opt, x + (i - 1) % n * (bw + 4), top + math.floor((i - 1) / n) * 46, bw, function()
				selectOne(opt)
			end, selected == opt)
		end
	end
	return c
end
return function(root, width, s, v, draw, open, send, arrivals)
	local sh = s.Shelter
	local host = sh.IsHost
	local hostOnly = not host and "Only " .. sh.HostName .. " can do this." or nil
	local base
	for _, c in s.Containers do
		if c.Id == s.PrimaryStorageContainerId then
			base = c
		end
	end
	local wide = width >= 680
	local left = wide and math.floor(width * 0.54) or width
	local a = column(root, 0, left, 0)
	local b
	local function detail()
		b = wide and column(root, left + 24, width - left - 24, 0) or column(root, 0, width, a.y + 8)
		return b
	end
	local function change(k, value)
		v[k] = value
		draw()
	end
	local function request(channel, action, data)
		return function()
			send(channel, action, data)
		end
	end
	local function requirements(c, reqs)
		local short = false
		for _, r in reqs or {} do
			local amount = available(s, r)
			local need = r.Quantity or 1
			local name = r.ItemId and item(r.ItemId) or r.Tag or r.Category
			local y = c:take(26)
			U.label(root, name .. (r.Reusable and "  /  reusable" or ""), c.x, y, c.w - 70, 26, 16)
			U.label(
				root,
				amount .. " / " .. need,
				c.x + c.w - 70,
				y,
				70,
				26,
				16,
				amount < need and U.rust or U.olive,
				U.mono,
				Enum.TextXAlignment.Right
			)
			short = short or amount < need
		end
		return short and "Missing supplies. Check the red quantities." or nil
	end
	local crew = {}
	local energy = 0
	for _, r in s.Survivors do
		if v.crew[r.SurvivorId] and r.IsPresent ~= false and r.Team == "Home" and r.Survival.IsAlive and r.RemainingEnergy > 0 then
			table.insert(crew, r.SurvivorId)
			energy += r.RemainingEnergy
		end
	end
	local function crewLink(c)
		c:button(("Crew  /  %d selected     •     %d Energy   ›"):format(#crew, energy), function()
			open("People")
		end)
	end
	local noCrew = #crew == 0 and "Select available workers in People." or nil
	if v.page == "Dawn" then
		local d = s.DawnRation
		a:section("01    /    Morning roll call")
		local eligible = 0
		for _, r in d.Survivors do
			local y = a:take(148)
			local f = U.card(root, r, 0, y, left, 70)
			if r.Eligible then
				eligible += 1
				local bw = (left - 28) / 2
				for i, kind in { "Food", "Water" } do
					local on = r["Assigned" .. kind]
					local x = 10 + (i - 1) * (bw + 8)
					local missed = r["ConsecutiveMissed" .. kind .. "Days"] or 0
					local color = kind == "Food" and U.olive or U.water
					U.label(
						f,
						missed > 0 and ("Missed " .. missed .. (missed == 1 and " day" or " days")) or "No missed days",
						x,
						71,
						bw,
						20,
						14,
						missed > 0 and U.rust or U.muted
					)
					local btn = U.button(
						f,
						(on and "1   " or "–   ") .. kind,
						x,
						94,
						bw,
						44,
						request(
							"Ration",
							"UpdateDraft",
							{ Category = kind, Assigned = not on, TargetSurvivorId = r.SurvivorId }
						),
						on,
						hostOnly,
						on and color or U.ink
					)
					if on then
						btn.BackgroundColor3 = color
						btn.TextColor3 = U.ink
					end
					if v.changed == r.SurvivorId .. kind then
						U.tween(btn.UIScale, { Scale = 1.04 }, 0.1)
						task.delay(0.12, function()
							if btn.Parent then
								U.tween(btn.UIScale, { Scale = 1 })
							end
						end)
					end
				end
			else
				U.label(f, r.EligibilityReason or "Unavailable", 12, 81, left - 24, 42, 16, U.rust)
			end
		end
		detail()
		b:section("02    /    Portions in reserve")
		local over = d.RemainingFood < 0 or d.RemainingWater < 0
		for _, kind in { "Food", "Water" } do
			local leftOver = d["Remaining" .. kind]
			U.counter(
				root,
				kind:upper() .. "    /    " .. d["Available" .. kind] .. " AVAILABLE",
				d["Projected" .. kind] .. " served    ·    " .. leftOver .. " left",
				b.x,
				b:take(64),
				b.w,
				leftOver < 0 and U.rust or kind == "Food" and U.olive or U.water,
				v.changed
			)
		end
		local missing = eligible * 2 - d.ProjectedFood - d.ProjectedWater
		b:text(
			over and "Over budget. Reduce allocations with a negative balance."
				or missing > 0 and (missing .. (missing == 1 and " portion" or " portions") .. " missing. Two consecutive days without food or water are fatal.")
				or "Everyone has food and water.",
			(over or missing > 0) and U.rust or U.olive,
			52,
			U.bold
		)
		if host then
			b:button("Suggest for everyone", request("Ration", "SuggestAll"))
			b:button("Confirm rations", request("Ration", "Confirm"), true, over and "Reduce the allocation first.")
		else
			b:text("Watching " .. sh.HostName .. " distribute rations.", U.amber, 44)
		end
		b:text("The shelter resolves rations automatically when time runs out.", U.muted, 48)
		v.changed = nil
	elseif v.page == "Inventory" then
		local home = s.InventoryContext == "ShelterBase"
		local pack = not home or v.pack
		local storage = pack and s.Backpack or base
		if home then
			a:tabs({ "Base storage", "Backpack" }, pack and "Backpack" or "Base storage", function(k)
				v.category = "All"
				v.entry = nil
				change("pack", k == "Backpack")
			end)
		end
		a:section(
			("%s    /    %d of %d slots"):format(
				pack and "Backpack" or "Shared stock",
				storage.UsedSlots,
				storage.Capacity
			)
		)
		U.bar(root, 0, a:take(5), left, 5, storage.UsedSlots / math.max(1, storage.Capacity), U.amber)
		local opts = { "All" }
		for _, e in storage.Entries do
			if not table.find(opts, e.Category) then
				table.insert(opts, e.Category)
			end
		end
		if not table.find(opts, v.category) then
			v.category = "All"
		end
		a:tabs(opts, v.category, function(k)
			v.entry = nil
			change("category", k)
		end)
		local list = {}
		local chosen
		for _, e in storage.Entries do
			if v.category == "All" or e.Category == v.category then
				table.insert(list, e)
				if e.EntryId == v.entry then
					chosen = e
				end
			end
		end
		chosen = chosen or list[1]
		local cols = math.max(2, math.floor(left / 100))
		local w = math.floor((left + 6) / cols) - 6
		local top = a:take(math.ceil(#list / cols) * 102)
		for i, e in list do
			U.slot(root, e, (i - 1) % cols * (w + 6), top + math.floor((i - 1) / cols) * 102, w, chosen == e, function()
				change("entry", e.EntryId)
			end, arrivals[e.EntryId])
		end
		if not chosen then
			a:text("No items here yet.", U.muted)
		end
		if home then
			local ov = s.ShelterOverview
			a:section("Base   /   available + reserved")
			for _, cat in { "Food", "Water", "Materials", "Tools", "Luxury" } do
				local free, held = ov.AvailableByCategory[cat] or 0, ov.ReservedByCategory[cat] or 0
				if free + held > 0 then
					a:text(cat .. "     " .. free .. " free    /    " .. held .. " reserved", U.muted)
				end
			end
			for _, res in s.Reservations do
				a:text(res.Label, U.amber, 36)
			end
		end
		detail()
		local locked = home and not base.IsAccessible and base.InaccessibleReason or nil
		if locked then
			b:text(locked, U.rust, 44)
		end
		if chosen then
			local e = chosen
			b:section(e.Category .. "    /    Item record")
			b:text(e.DisplayName, U.paper, 38, U.title, 25)
			b:text(Catalog.Get(e.ItemId).Description, U.muted, 54)
			b:text(
				("Stack %d/%d    •    %d reserved"):format(e.Quantity, e.StackLimit, e.ReservedQty),
				U.paper,
				26,
				U.bold
			)
			if e.ConsumableKind then
				b:text(
					("Portions left  %d    /    %d in first unit"):format(e.TotalUnits, e.TopPortions or e.UnitsPerItem),
					U.olive,
					40
				)
			end
			local function move(kind, qty, target)
				return request("Inventory", kind, {
					EntryId = e.EntryId,
					Quantity = qty,
					ContainerId = s.PrimaryStorageContainerId,
					TargetUserId = target,
				})
			end
			if home then
				local reason = locked or (e.AvailableQty == 0 and "Reserved for a project.")
				b:button(
					pack and "Store one" or "Pack one for expedition",
					move(pack and "Deposit" or "Withdraw", 1),
					true,
					reason
				)
				if e.AvailableQty > 1 then
					b:button(
						pack and "Store stack" or "Pack available stack",
						move(pack and "Deposit" or "Withdraw", e.AvailableQty),
						false,
						reason
					)
				end
			end
			if pack then
				for _, other in s.NearbyPlayers do
					b:button("Give one to " .. other.Name, move("TransferPlayer", 1, other.UserId))
				end
				b:button("Drop one", move("Drop", 1)).TextColor3 = U.rust
			end
		end
		if home then
			b:section(("Loadout   /   %d of %d"):format(s.Backpack.UsedSlots, s.Backpack.Capacity))
			if #s.Backpack.Entries > 0 then
				b:button(
					"Store entire backpack",
					request("Inventory", "DepositAll", { ContainerId = base.Id }),
					false,
					locked
				)
			end
			b:button("Expeditions   ›", function()
				open("Travel")
			end)
		end
	elseif v.page == "People" then
		local rec = sh.Recruitment
		a:section(("Home   /   %d of %d NPC places"):format(rec.LivingNpcs, sh.Occupancy.TotalNpcCapacity))
		local selected
		for _, r in s.Survivors do
			local id = r.SurvivorId
			local life = r.Survival
			local on = table.find(crew, id) ~= nil
			local y = a:take(165)
			local f = U.card(root, r, 0, y, left, 87)
			-- 0.7.3.1: disconnected participants stay listed as Offline (no labor or tasks).
			local status = not life.IsAlive and "Deceased"
				or r.IsPresent == false and "Offline"
				or r.Team ~= "Home" and "Away"
				or r.RemainingEnergy <= 0 and "Resting"
				or "Available"
			local fed = life.ConsecutiveMissedFoodDays == 0
			local drank = life.ConsecutiveMissedWaterDays == 0
			U.label(
				f,
				(fed and "Fed" or "Hungry")
					.. "   /   "
					.. (drank and "Hydrated" or "Thirsty")
					.. "   •   "
					.. r.RemainingEnergy
					.. "/"
					.. r.MaxEnergy
					.. " Energy",
				10,
				73,
				left - 20,
				20,
				16,
				fed and drank and U.olive or U.rust
			)
			U.label(
				f,
				status .. "   /   " .. r.Assignment:gsub("Work$", ""):gsub("(%l)(%u)", "%1 %2"),
				10,
				94,
				left - 20,
				20,
				15,
				U.muted
			)
			local w = (left - 28) / 2
			U.button(f, on and "On crew" or "Add to crew", 10, 117, w, 42, function()
				v.crew[id] = not on
				change("person", id)
			end, on, status ~= "Available" and status
				or r.SurvivorType == "Human" and id ~= s.LocalSurvivorId and "Only they can commit their labor."
				or r.SurvivorType == "NPC" and hostOnly)
			U.button(f, "Assignment", 18 + w, 117, w, 42, function()
				change("person", id)
			end)
			if id == v.person or not selected then
				selected = r
			end
			if id == v.person then
				U.bar(f, 0, 162, left, 3, 1, U.amber)
			end
		end
		detail()
		b:section("Labor    /    " .. energy .. " Energy selected")
		b:button("Work on shelter   ›", function()
			open("Shelter")
		end, true)
		if selected then
			b:text(selected.DisplayName, U.paper, 32, U.title, 22)
			if selected.IsPresent == false then
				b:text("Offline. Still eligible for rations; no labor or tasks until they reconnect.", U.muted, 40)
			elseif selected.Team == "Home" and selected.Survival.IsAlive then
				b:tabs(
					{ "Idle", "Maintenance", "Upgrade", "Unlock", "Construction", "Production" },
					({ ShelterMaintenance = "Maintenance", RoomUnlockWork = "Unlock" })[selected.Assignment]
						or selected.Assignment:gsub("Work$", ""),
					function(job)
						send("Survivor", "SetAssignment", {
							TargetSurvivorId = selected.SurvivorId,
							Assignment = ({
								Idle = "Idle",
								Maintenance = "ShelterMaintenance",
								Unlock = "RoomUnlockWork",
							})[job] or job .. "Work",
						})
					end
				)
			end
		end
		b:section("Recruitment")
		local cand = rec.PendingCandidate
		if cand then
			b:text(cand.DisplayName .. "   /   " .. cand.Profession)
			b:button(
				"Invite",
				request("Survivor", "AcceptCandidate"),
				true,
				hostOnly or rec.RemainingNpcCapacity <= 0 and "No vacant places."
			)
			b:button("Decline", request("Survivor", "RefuseCandidate"), false, hostOnly)
		else
			b:text("No one waiting.", U.muted)
		end
	elseif v.page == "Shelter" then
		local floors = {}
		for _, f in sh.Floors do
			table.insert(floors, (f.DisplayName:gsub(" Floor", ""):gsub(" Property", "")))
		end
		table.insert(floors, "Production")
		a:tabs(floors, v.floor, function(f)
			v.room = nil
			change("floor", f)
		end)
		local floor = sh.Floors[table.find(floors, v.floor)]
		local room
		if floor then
			for _, r in sh.Rooms do
				if r.FloorId ~= floor.Id then
					continue
				end
				if not room or r.Id == v.room then
					room = r
				end
				local selected = v.room and v.room == r.Id or not v.room and room == r
				local btn = a:button("", function()
					change("room", r.Id)
				end)
				btn.Name = r.Id
				if selected then
					U.box(btn, 0, 0, 4, 44, U.amber)
				end
				U.label(btn, r.DisplayName, 12, 0, left - 135, 44, 16, selected and U.amber or U.paper, U.bold)
				U.label(btn, "L" .. r.Level, left - 120, 0, 30, 44, 15, U.muted, U.mono)
				U.badge(
					btn,
					not r.IsUnlocked and "Locked" or r.Condition,
					left - 88,
					11,
					80,
					r.IsAvailable and U.olive or U.rust
				)
			end
		else
			local prod = s.Production
			a:section("Garden   /   Level " .. prod.GardenLevel)
			a:text(#prod.GardenPlots .. " / " .. prod.GardenMaxPlots .. " plots planted")
			a:button("Plant seeds", request("Production", "PlantGarden", { ContributorIds = crew }), true, noCrew)
			for _, plot in prod.GardenPlots do
				a:button(
					plot.Status == "Ready" and "Harvest" or plot.Status,
					request("Production", "HarvestGarden", { PlotId = plot.PlotId, TargetContainerId = base.Id }),
					false,
					plot.Status ~= "Ready" and "Still growing."
				)
			end
			a:section("Collector   /   Level " .. prod.WaterCollectorLevel)
			a:text(prod.WaterStored .. " / " .. prod.WaterCapacity .. " stored")
			a:button(
				"Collect water",
				request("Production", "CollectWater", { TargetContainerId = base.Id, Amount = prod.WaterStored }),
				true,
				prod.WaterStored < 1 and "Nothing to collect."
			)
		end
		detail()
		crewLink(b)
		for _, p in sh.Projects do
			if p.Status == "Planned" or p.Status == "InProgress" or p.Status == "Paused" then
				b:section("Works   /   " .. p.Status)
				b:text(p.DisplayName, U.paper, 42, U.bold)
				U.bar(root, b.x, b:take(6), b.w, 6, p.CompletedLabor / math.max(1, p.TotalLabor), U.olive)
				b:button(
					("Contribute   ·   %d/%d labor"):format(p.CompletedLabor, p.TotalLabor),
					request("Shelter", "ContributeProject", { ProjectId = p.ProjectId, ContributorIds = crew }),
					true,
					noCrew
				)
				b:button(
					"Cancel project",
					request("Shelter", "CancelProject", { ProjectId = p.ProjectId }),
					false,
					hostOnly
				)
			end
		end
		if room then
			b:text(room.DisplayName, U.paper, 36, U.title, 24)
			b:text(
				(room.IsExposed and "Exposed" or "Protected") .. "   /   Defense " .. room.DefenseLevel,
				room.IsExposed and U.amber or U.muted
			)
			if not room.IsAvailable then
				b:text(room.UnavailableReason, U.rust, 38)
			end
			if room.IsUnlocked and room.Condition ~= "Intact" then
				b:section("Repair   /   " .. (Config.Shelter.MaintenanceLaborCost or 1) .. " Energy")
				requirements(b, room.RepairRequirements)
				b:button(
					"Repair now",
					request("Shelter", "ApplyMaintenance", { RoomId = room.Id, ContributorIds = crew }),
					true,
					noCrew
				)
			end
			local spec = room.NextLevelSpec
			if spec and not room.ActiveProject then
				b:section("Level " .. spec.TargetLevel .. "   /   " .. spec.LaborCost .. " base labor")
				b:text(spec.Benefit, U.paper, 50)
				local short = requirements(b, spec.Requirements)
				b:button(
					room.IsUnlocked and "Start upgrade" or "Start unlock",
					request("Shelter", "StartProject", { ProjectKind = "RoomUpgrade", TargetId = room.Id }),
					true,
					hostOnly or spec.FutureOnly and "Planned for a later episode." or short
				)
			end
			-- 0.7.3.1: window barricades are construction (materials, tools, labor) through the
			-- window_barricade project; there is no free Cover/Uncover any more.
			local barricade = Config.Shelter.Defenses.window_barricade
			for _, w in room.Windows or {} do
				b:section(
					("Barricade   /   %s   /   Lv %d of %d"):format(w.DisplayName, w.BarricadeLevel, barricade.MaxLevel)
				)
				b:text(w.Protection .. "   /   " .. w.OpenState .. "   /   " .. w.LockState, w.BarricadeLevel > 0 and U.olive or U.amber)
				if w.BarricadeLevel < barricade.MaxLevel and not w.HasActiveProject then
					b:text(barricade.LaborCost .. " base labor", U.muted)
					local short = requirements(b, barricade.Requirements)
					b:button(
						w.BarricadeLevel > 0 and "Strengthen barricade" or "Build barricade",
						request(
							"Shelter",
							"StartProject",
							{ ProjectKind = "Defense", TargetId = w.Id, DefenseKind = barricade.Id }
						),
						false,
						hostOnly or short
					)
				elseif w.HasActiveProject then
					b:text("Barricade work in progress (see Works).", U.muted)
				end
				if w.BarricadeLevel > 0 then
					b:button(
						"Remove barricade   ·   materials are not recovered",
						request("Shelter", "RemoveDefense", { DefenseKind = barricade.Id, TargetId = w.Id }),
						false,
						hostOnly or w.HasActiveProject and "Finish or cancel the barricade work first."
					)
				end
			end
			if room.IsUnlocked then
				local def = Config.Shelter.Defenses.room_reinforcement
				b:section("Reinforce   /   " .. def.LaborCost .. " base labor")
				local short = requirements(b, def.Requirements)
				b:button(
					"Reinforce room",
					request(
						"Shelter",
						"StartProject",
						{ ProjectKind = "Defense", TargetId = room.Id, DefenseKind = def.Id }
					),
					false,
					hostOnly or short
				)
			end
			for _, u in sh.Upgrades do
				if u.TargetRoomId ~= room.Id or u.CurrentLevel >= u.MaxLevel then
					continue
				end
				b:section(u.DisplayName .. "   /   " .. u.LaborCost .. " Energy")
				b:text(u.Description, U.muted, 64)
				requirements(b, u.NextRequirements)
				b:button(
					"Apply upgrade",
					request("Shelter", "ApplyUpgrade", { UpgradeId = u.Id, ContributorIds = crew }),
					false,
					hostOnly or noCrew or not u.CanApply and u.StatusReason
				)
			end
		end
	elseif v.page == "Travel" then
		local exp = s.Expedition
		a:section("01   /   Expedition")
		a:text(exp.SiteName, U.paper, 54, U.title, 23)
		a:text(exp.HomeAttendantCount .. " at home   /   " .. exp.RemainingNpcLoot .. " NPC finds left", U.muted)
		local away = exp.IsLocalOnExpedition
		local guard = exp.HomeAttendantCount < 2 and "One survivor must stay home."
		-- 0.7.3.1: departing and returning happen only at the physical gate / return point;
		-- this button just asks the server for directions.
		a:text(
			away and "Return at the site's return point (press E there)."
				or "Depart at the gate on the front edge of the property (press E there).",
			U.paper,
			40
		)
		a:button(
			away and "Directions to the return point" or "Directions to the gate",
			request("Expedition", away and "ReturnHuman" or "DepartHuman"),
			false,
			not away and (guard or s.Phase == "Night" and "Wait for dawn.")
		)
		a:button("Check backpack   ›", function()
			v.pack = true
			v.loadout = true
			open("Inventory")
		end)
		a:text("Return before night ends. Supplies go to base storage on arrival.", U.amber, 50)
		for _, r in s.Survivors do
			a:text(
				r.DisplayName .. "   /   " .. r.Team .. "   /   " .. r.RemainingEnergy .. " Energy",
				r.Survival.IsAlive and U.paper or U.rust,
				32,
				U.bold
			)
			if r.SurvivorType == "NPC" and r.Team == "Home" and r.Survival.IsAlive then
				local cost = Config.Expedition.NpcEnergyCost
				a:button(
					"Send " .. r.DisplayName .. "   ·   " .. cost .. " Energy",
					request("Expedition", "StartNpcExpedition", { SurvivorId = r.SurvivorId }),
					false,
					hostOnly
						or guard
						or r.RemainingEnergy < cost and "Too little Energy."
						or exp.RemainingNpcLoot == 0 and "Site depleted."
				)
			end
		end
		for _, run in exp.ActiveNpcRuns do
			local t = a:text(run.DisplayName .. " returns in " .. run.TimeRemaining .. "s", U.olive)
			t.Name = "Run_" .. run.SurvivorId
		end
		detail()
		b:section("02   /   Barter")
		for _, o in s.Trading.Offers do
			local n = available(s, { ItemId = o.GiveItemId })
			local y = b:take(54)
			U.stamp(root, o.ReceiveItemId, b.x, y + 10, U.amber)
			U.label(
				root,
				o.ReceiveQuantity .. " × " .. item(o.ReceiveItemId) .. "   ·   " .. o.RemainingStock .. " left",
				b.x + 44,
				y,
				b.w - 44,
				26,
				18,
				U.paper,
				U.bold
			)
			U.label(
				root,
				"Give " .. o.GiveQuantity .. " " .. item(o.GiveItemId) .. "   /   Own " .. n,
				b.x + 44,
				y + 27,
				b.w - 44,
				24,
				15,
				U.muted
			)
			local reason = o.RemainingStock == 0 and "Sold out"
				or n < o.GiveQuantity and "Missing " .. item(o.GiveItemId)
			b:button(
				reason or "Trade   /   " .. o.RemainingStock .. " left",
				request("Trade", "ExecuteTrade", { OfferId = o.OfferId }),
				false,
				reason
			)
		end
	elseif v.page == "End" then
		a:text(s.OutcomeReason, U.paper, 80, U.bold, 20)
		a:button("Start again", function()
			send("Restart")
		end, true)
	elseif v.page == "Dev" and s.IsDevAuthorized then
		for _, name in { "ToggleFastMode", "SkipPhase", "SimulateDayBoundary", "AdvanceDevDay" } do
			a:button(name, request("Dev", name))
		end
		a:button("Restart match", request("Restart"))
		a:button("Candidate", request("Survivor", "DevSpawnCandidate"))
		-- 0.7.5 dev mode (docs/DEV_MODE.md): the same DevCommands the MCP API calls
		local scale = s.DevTimeScale or 1
		detail()
		b:section("Clock   /   " .. (scale == 0 and "paused" or scale .. "x"))
		b:button(scale == 0 and "Resume" or "Pause", request("DevCommand", scale == 0 and "Resume" or "Pause"))
		local speeds = {}
		for _, x in Config.DevMode.TimeScaleOptions do
			table.insert(speeds, x .. "x")
		end
		b:tabs(speeds, scale .. "x", function(opt)
			send("DevCommand", "SetTimeScale", { Scale = tonumber(string.sub(opt, 1, -2)) })
		end)
		b:section("Jump to   /   Day " .. s.DayNumber .. " " .. s.Phase)
		for _, target in { { 1, "Day" }, { 2, "Night" }, { 3, "Day" }, { 3, "Night" } } do
			b:button(
				"Day " .. target[1] .. " " .. target[2],
				request("DevCommand", "GoTo", { Day = target[1], Phase = target[2] })
			)
		end
		b:section("Saved states (this server, until it stops)")
		for _, slot in { "A", "B" } do
			b:button("Save " .. slot, request("DevCommand", "SaveState", { Slot = slot }))
			b:button("Load " .. slot, request("DevCommand", "LoadState", { Slot = slot }))
		end
		b:button("+1 Energy (me)", request("DevCommand", "GiveEnergy", { Amount = 1 }))
	end
	return math.max(a.y, b and b.y or 0)
end
