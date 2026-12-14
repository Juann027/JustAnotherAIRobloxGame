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
local SurvivalLogic = require("../src/shared/SurvivalLogic")
local MatchStateLogic = require("../src/shared/MatchStateLogic")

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
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)

	InventoryLogic.TryPickupWorldItem(inv, "p1", "p1_1", "canned_beans", 2, ItemCatalog) -- 2 Food units
	InventoryLogic.TryPickupWorldItem(inv, "p1", "p1_2", "emergency_ration", 1, ItemCatalog) -- 2 Food units
	InventoryLogic.TryPickupWorldItem(inv, "p1", "p1_3", "water_bottle", 3, ItemCatalog) -- 3 Water units
	InventoryLogic.TryPickupWorldItem(inv, "p1", "p1_4", "toolbox", 1, ItemCatalog) -- 1 Tool
	InventoryLogic.TryPickupWorldItem(inv, "p1", "p1_5", "chocolate_bar", 2, ItemCatalog) -- 2 Luxury
	InventoryLogic.TryPickupWorldItem(inv, "p1", "p1_6", "wood_planks", 2, ItemCatalog) -- 2 Materials

	local bp = InventoryLogic.EnsurePlayer(inv, "p1")
	-- Attempt depositing toolbox into food_cabinet -> must be rejected
	local toolboxEntryId = ""
	for _, e in ipairs(bp.Entries) do
		if e.ItemId == "toolbox" then
			toolboxEntryId = e.EntryId
		end
	end
	local okWrongCat = InventoryLogic.TransferBackpackToContainer(inv, "p1", "food_cabinet", toolboxEntryId, 1, ItemCatalog)
	assertEq(okWrongCat, false, "toolbox rejected from food_cabinet")

	-- Deposit Food into food_cabinet, Water into water_container, Tools/Materials into tool_storage, Luxury into general_crate
	InventoryLogic.DepositAllBackpackToContainer(inv, "p1", "food_cabinet", ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "p1", "water_container", ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "p1", "tool_storage", ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "p1", "general_crate", ItemCatalog)

	assertEq(InventoryLogic.GetBackpackUsedSlots(inv, "p1", ItemCatalog), 0, "all items deposited into matching containers")
	assertEq(#inv.Containers.food_cabinet.Entries, 2, "food_cabinet retains 2 distinct item stacks")
	assertEq(#inv.Containers.water_container.Entries, 1, "water_container retains water_bottle stack")
	assertEq(#inv.Containers.tool_storage.Entries, 2, "tool_storage retains toolbox + wood_planks")
	assertEq(#inv.Containers.general_crate.Entries, 1, "general_crate retains chocolate_bar stack")

	-- Verify derived ShelterOverview matches exact stored items
	local overview = InventoryLogic.GetShelterOverview(inv, ItemCatalog)
	assertEq(overview.TotalByCategory.Food, 4, "derived Food = 4 (2 beans + 2 from emergency_ration)")
	assertEq(overview.TotalByCategory.Water, 3, "derived Water = 3")
	assertEq(overview.TotalByCategory.Tools, 1, "derived Tools = 1")
	assertEq(overview.TotalByCategory.Luxury, 2, "derived Luxury = 2")
	assertEq(overview.TotalByCategory.Materials, 2, "derived Materials = 2")
	assertTrue(overview.TotalTradeValue > 0, "derived trade value > 0")
end)

-- 4. Partial Withdrawals, Container->Container, Player->Player & Atomic Failure
runTest("Partial withdrawal, container-to-container, player-to-player transfers and failure consistency", function()
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
	InventoryLogic.TryPickupWorldItem(inv, "p1", "w1", "water_bottle", 3, ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "p1", "water_container", ItemCatalog)

	local waterEntry = inv.Containers.water_container.Entries[1]

	-- Partial container -> container transfer (1 of 3 water_bottle to refrigerator)
	local okMove = InventoryLogic.TransferContainerToContainer(
		inv,
		"water_container",
		"refrigerator",
		waterEntry.EntryId,
		1,
		ItemCatalog
	)
	assertEq(okMove, true, "moved 1 water_bottle to refrigerator")
	assertEq(inv.Containers.water_container.Entries[1].Quantity, 2, "2 left in water_container")
	assertEq(inv.Containers.refrigerator.Entries[1].Quantity, 1, "1 now in refrigerator")

	-- Failed over-quantity withdrawal leaves both unchanged
	local okTooMany = InventoryLogic.TransferContainerToBackpack(inv, "p1", "water_container", waterEntry.EntryId, 5, ItemCatalog)
	assertEq(okTooMany, false, "over-quantity withdrawal rejected")
	assertEq(inv.Containers.water_container.Entries[1].Quantity, 2, "source unchanged after failed withdraw")

	-- Partial withdraw 1 to p1, then Player -> Player transfer to p2
	assertEq(InventoryLogic.TransferContainerToBackpack(inv, "p1", "water_container", waterEntry.EntryId, 1, ItemCatalog), true, "p1 withdrew 1")
	local p1Entry = InventoryLogic.EnsurePlayer(inv, "p1").Entries[1]
	assertEq(InventoryLogic.TransferPlayerToPlayer(inv, "p1", "p2", p1Entry.EntryId, 1, ItemCatalog), true, "p1 gave 1 to p2")
	assertEq(InventoryLogic.GetBackpackUsedSlots(inv, "p1", ItemCatalog), 0, "p1 backpack empty")
	assertEq(InventoryLogic.GetBackpackUsedSlots(inv, "p2", ItemCatalog), 1, "p2 received water_bottle")
end)

-- 5. Portion-Preserving Food & Water Consumption
runTest("Consuming 1 ration from multi-portion items preserves remaining portions across storage and transfers", function()
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
	InventoryLogic.TryPickupWorldItem(inv, "p1", "er1", "emergency_ration", 1, ItemCatalog) -- 2 Food units
	InventoryLogic.TryPickupWorldItem(inv, "p1", "wg1", "water_gallon", 1, ItemCatalog) -- 2 Water units
	InventoryLogic.DepositAllBackpackToContainer(inv, "p1", "refrigerator", ItemCatalog)

	local foodEntry = inv.Containers.refrigerator.Entries[1]
	local waterEntry = inv.Containers.refrigerator.Entries[2]

	-- Consume 1 food portion from emergency_ration
	local okEat = InventoryLogic.ConsumeItemPortion(inv, "Container", "refrigerator", foodEntry.EntryId, "Food", ItemCatalog)
	assertEq(okEat, true, "eat 1 portion of emergency_ration")
	assertEq(foodEntry.Quantity, 1, "emergency_ration still present")
	assertEq(foodEntry.TopPortions, 1, "1 unused food portion preserved")

	-- Consume 1 water portion from water_gallon
	local okDrink = InventoryLogic.ConsumeItemPortion(inv, "Container", "refrigerator", waterEntry.EntryId, "Water", ItemCatalog)
	assertEq(okDrink, true, "drink 1 portion of water_gallon")
	assertEq(waterEntry.TopPortions, 1, "1 unused water portion preserved")

	local overview = InventoryLogic.GetShelterOverview(inv, ItemCatalog)
	assertEq(overview.TotalByCategory.Food, 1, "derived Food = 1 remaining")
	assertEq(overview.TotalByCategory.Water, 1, "derived Water = 1 remaining")

	-- Withdraw opened emergency_ration to backpack and verify remaining portion is preserved
	assertEq(InventoryLogic.TransferContainerToBackpack(inv, "p1", "refrigerator", foodEntry.EntryId, 1, ItemCatalog), true, "withdraw opened ration")
	local bpEntry = InventoryLogic.EnsurePlayer(inv, "p1").Entries[1]
	assertEq(bpEntry.TopPortions, 1, "opened ration preserved TopPortions=1 in backpack")

	-- Consuming final portion removes the item cleanly
	assertEq(InventoryLogic.ConsumeItemPortion(inv, "Backpack", "p1", bpEntry.EntryId, "Food", ItemCatalog), true, "consume final portion")
	assertEq(InventoryLogic.GetBackpackUsedSlots(inv, "p1", ItemCatalog), 0, "depleted item removed")
end)

-- 6. Resource Requirements & Reservations (Reusable Tools vs Consumable Materials)
runTest("Reservations lock items from withdrawal/consumption, release cleanly, and commit consumes only non-reusables", function()
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
	InventoryLogic.TryPickupWorldItem(inv, "p1", "tb1", "toolbox", 1, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "p1", "wp1", "wood_planks", 3, ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "p1", "tool_storage", ItemCatalog)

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
	local toolboxEntry = inv.Containers.tool_storage.Entries[1]
	local woodEntry = inv.Containers.tool_storage.Entries[2]
	assertEq(InventoryLogic.TransferContainerToBackpack(inv, "p1", "tool_storage", toolboxEntry.EntryId, 1, ItemCatalog), false, "reserved toolbox blocked from withdraw")
	-- Only 1 unreserved wood_plank can be withdrawn; attempting 2 must fail
	assertEq(InventoryLogic.TransferContainerToBackpack(inv, "p1", "tool_storage", woodEntry.EntryId, 2, ItemCatalog), false, "reserved wood blocked from withdraw")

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

	-- Deposit bat into weapon_storage, then both players attempt to withdraw it
	InventoryLogic.DepositAllBackpackToContainer(inv, "p1", "weapon_storage", ItemCatalog)
	local batEntry = inv.Containers.weapon_storage.Entries[1]
	local p2Take = InventoryLogic.TransferContainerToBackpack(inv, "p2", "weapon_storage", batEntry.EntryId, 1, ItemCatalog)
	local p1Take = InventoryLogic.TransferContainerToBackpack(inv, "p1", "weapon_storage", batEntry.EntryId, 1, ItemCatalog)
	assertEq(p2Take, true, "p2 wins withdrawal")
	assertEq(p1Take, false, "p1 rejected after item already withdrawn")
	assertEq(#inv.Containers.weapon_storage.Entries, 0, "weapon_storage empty")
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
	assertEq(MatchStateLogic.Step(m, 60, Config).PhaseChangedTo, "Day", "DayZero -> Day")
	MatchStateLogic.InteractWindow(m, "living_room_window")
	MatchStateLogic.InteractWindow(m, "living_room_window")
	MatchStateLogic.InteractWindow(m, "bedroom_window")
	assertEq(MatchStateLogic.Step(m, Config.PhaseDurations.Day, Config).PhaseChangedTo, "Sunset", "Day -> Sunset")
	local toNight = MatchStateLogic.Step(m, Config.PhaseDurations.Sunset, Config)
	assertEq(toNight.PhaseChangedTo, "Night", "Sunset -> Night")
	assertEq(toNight.ResolveDailyBoundary, true, "daily boundary resolved once")
	MatchStateLogic.Reset(m, Config)
	assertEq(m.Phase, "DayZero", "reset returns to DayZero")
end)

print(string.format("\nTest Summary: %d passed, %d failed", passed, failed))
if failed > 0 then
	process.exit(1)
end
