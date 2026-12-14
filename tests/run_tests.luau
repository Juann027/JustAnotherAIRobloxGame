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

	-- Night exposure on Living Room window makes Living Room and its tool_storage inaccessible when Horror Threats are enabled
	m.SupernaturalThreatsEnabled = true
	MatchStateLogic.SetPhase(m, "Night", Config)
	assertEq(ShelterLogic.IsRoomExposed(sh, "living_room", m), true, "living_room exposed at night")
	assertEq(ShelterLogic.IsRoomFunctionallyAvailable(sh, "living_room", m), false, "exposed room unavailable at night")
	assertEq(ShelterLogic.IsContainerAccessible(sh, "tool_storage", m), false, "tool_storage gated by living_room exposure")

	-- Covering Living Room window restores availability via single source of truth
	MatchStateLogic.InteractWindow(m, "living_room_window") -- Open -> Closed
	MatchStateLogic.InteractWindow(m, "living_room_window") -- Closed -> Covered
	assertEq(ShelterLogic.IsContainerAccessible(sh, "tool_storage", m), true, "tool_storage accessible once window covered")
end)

runTest("Unavailable room blocks container access & reservation commit without losing stored items", function()
	local sh = ShelterLogic.New(Config)
	local inv = InventoryLogic.New(Config.BackpackCapacity, Config.Containers)
	local m = MatchStateLogic.New(Config, true)
	MatchStateLogic.SetPhase(m, "Day", Config)

	InventoryLogic.TryPickupWorldItem(inv, "p1", "f1", "canned_beans", 2, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "p1", "w1", "wood_planks", 2, ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "p1", "food_cabinet", ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "p1", "general_crate", ItemCatalog)

	local filter = ShelterLogic.MakeContainerAccessFilter(sh, m)
	local resOk, _, resId = InventoryLogic.ReserveResources(
		inv,
		"Kitchen Wood Task",
		{ { ItemId = "wood_planks", Quantity = 1, Reusable = false } },
		ItemCatalog,
		filter
	)
	assertEq(resOk, true, "reserved wood in general_crate")

	-- Make Kitchen Unusable -> containers become inaccessible, items preserved, commit blocked
	ShelterLogic.SetRoomCondition(sh, "kitchen", "Unusable")
	local ovBlocked = InventoryLogic.GetShelterOverview(inv, ItemCatalog, filter)
	assertEq(ovBlocked.TotalByCategory.Food, 2, "Total Food still 2 (never deleted)")
	assertEq(ovBlocked.AccessibleByCategory.Food, 0, "Accessible Food = 0 while kitchen unusable")
	assertEq(ovBlocked.InaccessibleByCategory.Food, 2, "Inaccessible Food = 2")
	local cid = InventoryLogic.FindConsumableInShelter(inv, "Food", ItemCatalog, filter)
	assertEq(cid, nil, "FindConsumableInShelter skips inaccessible kitchen")
	local commitBlocked = InventoryLogic.CommitReservation(inv, resId :: string, ItemCatalog, filter)
	assertEq(commitBlocked, false, "CommitReservation rejected while room unavailable")

	-- Restore Kitchen -> items and reservation commit work cleanly again
	ShelterLogic.SetRoomCondition(sh, "kitchen", "Intact")
	local ovRestored = InventoryLogic.GetShelterOverview(inv, ItemCatalog, filter)
	assertEq(ovRestored.AccessibleByCategory.Food, 2, "Food accessible again after restore")
	assertEq(ovRestored.InaccessibleByCategory.Food, 0, "Inaccessible Food = 0")
	assertEq(InventoryLogic.CommitReservation(inv, resId :: string, ItemCatalog, filter), true, "commit succeeds after restore")

	-- Capacity reduction never destroys overflow items
	InventoryLogic.SetContainerCapacity(inv, "food_cabinet", 1)
	assertEq(#inv.Containers.food_cabinet.Entries, 1, "existing entry preserved on capacity reduction")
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
	InventoryLogic.DepositAllBackpackToContainer(inv, "p1", "tool_storage", ItemCatalog)

	-- Non-host rejected
	local nonHostOk = ShelterLogic.ApplyUpgrade(sh, InventoryLogic, inv, "general_storage_expansion", "p2", ItemCatalog, Config, m)
	assertEq(nonHostOk, false, "non-host rejected from structural upgrade")

	-- Host applies General Storage Expansion Lv1
	local baseCap = inv.Containers.general_crate.Capacity
	local upgOk = ShelterLogic.ApplyUpgrade(sh, InventoryLogic, inv, "general_storage_expansion", "p1", ItemCatalog, Config, m)
	assertEq(upgOk, true, "host upgrade Lv1 succeeds")
	assertEq(inv.Containers.general_crate.Capacity, baseCap + 4, "general_crate capacity increased by +4")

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
	assertEq(inv.Containers.general_crate.Capacity, baseCap, "general_crate capacity reset to base")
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
	InventoryLogic.DepositAllBackpackToContainer(inv, "101", "tool_storage", ItemCatalog)

	-- Companion performs General Storage Expansion Lv1 (2E)
	local upg1Ok = ShelterLogic.ApplyUpgrade(
		sh, InventoryLogic, inv, "general_storage_expansion", "101", ItemCatalog, Config, m,
		SurvivorRegistry, reg, { compId }
	)
	assertEq(upg1Ok, true, "NPC completes storage expansion Lv1")
	assertEq((comp :: any).RemainingEnergy, 2, "companion spent 2E (4 -> 2)")
	assertEq(inv.Containers.general_crate.Capacity, 20, "general_crate expanded 16 -> 20")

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
	assertEq(inv.Containers.general_crate.Capacity, 24, "general_crate expanded 20 -> 24")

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
	InventoryLogic.DepositAllBackpackToContainer(inv, "101", "tool_storage", ItemCatalog)

	-- Unlock Pantry (Lv 0 -> 1, 3E)
	local pOk, _, p1 = ShelterLogic.StartConstructionProject(sh, InventoryLogic, inv, "RoomUpgrade", "pantry", "101", ItemCatalog, Config, m)
	assertEq(pOk, true, "start pantry unlock project")
	assertEq(ShelterLogic.ContributeProjectLabor(sh, InventoryLogic, inv, (p1 :: any).ProjectId, { human.SurvivorId }, nil, ItemCatalog, Config, m, SurvivorRegistry, reg), true, "complete pantry Lv 1")
	assertEq(sh.Rooms.pantry.Level, 1, "pantry is now Lv 1")
	assertEq(sh.Rooms.pantry.IsUnlocked, true, "pantry unlocked")

	-- Upgrade Pantry Lv 1 -> Lv 2 (4E, renew Energy at Dawn Day 2)
	SurvivorRegistry.RenewDailyEnergyAtDawn(reg, 2, Config)
	local p2Ok, _, p2 = ShelterLogic.StartConstructionProject(sh, InventoryLogic, inv, "RoomUpgrade", "pantry", "101", ItemCatalog, Config, m)
	assertEq(p2Ok, true, "start pantry Lv 2")
	assertEq(ShelterLogic.ContributeProjectLabor(sh, InventoryLogic, inv, (p2 :: any).ProjectId, { human.SurvivorId }, nil, ItemCatalog, Config, m, SurvivorRegistry, reg), true, "complete pantry Lv 2")
	assertEq(sh.Rooms.pantry.Level, 2, "pantry is now Lv 2")
	assertEq(inv.Containers.pantry_shelves.Capacity, 12, "pantry_shelves expanded 8 -> 12")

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
	InventoryLogic.DepositAllBackpackToContainer(inv, "101", "tool_storage", ItemCatalog)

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

	-- Make living_room Unusable -> tool_storage becomes inaccessible -> project pauses safely without deleting items
	ShelterLogic.SetRoomCondition(sh, "living_room", "Unusable")
	local pausedOk = ShelterLogic.ContributeProjectLabor(sh, InventoryLogic, inv, pid, { human.SurvivorId }, nil, ItemCatalog, Config, m, SurvivorRegistry, reg)
	assertEq(pausedOk, false, "progress blocked while reserved container room is unavailable")
	assertEq((proj :: any).Status, "Paused", "project status set to Paused")
	assertEq(human.RemainingEnergy, 4, "no Energy spent on paused project")

	-- Restore living_room -> finish remaining 1E -> workshop unlocked, materials consumed ONCE, toolbox preserved
	ShelterLogic.SetRoomCondition(sh, "living_room", "Intact")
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
	InventoryLogic.DepositAllBackpackToContainer(inv, "101", "tool_storage", ItemCatalog)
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

	-- Supply seeds, water, and unlock Garden Lv 1 + Water Collector Lv 1
	ShelterLogic.UnlockRoom(sh, "garden_area")
	ShelterLogic.UnlockRoom(sh, "water_collection_area")
	InventoryLogic.TryPickupWorldItem(inv, "101", "sp1", "seed_packet", 2, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "101", "wb1", "water_bottle", 2, ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "101", "general_crate", ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "101", "water_container", ItemCatalog)

	-- Plant Garden Plot 1 (consumes 1 seed_packet, 1 water, 1E)
	local plantOk, _, plot1 = ProductionLogic.PlantGardenPlot(prod, sh, ShelterLogic, InventoryLogic, inv, SurvivorRegistry, reg, { human.SurvivorId }, ItemCatalog, Config, m)
	assertEq(plantOk, true, "planted Garden Plot 1")
	assertEq(human.RemainingEnergy, 3, "planting spent 1E")
	assertEq(InventoryLogic.GetShelterOverview(inv, ItemCatalog).TotalByCategory.Water, 1, "planting consumed 1 water")

	-- Advance Day 2 (Dawn): Garden grows 1/2, Water Collector gathers 2 water
	local day2Summary = ProductionLogic.AdvanceDayAtDawn(prod, 2, sh, ShelterLogic, Config, m)
	assertEq(day2Summary.WaterAdded, 2, "Water Collector gathered 2 water on Day 2")
	assertEq((plot1 :: any).Status, "Growing", "Garden Plot 1 still growing after 1 day")

	-- Advance Day 3 (Dawn): Garden reaches Ready (2/2), Water Collector hits internal cap (4/4)
	ProductionLogic.AdvanceDayAtDawn(prod, 3, sh, ShelterLogic, Config, m)
	assertEq((plot1 :: any).Status, "Ready", "Garden Plot 1 ready on Day 3")
	assertEq(prod.WaterCollector.StoredWater, 4, "Water Collector capped at 4")

	-- Harvest Garden Plot 1 into food_cabinet -> produces 2 fresh_vegetables (2 Food portions)
	local harvOk, _, yieldCount = ProductionLogic.HarvestGardenPlot(prod, (plot1 :: any).PlotId, "food_cabinet", sh, ShelterLogic, InventoryLogic, inv, ItemCatalog, Config, m)
	assertEq(harvOk, true, "harvested Garden Plot 1")
	assertEq(yieldCount, 2, "base Lv1 yield = 2 fresh_vegetables")
	assertEq(InventoryLogic.GetShelterOverview(inv, ItemCatalog).TotalByCategory.Food, 2, "2 fresh_vegetables = 2 Food units")

	-- Consume produced fresh_vegetables via existing InventoryLogic + SurvivalLogic
	local cid, eid = InventoryLogic.FindConsumableInShelter(inv, "Food", ItemCatalog)
	assertTrue(cid == "food_cabinet" and eid ~= nil, "found fresh_vegetables in food_cabinet")
	assertEq(InventoryLogic.ConsumeItemPortion(inv, "Container", cid :: string, eid :: string, "Food", ItemCatalog), true, "consumed 1 portion of fresh_vegetables")
	assertEq(InventoryLogic.GetShelterOverview(inv, ItemCatalog).TotalByCategory.Food, 1, "1 Food portion remains (unused portion preserved)")

	-- Collect Water from Water Collector into water_container (4 collected_water)
	local colOk, _, collected = ProductionLogic.CollectWaterToContainer(prod, "water_container", 4, sh, ShelterLogic, InventoryLogic, inv, ItemCatalog, Config, m)
	assertEq(colOk, true, "transferred 4 collected_water to water_container")
	assertEq(collected, 4, "collected 4 units")
	assertEq(prod.WaterCollector.StoredWater, 0, "collector emptied")
	assertEq(InventoryLogic.GetShelterOverview(inv, ItemCatalog).TotalByCategory.Water, 5, "1 existing + 4 collected_water = 5 Water units")

	-- Test Farmer +1 yield bonus on planting -> harvesting
	local farmer = SurvivorRegistry.EnsureHumanSurvivor(reg, 202, "FarmerP2", Config, 3)
	farmer.Profession = "Farmer"
	local fPlantOk, _, plot2 = ProductionLogic.PlantGardenPlot(prod, sh, ShelterLogic, InventoryLogic, inv, SurvivorRegistry, reg, { farmer.SurvivorId }, ItemCatalog, Config, m)
	assertEq(fPlantOk, true, "Farmer planted Plot 2")
	assertEq((plot2 :: any).HasFarmerBonus, true, "Plot 2 tagged with Farmer bonus")
	ProductionLogic.AdvanceDayAtDawn(prod, 4, sh, ShelterLogic, Config, m)
	ProductionLogic.AdvanceDayAtDawn(prod, 5, sh, ShelterLogic, Config, m)
	local fHarvOk, _, fYield = ProductionLogic.HarvestGardenPlot(prod, (plot2 :: any).PlotId, "food_cabinet", sh, ShelterLogic, InventoryLogic, inv, ItemCatalog, Config, m)
	assertEq(fHarvOk, true, "Farmer harvested Plot 2")
	assertEq(fYield, 3, "Farmer bonus yields 3 fresh_vegetables")
end)

-- 12. Version 0.6.0 Playable Survival Sandbox Tests
runTest("Natural 3-day & 7-day multi-day progression in Sandbox mode (no supernatural threats, natural Dawn transitions)", function()
	local m = MatchStateLogic.New(Config, true, "ThreeDay")
	assertEq(m.SupernaturalThreatsEnabled, false, "supernatural threats disabled by default in 0.6.0 Sandbox")
	assertEq(m.TargetDays, 3, "ThreeDay mode targets 3 days")

	-- DayZero -> Day 1
	assertEq(MatchStateLogic.Step(m, 30, Config).PhaseChangedTo, "Day", "DayZero -> Day 1")
	assertEq(m.DayNumber, 1, "Day 1")

	-- Day 1 -> Sunset -> Night 1 -> Natural Dawn Day 2 (NO AdvanceDevDay!)
	assertEq(MatchStateLogic.Step(m, 40, Config).PhaseChangedTo, "Sunset", "Day 1 -> Sunset")
	local dusk1 = MatchStateLogic.Step(m, 20, Config)
	assertEq(dusk1.PhaseChangedTo, "Night", "Sunset -> Night 1")
	assertEq(dusk1.ResolveDailyBoundary, true, "Day 1 boundary resolved once")

	-- Night 1 in Sandbox mode: open windows MUST NOT trigger threats or defeat
	local midNight = MatchStateLogic.Step(m, 3, Config)
	assertEq(midNight.ThreatEvent, nil, "no supernatural threat in Sandbox mode")
	assertEq(midNight.MatchEnded, nil, "no window breach defeat in Sandbox mode")

	local dawn2 = MatchStateLogic.Step(m, 10, Config)
	assertEq(dawn2.DawnStarted, true, "Night 1 -> natural Dawn Day 2")
	assertEq(dawn2.NewDayNumber, 2, "DayNumber incremented to 2")
	assertEq(m.Phase, "Day", "returned to Day phase")

	-- Day 2 -> Night 2 -> Dawn Day 3 -> Night 3 -> Victory!
	MatchStateLogic.Step(m, 40, Config) -- Sunset 2
	MatchStateLogic.Step(m, 20, Config) -- Night 2
	local dawn3 = MatchStateLogic.Step(m, 10, Config)
	assertEq(dawn3.DawnStarted, true, "Night 2 -> natural Dawn Day 3")
	assertEq(m.DayNumber, 3, "Day 3")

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

	-- Supply only 1 Food and 2 Water (1 reserved Water -> only 1 accessible unreserved Water!)
	InventoryLogic.TryPickupWorldItem(inv, "101", "f1", "canned_beans", 1, ItemCatalog)
	InventoryLogic.TryPickupWorldItem(inv, "101", "w1", "water_bottle", 2, ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "101", "food_cabinet", ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "101", "water_container", ItemCatalog)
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

	-- Store 2 chocolate_bar in general_crate, reserve 1 of them
	InventoryLogic.TryPickupWorldItem(inv, "101", "c1", "chocolate_bar", 2, ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "101", "general_crate", ItemCatalog)
	InventoryLogic.ReserveResources(inv, "Keep Choc", { { ItemId = "chocolate_bar", Quantity = 1, Reusable = false } }, ItemCatalog)

	-- Trade 1 unreserved chocolate_bar -> 2 canned_beans (succeeds)
	local ok1 = TradeLogic.ExecuteTrade(tr, "barter_choc_food", InventoryLogic, inv, ShelterLogic, sh, ItemCatalog, Config, m)
	assertEq(ok1, true, "bartered 1 unreserved chocolate_bar for 2 canned_beans")
	assertEq(InventoryLogic.GetShelterOverview(inv, ItemCatalog).TotalByCategory.Food, 2, "2 canned_beans stored in shelter")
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

	-- Sprint until exhausted (100 / 18 = ~5.6s)
	local sprinting = SurvivalLogic.StepStamina(s, 3.0, true, Config.Stamina)
	assertEq(sprinting, true, "actively sprinting with stamina > 0")
	assertTrue(s.Stamina < 50, "stamina drained during sprint")

	SurvivalLogic.StepStamina(s, 4.0, true, Config.Stamina)
	assertEq(s.Stamina, 0, "stamina hit 0")
	assertEq(s.IsExhausted, true, "marked exhausted at 0 stamina")

	-- Attempting to sprint at 12 stamina (< 20 threshold) must stay blocked
	SurvivalLogic.StepStamina(s, 1.0, false, Config.Stamina) -- +12 -> 12
	local blockedSprint = SurvivalLogic.StepStamina(s, 0.5, true, Config.Stamina)
	assertEq(blockedSprint, false, "cannot sprint while exhausted below threshold")

	-- Recover above 20 -> exhaustion clears
	SurvivalLogic.StepStamina(s, 1.0, false, Config.Stamina)
	assertEq(s.IsExhausted, false, "exhaustion cleared once above threshold")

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
	InventoryLogic.DepositAllBackpackToContainer(inv, "101", "food_cabinet", ItemCatalog)
	InventoryLogic.DepositAllBackpackToContainer(inv, "101", "water_container", ItemCatalog)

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

print(string.format("\nTest Summary: %d passed, %d failed", passed, failed))
if failed > 0 then
	process.exit(1)
end
