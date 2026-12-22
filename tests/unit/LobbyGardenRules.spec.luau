--!strict

local fs = require("@lune/fs")
local Csv = require("../../src/ReplicatedStorage/Core/CsvParser")
local Profiles = require("../../src/ReplicatedStorage/Shared/Config/EnvironmentProfiles")
local Layout = require("../../src/ReplicatedStorage/Shared/Rules/LobbyLayoutRules")
local Terrain = require("../../src/ReplicatedStorage/Shared/Rules/LegoTerrainRules")
local Ground = require("../../src/ReplicatedStorage/Shared/Rules/GroundPatchRules")
local Boxes = require("../../src/ReplicatedStorage/Shared/Rules/SceneryBoxRules")
local Garden = require("../../src/ReplicatedStorage/Shared/Rules/LobbyGardenRules")

local values: { [string]: number } = {}
for _, row in Csv.parseRows(fs.readFile("src/ReplicatedStorage/Shared/Table/ConstDataSheet.txt")) do
	local v = tonumber(row.Value)
	if v then
		values[row.Key] = v
	end
end
local config: Layout.LobbyLayoutConfig = {
	maxPlayers = values.LobbyMaxPlayers,
	plotCenterDist = values.LobbyPlotCenterDist,
	plotSideLength = values.LobbyPlotSideLength,
	plotDepth = values.LobbyPlotDepth,
	dummyOffset = values.LobbyPlotDummyOffset,
	dummyLateralOffset = values.LobbyPlotDummyLateralOffset,
	groundY = -500,
}

local function localPoint(a: number, x: number, z: number): (number, number)
	return x * math.sin(a) - z * math.cos(a), x * math.cos(a) + z * math.sin(a)
end

return function(t: any)
	local assert = t.assert
	local spec = Terrain.getLobbyLegoSpec(config.groundY)
	local plots = Layout.computeAllPlots(config)
	local plan = Garden.plan(config, values.DummyExitOffsetRightStuds)

	t.test("twelve rotated approaches flare at the plaza and finish at each plot", function()
		assert.equal(#plots, 12)
		assert.truthy(#plan.patches <= 96)
		for _, plot in plots do
			local a = plot.angleRad
			local strip, fanLeft, fanRight, round, stones = false, 0, 0, false, 0
			for _, patch in plan.patches do
				local x, r = localPoint(a, patch.x, patch.z)
				if math.abs(x) > 12 or r < 70 then
					continue
				end
				if patch.shape == "Strip" and patch.role == "Path" then
					assert.near(x, 0, 1e-6)
					assert.near(math.sin(patch.yaw), math.cos(a), 1e-6)
					assert.near(math.cos(patch.yaw), math.sin(a), 1e-6)
					assert.truthy(patch.w >= 12 and r - patch.d / 2 <= 75 and r + patch.d / 2 >= 98)
					strip = true
				elseif patch.shape == "Wedge" then
					for _, v in Ground.footprint(patch) do
						local side, radius = localPoint(a, v.x, v.z)
						if radius <= 76 then
							fanLeft = math.min(fanLeft, side)
							fanRight = math.max(fanRight, side)
						end
					end
				elseif patch.shape == "Disc" and patch.role == "Path" then
					round = math.abs(x) < 0.01 and patch.w >= 12 and r + patch.w / 2 >= 105
				elseif patch.role == "Rim" and r >= 96 then
					stones += 1
				end
			end
			assert.truthy(strip and round and stones >= 2, tostring(plot.slotIndex))
			assert.truthy(fanLeft <= -8 and fanRight >= 8 and fanRight - fanLeft <= 20 + 1e-6)
		end
	end)

	t.test("twelve clusters leave plots, dummy pads, signs, spawns, paths and existing posts clear", function()
		local reserved: { Boxes.Box } = {}
		local function reserve(x: number, z: number, w: number, d: number, yaw: number)
			table.insert(reserved, { x = x, y = 0, z = z, w = w, h = 1, d = d, yaw = yaw })
		end
		local depth = config.plotDepth :: number
		for i, p in plots do
			local a = p.angleRad
			local yaw = math.pi / 2 - a
			reserve(p.plotCenter.x, p.plotCenter.z, config.plotSideLength, depth, yaw)
			reserve(p.dummyPos.x, p.dummyPos.z, 18, 18, yaw)
			local s = Layout.computeLobbySpawn(p, depth, values.DummyExitOffsetRightStuds).position
			reserve(s.x, s.z, 10, 10, yaw)
			reserve(79 * math.cos(a), 79 * math.sin(a), 20, 12, yaw)
			reserve(89.5 * math.cos(a), 89.5 * math.sin(a), 12, 33, yaw)
			reserve(104.65 * math.cos(a) - 11.2 * math.sin(a), 104.65 * math.sin(a) + 11.2 * math.cos(a), 12, 12, yaw)
			local function post(name: string, r: number, angle: number)
				local pose =
					{ x = r * math.cos(angle), y = 0, z = r * math.sin(angle), yaw = math.pi / 2 - angle, scale = 1 }
				for _, b in Boxes.worldBoxes(Profiles.get(name), pose) do
					table.insert(reserved, b)
				end
			end
			post("Env_GymBannerPost", 71, a + math.pi / 12)
			if i % 2 == 0 then
				post("Env_BrazierPillar", 69, a + math.rad(21))
			end
		end
		local groups = {}
		local count = {}
		for _, prop in plan.props do
			local p = prop.pose
			local r = math.sqrt(p.x ^ 2 + p.z ^ 2)
			assert.truthy(r >= 78 and r <= 104)
			assert.near(p.y, spec.grassTopY, 1e-6)
			local sector = math.floor((math.atan2(p.z, p.x) % (2 * math.pi)) / (math.pi / 6)) + 1
			groups[sector] = true
			count[prop.name] = (count[prop.name] or 0) + 1
			local solids = Boxes.worldBoxes(Profiles.get(prop.name), p)
			if prop.name == "Env_Lobby_FlowerBed" then
				assert.equal(#solids, 0)
				assert.truthy(
					Boxes.allowed({ { x = p.x, y = p.y, z = p.z, w = 9, h = 1, d = 7, yaw = p.yaw } }, reserved, 2)
				)
				reserve(p.x, p.z, 9 * p.scale, 7 * p.scale, p.yaw)
			else
				assert.truthy(Boxes.allowed(solids, reserved, 2), prop.name .. " " .. sector)
				if prop.name == "Env_Lobby_GardenPlanter" then
					assert.equal(#solids, 1)
				end
				for _, b in solids do
					table.insert(reserved, b)
				end
			end
		end
		for i = 1, 12 do
			assert.truthy(groups[i], "empty gap " .. i)
		end
		assert.equal(count.Env_Lobby_GardenPlanter, 4)
		assert.equal(count.Env_Lobby_FlowerBed, 4)
		assert.equal((count.Env_PineTree_A or 0) + (count.Env_PineTree_B or 0), 4)
		assert.equal((count.Env_BoulderCluster_A or 0) + (count.Env_BoulderCluster_B or 0), 4)
	end)

	t.test("a displaced return point reserves its new location and moves the whole cluster", function()
		local alternate = table.clone(config)
		alternate.dummyOffset = config.plotCenterDist - 85
		alternate.dummyLateralOffset = 0
		local relocated = Garden.plan(alternate, -9)
		local before = Garden.plan(alternate, 0)
		assert.equal(#before.props, 16)
		assert.equal(#relocated.props, 4)
		-- The pine and boulder pairs in slots 2 and 8 still fit at +4 studs.
		for i, originalIndex in { 2, 3, 10, 11 } do
			local v = relocated.props[i]
			local original = before.props[originalIndex]
			assert.equal(v.name, original.name)
			local dx, dz = v.pose.x - original.pose.x, v.pose.z - original.pose.z
			assert.near(math.sqrt(dx * dx + dz * dz), 4, 1e-6)
		end
		-- No alternate radius fits when all gaps are occupied.
		assert.equal(#Garden.plan(alternate, -19).props, 0)
		for _, plot in Layout.computeAllPlots(alternate) do
			local s = Layout.computeLobbySpawn(plot, alternate.plotDepth :: number, -9).position
			local pad = { x = s.x, y = s.y, z = s.z, w = 10, h = 1, d = 10, yaw = math.pi / 2 - plot.angleRad }
			for _, prop in relocated.props do
				assert.truthy(Boxes.allowed(Boxes.worldBoxes(Profiles.get(prop.name), prop.pose), { pad }, 2))
			end
		end
	end)

	t.test("garden is deterministic, leaves the inner plaza untouched and follows floor height", function()
		assert.deepEqual(plan, Garden.plan(config))
		assert.deepEqual(plots, Layout.computeAllPlots(config))
		local flat = table.clone(config)
		flat.groundY = 0
		local origin = Garden.plan(flat)
		for i, p in plan.patches do
			assert.near(p.topY + 500, origin.patches[i].topY, 1e-6)
			assert.truthy(p.topY > spec.grassTopY and p.topY < spec.accentTopY)
			for _, v in Ground.footprint(p) do
				assert.truthy(v.x ^ 2 + v.z ^ 2 >= 70 ^ 2 and v.x ^ 2 + v.z ^ 2 <= 107 ^ 2)
			end
		end
		for i, v in plan.props do
			assert.near(v.pose.y + 500, origin.props[i].pose.y, 1e-6)
		end
	end)
end
