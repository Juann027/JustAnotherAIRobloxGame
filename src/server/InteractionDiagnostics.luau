--!strict
--[[
	InteractionDiagnostics.luau (0.7.4a)
	Read-only start-up scan for input paths that bypass the game's focus + E/F interaction
	(INC-2026-12-15-09, INC-2026-12-16-13: the owner reports that both mouse buttons still collect
	items while the HUD shows E).

	The repository itself has no mouse path to a pickup (see tests "input guard"). If mouse clicks
	still collect in the owner's place, the cause is something in the place that Rojo does not
	manage: Rojo only replaces the folders listed in default.project.json and leaves every other
	instance alone, so an old script, a ClickDetector or a native ProximityPrompt from an earlier
	build or from the owner's sample scripts (PropHinges.lua / AnalogProps.lua) keeps running.

	This module only reads and prints. It changes nothing in the place.
	Output lines start with "[InteractionDiagnostics]" so they are easy to copy from the Output window.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local StarterGui = game:GetService("StarterGui")
local StarterPack = game:GetService("StarterPack")
local ProximityPromptService = game:GetService("ProximityPromptService")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local InteractionDiagnostics = {}

local TAG = "[InteractionDiagnostics]"

-- Folders whose scripts come from this repository through Rojo.
local function managedRoots(): { Instance }
	local roots: { Instance } = {}
	local function add(parent: Instance, name: string)
		local child = parent:FindFirstChild(name)
		if child then
			table.insert(roots, child)
		end
	end
	add(ServerScriptService, "Server")
	add(ReplicatedStorage, "Shared")
	local sps = StarterPlayer:FindFirstChild("StarterPlayerScripts")
	if sps then
		add(sps, "Client")
	end
	return roots
end

-- Scripts the engine itself copies into StarterPlayerScripts at Play (default camera, controls and
-- character sounds). Live check 2026-12-16: these were the only 44 "findings" in a clean place.
local ENGINE_PLAYER_SCRIPTS = { PlayerModule = true, PlayerScriptsLoader = true, RbxCharacterSounds = true }

local function isEngineDefault(inst: Instance): boolean
	local sps = StarterPlayer:FindFirstChild("StarterPlayerScripts")
	if not sps then
		return false
	end
	local node: Instance? = inst
	while node and node.Parent ~= sps do
		node = node.Parent
	end
	return node ~= nil and ENGINE_PLAYER_SCRIPTS[node.Name] == true
end

local function isManaged(inst: Instance, roots: { Instance }): boolean
	for _, root in ipairs(roots) do
		if inst == root or inst:IsDescendantOf(root) then
			return true
		end
	end
	return isEngineDefault(inst)
end

export type Finding = { Kind: string, Path: string }

function InteractionDiagnostics.Scan(): { Finding }
	local roots = managedRoots()
	local findings: { Finding } = {}
	local containers: { Instance } = { workspace, ServerScriptService, ServerStorage, ReplicatedStorage, StarterPlayer, StarterGui, StarterPack }
	for _, container in ipairs(containers) do
		for _, d in ipairs(container:GetDescendants()) do
			if d:IsA("LuaSourceContainer") and not d:IsA("ModuleScript") and not isManaged(d, roots) then
				table.insert(findings, { Kind = "UnmanagedScript", Path = d:GetFullName() })
			elseif d:IsA("ModuleScript") and not isManaged(d, roots) then
				table.insert(findings, { Kind = "UnmanagedModule", Path = d:GetFullName() })
			elseif d:IsA("ClickDetector") then
				table.insert(findings, { Kind = "ClickDetector", Path = d:GetFullName() })
			elseif d:IsA("DragDetector") then
				table.insert(findings, { Kind = "DragDetector", Path = d:GetFullName() })
			elseif d:IsA("ProximityPrompt") then
				if d:GetAttribute("InteractionId") == nil then
					table.insert(findings, { Kind = "NativePrompt", Path = d:GetFullName() })
				elseif d.ClickablePrompt or d.KeyboardKeyCode.Name ~= Config.World.NativePromptKeyboardKey or d.GamepadKeyCode.Name ~= Config.World.NativePromptGamepadKey or d.Style ~= Enum.ProximityPromptStyle.Custom then
					table.insert(findings, { Kind = "ClickablePrompt", Path = d:GetFullName() })
				end
			elseif d:IsA("Tool") then
				table.insert(findings, { Kind = "Tool", Path = d:GetFullName() })
			end
		end
	end
	return findings
end

-- Prints the scan once and logs any native prompt trigger (none should ever happen: every game
-- prompt is Custom, keyed to Config.World.NativePromptKeyboardKey and not clickable, and the server
-- ignores .Triggered anyway).
function InteractionDiagnostics.Run(version: string)
	local findings = InteractionDiagnostics.Scan()
	print(string.format("%s build %s: %d finding(s) outside the repository's input path", TAG, version, #findings))
	for _, f in ipairs(findings) do
		warn(string.format("%s %s %s", TAG, f.Kind, f.Path))
	end
	local logged: { [Instance]: boolean } = {}
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		if logged[prompt] then
			return
		end
		logged[prompt] = true
		warn(string.format("%s native prompt trigger (ignored by the server) %s by %s", TAG, prompt:GetFullName(), player.Name))
	end)
end

return InteractionDiagnostics
