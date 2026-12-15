--!strict
--[[
	ProductionLogic.luau
	Pure Luau renewable Food (Garden) and Water (Water Collector) production systems
	for Version 0.5.0. Outputs real ItemCatalog items into InventoryLogic containers
	with capacity validation, room availability gating, labor & input validation,
	Farmer profession yield bonus, and single-clock Dawn progression.
]]

local ProductionLogic = {}

export type GardenPlot = {
	PlotId: string,
	GrowthDays: number,
	GrowthRequired: number,
	Status: "Growing" | "Ready",
	HasFarmerBonus: boolean,
}

export type ProductionState = {
	GardenPlots: { GardenPlot },
	NextPlotCounter: number,
	WaterCollector: {
		StoredWater: number,
		CollectionActive: boolean,
	},
	LastAdvancedDay: number,
}

function ProductionLogic.New(config: any): ProductionState
	local wcCfg = config.Production.WaterCollector
	return {
		GardenPlots = {},
		NextPlotCounter = 0,
		WaterCollector = {
			StoredWater = 0,
			CollectionActive = wcCfg.DefaultCollectionActive ~= false,
		},
		LastAdvancedDay = 1,
	}
end

function ProductionLogic.Reset(state: ProductionState, config: any)
	local wcCfg = config.Production.WaterCollector
	state.GardenPlots = {}
	state.NextPlotCounter = 0
	state.WaterCollector.StoredWater = 0
	state.WaterCollector.CollectionActive = wcCfg.DefaultCollectionActive ~= false
	state.LastAdvancedDay = 1
end

function ProductionLogic.GetGardenSpec(shelterState: any, config: any): (any?, number)
	local room = shelterState.Rooms.garden_area
	if not room or not room.IsUnlocked or room.Level <= 0 then
		return nil, 0
	end
	local lv = math.clamp(room.Level, 1, 3)
	return config.Production.Garden.Levels[lv], lv
end

function ProductionLogic.GetWaterCollectorSpec(shelterState: any, config: any): (any?, number)
	local room = shelterState.Rooms.water_collection_area
	if not room or not room.IsUnlocked or room.Level <= 0 then
		return nil, 0
	end
	local lv = math.clamp(room.Level, 1, 3)
	return config.Production.WaterCollector.Levels[lv], lv
end

-- Plant a Garden plot (requires Garden Lv>=1, free plot, 1 seed_packet, 1 accessible Water portion, 1E labor)
function ProductionLogic.PlantGardenPlot(
	state: ProductionState,
	shelterState: any,
	shelterLogic: any,
	inventoryLogic: any,
	inventoryState: any,
	regLogic: any,
	regState: any,
	contributorIds: { string },
	catalog: any,
	config: any,
	matchState: any?
): (boolean, string, GardenPlot?)
	local avail, availReason = shelterLogic.IsRoomFunctionallyAvailable(shelterState, "garden_area", matchState)
	if not avail then
		return false, "Garden unavailable: " .. availReason, nil
	end

	local lvSpec = ProductionLogic.GetGardenSpec(shelterState, config)
	if not lvSpec then
		return false, "Construct the Garden Area (Level 1) first", nil
	end
	if #state.GardenPlots >= lvSpec.MaxPlots then
		return false, string.format("All %d Garden plot(s) are already planted", lvSpec.MaxPlots), nil
	end

	local gCfg = config.Production.Garden
	local laborCost = gCfg.PlantLaborCost or 1
	local energyOk, energyMsg = regLogic.CanSpendEnergy(regState, contributorIds, laborCost, "Home")
	if not energyOk then
		return false, energyMsg, nil
	end

	local accessFilter = shelterLogic.MakeContainerAccessFilter(shelterState, matchState)
	-- Validate 1 seed_packet in accessible storage
	local seedReqs = { { ItemId = gCfg.SeedItemId, Quantity = 1, Reusable = false } }
	local seedOk = inventoryLogic.CheckRequirements(inventoryState, seedReqs, catalog, accessFilter)
	if not seedOk then
		return false, "Missing 1 Vegetable Seeds (seed_packet) in accessible storage", nil
	end

	-- Validate 1 accessible Water portion
	local waterCid, waterEid = inventoryLogic.FindConsumableInShelter(inventoryState, "Water", catalog, accessFilter)
	if not waterCid or not waterEid then
		return false, "Need 1 accessible Water ration to irrigate the Garden", nil
	end

	-- Atomically consume seed, water portion, and labor Energy
	local resOk, resMsg, resId = inventoryLogic.ReserveResources(inventoryState, "Plant Garden", seedReqs, catalog, accessFilter)
	if not resOk or not resId then
		return false, resMsg, nil
	end
	local comOk, comMsg = inventoryLogic.CommitReservation(inventoryState, resId, catalog, accessFilter)
	if not comOk then
		inventoryLogic.ReleaseReservation(inventoryState, resId)
		return false, comMsg, nil
	end

	local wOk, wMsg = inventoryLogic.ConsumeItemPortion(inventoryState, "Container", waterCid, waterEid, "Water", catalog)
	if not wOk then
		return false, wMsg, nil
	end

	local hasFarmer = regLogic.ContributorsHaveProfession(regState, contributorIds, "Farmer")
	local spendOk, spendMsg = regLogic.SpendEnergy(regState, contributorIds, laborCost, "ProductionWork", "garden_area", "Home")
	if not spendOk then
		return false, spendMsg, nil
	end

	state.NextPlotCounter += 1
	local plot: GardenPlot = {
		PlotId = string.format("plot_%03d", state.NextPlotCounter),
		GrowthDays = 0,
		GrowthRequired = gCfg.GrowthDaysRequired or 2,
		Status = "Growing",
		HasFarmerBonus = hasFarmer,
	}
	table.insert(state.GardenPlots, plot)
	return true, string.format(
		"Planted Garden plot %s (%d days to grow%s).",
		plot.PlotId,
		plot.GrowthRequired,
		if hasFarmer then ", Farmer +1 yield" else ""
	), plot
end

-- Harvest a Ready Garden plot into an accessible container (preserves plot if container is full or invalid!)
function ProductionLogic.HarvestGardenPlot(
	state: ProductionState,
	plotId: string,
	targetContainerId: string,
	shelterState: any,
	shelterLogic: any,
	inventoryLogic: any,
	inventoryState: any,
	catalog: any,
	config: any,
	matchState: any?
): (boolean, string, number)
	local avail, availReason = shelterLogic.IsRoomFunctionallyAvailable(shelterState, "garden_area", matchState)
	if not avail then
		return false, "Garden unavailable: " .. availReason, 0
	end
	local resolvedContainerId = targetContainerId
	if not inventoryState.Containers[resolvedContainerId] and inventoryState.Containers.base_storage then
		resolvedContainerId = "base_storage"
	end
	local contAcc, contReason = shelterLogic.IsContainerAccessible(shelterState, resolvedContainerId, matchState)
	if not contAcc then
		return false, "Target container inaccessible: " .. contReason, 0
	end

	local plotIdx: number? = nil
	for i, p in ipairs(state.GardenPlots) do
		if p.PlotId == plotId then
			plotIdx = i
			break
		end
	end
	if not plotIdx then
		return false, "Garden plot not found", 0
	end
	local plot = state.GardenPlots[plotIdx]
	if plot.Status ~= "Ready" then
		return false, string.format("Plot is still growing (%d / %d days)", plot.GrowthDays, plot.GrowthRequired), 0
	end

	local lvSpec = ProductionLogic.GetGardenSpec(shelterState, config)
	local gCfg = config.Production.Garden
	local yield = (if lvSpec then lvSpec.BaseYield else 2) + (if plot.HasFarmerBonus then (gCfg.FarmerYieldBonus or 1) else 0)

	local addOk, addMsg = inventoryLogic.AddItemToContainer(inventoryState, resolvedContainerId, gCfg.OutputItemId, yield, catalog)
	if not addOk then
		return false, "Cannot harvest into container: " .. addMsg, 0
	end

	table.remove(state.GardenPlots, plotIdx)
	return true, string.format("Harvested %d Fresh Vegetables (%s).", yield, addMsg), yield
end

-- Transfer collected water from Water Collector internal storage into an accessible Water container
function ProductionLogic.CollectWaterToContainer(
	state: ProductionState,
	targetContainerId: string,
	requestedAmount: number,
	shelterState: any,
	shelterLogic: any,
	inventoryLogic: any,
	inventoryState: any,
	catalog: any,
	config: any,
	matchState: any?
): (boolean, string, number)
	local avail, availReason = shelterLogic.IsRoomFunctionallyAvailable(shelterState, "water_collection_area", matchState)
	if not avail then
		return false, "Water Collector unavailable: " .. availReason, 0
	end
	local resolvedContainerId = targetContainerId
	if not inventoryState.Containers[resolvedContainerId] and inventoryState.Containers.base_storage then
		resolvedContainerId = "base_storage"
	end
	local contAcc, contReason = shelterLogic.IsContainerAccessible(shelterState, resolvedContainerId, matchState)
	if not contAcc then
		return false, "Target container inaccessible: " .. contReason, 0
	end

	if typeof(requestedAmount) ~= "number" or requestedAmount < 1 or math.floor(requestedAmount) ~= requestedAmount then
		return false, "Invalid water collection quantity", 0
	end
	if state.WaterCollector.StoredWater < requestedAmount then
		return false, string.format("Only %d water unit(s) available in Water Collector", state.WaterCollector.StoredWater), 0
	end

	local wcCfg = config.Production.WaterCollector
	local addOk, addMsg = inventoryLogic.AddItemToContainer(inventoryState, resolvedContainerId, wcCfg.OutputItemId, requestedAmount, catalog)
	if not addOk then
		-- Preserve collected water inside facility when destination is full!
		return false, "Cannot transfer water: " .. addMsg, 0
	end

	state.WaterCollector.StoredWater -= requestedAmount
	return true, string.format("Collected %d water into storage (%d left in collector).", requestedAmount, state.WaterCollector.StoredWater), requestedAmount
end

-- Single-clock Dawn advancement: grows planted crops and runs Water Collector once per new day
function ProductionLogic.AdvanceDayAtDawn(
	state: ProductionState,
	dayNumber: number,
	shelterState: any,
	shelterLogic: any,
	config: any,
	matchState: any?
): { ReadyPlots: number, WaterAdded: number }
	local summary = { ReadyPlots = 0, WaterAdded = 0 }
	if dayNumber <= state.LastAdvancedDay then
		return summary
	end
	state.LastAdvancedDay = dayNumber

	-- 1. Garden growth
	if shelterLogic.IsRoomFunctionallyAvailable(shelterState, "garden_area", matchState) then
		for _, plot in ipairs(state.GardenPlots) do
			if plot.Status == "Growing" then
				plot.GrowthDays += 1
				if plot.GrowthDays >= plot.GrowthRequired then
					plot.Status = "Ready"
					summary.ReadyPlots += 1
				end
			end
		end
	end

	-- 2. Water Collector
	local wcSpec = ProductionLogic.GetWaterCollectorSpec(shelterState, config)
	if
		wcSpec
		and state.WaterCollector.CollectionActive
		and shelterLogic.IsRoomFunctionallyAvailable(shelterState, "water_collection_area", matchState)
	then
		local before = state.WaterCollector.StoredWater
		state.WaterCollector.StoredWater = math.min(wcSpec.InternalCapacity, before + wcSpec.DailyYield)
		summary.WaterAdded = state.WaterCollector.StoredWater - before
	end

	return summary
end

return ProductionLogic
