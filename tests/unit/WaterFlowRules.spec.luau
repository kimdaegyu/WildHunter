--!strict

local WaterFlowRules = require("../../src/ReplicatedStorage/Shared/Rules/WaterFlowRules")
local LegoTerrainRules = require("../../src/ReplicatedStorage/Shared/Rules/LegoTerrainRules")
local EnvironmentRules = require("../../src/ReplicatedStorage/Shared/Rules/EnvironmentRules")
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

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

-- Exercise the actual client adapter with Lune instances and a deterministic scheduler.
-- Studio resolved the same image as Failure for a URI and Success for a Texture.
local function fixture()
	local function signal()
		local listeners = {}
		local function connect(_, fn)
			listeners[fn] = true
			return {
				Disconnect = function()
					listeners[fn] = nil
				end,
			}
		end
		return {
			Connect = connect,
			fire = function(value)
				for fn in listeners do
					fn(value)
				end
			end,
			count = function()
				local n = 0
				for _ in listeners do
					n += 1
				end
				return n
			end,
		}
	end
	local plane = roblox.Instance.new("Model")
	plane.Name = "WaterPlane"
	for _, x in LegoTerrainRules.waterTileSpans() do
		for _, z in LegoTerrainRules.waterTileSpans() do
			local part = roblox.Instance.new("Part")
			part.Name = "WaterTile"
			part.Size = roblox.Vector3.new(x.size, 1, z.size)
			part.CFrame = roblox.CFrame.new(x.center, 0, z.center)
			part.Parent = plane
		end
	end
	-- Reuse the same userdata for discovery and events, as Studio does. Lune
	-- wraps a fresh userdata on each GetChildren call, even for the same part.
	local tiles = plane:GetChildren()
	local root = {
		DescendantAdded = signal(),
		DescendantRemoving = signal(),
		GetDescendants = function()
			return tiles
		end,
	}
	local heartbeat = signal()
	local status = roblox.Enum.AssetFetchStatus
	local uri = "rbxassetid://123456789"
	local state = { result = status.Success, now = 0, loads = 0 }
	local services = {
		ReplicatedStorage = {
			Shared = { Rules = { WaterFlowRules = WaterFlowRules, LegoTerrainRules = LegoTerrainRules } },
			Core = {
				TableData = {
					rows = function()
						return { { Key = "CartoonWaterTextureId", Value = uri } }
					end,
				},
			},
		},
		RunService = { Heartbeat = heartbeat },
		ContentProvider = {
			PreloadAsync = function(_, items, callback)
				state.loads += 1
				local item = items[1]
				local typed = typeof(item) == "Instance" and item:IsA("Texture") and item.Texture == uri
				callback(uri, if typed then state.result else status.Failure)
			end,
		},
	}
	local pending = {}
	local function enqueue(fn)
		local thread = coroutine.create(fn)
		table.insert(pending, thread)
		return thread
	end
	local function flush()
		for _, thread in pending do
			if coroutine.status(thread) == "suspended" then
				assert(coroutine.resume(thread))
			end
		end
		table.clear(pending)
	end
	local env = {
		game = {
			GetService = function(_, name)
				return services[name]
			end,
		},
		require = function(module)
			return module
		end,
		os = {
			clock = function()
				return state.now
			end,
		},
		task = { spawn = enqueue, defer = enqueue, cancel = coroutine.close },
		Instance = roblox.Instance,
		Enum = roblox.Enum,
		Vector3 = roblox.Vector3,
		Color3 = roblox.Color3,
	}
	local source = fs.readFile("src/StarterPlayer/StarterPlayerScripts/Client/WaterFlowController.luau")
	local controller = luau.load(source, { environment = env, injectGlobals = true })()
	return controller, root, plane, state, flush, heartbeat
end

return function(t: any)
	local assert = t.assert

	t.test("client preloads a Texture, updates at 20 Hz and releases its own objects", function()
		local controller, root, plane, state, flush, heartbeat = fixture()
		local part = root:GetDescendants()[1]
		local other = roblox.Instance.new("Texture")
		other.Name = "Unrelated"
		other.Parent = part
		local stop = controller.bind(root, "Lobby", false)
		flush()
		assert.equal(#plane:GetDescendants(), 4 + 8 + 1)
		assert.equal(controller.bind(root, "Lobby", false), stop)
		assert.equal(state.loads, 1)
		assert.equal(heartbeat.count(), 1)
		local flow = part:FindFirstChild("WildHunterWaterFlow1")
		local initial = flow.OffsetStudsU
		state.now = 0.04
		heartbeat.fire(0.04)
		assert.equal(flow.OffsetStudsU, initial)
		state.now = 0.05
		heartbeat.fire(0.01)
		assert.near((flow.OffsetStudsU - initial) % 24, 0.05 * 0.48, 1e-5)
		root.DescendantRemoving.fire(part)
		assert.equal(#part:GetChildren(), 1)
		root.DescendantAdded.fire(part)
		root.DescendantAdded.fire(part)
		assert.equal(#part:GetChildren(), 3)
		controller.bind(root, "VolcanicDepths", false)
		stop()
		flush()
		assert.equal(#plane:GetDescendants(), 4 + 4 + 1)
		assert.equal(heartbeat.count(), 1)
		controller.bind(root, "VolcanicDepths", true)
		assert.equal(#plane:GetDescendants(), 4 + 1)
		assert.equal(heartbeat.count(), 0)
		assert.equal(root.DescendantAdded.count() + root.DescendantRemoving.count(), 0)
		plane:Destroy()
	end)

	t.test("failed and cancelled water loads never start a frame loop", function()
		local controller, root, plane, state, flush, heartbeat = fixture()
		for _, status in { roblox.Enum.AssetFetchStatus.Failure, roblox.Enum.AssetFetchStatus.TimedOut } do
			state.result = status
			local stop = controller.bind(root, "Lobby", false)
			flush()
			assert.equal(heartbeat.count(), 0)
			assert.equal(#plane:GetDescendants(), 4)
			stop()
		end
		state.result = roblox.Enum.AssetFetchStatus.Success
		local stop = controller.bind(root, "Lobby", false)
		stop()
		flush()
		assert.equal(heartbeat.count(), 0)
		assert.equal(#plane:GetDescendants(), 4)
		plane:Destroy()
	end)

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
								local leftPhaseV = phase(worldV - left.minV, leftOffV, layer.periodV or layer.period)
								local rightPhaseV = phase(worldV - right.minV, rightOffV, layer.periodV or layer.period)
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
								local nearPhaseV = phase(seamV - near.minV, nearOffV, layer.periodV or layer.period)
								local farPhaseV = phase(seamV - far.minV, farOffV, layer.periodV or layer.period)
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
			assert.near(layers[1].period, if biome == "Lobby" then 24 else 34, 1e-9)
			assert.near(layers[1].u, 0.8 * speed, 1e-9)
			assert.near(layers[1].v, 0.32 * speed, 1e-9)
			assert.near(layers[1].alpha, if biome == "Lobby" then 0.74 else 0.84, 1e-9)
			assert.near(layers[2].period, if biome == "Lobby" then 36 else 57, 1e-9)
			assert.near(layers[2].u, -0.27 * speed, 1e-9)
			assert.near(layers[2].v, 0.48 * speed, 1e-9)
			assert.near(layers[2].alpha, if biome == "Lobby" then 0.86 else 0.91, 1e-9)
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
		assert.truthy(offsetV >= 0 and offsetV < (layer.periodV or period))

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
			{ period = 24, periodV = 0, u = 0.8, v = 0.32, alpha = 0.74 },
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
			assert.near(
				(v5 - v0) % (layer.periodV or layer.period),
				(layer.v * 5) % (layer.periodV or layer.period),
				1e-5
			)
			assert.near((u1h - u0) % layer.period, (layer.u * 3600) % layer.period, 1e-4)
			assert.near(
				(v1h - v0) % (layer.periodV or layer.period),
				(layer.v * 3600) % (layer.periodV or layer.period),
				1e-4
			)
			assert.truthy(math.abs(u5 - u0) > 1e-6 or math.abs((layer.u * 5) % layer.period) <= 1e-6)
		end
	end)
end
