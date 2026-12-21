--!strict

local WaterFlowRules = require("../../src/ReplicatedStorage/Shared/Rules/WaterFlowRules")
local LegoTerrainRules = require("../../src/ReplicatedStorage/Shared/Rules/LegoTerrainRules")
local EnvironmentRules = require("../../src/ReplicatedStorage/Shared/Rules/EnvironmentRules")

local NAN = 0 / 0
local INF = math.huge
local TIMES = { 0, 5, 3600 }
local WATER_BIOMES = { "Lobby", "ForestCavern", "MossyMire", "SunlitCanyon", "FrostAbyss" }
local SPEED = {
	Lobby = 0.6,
	ForestCavern = 1,
	MossyMire = 0.55,
	SunlitCanyon = 1.2,
	FrostAbyss = 0.35,
}

return function(t: any)
	local assert = t.assert

	local function frac(value: number): number
		return value - math.floor(value)
	end

	local function phase(localUv: number, offset: number, period: number): number
		return frac((localUv - offset) / period)
	end

	local function phaseDelta(a: number, b: number): number
		local delta = math.abs(a - b)
		if delta > 0.5 then
			return 1 - delta
		end
		return delta
	end

	local function tileEdges(): { { minU: number, maxU: number, minV: number, maxV: number } }
		local spans = LegoTerrainRules.waterTileSpans()
		local tiles = {}
		for _, x in spans do
			for _, z in spans do
				table.insert(tiles, {
					minU = x.center - x.size * 0.5,
					maxU = x.center + x.size * 0.5,
					minV = z.center - z.size * 0.5,
					maxV = z.center + z.size * 0.5,
				})
			end
		end
		return tiles
	end

	local function assertSeams(layers: { WaterFlowRules.Layer }, timeSec: number)
		local tiles = tileEdges()
		for _, layer in layers do
			for i = 1, #tiles do
				for j = i + 1, #tiles do
					local a = tiles[i]
					local b = tiles[j]
					local shareU = math.abs(a.maxU - b.minU) <= 1e-9 or math.abs(b.maxU - a.minU) <= 1e-9
					local shareV = math.abs(a.maxV - b.minV) <= 1e-9 or math.abs(b.maxV - a.minV) <= 1e-9
					if shareU then
						local left = if a.maxU <= b.minU + 1e-9 then a else b
						local right = if left == a then b else a
						local seamU = left.maxU
						local overlapMin = math.max(left.minV, right.minV)
						local overlapMax = math.min(left.maxV, right.maxV)
						if overlapMax - overlapMin > 1e-9 then
							local samples = { overlapMin, (overlapMin + overlapMax) * 0.5, overlapMax }
							local leftOffU, leftOffV = WaterFlowRules.offset(layer, timeSec, left.minU, left.minV)
							local rightOffU, rightOffV = WaterFlowRules.offset(layer, timeSec, right.minU, right.minV)
							for _, worldV in samples do
								local leftPhaseU = phase(seamU - left.minU, leftOffU, layer.period)
								local rightPhaseU = phase(seamU - right.minU, rightOffU, layer.period)
								local leftPhaseV = phase(worldV - left.minV, leftOffV, layer.period)
								local rightPhaseV = phase(worldV - right.minV, rightOffV, layer.period)
								assert.truthy(phaseDelta(leftPhaseU, rightPhaseU) <= 1e-5, "U seam phase")
								assert.truthy(phaseDelta(leftPhaseV, rightPhaseV) <= 1e-5, "V seam phase")
							end
						end
					end
					if shareV then
						local near = if a.maxV <= b.minV + 1e-9 then a else b
						local far = if near == a then b else a
						local seamV = near.maxV
						local overlapMin = math.max(near.minU, far.minU)
						local overlapMax = math.min(near.maxU, far.maxU)
						if overlapMax - overlapMin > 1e-9 then
							local samples = { overlapMin, (overlapMin + overlapMax) * 0.5, overlapMax }
							local nearOffU, nearOffV = WaterFlowRules.offset(layer, timeSec, near.minU, near.minV)
							local farOffU, farOffV = WaterFlowRules.offset(layer, timeSec, far.minU, far.minV)
							for _, worldU in samples do
								local nearPhaseU = phase(worldU - near.minU, nearOffU, layer.period)
								local farPhaseU = phase(worldU - far.minU, farOffU, layer.period)
								local nearPhaseV = phase(seamV - near.minV, nearOffV, layer.period)
								local farPhaseV = phase(seamV - far.minV, farOffV, layer.period)
								assert.truthy(phaseDelta(nearPhaseU, farPhaseU) <= 1e-5, "U seam phase")
								assert.truthy(phaseDelta(nearPhaseV, farPhaseV) <= 1e-5, "V seam phase")
							end
						end
					end
				end
			end
		end
	end

	t.test("returns two water layers, one lava layer, and none for reduced or unknown biomes", function()
		for _, biome in WATER_BIOMES do
			local layers = WaterFlowRules.layers(biome, false)
			assert.equal(#layers, 2)
			local speed = SPEED[biome]
			assert.near(layers[1].period, 24, 1e-9)
			assert.near(layers[1].u, 0.8 * speed, 1e-9)
			assert.near(layers[1].v, 0.32 * speed, 1e-9)
			assert.near(layers[1].alpha, 0.74, 1e-9)
			assert.near(layers[2].period, 36, 1e-9)
			assert.near(layers[2].u, -0.27 * speed, 1e-9)
			assert.near(layers[2].v, 0.48 * speed, 1e-9)
			assert.near(layers[2].alpha, 0.86, 1e-9)
			assert.equal(#WaterFlowRules.layers(biome, true), 0)
		end

		local lava = WaterFlowRules.layers("VolcanicDepths", false)
		assert.equal(#lava, 1)
		assert.near(lava[1].period, 36, 1e-9)
		assert.near(lava[1].u, 0.12, 1e-9)
		assert.near(lava[1].v, 0.06, 1e-9)
		assert.near(lava[1].alpha, 0.9, 1e-9)
		assert.equal(#WaterFlowRules.layers("VolcanicDepths", true), 0)

		assert.equal(#WaterFlowRules.layers("Tutorial", false), 0)
		assert.equal(#WaterFlowRules.layers("Unknown", false), 0)
		assert.equal(#WaterFlowRules.layers("", false), 0)
		assert.equal(#WaterFlowRules.layers(EnvironmentRules.resolveBiomeId(1), false), 2)
		assert.equal(#WaterFlowRules.layers(EnvironmentRules.resolveBiomeId(10), false), 1)
		assert.equal(#WaterFlowRules.layers(EnvironmentRules.resolveBiomeId(nil), false), 2)

		local first = WaterFlowRules.layers("ForestCavern", false)
		first[1].u = 99
		assert.near(WaterFlowRules.layers("ForestCavern", false)[1].u, 0.8, 1e-9)
	end)

	t.test("keeps waterTileSpans seams continuous at 0s, 5s, and 1 hour", function()
		local forest = WaterFlowRules.layers("ForestCavern", false)
		local lava = WaterFlowRules.layers("VolcanicDepths", false)
		local lobby = WaterFlowRules.layers("Lobby", false)
		for _, timeSec in TIMES do
			assertSeams(forest, timeSec)
			assertSeams(lava, timeSec)
			assertSeams(lobby, timeSec)
		end
	end)

	t.test("wraps negative flow and period boundaries without breaking seams", function()
		local layer = WaterFlowRules.layers("ForestCavern", false)[2]
		assert.truthy(layer.u < 0)
		local period = layer.period
		local startU = -1100
		local startV = 4
		local wrapTime = (startU + period) / layer.u
		if wrapTime < 0 then
			wrapTime = (startU + period * 2) / layer.u
		end
		assertSeams({ layer }, wrapTime)
		assertSeams({ layer }, wrapTime + period / math.abs(layer.u))

		local offsetU, offsetV = WaterFlowRules.offset(layer, 0, startU, startV)
		assert.truthy(offsetU >= 0 and offsetU < period)
		assert.truthy(offsetV >= 0 and offsetV < period)

		local exactU = (layer.u * 5 - startU) % period
		local atPeriodU = WaterFlowRules.offset(layer, 5, startU, startV)
		assert.near(atPeriodU, exactU, 1e-9)

		local boundaryTime = startU / layer.u
		if boundaryTime < 0 then
			boundaryTime = (startU + period) / layer.u
		end
		local wrappedU = WaterFlowRules.offset(layer, boundaryTime, startU, 0)
		assert.near(wrappedU, 0, 1e-5)
		assertSeams({ layer }, boundaryTime)
	end)

	t.test("matches the same clock time at 30fps and 60fps", function()
		local layers = WaterFlowRules.layers("SunlitCanyon", false)
		local tiles = tileEdges()
		for _, timeSec in TIMES do
			local frames30 = timeSec * 30
			local frames60 = timeSec * 60
			assert.equal(frames30, math.floor(frames30))
			assert.equal(frames60, math.floor(frames60))
			for _, layer in layers do
				for _, tile in tiles do
					local u30, v30 = WaterFlowRules.offset(layer, frames30 / 30, tile.minU, tile.minV)
					local u60, v60 = WaterFlowRules.offset(layer, frames60 / 60, tile.minU, tile.minV)
					local uAbs, vAbs = WaterFlowRules.offset(layer, timeSec, tile.minU, tile.minV)
					assert.near(u30, u60, 1e-9)
					assert.near(v30, v60, 1e-9)
					assert.near(u30, uAbs, 1e-9)
					assert.near(v30, vAbs, 1e-9)
				end
			end
			assertSeams(layers, frames30 / 30)
			assertSeams(layers, frames60 / 60)
		end
	end)

	t.test("returns zero offsets for invalid period, non-finite inputs, and negative time", function()
		local layer = WaterFlowRules.layers("ForestCavern", false)[1]
		local cases = {
			{ period = 0, u = 0.8, v = 0.32, alpha = 0.74 },
			{ period = -24, u = 0.8, v = 0.32, alpha = 0.74 },
			{ period = NAN, u = 0.8, v = 0.32, alpha = 0.74 },
			{ period = INF, u = 0.8, v = 0.32, alpha = 0.74 },
			{ period = 24, u = NAN, v = 0.32, alpha = 0.74 },
			{ period = 24, u = 0.8, v = INF, alpha = 0.74 },
		}
		for _, bad in cases do
			local u, v = WaterFlowRules.offset(bad, 5, -1100, 4)
			assert.equal(u, 0)
			assert.equal(v, 0)
		end

		local badTimes = { -1, NAN, INF, -INF }
		for _, timeSec in badTimes do
			local u, v = WaterFlowRules.offset(layer, timeSec, -1100, 4)
			assert.equal(u, 0)
			assert.equal(v, 0)
		end

		local badStarts = {
			{ NAN, 0 },
			{ 0, NAN },
			{ INF, 0 },
			{ 0, -INF },
		}
		for _, start in badStarts do
			local u, v = WaterFlowRules.offset(layer, 5, start[1], start[2])
			assert.equal(u, 0)
			assert.equal(v, 0)
		end
	end)

	t.test("counts visible water textures as 8/0/8/0/4 across hide, reduce, and lava", function()
		local tileCount = 4
		local function activeCount(visible: boolean, biome: string, reduced: boolean): number
			if not visible then
				return 0
			end
			return tileCount * #WaterFlowRules.layers(biome, reduced)
		end

		assert.equal(activeCount(true, "ForestCavern", false), 8)
		assert.equal(activeCount(false, "ForestCavern", false), 0)
		assert.equal(activeCount(true, "ForestCavern", false), 8)
		assert.equal(activeCount(true, "ForestCavern", true), 0)
		assert.equal(activeCount(true, "VolcanicDepths", false), 4)
		assert.equal(activeCount(true, "Tutorial", false), 0)
		assert.equal(activeCount(true, "Lobby", false), 8)
	end)

	t.test("moves offsets by layer speed times elapsed time", function()
		local startU = -1100
		local startV = 4
		local samples = {
			WaterFlowRules.layers("ForestCavern", false)[1],
			WaterFlowRules.layers("ForestCavern", false)[2],
			WaterFlowRules.layers("VolcanicDepths", false)[1],
			WaterFlowRules.layers("Lobby", false)[1],
		}
		for _, layer in samples do
			local u0, v0 = WaterFlowRules.offset(layer, 0, startU, startV)
			local u5, v5 = WaterFlowRules.offset(layer, 5, startU, startV)
			local u1h, v1h = WaterFlowRules.offset(layer, 3600, startU, startV)
			assert.near((u5 - u0) % layer.period, (layer.u * 5) % layer.period, 1e-5)
			assert.near((v5 - v0) % layer.period, (layer.v * 5) % layer.period, 1e-5)
			assert.near((u1h - u0) % layer.period, (layer.u * 3600) % layer.period, 1e-4)
			assert.near((v1h - v0) % layer.period, (layer.v * 3600) % layer.period, 1e-4)
			assert.truthy(math.abs(u5 - u0) > 1e-6 or math.abs((layer.u * 5) % layer.period) <= 1e-6)
		end
	end)
end
