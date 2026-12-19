--!strict
--[[
	tests/run_tests.luau
	Automated Luau logic test suite executed with Lune for Version 0.2.0.
	Covers item registry, backpack stacking/capacity/dropping, shelter containers,
	partial & inter-container & player-to-player transfers, portion-preserving
	consumption, resource reservations (reusable vs consumable), 2-player concurrent
	consistency, plus regression checks for survival and match state logic.
]]

local process = require("@lune/process")

local Config = require("../src/shared/Config")
local ItemCatalog = require("../src/shared/ItemCatalog")
local InventoryLogic = require("../src/shared/InventoryLogic")
local ShelterLogic = require("../src/shared/ShelterLogic")
local SurvivalLogic = require("../src/shared/SurvivalLogic")
local SurvivorRegistry = require("../src/shared/SurvivorRegistry")
local MatchStateLogic = require("../src/shared/MatchStateLogic")
local ProductionLogic = require("../src/shared/ProductionLogic")
local ExpeditionLogic = require("../src/shared/ExpeditionLogic")
local TradeLogic = require("../src/shared/TradeLogic")
local RationLogic = require("../src/shared/RationLogic")
local DoorWindowLogic = require("../src/shared/DoorWindowLogic")

local passed = 0
local failed = 0

local function assertEq(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)), 2)
	end
end

local function assertTrue(cond: boolean, label: string)
	if not cond then
		error("Expected true: " .. label, 2)
	end
end

local function runTest(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		passed += 1
		print("[PASS] " .. name)
	else
		failed += 1
		print("[FAIL] " .. name .. " -> " .. tostring(err))
	end
end

-- 1. Item Registry & Categories
runTest("ItemCatalog covers all 6 categories with valid metadata and Luxury != Food", function()
	assertEq(#ItemCatalog.Categories, 6, "6 resource categories")
	for _, cat in ipairs(ItemCatalog.Categories) do
		local items = ItemCatalog.GetByCategory(cat)
		assertTrue(#items >= 2, "at least 2 items in category " .. cat)
	end

	local choc = ItemCatalog.Get("chocolate_bar")
	assertTrue(choc ~= nil, "chocolate_bar exists")
	assertEq(choc.Category, "Luxury", "chocolate_bar is Luxury")
	assertEq(choc.Consumption, nil, "Luxury is not ordinary Food consumable")
	assertTrue(choc.TradeValue >= 10, "Luxury has high trade value")

	assertTrue(ItemCatalog.HasTag("toolbox", "reusable"), "toolbox tagged reusable")
	assertTrue(ItemCatalog.HasTag("wood_planks", "construction"), "wood_planks tagged construction")
	assertEq(ItemCatalog.IsStackable("toolbox"), false, "toolbox is non-stackable")
	assertEq(ItemCatalog.IsStackable("canned_beans"), true, "canned_beans is stackable")
end)

-- 2. Backpack Stacking, Capacity, Dropping, Re-pickup & Upgradeability
runTest("Backpack enforces capacity, stacks items, supports drop/re-pickup and upgradeable capacity", function()
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)

	-- Invalid item & quantity rejected
	local okBad = InventoryLogic.TryPickupWorldItem(inv, "p1", "pk_bad", "fake_item", 1, ItemCatalog)
	assertEq(okBad, false, "invalid item rejected")
	local okNeg = InventoryLogic.TryPickupWorldItem(inv, "p1", "pk_neg", "canned_beans", -2, ItemCatalog)
	assertEq(okNeg, false, "negative quantity rejected")

	-- Stacking: 2 canned_beans share 1 slot (stack limit 4)
	assertEq(InventoryLogic.TryPickupWorldItem(inv, "p1", "pk_b1", "canned_beans", 1, ItemCatalog), true, "beans 1")
	assertEq(InventoryLogic.TryPickupWorldItem(inv, "p1", "pk_b2", "canned_beans", 1, ItemCatalog), true, "beans 2")
	assertEq(InventoryLogic.GetBackpackUsedSlots(inv, "p1", ItemCatalog), 1, "2 canned_beans share 1 slot")

	-- Fill remaining 7 slots with non-stackable tools/weapons to reach 8/8 capacity
	for i = 1, 7 do
		local ok = InventoryLogic.TryPickupWorldItem(inv, "p1", "pk_t" .. tostring(i), "hammer", 1, ItemCatalog)
		assertEq(ok, true, "fill slot " .. tostring(i + 1))
	end
	assertEq(InventoryLogic.GetBackpackUsedSlots(inv, "p1", ItemCatalog), 8, "backpack at 8/8 slots")

	-- 9th slot item must be rejected
	local okFull = InventoryLogic.TryPickupWorldItem(inv, "p1", "pk_overflow", "toolbox", 1, ItemCatalog)
	assertEq(okFull, false, "overflow rejected at 8/8")

	-- Drop 1 hammer to free a slot, then collect the toolbox
	local bp = InventoryLogic.EnsurePlayer(inv, "p1")
	local hammerEntry = bp.Entries[2]
	local originalHammerId = hammerEntry.EntryId
	local dropOk, _, dropped = InventoryLogic.DropFromBackpack(inv, "p1", originalHammerId, 1, ItemCatalog)
	assertEq(dropOk, true, "drop hammer succeeds")
	assertTrue(dropped ~= nil, "dropped record returned")
	assertEq(InventoryLogic.GetBackpackUsedSlots(inv, "p1", ItemCatalog), 7, "backpack now 7/8")

	assertEq(InventoryLogic.TryPickupWorldItem(inv, "p1", "pk_overflow", "toolbox", 1, ItemCatalog), true, "toolbox now fits")
	assertEq(InventoryLogic.GetBackpackUsedSlots(inv, "p1", ItemCatalog), 8, "backpack back to 8/8")

	-- Upgrade capacity to 10 and pick up the dropped hammer; verify unique EntryId preserved
	assertEq(InventoryLogic.SetPlayerCapacity(inv, "p1", 10), true, "capacity upgraded to 10")
	local reOk = InventoryLogic.PickupDroppedItem(inv, "p1", (dropped :: any).DropId, ItemCatalog)
	assertEq(reOk, true, "re-pickup dropped hammer succeeds")
	local reOkDup = InventoryLogic.PickupDroppedItem(inv, "p1", (dropped :: any).DropId, ItemCatalog)
	assertEq(reOkDup, false, "duplicate pickup of same drop rejected")

	local foundOriginalId = false
	for _, e in ipairs(bp.Entries) do
		if e.EntryId == originalHammerId then
			foundOriginalId = true
		end
	end
	assertTrue(foundOriginalId, "non-stackable item kept unique EntryId after drop & re-pickup")
end)

-- 3. Shelter Containers, Category Restrictions, Item Identity & Derived Totals
runTest("Shelter containers preserve actual items, enforce category restrictions, and derive totals", function()
	local inv = InventoryLogic.New(Config.BackpackCapacity, {
		{ Id = "base_storage", DisplayName = "Base Storage", RoomId = "storage_room", Capacity = 48, AllowedCategories = nil },
		{ Id = "food_cabinet", DisplayName = "Food Cabinet", RoomId = "kitchen", Capacity = 12, AllowedCategories = { "Food" } },
	})

	InventoryLogic.TryPickupWorldItem(inv, "p1", "p1_1", "canned_beans", 2, ItemCatalog) -- 4 Food portions (2x2)
	InventoryLogic.TryPickupWorldItem(inv, "p1", "p1_2", "emergency_ration", 1, ItemCatalog) -- 3 Food portions
	InventoryLogic.TryPickupWorldItem(inv, "p1", "p1_3", "water_bottle", 3, ItemCatalog) -- 6 Water portions (3x2)
	InventoryLogic.TryPickupWorldItem(inv, "p1", "p1_4", "toolbox", 1, ItemCatalog) -- 1 Tool
	InventoryLogic.TryPickupWorldItem(inv, "p1", "p1_5", "chocolate_bar", 2, ItemCatalog) -- 2 Luxury
	InventoryLogic.TryPickupWorldItem(inv, "p1", "p1_6", "wood_planks", 2, ItemCatalog) -- 2 Materials

	local bp = InventoryLogic.EnsurePlayer(inv, "p1")
	-- Attempt depositing toolbox into restricted food_cabinet -> must be rejected
	local toolboxEntryId = ""
	for _, e in ipairs(bp.Entries) do
		if e.ItemId == "toolbox" then
			toolboxEntryId = e.EntryId
		end
	end
	local okWrongCat = InventoryLogic.TransferBackpackToContainer(inv, "p1", "food_cabinet", toolboxEntryId, 1, ItemCatalog)
	assertEq(okWrongCat, false, "toolbox rejected from restricted food_cabinet")

	-- Deposit Food into food_cabinet and remaining items into centralized base_storage
	InventoryLogic.DepositAllBackpackToContainer(inv, "p1", "food_cabinet", ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "p1", "base_storage", ItemCatalog)

	assertEq(InventoryLogic.GetBackpackUsedSlots(inv, "p1", ItemCatalog), 0, "all items deposited")
	assertEq(#inv.Containers.food_cabinet.Entries, 2, "food_cabinet retains 2 distinct food stacks")
	assertEq(#inv.Containers.base_storage.Entries, 4, "base_storage retains remaining 4 stacks")

	-- Verify derived ShelterOverview matches exact stored items & 2-portion values
	local overview = InventoryLogic.GetShelterOverview(inv, ItemCatalog)
	assertEq(overview.TotalByCategory.Food, 7, "derived Food = 7 (2x2 beans + 3 from emergency_ration)")
	assertEq(overview.TotalByCategory.Water, 6, "derived Water = 6 (3x2 water_bottle)")
	assertEq(overview.TotalByCategory.Tools, 1, "derived Tools = 1")
	assertEq(overview.TotalByCategory.Luxury, 2, "derived Luxury = 2")
	assertEq(overview.TotalByCategory.Materials, 2, "derived Materials = 2")
	assertTrue(overview.TotalTradeValue > 0, "derived trade value > 0")
end)

-- 4. Partial Withdrawals, Container->Container, Player->Player & Atomic Failure
runTest("Partial withdrawal, container-to-container, player-to-player transfers and failure consistency", function()
	local inv = InventoryLogic.New(Config.BackpackCapacity, {
		{ Id = "base_storage", DisplayName = "Base Storage", RoomId = "storage_room", Capacity = 48, AllowedCategories = nil },
		{ Id = "aux_storage", DisplayName = "Aux Storage", RoomId = "kitchen", Capacity = 12, AllowedCategories = nil },
	})
	InventoryLogic.TryPickupWorldItem(inv, "p1", "w1", "water_bottle", 3, ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "p1", "base_storage", ItemCatalog)

	local waterEntry = inv.Containers.base_storage.Entries[1]

	-- Partial container -> container transfer (existing InventoryLogic API preserved)
	local okMove = InventoryLogic.TransferContainerToContainer(inv, "base_storage", "aux_storage", waterEntry.EntryId, 1, ItemCatalog)
	assertEq(okMove, true, "moved 1 water_bottle to aux_storage")
	assertEq(inv.Containers.base_storage.Entries[1].Quantity, 2, "2 left in base_storage")
	assertEq(inv.Containers.aux_storage.Entries[1].Quantity, 1, "1 now in aux_storage")

	-- Failed over-quantity withdrawal leaves both unchanged
	local okTooMany = InventoryLogic.TransferContainerToBackpack(inv, "p1", "base_storage", waterEntry.EntryId, 5, ItemCatalog)
	assertEq(okTooMany, false, "over-quantity withdrawal rejected")
	assertEq(inv.Containers.base_storage.Entries[1].Quantity, 2, "source unchanged after failed withdraw")

	-- Partial withdraw 1 to p1, then Player -> Player transfer to p2
	assertEq(InventoryLogic.TransferContainerToBackpack(inv, "p1", "base_storage", waterEntry.EntryId, 1, ItemCatalog), true, "p1 withdrew 1")
	local p1Entry = InventoryLogic.EnsurePlayer(inv, "p1").Entries[1]
	assertEq(InventoryLogic.TransferPlayerToPlayer(inv, "p1", "p2", p1Entry.EntryId, 1, ItemCatalog), true, "p1 gave 1 to p2")
	assertEq(InventoryLogic.GetBackpackUsedSlots(inv, "p1", ItemCatalog), 0, "p1 backpack empty")
	assertEq(InventoryLogic.GetBackpackUsedSlots(inv, "p2", ItemCatalog), 1, "p2 received water_bottle")
end)

-- 5. Portion-Preserving Food & Water Consumption
runTest("Consuming 1 ration from multi-portion items preserves remaining portions across storage and transfers", function()
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
	InventoryLogic.TryPickupWorldItem(inv, "p1", "cb1", "canned_beans", 1, ItemCatalog) -- 2 Food portions
	InventoryLogic.TryPickupWorldItem(inv, "p1", "wb1", "water_bottle", 1, ItemCatalog) -- 2 Water portions
	InventoryLogic.DepositAllBackpackToContainer(inv, "p1", "base_storage", ItemCatalog)

	local foodEntry = inv.Containers.base_storage.Entries[1]
	local waterEntry = inv.Containers.base_storage.Entries[2]

	-- Consume 1 food portion from standard 2-portion canned_beans
	local okEat = InventoryLogic.ConsumeItemPortion(inv, "Container", "base_storage", foodEntry.EntryId, "Food", ItemCatalog)
	assertEq(okEat, true, "eat 1 portion of canned_beans")
	assertEq(foodEntry.Quantity, 1, "canned_beans still present")
	assertEq(foodEntry.TopPortions, 1, "1 unused food portion preserved")

	-- Consume 1 water portion from standard 2-portion water_bottle
	local okDrink = InventoryLogic.ConsumeItemPortion(inv, "Container", "base_storage", waterEntry.EntryId, "Water", ItemCatalog)
	assertEq(okDrink, true, "drink 1 portion of water_bottle")
	assertEq(waterEntry.TopPortions, 1, "1 unused water portion preserved")

	local overview = InventoryLogic.GetShelterOverview(inv, ItemCatalog)
	assertEq(overview.TotalByCategory.Food, 1, "derived Food = 1 remaining")
	assertEq(overview.TotalByCategory.Water, 1, "derived Water = 1 remaining")

	-- Withdraw opened canned_beans to backpack and verify remaining portion is preserved
	assertEq(InventoryLogic.TransferContainerToBackpack(inv, "p1", "base_storage", foodEntry.EntryId, 1, ItemCatalog), true, "withdraw opened can")
	local bpEntry = InventoryLogic.EnsurePlayer(inv, "p1").Entries[1]
	assertEq(bpEntry.TopPortions, 1, "opened can preserved TopPortions=1 in backpack")

	-- Consuming final portion removes the item cleanly
	assertEq(InventoryLogic.ConsumeItemPortion(inv, "Backpack", "p1", bpEntry.EntryId, "Food", ItemCatalog), true, "consume final portion")
	assertEq(InventoryLogic.GetBackpackUsedSlots(inv, "p1", ItemCatalog), 0, "depleted item removed")
end)

-- 6. Resource Requirements & Reservations (Reusable Tools vs Consumable Materials)
runTest("Reservations lock items from withdrawal/consumption, release cleanly, and commit consumes only non-reusables", function()
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
	InventoryLogic.TryPickupWorldItem(inv, "p1", "tb1", "toolbox", 1, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "p1", "wp1", "wood_planks", 3, ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "p1", "base_storage", ItemCatalog)

	local reqs = {
		{ ItemId = "toolbox", Quantity = 1, Reusable = true },
		{ ItemId = "wood_planks", Quantity = 2, Reusable = false },
	}
	local canFulfill = InventoryLogic.CheckRequirements(inv, reqs, ItemCatalog)
	assertEq(canFulfill, true, "requirements can be fulfilled")

	local resOk, _, resId = InventoryLogic.ReserveResources(inv, "Board Window", reqs, ItemCatalog)
	assertEq(resOk, true, "reservation succeeded")
	assertTrue(resId ~= nil, "reservationId returned")

	local overview = InventoryLogic.GetShelterOverview(inv, ItemCatalog)
	assertEq(overview.AvailableByCategory.Tools, 0, "0 tools available while reserved")
	assertEq(overview.ReservedByCategory.Tools, 1, "1 tool reserved")
	assertEq(overview.AvailableByCategory.Materials, 1, "1 wood_plank still available")
	assertEq(overview.ReservedByCategory.Materials, 2, "2 wood_planks reserved")

	-- Reserved toolbox cannot be withdrawn
	local toolboxEntry = inv.Containers.base_storage.Entries[1]
	local woodEntry = inv.Containers.base_storage.Entries[2]
	assertEq(InventoryLogic.TransferContainerToBackpack(inv, "p1", "base_storage", toolboxEntry.EntryId, 1, ItemCatalog), false, "reserved toolbox blocked from withdraw")
	assertEq(InventoryLogic.TransferContainerToBackpack(inv, "p1", "base_storage", woodEntry.EntryId, 2, ItemCatalog), false, "reserved wood blocked from withdraw")

	-- Release reservation -> toolbox becomes available again
	assertEq(InventoryLogic.ReleaseReservation(inv, resId :: string), true, "release succeeds")
	local overviewAfterRel = InventoryLogic.GetShelterOverview(inv, ItemCatalog)
	assertEq(overviewAfterRel.AvailableByCategory.Tools, 1, "toolbox available after release")
	assertEq(overviewAfterRel.ReservedByCategory.Materials, 0, "0 materials reserved after release")

	-- Re-reserve and Commit -> wood_planks consumed (3 -> 1), toolbox KEPT & unlocked!
	local _, _, resId2 = InventoryLogic.ReserveResources(inv, "Board Window Commit", reqs, ItemCatalog)
	assertEq(InventoryLogic.CommitReservation(inv, resId2 :: string, ItemCatalog), true, "commit succeeds")
	local overviewAfterCommit = InventoryLogic.GetShelterOverview(inv, ItemCatalog)
	assertEq(overviewAfterCommit.AvailableByCategory.Tools, 1, "reusable toolbox kept & unlocked after commit")
	assertEq(overviewAfterCommit.TotalByCategory.Materials, 1, "2 consumable wood_planks consumed, 1 left")
end)

-- 7. Concurrent 2-Player Access Consistency
runTest("Concurrent 2-player access prevents duplicate pickup and duplicate container withdrawal", function()
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)

	-- Race for the same world pickup
	local p1Pick = InventoryLogic.TryPickupWorldItem(inv, "p1", "shared_pk", "baseball_bat", 1, ItemCatalog)
	local p2Pick = InventoryLogic.TryPickupWorldItem(inv, "p2", "shared_pk", "baseball_bat", 1, ItemCatalog)
	assertEq(p1Pick, true, "p1 wins world pickup")
	assertEq(p2Pick, false, "p2 rejected on duplicate world pickup")

	-- Deposit bat into base_storage, then both players attempt to withdraw it
	InventoryLogic.DepositAllBackpackToContainer(inv, "p1", "base_storage", ItemCatalog)
	local batEntry = inv.Containers.base_storage.Entries[1]
	local p2Take = InventoryLogic.TransferContainerToBackpack(inv, "p2", "base_storage", batEntry.EntryId, 1, ItemCatalog)
	local p1Take = InventoryLogic.TransferContainerToBackpack(inv, "p1", "base_storage", batEntry.EntryId, 1, ItemCatalog)
	assertEq(p2Take, true, "p2 wins withdrawal")
	assertEq(p1Take, false, "p1 rejected after item already withdrawn")
	assertEq(#inv.Containers.base_storage.Entries, 0, "base_storage empty")
	assertEq(InventoryLogic.GetBackpackUsedSlots(inv, "p2", ItemCatalog), 1, "p2 has 1 bat")
	assertEq(InventoryLogic.GetBackpackUsedSlots(inv, "p1", ItemCatalog), 0, "p1 has 0 items")
end)

-- 8. Regression Checks: Independent Survival & Match State Rules
runTest("Survival independent food/water penalties, cap restoration, and 2-day death still hold", function()
	local s = SurvivalLogic.NewSurvivor(Config.Survival)
	SurvivalLogic.ConsumeWater(s, Config.Survival)
	local d1 = SurvivalLogic.ResolveDayBoundary(s, Config.Survival)
	assertEq(d1.Died, false, "alive after 1 missed food day")
	assertEq(s.MaxHealth, 70, "-30% MaxHealth")
	assertEq(s.MaxStamina, 100, "MaxStamina untouched")

	SurvivalLogic.ConsumeFood(s, Config.Survival)
	assertEq(s.MaxHealth, 100, "MaxHealth restored on eat")

	-- 2 consecutive missed water days -> death
	SurvivalLogic.ResolveDayBoundary(s, Config.Survival)
	local d3 = SurvivalLogic.ResolveDayBoundary(s, Config.Survival)
	assertEq(d3.Died, true, "died on 2nd consecutive missed water day")
	assertTrue(string.find(tostring(s.DeathReason), "Dehydration") ~= nil, "death reason mentions Dehydration")
end)

runTest("MatchStateLogic phase cycle and clean Reset still hold", function()
	local m = MatchStateLogic.New(Config, false)
	local toDawn = MatchStateLogic.Step(m, 60, Config)
	assertEq(toDawn.PhaseChangedTo, "DawnRation", "DayZero -> DawnRation")
	assertEq(toDawn.DawnRationStarted, true, "DawnRationStarted fired")
	assertEq(MatchStateLogic.CompleteDawnRation(m, Config), true, "DawnRation -> Day")
	assertEq(DoorWindowLogic.ToggleWindowOpen(m, nil, "living_room_window"), true, "E closes the open window")
	assertEq(MatchStateLogic.Step(m, Config.PhaseDurations.Day, Config).PhaseChangedTo, "Sunset", "Day -> Sunset")
	local toNight = MatchStateLogic.Step(m, Config.PhaseDurations.Sunset, Config)
	assertEq(toNight.PhaseChangedTo, "Night", "Sunset -> Night")
	assertEq(toNight.ResolveDailyBoundary, false, "dusk does NOT double-resolve boundary (resolved at Dawn)")
	MatchStateLogic.Reset(m, Config)
	assertEq(m.Phase, "DayZero", "reset returns to DayZero")
end)

-- 9. Version 0.3.0 Shelter Management Tests
runTest("Shelter orthogonal room state, night exposure gating, and container accessibility", function()
	local sh = ShelterLogic.New(Config)
	local m = MatchStateLogic.New(Config, true)
	MatchStateLogic.SetPhase(m, "Day", Config)

	-- Blocked room starts locked & unavailable
	assertEq(sh.Rooms.blocked_room.IsUnlocked, false, "blocked_room starts locked")
	local blkAvail = ShelterLogic.IsRoomFunctionallyAvailable(sh, "blocked_room", m)
	assertEq(blkAvail, false, "locked blocked_room unavailable")

	-- Living room can be Unlocked + Damaged simultaneously and still remain usable until Unusable
	assertEq(ShelterLogic.SetRoomCondition(sh, "living_room", "Damaged"), true, "set living_room Damaged")
	assertEq(sh.Rooms.living_room.IsUnlocked, true, "still unlocked")
	assertEq(sh.Rooms.living_room.Condition, "Damaged", "condition is Damaged")
	assertEq(ShelterLogic.IsRoomFunctionallyAvailable(sh, "living_room", m), true, "Damaged room still usable during Day")
	assertTrue(ShelterLogic.GetRoomRepairRequirements(sh, "living_room", Config) ~= nil, "repair requirements exposed")

	-- Night exposure on Living Room window makes Living Room unavailable when Horror Threats are enabled
	m.SupernaturalThreatsEnabled = true
	MatchStateLogic.SetPhase(m, "Night", Config)
	assertEq(ShelterLogic.IsRoomExposed(sh, "living_room", m), true, "living_room exposed at night")
	assertEq(ShelterLogic.IsRoomFunctionallyAvailable(sh, "living_room", m), false, "exposed room unavailable at night")

	-- 0.7.3.1: closing alone does not protect; only a built window_barricade does
	DoorWindowLogic.ToggleWindowOpen(m, sh, "living_room_window") -- Open -> Closed
	assertEq(ShelterLogic.IsRoomExposed(sh, "living_room", m), true, "closed but unbarricaded window still exposed")
	sh.Defenses["window_barricade:living_room_window"] =
		{ Id = "window_barricade:living_room_window", DefenseKind = "window_barricade", TargetId = "living_room_window", Level = 1, Condition = "Intact" }
	assertEq(ShelterLogic.IsRoomFunctionallyAvailable(sh, "living_room", m), true, "living_room accessible once window barricaded")
end)

runTest("Unavailable room blocks container access & reservation commit without losing stored items", function()
	local sh = ShelterLogic.New(Config)
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
	local m = MatchStateLogic.New(Config, true)
	MatchStateLogic.SetPhase(m, "Day", Config)

	InventoryLogic.TryPickupWorldItem(inv, "p1", "f1", "canned_beans", 2, ItemCatalog) -- 4 Food portions
	InventoryLogic.TryPickupWorldItem(inv, "p1", "w1", "wood_planks", 2, ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "p1", "base_storage", ItemCatalog)

	local filter = ShelterLogic.MakeContainerAccessFilter(sh, m)
	local resOk, _, resId = InventoryLogic.ReserveResources(
		inv,
		"Storage Wood Task",
		{ { ItemId = "wood_planks", Quantity = 1, Reusable = false } },
		ItemCatalog,
		filter
	)
	assertEq(resOk, true, "reserved wood in base_storage")

	-- Make storage_room Unusable -> base_storage becomes inaccessible, items preserved, commit blocked
	ShelterLogic.SetRoomCondition(sh, "storage_room", "Unusable")
	local ovBlocked = InventoryLogic.GetShelterOverview(inv, ItemCatalog, filter)
	assertEq(ovBlocked.TotalByCategory.Food, 4, "Total Food still 4 (never deleted)")
	assertEq(ovBlocked.AccessibleByCategory.Food, 0, "Accessible Food = 0 while storage_room unusable")
	assertEq(ovBlocked.InaccessibleByCategory.Food, 4, "Inaccessible Food = 4")
	local cid = InventoryLogic.FindConsumableInShelter(inv, "Food", ItemCatalog, filter)
	assertEq(cid, nil, "FindConsumableInShelter skips inaccessible storage_room")
	local commitBlocked = InventoryLogic.CommitReservation(inv, resId :: string, ItemCatalog, filter)
	assertEq(commitBlocked, false, "CommitReservation rejected while room unavailable")

	-- Restore storage_room -> items and reservation commit work cleanly again
	ShelterLogic.SetRoomCondition(sh, "storage_room", "Intact")
	local ovRestored = InventoryLogic.GetShelterOverview(inv, ItemCatalog, filter)
	assertEq(ovRestored.AccessibleByCategory.Food, 4, "Food accessible again after restore")
	assertEq(ovRestored.InaccessibleByCategory.Food, 0, "Inaccessible Food = 0")
	assertEq(InventoryLogic.CommitReservation(inv, resId :: string, ItemCatalog, filter), true, "commit succeeds after restore")

	-- Capacity reduction never destroys overflow items
	InventoryLogic.SetContainerCapacity(inv, "base_storage", 1)
	assertEq(#inv.Containers.base_storage.Entries, 2, "existing entries preserved on capacity reduction")
end)

runTest("Occupancy calculation supports solo companion baseline and expansion via unlocked rooms", function()
	local sh = ShelterLogic.New(Config)
	local soloOcc = ShelterLogic.GetOccupancySummary(sh, 1, 1, Config)
	assertEq(soloOcc.SoloCompanionAllowance, 1, "solo starts with 1 companion allowance")
	assertEq(soloOcc.AdditionalNpcCapacity, 0, "0 additional NPC slots before expansion")
	assertEq(soloOcc.TotalNpcCapacity, 1, "solo total NPC cap = 1 without expansion")

	local coopOcc = ShelterLogic.GetOccupancySummary(sh, 2, 0, Config)
	assertEq(coopOcc.SoloCompanionAllowance, 0, "multiplayer has 0 solo companion allowance")
	assertEq(coopOcc.TotalNpcCapacity, 0, "multiplayer starts with 0 NPC cap")

	-- Unlocking blocked_room brings qualifying unlocked rooms to 4 -> +1 additional NPC capacity
	ShelterLogic.UnlockRoom(sh, "blocked_room")
	local expandedOcc = ShelterLogic.GetOccupancySummary(sh, 2, 0, Config)
	assertEq(expandedOcc.QualifyingUnlockedRooms, 4, "4 qualifying unlocked rooms")
	assertEq(expandedOcc.AdditionalNpcCapacity, 1, "+1 additional NPC capacity after unlock")
	assertEq(expandedOcc.TotalNpcCapacity, 1, "coop total NPC cap = 1")
end)

runTest("Host authority, deterministic succession, storage upgrade (material sink + tool preserved), and Reset", function()
	local sh = ShelterLogic.New(Config)
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
	local m = MatchStateLogic.New(Config, true)
	MatchStateLogic.SetPhase(m, "Day", Config)

	-- Host assignment & non-host rejection
	ShelterLogic.AssignHostIfNeeded(sh, { "p1", "p2" })
	assertEq(ShelterLogic.IsHost(sh, "p1"), true, "p1 is host")
	assertEq(ShelterLogic.IsHost(sh, "p2"), false, "p2 is not host")

	-- Collect materials + reusable tool and deposit
	InventoryLogic.TryPickupWorldItem(inv, "p1", "wp1", "wood_planks", 1, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "p1", "nb1", "nails_box", 1, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "p1", "tb1", "toolbox", 1, ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "p1", "base_storage", ItemCatalog)

	-- Non-host rejected
	local nonHostOk = ShelterLogic.ApplyUpgrade(sh, InventoryLogic, inv, "general_storage_expansion", "p2", ItemCatalog, Config, m)
	assertEq(nonHostOk, false, "non-host rejected from structural upgrade")

	-- Host applies Base Storage Expansion Lv1
	local baseCap = inv.Containers.base_storage.Capacity
	local upgOk = ShelterLogic.ApplyUpgrade(sh, InventoryLogic, inv, "general_storage_expansion", "p1", ItemCatalog, Config, m)
	assertEq(upgOk, true, "host upgrade Lv1 succeeds")
	assertEq(inv.Containers.base_storage.Capacity, baseCap + 8, "base_storage capacity increased by +8")

	-- Verify materials consumed and reusable toolbox preserved!
	local ov = InventoryLogic.GetShelterOverview(inv, ItemCatalog, ShelterLogic.MakeContainerAccessFilter(sh, m))
	assertEq(ov.TotalByCategory.Materials, 0, "wood_planks and nails_box consumed")
	assertEq(ov.TotalByCategory.Tools, 1, "reusable toolbox preserved")

	-- Duplicate Lv2 request without sufficient materials rejected
	local dupOk = ShelterLogic.ApplyUpgrade(sh, InventoryLogic, inv, "general_storage_expansion", "p1", ItemCatalog, Config, m)
	assertEq(dupOk, false, "Lv2 rejected when materials insufficient")

	-- Deterministic host succession when p1 disconnects
	local nextHost = ShelterLogic.OnPlayerDisconnected(sh, "p1", { "p2" })
	assertEq(nextHost, "p2", "p2 becomes host when p1 disconnects")

	-- Reset restores rooms, upgrade levels, and container base capacities
	ShelterLogic.Reset(sh, Config)
	InventoryLogic.Reset(inv)
	assertEq(sh.UpgradeLevels.general_storage_expansion, 0, "upgrade level reset to 0")
	assertEq(inv.Containers.base_storage.Capacity, baseCap, "base_storage capacity reset to base")
end)

-- 10. Version 0.4.0 Survivors, Energy, Labor, Professions & Recruitment Tests
runTest("Match composition locks Solo (1 companion) vs Multiplayer (0 companions) and rejoin never resets Energy", function()
	-- Solo
	local soloReg = SurvivorRegistry.New()
	SurvivorRegistry.EnsureHumanSurvivor(soloReg, 101, "SoloPlayer", Config, 0)
	local mode, comp = SurvivorRegistry.LockMatchComposition(soloReg, 1, Config)
	assertEq(mode, "Solo", "1 player locks Solo")
	assertTrue(comp ~= nil, "solo companion spawned")
	assertEq(SurvivorRegistry.GetLivingNpcCount(soloReg), 1, "1 living companion NPC")
	assertEq(SurvivorRegistry.GetTeamEnergySummary(soloReg, "Home").TotalRemainingEnergy, 8, "1H + 1NPC = 8 Home Energy")

	-- Multiplayer
	local coopReg = SurvivorRegistry.New()
	local h1 = SurvivorRegistry.EnsureHumanSurvivor(coopReg, 201, "P1", Config, 0)
	SurvivorRegistry.EnsureHumanSurvivor(coopReg, 202, "P2", Config, 0)
	local coopMode, coopComp = SurvivorRegistry.LockMatchComposition(coopReg, 2, Config)
	assertEq(coopMode, "Multiplayer", "2 players locks Multiplayer")
	assertEq(coopComp, nil, "multiplayer starts with 0 companion NPCs")

	-- Spend 2E from P1, disconnect P2 and P1, then rejoin P1 -> Mode stays Multiplayer & Energy stays 2E
	assertEq(SurvivorRegistry.SpendEnergy(coopReg, { h1.SurvivorId }, 2, "UpgradeWork", "kitchen", "Home"), true, "P1 spends 2E")
	assertEq(h1.RemainingEnergy, 2, "P1 has 2E remaining")
	SurvivorRegistry.MarkHumanDisconnected(coopReg, 202)
	SurvivorRegistry.MarkHumanDisconnected(coopReg, 201)
	assertEq(coopReg.MatchMode, "Multiplayer", "disconnect does not downgrade Multiplayer to Solo")
	assertEq(SurvivorRegistry.GetLivingNpcCount(coopReg), 0, "disconnect does not spawn companion NPC")

	local h1Rejoined = SurvivorRegistry.EnsureHumanSurvivor(coopReg, 201, "P1", Config, 1)
	assertEq(h1Rejoined.RemainingEnergy, 2, "rejoin preserves spent Energy (no fresh Energy)")
end)

runTest("Labor-integrated upgrades spend Energy, reject insufficient Energy atomically, and apply Carpenter/Mechanic modifiers", function()
	local sh = ShelterLogic.New(Config)
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
	local reg = SurvivorRegistry.New()
	local m = MatchStateLogic.New(Config, true)
	MatchStateLogic.SetPhase(m, "Day", Config)

	ShelterLogic.AssignHostIfNeeded(sh, { "101" })
	local human = SurvivorRegistry.EnsureHumanSurvivor(reg, 101, "Host", Config, 1)
	local _, comp = SurvivorRegistry.LockMatchComposition(reg, 1, Config)
	assertTrue(comp ~= nil, "companion exists")
	local compId = (comp :: any).SurvivorId

	-- Deposit materials + reusable tool
	InventoryLogic.TryPickupWorldItem(inv, "101", "wp1", "wood_planks", 5, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "101", "nb1", "nails_box", 2, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "101", "ms1", "metal_scrap", 2, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "101", "tb1", "toolbox", 1, ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "101", "base_storage", ItemCatalog)

	-- Companion performs Base Storage Expansion Lv1 (2E)
	local upg1Ok = ShelterLogic.ApplyUpgrade(
		sh, InventoryLogic, inv, "general_storage_expansion", "101", ItemCatalog, Config, m,
		SurvivorRegistry, reg, { compId }
	)
	assertEq(upg1Ok, true, "NPC completes storage expansion Lv1")
	assertEq((comp :: any).RemainingEnergy, 2, "companion spent 2E (4 -> 2)")
	assertEq(inv.Containers.base_storage.Capacity, 56, "base_storage expanded 48 -> 56")

	-- Attempt Blocked Room Unlock (3E) with ONLY companion (2E left) -> must fail WITHOUT consuming materials!
	local matBeforeFail = InventoryLogic.GetShelterOverview(inv, ItemCatalog).TotalByCategory.Materials
	local failUpg = ShelterLogic.ApplyUpgrade(
		sh, InventoryLogic, inv, "blocked_room_unlock", "101", ItemCatalog, Config, m,
		SurvivorRegistry, reg, { compId }
	)
	assertEq(failUpg, false, "blocked_room_unlock rejected with insufficient Energy")
	assertEq(InventoryLogic.GetShelterOverview(inv, ItemCatalog).TotalByCategory.Materials, matBeforeFail, "materials untouched on failed Energy check")

	-- Unlock Blocked Room using Human + Companion combined (3E), then recruit Sam (Carpenter)
	local unlockOk = ShelterLogic.ApplyUpgrade(
		sh, InventoryLogic, inv, "blocked_room_unlock", "101", ItemCatalog, Config, m,
		SurvivorRegistry, reg, { human.SurvivorId, compId }
	)
	assertEq(unlockOk, true, "blocked_room_unlock succeeds with combined Energy")
	assertEq(sh.Rooms.blocked_room.IsUnlocked, true, "blocked_room unlocked")

	-- Spawn & recruit Sam (Carpenter, joins with 2E)
	SurvivorRegistry.SpawnCandidate(reg, 1, Config)
	local recOk, _, sam = SurvivorRegistry.AcceptCandidate(reg, "101", sh, ShelterLogic, Config, m)
	assertEq(recOk, true, "recruited Sam (Carpenter) after unlocking blocked_room")
	assertTrue(sam ~= nil and sam.Profession == "Carpenter", "Sam is Carpenter")
	assertEq((sam :: any).RemainingEnergy, 2, "newly recruited NPC joins with 2E")

	-- Carpenter reduces General Storage Expansion Lv2 labor cost from 2E -> 1E!
	local upg2Ok = ShelterLogic.ApplyUpgrade(
		sh, InventoryLogic, inv, "general_storage_expansion", "101", ItemCatalog, Config, m,
		SurvivorRegistry, reg, { (sam :: any).SurvivorId }
	)
	assertEq(upg2Ok, true, "Carpenter completes Lv2 with 1E discount")
	assertEq((sam :: any).RemainingEnergy, 1, "Sam spent only 1E (2 -> 1)")
	assertEq(inv.Containers.base_storage.Capacity, 64, "base_storage expanded 56 -> 64")

	-- Second recruitment rejected because NPC capacity (2/2) is now full
	SurvivorRegistry.SpawnCandidate(reg, 1, Config)
	local overRecOk = SurvivorRegistry.AcceptCandidate(reg, "101", sh, ShelterLogic, Config, m)
	assertEq(overRecOk, false, "recruitment rejected when NPC capacity is full")
end)

runTest("Overcrowding, NPC deprivation productivity penalty, NPC death removing Energy, and Reset", function()
	local sh = ShelterLogic.New(Config)
	local reg = SurvivorRegistry.New()
	ShelterLogic.AssignHostIfNeeded(sh, { "101" })
	local human = SurvivorRegistry.EnsureHumanSurvivor(reg, 101, "Host", Config, 1)
	local _, comp = SurvivorRegistry.LockMatchComposition(reg, 1, Config)
	ShelterLogic.UnlockRoom(sh, "blocked_room")
	SurvivorRegistry.SpawnCandidate(reg, 1, Config)
	local recOk, _, sam = SurvivorRegistry.AcceptCandidate(reg, "101", sh, ShelterLogic, Config)
	assertEq(recOk, true, "recruited 2nd NPC")

	-- Make blocked_room Unusable -> overcrowded (2 NPCs > 1 cap), existing NPCs NOT deleted
	ShelterLogic.SetRoomCondition(sh, "blocked_room", "Unusable")
	local st = SurvivorRegistry.GetRecruitmentStatus(reg, sh, ShelterLogic, Config)
	assertEq(st.IsOvercrowded, true, "overcrowding reported")
	assertEq(st.LivingNpcs, 2, "existing NPCs preserved (never silently deleted)")

	-- Day 1 boundary: Human fed/watered, Companion misses Food & Water -> productivity drops 4E -> 2E
	SurvivalLogic.ConsumeFood(human.Survival, Config.Survival)
	SurvivalLogic.ConsumeWater(human.Survival, Config.Survival)
	SurvivorRegistry.ResolveDailyBoundary(reg, Config)
	assertEq((comp :: any).Survival.IsAlive, true, "companion alive after 1 missed day")
	assertEq((comp :: any).MaxEnergy, 2, "hungry+thirsty companion reduced from 4E -> 2E")

	-- Day 2 boundary: Companion misses again -> dies & contributes 0E
	SurvivalLogic.ConsumeFood(human.Survival, Config.Survival)
	SurvivalLogic.ConsumeWater(human.Survival, Config.Survival)
	SurvivorRegistry.ResolveDailyBoundary(reg, Config)
	assertEq((comp :: any).Survival.IsAlive, false, "companion died after 2 consecutive missed days")
	assertEq((comp :: any).RemainingEnergy, 0, "dead NPC contributes 0 Energy")
	assertEq((comp :: any).BehaviorState, "Dead", "dead NPC BehaviorState = Dead")

	-- Reset cleanly removes NPCs and restores human Energy
	SurvivorRegistry.Reset(reg, Config)
	assertEq(SurvivorRegistry.GetLivingNpcCount(reg), 0, "Reset clears NPCs")
	assertEq(reg.CompositionLocked, false, "Reset unlocks match composition")
	assertEq(human.RemainingEnergy, 4, "Reset restores human Energy to 4E")
end)

-- 11. Version 0.5.0 Construction, 3-Floor Progression, Defenses & Production Tests
runTest("Three-floor room registry, Lv 0-3 progression orthogonal to Condition, FutureOnly guard, and structural defenses", function()
	local sh = ShelterLogic.New(Config)
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
	local reg = SurvivorRegistry.New()
	local m = MatchStateLogic.New(Config, true)
	MatchStateLogic.SetPhase(m, "Day", Config)

	ShelterLogic.AssignHostIfNeeded(sh, { "101" })
	local human = SurvivorRegistry.EnsureHumanSurvivor(reg, 101, "Host", Config, 1)

	-- Verify 3 floors + exterior rooms exist
	assertEq(sh.Rooms.living_room.FloorId, "ground", "living_room on ground floor")
	assertEq(sh.Rooms.bedroom.FloorId, "upper", "bedroom on upper floor")
	assertEq(sh.Rooms.workshop.FloorId, "basement", "workshop in basement")
	assertEq(sh.Rooms.garden_area.FloorId, "exterior", "garden_area in exterior")
	assertEq(sh.Rooms.living_room.Level, 1, "unlocked room starts at Lv 1")
	assertEq(sh.Rooms.workshop.Level, 0, "locked room starts at Lv 0")

	-- Supply materials + reusable tools
	InventoryLogic.TryPickupWorldItem(inv, "101", "w1", "wood_planks", 6, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "101", "n1", "nails_box", 4, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "101", "ms1", "metal_scrap", 4, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "101", "tb1", "toolbox", 1, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "101", "hm1", "hammer", 1, ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "101", "base_storage", ItemCatalog)

	-- Unlock Pantry (Lv 0 -> 1, 3E) -> expands base_storage by +8
	local baseBeforePantry = inv.Containers.base_storage.Capacity
	local pOk, _, p1 = ShelterLogic.StartConstructionProject(sh, InventoryLogic, inv, "RoomUpgrade", "pantry", "101", ItemCatalog, Config, m)
	assertEq(pOk, true, "start pantry unlock project")
	assertEq(ShelterLogic.ContributeProjectLabor(sh, InventoryLogic, inv, (p1 :: any).ProjectId, { human.SurvivorId }, nil, ItemCatalog, Config, m, SurvivorRegistry, reg), true, "complete pantry Lv 1")
	assertEq(sh.Rooms.pantry.Level, 1, "pantry is now Lv 1")
	assertEq(sh.Rooms.pantry.IsUnlocked, true, "pantry unlocked")
	assertEq(inv.Containers.base_storage.Capacity, baseBeforePantry + 8, "pantry Lv1 expanded base_storage +8")

	-- Upgrade Pantry Lv 1 -> Lv 2 (4E, renew Energy at Dawn Day 2) -> expands base_storage by +6
	SurvivorRegistry.RenewDailyEnergyAtDawn(reg, 2, Config)
	local p2Ok, _, p2 = ShelterLogic.StartConstructionProject(sh, InventoryLogic, inv, "RoomUpgrade", "pantry", "101", ItemCatalog, Config, m)
	assertEq(p2Ok, true, "start pantry Lv 2")
	assertEq(ShelterLogic.ContributeProjectLabor(sh, InventoryLogic, inv, (p2 :: any).ProjectId, { human.SurvivorId }, nil, ItemCatalog, Config, m, SurvivorRegistry, reg), true, "complete pantry Lv 2")
	assertEq(sh.Rooms.pantry.Level, 2, "pantry is now Lv 2")
	assertEq(inv.Containers.base_storage.Capacity, baseBeforePantry + 14, "pantry Lv2 expanded base_storage +6")

	-- Damage Pantry -> Level 2 must be preserved while Condition is Damaged/Unusable
	ShelterLogic.SetRoomCondition(sh, "pantry", "Unusable")
	assertEq(sh.Rooms.pantry.Level, 2, "unusable pantry keeps Level 2")
	ShelterLogic.SetRoomCondition(sh, "pantry", "Intact")
	assertEq(sh.Rooms.pantry.Level, 2, "repaired pantry still Level 2")

	-- FutureOnly guard: electrical_room Lv 2 is rejected even after unlock
	ShelterLogic.UnlockRoom(sh, "electrical_room")
	local futOk = ShelterLogic.StartConstructionProject(sh, InventoryLogic, inv, "RoomUpgrade", "electrical_room", "101", ItemCatalog, Config, m)
	assertEq(futOk, false, "FutureOnly upgrade rejected")

	-- Structural defense: window_barricade protects living_room_window at Night
	SurvivorRegistry.RenewDailyEnergyAtDawn(reg, 3, Config)
	local defOk, _, dp = ShelterLogic.StartConstructionProject(sh, InventoryLogic, inv, "Defense", "living_room_window", "101", ItemCatalog, Config, m, "window_barricade")
	assertEq(defOk, true, "start window_barricade project")
	assertEq(ShelterLogic.ContributeProjectLabor(sh, InventoryLogic, inv, (dp :: any).ProjectId, { human.SurvivorId }, nil, ItemCatalog, Config, m, SurvivorRegistry, reg), true, "complete window_barricade")
	assertEq(sh.Defenses["window_barricade:living_room_window"].Level, 1, "window_barricade Lv 1")
	MatchStateLogic.SetPhase(m, "Night", Config)
	assertEq(ShelterLogic.IsRoomExposed(sh, "living_room", m), false, "barricaded living_room is NOT exposed at Night")
end)

runTest("Multi-day construction projects, Dusk/Dawn Energy separation, concurrent reservation blocking, pause, and cancellation", function()
	local sh = ShelterLogic.New(Config)
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
	local reg = SurvivorRegistry.New()
	local m = MatchStateLogic.New(Config, true)
	MatchStateLogic.SetPhase(m, "Day", Config)

	ShelterLogic.AssignHostIfNeeded(sh, { "101" })
	local human = SurvivorRegistry.EnsureHumanSurvivor(reg, 101, "Host", Config, 1)

	-- Give exact materials for Workshop unlock (2 wood, 1 metal, 1 nails, toolbox, 5E > 4E single-day cap)
	InventoryLogic.TryPickupWorldItem(inv, "101", "w1", "wood_planks", 2, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "101", "ms1", "metal_scrap", 1, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "101", "nb1", "nails_box", 1, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "101", "tb1", "toolbox", 1, ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "101", "base_storage", ItemCatalog)

	local okStart, _, proj = ShelterLogic.StartConstructionProject(sh, InventoryLogic, inv, "RoomUpgrade", "workshop", "101", ItemCatalog, Config, m)
	assertEq(okStart, true, "started multi-day workshop project (5E)")
	local pid = (proj :: any).ProjectId

	-- Concurrent project cannot double-reserve the same toolbox/materials
	local okDup = ShelterLogic.StartConstructionProject(sh, InventoryLogic, inv, "RoomUpgrade", "pantry", "101", ItemCatalog, Config, m)
	assertEq(okDup, false, "concurrent project rejected when materials/tool already reserved")

	-- Day 1: Spend 1E elsewhere so human has 3E left, then contribute 3E (partial progress 3/4) to Workshop (4E)
	SurvivorRegistry.SpendEnergy(reg, { human.SurvivorId }, 1, "Maintenance", "living_room", "Home")
	local c1Ok = ShelterLogic.ContributeProjectLabor(sh, InventoryLogic, inv, pid, { human.SurvivorId }, nil, ItemCatalog, Config, m, SurvivorRegistry, reg)
	assertEq(c1Ok, true, "Day 1 partial labor contribution succeeded")
	assertEq((proj :: any).CompletedLabor, 3, "3/4 labor completed")
	assertEq((proj :: any).Status, "InProgress", "still InProgress")
	assertEq(human.RemainingEnergy, 0, "human spent remaining 3E on Day 1")
	assertEq(sh.Rooms.workshop.IsUnlocked, false, "workshop not unlocked yet")

	-- Dusk ration boundary MUST NOT grant fresh Energy at Night!
	SurvivalLogic.ConsumeFood(human.Survival, Config.Survival)
	SurvivalLogic.ConsumeWater(human.Survival, Config.Survival)
	SurvivorRegistry.ResolveDailyBoundary(reg, Config)
	assertEq(human.RemainingEnergy, 0, "Dusk does NOT refill Energy at Night")

	-- Dawn Day 2 renews Energy exactly once
	assertEq(SurvivorRegistry.RenewDailyEnergyAtDawn(reg, 2, Config), true, "Dawn Day 2 renews Energy")
	assertEq(human.RemainingEnergy, 4, "human has 4E at Dawn Day 2")
	assertEq(SurvivorRegistry.RenewDailyEnergyAtDawn(reg, 2, Config), false, "second Dawn call on Day 2 is no-op")

	-- Make storage_room Unusable -> base_storage becomes inaccessible -> project pauses safely without deleting items
	ShelterLogic.SetRoomCondition(sh, "storage_room", "Unusable")
	local pausedOk = ShelterLogic.ContributeProjectLabor(sh, InventoryLogic, inv, pid, { human.SurvivorId }, nil, ItemCatalog, Config, m, SurvivorRegistry, reg)
	assertEq(pausedOk, false, "progress blocked while reserved container room is unavailable")
	assertEq((proj :: any).Status, "Paused", "project status set to Paused")
	assertEq(human.RemainingEnergy, 4, "no Energy spent on paused project")

	-- Restore storage_room -> finish remaining 1E -> workshop unlocked, materials consumed ONCE, toolbox preserved
	ShelterLogic.SetRoomCondition(sh, "storage_room", "Intact")
	local c2Ok = ShelterLogic.ContributeProjectLabor(sh, InventoryLogic, inv, pid, { human.SurvivorId }, nil, ItemCatalog, Config, m, SurvivorRegistry, reg)
	assertEq(c2Ok, true, "Day 2 final 1E completes workshop")
	assertEq((proj :: any).Status, "Completed", "project Completed")
	assertEq(sh.Rooms.workshop.IsUnlocked, true, "workshop unlocked")
	assertEq(human.RemainingEnergy, 3, "only 1E spent on Day 2 (4 -> 3)")
	local ov = InventoryLogic.GetShelterOverview(inv, ItemCatalog)
	assertEq(ov.TotalByCategory.Materials, 1, "workshop materials (2 wood + 1 metal) consumed once; 1 unused nails_box remains")
	assertEq(ov.TotalByCategory.Tools, 1, "reusable toolbox preserved")

	-- Cancellation releases reserved materials and does NOT refund spent Energy
	InventoryLogic.TryPickupWorldItem(inv, "101", "w2", "wood_planks", 2, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "101", "ms2", "metal_scrap", 1, ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "101", "base_storage", ItemCatalog)
	local cStart, _, cProj = ShelterLogic.StartConstructionProject(sh, InventoryLogic, inv, "RoomUpgrade", "garage", "101", ItemCatalog, Config, m)
	assertEq(cStart, true, "start garage project (4E -> 3E with Workshop)")
	ShelterLogic.ContributeProjectLabor(sh, InventoryLogic, inv, (cProj :: any).ProjectId, { human.SurvivorId }, 2, ItemCatalog, Config, m, SurvivorRegistry, reg)
	assertEq(human.RemainingEnergy, 1, "human spent 2E (3 -> 1)")
	assertEq(ShelterLogic.CancelConstructionProject(sh, InventoryLogic, inv, (cProj :: any).ProjectId, "101", SurvivorRegistry, reg), true, "cancel garage project")
	assertEq(human.RemainingEnergy, 1, "cancelled project does NOT refund spent Energy")
	assertEq(InventoryLogic.GetShelterOverview(inv, ItemCatalog).AvailableByCategory.Materials, 4, "reserved materials released on cancel (1 nails + 2 wood + 1 metal)")
end)

runTest("Renewable Food (Garden) and Water (Water Collector) production integrate with inventory, Farmer bonus, and rationing", function()
	local sh = ShelterLogic.New(Config)
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
	local reg = SurvivorRegistry.New()
	local prod = ProductionLogic.New(Config)
	local m = MatchStateLogic.New(Config, true)
	MatchStateLogic.SetPhase(m, "Day", Config)

	ShelterLogic.AssignHostIfNeeded(sh, { "101" })
	local human = SurvivorRegistry.EnsureHumanSurvivor(reg, 101, "Host", Config, 1)

	-- Supply seeds, water (1 water_bottle = 2 Water portions), and unlock Garden Lv 1 + Water Collector Lv 1
	ShelterLogic.UnlockRoom(sh, "garden_area")
	ShelterLogic.UnlockRoom(sh, "water_collection_area")
	InventoryLogic.TryPickupWorldItem(inv, "101", "sp1", "seed_packet", 2, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "101", "wb1", "water_bottle", 1, ItemCatalog) -- 2 Water portions!
	InventoryLogic.DepositAllBackpackToContainer(inv, "101", "base_storage", ItemCatalog)

	-- Plant Garden Plot 1 (consumes 1 seed_packet, 1 water portion, 1E)
	local plantOk, _, plot1 = ProductionLogic.PlantGardenPlot(prod, sh, ShelterLogic, InventoryLogic, inv, SurvivorRegistry, reg, { human.SurvivorId }, ItemCatalog, Config, m)
	assertEq(plantOk, true, "planted Garden Plot 1")
	assertEq(human.RemainingEnergy, 3, "planting spent 1E")
	assertEq(InventoryLogic.GetShelterOverview(inv, ItemCatalog).TotalByCategory.Water, 1, "planting consumed 1 water portion (1 left)")

	-- Advance Day 2 (Dawn): Garden grows 1/2, Water Collector gathers 2 water
	local day2Summary = ProductionLogic.AdvanceDayAtDawn(prod, 2, sh, ShelterLogic, Config, m)
	assertEq(day2Summary.WaterAdded, 2, "Water Collector gathered 2 water on Day 2")
	assertEq((plot1 :: any).Status, "Growing", "Garden Plot 1 still growing after 1 day")

	-- Advance Day 3 (Dawn): Garden reaches Ready (2/2), Water Collector hits internal cap (4/4)
	ProductionLogic.AdvanceDayAtDawn(prod, 3, sh, ShelterLogic, Config, m)
	assertEq((plot1 :: any).Status, "Ready", "Garden Plot 1 ready on Day 3")
	assertEq(prod.WaterCollector.StoredWater, 4, "Water Collector capped at 4")

	-- Harvest Garden Plot 1 into base_storage -> produces 2 fresh_vegetables (2 Food portions)
	local harvOk, _, yieldCount = ProductionLogic.HarvestGardenPlot(prod, (plot1 :: any).PlotId, "base_storage", sh, ShelterLogic, InventoryLogic, inv, ItemCatalog, Config, m)
	assertEq(harvOk, true, "harvested Garden Plot 1")
	assertEq(yieldCount, 2, "base Lv1 yield = 2 fresh_vegetables")
	assertEq(InventoryLogic.GetShelterOverview(inv, ItemCatalog).TotalByCategory.Food, 2, "2 fresh_vegetables = 2 Food portions")

	-- Consume produced fresh_vegetables via existing InventoryLogic + SurvivalLogic
	local cid, eid = InventoryLogic.FindConsumableInShelter(inv, "Food", ItemCatalog)
	assertTrue(cid == "base_storage" and eid ~= nil, "found fresh_vegetables in base_storage")
	assertEq(InventoryLogic.ConsumeItemPortion(inv, "Container", cid :: string, eid :: string, "Food", ItemCatalog), true, "consumed 1 portion of fresh_vegetables")
	assertEq(InventoryLogic.GetShelterOverview(inv, ItemCatalog).TotalByCategory.Food, 1, "1 Food portion remains")

	-- Collect Water from Water Collector into base_storage (4 collected_water)
	local colOk, _, collected = ProductionLogic.CollectWaterToContainer(prod, "base_storage", 4, sh, ShelterLogic, InventoryLogic, inv, ItemCatalog, Config, m)
	assertEq(colOk, true, "transferred 4 collected_water to base_storage")
	assertEq(collected, 4, "collected 4 units")
	assertEq(prod.WaterCollector.StoredWater, 0, "collector emptied")
	assertEq(InventoryLogic.GetShelterOverview(inv, ItemCatalog).TotalByCategory.Water, 5, "1 existing + 4 collected_water = 5 Water portions")

	-- Test Farmer +1 yield bonus on planting -> harvesting
	local farmer = SurvivorRegistry.EnsureHumanSurvivor(reg, 202, "FarmerP2", Config, 3)
	farmer.Profession = "Farmer"
	local fPlantOk, _, plot2 = ProductionLogic.PlantGardenPlot(prod, sh, ShelterLogic, InventoryLogic, inv, SurvivorRegistry, reg, { farmer.SurvivorId }, ItemCatalog, Config, m)
	assertEq(fPlantOk, true, "Farmer planted Plot 2")
	assertEq((plot2 :: any).HasFarmerBonus, true, "Plot 2 tagged with Farmer bonus")
	ProductionLogic.AdvanceDayAtDawn(prod, 4, sh, ShelterLogic, Config, m)
	ProductionLogic.AdvanceDayAtDawn(prod, 5, sh, ShelterLogic, Config, m)
	local fHarvOk, _, fYield = ProductionLogic.HarvestGardenPlot(prod, (plot2 :: any).PlotId, "base_storage", sh, ShelterLogic, InventoryLogic, inv, ItemCatalog, Config, m)
	assertEq(fHarvOk, true, "Farmer harvested Plot 2")
	assertEq(fYield, 3, "Farmer bonus yields 3 fresh_vegetables")
end)

-- 12. Version 0.6.0 Playable Survival Sandbox Tests
runTest("Natural 3-day & 7-day multi-day progression in Sandbox mode (no supernatural threats, natural Dawn transitions)", function()
	local m = MatchStateLogic.New(Config, true, "ThreeDay")
	assertEq(m.SupernaturalThreatsEnabled, false, "supernatural threats disabled by default in 0.6.0 Sandbox")
	assertEq(m.TargetDays, 3, "ThreeDay mode targets 3 days")

	-- DayZero -> DawnRation (Day 1) -> Day 1
	local toDawn1 = MatchStateLogic.Step(m, 30, Config)
	assertEq(toDawn1.PhaseChangedTo, "DawnRation", "DayZero -> DawnRation Day 1")
	assertEq(m.DayNumber, 1, "Day 1")
	MatchStateLogic.CompleteDawnRation(m, Config)

	-- Day 1 -> Sunset -> Night 1 -> Natural DawnRation Day 2
	assertEq(MatchStateLogic.Step(m, 40, Config).PhaseChangedTo, "Sunset", "Day 1 -> Sunset")
	local dusk1 = MatchStateLogic.Step(m, 20, Config)
	assertEq(dusk1.PhaseChangedTo, "Night", "Sunset -> Night 1")
	assertEq(dusk1.ResolveDailyBoundary, false, "dusk does NOT double-resolve boundary")

	-- Night 1 in Sandbox mode: open windows MUST NOT trigger threats or defeat
	local midNight = MatchStateLogic.Step(m, 3, Config)
	assertEq(midNight.ThreatEvent, nil, "no supernatural threat in Sandbox mode")
	assertEq(midNight.MatchEnded, nil, "no window breach defeat in Sandbox mode")

	local dawn2 = MatchStateLogic.Step(m, 10, Config)
	assertEq(dawn2.DawnStarted, true, "Night 1 -> natural Dawn Day 2")
	assertEq(dawn2.DawnRationStarted, true, "DawnRation started for Day 2")
	assertEq(dawn2.NewDayNumber, 2, "DayNumber incremented to 2")
	assertEq(m.Phase, "DawnRation", "entered DawnRation phase")
	MatchStateLogic.CompleteDawnRation(m, Config)

	-- Day 2 -> Night 2 -> DawnRation Day 3 -> Day 3 -> Night 3 -> Victory!
	MatchStateLogic.Step(m, 40, Config) -- Sunset 2
	MatchStateLogic.Step(m, 20, Config) -- Night 2
	local dawn3 = MatchStateLogic.Step(m, 10, Config)
	assertEq(dawn3.DawnStarted, true, "Night 2 -> natural Dawn Day 3")
	assertEq(m.DayNumber, 3, "Day 3")
	MatchStateLogic.CompleteDawnRation(m, Config)

	MatchStateLogic.Step(m, 40, Config) -- Sunset 3
	MatchStateLogic.Step(m, 20, Config) -- Night 3
	local end3 = MatchStateLogic.Step(m, 10, Config)
	assertEq(end3.MatchEnded, "Victory", "Victory after surviving configured Day 3")

	-- Verify SevenDay mode configuration
	local m7 = MatchStateLogic.New(Config, true, "SevenDay")
	assertEq(m7.TargetDays, 7, "SevenDay mode targets 7 days")
end)

runTest("Simplified Auto-Rationing allocates independently, avoids double-feeding, respects reservations, and reports shortages", function()
	local sh = ShelterLogic.New(Config)
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
	local reg = SurvivorRegistry.New()
	local m = MatchStateLogic.New(Config, true, "ThreeDay")
	MatchStateLogic.SetPhase(m, "Day", Config)

	local h1 = SurvivorRegistry.EnsureHumanSurvivor(reg, 101, "Host", Config, 1)
	local _, comp = SurvivorRegistry.LockMatchComposition(reg, 1, Config)

	-- Supply 1 Food can (2 portions) and 1 Water item (1 collected_water + 1 reserved water_bottle -> only 1 unreserved Water portion!)
	InventoryLogic.TryPickupWorldItem(inv, "101", "f1", "canned_beans", 1, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "101", "w1", "collected_water", 1, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "101", "w2", "water_bottle", 1, ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "101", "base_storage", ItemCatalog)
	InventoryLogic.ReserveResources(inv, "Reserved Water", { { ItemId = "water_bottle", Quantity = 1, Reusable = false } }, ItemCatalog)

	-- Pre-feed Host manually -> AutoRation must NOT double-charge Host!
	SurvivalLogic.ConsumeFood(h1.Survival, Config.Survival)

	local sum = SurvivorRegistry.RunAutoRation(reg, InventoryLogic, inv, ShelterLogic, sh, ItemCatalog, Config, m)
	assertEq(sum.FedCount, 1, "only companion fed (Host already fed, no double-charge)")
	assertEq(sum.WateredCount, 1, "only 1 unreserved water distributed (reserved water untouched)")
	assertEq(#sum.UnwateredNames, 1, "shortage warning lists 1 unwatered survivor")
	assertEq((comp :: any).Survival.FoodConsumedToday, 1, "companion fed")
end)

runTest("Expeditions enforce attendance, preserve Energy, prevent finite loot duplication, and support NPC Scavenger runs", function()
	local sh = ShelterLogic.New(Config)
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
	local reg = SurvivorRegistry.New()
	local exp = ExpeditionLogic.New(Config)
	local m = MatchStateLogic.New(Config, true, "ThreeDay")
	MatchStateLogic.SetPhase(m, "Day", Config)

	local h1 = SurvivorRegistry.EnsureHumanSurvivor(reg, 101, "Host", Config, 1)
	local _, comp = SurvivorRegistry.LockMatchComposition(reg, 1, Config)
	local compId = (comp :: any).SurvivorId

	-- Spend 1E from Host, depart to expedition, return -> Energy MUST remain 3E (never regenerated!)
	SurvivorRegistry.SpendEnergy(reg, { h1.SurvivorId }, 1, "Maintenance", "living_room", "Home")
	assertEq(ExpeditionLogic.DepartHuman(exp, reg, h1.SurvivorId, 1, Config), true, "Solo player can depart while companion guards shelter")
	assertEq(h1.Team, "Expedition", "Host moved to Expedition team")
	assertEq(h1.RemainingEnergy, 3, "departing preserves Energy")

	-- Finite physical site pickup cannot be collected twice
	assertEq(ExpeditionLogic.TryCollectSitePickup(exp, InventoryLogic, inv, "101", "suburb_01_canned_beans", "canned_beans", 1, ItemCatalog), true, "collect suburb pickup once")
	assertEq(ExpeditionLogic.TryCollectSitePickup(exp, InventoryLogic, inv, "101", "suburb_01_canned_beans", "canned_beans", 1, ItemCatalog), false, "duplicate pickup rejected")

	assertEq(ExpeditionLogic.ReturnHuman(exp, reg, h1.SurvivorId), true, "Host returned safely")
	assertEq(h1.RemainingEnergy, 3, "returning preserves Energy")

	-- Timed NPC Expedition (Scavenger bonus: 2 + 1 = 3 items from finite pool)
	local compRec: any = comp
	compRec.Profession = "Scavenger"
	local poolBefore = ExpeditionLogic.GetRemainingNpcLootCount(exp)
	local startOk = ExpeditionLogic.StartNpcExpedition(exp, SurvivorRegistry, reg, compId, 1, true, Config)
	assertEq(startOk, true, "Scavenger NPC departed on timed run")
	assertEq((comp :: any).RemainingEnergy, 2, "NPC spent 2E (4 -> 2)")

	-- While companion is away, Host CANNOT leave shelter unattended!
	assertEq(ExpeditionLogic.DepartHuman(exp, reg, h1.SurvivorId, 1, Config), false, "attendance guard blocks leaving shelter with 0 attendants")

	-- Step timer -> NPC returns with 3 real items stored in shelter containers
	local completed = ExpeditionLogic.StepNpcExpeditions(exp, 5, reg, InventoryLogic, inv, ShelterLogic, sh, ItemCatalog, Config, m)
	assertEq(#completed, 1, "NPC expedition completed")
	assertEq(#completed[1].CollectedItems, 3, "Scavenger brought back 3 items (2 base + 1 bonus)")
	assertEq(ExpeditionLogic.GetRemainingNpcLootCount(exp), poolBefore - 3, "finite server pool decremented by 3")
end)

runTest("Basic Barter Trading exchanges Luxury for finite supplies, respects reservations, and prevents infinite loops", function()
	local sh = ShelterLogic.New(Config)
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
	local tr = TradeLogic.New(Config)
	local m = MatchStateLogic.New(Config, true, "ThreeDay")
	MatchStateLogic.SetPhase(m, "Day", Config)

	-- Store 2 chocolate_bar in base_storage, reserve 1 of them
	InventoryLogic.TryPickupWorldItem(inv, "101", "c1", "chocolate_bar", 2, ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "101", "base_storage", ItemCatalog)
	InventoryLogic.ReserveResources(inv, "Keep Choc", { { ItemId = "chocolate_bar", Quantity = 1, Reusable = false } }, ItemCatalog)

	-- Trade 1 unreserved chocolate_bar -> 1 canned_beans (2 Food portions)
	local ok1 = TradeLogic.ExecuteTrade(tr, "barter_choc_food", InventoryLogic, inv, ShelterLogic, sh, ItemCatalog, Config, m)
	assertEq(ok1, true, "bartered 1 unreserved chocolate_bar for 1 canned_beans (2F)")
	assertEq(InventoryLogic.GetShelterOverview(inv, ItemCatalog).TotalByCategory.Food, 2, "1 canned_beans = 2 Food portions stored in base_storage")
	assertEq(tr.RemainingStock.barter_choc_food, 1, "finite stock decremented 2 -> 1")

	-- Second trade must fail because the remaining chocolate_bar is reserved!
	local ok2 = TradeLogic.ExecuteTrade(tr, "barter_choc_food", InventoryLogic, inv, ShelterLogic, sh, ItemCatalog, Config, m)
	assertEq(ok2, false, "reserved Luxury item cannot be traded")

	-- Exhaust stock -> third trade rejected (no infinite loops)
	tr.RemainingStock.barter_choc_food = 0
	local ok3 = TradeLogic.ExecuteTrade(tr, "barter_choc_food", InventoryLogic, inv, ShelterLogic, sh, ItemCatalog, Config, m)
	assertEq(ok3, false, "out-of-stock offer rejected")
end)

-- 13. Version 0.7.0 Survival Integration & Correctness Regression Tests
runTest("Functional physical Stamina: sprint drain, exhaustion threshold, dehydration cap, independent of Energy", function()
	local s = SurvivalLogic.NewSurvivor(Config.Survival)
	assertEq(s.Stamina, 100, "starts at 100 stamina")

	-- 0.7.2 tuning: drain 12/s (100 -> 0 in ~8.3s), recovery 10/s after a 1.5s delay, threshold 30
	local sprinting = SurvivalLogic.StepStamina(s, 3.0, true, Config.Stamina)
	assertEq(sprinting, true, "actively sprinting with stamina > 0")
	assertTrue(math.abs(s.Stamina - 64) < 0.001, "3s of sprint drains 36 stamina")

	SurvivalLogic.StepStamina(s, 6.0, true, Config.Stamina)
	assertEq(s.Stamina, 0, "stamina hit 0")
	assertEq(s.IsExhausted, true, "marked exhausted at 0 stamina")

	-- Recovery delay: nothing recovers during the first 1.5s after sprinting
	SurvivalLogic.StepStamina(s, 1.0, false, Config.Stamina)
	assertEq(s.Stamina, 0, "no recovery inside RecoveryDelay")
	SurvivalLogic.StepStamina(s, 2.5, false, Config.Stamina) -- 0.5s delay left, then 2.0s * 10 = 20
	assertTrue(math.abs(s.Stamina - 20) < 0.001, "recovery resumes after the delay")
	local blockedSprint = SurvivalLogic.StepStamina(s, 0.1, true, Config.Stamina)
	assertEq(blockedSprint, false, "cannot sprint while exhausted below threshold (30)")

	-- Recover to the threshold -> exhaustion clears
	SurvivalLogic.StepStamina(s, 1.1, false, Config.Stamina)
	assertEq(s.IsExhausted, false, "exhaustion cleared once at/above threshold")

	-- Dehydration caps MaxStamina at 60 without affecting Energy
	SurvivalLogic.ConsumeFood(s, Config.Survival)
	SurvivalLogic.ResolveDayBoundary(s, Config.Survival)
	assertEq(s.MaxStamina, 60, "dehydration caps MaxStamina to 60")
	SurvivalLogic.StepStamina(s, 10.0, false, Config.Stamina)
	assertEq(s.Stamina, 60, "stamina recovery respects dehydrated MaxStamina cap")
end)

runTest("0.7.0 correctness: auto-ration skips away/offline survivors and overdue HP penalty never heals injured humans", function()
	local sh = ShelterLogic.New(Config)
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
	local reg = SurvivorRegistry.New()
	local exp = ExpeditionLogic.New(Config, 4242)
	local m = MatchStateLogic.New(Config, true, "SevenDay")
	MatchStateLogic.SetPhase(m, "Day", Config)

	local h1 = SurvivorRegistry.EnsureHumanSurvivor(reg, 101, "Host", Config, 1)
	local _, comp = SurvivorRegistry.LockMatchComposition(reg, 1, Config)

	InventoryLogic.TryPickupWorldItem(inv, "101", "f1", "canned_beans", 2, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "101", "w1", "water_bottle", 2, ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "101", "base_storage", ItemCatalog)

	-- Host departs on expedition -> AutoRation must feed ONLY Companion at Home (not Host away!)
	ExpeditionLogic.DepartHuman(exp, reg, h1.SurvivorId, 1, Config)
	local autoSum = SurvivorRegistry.RunAutoRation(reg, InventoryLogic, inv, ShelterLogic, sh, ItemCatalog, Config, m)
	assertEq(autoSum.FedCount, 1, "only Home companion fed")
	assertEq(autoSum.WateredCount, 1, "only Home companion watered")
	assertEq(#autoSum.SkippedAwayOrOfflineNames, 1, "away human skipped cleanly")
	assertEq((comp :: any).Survival.FoodConsumedToday, 1, "companion ate")
	assertEq(h1.Survival.FoodConsumedToday, 0, "away human did not eat from shelter container")

	-- Overdue return on an already critically injured human (HP = 5) must NEVER heal to 10!
	h1.Survival.Health = 5
	ExpeditionLogic.ResolveOverdueHumansAtDawn(exp, reg, 2, Config)
	assertEq(h1.Survival.Health, 5, "overdue HP penalty never heals an injured survivor (<10 HP)")
	assertEq(h1.Team, "Home", "overdue human returned to Home")
end)

-- 14. Version 0.7.1 Survival Experience Rework Acceptance & Failure-Case Tests
runTest("0.7.1 Centralized base_storage & safe overflow policy on Day 0 / expedition return transfer", function()
	local inv = InventoryLogic.New(Config.BackpackCapacity, {
		{ Id = "base_storage", DisplayName = "Base Storage", RoomId = "storage_room", Capacity = 2, AllowedCategories = nil },
	})
	InventoryLogic.TryPickupWorldItem(inv, "p1", "pk1", "canned_beans", 1, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "p1", "pk2", "water_bottle", 1, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "p1", "pk3", "toolbox", 1, ItemCatalog) -- 3rd slot overflows 2-slot base_storage

	local res = InventoryLogic.TransferAllBackpackToBaseWithOverflow(inv, "p1", "base_storage", ItemCatalog)
	assertEq(res.TransferredStacks, 2, "2 stacks transferred to base_storage")
	assertEq(res.OverflowStacks, 1, "1 overflow stack kept safely in backpack")
	assertEq(InventoryLogic.GetContainerUsedSlots(inv, "base_storage", ItemCatalog), 2, "base_storage full at 2/2")
	assertEq(InventoryLogic.GetBackpackUsedSlots(inv, "p1", ItemCatalog), 1, "toolbox safely preserved in backpack (no loss)")
end)

runTest("0.7.1 Two-person Food/Water items allocate across 2 survivors and preserve unused portions", function()
	local sh = ShelterLogic.New(Config)
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
	local reg = SurvivorRegistry.New()
	local ration = RationLogic.New()
	local m = MatchStateLogic.New(Config, true, "ThreeDay")
	MatchStateLogic.SetPhase(m, "DawnRation", Config)
	ShelterLogic.AssignHostIfNeeded(sh, { "101" })

	local h1 = SurvivorRegistry.EnsureHumanSurvivor(reg, 101, "Host", Config, 1)
	local _, comp = SurvivorRegistry.LockMatchComposition(reg, 1, Config)

	-- Exactly 1 canned_beans (2F) and 1 water_bottle (2W) feed BOTH survivors!
	InventoryLogic.TryPickupWorldItem(inv, "101", "cb1", "canned_beans", 1, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "101", "wb1", "water_bottle", 1, ItemCatalog)
	InventoryLogic.TransferAllBackpackToBaseWithOverflow(inv, "101", "base_storage", ItemCatalog)

	local ovBefore = InventoryLogic.GetShelterOverview(inv, ItemCatalog)
	assertEq(ovBefore.TotalByCategory.Food, 2, "1 canned_beans = 2 Food portions")
	assertEq(ovBefore.TotalByCategory.Water, 2, "1 water_bottle = 2 Water portions")

	RationLogic.BeginSession(ration, 1, reg, InventoryLogic, inv, ShelterLogic, sh, ItemCatalog, m)
	-- Assign Food to both (2F), Water to Host only (1W -> 1W unused must be preserved!)
	RationLogic.UpdateDraft(ration, "101", h1.SurvivorId, "Food", true, ShelterLogic, sh, reg)
	RationLogic.UpdateDraft(ration, "101", (comp :: any).SurvivorId, "Food", true, ShelterLogic, sh, reg)
	RationLogic.UpdateDraft(ration, "101", h1.SurvivorId, "Water", true, ShelterLogic, sh, reg)
	RationLogic.UpdateDraft(ration, "101", (comp :: any).SurvivorId, "Water", false, ShelterLogic, sh, reg)

	local conf = RationLogic.ConfirmDistribution(ration, "101", false, SurvivorRegistry, reg, InventoryLogic, inv, ShelterLogic, sh, ItemCatalog, Config, m)
	assertEq(conf.Success, true, "dawn ration confirmed")
	assertEq(conf.FoodConsumed, 2, "consumed 2 Food portions from 1 can")
	assertEq(conf.WaterConsumed, 1, "consumed 1 Water portion from 1 bottle")

	local ovAfter = InventoryLogic.GetShelterOverview(inv, ItemCatalog)
	assertEq(ovAfter.TotalByCategory.Food, 0, "canned_beans fully consumed across 2 survivors")
	assertEq(ovAfter.TotalByCategory.Water, 1, "1 unused Water portion preserved on opened bottle")
	assertEq(h1.MaxEnergy, 4, "fed & hydrated Host has 4E")
	assertEq((comp :: any).MaxEnergy, 3, "thirsty Companion dropped to 3E immediately after Dawn Ration")
end)

runTest("0.7.1 Dawn Rationing authority, duplicate/insufficient/reserved guards, eligibility & timeout fallback", function()
	local sh = ShelterLogic.New(Config)
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
	local reg = SurvivorRegistry.New()
	local ration = RationLogic.New()
	local m = MatchStateLogic.New(Config, true, "ThreeDay")
	MatchStateLogic.SetPhase(m, "DawnRation", Config)
	ShelterLogic.AssignHostIfNeeded(sh, { "101", "202" })

	local h1 = SurvivorRegistry.EnsureHumanSurvivor(reg, 101, "Host", Config, 1)
	local h2 = SurvivorRegistry.EnsureHumanSurvivor(reg, 202, "Guest", Config, 1)
	SurvivorRegistry.LockMatchComposition(reg, 2, Config)

	-- 1 canned_beans (2F) RESERVED -> 0 available Food!
	InventoryLogic.TryPickupWorldItem(inv, "101", "cb1", "canned_beans", 1, ItemCatalog)
	InventoryLogic.TransferAllBackpackToBaseWithOverflow(inv, "101", "base_storage", ItemCatalog)
	InventoryLogic.ReserveResources(inv, "Locked Food", { { ItemId = "canned_beans", Quantity = 1, Reusable = false } }, ItemCatalog)

	RationLogic.BeginSession(ration, 1, reg, InventoryLogic, inv, ShelterLogic, sh, ItemCatalog, m)

	-- Non-host rejected from modifying or confirming
	assertEq(RationLogic.UpdateDraft(ration, "202", h2.SurvivorId, "Food", true, ShelterLogic, sh, reg), false, "non-host rejected from draft update")
	local nonHostConf = RationLogic.ConfirmDistribution(ration, "202", false, SurvivorRegistry, reg, InventoryLogic, inv, ShelterLogic, sh, ItemCatalog, Config, m)
	assertEq(nonHostConf.Success, false, "non-host rejected from confirm")

	-- Assigning reserved/insufficient food fails atomically
	RationLogic.UpdateDraft(ration, "101", h1.SurvivorId, "Food", true, ShelterLogic, sh, reg)
	local insuffConf = RationLogic.ConfirmDistribution(ration, "101", false, SurvivorRegistry, reg, InventoryLogic, inv, ShelterLogic, sh, ItemCatalog, Config, m)
	assertEq(insuffConf.Success, false, "insufficient/reserved food rejected atomically")

	-- 0.7.3.1 owner decision: a disconnected Home survivor can still be fed by the host
	SurvivorRegistry.MarkHumanDisconnected(reg, 202)
	assertEq((RationLogic.UpdateDraft(ration, "101", h2.SurvivorId, "Food", true, ShelterLogic, sh, reg)), true, "disconnected Home survivor stays eligible")
	RationLogic.UpdateDraft(ration, "101", h2.SurvivorId, "Food", false, ShelterLogic, sh, reg)

	-- Timeout fallback auto-confirms safely so match never stalls, and duplicate confirm is rejected
	local fbConf = RationLogic.ConfirmDistribution(ration, nil, true, SurvivorRegistry, reg, InventoryLogic, inv, ShelterLogic, sh, ItemCatalog, Config, m)
	assertEq(fbConf.Success, true, "timeout fallback auto-confirmed cleanly")
	local dupConf = RationLogic.ConfirmDistribution(ration, "101", false, SurvivorRegistry, reg, InventoryLogic, inv, ShelterLogic, sh, ItemCatalog, Config, m)
	assertEq(dupConf.Success, false, "duplicate confirmation rejected")
end)

runTest("0.7.1 Door & Window Interaction Foundation: openable exterior doors, locks, minigame lifecycle & sync", function()
	local dw = DoorWindowLogic.New()
	local m = MatchStateLogic.New(Config, true, "ThreeDay")
	MatchStateLogic.SetPhase(m, "Day", Config)

	-- Exterior doors start Closed & Unlocked -> immediate open allows free property access!
	assertEq(dw.Doors.front_door.LockState, "Unlocked", "front_door starts unlocked")
	local openOk = DoorWindowLogic.ToggleDoorOpen(dw, "front_door")
	assertEq(openOk, true, "front_door opens immediately")
	assertEq(dw.Doors.front_door.OpenState, "Open", "front_door is Open")

	-- Locking minigame Start -> Cancel leaves door clean; Start -> Complete locks door & blocks opening
	assertEq(DoorWindowLogic.StartInteraction(dw, "p1", "Door", "front_door", "Lock", 1, m), true, "p1 starts locking front_door")
	assertEq(DoorWindowLogic.StartInteraction(dw, "p2", "Door", "front_door", "Lock", 1.5, m), false, "p2 blocked while p1 is locking")
	assertEq(DoorWindowLogic.CancelInteraction(dw, "p1", "Door", "front_door", m), true, "p1 cancels lock interaction")
	assertEq(dw.Doors.front_door.LockState, "Unlocked", "door stays unlocked on cancel")

	assertEq(DoorWindowLogic.StartInteraction(dw, "p1", "Door", "front_door", "Lock", 2, m), true, "p1 restarts lock")
	assertEq(DoorWindowLogic.CompleteInteraction(dw, "p1", "Door", "front_door", 4, 1.2, m), true, "p1 completes lock")
	assertEq(dw.Doors.front_door.LockState, "Locked", "front_door is Locked")
	assertEq(DoorWindowLogic.ToggleDoorOpen(dw, "front_door", m), false, "locked front_door cannot be opened")
end)

runTest("0.7.1 Movement speeds, room camera metadata, and full 3-day Dawn Ration survival match", function()
	assertEq(Config.Stamina.WalkSpeed, 14, "0.7.2 WalkSpeed = 14")
	assertEq(Config.Stamina.SprintSpeed, 19, "0.7.2 SprintSpeed = 19")
	assertTrue(Config.Shelter.PropertyBounds ~= nil and #Config.Shelter.PropertyBounds.Zones >= 3, "property bounds & zones configured")
	for _, rSpec in ipairs(Config.Shelter.Rooms) do
		assertTrue(rSpec.Bounds ~= nil, "room " .. rSpec.Id .. " has world Bounds for upgrade camera")
	end

	-- End-to-end 3-day Dawn Rationing match (Solo: 1H + 1NPC = 2 survivors, needs 6F/6W = 3 cans + 3 bottles!)
	local sh = ShelterLogic.New(Config)
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
	local reg = SurvivorRegistry.New()
	local ration = RationLogic.New()
	local m = MatchStateLogic.New(Config, true, "ThreeDay")
	ShelterLogic.AssignHostIfNeeded(sh, { "101" })
	SurvivorRegistry.EnsureHumanSurvivor(reg, 101, "Host", Config, 0)

	InventoryLogic.TryPickupWorldItem(inv, "101", "f1", "canned_beans", 3, ItemCatalog) -- 6F
	InventoryLogic.TryPickupWorldItem(inv, "101", "w1", "water_bottle", 3, ItemCatalog) -- 6W

	-- Day 0 -> Dawn Day 1
	local e1 = MatchStateLogic.Step(m, 30, Config)
	assertEq(e1.PhaseChangedTo, "DawnRation", "entered Day 1 DawnRation")
	SurvivorRegistry.LockMatchComposition(reg, 1, Config)
	InventoryLogic.TransferAllBackpackToBaseWithOverflow(inv, "101", "base_storage", ItemCatalog)

	for day = 1, 3 do
		RationLogic.BeginSession(ration, day, reg, InventoryLogic, inv, ShelterLogic, sh, ItemCatalog, m)
		local cRes = RationLogic.ConfirmDistribution(ration, "101", false, SurvivorRegistry, reg, InventoryLogic, inv, ShelterLogic, sh, ItemCatalog, Config, m)
		assertEq(cRes.Success, true, "Day " .. tostring(day) .. " Dawn Ration confirmed")
		MatchStateLogic.CompleteDawnRation(m, Config)
		MatchStateLogic.Step(m, 40, Config) -- Sunset
		MatchStateLogic.Step(m, 20, Config) -- Night
		local nightEnd = MatchStateLogic.Step(m, 10, Config)
		if day < 3 then
			assertEq(nightEnd.DawnRationStarted, true, "Day " .. tostring(day + 1) .. " DawnRation started")
		else
			assertEq(nightEnd.MatchEnded, "Victory", "Legitimate 3-day Victory after Dawn Rationing!")
		end
	end
	assertEq(InventoryLogic.GetShelterOverview(inv, ItemCatalog).TotalByCategory.Food, 0, "exact 6F consumed over 3 days")
	assertEq(InventoryLogic.GetShelterOverview(inv, ItemCatalog).TotalByCategory.Water, 0, "exact 6W consumed over 3 days")
end)

-- 15. 0.7.3.1 Technical stabilization regressions (M1, J1-J4, C1-C8, S1-S5)
local WindowProtection = require("../src/shared/WindowProtection")
local fs = require("@lune/fs")

runTest("0.7.3.1 J4: one window protection evaluation (open/closed/locked/barricaded/damaged/unusable)", function()
	local win = { Id = "living_room_window", OpenState = "Open", LockState = "Unlocked", Condition = "Intact" }
	local defs: any = {}
	assertEq(WindowProtection.Evaluate(win, defs).Protection, "Exposed", "open = Exposed")
	win.OpenState = "Closed"
	assertEq(WindowProtection.Evaluate(win, defs).Protection, "Closed", "closed = Closed")
	assertEq(WindowProtection.IsSafeAtNight(win, defs), false, "closed alone is not night-safe")
	win.LockState = "Locked"
	assertEq(WindowProtection.Evaluate(win, defs).Protection, "Locked", "locked = Locked")
	assertEq(WindowProtection.IsSafeAtNight(win, defs), false, "lock alone is not night-safe")
	defs["window_barricade:living_room_window"] = { Level = 1, Condition = "Damaged" }
	assertEq(WindowProtection.IsSafeAtNight(win, defs), true, "damaged barricade still protects")
	defs["window_barricade:living_room_window"].Condition = "Unusable"
	assertEq(WindowProtection.IsSafeAtNight(win, defs), false, "unusable barricade does not protect")
	-- Room exposure and the window payload use the same answer
	local sh = ShelterLogic.New(Config)
	local m = MatchStateLogic.New(Config, true)
	MatchStateLogic.SetPhase(m, "Night", Config)
	sh.Defenses["window_barricade:living_room_window"] = { Id = "x", DefenseKind = "window_barricade", TargetId = "living_room_window", Level = 1, Condition = "Damaged" }
	assertEq(ShelterLogic.IsRoomExposed(sh, "living_room", m), false, "room exposure agrees with WindowProtection")
	local payload = DoorWindowLogic.BuildPayload(DoorWindowLogic.New(), m, sh, MatchStateLogic.WindowOrder)
	local found = false
	for _, w in payload.Windows do
		if w.Id == "living_room_window" then
			found = true
			assertEq(w.Protection, "Barricaded", "payload protection agrees")
			assertEq(w.IsSafeAtNight, true, "payload night safety agrees")
		end
	end
	assertTrue(found, "living_room_window in payload")
end)

runTest("0.7.3.1 J1-J3: E never opens a locked or barricaded window, F lock closes it, no free Cover state", function()
	local dw = DoorWindowLogic.New()
	local sh = ShelterLogic.New(Config)
	local m = MatchStateLogic.New(Config, true)
	MatchStateLogic.SetPhase(m, "Day", Config)
	local win = m.Windows.living_room_window
	assertEq(win.OpenState, "Open", "living room window starts open")
	-- F on an open window: Lock closes and locks it
	local okS, _, token = DoorWindowLogic.StartInteraction(dw, "p1", "Window", "living_room_window", "Lock", 10, m)
	assertEq(okS, true, "start lock")
	assertEq(DoorWindowLogic.CompleteInteraction(dw, "p1", "Window", "living_room_window", 11.5, Config.DoorWindow.LockDurationSeconds, m, token), true, "complete lock")
	assertEq(win.OpenState, "Closed", "locking closes the window")
	assertEq(win.LockState, "Locked", "window locked")
	-- E on a locked window is refused, state unchanged
	assertEq(DoorWindowLogic.ToggleWindowOpen(m, sh, "living_room_window"), false, "E cannot open a locked window")
	assertEq(win.OpenState, "Closed", "still closed")
	-- Unlock, then a barricade also blocks opening
	local _, _, t2 = DoorWindowLogic.StartInteraction(dw, "p1", "Window", "living_room_window", "Unlock", 20, m)
	assertEq(DoorWindowLogic.CompleteInteraction(dw, "p1", "Window", "living_room_window", 22, Config.DoorWindow.LockDurationSeconds, m, t2), true, "unlock")
	sh.Defenses["window_barricade:living_room_window"] = { Id = "x", DefenseKind = "window_barricade", TargetId = "living_room_window", Level = 1, Condition = "Intact" }
	assertEq(DoorWindowLogic.ToggleWindowOpen(m, sh, "living_room_window"), false, "E cannot open a barricaded window")
	sh.Defenses["window_barricade:living_room_window"] = nil
	assertEq(DoorWindowLogic.ToggleWindowOpen(m, sh, "living_room_window"), true, "E opens an unlocked unbarricaded window")
	-- The only lock actions are Lock/Unlock; the old free Cover/Uncover path is gone
	assertEq(DoorWindowLogic.StartInteraction(dw, "p1", "Window", "living_room_window", "Cover" :: any, 30, m), false, "Cover action rejected")
	assertEq(MatchStateLogic.InteractWindow, nil, "MatchStateLogic.InteractWindow removed")
	for _, st in Config.WindowStates do
		assertTrue(st ~= "Covered", "no Covered window state in Config")
	end
	-- Day 0 blocks window interaction
	MatchStateLogic.SetPhase(m, "DayZero", Config)
	assertEq(DoorWindowLogic.ToggleWindowOpen(m, sh, "living_room_window"), false, "windows locked out on Day 0")
end)

runTest("0.7.3.1 C6: lock lifecycle rejects early, foreign, stale-token and repeated completions; stale expiry", function()
	local dw = DoorWindowLogic.New()
	local m = MatchStateLogic.New(Config, true)
	MatchStateLogic.SetPhase(m, "Day", Config)
	local ok, _, token = DoorWindowLogic.StartInteraction(dw, "p1", "Door", "front_door", "Lock", 100, m)
	assertEq(ok, true, "start")
	assertEq(DoorWindowLogic.CompleteInteraction(dw, "p1", "Door", "front_door", 100.2, 1.2, m, token), false, "too early rejected")
	assertEq(DoorWindowLogic.CompleteInteraction(dw, "p2", "Door", "front_door", 105, 1.2, m, token), false, "other player rejected")
	assertEq(DoorWindowLogic.CompleteInteraction(dw, "p1", "Door", "front_door", 105, 1.2, m, (token :: number) + 99), false, "wrong token rejected")
	assertEq(dw.Doors.front_door.LockState, "Unlocked", "nothing committed yet")
	assertEq(DoorWindowLogic.CompleteInteraction(dw, "p1", "Door", "front_door", 105, 1.2, m, token), true, "valid completion")
	assertEq(DoorWindowLogic.CompleteInteraction(dw, "p1", "Door", "front_door", 106, 1.2, m, token), false, "repeat completion rejected")
	-- Stale interaction from a vanished client is expired and frees the target
	DoorWindowLogic.StartInteraction(dw, "p3", "Window", "bedroom_window", "Lock", 200, m)
	assertEq(DoorWindowLogic.ExpireStale(dw, m, 210, Config.DoorWindow.MaxInteractionAgeSeconds), 0, "not stale yet")
	assertEq(DoorWindowLogic.ExpireStale(dw, m, 230, Config.DoorWindow.MaxInteractionAgeSeconds), 1, "stale interaction expired")
	assertEq(m.Windows.bedroom_window.ActiveInteraction, nil, "window freed")
	assertEq(m.Windows.bedroom_window.LockState, "Unlocked", "expired lock never commits")
end)

runTest("0.7.3.1 Barricade is construction only: unknown targets rejected, completion closes window, host removal without refund", function()
	local sh = ShelterLogic.New(Config)
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
	local reg = SurvivorRegistry.New()
	local m = MatchStateLogic.New(Config, true)
	MatchStateLogic.SetPhase(m, "Day", Config)
	ShelterLogic.AssignHostIfNeeded(sh, { "101", "202" })
	local human = SurvivorRegistry.EnsureHumanSurvivor(reg, 101, "Host", Config, 1)
	InventoryLogic.TryPickupWorldItem(inv, "101", "w1", "wood_planks", 2, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "101", "n1", "nails_box", 2, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "101", "hm1", "hammer", 1, ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "101", "base_storage", ItemCatalog)

	assertEq((ShelterLogic.StartConstructionProject(sh, InventoryLogic, inv, "Defense", "not_a_window", "101", ItemCatalog, Config, m, "window_barricade")), false, "unknown window rejected")
	assertEq((ShelterLogic.StartConstructionProject(sh, InventoryLogic, inv, "Defense", "front_door", "101", ItemCatalog, Config, m, "window_barricade")), false, "door is not a window target")
	local woodBefore = InventoryLogic.GetShelterOverview(inv, ItemCatalog).TotalByCategory.Materials
	local ok, _, proj = ShelterLogic.StartConstructionProject(sh, InventoryLogic, inv, "Defense", "living_room_window", "101", ItemCatalog, Config, m, "window_barricade")
	assertEq(ok, true, "barricade project starts")
	assertEq(ShelterLogic.ContributeProjectLabor(sh, InventoryLogic, inv, (proj :: any).ProjectId, { human.SurvivorId }, nil, ItemCatalog, Config, m, SurvivorRegistry, reg), true, "barricade built")
	assertTrue(InventoryLogic.GetShelterOverview(inv, ItemCatalog).TotalByCategory.Materials < woodBefore, "real materials were consumed")
	assertEq(m.Windows.living_room_window.OpenState, "Closed", "completed barricade closes the window")
	assertEq(DoorWindowLogic.EvaluateWindow(m, sh, "living_room_window").Protection, "Barricaded", "window evaluates as barricaded")

	assertEq((ShelterLogic.RemoveDefense(sh, "window_barricade", "living_room_window", "202")), false, "non-host cannot remove")
	local materialsAfterBuild = InventoryLogic.GetShelterOverview(inv, ItemCatalog).TotalByCategory.Materials
	assertEq((ShelterLogic.RemoveDefense(sh, "window_barricade", "living_room_window", "101")), true, "host removes barricade")
	assertEq(sh.Defenses["window_barricade:living_room_window"], nil, "defense gone")
	assertEq(InventoryLogic.GetShelterOverview(inv, ItemCatalog).TotalByCategory.Materials, materialsAfterBuild, "removal refunds nothing (pending design approval)")
	assertEq(DoorWindowLogic.EvaluateWindow(m, sh, "living_room_window").Protection, "Closed", "window back to Closed")
end)

runTest("0.7.3.1 C1/C5: property bounds cover all floors horizontally; drop needs a real floor below", function()
	local o = Config.World.ShelterOrigin
	assertEq(ShelterLogic.IsPositionInsideProperty({ X = o.X, Y = o.Y - 12, Z = o.Z }, Config), true, "basement is inside")
	assertEq(ShelterLogic.IsPositionInsideProperty({ X = o.X + 10, Y = o.Y + 14, Z = o.Z - 5 }, Config), true, "upper floor is inside")
	assertEq(ShelterLogic.IsPositionInsideProperty({ X = o.X, Y = o.Y, Z = o.Z + 78 }, Config), true, "expedition gate edge is inside")
	assertEq(ShelterLogic.IsPositionInsideProperty({ X = o.X, Y = o.Y, Z = o.Z + 200 }, Config), false, "the city is outside")
	assertEq(ShelterLogic.IsPositionInsideProperty({ X = o.X + 300, Y = o.Y, Z = o.Z }, Config), false, "far side is outside")

	local clear = function() return true end
	local wall = function() return false end
	-- Upper floor at Y=14 (floor top 13.9): item lands on that floor, not the ground floor
	local x, y, z = InventoryLogic.ComputeDropPosition({ X = 0, Y = 17, Z = 0 }, { X = 0, Z = 1 }, 3, 3, 14, clear, function(_, fromY, _, len)
		if fromY >= 13.9 and fromY - len <= 13.9 then return 13.9 end
		return nil
	end)
	assertEq(z, 3, "dropped in front of the player")
	assertTrue(y ~= nil and math.abs((y :: number) - 14.5) < 1e-6, "dropped on the upper floor")
	-- Basement (floor top -11.9)
	local _, by = InventoryLogic.ComputeDropPosition({ X = 0, Y = -9, Z = 0 }, { X = 1, Z = 0 }, 3, 3, 14, clear, function() return -11.9 end)
	assertTrue(by ~= nil and math.abs((by :: number) + 11.3) < 1e-6, "dropped on the basement floor")
	-- Wall in front: falls back to the player's own position
	local wx, _, wz = InventoryLogic.ComputeDropPosition({ X = 5, Y = 3, Z = 5 }, { X = 1, Z = 0 }, 3, 3, 14, wall, function() return 0.1 end)
	assertEq(wx, 5, "blocked path falls back to feet x")
	assertEq(wz, 5, "blocked path falls back to feet z")
	-- No floor anywhere: nil, so the server keeps the item in the backpack
	local nx = InventoryLogic.ComputeDropPosition({ X = 0, Y = 3, Z = 0 }, { X = 1, Z = 0 }, 3, 3, 14, clear, function() return nil end)
	assertEq(nx, nil, "no floor => no drop")
end)

runTest("0.7.3.1 C4/C7/S4: dawn returns only overdue ids; players direct only themselves; composition counts Day-0 humans", function()
	local reg = SurvivorRegistry.New()
	local exp = ExpeditionLogic.New(Config, 7)
	local h1 = SurvivorRegistry.EnsureHumanSurvivor(reg, 101, "Host", Config, 1)
	local h2 = SurvivorRegistry.EnsureHumanSurvivor(reg, 202, "Guest", Config, 1)
	local h3 = SurvivorRegistry.EnsureHumanSurvivor(reg, 303, "Late", Config, 1)
	assertEq(SurvivorRegistry.GetHumanParticipantCount(reg), 3, "three Day-0 humans counted")
	assertEq((ExpeditionLogic.DepartHuman(exp, reg, h2.SurvivorId, 2, Config)), true, "h2 departs day 2")
	assertEq((ExpeditionLogic.DepartHuman(exp, reg, h3.SurvivorId, 1, Config)), true, "h3 departs day 1")
	SurvivorRegistry.MarkHumanDisconnected(reg, 303)
	assertEq(SurvivorRegistry.GetHumanParticipantCount(reg), 3, "a disconnected Day-0 human still counts for composition")
	local _, returned = ExpeditionLogic.ResolveOverdueHumansAtDawn(exp, reg, 1 + (Config.Expedition.MaxDaysAwayForHuman or 1), Config)
	assertEq(#returned, 1, "only one participant is overdue")
	assertEq(returned[1], h3.SurvivorId, "the overdue participant is the one returned")
	assertTrue(h2.Team ~= "Home", "on-time participant stays away")
	assertEq(h1.Team, "Home", "home survivor untouched")

	assertEq((SurvivorRegistry.CanDirectSurvivor(reg, 101, h1.SurvivorId, true)), true, "player directs own survivor")
	assertEq((SurvivorRegistry.CanDirectSurvivor(reg, 101, h3.SurvivorId, true)), false, "host cannot direct another human")
	assertEq((SurvivorRegistry.CanDirectSurvivor(reg, 202, h2.SurvivorId, false)), false, "away survivor gets no shelter assignment")
	local reg2 = SurvivorRegistry.New()
	SurvivorRegistry.EnsureHumanSurvivor(reg2, 101, "Host", Config, 1)
	local _, comp = SurvivorRegistry.LockMatchComposition(reg2, 1, Config)
	assertTrue(comp ~= nil, "solo companion created")
	assertEq((SurvivorRegistry.CanDirectSurvivor(reg2, 202, (comp :: any).SurvivorId, false)), false, "non-host cannot direct NPC")
	assertEq((SurvivorRegistry.CanDirectSurvivor(reg2, 101, (comp :: any).SurvivorId, true)), true, "host directs NPC")
end)

runTest("0.7.3.1 S2/S3: unservable ration portions are reported; barter payments are whole single-portion items", function()
	local sh = ShelterLogic.New(Config)
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
	local reg = SurvivorRegistry.New()
	local ration = RationLogic.New()
	local m = MatchStateLogic.New(Config, true, "ThreeDay")
	MatchStateLogic.SetPhase(m, "DawnRation", Config)
	ShelterLogic.AssignHostIfNeeded(sh, { "101" })
	local h1 = SurvivorRegistry.EnsureHumanSurvivor(reg, 101, "Host", Config, 1)
	SurvivorRegistry.LockMatchComposition(reg, 1, Config)
	InventoryLogic.TryPickupWorldItem(inv, "101", "cb1", "canned_beans", 1, ItemCatalog)
	InventoryLogic.TransferAllBackpackToBaseWithOverflow(inv, "101", "base_storage", ItemCatalog)
	RationLogic.BeginSession(ration, 1, reg, InventoryLogic, inv, ShelterLogic, sh, ItemCatalog, m)
	for _, sid in reg.SurvivorOrder do
		RationLogic.UpdateDraft(ration, "101", sid, "Food", false, ShelterLogic, sh, reg)
		RationLogic.UpdateDraft(ration, "101", sid, "Water", false, ShelterLogic, sh, reg)
	end
	RationLogic.UpdateDraft(ration, "101", h1.SurvivorId, "Food", true, ShelterLogic, sh, reg)
	local failingInv = setmetatable({ ConsumeItemPortion = function() return false, "simulated" end }, { __index = InventoryLogic })
	local conf: any = RationLogic.ConfirmDistribution(ration, "101", false, SurvivorRegistry, reg, failingInv, inv, ShelterLogic, sh, ItemCatalog, Config, m)
	assertEq(conf.Success, true, "confirmation itself succeeds: " .. tostring(conf.Message))
	assertEq(conf.FoodConsumed, 0, "nothing served")
	assertTrue(conf.Failures ~= nil and #conf.Failures == 1, "the failed portion is reported")
	assertEq(conf.Failures[1].SurvivorId, h1.SurvivorId, "failure names the survivor")
	assertTrue(string.find(conf.Message or "", "Could not serve", 1, true) ~= nil, "message tells the host")

	-- S3 guard: a partially consumed item can only be used as payment if payment items have >1 portion.
	for _, offer in Config.Trading.Offers do
		local item = ItemCatalog.Get(offer.GiveItemId)
		assertTrue(item ~= nil, "payment item exists: " .. offer.GiveItemId)
		assertEq((item :: any).ResourceUnits, 1, "payment item is single-portion: " .. offer.GiveItemId)
		assertEq((item :: any).Consumption, nil, "payment item is not consumable: " .. offer.GiveItemId)
	end
end)

runTest("0.7.3.1 M1/C8 static guards: no native prompt activation, no obsolete container ids", function()
	local server = fs.readFile("src/server/GameManager.server.luau")
	local client = fs.readFile("src/client/HUDController.client.luau")
	assertEq(string.find(server, ".Triggered:Connect", 1, true), nil, "server never listens to native ProximityPrompt.Triggered")
	assertTrue(string.find(server, "RequestWorldInteraction", 1, true) ~= nil, "server has the validated interaction remote")
	assertEq(string.find(client, "InputHoldBegin", 1, true), nil, "client never fires native prompt input")
	assertTrue(string.find(client, "RequestWorldInteraction", 1, true) ~= nil, "client routes E/F through the server remote")
	assertEq(string.find(client, "MouseButton1", 1, true), nil, "HUD binds no mouse button to world interaction")
	for _, path in { "src/shared/ExpeditionLogic.luau", "src/shared/TradeLogic.luau" } do
		local src = fs.readFile(path)
		for _, old in { "food_cabinet", "pantry_shelves", "water_container", "basement_water_tank", "garage_rack", "general_crate" } do
			assertEq(string.find(src, old, 1, true), nil, path .. " has no obsolete container id " .. old)
		end
	end
end)

runTest("0.7.3.1 C3: suburb loot table uses only catalog items", function()
	local LootTables = require("../src/shared/LootTables")
	assertTrue(#LootTables.AbandonedSuburb > 0, "suburb loot table is not empty")
	for i, entry in LootTables.AbandonedSuburb do
		assertTrue(ItemCatalog.Get(entry.ItemId) ~= nil, "suburb loot entry " .. i .. " is a catalog item: " .. tostring(entry.ItemId))
		assertTrue(type(entry.Offset.X) == "number" and type(entry.Offset.Y) == "number" and type(entry.Offset.Z) == "number", "entry " .. i .. " has an offset")
	end
end)

runTest("0.7.3.1 final: composition lock refuses new survivors after Day 0; participants reconnect with their state", function()
	local reg = SurvivorRegistry.New()
	local a = SurvivorRegistry.EnsureHumanSurvivor(reg, 101, "A", Config, 0) :: any
	SurvivorRegistry.EnsureHumanSurvivor(reg, 202, "B", Config, 0)
	assertEq((SurvivorRegistry.CheckMatchAdmission(reg, 303)), true, "joining during Day 0 is allowed")
	SurvivorRegistry.LockMatchComposition(reg, 2, Config)
	assertEq((SurvivorRegistry.CheckMatchAdmission(reg, 303)), false, "new player is refused after the match starts")
	assertEq(SurvivorRegistry.EnsureHumanSurvivor(reg, 303, "Late", Config, 2), nil, "late arrival gets no survivor")
	assertEq(SurvivorRegistry.Get(reg, SurvivorRegistry.MakeHumanId(303)), nil, "no record was created")
	assertEq(SurvivorRegistry.GetHumanParticipantCount(reg), 2, "participant count unchanged")

	-- A participant who disconnects and reconnects keeps their state (no fresh Energy or healing)
	a.RemainingEnergy = 1
	a.Survival.Health = 40
	a.Survival.ConsecutiveMissedFoodDays = 1
	SurvivorRegistry.MarkHumanDisconnected(reg, 101)
	assertEq((SurvivorRegistry.CheckMatchAdmission(reg, 101)), true, "original participant may reconnect")
	local back = SurvivorRegistry.EnsureHumanSurvivor(reg, 101, "A", Config, 3) :: any
	assertEq(back, a, "same record returned on reconnect")
	assertEq(back.IsPresent, true, "present again")
	assertEq(back.RemainingEnergy, 1, "Energy not refilled by reconnecting")
	assertEq(back.Survival.Health, 40, "health not reset by reconnecting")
	assertEq(back.Survival.ConsecutiveMissedFoodDays, 1, "deprivation not reset by reconnecting")

	SurvivorRegistry.Reset(reg, Config)
	assertEq((SurvivorRegistry.CheckMatchAdmission(reg, 303)), true, "a restarted match accepts new players again")
end)

runTest("0.7.3.1 final: disconnected Home survivors can be fed but cannot work, and still face dusk consequences", function()
	local reg = SurvivorRegistry.New()
	local h = SurvivorRegistry.EnsureHumanSurvivor(reg, 101, "Host", Config, 0) :: any
	local off = SurvivorRegistry.EnsureHumanSurvivor(reg, 202, "Offline", Config, 0) :: any
	local away = SurvivorRegistry.EnsureHumanSurvivor(reg, 303, "Away", Config, 0) :: any
	SurvivorRegistry.LockMatchComposition(reg, 3, Config)
	SurvivorRegistry.MarkHumanDisconnected(reg, 202)
	away.Team = "Expedition"

	local okOff, reasonOff = RationLogic.GetEligibility(off)
	assertEq(okOff, true, "disconnected Home survivor is eligible for rations")
	assertEq(reasonOff, "Eligible (offline)", "host sees that the survivor is offline")
	assertEq((RationLogic.GetEligibility(away)), false, "survivor on expedition is not eligible")
	assertEq((RationLogic.GetEligibility(h)), true, "connected Home survivor is eligible")

	assertEq((SurvivorRegistry.CanSpendEnergy(reg, { off.SurvivorId }, 1, "Home")), false, "disconnected survivor cannot spend Energy")
	assertEq((SurvivorRegistry.SetAssignment(reg, off.SurvivorId, "ShelterMaintenance")), false, "disconnected survivor cannot be assigned")

	-- Dusk consequences still apply while offline
	local missedBefore = off.Survival.ConsecutiveMissedFoodDays
	SurvivorRegistry.ResolveDailyBoundary(reg, Config)
	assertEq(off.Survival.ConsecutiveMissedFoodDays, missedBefore + 1, "an unfed offline survivor still misses a day")
end)

runTest("0.7.3.1 final: door reinforcement only on physical doors; voluntary labor still works; version", function()
	assertEq(Config.Version, "0.7.4a", "Config.Version updated")
	assertEq(ShelterLogic.IsPhysicalDoor(Config, "front_door"), true, "front door is physical")
	assertEq(ShelterLogic.IsPhysicalDoor(Config, "pantry_door"), false, "pantry door has no rig")

	local sh = ShelterLogic.New(Config)
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
	local reg = SurvivorRegistry.New()
	local m = MatchStateLogic.New(Config, true)
	MatchStateLogic.SetPhase(m, "Day", Config)
	ShelterLogic.AssignHostIfNeeded(sh, { "101", "202" })
	SurvivorRegistry.EnsureHumanSurvivor(reg, 101, "Host", Config, 1)
	local helper = SurvivorRegistry.EnsureHumanSurvivor(reg, 202, "Helper", Config, 1) :: any
	InventoryLogic.TryPickupWorldItem(inv, "101", "w1", "wood_planks", 2, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "101", "m1", "metal_scrap", 2, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "101", "hm1", "hammer", 1, ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "101", "base_storage", ItemCatalog)

	local okRoom, msgRoom = ShelterLogic.StartConstructionProject(sh, InventoryLogic, inv, "Defense", "pantry_door", "101", ItemCatalog, Config, m, "door_reinforcement")
	assertEq(okRoom, false, "room door without a physical door cannot be reinforced")
	assertTrue(string.find(msgRoom, "no physical door", 1, true) ~= nil, "message explains why")

	local ok, _, proj = ShelterLogic.StartConstructionProject(sh, InventoryLogic, inv, "Defense", "front_door", "101", ItemCatalog, Config, m, "door_reinforcement")
	assertEq(ok, true, "front door reinforcement starts (host)")
	-- A non-host player volunteers their own labor on the host's project
	local energyBefore = helper.RemainingEnergy
	assertEq((ShelterLogic.ContributeProjectLabor(sh, InventoryLogic, inv, (proj :: any).ProjectId, { helper.SurvivorId }, 1, ItemCatalog, Config, m, SurvivorRegistry, reg)), true, "volunteer contribution accepted")
	assertEq(helper.RemainingEnergy, energyBefore - 1, "the volunteer spent their own Energy")
	-- ...but only the survivor's own player may direct them
	assertEq((SurvivorRegistry.CanDirectSurvivor(reg, 101, helper.SurvivorId, true)), false, "host cannot direct another human's labor")
	assertEq((SurvivorRegistry.CanDirectSurvivor(reg, 202, helper.SurvivorId, false)), true, "a player directs their own labor")
end)

runTest("0.7.3.1 lobby: admission refusal has a reason; offline Day 0 participants stay admitted", function()
	local reg = SurvivorRegistry.New()
	SurvivorRegistry.EnsureHumanSurvivor(reg, 101, "A", Config, 0)
	SurvivorRegistry.EnsureHumanSurvivor(reg, 202, "B", Config, 0)
	SurvivorRegistry.MarkHumanDisconnected(reg, 202) -- left during Day 0
	SurvivorRegistry.LockMatchComposition(reg, SurvivorRegistry.GetHumanParticipantCount(reg), Config)
	local ok, reason = SurvivorRegistry.CheckMatchAdmission(reg, 909)
	assertEq(ok, false, "outsider refused")
	assertTrue(type(reason) == "string" and string.find(reason :: string, "already started", 1, true) ~= nil, "refusal explains why")
	assertEq((SurvivorRegistry.CheckMatchAdmission(reg, 202)), true, "a Day 0 participant who left before the lock may still return")
	assertEq(reg.MatchMode, "Multiplayer", "the offline Day 0 participant still counts toward composition")
end)

runTest("0.7.3.1 reconnect: backpack, team, death and daily assignment survive a disconnect correctly", function()
	local reg = SurvivorRegistry.New()
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
	local a = SurvivorRegistry.EnsureHumanSurvivor(reg, 101, "A", Config, 0) :: any
	local b = SurvivorRegistry.EnsureHumanSurvivor(reg, 202, "B", Config, 0) :: any
	local c = SurvivorRegistry.EnsureHumanSurvivor(reg, 303, "C", Config, 0) :: any
	SurvivorRegistry.LockMatchComposition(reg, 3, Config)

	-- Backpack: the same entries come back (no loss, no re-collection)
	InventoryLogic.TryPickupWorldItem(inv, "101", "w1", "wood_planks", 2, ItemCatalog)
	local before = InventoryLogic.EnsurePlayer(inv, "101")
	local countBefore = #before.Entries
	SurvivorRegistry.MarkHumanDisconnected(reg, 101)
	assertEq(InventoryLogic.EnsurePlayer(inv, "101"), before, "same backpack after reconnect")
	assertEq(#before.Entries, countBefore, "backpack entries kept")

	-- Team: a survivor who disconnects on an expedition is still on it after reconnecting
	b.Team = "Expedition"
	SurvivorRegistry.MarkHumanDisconnected(reg, 202)
	assertEq(b.BehaviorState, "Unavailable", "offline survivor is unavailable")
	SurvivorRegistry.EnsureHumanSurvivor(reg, 202, "B", Config, 2)
	assertEq(b.Team, "Expedition", "team kept on reconnect")

	-- Death: dying while offline is not undone by reconnecting
	SurvivorRegistry.MarkHumanDisconnected(reg, 303)
	c.Survival.IsAlive = false
	c.Survival.Health = 0
	c.BehaviorState = "Dead"
	local back = SurvivorRegistry.EnsureHumanSurvivor(reg, 303, "C", Config, 3) :: any
	assertEq(back.Survival.IsAlive, false, "still dead after reconnect")
	assertEq(back.BehaviorState, "Dead", "behaviour stays Dead")

	-- Daily assignment: an offline survivor's assignment ends at dawn like everyone else's
	local back1 = SurvivorRegistry.EnsureHumanSurvivor(reg, 101, "A", Config, 1) :: any
	assertEq((SurvivorRegistry.SetAssignment(reg, back1.SurvivorId, "ShelterMaintenance")), true, "assigned while connected")
	SurvivorRegistry.MarkHumanDisconnected(reg, 101)
	SurvivorRegistry.RenewDailyEnergyAtDawn(reg, 2, Config)
	assertEq(a.Assignment, "Idle", "stale daily assignment cleared while offline")
	assertEq(a.BehaviorState, "Unavailable", "still unavailable until reconnect")
	assertEq(a.RemainingEnergy, a.MaxEnergy, "dawn Energy renewal is the same as for connected survivors")
	SurvivorRegistry.EnsureHumanSurvivor(reg, 101, "A", Config, 2)
	assertEq(a.BehaviorState, "Idle", "reconnects idle, as a connected survivor would be")
end)

runTest("0.7.3.1 labor: invalid crew selections are refused, never substituted", function()
	local reg = SurvivorRegistry.New()
	SurvivorRegistry.EnsureHumanSurvivor(reg, 101, "Host", Config, 0)
	local p2 = SurvivorRegistry.EnsureHumanSurvivor(reg, 202, "P2", Config, 0) :: any
	SurvivorRegistry.EnsureHumanSurvivor(reg, 303, "Off", Config, 0)
	SurvivorRegistry.LockMatchComposition(reg, 1, Config) -- Solo mode adds an NPC companion
	local npcId
	for id, rec in reg.Survivors do
		if rec.SurvivorType == "NPC" then npcId = id end
	end
	assertTrue(npcId ~= nil, "companion exists")
	SurvivorRegistry.MarkHumanDisconnected(reg, 303)
	local host, me = 101, SurvivorRegistry.MakeHumanId(101)

	local ids = SurvivorRegistry.ValidateLaborContributors(reg, host, true, nil)
	assertEq(ids and ids[1], me, "no selection means own labor")
	ids = SurvivorRegistry.ValidateLaborContributors(reg, host, true, { me, npcId })
	assertEq(ids and #ids, 2, "host may add a Home NPC")

	local bad, err = SurvivorRegistry.ValidateLaborContributors(reg, host, true, { SurvivorRegistry.MakeHumanId(303) })
	assertEq(bad, nil, "offline survivor refused")
	assertTrue(err ~= nil and string.find(err, "offline", 1, true) ~= nil, "reason names the offline survivor")
	bad = SurvivorRegistry.ValidateLaborContributors(reg, host, true, { me, p2.SurvivorId })
	assertEq(bad, nil, "another player's survivor refused, even next to a valid one")
	bad = SurvivorRegistry.ValidateLaborContributors(reg, 202, false, { npcId })
	assertEq(bad, nil, "non-host cannot add an NPC")
	bad = SurvivorRegistry.ValidateLaborContributors(reg, host, true, { "ghost" })
	assertEq(bad, nil, "unknown id refused")
	bad = SurvivorRegistry.ValidateLaborContributors(reg, host, true, "x")
	assertEq(bad, nil, "malformed selection refused")
	local own = SurvivorRegistry.ValidateLaborContributors(reg, 202, false, { p2.SurvivorId })
	assertEq(own and own[1], p2.SurvivorId, "a non-host may still volunteer their own labor")
end)

-- 16. 0.7.4a Owner asset infrastructure (registry, shelf layout, map markers, input guards)
local OwnerManifest = require("../src/shared/Assets/OwnerAssetManifest")
local AssetRegistry = require("../src/shared/Assets/AssetRegistry")
local AssetFit = require("../src/shared/Assets/AssetFit")

runTest("0.7.4a registry: all 55 owner models registered once, mappings point at real items", function()
	assertEq(#OwnerManifest, 55, "manifest lists the 55 FBX of batches A01-A06")
	local batches = {}
	for _, a in ipairs(OwnerManifest) do
		assertTrue(AssetRegistry.Get(a.Name) ~= nil, "registered: " .. a.Name)
		assertTrue(fs.isFile(a.Source), "source FBX kept in the repository: " .. a.Source)
		assertTrue(a.SizeM.X > 0 and a.SizeM.Y > 0 and a.SizeM.Z > 0, "measured size: " .. a.Name)
		batches[a.Batch] = (batches[a.Batch] or 0) + 1
	end
	for _, b in ipairs({ "A01", "A02", "A03", "A04", "A05", "A06" }) do
		assertTrue((batches[b] or 0) > 0, "batch present " .. b)
	end
	local mappedItems = 0
	for _, a in ipairs(OwnerManifest) do
		local e = AssetRegistry.Get(a.Name)
		for _, itemId in ipairs(e.ItemIds or {}) do
			local def = ItemCatalog.Get(itemId)
			assertTrue(def ~= nil, "registry item exists in ItemCatalog: " .. itemId)
			assertEq(AssetRegistry.ForItem(itemId), e, "ForItem round trip " .. itemId)
			mappedItems += 1
		end
		for _, key in ipairs(e.AssetKeys or {}) do
			assertEq(AssetRegistry.ForAssetKey(key), e, "ForAssetKey round trip " .. key)
		end
		if e.Kind == "Collectible" then
			assertTrue(e.ItemIds ~= nil and #e.ItemIds > 0, "collectible has an item: " .. a.Name)
		else
			assertTrue(e.ItemIds == nil or #e.ItemIds == 0, "decor/furniture never maps to a collectible item: " .. a.Name)
		end
	end
	assertEq(mappedItems, 13, "13 collectible items get an owner model")
	-- every pickup AssetKey of a mapped item matches the catalog's own AssetKey
	for _, a in ipairs(OwnerManifest) do
		local e = AssetRegistry.Get(a.Name)
		for _, itemId in ipairs(e.ItemIds or {}) do
			local def = ItemCatalog.Get(itemId)
			assertEq(AssetRegistry.ForAssetKey(def.AssetKey), e, "catalog AssetKey resolves to the same model " .. itemId)
		end
	end
	for _, pool in ipairs(AssetRegistry.PoolNames()) do
		assertTrue(#AssetRegistry.Pool(pool) > 0, "pool not empty " .. pool)
	end
end)

runTest("0.7.4a shelf layout: deterministic, inside the shelf, under the clearance, capped", function()
	local models = {}
	for _, name in ipairs(AssetRegistry.Pool("canned")) do
		local w, h, d = AssetRegistry.SizeStuds(name, Config.Assets)
		table.insert(models, { Name = name, W = w, D = d, H = h })
	end
	local opts = { Length = 9.5, Depth = 1.6, Clearance = 1.6, Models = models, Seed = AssetFit.Seed("Workspace.AuthoredMap.Gondola"), Gap = 0.06, MaxRows = 2 }
	local a = AssetFit.PlanShelf(opts)
	local b = AssetFit.PlanShelf(opts)
	assertTrue(#a > 4, "a shelf gets several facings")
	assertEq(#a, #b, "same seed, same layout")
	for i, p in ipairs(a) do
		assertEq(p.Name, b[i].Name, "same product at " .. i)
		assertEq(p.Along, b[i].Along, "same position at " .. i)
		assertTrue(p.Along - p.W / 2 >= -1e-6 and p.Along + p.W / 2 <= opts.Length + 1e-6, "inside the run")
		assertTrue(p.Across - p.D / 2 >= -1e-6 and p.Across + p.D / 2 <= opts.Depth + 1e-6, "inside the depth")
		assertTrue(p.H <= opts.Clearance, "under the next shelf")
	end
	opts.MaxItems = 3
	assertEq(#AssetFit.PlanShelf(opts), 3, "budget respected")
	opts.MaxItems = nil
	opts.Clearance = 0.1
	assertEq(#AssetFit.PlanShelf(opts), 0, "nothing fits under a too-low shelf")
	assertEq(AssetFit.TileCount(10, 3), 3, "tiles a counter run")
	assertEq(AssetFit.TileCount(1, 3), 1, "at least one cabinet")
end)

-- Live check 2026-12-16: sibling decor volumes share one full name, so every household facing got the
-- same seed and layout, and 10 of the 55 models never reached a shelf. The seed now includes the
-- volume's position, and the generator stays exact in double precision.
runTest("0.7.4a shelf variety: same-named volumes differ and every fitting pool model reaches a shelf", function()
	local roblox = require("@lune/roblox")
	local MapKit = require("../src/server/Map/MapKit")
	local ShelterMap = require("../src/server/Map/ShelterMap")
	local SupermarketMap = require("../src/server/Map/SupermarketMap")
	local AssembleMap = require("../src/server/Map/AssembleMap")
	local Kit = MapKit({ Instance = roblox.Instance, Vector3 = roblox.Vector3, CFrame = roblox.CFrame, Color3 = roblox.Color3, Enum = roblox.Enum, UDim2 = roblox.UDim2, Font = roblox.Font })
	local map = AssembleMap(Kit, ShelterMap, SupermarketMap, Config.World)
	-- Parent it like the live place so GetFullName() (part of the seed) matches what clients compute.
	local ws = roblox.Instance.new("Folder")
	ws.Name = "Workspace"
	map.Parent = ws
	local FRONTS = { ["-Z"] = { 0, 0, -1 }, ["+Z"] = { 0, 0, 1 }, ["-X"] = { -1, 0, 0 }, ["+X"] = { 1, 0, 0 } }
	local placedByPool, fitsByPool, seeds = {}, {}, {}
	local duplicateSeeds = 0
	local emptyWithFit = 0
	local plannedTotal = 0
	local storePlanned, storeFull = 0, 0
	for _, v in map:GetDescendants() do
		local pool = v:GetAttribute("DecorPool")
		if typeof(pool) == "string" and v:IsA("BasePart") then
			local f = FRONTS[tostring(v:GetAttribute("DecorFront") or "-Z")] or FRONTS["-Z"]
			local alongX = math.abs(f[1]) < 0.5
			local length = if alongX then v.Size.X else v.Size.Z
			local depth = if alongX then v.Size.Z else v.Size.X
			local cl = v:GetAttribute("DecorClearance")
			local clearance = if typeof(cl) == "number" then cl else v.Size.Y
			local models = {}
			for _, name in ipairs(AssetRegistry.Pool(pool)) do
				local w, h, d = AssetRegistry.SizeStuds(name, Config.Assets)
				table.insert(models, { Name = name, W = w, D = d, H = h })
				if h <= clearance and d <= depth and w <= length then
					fitsByPool[pool] = fitsByPool[pool] or {}
					fitsByPool[pool][name] = true
				end
			end
			local p = v.CFrame.Position
			local seed = AssetFit.VolumeSeed(v:GetFullName(), p.X, p.Y, p.Z)
			if seeds[seed] then
				duplicateSeeds += 1
			end
			seeds[seed] = true
			-- same as the client: the store shelves are ransacked harder (0.7.4c, Day 0)
			local inStore = v:IsDescendantOf(map.Supermarket)
			local base = { Length = length, Depth = depth, Clearance = clearance, Models = models, Seed = seed, Gap = Config.Assets.ShelfDecorGap, MaxRows = Config.Assets.ShelfDecorMaxRows }
			local opts = table.clone(base)
			if inStore then
				opts.EmptyChance = Config.Assets.SupermarketShelfEmptyChance
				opts.EmptyWidth = Config.Assets.SupermarketShelfEmptyWidth
				storePlanned += #AssetFit.PlanShelf(opts)
				storeFull += #AssetFit.PlanShelf(base)
			end
			local plan = AssetFit.PlanShelf(opts)
			plannedTotal += #plan
			local anyFit = false
			for _, m in ipairs(models) do
				if m.H <= clearance and m.D <= depth and m.W <= length then
					anyFit = true
				end
			end
			if anyFit and #plan == 0 then
				emptyWithFit += 1
			end
			placedByPool[pool] = placedByPool[pool] or {}
			for _, item in ipairs(plan) do
				placedByPool[pool][item.Name] = true
			end
		end
	end
	print(string.format("    store shelf decor: %d models ransacked (%d at the shelter density)", storePlanned, storeFull))
	assertTrue(storePlanned < storeFull * 0.8, "the Day 0 store shelves are visibly emptier than the shelter density")
	assertEq(duplicateSeeds, 0, "every decor volume gets its own seed")
	assertEq(emptyWithFit, 0, "a volume that some model fits is never left empty")
	assertTrue(plannedTotal <= Config.Assets.MaxShelfDecorModels, "shelf decor budget covers every volume (" .. plannedTotal .. " planned)")
	for pool, names in pairs(fitsByPool) do
		for name in pairs(names) do
			assertTrue(placedByPool[pool] and placedByPool[pool][name] == true, "pool " .. pool .. " places " .. name)
		end
	end
	-- every shelf model fits at least one volume of one of its pools (the two tall backpacks did not)
	for _, e in ipairs(AssetRegistry.Entries) do
		if e.Pools then
			local fitsSomewhere = false
			for _, pool in ipairs(e.Pools) do
				if fitsByPool[pool] and fitsByPool[pool][e.ModelName] then
					fitsSomewhere = true
				end
			end
			assertTrue(fitsSomewhere, e.ModelName .. " fits a shelf of its pools")
		end
	end
end)

runTest("0.7.4a map: owner pivots and shelf decor volumes are authored, decor is never loot", function()
	local roblox = require("@lune/roblox")
	local MapKit = require("../src/server/Map/MapKit")
	local ShelterMap = require("../src/server/Map/ShelterMap")
	local SupermarketMap = require("../src/server/Map/SupermarketMap")
	local AssembleMap = require("../src/server/Map/AssembleMap")
	local Kit = MapKit({ Instance = roblox.Instance, Vector3 = roblox.Vector3, CFrame = roblox.CFrame, Color3 = roblox.Color3, Enum = roblox.Enum, UDim2 = roblox.UDim2, Font = roblox.Font })
	local map = AssembleMap(Kit, ShelterMap, SupermarketMap, Config.World)
	local pivots, volumes, keys = 0, 0, {}
	local poolsUsed = {}
	for _, d in map:GetDescendants() do
		if d:GetAttribute("OwnerPivot") ~= nil then
			pivots += 1
			local key = d:GetAttribute("AssetKey")
			assertTrue(AssetRegistry.ForAssetKey(key) ~= nil, "owner pivot key is registered: " .. tostring(key))
			keys[key] = true
		end
		local pool = d:GetAttribute("DecorPool")
		if pool ~= nil then
			volumes += 1
			poolsUsed[pool] = true
			assertTrue(#AssetRegistry.Pool(pool) > 0, "decor pool exists: " .. tostring(pool))
			assertEq(d:GetAttribute("ItemId"), nil, "decor volume carries no item")
			assertEq(d:FindFirstChildWhichIsA("ProximityPrompt"), nil, "decor volume has no prompt")
			assertTrue(d:GetAttribute("DecorClearance") > 0, "decor clearance set")
		end
	end
	assertTrue(pivots >= 20, "furniture, electronics and spots marked (" .. pivots .. ")")
	assertTrue(volumes >= 100, "supermarket and shelter shelves marked (" .. volumes .. ")")
	for _, pool in ipairs({ "canned", "soup_dry", "snacks", "beverages", "water", "household", "checkout", "bakery", "pharmacy", "hardware" }) do
		assertTrue(poolsUsed[pool] == true, "supermarket pool used: " .. pool)
	end
	for _, key in ipairs({ "prop_shelter_refrigerator", "prop_furniture_couch", "prop_electronics_crt_tv", "prop_electronics_security_camera" }) do
		assertTrue(keys[key] == true, "pivot present for " .. key)
	end
	-- loot slots unchanged: same count and same items as before 0.7.4a (decor adds none)
	local lootCount = 0
	for _, d in map:GetDescendants() do
		if d.Parent and d.Parent.Name == "LootSlots" then
			lootCount += 1
			assertTrue(d:GetAttribute("FacingYaw") ~= nil, "loot slot has a facing for the owner model")
		end
	end
	assertEq(lootCount, 24, "Day Zero supermarket keeps 24 loot slots")
end)

runTest("0.7.4a input guard: owner models and asset code add no native input path", function()
	local files = {
		"src/shared/Assets/OwnerModels.luau",
		"src/shared/Assets/OwnerPropMotion.luau",
		"src/server/OwnerAssetDresser.luau",
		"src/client/OwnerAssets.client.luau",
	}
	for _, path in ipairs(files) do
		local src = fs.readFile(path)
		for _, banned in ipairs({ "Instance.new(\"ProximityPrompt\")", "Instance.new(\"ClickDetector\")", "Instance.new(\"DragDetector\")", ".Triggered", "MouseButton1", "MouseClick" }) do
			assertTrue(string.find(src, banned, 1, true) == nil, path .. " must not use " .. banned)
		end
	end
	local models = fs.readFile("src/shared/Assets/OwnerModels.luau")
	assertTrue(string.find(models, "\"ProximityPrompt\", \"ClickDetector\", \"DragDetector\"", 1, true) ~= nil, "clones strip prompts, click and drag detectors")
	-- the owner's sample scripts still create native prompts: they must never be synced as game code
	local project = fs.readFile("default.project.json")
	assertTrue(string.find(project, "assets/source", 1, true) == nil, "owner source pack is not synced into the game")
end)

runTest("INC-13 mouse guard: game prompts are never keyed to KeyCode.Unknown (mouse clicks match it)", function()
	-- Seen live (2026-12-18): with GamepadKeyCode = Unknown every left/right click fired the prompt,
	-- even with the keyboard key moved off Unknown. Both native keys must stay off Unknown.
	local hud = fs.readFile("src/client/HUDController.client.luau")
	local gameKeys = { "Unknown", "None", "E", "F", "LeftShift", "I", "B", "R", "H", "T", "Backspace",
		"ButtonX", "ButtonY", "ButtonA", "ButtonB", "ButtonL3", "ButtonSelect", "ButtonStart", "DPadUp" }
	for _, field in ipairs({ "NativePromptKeyboardKey", "NativePromptGamepadKey" }) do
		local key = (Config.World :: any)[field]
		assertTrue(type(key) == "string" and key ~= "", "Config.World." .. field .. " is a key name")
		for _, forbidden in ipairs(gameKeys) do
			assertTrue(key ~= forbidden, field .. " is not " .. forbidden .. " (Unknown matches mouse buttons; the rest are game keys)")
		end
		assertEq(string.find(hud, "KeyCode." .. key, 1, true), nil, "the HUD binds nothing to the native prompt key " .. key)
		assertEq(string.find(hud, "\"" .. key .. "\"", 1, true), nil, "the HUD reads no input named " .. key)
	end
	local builder = fs.readFile("src/server/WorldBuilder.luau")
	assertEq(string.find(builder, "KeyboardKeyCode = Enum.KeyCode.Unknown", 1, true), nil, "createCustomPrompt does not key prompts to Unknown")
	assertEq(string.find(builder, "GamepadKeyCode = Enum.KeyCode.Unknown", 1, true), nil, "createCustomPrompt does not key the gamepad to Unknown")
	assertTrue(string.find(builder, "Config.World.NativePromptKeyboardKey", 1, true) ~= nil, "createCustomPrompt reads the keyboard key")
	assertTrue(string.find(builder, "Config.World.NativePromptGamepadKey", 1, true) ~= nil, "createCustomPrompt reads the gamepad key")
	local _, promptCount = string.gsub(builder, "Instance.new%(\"ProximityPrompt\"%)", "")
	assertEq(promptCount, 1, "WorldBuilder makes prompts in one place only (createCustomPrompt)")
	-- no other source file may key a prompt to Unknown again
	local function walk(dir: string)
		for _, name in ipairs(fs.readDir(dir)) do
			local p = dir .. "/" .. name
			if fs.isDir(p) then
				walk(p)
			elseif string.match(name, "%.luau$") then
				local src = fs.readFile(p)
				assertEq(string.find(src, "KeyboardKeyCode = Enum.KeyCode.Unknown", 1, true), nil, p .. " keys no prompt to Unknown")
				assertEq(string.find(src, "GamepadKeyCode = Enum.KeyCode.Unknown", 1, true), nil, p .. " keys no prompt's gamepad to Unknown")
			end
		end
	end
	walk("src")
end)

-- Live check 2026-12-18: a collected expedition item hid only its proxy part, so the owner model
-- stayed drawn; a match restart set the proxy back to Transparency 0 around the owner model.
runTest("0.7.4a expedition items: collecting hides the owner model, restart shows it without the placeholder", function()
	local roblox = require("@lune/roblox")
	local ProxyVisibility = require("../src/shared/Assets/ProxyVisibility")
	local proxy = roblox.Instance.new("Part")
	proxy.Transparency = 1 -- AttachToProxy hides the placeholder
	local visual = roblox.Instance.new("Model")
	visual.Name = "OwnerVisual"
	visual.Parent = proxy
	local body = roblox.Instance.new("Part")
	body.Transparency = 0
	body.Parent = visual
	local glass = roblox.Instance.new("Part")
	glass.Transparency = 0.4
	glass.Parent = visual

	ProxyVisibility.SetShown(proxy, false)
	assertEq(proxy.Transparency, 1, "collected: proxy hidden")
	assertEq(proxy.CanCollide, false, "collected: proxy does not collide")
	assertEq(body.Transparency, 1, "collected: owner model hidden")
	assertEq(glass.Transparency, 1, "collected: see-through part hidden")

	ProxyVisibility.SetShown(proxy, true)
	assertEq(proxy.Transparency, 1, "restart: placeholder stays hidden under the owner model")
	assertEq(proxy.CanCollide, true, "restart: proxy collides again")
	assertEq(body.Transparency, 0, "restart: owner model shown")
	assertTrue(math.abs(glass.Transparency - 0.4) < 1e-6, "restart: see-through part keeps its own transparency")

	-- a proxy with no owner model still shows its placeholder
	local plain = roblox.Instance.new("Part")
	ProxyVisibility.SetShown(plain, false)
	assertEq(plain.Transparency, 1, "plain proxy hidden")
	ProxyVisibility.SetShown(plain, true)
	assertEq(plain.Transparency, 0, "plain proxy shown")

	local server = fs.readFile("src/server/GameManager.server.luau")
	local _, uses = string.gsub(server, "ProxyVisibility%.SetShown%(child, ", "")
	-- collect, restart, and (0.7.5) dev-mode load all go through ProxyVisibility
	assertEq(uses, 3, "site pickups are hidden and reset through ProxyVisibility")
	assertEq(string.find(server, "child.Transparency = 0", 1, true), nil, "reset no longer forces the placeholder visible")
end)

runTest("0.7.4b texture pilot: variants match uploaded ids, living room uses them, lining and decals are inert", function()
	local roblox = require("@lune/roblox")
	local serde = require("@lune/serde")
	local TextureAssets = require("../src/shared/Assets/TextureAssets")
	local MapKit = require("../src/server/Map/MapKit")
	local ShelterMap = require("../src/server/Map/ShelterMap")
	local SupermarketMap = require("../src/server/Map/SupermarketMap")
	local AssembleMap = require("../src/server/Map/AssembleMap")
	-- every id was returned by Studio's upload: plain rbxassetid numbers
	local known = {}
	local function collect(t)
		for _, v in pairs(t) do
			if type(v) == "table" then
				collect(v)
			else
				assertTrue(string.match(v, "^rbxassetid://%d+$") ~= nil, "texture id format: " .. tostring(v))
				known[v] = true
			end
		end
	end
	collect(TextureAssets)
	-- MaterialVariants on disk use exactly the TextureAssets ids
	local variants = {
		OwnerWallpaperOld = { "WallpaperOld", "Plaster" },
		OwnerWoodFloorWorn = { "WoodFloorWorn", "WoodPlanks" },
		OwnerWoodPainted = { "WoodPainted", "Wood" },
	}
	local project = fs.readFile("default.project.json")
	for name, spec in pairs(variants) do
		local data = serde.decode("json", fs.readFile("assets/roblox/MaterialService/" .. name .. ".model.json"))
		local ids = TextureAssets.Materials[spec[1]]
		assertEq(data.className, "MaterialVariant", name .. " class")
		assertEq(data.properties.BaseMaterial, spec[2], name .. " base material")
		assertEq(data.properties.ColorMap, ids.Color, name .. " colour map")
		assertEq(data.properties.NormalMap, ids.Normal, name .. " normal map")
		assertEq(data.properties.RoughnessMap, ids.Roughness, name .. " roughness map")
		assertTrue(string.find(project, "MaterialService/" .. name .. ".model.json", 1, true) ~= nil, name .. " is synced")
	end
	local Kit = MapKit({ Instance = roblox.Instance, Vector3 = roblox.Vector3, CFrame = roblox.CFrame, Color3 = roblox.Color3, Enum = roblox.Enum, UDim2 = roblox.UDim2, Font = roblox.Font, Textures = TextureAssets })
	local map = AssembleMap(Kit, ShelterMap, SupermarketMap, Config.World)
	local used, lining, decals = {}, 0, 0
	for _, d in map:GetDescendants() do
		if d:IsA("BasePart") and d.MaterialVariant ~= "" and variants[d.MaterialVariant] ~= nil then -- batch 2 variants: own test
			local spec = variants[d.MaterialVariant]
			assertEq(d.Material.Name, spec[2], d:GetFullName() .. " material matches its variant")
			used[d.MaterialVariant] = (used[d.MaterialVariant] or 0) + 1
		end
		if d:IsA("BasePart") and d.Parent and d.Parent.Name == "LivingRoomLining" then
			lining += 1
			assertTrue(not d.CanCollide and not d.CanQuery, "lining never collides or blocks focus: " .. d.Name)
		end
		if d.ClassName == "Decal" and d.Parent and d.Parent.Parent and d.Parent.Parent.Name == "LivingRoomDecals" then
			decals += 1
			assertTrue(known[d.Texture] == true, "decal uses an uploaded id: " .. d:GetFullName())
			local card = d.Parent :: any
			assertTrue(card.Transparency == 1 and not card.CanCollide and not card.CanQuery, "decal card is inert: " .. card.Name)
		end
	end
	assertTrue(lining >= 4, "living room lining built (" .. lining .. " parts)")
	assertEq(decals, 2, "notice and water stain")
	assertTrue(map:FindFirstChild("TapeX", true) == nil, "no tape on the window (owner decision)")
	for name in pairs(variants) do
		assertTrue((used[name] or 0) > 0, name .. " is used in the living room")
	end
	-- the CRT faced the wall live; its registry entry turns it and names a real screen part
	local crt = AssetRegistry.Get("A06_01_CRTTelevision")
	assertEq(crt.FrontYawDegrees, 180, "CRT front correction")
	assertTrue(crt.Screen ~= nil and TextureAssets.Screens[crt.Screen.Image] ~= nil, "CRT screen image is an uploaded id")
	local facts = AssetRegistry.Facts("A06_01_CRTTelevision")
	assertTrue(table.find(facts.Parts, "Screen") ~= nil and crt.Screen.Part == "A06_01_CRTTelevision_Screen", "CRT screen part exists in the model")
	for _, e in ipairs(AssetRegistry.Entries) do
		if e.FrontYawDegrees ~= nil then
			assertEq(e.ModelName, "A06_01_CRTTelevision", "only the CRT needs a front correction so far")
		end
	end
end)

runTest("0.7.4c texture batch 2: variants match imported ids, 20 used (outdoor ground removed), gameplay geometry unchanged", function()
	local roblox = require("@lune/roblox")
	local serde = require("@lune/serde")
	local TextureAssets = require("../src/shared/Assets/TextureAssets")
	local MapKit = require("../src/server/Map/MapKit")
	local ShelterMap = require("../src/server/Map/ShelterMap")
	local SupermarketMap = require("../src/server/Map/SupermarketMap")
	local AssembleMap = require("../src/server/Map/AssembleMap")
	local variants = {
		OwnerLinoleumKitchen = { "LinoleumKitchen", "CeramicTiles" },
		OwnerWallPaintPeeling = { "WallPaintPeeling", "Plaster" },
		OwnerCeilingStained = { "CeilingStained", "Plaster" },
		OwnerSidingWeathered = { "SidingWeathered", "WoodPlanks" },
		OwnerRoofShingles = { "RoofShingles", "RoofShingles" },
		OwnerCinderblockPainted = { "CinderblockPainted", "Brick" },
		OwnerCeilingTiles = { "CeilingTiles", "Plaster" },
		OwnerMetalRusty = { "MetalRusty", "CorrodedMetal" },
		OwnerPlywood = { "Plywood", "WoodPlanks" },
		OwnerCardboard = { "Cardboard", "Cardboard" },
	}
	local project = fs.readFile("default.project.json")
	for name, spec in pairs(variants) do
		local data = serde.decode("json", fs.readFile("assets/roblox/MaterialService/" .. name .. ".model.json"))
		assertEq(data.className, "MaterialVariant", name .. " class")
		assertEq(data.properties.BaseMaterial, spec[2], name .. " base material")
		assertEq(data.properties.ColorMap, TextureAssets.ColorOnly[spec[1]], name .. " colour map")
		assertTrue(data.properties.StudsPerTile ~= nil and data.properties.StudsPerTile > 0, name .. " tile size")
		assertTrue(string.find(project, "MaterialService/" .. name .. ".model.json", 1, true) ~= nil, name .. " is synced")
	end
	local function build(tx)
		local Kit = MapKit({ Instance = roblox.Instance, Vector3 = roblox.Vector3, CFrame = roblox.CFrame, Color3 = roblox.Color3, Enum = roblox.Enum, UDim2 = roblox.UDim2, Font = roblox.Font, Textures = tx })
		return AssembleMap(Kit, ShelterMap, SupermarketMap, Config.World)
	end
	local map = build(TextureAssets)
	local used, images, cards = {}, {}, {}
	local shelterGp = map.Shelter.Gameplay
	local untouched = { shelterGp.Doors, shelterGp.Windows, shelterGp.Barriers }
	for _, d in map:GetDescendants() do
		if d:IsA("BasePart") and (d.Material.Name == "Asphalt" or d.Material.Name == "Grass") then
			assertEq(d.MaterialVariant, "", "outdoor ground keeps the engine material (owner decision): " .. d:GetFullName())
		end
		if d:IsA("BasePart") and variants[d.MaterialVariant] then
			assertEq(d.Material.Name, variants[d.MaterialVariant][2], d:GetFullName() .. " material matches its variant")
			for _, f in ipairs(untouched) do
				assertTrue(not d:IsDescendantOf(f), "doors, gameplay windows and barriers keep their look: " .. d:GetFullName())
			end
			used[d.MaterialVariant] = (used[d.MaterialVariant] or 0) + 1
		end
		if d.ClassName == "Decal" or d.ClassName == "SurfaceGui" and (d.Name == "Image" or d.Name == "ImageBack") then
			images[if d.ClassName == "Decal" then d.Texture else (d :: any).Picture.Image] = true
			local card = d.Parent :: any
			assertTrue(card.Transparency == 1 and not card.CanCollide and not card.CanQuery, "decal card is inert: " .. card:GetFullName())
			if d.Name == "Image" then
				cards[card.Name] = (cards[card.Name] or 0) + 1
			end
		end
	end
	for name in pairs(variants) do
		assertTrue((used[name] or 0) > 0, name .. " is used on the map")
	end
	for key, id in pairs(TextureAssets.Decals) do
		if key ~= "TapeX" then -- rejected by the owner (0.7.4b)
			assertTrue(images[id] == true, "decal " .. key .. " is on the map")
		end
	end
	local expected = { AisleSign = 4, PharmacySign = 1, PriceStrip = 48, MissingPoster = 1, HandprintsGlass = 3, SprayDoNotOpen = 1, FloorFootprints = 4 }
	for name, n in pairs(expected) do
		assertEq(cards[name], n, name .. " cards")
	end
	-- the textures change looks only: what collides and what a focus ray can hit is the same as
	-- without textures (the old text signs, which a ray could hit, are the only ones gone)
	local function geometry(m, flag)
		local list = {}
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") and p[flag] and p.Name ~= "AisleSign" and p.Name ~= "PharmacySign" and p.Name ~= "SignWire" then
				local c, s = p.CFrame.Position, p.Size
				table.insert(list, string.format("%.2f,%.2f,%.2f|%.2f,%.2f,%.2f", c.X, c.Y, c.Z, s.X, s.Y, s.Z))
			end
		end
		table.sort(list)
		return table.concat(list, ";")
	end
	local plain = build(nil)
	assertTrue(geometry(map, "CanCollide") == geometry(plain, "CanCollide"), "collision unchanged by textures")
	assertTrue(geometry(map, "CanQuery") == geometry(plain, "CanQuery"), "focus-ray geometry unchanged by textures")
end)

-- 0.7.5 dev mode (docs/DEV_MODE.md) -------------------------------------------------------
local DevCore = require("../src/server/DevCommandsCore")

-- deterministic text of a state, to compare before and after a save/load
local function dump(value: any, seen: { [any]: boolean }?): string
	if type(value) ~= "table" then
		return tostring(value)
	end
	local s = seen or {}
	if s[value] then
		return "<cycle>"
	end
	s[value] = true
	local keys = {}
	for k in pairs(value) do
		table.insert(keys, k)
	end
	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)
	local parts = {}
	for _, k in ipairs(keys) do
		table.insert(parts, tostring(k) .. "=" .. dump(value[k], s))
	end
	s[value] = nil
	return "{" .. table.concat(parts, ",") .. "}"
end

local function unitsOf(inv: any, itemId: string): number
	local n = 0
	local function add(entries)
		for _, e in ipairs(entries) do
			if e.ItemId == itemId then
				n += e.Quantity
			end
		end
	end
	for _, bp in pairs(inv.PlayerBackpacks) do
		add(bp.Entries)
	end
	for _, c in pairs(inv.Containers) do
		add(c.Entries)
	end
	return n
end

-- A match with the real shared modules and the same phase-change glue as GameManager's
-- advanceMatchClock (dawn rations with the fallback, production at dawn, Day 1 arrival).
local function newMatch()
	local w = {
		m = MatchStateLogic.New(Config, false, "ThreeDay"),
		inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers),
		sh = ShelterLogic.New(Config),
		prod = ProductionLogic.New(Config),
		reg = SurvivorRegistry.New(),
		ration = RationLogic.New(),
	}
	ShelterLogic.AssignHostIfNeeded(w.sh, { "101" })
	SurvivorRegistry.EnsureHumanSurvivor(w.reg, 101, "Host", Config, 0)
	InventoryLogic.EnsurePlayer(w.inv, "101")
	w.step = function(dt: number)
		local ev = MatchStateLogic.Step(w.m, dt, Config, w.sh.Defenses)
		if ev.DawnRationFallbackTriggered then
			local res = RationLogic.ConfirmDistribution(
				w.ration, nil, true, SurvivorRegistry, w.reg, InventoryLogic, w.inv, ShelterLogic, w.sh, ItemCatalog, Config, w.m
			)
			if res.Success then
				MatchStateLogic.CompleteDawnRation(w.m, Config)
			end
		end
		if ev.DawnRationStarted then
			local day = ev.NewDayNumber or w.m.DayNumber
			if day == 1 and not w.reg.CompositionLocked then
				SurvivorRegistry.LockMatchComposition(w.reg, 1, Config)
				InventoryLogic.TransferAllBackpackToBaseWithOverflow(w.inv, "101", "base_storage", ItemCatalog)
			elseif ev.DawnStarted then
				ProductionLogic.AdvanceDayAtDawn(w.prod, day, w.sh, ShelterLogic, Config, w.m)
			end
			RationLogic.BeginSession(w.ration, day, w.reg, InventoryLogic, w.inv, ShelterLogic, w.sh, ItemCatalog, w.m)
		end
	end
	return w
end

runTest("0.7.5 dev gate: Studio only by default, outside Studio only when enabled and authorized", function()
	assertEq(Config.DevMode.EnabledInStudio, true, "on in Studio by default")
	assertEq(Config.DevMode.AllowOutsideStudio, false, "off outside Studio by default")
	assertEq(DevCore.CanUse(true, Config, nil), true, "Studio API call (MCP) allowed")
	assertEq(DevCore.CanUse(true, Config, true), true, "Studio dev player allowed")
	assertEq(DevCore.CanUse(true, Config, false), false, "Studio non-dev player refused")
	assertEq(DevCore.CanUse(true, { DevMode = { EnabledInStudio = false } }, true), false, "turned off in Studio")
	assertEq(DevCore.CanUse(false, Config, true), false, "live server refused even for the creator")
	local opened = { DevMode = { AllowOutsideStudio = true } }
	assertEq(DevCore.CanUse(false, opened, true), true, "enabled on purpose: authorized dev allowed")
	assertEq(DevCore.CanUse(false, opened, false), false, "enabled on purpose: other players refused")
	assertEq(DevCore.CanUse(false, opened, nil), false, "enabled on purpose: calls without a player refused")
	-- every command goes through the gate before its handler, and the client only sends requests
	local dev = fs.readFile("src/server/DevCommands.luau")
	local gate = string.find(dev, "Core.CanUse(RunService:IsStudio(), Config, authorized)", 1, true)
	local dispatch = string.find(dev, "local handler = handlers[name]", 1, true)
	assertTrue(gate ~= nil and dispatch ~= nil and gate < dispatch, "gate checked before dispatch")
	assertTrue(string.find(dev, "ctx.isAuthorizedDev(player)", 1, true) ~= nil, "remote callers use isAuthorizedDev")
	assertTrue(string.find(dev, "checkRateLimit(player, \"DevCommand\")", 1, true) ~= nil, "remote is rate limited")
	local hud = fs.readFile("src/client/HUDController.client.luau")
	assertTrue(string.find(hud, "Remotes.RequestDevCommand:FireServer(action, data)", 1, true) ~= nil, "client only fires the remote")
end)

runTest("0.7.5 dev clock: pause stops phase, ration and NPC timers; speed multiplies them; defaults unchanged", function()
	assertEq(DevCore.ValidateTimeScale(0, Config), true, "0 = pause")
	assertEq(DevCore.ValidateTimeScale(0.5, Config), true, "0.5x")
	assertEq(DevCore.ValidateTimeScale(10, Config), true, "10x")
	assertEq(DevCore.ValidateTimeScale(10.5, Config), false, "above the max")
	assertEq(DevCore.ValidateTimeScale(-1, Config), false, "negative")
	assertEq(DevCore.ValidateTimeScale(0 / 0, Config), false, "NaN")
	assertEq(DevCore.ValidateTimeScale("2", Config), false, "a string")

	-- the Heartbeat runs the whole match clock (NPC runs, phase and ration timers) as dt * speed
	local gm = fs.readFile("src/server/GameManager.server.luau")
	assertTrue(string.find(gm, "advanceMatchClock(dt * DevCommands.GetTimeScale())", 1, true) ~= nil, "Heartbeat scales the clock")
	local fnStart = string.find(gm, "local function advanceMatchClock(dt: number)", 1, true) :: number
	local fnEnd = string.find(gm, "RunService.Heartbeat:Connect", fnStart, true) :: number
	local body = string.sub(gm, fnStart, fnEnd)
	assertTrue(string.find(body, "StepNpcExpeditions(", 1, true) ~= nil, "NPC expedition timers are in the scaled clock")
	assertTrue(string.find(body, "MatchStateLogic.Step(matchState, dt", 1, true) ~= nil, "phase and ration timers are in the scaled clock")
	assertTrue(string.find(body, "executeDawnRationConfirm(nil, true)", 1, true) ~= nil, "ration fallback is in the scaled clock")

	-- the same scaling on the real phase clock (dawn ration phase = the ration timer)
	local w = newMatch()
	MatchStateLogic.SetPhase(w.m, Config.Phases.DawnRation, Config)
	local start = w.m.PhaseTimeRemaining
	for _ = 1, 600 do
		w.step(1 / 60 * 0) -- 10 s of Heartbeat while paused
	end
	assertEq(w.m.PhaseTimeRemaining, start, "paused: ration timer did not move")
	for _ = 1, 60 do
		w.step(1 / 60 * 10) -- 1 s at 10x
	end
	assertTrue(math.abs((start - w.m.PhaseTimeRemaining) - 10) < 1e-6, "10x: 1 s took 10 s off")
	-- unused, nothing changes: normal durations are untouched and the default speed is 1
	assertEq(Config.PhaseDurations.Day, 150, "normal Day duration")
	assertEq(Config.PhaseDurations.Night, 120, "normal Night duration")
	local dev = fs.readFile("src/server/DevCommands.luau")
	assertTrue(string.find(dev, "local timeScale = 1\r?\n") ~= nil, "default speed 1") -- CRLF checkouts too
end)

runTest("0.7.5 dev go to: Day 3 Night through every dawn (rations, production), no shortcuts", function()
	local w = newMatch()
	for i = 1, 4 do
		InventoryLogic.TryPickupWorldItem(w.inv, "101", "cb" .. i, "canned_beans", 1, ItemCatalog)
		InventoryLogic.TryPickupWorldItem(w.inv, "101", "wb" .. i, "water_bottle", 1, ItemCatalog)
	end
	local foodBefore = unitsOf(w.inv, "canned_beans")
	assertEq(DevCore.ValidateTarget(w.m, 3, "Night", Config), true, "Day 3 Night is ahead")
	assertEq(DevCore.ValidateTarget(w.m, 0, "Night", Config), false, "Day 0 has no night")
	assertEq(DevCore.ValidateTarget(w.m, 4, "Day", Config), false, "past the last day")
	assertEq(DevCore.ValidateTarget(w.m, 2, "Dusk", Config), false, "unknown phase")

	local r = DevCore.RunToTarget(w.m, 3, "Night", Config, w.step)
	assertEq(r.Reached, true, "reached: " .. r.Reason)
	assertEq(w.m.DayNumber, 3, "Day 3")
	assertEq(w.m.Phase, "Night", "Night")
	assertTrue(w.m.PhaseTimeRemaining > 0, "at the start of the night")
	assertEq(w.ration.LastResolvedDay, 3, "three dawn rations resolved by the fallback")
	assertEq(w.reg.CompositionLocked, true, "Day 1 arrival happened")
	assertEq(w.prod.LastAdvancedDay, 3, "production advanced at each dawn")
	assertEq(w.reg.LastEnergyRenewedDay, 3, "Energy renewed at each dawn")
	local foodAfter = unitsOf(w.inv, "canned_beans")
	assertTrue(foodAfter < foodBefore, "food was eaten on the way")
	local normal = Config.PhaseDurations
	local expected = normal.DayZero + 3 * normal.DawnRation + 3 * normal.Day + 3 * normal.Sunset + 2 * Config.Sandbox.SandboxNightDuration
	assertTrue(math.abs(r.SimulatedSeconds - expected) < 1, string.format("ran the normal clock (%d s, expected %d s)", r.SimulatedSeconds, expected))
	-- going back is refused
	assertEq(DevCore.ValidateTarget(w.m, 2, "Day", Config), false, "the past is refused")
	-- a dawn that cannot resolve stops instead of looping
	local stuck = newMatch()
	MatchStateLogic.SetPhase(stuck.m, Config.Phases.DawnRation, Config)
	local r2 = DevCore.RunToTarget(stuck.m, 1, "Day", Config, function(dt)
		MatchStateLogic.Step(stuck.m, dt, Config, stuck.sh.Defenses) -- fallback never confirms
	end)
	assertEq(r2.Reached, false, "stops when the dawn ration does not resolve")
	assertTrue(string.find(r2.Reason, "Stuck", 1, true) ~= nil, "says why: " .. r2.Reason)
end)

runTest("0.7.5 dev save/load: restores every state exactly, twice, without duplicating items", function()
	local w = newMatch()
	InventoryLogic.TryPickupWorldItem(w.inv, "101", "cb1", "canned_beans", 1, ItemCatalog)
	InventoryLogic.AddItemToContainer(w.inv, "base_storage", "wood_planks", 3, ItemCatalog)
	local roots = { Match = w.m, Inventory = w.inv, Shelter = w.sh, Production = w.prod, Survivors = w.reg, Ration = w.ration }
	-- a table shared between two states stays shared after a load
	local shared = { Note = "shared" }
	w.m.DevSharedProbe = shared
	w.sh.DevSharedProbe = shared
	local before = dump(roots)
	local fpBefore = DevCore.Fingerprint(roots)
	local liveMatch, liveInv = w.m, w.inv
	local snap = DevCore.Capture(roots)

	-- change many things
	DevCore.RunToTarget(w.m, 1, "Day", Config, w.step)
	InventoryLogic.AddItemToContainer(w.inv, "base_storage", "wood_planks", 5, ItemCatalog)
	w.inv.ClaimedPickups.extra = true
	w.reg.Survivors[SurvivorRegistry.MakeHumanId(101)].RemainingEnergy = 0
	assertTrue(dump(roots) ~= before, "state changed")

	for pass = 1, 2 do
		assertEq(DevCore.Restore(roots, snap), true, "restored " .. pass)
		assertEq(dump(roots), before, "identical to the saved state, pass " .. pass)
		assertEq(DevCore.Fingerprint(roots), fpBefore, "same fingerprint, pass " .. pass)
		assertEq(unitsOf(w.inv, "wood_planks"), 3, "planks not duplicated, pass " .. pass)
		assertEq(unitsOf(w.inv, "canned_beans"), 1, "beans not duplicated, pass " .. pass)
		assertTrue(w.m == liveMatch and w.inv == liveInv, "live tables kept (other code holds them)")
		assertTrue(w.m.DevSharedProbe == w.sh.DevSharedProbe, "shared table still shared")
		InventoryLogic.AddItemToContainer(w.inv, "base_storage", "wood_planks", 1, ItemCatalog) -- must not leak into the snapshot
	end
	assertEq(DevCore.Restore({ Match = w.m, Missing = {} }, snap), false, "a snapshot without a state is refused")
	assertEq(DevCore.ValidateSlot("Day3 night-1"), true, "slot name ok")
	assertEq(DevCore.ValidateSlot(""), false, "empty slot refused")
	assertEq(DevCore.ValidateSlot("../x"), false, "odd characters refused")
end)

runTest("0.7.5 dev give: items through the catalog within backpack and storage limits; Energy up to today's max", function()
	local w = newMatch()
	local give = function(target, itemId, qty)
		return DevCore.GiveItem(InventoryLogic, w.inv, ItemCatalog, Config, target, itemId, qty)
	end
	local bp = { BackpackKey = "101" }
	assertEq(give(bp, "not_an_item", 1), false, "unknown item refused")
	assertEq(give(bp, "canned_beans", 0), false, "zero refused")
	assertEq(give(bp, "canned_beans", 1.5), false, "fraction refused")
	assertEq(give(bp, "canned_beans", Config.DevMode.MaxGiveQuantity + 1), false, "over the dev max refused")
	assertEq(give({ BackpackKey = "999" }, "canned_beans", 1), false, "no backpack refused")
	assertEq(give({ ContainerId = "nope" }, "canned_beans", 1), false, "unknown container refused")
	-- fill the backpack: non-stackable toolboxes take one slot each
	local cap = w.inv.PlayerBackpacks["101"].Capacity
	for i = 1, cap do
		assertEq(give(bp, "toolbox", 1), true, "toolbox " .. i)
	end
	local fullDump = dump(w.inv)
	local ok, msg = give(bp, "toolbox", 1)
	assertEq(ok, false, "full backpack refused")
	assertEq(msg, "Backpack is full", "says the backpack is full")
	assertEq(dump(w.inv), fullDump, "nothing changed when refused")
	-- storage: capacity respected, all or nothing
	local storageCap = w.inv.Containers.base_storage.Capacity
	assertEq(give({ ContainerId = "base_storage" }, "hammer", storageCap + 1 <= 50 and storageCap + 1 or 50), false, "more than storage holds refused")
	assertEq(unitsOf(w.inv, "hammer"), 0, "no partial insert")
	assertEq(give({ ContainerId = "base_storage" }, "wood_planks", 4), true, "planks into storage")
	assertEq(unitsOf(w.inv, "wood_planks"), 4, "4 planks")

	local rec = SurvivorRegistry.GetByUserId(w.reg, 101) :: any
	rec.RemainingEnergy = 1
	local okE, _, added = DevCore.GiveEnergy(rec, 10, Config)
	assertEq(okE, true, "energy given")
	assertEq(rec.RemainingEnergy, rec.MaxEnergy, "capped at today's max")
	assertEq(added, rec.MaxEnergy - 1, "reports what was really added")
	assertEq(DevCore.GiveEnergy(rec, 1, Config), false, "already full")
	assertEq(DevCore.GiveEnergy(rec, 0, Config), false, "zero refused")
	assertEq(DevCore.GiveEnergy(nil, 1, Config), false, "unknown survivor")
	rec.Survival.IsAlive = false
	assertEq(DevCore.GiveEnergy(rec, 1, Config), false, "dead survivor refused")
end)


-- 0.8.0 lobby ---------------------------------------------------------------------------------
local LobbyQueue = require("../src/lobby/shared/LobbyQueue")
local LobbyConfig = require("../src/lobby/shared/LobbyConfig")
local MatchRoster = require("../src/shared/MatchRoster")

local function newLobby()
	return LobbyQueue.New(LobbyConfig.Pads, LobbyConfig)
end

runTest("0.8.0 lobby config: modes agree with the match, max 4, more than one pad per mode, unique ids", function()
	for mode, cap in pairs(LobbyConfig.Modes) do
		assertEq(MatchRoster.ModeCapacity[mode], cap, "match capacity for " .. mode)
		assertTrue(cap >= 1 and cap <= 4, "capacity 1..4 for " .. mode)
	end
	for mode, cap in pairs(MatchRoster.ModeCapacity) do
		assertEq(LobbyConfig.Modes[mode], cap, "lobby capacity for " .. mode)
	end
	assertEq(LobbyConfig.Modes.Solo, 1, "Solo 1")
	assertEq(LobbyConfig.Modes.Duo, 2, "Duo 2")
	assertEq(LobbyConfig.Modes.Squad, 4, "Squad 4")
	local perMode, ids = {}, {}
	for _, pad in ipairs(LobbyConfig.Pads) do
		assertTrue(ids[pad.Id] == nil, "unique pad id " .. pad.Id)
		ids[pad.Id] = true
		perMode[pad.Mode] = (perMode[pad.Mode] or 0) + 1
	end
	for mode in pairs(LobbyConfig.Modes) do
		assertTrue((perMode[mode] or 0) >= 2, "more than one pad for " .. mode)
	end
	local okBad = pcall(LobbyQueue.New, { { Id = "x", Mode = "Raid" } }, LobbyConfig)
	assertEq(okBad, false, "unknown mode refused")
	local okBig = pcall(LobbyQueue.New, { { Id = "x", Mode = "Big" } }, { Modes = { Big = 5 }, CountdownSeconds = 5 })
	assertEq(okBig, false, "mode over 4 refused")
	-- The lobby place carries only lobby code: no match server, no match shared modules.
	local proj = require("@lune/fs").readFile("lobby.project.json")
	assertTrue(string.find(proj, "src/server", 1, true) == nil, "no match server code in the lobby")
	assertTrue(string.find(proj, "\"src/shared\"", 1, true) == nil, "no match shared folder in the lobby")
	assertTrue(string.find(proj, "src/lobby/shared", 1, true) ~= nil, "lobby shared mapped")
	-- No deprecated teleport APIs and no purchase code in the lobby server.
	local srv = require("@lune/fs").readFile("src/lobby/server/LobbyServer.server.luau")
	for _, banned in ipairs({ "ReserveServer", "TeleportPartyAsync", "TeleportToPrivateServer", "ShouldReserveServer", "ReservedServerAccessCode", "MarketplaceService", "GamePass" }) do
		assertTrue(string.find(srv, banned, 1, true) == nil, "lobby server does not use " .. banned)
	end
	assertTrue(string.find(srv, "TeleportAsync", 1, true) ~= nil and string.find(srv, "ReservedServerId", 1, true) ~= nil, "TeleportAsync + ReservedServerId")
end)

runTest("0.8.0 lobby queue: join, leave, counter, one room at a time, full room refuses", function()
	local s = newLobby()
	assertEq(LobbyQueue.Join(s, "squad_1", 1, 0), true, "join")
	assertEq(LobbyQueue.Join(s, "squad_1", 1, 0), true, "join again is a no-op")
	assertEq(LobbyQueue.Describe(s, "squad_1").Count, 1, "1/4")
	assertEq(LobbyQueue.Describe(s, "squad_1").LeaderUserId, 1, "leader")
	local okOther, why = LobbyQueue.Join(s, "duo_1", 1, 0)
	assertEq(okOther, false, "one room at a time")
	assertTrue(why ~= nil, "reason given")
	assertEq(LobbyQueue.Join(s, "squad_1", 2, 0), true, "second")
	assertEq(LobbyQueue.Describe(s, "squad_1").Count, 2, "2/4")
	local left, cancelled = LobbyQueue.Leave(s, 1)
	assertEq(left, "squad_1", "left squad_1")
	assertEq(cancelled, false, "no countdown to cancel")
	assertEq(LobbyQueue.Describe(s, "squad_1").Count, 1, "1/4 after leave")
	assertEq(LobbyQueue.Describe(s, "squad_1").LeaderUserId, 2, "next in queue leads")
	assertEq(LobbyQueue.Leave(s, 99), nil, "leaving with no room is a no-op")
	assertEq(LobbyQueue.Join(s, "duo_1", 1, 0), true, "free to join another room after leaving")
	assertEq(LobbyQueue.Join(s, "duo_1", 3, 0), true, "duo fills")
	local okFull = LobbyQueue.Join(s, "duo_1", 4, 0)
	assertEq(okFull, false, "full duo refuses a third")
	assertEq(LobbyQueue.Join(s, "nope", 5, 0), false, "unknown pad")
end)

runTest("0.8.0 lobby rooms: full room counts down and launches; leaving cancels; Start only by the first", function()
	local s = newLobby()
	-- Solo fills with one player and counts down at once.
	LobbyQueue.Join(s, "solo_1", 10, 100)
	assertEq(s.Pads.solo_1.Status, "Countdown", "solo counts down when full")
	assertEq(#LobbyQueue.Step(s, 104.9), 0, "not yet")
	local launches = LobbyQueue.Step(s, 105)
	assertEq(#launches, 1, "launch after the countdown")
	assertEq(launches[1].Mode, "Solo", "mode")
	assertEq(launches[1].Members[1], 10, "member")
	assertEq(s.Pads.solo_1.Status, "Launching", "launching")
	assertEq(LobbyQueue.Leave(s, 10), nil, "stepping off a launching room is ignored")
	assertEq(LobbyQueue.Join(s, "solo_1", 11, 106), false, "launching room refuses joins")

	-- Squad: Start by a non-leader refused, by the leader with 2 players accepted.
	LobbyQueue.Join(s, "squad_2", 20, 200)
	LobbyQueue.Join(s, "squad_2", 21, 200)
	assertEq(LobbyQueue.RequestStart(s, 21, 201), false, "only the first can start")
	assertEq(LobbyQueue.RequestStart(s, 99, 201), false, "not in a room")
	assertEq(LobbyQueue.RequestStart(s, 20, 201), true, "leader starts")
	assertEq(LobbyQueue.RequestStart(s, 20, 201), false, "already starting")
	assertEq(s.Pads.squad_2.CountdownEndsAt, 201 + LobbyConfig.CountdownSeconds, "countdown length")
	-- A third joins during the countdown: allowed, countdown goes on.
	assertEq(LobbyQueue.Join(s, "squad_2", 22, 202), true, "join during countdown")
	assertEq(s.Pads.squad_2.Status, "Countdown", "still counting down")
	-- Someone leaves: cancelled, back to Open with the rest kept.
	local _, cancelled = LobbyQueue.Leave(s, 21)
	assertEq(cancelled, true, "leaving cancels")
	assertEq(s.Pads.squad_2.Status, "Open", "open again")
	assertEq(#LobbyQueue.Step(s, 300), 0, "cancelled room does not launch")
	assertEq(LobbyQueue.Describe(s, "squad_2").Count, 2, "others still queued")

	-- Squad fills to 4: automatic countdown, launch with all four in order.
	LobbyQueue.Join(s, "squad_2", 23, 400)
	LobbyQueue.Join(s, "squad_2", 24, 400)
	assertEq(s.Pads.squad_2.Status, "Countdown", "full squad counts down")
	local l2 = LobbyQueue.Step(s, 400 + LobbyConfig.CountdownSeconds)
	assertEq(#l2, 1, "squad launches")
	assertEq(#l2[1].Members, 4, "four members")
	assertEq(table.concat(l2[1].Members, ","), "20,22,23,24", "arrival order")
end)

runTest("0.8.0 lobby teleport failure: room returns with the same members; a lone failure is released", function()
	local s = newLobby()
	LobbyQueue.Join(s, "duo_2", 1, 0)
	LobbyQueue.Join(s, "duo_2", 2, 0)
	LobbyQueue.Step(s, 10)
	assertEq(s.Pads.duo_2.Status, "Launching", "launching")
	local back = LobbyQueue.LaunchFailed(s, "duo_2")
	assertEq(table.concat(back, ","), "1,2", "both returned, same order")
	assertEq(s.Pads.duo_2.Status, "Open", "open again")
	assertEq(s.PlayerPad[1], "duo_2", "player 1 still queued")
	assertEq(s.PlayerPad[2], "duo_2", "player 2 still queued")
	assertEq(#LobbyQueue.LaunchFailed(s, "duo_2"), 0, "not launching: nothing to return")
	-- No automatic retry loop: the leader presses Start again.
	assertEq(LobbyQueue.RequestStart(s, 1, 20), true, "leader can start again")
	LobbyQueue.Step(s, 20 + LobbyConfig.CountdownSeconds)
	assertEq(s.Pads.duo_2.Status, "Launching", "launching again")
	-- Player 2's teleport fails after the call succeeded: released, can join another room.
	assertEq(LobbyQueue.ReleaseFromLaunch(s, 2), "duo_2", "released")
	assertEq(s.PlayerPad[2], nil, "not queued")
	assertEq(LobbyQueue.Join(s, "duo_3", 2, 30), true, "joins another room")
	assertEq(LobbyQueue.ReleaseFromLaunch(s, 2), nil, "not launching: nothing to release")
	-- Player 1 arrives in the match (leaves the lobby server): the room is free again.
	LobbyQueue.Leave(s, 1, true)
	assertEq(s.Pads.duo_2.Status, "Open", "empty launching room reopens")
	assertEq(LobbyQueue.Describe(s, "duo_2").Count, 0, "0/2")
end)

local function lobbyJoin(members: { number }, mode: string, ticket: string)
	return { Members = members, TeleportData = { source = "lobby", mode = mode, ticket = ticket } }
end

runTest("0.8.0 match entry: lobby group admitted, others refused; Studio without lobby unchanged; refused outside Studio", function()
	local T = "11111111-2222-3333-4444-555555555555"
	-- Studio, no teleport data: plays as before.
	local studio = MatchRoster.New()
	assertEq(MatchRoster.Admit(studio, 1, {}, true, 0), true, "Studio without lobby admitted")
	assertEq(MatchRoster.IsHolding(studio, 0, 20), false, "no hold without a lobby group")
	-- Outside Studio, no teleport data: refused.
	local live = MatchRoster.New()
	local okLive, why = MatchRoster.Admit(live, 1, {}, false, 0)
	assertEq(okLive, false, "refused outside Studio")
	assertTrue(why ~= nil, "reason")
	assertEq(MatchRoster.Admit(live, 1, { TeleportData = { source = "elsewhere", mode = "Duo", ticket = T } }, false, 0), false, "not from the lobby")
	assertEq(MatchRoster.Admit(live, 1, lobbyJoin({ 1 }, "Raid", T), false, 0), false, "unknown mode")
	assertEq(MatchRoster.Admit(live, 1, lobbyJoin({ 1 }, "Duo", "short"), false, 0), false, "bad ticket")
	assertEq(MatchRoster.Admit(live, 1, lobbyJoin({ 1, 2, 3 }, "Duo", T), false, 0), false, "group larger than the mode")
	assertEq(live.FromLobby, false, "a refused group fixes nothing")

	-- A Squad group of 3 (leader pressed Start).
	local r = MatchRoster.New()
	assertEq(MatchRoster.Admit(r, 7, lobbyJoin({ 7, 8, 9 }, "Squad", T), false, 50), true, "first member")
	assertEq(r.Mode, "Squad", "mode kept")
	assertEq(MatchRoster.Admit(r, 8, lobbyJoin({ 7, 8, 9 }, "Squad", T), false, 51), true, "second member")
	assertEq(MatchRoster.Admit(r, 5, lobbyJoin({ 5 }, "Solo", "99999999-0000"), false, 52), false, "another group's ticket")
	assertEq(MatchRoster.Admit(r, 6, lobbyJoin({ 6 }, "Squad", T), false, 52), false, "same ticket, not a member")
	assertEq(MatchRoster.Admit(r, 4, {}, true, 52), false, "no lobby data refused once a group is set, even in Studio")
	-- Members with junk values are ignored.
	local junk = MatchRoster.ParseJoinData({ Members = { 1, "2", 0 / 0, math.huge, -3, 1.5, 1 }, TeleportData = { source = "lobby", mode = "Duo", ticket = T } }) :: any
	assertEq(#junk.Members, 1, "only valid, unique UserIds")
end)

runTest("0.8.0 match entry: Day 0 waits for the group (all in or timeout), then the composition uses who arrived", function()
	local T = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
	local WAIT = 20
	-- Everyone arrives: the hold ends at once.
	local r = MatchRoster.New()
	MatchRoster.Admit(r, 1, lobbyJoin({ 1, 2 }, "Duo", T), false, 0)
	assertEq(MatchRoster.IsHolding(r, 1, WAIT), true, "waiting for player 2")
	MatchRoster.Admit(r, 2, lobbyJoin({ 1, 2 }, "Duo", T), false, 3)
	assertEq(MatchRoster.IsHolding(r, 3, WAIT), false, "all arrived")
	-- Composition (the real registry) with both: Multiplayer, no companion.
	local reg = SurvivorRegistry.New()
	for _, uid in ipairs({ 1, 2 }) do
		assertEq(SurvivorRegistry.CheckMatchAdmission(reg, uid), true, "admitted before the lock")
		SurvivorRegistry.EnsureHumanSurvivor(reg, uid, "P" .. uid, Config, 0)
	end
	local mode = SurvivorRegistry.LockMatchComposition(reg, SurvivorRegistry.GetHumanParticipantCount(reg), Config)
	assertEq(mode, "Multiplayer", "duo plays multiplayer")
	assertEq(SurvivorRegistry.CheckMatchAdmission(reg, 3), false, "nobody new after the lock")
	assertEq(SurvivorRegistry.CheckMatchAdmission(reg, 2), true, "original member can rejoin")

	-- Duo partner never arrives: hold ends after WAIT, the leader plays Solo with the companion.
	local r2 = MatchRoster.New()
	MatchRoster.Admit(r2, 1, lobbyJoin({ 1, 2 }, "Duo", T), false, 100)
	assertEq(MatchRoster.IsHolding(r2, 100 + WAIT - 0.1, WAIT), true, "still waiting")
	assertEq(MatchRoster.IsHolding(r2, 100 + WAIT, WAIT), false, "timed out")
	assertEq(MatchRoster.IsHolding(r2, 100 + WAIT + 1, WAIT), false, "stays released")
	local reg2 = SurvivorRegistry.New()
	SurvivorRegistry.EnsureHumanSurvivor(reg2, 1, "P1", Config, 0)
	local mode2, companion = SurvivorRegistry.LockMatchComposition(reg2, SurvivorRegistry.GetHumanParticipantCount(reg2), Config)
	assertEq(mode2, "Solo", "alone: Solo")
	assertTrue(companion ~= nil, "Solo companion added")
	assertEq(MatchRoster.ArrivedCount(r2), 1, "one arrived")
	-- The late partner arriving during Day 0 is still a group member (admitted by the roster).
	assertEq(MatchRoster.Admit(r2, 2, lobbyJoin({ 1, 2 }, "Duo", T), false, 130), true, "late member is in the group")
end)

print(string.format("\nTest Summary: %d passed, %d failed", passed, failed))
if failed > 0 then
	process.exit(1)
end
