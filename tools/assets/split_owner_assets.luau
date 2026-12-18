--[[
	split_owner_assets.luau (0.7.4a)

	Turns one Studio export of the imported owner models into the per-model files Rojo syncs to
	ReplicatedStorage.OwnerAssets, and checks them.

	  lune run tools/assets/split_owner_assets.luau <export.rbxm | place.rbxl> [--dry-run]

	The export is the ServerStorage.OwnerAssetsStaging folder saved with "Save to File..." (or a
	whole place file that contains it). For each of the 55 names in OwnerAssetManifest it:
	  * finds the Model (or a lone MeshPart, which it wraps in a Model of the same name)
	  * removes scripts, ProximityPrompts, ClickDetectors, DragDetectors and Tools
	  * checks every MeshPart has a MeshId (an uploaded asset), and reports textures
	  * writes assets/roblox/OwnerAssets/<Batch folder>/<Name>.rbxm
	Then it prints the status table used in docs/assets/OWNER_ASSET_STATUS.md.

	It never uploads anything and never invents an asset id: a MeshPart without MeshId is reported
	as blocked and its file is not written.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Manifest = require("../../src/shared/Assets/OwnerAssetManifest")

local OUT = "assets/roblox/OwnerAssets"
local STRIP = { "LuaSourceContainer", "ProximityPrompt", "ClickDetector", "DragDetector", "Tool" }

local inputPath = process.args[1]
local dryRun = table.find(process.args, "--dry-run") ~= nil
if not inputPath then
	print("usage: lune run tools/assets/split_owner_assets.luau <export.rbxm | place.rbxl> [--dry-run]")
	process.exit(2)
end

local raw = fs.readFile(inputPath)
local roots
if string.match(inputPath, "%.rbxlx?$") then
	roots = { roblox.deserializePlace(raw) }
else
	roots = roblox.deserializeModel(raw)
end

local function findByName(name: string)
	for _, root in ipairs(roots) do
		if root.Name == name then
			return root
		end
		local hit = root:FindFirstChild(name, true)
		if hit then
			return hit
		end
	end
	return nil
end

local function batchFolder(entry): string
	local dir = string.match(entry.Source, "Survival_Horror_Assets_Roblox/([^/]+)/")
	return dir or entry.Batch
end

local rows = {}
local written, blocked, missing = 0, 0, 0
for _, entry in ipairs(Manifest) do
	local found = findByName(entry.Name)
	local status, note = "available", "not in export"
	if found then
		local model = found
		if not found:IsA("Model") then
			if found:IsA("BasePart") then
				model = roblox.Instance.new("Model")
				model.Name = entry.Name
				found = found:Clone()
				found.Parent = model
			else
				model = nil
			end
		else
			model = found:Clone()
		end
		if not model then
			status, note = "blocked", "found a " .. found.ClassName .. ", expected Model or MeshPart"
		else
			local removed = 0
			for _, d in ipairs(model:GetDescendants()) do
				for _, class in ipairs(STRIP) do
					if d.Parent and d:IsA(class) then
						d:Destroy()
						removed += 1
						break
					end
				end
			end
			local meshes, noId, textured = 0, 0, 0
			for _, d in ipairs(model:GetDescendants()) do
				if d.ClassName == "MeshPart" then
					meshes += 1
					local id = tostring(d.MeshId or "")
					if id == "" then
						noId += 1
					end
					if tostring(d.TextureID or "") ~= "" or d:FindFirstChildWhichIsA("SurfaceAppearance") then
						textured += 1
					end
				end
			end
			if meshes == 0 then
				status, note = "blocked", "no MeshPart inside"
				blocked += 1
			elseif noId > 0 then
				status, note = "blocked", string.format("%d of %d MeshParts have no MeshId (not uploaded)", noId, meshes)
				blocked += 1
			else
				local dir = OUT .. "/" .. batchFolder(entry)
				if not dryRun then
					fs.writeDir(dir)
					fs.writeFile(dir .. "/" .. entry.Name .. ".rbxm", roblox.serializeModel({ model }))
				end
				written += 1
				status = "integrated (pending Studio check)"
				note = string.format("%d MeshParts, %d textured%s", meshes, textured, if removed > 0 then string.format(", %d scripts/prompts removed", removed) else "")
			end
		end
	else
		missing += 1
	end
	table.insert(rows, string.format("| %s | %s | %s |", entry.Name, status, note))
end

print("| Model | Status | Note |")
print("|---|---|---|")
for _, r in ipairs(rows) do
	print(r)
end
print(string.format("\n%d written%s, %d blocked, %d not in export (of %d)", written, if dryRun then " (dry run)" else "", blocked, missing, #Manifest))
if blocked > 0 then
	process.exit(1)
end
