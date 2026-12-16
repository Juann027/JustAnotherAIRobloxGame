--!strict
--[[
	AssetFit.luau (0.7.4a)
	Pure layout math for the owner's models (no Roblox instances, so it runs under Lune tests).

	PlanShelf fills one shelf run with rows of product facings, the way a store shelf looks after a
	partial ransack: short clusters of the same product, occasional empty gaps, nothing taller than
	the shelf clearance and nothing deeper than the shelf. It is deterministic for a given seed, so
	every client builds the same shelves.
]]

local AssetFit = {}

export type Footprint = { Name: string, W: number, D: number, H: number }
export type Placement = { Name: string, Along: number, Across: number, W: number, D: number, H: number }

local function lcg(seed: number): () -> number
	local s = math.floor(math.abs(seed)) % 2147483647
	if s == 0 then
		s = 1
	end
	return function()
		s = (s * 1103515245 + 12345) % 2147483648
		return s / 2147483648
	end
end

-- Stable seed from a string (e.g. an instance's full name) so every client agrees.
function AssetFit.Seed(text: string): number
	local h = 5381
	for i = 1, #text do
		h = (h * 33 + string.byte(text, i)) % 2147483647
	end
	return h
end

function AssetFit.PlanShelf(opts: {
	Length: number,
	Depth: number,
	Clearance: number,
	Models: { Footprint },
	Seed: number,
	Gap: number?,
	MaxRows: number?,
	MaxItems: number?,
}): { Placement }
	local gap = opts.Gap or 0.06
	local maxRows = opts.MaxRows or 2
	local maxItems = opts.MaxItems or math.huge
	local fits = {}
	for _, m in ipairs(opts.Models) do
		if m.H <= opts.Clearance and m.D <= opts.Depth and m.W <= opts.Length and m.W > 0 then
			table.insert(fits, m)
		end
	end
	local out: { Placement } = {}
	if #fits == 0 then
		return out
	end
	local rnd = lcg(opts.Seed)
	local pos = 0
	while #out < maxItems do
		local m = fits[math.floor(rnd() * #fits) + 1]
		if rnd() < 0.12 then
			pos += m.W * (1 + math.floor(rnd() * 2)) -- ransacked gap
		end
		local cluster = 2 + math.floor(rnd() * 3)
		local placedAny = false
		for _ = 1, cluster do
			if pos + m.W > opts.Length + 1e-6 or #out >= maxItems then
				break
			end
			local rows = math.max(1, math.min(maxRows, math.floor((opts.Depth + gap) / (m.D + gap))))
			for r = 0, rows - 1 do
				if #out >= maxItems then
					break
				end
				table.insert(out, {
					Name = m.Name,
					Along = pos + m.W / 2,
					Across = r * (m.D + gap) + m.D / 2,
					W = m.W,
					D = m.D,
					H = m.H,
				})
			end
			pos += m.W + gap
			placedAny = true
		end
		if not placedAny then
			-- the chosen product no longer fits; try the narrowest one once before stopping
			local narrow = fits[1]
			for _, f in ipairs(fits) do
				if f.W < narrow.W then
					narrow = f
				end
			end
			if pos + narrow.W > opts.Length + 1e-6 then
				break
			end
			pos += narrow.W + gap
		end
	end
	return out
end

-- Uniform scale that makes a model of `size` fit inside `box` (never enlarges beyond `maxScale`).
function AssetFit.FitScale(size: { X: number, Y: number, Z: number }, box: { X: number, Y: number, Z: number }, maxScale: number?): number
	local s = math.min(box.X / size.X, box.Y / size.Y, box.Z / size.Z)
	return math.min(s, maxScale or math.huge)
end

-- How many copies of a cabinet of `width` sit side by side on a counter of `length` (at least 1).
function AssetFit.TileCount(length: number, width: number): number
	return math.max(1, math.floor((length + 1e-6) / width))
end

return AssetFit
