-- Compiles every .lua/.luau file in the repository with Lune's luau.compile (syntax check).
-- Usage: lune run tools/compile_all.luau .
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local root = process.args[1]
local ok, fail, total = 0, 0, 0
local function walk(dir)
	for _, name in ipairs(fs.readDir(dir)) do
		local p = dir .. "/" .. name
		if fs.isDir(p) then
			if name ~= ".git" and name ~= "build" and name ~= "node_modules" then walk(p) end
		elseif string.match(name, "%.luau$") or string.match(name, "%.lua$") then
			total += 1
			local src = fs.readFile(p)
			local success, err = pcall(luau.compile, src)
			if success then ok += 1 else fail += 1; print("FAIL " .. p .. ": " .. tostring(err)) end
		end
	end
end
walk(root)
print(string.format("luau.compile: %d files, %d ok, %d failed", total, ok, fail))
