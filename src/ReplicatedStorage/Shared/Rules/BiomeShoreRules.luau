--!strict
-- Cut the existing islands in pivot-independent XZ coordinates. All measurements are studs.
local loadModule = require :: any
local EnvironmentRules = if script
	then require((script.Parent :: any).EnvironmentRules)
	else loadModule("./EnvironmentRules")

local BiomeShoreRules = {}

export type Rect = {
	id: string,
	kind: "StartPlaza" | "CenterLane" | "LeftLane" | "RightLane" | "Bridge",
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
}

type Coast = {
	outer: { number },
	rightOuter: { number }?,
	canal: number,
	rightCanal: number?,
	center: { number },
	rightCenter: { number }?,
}

-- North to south. Side banks widen the canal between landings. Center cuts
-- move the widest reach toward the entrance, mid-lane or gate respectively.
local COASTS: { [string]: Coast } = {
	ForestCavern = { outer = { 14, 4, 4, 14 }, canal = 6, center = { 0, 0, 0, 10 } },
	MossyMire = { outer = { 4, 18, 6, 14 }, canal = 10, center = { 0, 8, 8, 0 } },
	SunlitCanyon = {
		outer = { 6, 22, 8, 18 },
		rightOuter = { 18, 8, 4, 12 },
		canal = 12,
		rightCanal = 6,
		center = { 0, 12, 6, 0 },
		rightCenter = { 8, 0, 0, 0 },
	},
	VolcanicDepths = { outer = { 20, 4, 20, 4 }, canal = 8, center = { 12, 6, 0, 0 } },
	FrostAbyss = { outer = { 18, 6, 6, 18 }, canal = 10, center = { 10, 6, 0, 0 } },
}

local function isLanding(r: Rect): boolean
	return r.kind == "Bridge"
		and (string.find(r.id, "WestBridge", 1, true) ~= nil or string.find(r.id, "EastBridge", 1, true) ~= nil)
end

-- Legacy plates overlap by design. Split touching lane pieces at the midpoint
-- of their overlap and give the plaza and each vertical bridge its full deck.
local function trimEnds(r: Rect, rects: { Rect }): (number, number)
	local lo, hi = r.minZ, r.maxZ
	for _, other in rects do
		if
			other == r
			or other.maxX <= r.minX
			or other.minX >= r.maxX
			or other.maxZ <= r.minZ
			or other.minZ >= r.maxZ
		then
			continue
		end
		local same = other.kind == r.kind
		if same or other.kind == "StartPlaza" or (other.kind == "Bridge" and not isLanding(other)) then
			if other.minZ < r.minZ then
				lo = math.max(lo, if same then (r.minZ + other.maxZ) / 2 else other.maxZ)
			else
				hi = math.min(hi, if same then (r.maxZ + other.minZ) / 2 else other.minZ)
			end
		end
	end
	return lo, hi
end

local function shapeBand(b: Rect, band: number, outerBand: number, coast: Coast, landings: { Rect })
	if b.kind == "CenterLane" then
		-- Leave the PinchedGate neck and the 36-stud stepping decks clear.
		b.minX = math.max(b.minX, math.min(-20, b.minX + coast.center[band]))
		b.maxX = math.min(b.maxX, math.max(20, b.maxX - (coast.rightCenter or coast.center)[band]))
		return
	end
	local right = b.kind == "RightLane"
	local cuts = if right then coast.rightOuter or coast.outer else coast.outer
	local setback = if right then coast.rightCanal or coast.canal else coast.canal
	local originalInner = if right then b.minX else -b.maxX
	local inner = originalInner
	local outer = math.min(if right then b.maxX else -b.minX, 222 - cuts[outerBand])
	if band == 3 then
		inner += setback
	end
	for _, bridge in landings do
		if (bridge.minX > 0) == right and b.minZ < bridge.maxZ and b.maxZ > bridge.minZ then
			-- Match the actual abutment, including the WideCenter minimum span
			-- and the wider ZigZagCauseway boss approach.
			inner = math.max(originalInner, if right then bridge.maxX else -bridge.minX)
		end
	end
	b.minX = if right then inner else -outer
	b.maxX = if right then outer else -inner
end

function BiomeShoreRules.reshape(floor: number, variant: string, rects: { Rect }): { Rect }
	if type(floor) ~= "number" or floor < 1 or floor > 15 or floor % 1 ~= 0 then
		return rects
	end
	local coast = COASTS[EnvironmentRules.resolveBiomeId(floor)]
	local landings = {}
	local north, south = math.huge, -math.huge
	local centerNorth, centerSouth = math.huge, -math.huge
	for _, r in rects do
		if isLanding(r) then
			table.insert(landings, r)
		elseif r.kind == "CenterLane" then
			centerNorth = math.min(centerNorth, r.minZ)
			centerSouth = math.max(centerSouth, r.maxZ)
		elseif r.kind == "LeftLane" or r.kind == "RightLane" then
			north = math.min(north, r.minZ)
			south = math.max(south, r.maxZ)
		end
	end

	local out: { Rect } = {}
	for _, r in rects do
		if r.kind == "Bridge" or r.kind == "StartPlaza" then
			table.insert(out, r)
			continue
		end
		local center = r.kind == "CenterLane"
		local startZ = if center then centerNorth else north
		local length = (if center then centerSouth else south) - startZ
		local lo, hi = trimEnds(r, rects)
		-- Use the ratios of the whole lane. Small islands get a single
		-- representative section, not four new slices at each bridge.
		local minSpan = if variant == "SteppingIsles" then 54 else 32
		local index = 0
		for _, ratio in { 0.22, 0.5, 0.78, 1 } do
			local stop = if ratio == 1 then hi else startZ + length * ratio
			if ratio ~= 1 and (stop - lo < minSpan or hi - stop < minSpan) then
				continue
			end
			if stop <= lo then
				continue
			end
			local t = ((lo + stop) * 0.5 - startZ) / length
			local band = if t < 0.22 then 1 elseif t < 0.5 then 2 elseif t < 0.78 then 3 else 4
			local b = table.clone(r)
			b.minZ, b.maxZ = lo, stop
			-- Two extra crossings per lane already make eight exposed corners.
			-- Give each stepping island one outer edge but retain the mid-channel bay.
			local outerBand = if variant == "SteppingIsles" and band == 3 then 2 else band
			shapeBand(b, band, outerBand, coast, landings)
			local previous = out[#out]
			if
				previous
				and previous.kind == b.kind
				and previous.maxZ == lo
				and previous.minX == b.minX
				and previous.maxX == b.maxX
			then
				previous.maxZ = stop
			else
				index += 1
				if index > 1 then
					b.id = r.id .. "_" .. index
				end
				table.insert(out, b)
			end
			lo = stop
		end
	end
	return out
end

return BiomeShoreRules
