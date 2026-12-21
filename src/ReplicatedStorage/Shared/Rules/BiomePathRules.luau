--!strict
-- Decorative paths for the 15 dungeon floors. Water gaps, bridge decks, and the
-- start plaza stay on their existing plates. Patches are clipped to lane land.

local loadModule = require :: any
local DungeonLayoutRules = if script
	then require((script.Parent :: any).DungeonLayoutRules)
	else loadModule("./DungeonLayoutRules")
local GroundPatchRules = if script
	then require((script.Parent :: any).GroundPatchRules)
	else loadModule("./GroundPatchRules")
local LegoTerrainRules = if script
	then require((script.Parent :: any).LegoTerrainRules)
	else loadModule("./LegoTerrainRules")

local BiomePathRules = {}

local MAX_PATCHES = 72
local SAMPLE = 1
local FACE_GAP = 0.4
local KEEP = 0.8
local OVERLAP_SLOP = 0.04

local WIDTHS = { 14, 12, 14, 16, 14 }
local BOWS: { { number } } = {
	{ 10, -6 },
	{ -8, 12 },
	{ 12, -10 },
	{ 8, 8 },
	{ 12, 4 },
}
local RIGHT_BOW_3 = { 0, 6 }

type Point = { x: number, z: number }
type Rect = LegoTerrainRules.Rect2D
type Span = {
	a: Point,
	b: Point,
	protectA: boolean,
	protectB: boolean,
}
type Chain = {
	points: { Point },
	protect: { boolean },
}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function zoneIndex(floor: number): number
	return math.ceil(floor / 3)
end

local function dist(a: Point, b: Point): number
	local dx = a.x - b.x
	local dz = a.z - b.z
	return math.sqrt(dx * dx + dz * dz)
end

local function lerp(a: Point, b: Point, t: number): Point
	return { x = a.x + (b.x - a.x) * t, z = a.z + (b.z - a.z) * t }
end

local function scale(v: Point, scalar: number): Point
	return { x = v.x * scalar, z = v.z * scalar }
end

local function add(a: Point, b: Point): Point
	return { x = a.x + b.x, z = a.z + b.z }
end

local function unit(dx: number, dz: number): Point?
	local len = math.sqrt(dx * dx + dz * dz)
	if len < 1e-6 then
		return nil
	end
	return { x = dx / len, z = dz / len }
end

local function outward(dx: number, dz: number, side: number): Point
	local basis = unit(dx, dz)
	if basis == nil then
		return { x = side, z = 0 }
	end
	local px = -basis.z
	local pz = basis.x
	if px * side < 0 then
		px = -px
		pz = -pz
	end
	return { x = px, z = pz }
end

local function inRect(rect: Rect, x: number, z: number): boolean
	return x >= rect.minX - 1e-4 and x <= rect.maxX + 1e-4 and z >= rect.minZ - 1e-4 and z <= rect.maxZ + 1e-4
end

local function findRect(rects: { Rect }, id: string): Rect?
	for _, rect in rects do
		if rect.id == id then
			return rect
		end
	end
	return nil
end

local function bowPair(zone: number, side: number): (number, number)
	if zone == 3 and side > 0 then
		return RIGHT_BOW_3[1], RIGHT_BOW_3[2]
	end
	local row = BOWS[zone]
	return row[1], row[2]
end

local function validInputs(layout: DungeonLayoutRules.FloorLayout, map: LegoTerrainRules.DungeonWalkableMap): boolean
	if type(layout) ~= "table" or type(map) ~= "table" then
		return false
	end
	local floor = layout.floor
	if not isFinite(floor) or floor < 1 or floor > 15 or floor ~= math.floor(floor) then
		return false
	end
	if not isFinite(map.originY) or not isFinite(map.bossArenaCenterX) or not isFinite(map.bossArenaCenterZ) then
		return false
	end
	if not isFinite(map.bossArenaRadius) or map.bossArenaRadius <= 0 then
		return false
	end
	if type(map.rects) ~= "table" or #map.rects == 0 then
		return false
	end
	if type(layout.leftElitePos) ~= "table" or type(layout.rightShrinePos) ~= "table" then
		return false
	end
	if not isFinite(layout.leftElitePos.x) or not isFinite(layout.leftElitePos.z) then
		return false
	end
	if not isFinite(layout.rightShrinePos.x) or not isFinite(layout.rightShrinePos.z) then
		return false
	end
	local centerLane = false
	local leftLane = false
	local rightLane = false
	local plaza = false
	local startWest = false
	local startEast = false
	local bossWest = false
	local bossEast = false
	for _, rect in map.rects do
		if type(rect) ~= "table" then
			continue
		end
		if rect.kind == "CenterLane" then
			centerLane = true
		elseif rect.kind == "LeftLane" then
			leftLane = true
		elseif rect.kind == "RightLane" then
			rightLane = true
		elseif rect.kind == "StartPlaza" then
			plaza = true
		elseif rect.id == "StartWestBridge" then
			startWest = true
		elseif rect.id == "StartEastBridge" then
			startEast = true
		elseif rect.id == "BossWestBridge" then
			bossWest = true
		elseif rect.id == "BossEastBridge" then
			bossEast = true
		end
	end
	return plaza and centerLane and leftLane and rightLane and startWest and startEast and bossWest and bossEast
end

local function pushChain(chains: { Chain }, points: { Point }, protect: { boolean })
	if #points >= 2 then
		table.insert(chains, { points = points, protect = protect })
	end
end

local function crossOk(
	blocked: (number, number) -> boolean,
	x: number,
	z: number,
	px: number,
	pz: number,
	halfW: number
): boolean
	for _, factor in { -1, -0.5, 0, 0.5, 1 } do
		if blocked(x + px * halfW * factor, z + pz * halfW * factor) then
			return false
		end
	end
	return true
end

local function refine(
	blocked: (number, number) -> boolean,
	a: Point,
	b: Point,
	tInvalid: number,
	tValid: number,
	px: number,
	pz: number,
	halfW: number
): number
	local lo = tInvalid
	local hi = tValid
	for _ = 1, 14 do
		local mid = (lo + hi) * 0.5
		local point = lerp(a, b, mid)
		if crossOk(blocked, point.x, point.z, px, pz, halfW) then
			hi = mid
		else
			lo = mid
		end
	end
	return hi
end

local function clipSegment(
	blocked: (number, number) -> boolean,
	a: Point,
	b: Point,
	halfW: number,
	protectA: boolean,
	protectB: boolean
): { Span }
	local length = dist(a, b)
	if length < 0.2 then
		return {}
	end
	local dx = (b.x - a.x) / length
	local dz = (b.z - a.z) / length
	local px = -dz
	local pz = dx
	local steps = math.max(1, math.ceil(length / SAMPLE))
	local valid: { boolean } = {}
	for index = 0, steps do
		local point = lerp(a, b, index / steps)
		valid[index] = crossOk(blocked, point.x, point.z, px, pz, halfW)
	end
	local spans: { Span } = {}
	local index = 0
	while index <= steps do
		if valid[index] ~= true then
			index += 1
			continue
		end
		local finish = index
		while finish + 1 <= steps and valid[finish + 1] == true do
			finish += 1
		end
		local t0 = index / steps
		local t1 = finish / steps
		if index > 0 then
			t0 = refine(blocked, a, b, (index - 1) / steps, index / steps, px, pz, halfW)
		end
		if finish < steps then
			t1 = refine(blocked, a, b, (finish + 1) / steps, finish / steps, px, pz, halfW)
		end
		local startPoint = lerp(a, b, t0)
		local endPoint = lerp(a, b, t1)
		if dist(startPoint, endPoint) >= 0.2 then
			table.insert(spans, {
				a = startPoint,
				b = endPoint,
				protectA = if index == 0 then protectA else true,
				protectB = if finish == steps then protectB else true,
			})
		end
		index = finish + 1
	end
	return spans
end

local function polygon(a: Point, b: Point, halfW: number): { Point }
	local dx = b.x - a.x
	local dz = b.z - a.z
	local length = math.sqrt(dx * dx + dz * dz)
	if length < 1e-6 then
		return {}
	end
	local px = -dz / length * halfW
	local pz = dx / length * halfW
	return {
		{ x = a.x + px, z = a.z + pz },
		{ x = b.x + px, z = b.z + pz },
		{ x = b.x - px, z = b.z - pz },
		{ x = a.x - px, z = a.z - pz },
	}
end

local function project(points: { Point }, axis: Point): (number, number)
	local lo = math.huge
	local hi = -math.huge
	for _, point in points do
		local value = point.x * axis.x + point.z * axis.z
		lo = math.min(lo, value)
		hi = math.max(hi, value)
	end
	return lo, hi
end

local function polysOverlap(left: { Point }, right: { Point }): boolean
	if #left < 3 or #right < 3 then
		return false
	end
	local function separate(poly: { Point }, other: { Point }): boolean
		for index = 1, #poly do
			local nextPoint = poly[index % #poly + 1]
			local edgeX = nextPoint.x - poly[index].x
			local edgeZ = nextPoint.z - poly[index].z
			local normal = unit(-edgeZ, edgeX)
			if normal ~= nil then
				local loA, hiA = project(poly, normal)
				local loB, hiB = project(other, normal)
				if hiA <= loB + OVERLAP_SLOP or hiB <= loA + OVERLAP_SLOP then
					return true
				end
			end
		end
		return false
	end
	return not separate(left, right) and not separate(right, left)
end

local function shortenToward(span: Span, toward: Point): boolean
	local preferA = dist(span.a, toward) <= dist(span.b, toward)
	local function cut(fromA: boolean): boolean
		if (fromA and span.protectA) or (not fromA and span.protectB) then
			return false
		end
		local dx = span.b.x - span.a.x
		local dz = span.b.z - span.a.z
		local length = math.sqrt(dx * dx + dz * dz)
		local amount = 2
		if length - amount < KEEP then
			amount = length - KEEP
		end
		if amount < 0.2 then
			return false
		end
		local ux = dx / length
		local uz = dz / length
		if fromA then
			span.a = { x = span.a.x + ux * amount, z = span.a.z + uz * amount }
		else
			span.b = { x = span.b.x - ux * amount, z = span.b.z - uz * amount }
		end
		return true
	end
	if preferA then
		return cut(true) or cut(false)
	end
	return cut(false) or cut(true)
end

local function centroid(span: Span): Point
	return { x = (span.a.x + span.b.x) * 0.5, z = (span.a.z + span.b.z) * 0.5 }
end

local function resolveOverlaps(spans: { Span }, halfW: number)
	for _ = 1, 36 do
		local hit = false
		for index = 1, #spans do
			for other = index + 1, #spans do
				if
					polysOverlap(
						polygon(spans[index].a, spans[index].b, halfW),
						polygon(spans[other].a, spans[other].b, halfW)
					)
				then
					hit = true
					local moved = shortenToward(spans[index], centroid(spans[other]))
					if not moved then
						shortenToward(spans[other], centroid(spans[index]))
					end
				end
			end
		end
		if not hit then
			break
		end
	end
	local keep: { Span } = {}
	for index, span in spans do
		local drop = dist(span.a, span.b) < KEEP
		if not drop then
			for other = 1, #spans do
				if
					other ~= index
					and polysOverlap(polygon(span.a, span.b, halfW), polygon(spans[other].a, spans[other].b, halfW))
				then
					local score = (if span.protectA then 1 else 0) + (if span.protectB then 1 else 0)
					local otherScore = (if spans[other].protectA then 1 else 0)
						+ (if spans[other].protectB then 1 else 0)
					local unprotected = score == 0 and otherScore > 0
					local laterTie = score == otherScore and index > other
					if unprotected or laterTie then
						drop = true
						break
					end
				end
			end
		end
		if not drop then
			table.insert(keep, span)
		end
	end
	return keep
end

local function connectors(rects: { Rect }, prefix: string): { Rect }
	local list: { Rect } = {}
	for _, rect in rects do
		if rect.kind == "Bridge" and string.sub(rect.id, 1, #prefix) == prefix then
			table.insert(list, rect)
		end
	end
	table.sort(list, function(a: Rect, b: Rect): boolean
		return a.maxZ > b.maxZ
	end)
	return list
end

local function facePoint(rect: Rect, axis: string, high: boolean): Point
	if axis == "X" then
		local x = if high then rect.maxX + FACE_GAP else rect.minX - FACE_GAP
		return { x = x, z = (rect.minZ + rect.maxZ) * 0.5 }
	end
	local z = if high then rect.maxZ + FACE_GAP else rect.minZ - FACE_GAP
	return { x = (rect.minX + rect.maxX) * 0.5, z = z }
end

local function shift(point: Point, axis: string, amount: number): Point
	if axis == "X" then
		return { x = point.x + amount, z = point.z }
	end
	return { x = point.x, z = point.z + amount }
end

local function fittedBow(
	blocked: (number, number) -> boolean,
	mouth: Point,
	goal: Point,
	station: number,
	perp: Point,
	offset: number,
	halfW: number
): Point
	local base = lerp(mouth, goal, station)
	for _, factor in { 1, 0.5, 0 } do
		local point = add(base, scale(perp, offset * factor))
		if crossOk(blocked, point.x, point.z, perp.x, perp.z, halfW) then
			return point
		end
	end
	return base
end

local function sideChains(
	blocked: (number, number) -> boolean,
	rects: { Rect },
	prefix: string,
	side: number,
	goal: Point,
	zone: number,
	halfW: number
): ({ Chain }, { Point })
	local startBridge = findRect(rects, if side < 0 then "StartWestBridge" else "StartEastBridge")
	local bossBridge = findRect(rects, if side < 0 then "BossWestBridge" else "BossEastBridge")
	if startBridge == nil or bossBridge == nil then
		return {}, {}
	end
	local mouth = facePoint(startBridge, "X", side > 0)
	local boss = facePoint(bossBridge, "X", side > 0)
	local travel = outward(goal.x - mouth.x, goal.z - mouth.z, side)
	local first, second = bowPair(zone, side)
	local bowA = fittedBow(blocked, mouth, goal, 1 / 3, travel, first, halfW)
	local bowB = fittedBow(blocked, mouth, goal, 2 / 3, travel, second, halfW)
	local marks = { bowA, bowB, { x = goal.x, z = goal.z } }
	local chains: { Chain } = {}
	local inset = halfW + 10
	local startApproach = shift(mouth, "X", side * inset)
	pushChain(chains, { startApproach, mouth }, { false, true })

	local current: { Point } = { startApproach, bowA, bowB, { x = goal.x, z = goal.z } }
	local currentProtect: { boolean } = { false, false, false, false }
	for _, bridge in connectors(rects, prefix) do
		local centerZ = (bridge.minZ + bridge.maxZ) * 0.5
		local between = centerZ < goal.z - 1 and centerZ > boss.z + 1
		local high = facePoint(bridge, "Z", true)
		local low = facePoint(bridge, "Z", false)
		if between then
			local highApproach = shift(high, "Z", inset)
			table.insert(current, highApproach)
			table.insert(currentProtect, false)
			pushChain(chains, current, currentProtect)
			pushChain(chains, { highApproach, high }, { false, true })
			local lowDepart = shift(low, "Z", -inset)
			pushChain(chains, { low, lowDepart }, { true, false })
			current = { lowDepart }
			currentProtect = { false }
		else
			local highApproach = shift(high, "Z", inset)
			local lowDepart = shift(low, "Z", -inset)
			pushChain(chains, { highApproach, high }, { false, true })
			pushChain(chains, { low, lowDepart }, { true, false })
		end
	end
	local bossApproach = shift(boss, "X", side * inset)
	table.insert(current, bossApproach)
	table.insert(currentProtect, false)
	pushChain(chains, current, currentProtect)
	pushChain(chains, { bossApproach, boss }, { false, true })
	return chains, marks
end

local function centerChain(rects: { Rect }, map: LegoTerrainRules.DungeonWalkableMap): Chain?
	local plaza = findRect(rects, "StartPlaza")
	if plaza == nil then
		return nil
	end
	local start = { x = map.bossArenaCenterX, z = plaza.minZ - FACE_GAP }
	-- Aim inside the arena so the clipped end lands on the paintable shore.
	local finishZ = map.bossArenaCenterZ + map.bossArenaRadius - 2
	return {
		points = { start, { x = map.bossArenaCenterX, z = finishZ } },
		protect = { true, true },
	}
end

local function footprintClear(blocked: (number, number) -> boolean, patch: GroundPatchRules.Patch): boolean
	local outline = GroundPatchRules.footprint(patch)
	if #outline < 3 then
		return false
	end
	for index = 1, #outline do
		local nextPoint = outline[index % #outline + 1]
		local edge = dist(outline[index], nextPoint)
		local steps = math.max(1, math.ceil(edge / SAMPLE))
		for step = 0, steps do
			local point = lerp(outline[index], nextPoint, step / steps)
			if blocked(point.x, point.z) then
				return false
			end
		end
	end
	return true
end

local function discOverlaps(discs: { GroundPatchRules.Patch }, x: number, z: number, radius: number): boolean
	for _, disc in discs do
		if disc.shape == "Disc" then
			local reach = disc.w * 0.5 + radius
			local dx = disc.x - x
			local dz = disc.z - z
			if dx * dx + dz * dz < (reach - OVERLAP_SLOP) * (reach - OVERLAP_SLOP) then
				return true
			end
		end
	end
	return false
end

local function tryDisc(
	blocked: (number, number) -> boolean,
	discs: { GroundPatchRules.Patch },
	point: Point,
	diameter: number,
	baseY: number
): GroundPatchRules.Patch?
	local size = diameter
	while size >= 8 do
		if not discOverlaps(discs, point.x, point.z, size * 0.5) then
			local patch = GroundPatchRules.cap(point, size, baseY, 3, "Patch")
			if patch ~= nil and footprintClear(blocked, patch) then
				return patch
			end
		end
		size -= 2
	end
	return nil
end

function BiomePathRules.plan(
	layout: DungeonLayoutRules.FloorLayout,
	map: LegoTerrainRules.DungeonWalkableMap
): { GroundPatchRules.Patch }
	if not validInputs(layout, map) then
		return {}
	end
	local rects = map.rects
	local land: { Rect } = {}
	local decks: { Rect } = {}
	for _, rect in rects do
		if rect.kind == "CenterLane" or rect.kind == "LeftLane" or rect.kind == "RightLane" then
			table.insert(land, rect)
		elseif rect.kind == "Bridge" or rect.kind == "StartPlaza" then
			table.insert(decks, rect)
		end
	end
	local arenaX = map.bossArenaCenterX
	local arenaZ = map.bossArenaCenterZ
	local arenaR = map.bossArenaRadius
	local rune = arenaR * 0.92
	local shape = map.bossArenaShape
	local function blocked(x: number, z: number): boolean
		local dx = x - arenaX
		local dz = z - arenaZ
		if DungeonLayoutRules.containsArenaOffset(shape, dx, dz, arenaR) then
			return true
		end
		if math.abs(dx) <= rune and math.abs(dz) <= rune then
			return true
		end
		for _, deck in decks do
			if inRect(deck, x, z) then
				return true
			end
		end
		for _, rect in land do
			if inRect(rect, x, z) then
				return false
			end
		end
		return true
	end

	local zone = zoneIndex(layout.floor)
	local width = WIDTHS[zone]
	local halfW = (width + 4) * 0.5
	local baseY = LegoTerrainRules.dungeonSurface(map.originY, "Island").topY
	local chains: { Chain } = {}
	local marks: { Point } = {}
	local center = centerChain(rects, map)
	if center ~= nil then
		table.insert(chains, center)
	end
	local leftChains, leftMarks = sideChains(blocked, rects, "Left", -1, {
		x = layout.leftElitePos.x,
		z = layout.leftElitePos.z,
	}, zone, halfW)
	local rightChains, rightMarks = sideChains(blocked, rects, "Right", 1, {
		x = layout.rightShrinePos.x,
		z = layout.rightShrinePos.z,
	}, zone, halfW)
	for _, chain in leftChains do
		table.insert(chains, chain)
	end
	for _, chain in rightChains do
		table.insert(chains, chain)
	end
	for _, mark in leftMarks do
		table.insert(marks, mark)
	end
	for _, mark in rightMarks do
		table.insert(marks, mark)
	end

	local spans: { Span } = {}
	for _, chain in chains do
		for index = 1, #chain.points - 1 do
			local clipped = clipSegment(
				blocked,
				chain.points[index],
				chain.points[index + 1],
				halfW,
				chain.protect[index] == true,
				chain.protect[index + 1] == true
			)
			for _, span in clipped do
				table.insert(spans, span)
			end
		end
	end
	spans = resolveOverlaps(spans, halfW)

	local patches: { GroundPatchRules.Patch } = {}
	for _, span in spans do
		local rim = GroundPatchRules.segment(span.a, span.b, width + 4, baseY, 1, "Rim")
		local path = GroundPatchRules.segment(span.a, span.b, width, baseY, 2, "Path")
		if rim ~= nil then
			table.insert(patches, rim)
		end
		if path ~= nil then
			table.insert(patches, path)
		end
	end

	local discs: { GroundPatchRules.Patch } = {}
	local function addDisc(point: Point, diameter: number)
		local patch = tryDisc(blocked, discs, point, diameter, baseY)
		if patch ~= nil then
			table.insert(discs, patch)
			table.insert(patches, patch)
		end
	end
	for _, mark in marks do
		addDisc(mark, width + 8)
	end
	local longest: Span? = nil
	local longestLen = 0
	for _, span in spans do
		local length = dist(span.a, span.b)
		local midX = (span.a.x + span.b.x) * 0.5
		if math.abs(midX - arenaX) < 20 and length > longestLen then
			longest = span
			longestLen = length
		end
	end
	if longest ~= nil then
		addDisc(centroid(longest), width + 10)
	end
	addDisc({ x = arenaX, z = arenaZ + arenaR + width * 0.5 + 4 }, width + 6)

	local wedgeAnchor = leftMarks[1]
	if wedgeAnchor ~= nil then
		local travel = outward(layout.leftElitePos.x - wedgeAnchor.x, layout.leftElitePos.z - wedgeAnchor.z, -1)
		local placed = false
		for _, yawShift in { 0, 0.6, -0.6 } do
			if placed then
				break
			end
			local site = add(wedgeAnchor, scale(travel, halfW + 5))
			local wedge =
				GroundPatchRules.corner(site, 8, 6, math.atan2(travel.x, travel.z) + yawShift, baseY, 3, "Patch")
			if wedge ~= nil and footprintClear(blocked, wedge) then
				local outline = GroundPatchRules.footprint(wedge)
				local overlaps = false
				for _, disc in discs do
					if polysOverlap(outline, GroundPatchRules.footprint(disc)) then
						overlaps = true
						break
					end
				end
				if not overlaps then
					table.insert(patches, wedge)
					placed = true
				end
			end
		end
	end

	if leftMarks[1] ~= nil and leftMarks[2] ~= nil then
		local irregular = lerp(leftMarks[1], leftMarks[2], 0.42)
		local travel = outward(leftMarks[2].x - leftMarks[1].x, leftMarks[2].z - leftMarks[1].z, -1)
		addDisc(add(irregular, scale(travel, halfW + 4)), 8)
	end

	if #patches > MAX_PATCHES then
		local kept: { GroundPatchRules.Patch } = {}
		local optional: { GroundPatchRules.Patch } = {}
		for _, patch in patches do
			if patch.role == "Patch" then
				table.insert(optional, patch)
			else
				table.insert(kept, patch)
			end
		end
		local room = MAX_PATCHES - #kept
		if room < 0 then
			room = 0
		end
		for index = 1, math.min(room, #optional) do
			table.insert(kept, optional[index])
		end
		-- Keep a junction if the cut removed every layer-3 piece.
		if room == 0 and optional[1] ~= nil and #kept < MAX_PATCHES then
			table.insert(kept, optional[1])
		end
		return kept
	end
	return patches
end

return BiomePathRules
