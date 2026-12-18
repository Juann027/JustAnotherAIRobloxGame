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

-- Park-Miller minimal standard generator. s * 16807 stays below 2^53, so every step is exact in a
-- double (the previous multiplier 1103515245 overflowed that and lost the low bits).
local function lcg(seed: number): () -> number
	local s = math.floor(math.abs(seed)) % 2147483647
	if s == 0 then
		s = 1
	end
	return function()
		s = (s * 16807) % 2147483647
		return s / 2147483647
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

-- Seed for one decor volume. Sibling volumes share a full name, so the authored position (rounded to
-- a tenth of a stud, identical on every client) tells them apart.
function AssetFit.VolumeSeed(fullName: string, x: number, y: number, z: number): number
	local function r(n: number): number
		return math.floor(n * 10 + 0.5)
	end
	return AssetFit.Seed(string.format("%s@%d,%d,%d", fullName, r(x), r(y), r(z)))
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
	EmptyChance: number?, -- chance of a ransacked gap before each cluster (default 0.12)
	EmptyWidth: number?, -- a gap is 1..EmptyWidth product widths (default 2)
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
	-- Shuffled bag: a shelf shows every product that fits before it repeats one, so few volumes in a
	-- pool still show all of the pool's products.
	local bag: { Footprint } = {}
	local function nextModel(): Footprint
		if #bag == 0 then
			for i, f in ipairs(fits) do
				bag[i] = f
			end
			for i = #bag, 2, -1 do
				local j = math.floor(rnd() * i) + 1
				bag[i], bag[j] = bag[j], bag[i]
			end
		end
		return table.remove(bag) :: Footprint
	end
	while #out < maxItems do
		local m = nextModel()
		-- ransacked gap, never before the first facing: on a short shelf it would leave nothing at all
		if rnd() < (opts.EmptyChance or 0.12) and #out > 0 then
			pos += m.W * (1 + math.floor(rnd() * (opts.EmptyWidth or 2)))
		end
		-- a cluster takes at most about a third of the run, so wide products (backpacks) leave room for others
		local cluster = math.min(2 + math.floor(rnd() * 3), math.max(1, math.floor((opts.Length / 3 + gap) / (m.W + gap))))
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
