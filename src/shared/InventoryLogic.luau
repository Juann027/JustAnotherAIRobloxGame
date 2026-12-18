--!strict
--[[
	InventoryLogic.luau
	Pure Luau server-authoritative item-based inventory, shelter container,
	physical drop, player-to-player transfer, portion-preserving consumption,
	and resource reservation engine for Version 0.2.0.

	Single source of truth:
	- Every item lives in either a PlayerBackpack, a Shelter Container, or DroppedItems.
	- Aggregate category totals (Food, Water, Tools, Weapons, Luxury, Materials)
	  are always derived from the actual stored items and their remaining portions.
	- Reservations reference specific (ContainerId, EntryId) allocations so reserved
	  items cannot be withdrawn, transferred, or consumed until released or committed.
]]

local InventoryLogic = {}

export type ItemStack = {
	EntryId: string, -- Unique per entry; preserved as unique instance ID for non-stackables
	ItemId: string,
	Quantity: number, -- Integer >= 1
	TopPortions: number?, -- Nil when top item is full; 1..(ResourceUnits - 1) when partially consumed
}

export type StorageContainer = {
	Id: string,
	DisplayName: string,
	RoomId: string?,
	BaseCapacity: number,
	Capacity: number,
	AllowedCategories: { string }?,
	Entries: { ItemStack },
}

export type PlayerBackpack = {
	PlayerKey: string,
	Capacity: number,
	Entries: { ItemStack },
}

export type DroppedWorldItem = {
	DropId: string,
	ItemId: string,
	Quantity: number,
	TopPortions: number?,
	EntryId: string?, -- Preserves unique instance identity for non-stackables
}

export type ReservationRequirement = {
	ItemId: string?,
	Category: string?,
	Tag: string?,
	Quantity: number,
	Reusable: boolean?, -- True for reusable tools (locked while reserved, kept on commit)
}

export type ReservedAllocation = {
	ContainerId: string,
	EntryId: string,
	ItemId: string,
	Quantity: number,
	Reusable: boolean,
}

export type Reservation = {
	ReservationId: string,
	Label: string,
	Allocations: { ReservedAllocation },
}

export type ContainerConfigSpec = {
	Id: string,
	DisplayName: string,
	RoomId: string?,
	Capacity: number,
	AllowedCategories: { string }?,
}

export type ContainerAccessPredicate = (containerId: string) -> boolean

export type InventoryState = {
	DefaultBackpackCapacity: number,
	PlayerBackpacks: { [string]: PlayerBackpack },
	Containers: { [string]: StorageContainer },
	ContainerOrder: { string },
	ClaimedPickups: { [string]: boolean },
	DroppedItems: { [string]: DroppedWorldItem },
	Reservations: { [string]: Reservation },
	NextIdCounter: number,
}

export type ItemCatalogLike = {
	Categories: { string },
	Get: (itemId: string) -> any?,
	HasTag: (itemId: string, tag: string) -> boolean,
}

-- Internal ID generator (deterministic, monotonic per session)
local function nextId(state: InventoryState, prefix: string): string
	state.NextIdCounter += 1
	return string.format("%s_%04d", prefix, state.NextIdCounter)
end

local function isPositiveInteger(n: any): boolean
	return typeof(n) == "number" and n >= 1 and math.floor(n) == n and n == n and n < math.huge
end

local function isCategoryAllowed(allowedCategories: { string }?, category: string): boolean
	if not allowedCategories then
		return true
	end
	for _, cat in ipairs(allowedCategories) do
		if cat == category then
			return true
		end
	end
	return false
end

local function getUsedSlots(entries: { ItemStack }, catalog: ItemCatalogLike): number
	local used = 0
	for _, entry in ipairs(entries) do
		local def = catalog.Get(entry.ItemId)
		used += if def then (def.SlotCost or 1) else 1
	end
	return used
end

local function findEntryIndex(entries: { ItemStack }, entryId: string): number?
	for i, entry in ipairs(entries) do
		if entry.EntryId == entryId then
			return i
		end
	end
	return nil
end

function InventoryLogic.GetEntryTotalUnits(entry: ItemStack, catalog: ItemCatalogLike): number
	local def = catalog.Get(entry.ItemId)
	if not def then
		return 0
	end
	local unitsPerItem = def.ResourceUnits or def.Units or 1
	if unitsPerItem <= 0 then
		return 0
	end
	local top = entry.TopPortions or unitsPerItem
	return (entry.Quantity - 1) * unitsPerItem + top
end

-- Check if (itemId, quantity, topPortions) can fit into entries with given capacity & category rules
local function canFitInto(
	entries: { ItemStack },
	capacity: number,
	allowedCategories: { string }?,
	itemId: string,
	quantity: number,
	topPortions: number?,
	catalog: ItemCatalogLike
): (boolean, string)
	if not isPositiveInteger(quantity) then
		return false, "Quantity must be a positive whole number"
	end
	local def = catalog.Get(itemId)
	if not def then
		return false, "Unknown item ID"
	end
	if not isCategoryAllowed(allowedCategories, def.Category) then
		return false, string.format("%s cannot be stored in this container", def.DisplayName)
	end

	local stackLimit = math.max(1, def.StackLimit or 1)
	local slotCost = def.SlotCost or 1
	local remaining = quantity
	local incomingHasPartial = topPortions ~= nil

	-- Simulate merging into existing compatible stacks first (only for stackable items)
	if stackLimit > 1 then
		for _, entry in ipairs(entries) do
			if entry.ItemId == itemId and entry.Quantity < stackLimit then
				-- Avoid merging two separate partial top items into the same stack
				if not (incomingHasPartial and entry.TopPortions ~= nil) then
					local space = stackLimit - entry.Quantity
					local take = math.min(space, remaining)
					remaining -= take
					if incomingHasPartial and take > 0 then
						incomingHasPartial = false
					end
					if remaining <= 0 then
						return true, "OK"
					end
				end
			end
		end
	end

	local slotsNeeded = math.ceil(remaining / stackLimit) * slotCost
	local usedSlots = getUsedSlots(entries, catalog)
	if usedSlots + slotsNeeded > capacity then
		return false, "Not enough storage capacity"
	end
	return true, "OK"
end

-- Insert validated items into entries (caller MUST check canFitInto first for atomicity)
local function insertInto(
	state: InventoryState,
	entries: { ItemStack },
	itemId: string,
	quantity: number,
	topPortions: number?,
	preservedEntryId: string?,
	catalog: ItemCatalogLike
)
	local def = catalog.Get(itemId)
	assert(def ~= nil, "insertInto called with invalid itemId")
	local stackLimit = math.max(1, def.StackLimit or 1)
	local remaining = quantity
	local pendingTopPortions = topPortions

	if stackLimit > 1 then
		for _, entry in ipairs(entries) do
			if entry.ItemId == itemId and entry.Quantity < stackLimit then
				if not (pendingTopPortions ~= nil and entry.TopPortions ~= nil) then
					local space = stackLimit - entry.Quantity
					local take = math.min(space, remaining)
					entry.Quantity += take
					if pendingTopPortions ~= nil and take > 0 then
						entry.TopPortions = pendingTopPortions
						pendingTopPortions = nil
					end
					remaining -= take
					if remaining <= 0 then
						return
					end
				end
			end
		end
	end

	while remaining > 0 do
		local take = math.min(stackLimit, remaining)
		local entryId = if stackLimit == 1 and preservedEntryId and remaining == quantity
			then preservedEntryId
			else nextId(state, "item")
		local newTop: number? = nil
		if pendingTopPortions ~= nil then
			newTop = pendingTopPortions
			pendingTopPortions = nil
		end
		table.insert(entries, {
			EntryId = entryId,
			ItemId = itemId,
			Quantity = take,
			TopPortions = newTop,
		})
		remaining -= take
	end
end

-- Remove quantity from a specific entry; returns extracted (topPortions, preservedEntryId)
local function extractFromEntry(
	entries: { ItemStack },
	entryIndex: number,
	quantity: number,
	catalog: ItemCatalogLike
): (number?, string?)
	local entry = entries[entryIndex]
	local def = catalog.Get(entry.ItemId)
	local isNonStackable = def ~= nil and (def.StackLimit or 1) == 1
	local preservedId: string? = if isNonStackable then entry.EntryId else nil

	if quantity == entry.Quantity then
		local top = entry.TopPortions
		table.remove(entries, entryIndex)
		return top, preservedId
	else
		-- Partial stack extraction: prefer transferring whole unopened items first
		-- so an opened partial item stays intact in the source stack.
		entry.Quantity -= quantity
		return nil, nil
	end
end

-- Public constructor
function InventoryLogic.New(
	defaultBackpackCapacity: number,
	containerSpecs: { ContainerConfigSpec }?
): InventoryState
	local state: InventoryState = {
		DefaultBackpackCapacity = defaultBackpackCapacity,
		PlayerBackpacks = {},
		Containers = {},
		ContainerOrder = {},
		ClaimedPickups = {},
		DroppedItems = {},
		Reservations = {},
		NextIdCounter = 0,
	}

	if containerSpecs then
		for _, spec in ipairs(containerSpecs) do
			InventoryLogic.RegisterContainer(state, spec)
		end
	end

	return state
end

function InventoryLogic.RegisterContainer(state: InventoryState, spec: ContainerConfigSpec): StorageContainer
	local allowedCopy: { string }? = nil
	if spec.AllowedCategories then
		allowedCopy = table.clone(spec.AllowedCategories)
	end
	local container: StorageContainer = {
		Id = spec.Id,
		DisplayName = spec.DisplayName,
		RoomId = spec.RoomId,
		BaseCapacity = spec.Capacity,
		Capacity = spec.Capacity,
		AllowedCategories = allowedCopy,
		Entries = {},
	}
	if not state.Containers[spec.Id] then
		table.insert(state.ContainerOrder, spec.Id)
	end
	state.Containers[spec.Id] = container
	return container
end

function InventoryLogic.EnsurePlayer(state: InventoryState, playerKey: string): PlayerBackpack
	local bp = state.PlayerBackpacks[playerKey]
	if not bp then
		bp = {
			PlayerKey = playerKey,
			Capacity = state.DefaultBackpackCapacity,
			Entries = {},
		}
		state.PlayerBackpacks[playerKey] = bp
	end
	return bp
end

function InventoryLogic.RemovePlayer(state: InventoryState, playerKey: string)
	state.PlayerBackpacks[playerKey] = nil
end

function InventoryLogic.SetPlayerCapacity(state: InventoryState, playerKey: string, newCapacity: number): boolean
	if not isPositiveInteger(newCapacity) then
		return false
	end
	local bp = InventoryLogic.EnsurePlayer(state, playerKey)
	bp.Capacity = newCapacity
	return true
end

-- Capacity changes preserve all existing items (reductions never destroy overflow items)
function InventoryLogic.SetContainerCapacity(state: InventoryState, containerId: string, newCapacity: number): (boolean, string)
	if not isPositiveInteger(newCapacity) then
		return false, "Capacity must be a positive whole number"
	end
	local container = state.Containers[containerId]
	if not container then
		return false, "Container not found"
	end
	container.Capacity = newCapacity
	return true, string.format("%s capacity set to %d slots", container.DisplayName, newCapacity)
end

function InventoryLogic.GetBackpackUsedSlots(state: InventoryState, playerKey: string, catalog: ItemCatalogLike): number
	local bp = state.PlayerBackpacks[playerKey]
	if not bp then
		return 0
	end
	return getUsedSlots(bp.Entries, catalog)
end

function InventoryLogic.GetContainerUsedSlots(state: InventoryState, containerId: string, catalog: ItemCatalogLike): number
	local container = state.Containers[containerId]
	if not container then
		return 0
	end
	return getUsedSlots(container.Entries, catalog)
end

-- Reservation helpers
function InventoryLogic.GetReservedQuantityForEntry(state: InventoryState, containerId: string, entryId: string): number
	local total = 0
	for _, res in pairs(state.Reservations) do
		for _, alloc in ipairs(res.Allocations) do
			if alloc.ContainerId == containerId and alloc.EntryId == entryId then
				total += alloc.Quantity
			end
		end
	end
	return total
end

function InventoryLogic.GetAvailableQuantityForEntry(state: InventoryState, containerId: string, entryId: string): number
	local container = state.Containers[containerId]
	if not container then
		return 0
	end
	local idx = findEntryIndex(container.Entries, entryId)
	if not idx then
		return 0
	end
	local reserved = InventoryLogic.GetReservedQuantityForEntry(state, containerId, entryId)
	return math.max(0, container.Entries[idx].Quantity - reserved)
end

-- 1. World Pickup -> Player Backpack
function InventoryLogic.TryPickupWorldItem(
	state: InventoryState,
	playerKey: string,
	pickupId: string,
	itemId: string,
	quantity: number,
	catalog: ItemCatalogLike
): (boolean, string)
	if pickupId == "" then
		return false, "Invalid pickup ID"
	end
	if state.ClaimedPickups[pickupId] then
		return false, "Item already collected"
	end
	if not isPositiveInteger(quantity) then
		return false, "Invalid quantity"
	end

	local def = catalog.Get(itemId)
	if not def then
		return false, "Unknown item ID"
	end

	local bp = InventoryLogic.EnsurePlayer(state, playerKey)
	local ok, reason = canFitInto(bp.Entries, bp.Capacity, nil, itemId, quantity, nil, catalog)
	if not ok then
		return false, if reason == "Not enough storage capacity" then "Backpack is full" else reason
	end

	state.ClaimedPickups[pickupId] = true
	insertInto(state, bp.Entries, itemId, quantity, nil, nil, catalog)
	return true, string.format("Collected %s x%d", def.DisplayName, quantity)
end

-- C5 (0.7.3.1): where a dropped item lands. Pure (no Roblox types): the server supplies
--   isPathClear(fromX,fromY,fromZ,toX,toY,toZ) -> boolean  (no wall between player and spot)
--   castDown(x, fromY, length) -> floorY?                    (first walkable surface below)
-- Candidates go from the full forward offset back to the player's own feet, so drops work on
-- the basement, ground and upper floors and at the expedition site. Returns nil when no floor
-- is found: the caller must then refuse the drop WITHOUT removing the item (conservation).
function InventoryLogic.ComputeDropPosition(
	root: { X: number, Y: number, Z: number },
	look: { X: number, Z: number },
	maxOffset: number,
	searchUp: number,
	searchDown: number,
	isPathClear: (number, number, number, number, number, number) -> boolean,
	castDown: (number, number, number, number) -> number?
): (number?, number?, number?)
	for _, fraction in ipairs({ 1, 0.5, 0 }) do
		local x = root.X + look.X * maxOffset * fraction
		local z = root.Z + look.Z * maxOffset * fraction
		if fraction == 0 or isPathClear(root.X, root.Y, root.Z, x, root.Y, z) then
			local floorY = castDown(x, root.Y + searchUp, z, searchUp + searchDown)
			if floorY then
				return x, floorY + 0.6, z
			end
		end
	end
	return nil, nil, nil
end

-- 2. Player Backpack -> Dropped World Item
function InventoryLogic.DropFromBackpack(
	state: InventoryState,
	playerKey: string,
	entryId: string,
	quantity: number,
	catalog: ItemCatalogLike
): (boolean, string, DroppedWorldItem?)
	if not isPositiveInteger(quantity) then
		return false, "Quantity must be a positive whole number", nil
	end
	local bp = state.PlayerBackpacks[playerKey]
	if not bp then
		return false, "Backpack not found", nil
	end
	local idx = findEntryIndex(bp.Entries, entryId)
	if not idx then
		return false, "Item not found in backpack", nil
	end

	local entry = bp.Entries[idx]
	if quantity > entry.Quantity then
		return false, "Not enough quantity in backpack", nil
	end

	local itemId = entry.ItemId
	local topPortions, preservedEntryId = extractFromEntry(bp.Entries, idx, quantity, catalog)
	local dropId = nextId(state, "drop")
	local dropped: DroppedWorldItem = {
		DropId = dropId,
		ItemId = itemId,
		Quantity = quantity,
		TopPortions = topPortions,
		EntryId = preservedEntryId,
	}
	state.DroppedItems[dropId] = dropped

	local def = catalog.Get(itemId)
	local displayName = if def then def.DisplayName else itemId
	return true, string.format("Dropped %s x%d", displayName, quantity), dropped
end

-- 3. Dropped World Item -> Player Backpack
function InventoryLogic.PickupDroppedItem(
	state: InventoryState,
	playerKey: string,
	dropId: string,
	catalog: ItemCatalogLike
): (boolean, string)
	local dropped = state.DroppedItems[dropId]
	if not dropped then
		return false, "Dropped item no longer exists"
	end

	local bp = InventoryLogic.EnsurePlayer(state, playerKey)
	local ok, reason = canFitInto(
		bp.Entries,
		bp.Capacity,
		nil,
		dropped.ItemId,
		dropped.Quantity,
		dropped.TopPortions,
		catalog
	)
	if not ok then
		return false, if reason == "Not enough storage capacity" then "Backpack is full" else reason
	end

	-- Atomically remove drop before inserting into backpack
	state.DroppedItems[dropId] = nil
	insertInto(state, bp.Entries, dropped.ItemId, dropped.Quantity, dropped.TopPortions, dropped.EntryId, catalog)

	local def = catalog.Get(dropped.ItemId)
	local displayName = if def then def.DisplayName else dropped.ItemId
	return true, string.format("Picked up %s x%d", displayName, dropped.Quantity)
end

-- 4. Player Backpack -> Shelter Container (single entry, supports partial quantity)
function InventoryLogic.TransferBackpackToContainer(
	state: InventoryState,
	playerKey: string,
	containerId: string,
	entryId: string,
	quantity: number,
	catalog: ItemCatalogLike
): (boolean, string)
	if not isPositiveInteger(quantity) then
		return false, "Quantity must be a positive whole number"
	end
	local bp = state.PlayerBackpacks[playerKey]
	if not bp then
		return false, "Backpack not found"
	end
	local container = state.Containers[containerId]
	if not container then
		return false, "Container not found"
	end
	local idx = findEntryIndex(bp.Entries, entryId)
	if not idx then
		return false, "Item not found in backpack"
	end

	local entry = bp.Entries[idx]
	if quantity > entry.Quantity then
		return false, "Not enough quantity in backpack"
	end

	local movingTop = if quantity == entry.Quantity then entry.TopPortions else nil
	local canFit, reason = canFitInto(
		container.Entries,
		container.Capacity,
		container.AllowedCategories,
		entry.ItemId,
		quantity,
		movingTop,
		catalog
	)
	if not canFit then
		return false, reason
	end

	local itemId = entry.ItemId
	local topPortions, preservedEntryId = extractFromEntry(bp.Entries, idx, quantity, catalog)
	insertInto(state, container.Entries, itemId, quantity, topPortions, preservedEntryId, catalog)

	local def = catalog.Get(itemId)
	local displayName = if def then def.DisplayName else itemId
	return true, string.format("Deposited %s x%d into %s", displayName, quantity, container.DisplayName)
end

-- Dry-run capacity check using the exact same stacking & category rules as AddItemToContainer
function InventoryLogic.CanContainerFitItem(
	state: InventoryState,
	containerId: string,
	itemId: string,
	quantity: number,
	catalog: ItemCatalogLike
): (boolean, string)
	if not isPositiveInteger(quantity) then
		return false, "Quantity must be a positive whole number"
	end
	local container = state.Containers[containerId]
	if not container then
		return false, "Container not found"
	end
	return canFitInto(
		container.Entries,
		container.Capacity,
		container.AllowedCategories,
		itemId,
		quantity,
		nil,
		catalog
	)
end

-- Server-only validated insertion of newly produced items (Garden / Water Collector) into a container
function InventoryLogic.AddItemToContainer(
	state: InventoryState,
	containerId: string,
	itemId: string,
	quantity: number,
	catalog: ItemCatalogLike
): (boolean, string)
	if not isPositiveInteger(quantity) then
		return false, "Quantity must be a positive whole number"
	end
	local container = state.Containers[containerId]
	if not container then
		return false, "Container not found"
	end
	local canFit, reason = canFitInto(
		container.Entries,
		container.Capacity,
		container.AllowedCategories,
		itemId,
		quantity,
		nil,
		catalog
	)
	if not canFit then
		return false, reason
	end
	insertInto(state, container.Entries, itemId, quantity, nil, nil, catalog)
	local def = catalog.Get(itemId)
	return true, string.format("Stored %s x%d in %s", if def then def.DisplayName else itemId, quantity, container.DisplayName)
end

-- 0.7.5 dev mode only (DevCommands): server-side insertion into a backpack, with the same
-- capacity check as a pickup. All or nothing.
function InventoryLogic.AddItemToBackpack(
	state: InventoryState,
	playerKey: string,
	itemId: string,
	quantity: number,
	catalog: ItemCatalogLike
): (boolean, string)
	if not isPositiveInteger(quantity) then
		return false, "Quantity must be a positive whole number"
	end
	local def = catalog.Get(itemId)
	if not def then
		return false, "Unknown item ID"
	end
	local bp = state.PlayerBackpacks[playerKey]
	if not bp then
		return false, "Backpack not found"
	end
	local ok, reason = canFitInto(bp.Entries, bp.Capacity, nil, itemId, quantity, nil, catalog)
	if not ok then
		return false, if reason == "Not enough storage capacity" then "Backpack is full" else reason
	end
	insertInto(state, bp.Entries, itemId, quantity, nil, nil, catalog)
	return true, string.format("Stored %s x%d in backpack %s", def.DisplayName, quantity, playerKey)
end

function InventoryLogic.GetPrimaryContainerId(state: InventoryState): string?
	if state.Containers.base_storage then
		return "base_storage"
	end
	return state.ContainerOrder[1]
end

export type OverflowTransferResult = {
	TransferredStacks: number,
	OverflowStacks: number,
	OverflowItemIds: { string },
	Message: string,
}

-- Safe context-transition transfer (Day 0 arrival / Expedition return):
-- Moves every fitting stack from player's backpack into centralized base storage;
-- any overflow remains safely in the player's backpack (zero item loss or duplication).
function InventoryLogic.TransferAllBackpackToBaseWithOverflow(
	state: InventoryState,
	playerKey: string,
	baseContainerId: string?,
	catalog: ItemCatalogLike
): OverflowTransferResult
	local targetId = baseContainerId or InventoryLogic.GetPrimaryContainerId(state)
	local bp = state.PlayerBackpacks[playerKey]
	if not bp or not targetId or not state.Containers[targetId] then
		return {
			TransferredStacks = 0,
			OverflowStacks = 0,
			OverflowItemIds = {},
			Message = "Invalid backpack or base storage",
		}
	end

	local transferred = 0
	local overflow = 0
	local overflowIds: { string } = {}

	local snapshot = {}
	for _, e in ipairs(bp.Entries) do
		table.insert(snapshot, { EntryId = e.EntryId, ItemId = e.ItemId, Quantity = e.Quantity })
	end

	for _, info in ipairs(snapshot) do
		local ok = InventoryLogic.TransferBackpackToContainer(
			state,
			playerKey,
			targetId,
			info.EntryId,
			info.Quantity,
			catalog
		)
		if ok then
			transferred += 1
		else
			-- Try moving individual items from the stack if partial fit is possible
			local movedAny = false
			for _ = 1, info.Quantity do
				-- Re-locate current entry by EntryId
				local idx = findEntryIndex(bp.Entries, info.EntryId)
				if not idx then
					break
				end
				local oneOk = InventoryLogic.TransferBackpackToContainer(
					state,
					playerKey,
					targetId,
					info.EntryId,
					1,
					catalog
				)
				if oneOk then
					movedAny = true
				else
					break
				end
			end
			if movedAny then
				transferred += 1
			end
			if findEntryIndex(bp.Entries, info.EntryId) ~= nil then
				overflow += 1
				table.insert(overflowIds, info.ItemId)
			end
		end
	end

	local msg: string
	if transferred == 0 and overflow == 0 then
		msg = "Backpack was empty"
	elseif overflow > 0 then
		msg = string.format(
			"Transferred %d stack(s) to Base Storage (%d overflow stack(s) kept safely in your backpack)",
			transferred,
			overflow
		)
	else
		msg = string.format("Transferred %d stack(s) to Base Storage", transferred)
	end

	return {
		TransferredStacks = transferred,
		OverflowStacks = overflow,
		OverflowItemIds = overflowIds,
		Message = msg,
	}
end

-- Convenience: deposit all eligible items from player's backpack into container
function InventoryLogic.DepositAllBackpackToContainer(
	state: InventoryState,
	playerKey: string,
	containerId: string,
	catalog: ItemCatalogLike
): (number, number, string)
	local bp = state.PlayerBackpacks[playerKey]
	local container = state.Containers[containerId]
	if not bp or not container then
		return 0, 0, "Invalid backpack or container"
	end

	local depositedEntries = 0
	local skippedEntries = 0

	-- Snapshot entry IDs so removals don't shift iteration
	local ids = {}
	for _, e in ipairs(bp.Entries) do
		table.insert(ids, { EntryId = e.EntryId, Quantity = e.Quantity })
	end

	for _, info in ipairs(ids) do
		local ok = InventoryLogic.TransferBackpackToContainer(
			state,
			playerKey,
			containerId,
			info.EntryId,
			info.Quantity,
			catalog
		)
		if ok then
			depositedEntries += 1
		else
			skippedEntries += 1
		end
	end

	if depositedEntries == 0 and skippedEntries == 0 then
		return 0, 0, "Backpack is empty"
	elseif depositedEntries == 0 then
		return 0, skippedEntries, "No backpack items fit or are allowed in " .. container.DisplayName
	elseif skippedEntries > 0 then
		return depositedEntries, skippedEntries, string.format(
			"Deposited %d stack(s) into %s (%d skipped)",
			depositedEntries,
			container.DisplayName,
			skippedEntries
		)
	else
		return depositedEntries, 0, string.format("Deposited %d stack(s) into %s", depositedEntries, container.DisplayName)
	end
end

-- 5. Shelter Container -> Player Backpack
function InventoryLogic.TransferContainerToBackpack(
	state: InventoryState,
	playerKey: string,
	containerId: string,
	entryId: string,
	quantity: number,
	catalog: ItemCatalogLike
): (boolean, string)
	if not isPositiveInteger(quantity) then
		return false, "Quantity must be a positive whole number"
	end
	local container = state.Containers[containerId]
	if not container then
		return false, "Container not found"
	end
	local idx = findEntryIndex(container.Entries, entryId)
	if not idx then
		return false, "Item not found in container"
	end

	local availableQty = InventoryLogic.GetAvailableQuantityForEntry(state, containerId, entryId)
	if quantity > availableQty then
		return false, "Cannot withdraw reserved or unavailable items"
	end

	local entry = container.Entries[idx]
	local bp = InventoryLogic.EnsurePlayer(state, playerKey)
	local movingTop = if quantity == entry.Quantity then entry.TopPortions else nil
	local canFit, reason = canFitInto(bp.Entries, bp.Capacity, nil, entry.ItemId, quantity, movingTop, catalog)
	if not canFit then
		return false, if reason == "Not enough storage capacity" then "Backpack is full" else reason
	end

	local itemId = entry.ItemId
	local topPortions, preservedEntryId = extractFromEntry(container.Entries, idx, quantity, catalog)
	insertInto(state, bp.Entries, itemId, quantity, topPortions, preservedEntryId, catalog)

	local def = catalog.Get(itemId)
	local displayName = if def then def.DisplayName else itemId
	return true, string.format("Withdrew %s x%d from %s", displayName, quantity, container.DisplayName)
end

-- 6. Container -> Container
function InventoryLogic.TransferContainerToContainer(
	state: InventoryState,
	fromContainerId: string,
	toContainerId: string,
	entryId: string,
	quantity: number,
	catalog: ItemCatalogLike
): (boolean, string)
	if fromContainerId == toContainerId then
		return false, "Source and destination containers are the same"
	end
	if not isPositiveInteger(quantity) then
		return false, "Quantity must be a positive whole number"
	end
	local fromContainer = state.Containers[fromContainerId]
	local toContainer = state.Containers[toContainerId]
	if not fromContainer or not toContainer then
		return false, "Container not found"
	end
	local idx = findEntryIndex(fromContainer.Entries, entryId)
	if not idx then
		return false, "Item not found in source container"
	end

	local availableQty = InventoryLogic.GetAvailableQuantityForEntry(state, fromContainerId, entryId)
	if quantity > availableQty then
		return false, "Cannot transfer reserved or unavailable items"
	end

	local entry = fromContainer.Entries[idx]
	local movingTop = if quantity == entry.Quantity then entry.TopPortions else nil
	local canFit, reason = canFitInto(
		toContainer.Entries,
		toContainer.Capacity,
		toContainer.AllowedCategories,
		entry.ItemId,
		quantity,
		movingTop,
		catalog
	)
	if not canFit then
		return false, reason
	end

	local itemId = entry.ItemId
	local topPortions, preservedEntryId = extractFromEntry(fromContainer.Entries, idx, quantity, catalog)
	insertInto(state, toContainer.Entries, itemId, quantity, topPortions, preservedEntryId, catalog)

	local def = catalog.Get(itemId)
	local displayName = if def then def.DisplayName else itemId
	return true, string.format("Moved %s x%d to %s", displayName, quantity, toContainer.DisplayName)
end

-- 7. Player -> Player validated transfer
function InventoryLogic.TransferPlayerToPlayer(
	state: InventoryState,
	fromPlayerKey: string,
	toPlayerKey: string,
	entryId: string,
	quantity: number,
	catalog: ItemCatalogLike
): (boolean, string)
	if fromPlayerKey == toPlayerKey then
		return false, "Cannot transfer to yourself"
	end
	if not isPositiveInteger(quantity) then
		return false, "Quantity must be a positive whole number"
	end
	local fromBp = state.PlayerBackpacks[fromPlayerKey]
	if not fromBp then
		return false, "Source backpack not found"
	end
	local idx = findEntryIndex(fromBp.Entries, entryId)
	if not idx then
		return false, "Item not found in backpack"
	end
	local entry = fromBp.Entries[idx]
	if quantity > entry.Quantity then
		return false, "Not enough quantity in backpack"
	end

	local toBp = InventoryLogic.EnsurePlayer(state, toPlayerKey)
	local movingTop = if quantity == entry.Quantity then entry.TopPortions else nil
	local canFit, reason = canFitInto(toBp.Entries, toBp.Capacity, nil, entry.ItemId, quantity, movingTop, catalog)
	if not canFit then
		return false, if reason == "Not enough storage capacity" then "Target player's backpack is full" else reason
	end

	local itemId = entry.ItemId
	local topPortions, preservedEntryId = extractFromEntry(fromBp.Entries, idx, quantity, catalog)
	insertInto(state, toBp.Entries, itemId, quantity, topPortions, preservedEntryId, catalog)

	local def = catalog.Get(itemId)
	local displayName = if def then def.DisplayName else itemId
	return true, string.format("Gave %s x%d", displayName, quantity)
end

-- 8. Portion-preserving Food/Water consumption from a specific Backpack or Container entry
function InventoryLogic.ConsumeItemPortion(
	state: InventoryState,
	sourceKind: "Backpack" | "Container",
	sourceId: string,
	entryId: string,
	expectedKind: "Food" | "Water",
	catalog: ItemCatalogLike
): (boolean, string, any?)
	local entries: { ItemStack }
	if sourceKind == "Backpack" then
		local bp = state.PlayerBackpacks[sourceId]
		if not bp then
			return false, "Backpack not found", nil
		end
		entries = bp.Entries
	else
		local container = state.Containers[sourceId]
		if not container then
			return false, "Container not found", nil
		end
		local availableQty = InventoryLogic.GetAvailableQuantityForEntry(state, sourceId, entryId)
		if availableQty <= 0 then
			return false, "Item is reserved and cannot be consumed", nil
		end
		entries = container.Entries
	end

	local idx = findEntryIndex(entries, entryId)
	if not idx then
		return false, "Item not found", nil
	end

	local entry = entries[idx]
	local def = catalog.Get(entry.ItemId)
	if not def or not def.Consumption then
		return false, "Item is not consumable", nil
	end
	if def.Consumption.Kind ~= expectedKind then
		return false, string.format("%s is not a %s item", def.DisplayName, expectedKind), nil
	end

	local unitsPerItem = def.ResourceUnits or def.Units or 1
	local consumeUnits = def.Consumption.UnitsPerConsume or 1
	local currentTop = entry.TopPortions or unitsPerItem

	local newTop = currentTop - consumeUnits
	if newTop > 0 then
		-- Preserve unused portions right on the entry!
		entry.TopPortions = newTop
	else
		entry.Quantity -= 1
		if entry.Quantity <= 0 then
			table.remove(entries, idx)
		else
			entry.TopPortions = nil
		end
	end

	return true, string.format("Consumed 1 %s portion (%s)", expectedKind, def.DisplayName), def
end

-- Find first unreserved consumable entry across accessible shelter containers (prefer partially-consumed items first!)
function InventoryLogic.FindConsumableInShelter(
	state: InventoryState,
	expectedKind: "Food" | "Water",
	catalog: ItemCatalogLike,
	isContainerAccessible: ContainerAccessPredicate?
): (string?, string?)
	local fallbackContainerId: string? = nil
	local fallbackEntryId: string? = nil

	for _, containerId in ipairs(state.ContainerOrder) do
		if isContainerAccessible and not isContainerAccessible(containerId) then
			continue
		end
		local container = state.Containers[containerId]
		if container then
			for _, entry in ipairs(container.Entries) do
				local def = catalog.Get(entry.ItemId)
				if def and def.Consumption and def.Consumption.Kind == expectedKind then
					if InventoryLogic.GetAvailableQuantityForEntry(state, containerId, entry.EntryId) > 0 then
						if entry.TopPortions ~= nil then
							return containerId, entry.EntryId
						elseif not fallbackEntryId then
							fallbackContainerId = containerId
							fallbackEntryId = entry.EntryId
						end
					end
				end
			end
		end
	end

	return fallbackContainerId, fallbackEntryId
end

-- 9. Resource Requirements & Reservations (for future construction, repair, crafting, expeditions)
local function entryMatchesRequirement(entry: ItemStack, req: ReservationRequirement, catalog: ItemCatalogLike): boolean
	if req.ItemId and entry.ItemId ~= req.ItemId then
		return false
	end
	local def = catalog.Get(entry.ItemId)
	if not def then
		return false
	end
	if req.Category and def.Category ~= req.Category then
		return false
	end
	if req.Tag and not catalog.HasTag(entry.ItemId, req.Tag) then
		return false
	end
	return true
end

local function planAllocations(
	state: InventoryState,
	requirements: { ReservationRequirement },
	catalog: ItemCatalogLike,
	isContainerAccessible: ContainerAccessPredicate?
): (boolean, { ReservedAllocation }, { string })
	local allocations: { ReservedAllocation } = {}
	local missing: { string } = {}
	-- Track additional quantities tentatively claimed during this planning pass
	local tentativeUsed: { [string]: number } = {}

	for _, req in ipairs(requirements) do
		if not isPositiveInteger(req.Quantity) then
			table.insert(missing, "Invalid requirement quantity")
			continue
		end

		local needed = req.Quantity
		local reusable = req.Reusable == true

		for _, containerId in ipairs(state.ContainerOrder) do
			if needed <= 0 then
				break
			end
			if isContainerAccessible and not isContainerAccessible(containerId) then
				continue
			end
			local container = state.Containers[containerId]
			if container then
				for _, entry in ipairs(container.Entries) do
					if needed <= 0 then
						break
					end
					if entryMatchesRequirement(entry, req, catalog) then
						local key = containerId .. ":" .. entry.EntryId
						local alreadyAvail = InventoryLogic.GetAvailableQuantityForEntry(state, containerId, entry.EntryId)
						local avail = math.max(0, alreadyAvail - (tentativeUsed[key] or 0))
						if avail > 0 then
							local take = math.min(avail, needed)
							tentativeUsed[key] = (tentativeUsed[key] or 0) + take
							table.insert(allocations, {
								ContainerId = containerId,
								EntryId = entry.EntryId,
								ItemId = entry.ItemId,
								Quantity = take,
								Reusable = reusable,
							})
							needed -= take
						end
					end
				end
			end
		end

		if needed > 0 then
			local targetLabel = req.ItemId or req.Tag or req.Category or "resource"
			table.insert(missing, string.format("Missing %d x %s", needed, targetLabel))
		end
	end

	return #missing == 0, allocations, missing
end

function InventoryLogic.CheckRequirements(
	state: InventoryState,
	requirements: { ReservationRequirement },
	catalog: ItemCatalogLike,
	isContainerAccessible: ContainerAccessPredicate?
): (boolean, { string })
	local ok, _, missing = planAllocations(state, requirements, catalog, isContainerAccessible)
	return ok, missing
end

function InventoryLogic.ReserveResources(
	state: InventoryState,
	label: string,
	requirements: { ReservationRequirement },
	catalog: ItemCatalogLike,
	isContainerAccessible: ContainerAccessPredicate?
): (boolean, string, string?)
	local ok, allocations, missing = planAllocations(state, requirements, catalog, isContainerAccessible)
	if not ok then
		return false, "Cannot reserve: " .. table.concat(missing, ", "), nil
	end
	local resId = nextId(state, "res")
	state.Reservations[resId] = {
		ReservationId = resId,
		Label = label,
		Allocations = allocations,
	}
	return true, string.format("Reserved resources for %s (%s)", label, resId), resId
end

function InventoryLogic.ReleaseReservation(state: InventoryState, reservationId: string): (boolean, string)
	local res = state.Reservations[reservationId]
	if not res then
		return false, "Reservation not found"
	end
	state.Reservations[reservationId] = nil
	return true, string.format("Released reservation %s (%s)", reservationId, res.Label)
end

-- Deterministic policy: if any allocated container became inaccessible, reject commit cleanly without deleting items.
function InventoryLogic.CommitReservation(
	state: InventoryState,
	reservationId: string,
	catalog: ItemCatalogLike,
	isContainerAccessible: ContainerAccessPredicate?
): (boolean, string)
	local res = state.Reservations[reservationId]
	if not res then
		return false, "Reservation not found"
	end

	-- Validate all allocations still exist and are accessible before mutating
	for _, alloc in ipairs(res.Allocations) do
		if isContainerAccessible and not isContainerAccessible(alloc.ContainerId) then
			return false, "Cannot commit reservation: an allocated container is currently inaccessible"
		end
		local container = state.Containers[alloc.ContainerId]
		if not container then
			return false, "Reserved container missing"
		end
		local idx = findEntryIndex(container.Entries, alloc.EntryId)
		if not idx or container.Entries[idx].Quantity < alloc.Quantity then
			return false, "Reserved item quantity no longer available"
		end
	end

	-- Consume only non-reusable allocations; reusable tools remain intact and are simply unlocked
	for _, alloc in ipairs(res.Allocations) do
		if not alloc.Reusable then
			local container = state.Containers[alloc.ContainerId]
			local idx = findEntryIndex(container.Entries, alloc.EntryId)
			if idx then
				extractFromEntry(container.Entries, idx, alloc.Quantity, catalog)
			end
		end
	end

	state.Reservations[reservationId] = nil
	return true, string.format("Committed reservation %s (%s)", reservationId, res.Label)
end

-- 10. Derived Aggregate Shelter Overview (Single Source of Truth)
export type ShelterOverview = {
	TotalByCategory: { [string]: number },
	AccessibleByCategory: { [string]: number },
	AvailableByCategory: { [string]: number }, -- Alias of AccessibleByCategory
	ReservedByCategory: { [string]: number },
	InaccessibleByCategory: { [string]: number },
	TotalTradeValue: number,
	ActiveReservationCount: number,
}

function InventoryLogic.GetShelterOverview(
	state: InventoryState,
	catalog: ItemCatalogLike,
	isContainerAccessible: ContainerAccessPredicate?
): ShelterOverview
	local totalByCat: { [string]: number } = {}
	local accessByCat: { [string]: number } = {}
	local reservedByCat: { [string]: number } = {}
	local inaccessByCat: { [string]: number } = {}
	for _, cat in ipairs(catalog.Categories) do
		totalByCat[cat] = 0
		accessByCat[cat] = 0
		reservedByCat[cat] = 0
		inaccessByCat[cat] = 0
	end

	local totalTradeValue = 0

	for _, containerId in ipairs(state.ContainerOrder) do
		local container = state.Containers[containerId]
		if container then
			local accessible = if isContainerAccessible then isContainerAccessible(containerId) else true
			for _, entry in ipairs(container.Entries) do
				local def = catalog.Get(entry.ItemId)
				if def then
					local cat = def.Category
					local unitsPerItem = def.ResourceUnits or def.Units or 1
					local entryTotalUnits = InventoryLogic.GetEntryTotalUnits(entry, catalog)
					local reservedItems = math.min(
						entry.Quantity,
						InventoryLogic.GetReservedQuantityForEntry(state, containerId, entry.EntryId)
					)
					local reservedUnits = reservedItems * unitsPerItem

					totalByCat[cat] = (totalByCat[cat] or 0) + entryTotalUnits
					reservedByCat[cat] = (reservedByCat[cat] or 0) + reservedUnits
					if accessible then
						local availUnits = math.max(0, entryTotalUnits - reservedUnits)
						accessByCat[cat] = (accessByCat[cat] or 0) + availUnits
					else
						inaccessByCat[cat] = (inaccessByCat[cat] or 0) + entryTotalUnits
					end
					totalTradeValue += (def.TradeValue or 0) * entry.Quantity
				end
			end
		end
	end

	local activeResCount = 0
	for _ in pairs(state.Reservations) do
		activeResCount += 1
	end

	return {
		TotalByCategory = totalByCat,
		AccessibleByCategory = accessByCat,
		AvailableByCategory = accessByCat,
		ReservedByCategory = reservedByCat,
		InaccessibleByCategory = inaccessByCat,
		TotalTradeValue = totalTradeValue,
		ActiveReservationCount = activeResCount,
	}
end

function InventoryLogic.Reset(state: InventoryState)
	for _, bp in pairs(state.PlayerBackpacks) do
		bp.Entries = {}
	end
	for _, container in pairs(state.Containers) do
		container.Entries = {}
		container.Capacity = container.BaseCapacity
	end
	state.ClaimedPickups = {}
	state.DroppedItems = {}
	state.Reservations = {}
end

return InventoryLogic
