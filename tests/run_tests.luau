--!strict
--[[
	tests/run_tests.luau
	Automated Luau logic test suite executed with Lune.
	Covers inventory capacity, duplicate pickup prevention, shelter transfer,
	independent food/water survival rules (including 2-day death), phase transitions,
	window protection, nighttime threat counterplay/failure, multiplayer stock consistency,
	and clean match restart.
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

-- 1. Inventory & Multi-client Pickup/Transfer Tests
runTest("Backpack capacity enforced and duplicate/invalid pickups rejected", function()
	local inv = InventoryLogic.New(Config.BackpackCapacity, ItemCatalog.Categories)

	-- Invalid item ID
	local okInvalid = InventoryLogic.TryPickup(inv, "p1", "pk_bad", "nonexistent_item", ItemCatalog)
	assertEq(okInvalid, false, "invalid item rejected")

	-- Valid pickup
	local ok1 = InventoryLogic.TryPickup(inv, "p1", "pk_1", "canned_beans", ItemCatalog)
	assertEq(ok1, true, "first pickup succeeds")

	-- Duplicate pickup by same player and another player
	local okDup1 = InventoryLogic.TryPickup(inv, "p1", "pk_1", "canned_beans", ItemCatalog)
	local okDup2 = InventoryLogic.TryPickup(inv, "p2", "pk_1", "canned_beans", ItemCatalog)
	assertEq(okDup1, false, "duplicate pickup by same player rejected")
	assertEq(okDup2, false, "duplicate pickup by second player rejected")

	-- Fill remaining 7 slots to hit 8-slot cap
	for i = 2, 8 do
		local ok = InventoryLogic.TryPickup(inv, "p1", "pk_" .. tostring(i), "water_bottle", ItemCatalog)
		assertEq(ok, true, "slot " .. tostring(i) .. " succeeds")
	end
	assertEq(InventoryLogic.GetBackpackCount(inv, "p1"), 8, "backpack at capacity 8")

	-- 9th pickup must fail
	local okOverflow = InventoryLogic.TryPickup(inv, "p1", "pk_9", "canned_soup", ItemCatalog)
	assertEq(okOverflow, false, "9th pickup rejected")
end)

runTest("Shelter transfer is atomic and consistent across 2 players", function()
	local inv = InventoryLogic.New(Config.BackpackCapacity, ItemCatalog.Categories)

	InventoryLogic.TryPickup(inv, "p1", "pk_1", "emergency_ration", ItemCatalog) -- Food +2
	InventoryLogic.TryPickup(inv, "p1", "pk_2", "water_bottle", ItemCatalog) -- Water +1
	InventoryLogic.TryPickup(inv, "p2", "pk_3", "water_gallon", ItemCatalog) -- Water +2
	InventoryLogic.TryPickup(inv, "p2", "pk_4", "toolbox", ItemCatalog) -- Tools +1

	local count1 = InventoryLogic.TransferBackpackToShelter(inv, "p1")
	assertEq(count1, 2, "p1 transferred 2 items")
	assertEq(InventoryLogic.GetBackpackCount(inv, "p1"), 0, "p1 backpack emptied")

	-- Second transfer with empty backpack does not duplicate
	local count1Again = InventoryLogic.TransferBackpackToShelter(inv, "p1")
	assertEq(count1Again, 0, "empty transfer returns 0")

	local count2 = InventoryLogic.TransferBackpackToShelter(inv, "p2")
	assertEq(count2, 2, "p2 transferred 2 items")

	assertEq(inv.ShelterStock.Food, 2, "shared Food stock = 2")
	assertEq(inv.ShelterStock.Water, 3, "shared Water stock = 3")
	assertEq(inv.ShelterStock.Tools, 1, "shared Tools stock = 1")

	local consumeOk = InventoryLogic.ConsumeShelterResource(inv, "Food", 1)
	assertEq(consumeOk, true, "consume 1 food succeeds")
	assertEq(inv.ShelterStock.Food, 1, "remaining Food = 1")

	local consumeTooMuch = InventoryLogic.ConsumeShelterResource(inv, "Food", 5)
	assertEq(consumeTooMuch, false, "cannot consume more than stock")
end)

-- 2. Independent Food/Water Survival Rules Tests
runTest("Missed food reduces MaxHealth by 30% independently of water and restores on eat", function()
	local s = SurvivalLogic.NewSurvivor(Config.Survival)

	-- Drink water only, miss food on Day 1
	local drinkOk = SurvivalLogic.ConsumeWater(s, Config.Survival)
	assertEq(drinkOk, true, "drink water succeeds")

	local res = SurvivalLogic.ResolveDayBoundary(s, Config.Survival)
	assertEq(res.MissedFood, true, "missed food recorded")
	assertEq(res.MissedWater, false, "water was satisfied")
	assertEq(res.Died, false, "alive after 1 missed food day")
	assertEq(s.MaxHealth, 70, "max health reduced by 30% to 70")
	assertEq(s.MaxStamina, 100, "max stamina untouched at 100")
	assertEq(s.ConsecutiveMissedFoodDays, 1, "1 consecutive missed food day")

	-- Eat on Day 2 restores MaxHealth cap and resets consecutive missed food
	local eatOk = SurvivalLogic.ConsumeFood(s, Config.Survival)
	assertEq(eatOk, true, "eat food succeeds")
	assertEq(s.MaxHealth, 100, "max health restored to 100")
	assertEq(s.ConsecutiveMissedFoodDays, 0, "missed food streak reset")
end)

runTest("Missed water reduces MaxStamina by 40% and 2 consecutive missed days cause death", function()
	local s = SurvivalLogic.NewSurvivor(Config.Survival)

	-- Day 1: Eat food, miss water
	SurvivalLogic.ConsumeFood(s, Config.Survival)
	local day1 = SurvivalLogic.ResolveDayBoundary(s, Config.Survival)
	assertEq(day1.Died, false, "alive after 1 missed water day")
	assertEq(s.MaxStamina, 60, "max stamina reduced by 40% to 60")
	assertEq(s.MaxHealth, 100, "max health stays 100")

	-- Day 2: Eat food, miss water again -> Death by dehydration
	SurvivalLogic.ConsumeFood(s, Config.Survival)
	local day2 = SurvivalLogic.ResolveDayBoundary(s, Config.Survival)
	assertEq(day2.Died, true, "died on 2nd consecutive missed water day")
	assertEq(s.IsAlive, false, "survivor is dead")
	assertTrue(string.find(tostring(s.DeathReason), "Dehydration") ~= nil, "death reason mentions Dehydration")
end)

runTest("2 consecutive missed food days cause death by starvation", function()
	local s = SurvivalLogic.NewSurvivor(Config.Survival)

	-- Day 1: Drink water, miss food
	SurvivalLogic.ConsumeWater(s, Config.Survival)
	SurvivalLogic.ResolveDayBoundary(s, Config.Survival)
	assertEq(s.IsAlive, true, "alive after day 1")

	-- Day 2: Drink water, miss food again
	SurvivalLogic.ConsumeWater(s, Config.Survival)
	local day2 = SurvivalLogic.ResolveDayBoundary(s, Config.Survival)
	assertEq(day2.Died, true, "died on 2nd consecutive missed food day")
	assertEq(s.IsAlive, false, "survivor dead")
	assertTrue(string.find(tostring(s.DeathReason), "Starvation") ~= nil, "death reason mentions Starvation")
end)

-- 3. Phase Transitions, Window Safety, Nighttime Threat & Reset Tests
runTest("Full Victory flow: DayZero -> Day -> Sunset -> Night (all windows covered) -> Victory", function()
	local m = MatchStateLogic.New(Config, false)
	assertEq(m.Phase, "DayZero", "starts in DayZero")
	assertEq(m.PhaseTimeRemaining, 60, "DayZero is 60s")

	-- Advance 60s -> Day
	local ev1 = MatchStateLogic.Step(m, 60, Config)
	assertEq(ev1.PhaseChangedTo, "Day", "transitions to Day")
	assertEq(m.DayNumber, 1, "DayNumber = 1")

	-- Cover both windows during Day
	assertEq(#MatchStateLogic.GetExposedRooms(m), 2, "2 rooms initially exposed")
	MatchStateLogic.InteractWindow(m, "living_room_window") -- Open -> Closed
	MatchStateLogic.InteractWindow(m, "living_room_window") -- Closed -> Covered
	MatchStateLogic.InteractWindow(m, "bedroom_window") -- Closed -> Covered
	assertEq(#MatchStateLogic.GetExposedRooms(m), 0, "0 rooms exposed after covering both")

	-- Advance Day -> Sunset
	local ev2 = MatchStateLogic.Step(m, Config.PhaseDurations.Day, Config)
	assertEq(ev2.PhaseChangedTo, "Sunset", "transitions to Sunset")

	-- Advance Sunset -> Night (resolves daily boundary once)
	local ev3 = MatchStateLogic.Step(m, Config.PhaseDurations.Sunset, Config)
	assertEq(ev3.PhaseChangedTo, "Night", "transitions to Night")
	assertEq(ev3.ResolveDailyBoundary, true, "daily boundary resolved at Sunset -> Night")

	-- Advance into Night past trigger delay -> KnockingBlocked since all windows covered
	local ev4 = MatchStateLogic.Step(m, Config.NightThreat.StandardTriggerDelay, Config)
	assertEq(ev4.ThreatEvent, "KnockingBlocked", "covered windows block threat with knocking")

	-- Finish knocking duration -> Repelled
	local ev5 = MatchStateLogic.Step(m, Config.NightThreat.BlockedKnockDuration, Config)
	assertEq(ev5.ThreatEvent, "Repelled", "threat repelled")

	-- Finish remaining night -> Victory
	local ev6 = MatchStateLogic.Step(m, Config.PhaseDurations.Night, Config)
	assertEq(ev6.MatchEnded, "Victory", "match ends in Victory")
	assertEq(m.Phase, "MatchEnd", "phase is MatchEnd")
end)

runTest("Nighttime exposed window threat can be countered in time", function()
	local m = MatchStateLogic.New(Config, true) -- DevFastMode
	MatchStateLogic.SetPhase(m, "Night", Config)

	-- Living Room is Open (exposed); step past DevTriggerDelay
	local ev1 = MatchStateLogic.Step(m, Config.NightThreat.DevTriggerDelay, Config)
	assertEq(ev1.ThreatEvent, "WarningStarted", "warning started for exposed window")
	assertEq(m.Threat.TargetWindowId, "living_room_window", "targets Open living room window first")

	-- Player reacts within grace window: Close then Cover
	local okClose = MatchStateLogic.InteractWindow(m, "living_room_window")
	assertEq(okClose, true, "closed window")
	local okCover = MatchStateLogic.InteractWindow(m, "living_room_window")
	assertEq(okCover, true, "covered window")
	assertEq(m.Threat.Status, "Repelled", "covering window repels active threat")
end)

runTest("Ignoring exposed window threat causes Defeat and Reset restores clean state", function()
	local m = MatchStateLogic.New(Config, true)
	MatchStateLogic.SetPhase(m, "Night", Config)

	MatchStateLogic.Step(m, Config.NightThreat.DevTriggerDelay, Config)
	assertEq(m.Threat.Status, "Warning", "threat warning active")

	local evBreach = MatchStateLogic.Step(m, Config.NightThreat.GraceDuration + 0.1, Config)
	assertEq(evBreach.ThreatEvent, "Breached", "threat breached")
	assertEq(evBreach.MatchEnded, "Defeat", "match ended in Defeat")
	assertEq(m.Outcome, "Defeat", "outcome is Defeat")

	-- Clean Reset
	local prevMatchId = m.MatchId
	MatchStateLogic.Reset(m, Config)
	assertEq(m.Phase, "DayZero", "reset back to DayZero")
	assertEq(m.Outcome, "None", "outcome cleared")
	assertEq(m.Threat.Status, "Inactive", "threat reset")
	assertEq(m.Windows.living_room_window.State, "Open", "living room window reset to Open")
	assertEq(m.Windows.bedroom_window.State, "Closed", "bedroom window reset to Closed")
	assertEq(m.MatchId, prevMatchId + 1, "MatchId incremented")
end)

print(string.format("\nTest Summary: %d passed, %d failed", passed, failed))
if failed > 0 then
	process.exit(1)
end
