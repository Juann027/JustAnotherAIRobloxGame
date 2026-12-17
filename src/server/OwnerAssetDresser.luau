--!strict
--[[
	OwnerAssetDresser.luau (0.7.4a)
	Puts the owner's imported models (ReplicatedStorage.OwnerAssets) on the authored map.

	The map modules mark every spot that has an owner model with three attributes:
	  AssetKey   - the stable key the model is registered under (AssetRegistry)
	  OwnerPivot - CFrame where the model stands: bottom centre, front = LookVector
	  OwnerSpan  - optional length to fill (kitchen counter run, bookshelf wall)

	What happens to each kind of marked instance
	  * Model (couch, bed, tables, counter, TV, bookshelf): its placeholder parts are hidden and stop
	    colliding; the owner model is added inside it as "OwnerVisual" and collides instead. Because
	    the visual lives inside the placeholder model, room states that move furniture in and out of
	    ServerStorage carry it along.
	  * Gameplay part (refrigerator, food cabinet): the part keeps its prompt, collision and query
	    and only turns invisible (OwnerModels.AttachToProxy). Parts marked OwnerReplacedBy (the fake
	    fridge handle) are hidden.
	  * Spot anchor (radio, VHS player, clock, cameras, speaker, floor lamp): the model is placed on it.

	Nothing here creates prompts, changes ItemIds, loot or prices. With an empty library the map is
	left exactly as authored. Running it twice is harmless.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetsFolder = Shared:WaitForChild("Assets")
local AssetRegistry = require(AssetsFolder:WaitForChild("AssetRegistry")) :: any
local AssetFit = require(AssetsFolder:WaitForChild("AssetFit")) :: any
local OwnerModels = require(AssetsFolder:WaitForChild("OwnerModels")) :: any
local TextureAssets = require(AssetsFolder:WaitForChild("TextureAssets")) :: any

local OwnerAssetDresser = {}

-- 0.7.4b: an unlit image on a screen part of the placed model (the CRT's emergency broadcast), on
-- the face that points along the spot's front, plus a faint glow. Visual only; the model file is
-- not changed, the image is added to the placed copy.
local function addScreen(visual: Instance, screen: { Part: string, Image: string }, front: Vector3)
	local image = TextureAssets.Screens[screen.Image]
	if typeof(image) ~= "string" then
		return
	end
	for _, d in ipairs(visual:GetDescendants()) do
		if d:IsA("BasePart") and d.Name == screen.Part then
			local best, bestDot = Enum.NormalId.Front, -2
			for _, face in ipairs(Enum.NormalId:GetEnumItems()) do
				local dot = d.CFrame:VectorToWorldSpace(Vector3.FromNormalId(face)):Dot(front)
				if dot > bestDot then
					best, bestDot = face, dot
				end
			end
			local gui = Instance.new("SurfaceGui")
			gui.Name = "ScreenImage"
			gui.Face = best
			gui.LightInfluence = 0
			gui.Brightness = 1.4
			local label = Instance.new("ImageLabel")
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.Image = image
			label.Parent = gui
			gui.Parent = d
			local glow = Instance.new("SurfaceLight")
			glow.Name = "ScreenGlow"
			glow.Face = best
			glow.Range = 7
			glow.Angle = 120
			glow.Brightness = 0.7
			glow.Color = Color3.fromRGB(130, 150, 255)
			glow.Parent = d
		end
	end
end

export type Report = { Dressed: number, Missing: { [string]: number } }

local function hidePlaceholder(model: Instance)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and not d:FindFirstAncestor(OwnerModels.VISUAL_NAME) then
			d.Transparency = 1
			d.CastShadow = false
			if d:GetAttribute("Interactable") ~= true then
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
			end
		elseif (d:IsA("Decal") or d:IsA("Texture") or d:IsA("SurfaceGui")) and not d:FindFirstAncestor(OwnerModels.VISUAL_NAME) then
			if d:IsA("SurfaceGui") then
				d.Enabled = false
			else
				d.Transparency = 1
			end
		end
	end
end

-- Builds the visual: one clone, or a row of clones along the pivot's X axis to fill OwnerSpan.
local function buildVisual(modelName: string, pivot: CFrame, span: number?, solid: boolean): Model?
	local first = OwnerModels.Clone(modelName, { Collision = if solid then "Solid" else "None" })
	if not first then
		return nil
	end
	local holder = Instance.new("Model")
	holder.Name = OwnerModels.VISUAL_NAME
	holder:SetAttribute("OwnerModel", modelName)
	local count = 1
	local width = 0
	if span and span > 0 then
		first:PivotTo(CFrame.new())
		width = OwnerModels.VisibleSize(first).X
		count = AssetFit.TileCount(span, width)
	end
	for i = 1, count do
		local m = if i == 1 then first else OwnerModels.Clone(modelName, { Collision = if solid then "Solid" else "None" })
		if m then
			local offset = (i - (count + 1) / 2) * width
			m:PivotTo(pivot * CFrame.new(offset, 0, 0))
			m.Parent = holder
		end
	end
	holder.WorldPivot = pivot
	return holder
end

local function dressOne(inst: Instance, report: Report): boolean
	local key = inst:GetAttribute("AssetKey")
	local pivot = inst:GetAttribute("OwnerPivot")
	if typeof(key) ~= "string" or typeof(pivot) ~= "CFrame" then
		return false
	end
	local entry = AssetRegistry.ForAssetKey(key)
	if not entry then
		return false
	end
	local modelName = OwnerModels.ForAssetKey(key)
	if not modelName then
		report.Missing[entry.ModelName] = (report.Missing[entry.ModelName] or 0) + 1
		return false
	end
	local old = inst:FindFirstChild(OwnerModels.VISUAL_NAME)
	if old then
		old:Destroy()
	end
	local span = inst:GetAttribute("OwnerSpan")
	local spanN = if typeof(span) == "number" then span else nil

	if inst:IsA("BasePart") and inst:GetAttribute("OwnerSpot") ~= true then
		-- gameplay proxy: keeps its prompt and collision, the model is only drawn
		local visual = OwnerModels.AttachToProxy(inst, modelName, pivot)
		return visual ~= nil
	end

	local solid = entry.Kind == "Furniture" and not inst:IsA("BasePart")
	local visual = buildVisual(modelName, pivot, spanN, solid)
	if not visual then
		return false
	end
	if inst:IsA("Model") then
		hidePlaceholder(inst)
	end
	if entry.Screen then
		addScreen(visual, entry.Screen, pivot.LookVector)
	end
	visual.Parent = inst
	inst:SetAttribute("OwnerModel", modelName)
	return true
end

-- Dresses every marked instance under `root` (normally Workspace.AuthoredMap). Call it before
-- room states move furniture into ServerStorage so the cached copies carry the visual too.
function OwnerAssetDresser.Dress(root: Instance): Report
	local report: Report = { Dressed = 0, Missing = {} }
	local replaced: { BasePart } = {}
	for _, d in ipairs(root:GetDescendants()) do
		if dressOne(d, report) then
			report.Dressed += 1
		end
		if d:IsA("BasePart") and typeof(d:GetAttribute("OwnerReplacedBy")) == "string" then
			table.insert(replaced, d)
		end
	end
	for _, part in ipairs(replaced) do
		if OwnerModels.ForAssetKey(part:GetAttribute("OwnerReplacedBy")) then
			part.Transparency = 1
			part.CanCollide = false
			part.CanQuery = false
			part.CastShadow = false
		end
	end
	return report
end

-- Draws the owner's model for an item inside a pickup / dropped-item proxy part.
-- restPos is where the placeholder stood (bottom centre); yawDegrees turns the front.
function OwnerAssetDresser.DressPickup(part: BasePart, itemId: string, restPos: Vector3, yawDegrees: number?)
	local modelName = OwnerModels.ForItem(itemId)
	if not modelName then
		return
	end
	OwnerModels.AttachToProxy(part, modelName, CFrame.new(restPos) * CFrame.Angles(0, math.rad(yawDegrees or 0), 0))
end

return OwnerAssetDresser
