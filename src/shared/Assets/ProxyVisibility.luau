--!strict
--[[
	ProxyVisibility.luau (0.7.4a)
	Shows or hides a gameplay proxy part (an expedition site pickup) together with the owner model
	drawn inside it ("OwnerVisual", see OwnerModels.AttachToProxy).

	Collected site pickups are hidden rather than destroyed, so the next expedition can reuse them.
	Hiding only the proxy left the owner model visible after collection, and showing the proxy again
	(Transparency 0) brought the grey placeholder back around the owner model.
	Each visual part's own transparency is remembered in an attribute so glass and other see-through
	parts come back as they were.
]]

local ProxyVisibility = {}

local VISUAL_NAME = "OwnerVisual"
local BASE_ATTR = "ProxyBaseTransparency"

local function eachVisualPiece(visual: Instance, fn: (Instance) -> ())
	if visual:IsA("BasePart") or visual:IsA("Decal") or visual:IsA("Texture") then
		fn(visual)
	end
	for _, d in ipairs(visual:GetDescendants()) do
		if d:IsA("BasePart") or d:IsA("Decal") or d:IsA("Texture") then
			fn(d)
		end
	end
end

function ProxyVisibility.SetShown(proxy: BasePart, shown: boolean)
	local visual = proxy:FindFirstChild(VISUAL_NAME)
	-- the placeholder is only drawn when no owner model stands in for it
	proxy.Transparency = if shown and not visual then 0 else 1
	proxy.CanCollide = shown
	if not visual then
		return
	end
	eachVisualPiece(visual, function(piece: any)
		if piece:GetAttribute(BASE_ATTR) == nil then
			piece:SetAttribute(BASE_ATTR, piece.Transparency)
		end
		piece.Transparency = if shown then piece:GetAttribute(BASE_ATTR) else 1
	end)
end

return ProxyVisibility
