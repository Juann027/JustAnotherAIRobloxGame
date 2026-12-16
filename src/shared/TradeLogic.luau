--!strict
--[[
	TradeLogic.luau
	Pure Luau basic barter trading for Version 0.6.0.
	Exchanges actual stored Luxury items for finite survival supplies (Food, Water,
	Seeds, Materials) using InventoryLogic reservations & capacity checks.
	Prevents infinite trade loops, reserved-item trading, and item loss/duplication.
]]

local TradeLogic = {}

export type TradeState = {
	RemainingStock: { [string]: number },
}

function TradeLogic.New(config: any): TradeState
	local stock: { [string]: number } = {}
	local offers = config.Trading and config.Trading.Offers or {}
	for _, offer in ipairs(offers) do
		stock[offer.OfferId] = offer.MaxStock or 1
	end
	return {
		RemainingStock = stock,
	}
end

function TradeLogic.Reset(state: TradeState, config: any)
	state.RemainingStock = {}
	local offers = config.Trading and config.Trading.Offers or {}
	for _, offer in ipairs(offers) do
		state.RemainingStock[offer.OfferId] = offer.MaxStock or 1
	end
end

local function findOffer(config: any, offerId: string): any?
	local offers = config.Trading and config.Trading.Offers or {}
	for _, o in ipairs(offers) do
		if o.OfferId == offerId then
			return o
		end
	end
	return nil
end

-- C8 (0.7.3.1): destinations are the shelter containers that actually exist in the inventory
-- (today only the centralized base_storage); obsolete per-room container names were removed.
local function shelterContainerCandidates(invState: any): { string }
	local ids: { string } = {}
	for cid in pairs(invState.Containers) do
		table.insert(ids, cid)
	end
	table.sort(ids, function(a, b)
		if a == "base_storage" then
			return b ~= "base_storage"
		elseif b == "base_storage" then
			return false
		end
		return a < b
	end)
	return ids
end

local function findDestinationContainer(
	invLogic: any,
	invState: any,
	itemId: string,
	quantity: number,
	catalog: any,
	accessFilter: (string) -> boolean
): string?
	local def = catalog.Get(itemId)
	if not def then
		return nil
	end
	local candidates = shelterContainerCandidates(invState)

	for _, cid in ipairs(candidates) do
		if invState.Containers[cid] and accessFilter(cid) then
			if invLogic.CanContainerFitItem then
				local fits = invLogic.CanContainerFitItem(invState, cid, itemId, quantity, catalog)
				if fits then
					return cid
				end
			else
				local container = invState.Containers[cid]
				local used = invLogic.GetContainerUsedSlots(invState, cid, catalog)
				local neededSlots = math.ceil(quantity / math.max(1, def.StackLimit)) * (def.SlotCost or 1)
				if used + neededSlots <= container.Capacity then
					return cid
				end
			end
		end
	end
	return nil
end

function TradeLogic.ExecuteTrade(
	state: TradeState,
	offerId: string,
	invLogic: any,
	invState: any,
	shelterLogic: any,
	shelterState: any,
	catalog: any,
	config: any,
	matchState: any?
): (boolean, string)
	local offer = findOffer(config, offerId)
	if not offer then
		return false, "Unknown trade offer"
	end
	local stockLeft = state.RemainingStock[offerId] or 0
	if stockLeft <= 0 then
		return false, "Trader is out of stock for " .. offer.DisplayName
	end

	local accessFilter = shelterLogic.MakeContainerAccessFilter(shelterState, matchState)

	-- 1. Ensure destination storage has capacity BEFORE consuming payment!
	local destCid = findDestinationContainer(invLogic, invState, offer.ReceiveItemId, offer.ReceiveQuantity, catalog, accessFilter)
	if not destCid then
		return false, "No accessible shelter container has space for the traded items"
	end

	-- 2. Reserve payment item from accessible, unreserved shelter storage
	local reqs = {
		{ ItemId = offer.GiveItemId, Quantity = offer.GiveQuantity, Reusable = false },
	}
	local resOk, resMsg, resId = invLogic.ReserveResources(invState, "Trade: " .. offer.DisplayName, reqs, catalog, accessFilter)
	if not resOk or not resId then
		return false, "Trade requires accessible unreserved item: " .. resMsg
	end

	-- 3. Commit payment FIRST so a failed payment commit can NEVER leave free goods in storage!
	local comOk, comMsg = invLogic.CommitReservation(invState, resId, catalog, accessFilter)
	if not comOk then
		invLogic.ReleaseReservation(invState, resId)
		return false, "Trade commit failed: " .. comMsg
	end

	-- 4. Insert traded goods into pre-validated destination container; refund payment if insertion fails unexpectedly
	local addOk, addMsg = invLogic.AddItemToContainer(invState, destCid, offer.ReceiveItemId, offer.ReceiveQuantity, catalog)
	if not addOk then
		-- Deterministic rollback: refund payment into any accessible container
		local refundCid = findDestinationContainer(invLogic, invState, offer.GiveItemId, offer.GiveQuantity, catalog, accessFilter)
		if refundCid then
			invLogic.AddItemToContainer(invState, refundCid, offer.GiveItemId, offer.GiveQuantity, catalog)
		end
		return false, "Trade cancelled (storage full): " .. addMsg
	end

	state.RemainingStock[offerId] = stockLeft - 1
	return true, string.format("Traded %s (%d left in stock).", offer.DisplayName, state.RemainingStock[offerId])
end

function TradeLogic.GetOffersSummary(state: TradeState, config: any): { any }
	local out = {}
	local offers = config.Trading and config.Trading.Offers or {}
	for _, o in ipairs(offers) do
		table.insert(out, {
			OfferId = o.OfferId,
			DisplayName = o.DisplayName,
			GiveItemId = o.GiveItemId,
			GiveQuantity = o.GiveQuantity,
			ReceiveItemId = o.ReceiveItemId,
			ReceiveQuantity = o.ReceiveQuantity,
			RemainingStock = state.RemainingStock[o.OfferId] or 0,
			MaxStock = o.MaxStock or 1,
		})
	end
	return out
end

return TradeLogic
