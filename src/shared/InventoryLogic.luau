--!strict
--[[
	InventoryLogic.luau
	Pure Luau server-authoritative inventory and shared shelter stock logic.
	Handles backpack capacity enforcement, duplicate pickup prevention,
	atomic backpack-to-shelter transfers, and stock consumption.
]]

local InventoryLogic = {}

export type BackpackSlot = {
	ItemId: string,
	Category: string,
	Units: number,
	DisplayName: string,
}

export type InventoryState = {
	MaxSlots: number,
	PlayerBackpacks: { [string]: { BackpackSlot } }, -- keyed by playerKey (e.g. tostring(UserId))
	ClaimedPickups: { [string]: boolean },
	ShelterStock: { [string]: number }, -- keyed by Category: Food, Water, Tools, Weapons, Luxury
	ShelterItemsDeposited: number,
}

export type ItemCatalogLike = {
	Categories: { string },
	Get: (itemId: string) -> any?,
}

function InventoryLogic.New(maxSlots: number, categories: { string }): InventoryState
	local stock: { [string]: number } = {}
	for _, cat in ipairs(categories) do
		stock[cat] = 0
	end
	return {
		MaxSlots = maxSlots,
		PlayerBackpacks = {},
		ClaimedPickups = {},
		ShelterStock = stock,
		ShelterItemsDeposited = 0,
	}
end

function InventoryLogic.EnsurePlayer(state: InventoryState, playerKey: string): { BackpackSlot }
	if not state.PlayerBackpacks[playerKey] then
		state.PlayerBackpacks[playerKey] = {}
	end
	return state.PlayerBackpacks[playerKey]
end

function InventoryLogic.RemovePlayer(state: InventoryState, playerKey: string)
	state.PlayerBackpacks[playerKey] = nil
end

function InventoryLogic.GetBackpackCount(state: InventoryState, playerKey: string): number
	local backpack = state.PlayerBackpacks[playerKey]
	if not backpack then
		return 0
	end
	return #backpack
end

function InventoryLogic.TryPickup(
	state: InventoryState,
	playerKey: string,
	pickupId: string,
	itemId: string,
	catalog: ItemCatalogLike
): (boolean, string)
	if pickupId == "" then
		return false, "Invalid pickup ID"
	end

	if state.ClaimedPickups[pickupId] then
		return false, "Item already collected"
	end

	local itemDef = catalog.Get(itemId)
	if not itemDef then
		return false, "Unknown item ID"
	end

	local backpack = InventoryLogic.EnsurePlayer(state, playerKey)
	if #backpack >= state.MaxSlots then
		return false, "Backpack is full"
	end

	-- Atomically claim pickup before inserting into backpack
	state.ClaimedPickups[pickupId] = true
	table.insert(backpack, {
		ItemId = itemDef.Id,
		Category = itemDef.Category,
		Units = itemDef.Units,
		DisplayName = itemDef.DisplayName,
	})

	return true, "Collected " .. itemDef.DisplayName
end

function InventoryLogic.TransferBackpackToShelter(state: InventoryState, playerKey: string): (number, { [string]: number })
	local backpack = state.PlayerBackpacks[playerKey]
	local addedByCategory: { [string]: number } = {}
	if not backpack or #backpack == 0 then
		return 0, addedByCategory
	end

	local transferredCount = #backpack
	for _, slot in ipairs(backpack) do
		local current = state.ShelterStock[slot.Category] or 0
		state.ShelterStock[slot.Category] = current + slot.Units
		addedByCategory[slot.Category] = (addedByCategory[slot.Category] or 0) + slot.Units
	end

	-- Clear backpack only after every item has been credited
	state.PlayerBackpacks[playerKey] = {}
	state.ShelterItemsDeposited += transferredCount
	return transferredCount, addedByCategory
end

function InventoryLogic.ConsumeShelterResource(state: InventoryState, category: string, amount: number): (boolean, string)
	if amount <= 0 then
		return false, "Invalid amount"
	end
	local current = state.ShelterStock[category] or 0
	if current < amount then
		return false, "Not enough " .. category .. " in shelter stock"
	end
	state.ShelterStock[category] = current - amount
	return true, "Consumed " .. tostring(amount) .. " " .. category
end

function InventoryLogic.Reset(state: InventoryState, categories: { string })
	for playerKey in pairs(state.PlayerBackpacks) do
		state.PlayerBackpacks[playerKey] = {}
	end
	state.ClaimedPickups = {}
	for _, cat in ipairs(categories) do
		state.ShelterStock[cat] = 0
	end
	state.ShelterItemsDeposited = 0
end

return InventoryLogic
