--!strict
--[[
	OwnerAssets.client.luau (0.7.4a)
	Client-side dressing with the owner's imported models. Purely visual.

	1. Shelf decor. Every part on the map with a DecorPool attribute (supermarket gondola facings,
	   checkout racks, bakery case, pharmacy / hardware shelves, shelter shelves) is filled with
	   owner models from that pool (AssetRegistry), laid out by AssetFit.PlanShelf with the same
	   seed on every client. The clones are local to this client, have no prompt, no ItemId, no
	   collision and cannot be focused (CanQuery false): they are never loot and do not change
	   what can be collected. The coloured placeholder box is hidden locally once at least one
	   model stands on it.
	2. Analog clock. Owner wall clocks placed by the server get hands that follow the in-game time.

	With nothing imported in ReplicatedStorage.OwnerAssets this script waits and changes nothing.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local AssetsFolder = Shared:WaitForChild("Assets")
local AssetRegistry = require(AssetsFolder:WaitForChild("AssetRegistry")) :: any
local AssetFit = require(AssetsFolder:WaitForChild("AssetFit")) :: any
local OwnerModels = require(AssetsFolder:WaitForChild("OwnerModels")) :: any
local OwnerPropMotion = require(AssetsFolder:WaitForChild("OwnerPropMotion")) :: any

local cfg = Config.Assets
local DECOR_NAME = "OwnerDecor"

local FRONTS: { [string]: Vector3 } = {
	["-Z"] = Vector3.new(0, 0, -1),
	["+Z"] = Vector3.new(0, 0, 1),
	["-X"] = Vector3.new(-1, 0, 0),
	["+X"] = Vector3.new(1, 0, 0),
}

local placedModels = 0
local done: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local pending: { BasePart } = {}

local function libraryReady(): boolean
	local lib = OwnerModels.Library()
	if not lib then
		return false
	end
	for _, d in ipairs(lib:GetDescendants()) do
		if d:IsA("Model") then
			return true
		end
	end
	return false
end

local function footprints(pool: string): { any }
	local list = {}
	for _, name in ipairs(AssetRegistry.Pool(pool)) do
		if OwnerModels.IsAvailable(name) then
			local w, h, d = AssetRegistry.SizeStuds(name, cfg)
			table.insert(list, { Name = name, W = w, D = d, H = h })
		end
	end
	return list
end

local function dressVolume(volume: BasePart): boolean
	local pool = volume:GetAttribute("DecorPool")
	if typeof(pool) ~= "string" then
		return true
	end
	local models = footprints(pool)
	if #models == 0 then
		return false -- nothing of this pool imported yet; try again later
	end
	local front = FRONTS[tostring(volume:GetAttribute("DecorFront") or "-Z")] or FRONTS["-Z"]
	local run = if math.abs(front.X) > 0.5 then Vector3.new(0, 0, 1) else Vector3.new(1, 0, 0)
	local size = volume.Size
	local length = math.abs(run:Dot(size))
	local depth = math.abs(front:Dot(size))
	local clearanceAttr = volume:GetAttribute("DecorClearance")
	local clearance = if typeof(clearanceAttr) == "number" then clearanceAttr else size.Y
	local budget = cfg.MaxShelfDecorModels - placedModels
	if budget <= 0 then
		return true
	end
	local map = workspace:FindFirstChild("AuthoredMap")
	local store = if map then map:FindFirstChild("Supermarket") else nil
	local inStore = store ~= nil and volume:IsDescendantOf(store)
	local plan = AssetFit.PlanShelf({
		Length = length,
		Depth = depth,
		Clearance = clearance,
		Models = models,
		Seed = AssetFit.VolumeSeed(volume:GetFullName(), volume.Position.X, volume.Position.Y, volume.Position.Z),
		Gap = cfg.ShelfDecorGap,
		MaxRows = cfg.ShelfDecorMaxRows,
		MaxItems = budget,
		EmptyChance = if inStore then cfg.SupermarketShelfEmptyChance else nil,
		EmptyWidth = if inStore then cfg.SupermarketShelfEmptyWidth else nil,
	})
	if #plan == 0 then
		return true
	end
	local old = volume:FindFirstChild(DECOR_NAME)
	if old then
		old:Destroy()
	end
	local holder = Instance.new("Model")
	holder.Name = DECOR_NAME
	local facing = CFrame.lookAt(Vector3.zero, front)
	local floorY = -size.Y / 2
	local placed = 0
	for _, p in ipairs(plan) do
		local model = OwnerModels.Clone(p.Name, { Collision = "None", CastShadow = false })
		if model then
			local localPos = run * (p.Along - length / 2) + front * (depth / 2 - p.Across) + Vector3.new(0, floorY, 0)
			model:PivotTo(volume.CFrame * CFrame.new(localPos) * facing)
			model.Parent = holder
			placed += 1
		end
	end
	if placed > 0 then
		holder.Parent = volume
		placedModels += placed
		if volume.Transparency < 1 then
			volume.LocalTransparencyModifier = 1 -- hide the coloured placeholder box on this client only
		end
	else
		holder:Destroy()
	end
	return true
end

local function consider(inst: Instance)
	if inst:IsA("BasePart") and typeof(inst:GetAttribute("DecorPool")) == "string" and not done[inst] then
		table.insert(pending, inst)
	elseif inst:IsA("Model") and inst.Name == "A06_06_WallClock" and inst:GetAttribute("OwnerModel") == "A06_06_WallClock" and not done[inst] then
		done[inst] = true
		task.defer(function()
			local clock = OwnerPropMotion.Clock(inst)
			if clock then
				inst.Destroying:Connect(clock.stop)
			end
		end)
	end
end

if not (cfg and cfg.ShelfDecorEnabled) then
	return
end

-- wait for the imported library (it may arrive after a Rojo sync or stream in late)
while not libraryReady() do
	task.wait(5)
end

for _, d in ipairs(workspace:GetDescendants()) do
	consider(d)
end
workspace.DescendantAdded:Connect(consider)

local retry: { BasePart } = {}
while true do
	local processed = 0
	while #pending > 0 do
		local volume = table.remove(pending) :: BasePart
		if volume.Parent and not done[volume] then
			if dressVolume(volume) then
				done[volume] = true
			else
				table.insert(retry, volume)
			end
			processed += 1
			if processed % 8 == 0 then
				RunService.Heartbeat:Wait()
			end
		end
	end
	task.wait(5)
	for _, v in ipairs(retry) do
		table.insert(pending, v)
	end
	table.clear(retry)
end
