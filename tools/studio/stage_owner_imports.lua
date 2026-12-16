-- stage_owner_imports.lua (0.7.4a) — paste into Roblox Studio's Command Bar after importing the FBX.
-- Moves every imported owner model (name like "A01_01_CannedBeans") from Workspace into
-- ServerStorage.OwnerAssetsStaging, wraps a lone MeshPart in a Model, anchors it, removes scripts and
-- prompts, and prints which of the 55 names are still missing. It does not upload or delete anything else.
local SS = game:GetService("ServerStorage")
local staging = SS:FindFirstChild("OwnerAssetsStaging") or Instance.new("Folder")
staging.Name = "OwnerAssetsStaging"
staging.Parent = SS
local moved = 0
-- Workspace itself is a Model (WorldRoot), so look for a Model ancestor below Workspace only.
local function insideModel(inst)
	local p = inst.Parent
	while p and p ~= workspace do
		if p:IsA("Model") then
			return true
		end
		p = p.Parent
	end
	return false
end
for _, inst in ipairs(workspace:GetDescendants()) do
	if inst.Parent and string.match(inst.Name, "^A0%d_%d%d_%w+$") and (inst:IsA("Model") or inst:IsA("MeshPart")) and not insideModel(inst) then
		local model = inst
		if inst:IsA("MeshPart") then
			model = Instance.new("Model")
			model.Name = inst.Name
			inst.Parent = model
		end
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("LuaSourceContainer") or d:IsA("ProximityPrompt") or d:IsA("ClickDetector") or d:IsA("DragDetector") then
				d:Destroy()
			elseif d:IsA("BasePart") then
				d.Anchored = true
			end
		end
		model.Parent = staging
		moved += 1
	end
end
local have = {}
for _, m in ipairs(staging:GetChildren()) do have[m.Name] = true end
local batches = { A01 = 8, A02 = 8, A03 = 10, A04 = 11, A05 = 10, A06 = 8 }
print(("[stage_owner_imports] moved %d, staging now holds %d models (expected 55)"):format(moved, #staging:GetChildren()))
for b, n in pairs(batches) do
	local c = 0
	for name in pairs(have) do if string.sub(name, 1, 3) == b then c += 1 end end
	if c < n then warn(("[stage_owner_imports] %s: %d of %d imported"):format(b, c, n)) end
end
print("[stage_owner_imports] next: right-click ServerStorage.OwnerAssetsStaging > Save to File... (.rbxm), then run lune run tools/assets/split_owner_assets.luau <file>")
