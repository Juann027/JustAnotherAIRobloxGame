--!strict
--[[
	OwnerModels.luau (0.7.4a)
	Runtime access to the owner's imported models.

	Where the models live
	  ReplicatedStorage.OwnerAssets (Rojo: assets/roblox/OwnerAssets). Each model keeps its original
	  name (e.g. "A01_01_CannedBeans") and may sit in any sub-folder or .rbxm file under it. Until a
	  model is imported there, every lookup returns nil and callers keep their placeholder, so the
	  game behaves exactly as before.

	What a clone gets
	  * scripts, ProximityPrompts, ClickDetectors and DragDetectors removed (only the server's own
	    focus prompts may exist in the world; see INC-2026-12-15-09 / INC-2026-12-16-13)
	  * magenta marker parts (_Hinge, _Pivot, _Mark12, ...) hidden and non-colliding
	  * every part anchored, scaled by the registry's policy
	  * pivot moved to the bottom centre of the visible geometry, turned by
	    Config.Assets.ImportFrontYawDegrees, so PivotTo(cf) stands the model on cf's position
	    with its front facing cf.LookVector
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = script.Parent.Parent
local Config = require(Shared:WaitForChild("Config")) :: any
local AssetRegistry = require(script.Parent:WaitForChild("AssetRegistry")) :: any

local OwnerModels = {}

OwnerModels.LIBRARY_NAME = "OwnerAssets"
OwnerModels.VISUAL_NAME = "OwnerVisual"
OwnerModels.MARKER_TOKENS = { "_Hinge", "_Pivot", "_Mark12", "_Mark3", "_Press", "_Eject" }

local STRIP_CLASSES = { "LuaSourceContainer", "ProximityPrompt", "ClickDetector", "DragDetector", "Tool" }

-- Per-model front correction from the registry (0 for almost every model).
local function entryYaw(modelName: string): number
	local e = AssetRegistry.Get(modelName)
	return if e and e.FrontYawDegrees then e.FrontYawDegrees else 0
end

local templateCache: { [string]: Model } = {}
local missingSince: { [string]: number } = {}
local RECHECK_SECONDS = 5 -- the library may stream in or be re-synced after start

function OwnerModels.IsMarker(name: string): boolean
	for _, token in ipairs(OwnerModels.MARKER_TOKENS) do
		if string.find(name, token, 1, true) then
			return true
		end
	end
	return false
end

function OwnerModels.Library(): Instance?
	return ReplicatedStorage:FindFirstChild(OwnerModels.LIBRARY_NAME)
end

function OwnerModels.Template(modelName: string): Model?
	local cached = templateCache[modelName]
	if cached and cached.Parent then
		return cached
	end
	templateCache[modelName] = nil
	local miss = missingSince[modelName]
	if miss and os.clock() - miss < RECHECK_SECONDS then
		return nil
	end
	local lib = OwnerModels.Library()
	local found = if lib then lib:FindFirstChild(modelName, true) else nil
	if found and found:IsA("Model") then
		templateCache[modelName] = found
		missingSince[modelName] = nil
		return found
	end
	missingSince[modelName] = os.clock()
	return nil
end

function OwnerModels.IsAvailable(modelName: string): boolean
	return OwnerModels.Template(modelName) ~= nil
end

function OwnerModels.ForItem(itemId: string): string?
	local e = AssetRegistry.ForItem(itemId)
	if e and OwnerModels.IsAvailable(e.ModelName) then
		return e.ModelName
	end
	return nil
end

function OwnerModels.ForAssetKey(assetKey: string?): string?
	if not assetKey then
		return nil
	end
	local e = AssetRegistry.ForAssetKey(assetKey)
	if e and OwnerModels.IsAvailable(e.ModelName) then
		return e.ModelName
	end
	return nil
end

-- Removes anything that could act on the world or on input. Returns how many instances it removed.
function OwnerModels.Sanitize(root: Instance): number
	local removed = 0
	for _, d in ipairs(root:GetDescendants()) do
		for _, class in ipairs(STRIP_CLASSES) do
			if d.Parent and d:IsA(class) then
				d:Destroy()
				removed += 1
				break
			end
		end
	end
	return removed
end

local function visibleBounds(model: Model): (Vector3, Vector3)
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and not OwnerModels.IsMarker(d.Name) then
			local cf, half = d.CFrame, d.Size / 2
			for _, sx in ipairs({ -1, 1 }) do
				for _, sy in ipairs({ -1, 1 }) do
					for _, sz in ipairs({ -1, 1 }) do
						local p = cf:PointToWorldSpace(Vector3.new(half.X * sx, half.Y * sy, half.Z * sz))
						lo = Vector3.new(math.min(lo.X, p.X), math.min(lo.Y, p.Y), math.min(lo.Z, p.Z))
						hi = Vector3.new(math.max(hi.X, p.X), math.max(hi.Y, p.Y), math.max(hi.Z, p.Z))
					end
				end
			end
		end
	end
	return lo, hi
end

-- Scale that makes the imported template match the real size measured from the original FBX
-- (OwnerAssetManifest) times the registry's policy (PropScale for hand props). It does not depend
-- on the unit chosen in Studio's importer: a model imported in centimetres or metres ends up the same.
local normalScaleCache: { [Model]: number } = {}
function OwnerModels.NormalScale(modelName: string, template: Model): number
	local cached = normalScaleCache[template]
	if cached then
		return cached
	end
	local scale = AssetRegistry.TemplateScale(modelName, Config.Assets)
	local facts = AssetRegistry.Facts(modelName)
	if facts then
		local lo, hi = visibleBounds(template)
		if lo.X ~= math.huge then
			local ext = hi - lo
			local have = math.max(ext.X, ext.Y, ext.Z)
			local w, h, d = AssetRegistry.SizeStuds(modelName, Config.Assets)
			local want = math.max(w, h, d)
			if have > 1e-4 and want > 1e-4 then
				scale = want / have
			end
		end
	end
	normalScaleCache[template] = scale
	return scale
end

export type CloneOptions = {
	Collision: ("None" | "Solid")?, -- None: purely visual (default); Solid: collides and blocks rays
	CastShadow: boolean?,
	Scale: number?, -- multiplies the template as-is (skips the size normalisation)
}

function OwnerModels.Clone(modelName: string, opts: CloneOptions?): Model?
	local template = OwnerModels.Template(modelName)
	if not template then
		return nil
	end
	local o: CloneOptions = opts or {}
	local model = template:Clone()
	model.Name = modelName
	OwnerModels.Sanitize(model)
	local solid = o.Collision == "Solid"
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			if OwnerModels.IsMarker(d.Name) then
				d.Transparency = 1
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				d.CastShadow = false
			else
				d.CanCollide = solid
				d.CanQuery = solid
				d.CanTouch = false
				if o.CastShadow == false then
					d.CastShadow = false
				end
			end
		end
	end
	local scale = o.Scale or OwnerModels.NormalScale(modelName, template)
	if math.abs(scale - 1) > 1e-3 then
		model:ScaleTo(model:GetScale() * scale)
	end
	local lo, hi = visibleBounds(model)
	if lo.X ~= math.huge then
		model.WorldPivot = CFrame.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2)
			* CFrame.Angles(0, math.rad(Config.Assets.ImportFrontYawDegrees + entryYaw(modelName)), 0)
	end
	model:SetAttribute("OwnerModel", modelName)
	return model
end

-- Size of the visible geometry of a placed clone (world axes).
function OwnerModels.VisibleSize(model: Model): Vector3
	local lo, hi = visibleBounds(model)
	return hi - lo
end

-- Draws an owner model inside an existing gameplay proxy part (pickup, dropped item, storage prop).
-- The proxy keeps its prompt, attributes, collision and query behaviour; it only becomes invisible.
-- `rest` is where the model stands: bottom centre, facing rest.LookVector.
function OwnerModels.AttachToProxy(proxy: BasePart, modelName: string?, rest: CFrame): Model?
	if not modelName then
		return nil
	end
	local old = proxy:FindFirstChild(OwnerModels.VISUAL_NAME)
	if old then
		old:Destroy()
	end
	local model = OwnerModels.Clone(modelName, { Collision = "None" })
	if not model then
		return nil
	end
	model.Name = OwnerModels.VISUAL_NAME
	model:PivotTo(rest)
	model.Parent = proxy
	proxy.Transparency = 1
	proxy.CastShadow = false
	proxy:SetAttribute("OwnerModel", modelName)
	return model
end

-- A ViewportFrame showing the owner's model for an inventory item, or nil while it is not imported.
function OwnerModels.CreateViewport(itemId: string, size: number): ViewportFrame?
	local modelName = OwnerModels.ForItem(itemId)
	if not modelName then
		return nil
	end
	local model = OwnerModels.Clone(modelName, { Collision = "None", Scale = 1 })
	if not model then
		return nil
	end
	local vf = Instance.new("ViewportFrame")
	vf.Name = "OwnerPreview"
	vf.Size = UDim2.fromOffset(size, size)
	vf.BackgroundTransparency = 1
	vf.Ambient = Color3.fromRGB(170, 166, 156)
	vf.LightColor = Color3.fromRGB(255, 244, 226)
	vf.LightDirection = Vector3.new(-1, -1.4, -0.8)
	model:PivotTo(CFrame.new())
	local extent = OwnerModels.VisibleSize(model)
	local radius = math.max(extent.Magnitude / 2, 0.05)
	local centre = Vector3.new(0, extent.Y / 2, 0)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local dir = Vector3.new(0.55, 0.45, -1).Unit -- three-quarter view of the front (-Z)
	local distance = radius / math.sin(math.rad(camera.FieldOfView / 2)) * 1.05
	camera.CFrame = CFrame.lookAt(centre + dir * distance, centre)
	camera.Parent = vf
	vf.CurrentCamera = camera
	model.Parent = vf
	return vf
end

return OwnerModels
