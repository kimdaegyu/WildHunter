--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DungeonLayoutRules = require("../../src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")
local EnvironmentProfiles = require("../../src/ReplicatedStorage/Shared/Config/EnvironmentProfiles")
local LegoTerrainRules = require("../../src/ReplicatedStorage/Shared/Rules/LegoTerrainRules")
local BridgeFitRules = require("../../src/ReplicatedStorage/Shared/Rules/BridgeFitRules")

local PROFILES = {
	"Env_Bridge_Zone1_Timber",
	"Env_Bridge_Zone2_MossStone",
	"Env_Bridge_Zone3_RopeSandstone",
	"Env_Bridge_Zone4_IronChain",
	"Env_Bridge_Zone5_CrystalArch",
}

local function readRows(fileName: string): { { [string]: string } }
	return CsvParser.parseRows(fs.readFile("src/ReplicatedStorage/Shared/Table/" .. fileName))
end

local function bridge(id: string, minX: number, maxX: number, minZ: number, maxZ: number): LegoTerrainRules.Rect2D
	return {
		id = id,
		kind = "Bridge",
		minX = minX,
		maxX = maxX,
		minZ = minZ,
		maxZ = maxZ,
	}
end

return function(t: any)
	local assert = t.assert
	local rules = BridgeFitRules :: any
	local nan = 0 / 0
	local timber = EnvironmentProfiles.get("Env_Bridge_Zone1_Timber")
	local iron = EnvironmentProfiles.get("Env_Bridge_Zone4_IronChain")
	assert.truthy(timber and iron)

	local function travelOf(fit: BridgeFitRules.Fit): number
		return if fit.axis == "X" then fit.x else fit.z
	end

	t.test("places the short north and south bridges on Z, not the long side", function()
		local center = bridge("CenterNorthBridge", -18, 18, 100, 122)
		local north = BridgeFitRules.fit(center, timber :: EnvironmentProfiles.Profile, 0, 0, 0)
		assert.equal(#north, 1)
		assert.equal(north[1].axis, "Z")
		assert.equal(north[1].id, "CenterNorthBridge")
		assert.equal(north[1].x, 0)
		assert.near(north[1].z, 111, 1e-6)
		assert.near(north[1].yaw, 0, 1e-9)
		assert.near(north[1].scale, 22 / 18, 1e-9)
		assert.near(north[1].gapA, 0, 1e-6)
		assert.near(north[1].gapB, 0, 1e-6)
		assert.equal(north[1].y, 0)
		local half = (timber :: any).span * north[1].scale * 0.5
		assert.near(north[1].z - half, 100, 0.05)
		assert.near(north[1].z + half, 122, 0.05)

		local south = BridgeFitRules.fit(bridge("LeftSouthBridge", 50, 78, -11, 11), timber :: any, -0.04, 0, 0)
		assert.equal(#south, 1)
		assert.equal(south[1].axis, "Z")
		assert.equal(south[1].x, 64)
		assert.near(south[1].z, 0, 1e-6)
		assert.near(south[1].y, -0.04, 1e-9)
		assert.equal(#rules.fit(center, iron, 0, 0, 0), 0)

		local wideCross = bridge("StartWestBridge", 0, 30, -40, 40)
		local forced = BridgeFitRules.fit(wideCross, {
			boxes = {},
			span = 18,
			deckWidth = 16,
			deckY = 0,
			yawFix = 0,
		}, 0, 0, 0)
		assert.equal(#forced, 2)
		assert.equal(forced[1].axis, "X")
		assert.equal(forced[2].axis, "X")
		assert.near(forced[1].yaw, math.pi * 0.5, 1e-9)
		assert.equal(forced[1].z, 0)
	end)

	t.test("fits start bridges, rejects a short boss link, and shifts asymmetric trim", function()
		local start = bridge("StartEastBridge", -96, -32, 186, 214)
		local placed = BridgeFitRules.fit(start, timber :: any, -500, 0, 0)
		assert.equal(#placed, 3)
		assert.equal(placed[1].axis, "X")
		assert.near(placed[1].scale, 64 / 54, 1e-9)
		assert.near(placed[1].z, 200, 1e-9)
		local piece = (timber :: any).span * placed[1].scale
		assert.near(placed[1].x - piece * 0.5, -96, 0.05)
		assert.near(placed[3].x + piece * 0.5, -32, 0.05)
		assert.near(placed[2].x - placed[1].x, piece, 1e-6)

		for _, name in PROFILES do
			local profile = EnvironmentProfiles.get(name)
			local short = BridgeFitRules.fit(bridge("BossWestBridge", -91, -71, -14, 14), profile :: any, 0, 0, 0)
			assert.equal(#short, 0, name)
		end

		local trimmed = BridgeFitRules.fit(bridge("BossEastBridge", 0, 60, -14, 14), timber :: any, 2, 4, 14)
		assert.equal(#trimmed, 2)
		assert.near(trimmed[1].x, 14.5, 1e-6)
		assert.near(trimmed[2].x, 35.5, 1e-6)
		assert.near(trimmed[1].gapA, 4, 1e-6)
		assert.near(trimmed[1].gapB, 14, 1e-6)
		assert.equal(trimmed[1].y, 2)
		local mirrored = BridgeFitRules.fit(bridge("BossEastBridge", 0, 60, -14, 14), timber :: any, 2, 14, 4)
		assert.near(mirrored[1].x, 24.5, 1e-6)
		assert.truthy(math.abs(trimmed[1].x - mirrored[1].x) > 1)
	end)

	t.test("rejects bad ids, non-bridges, empty profiles, and non-finite sizes", function()
		local good = bridge("StartWestBridge", -64, 0, 0, 28)
		local profile = timber :: any
		assert.equal(#rules.fit(bridge("WestBridge", -64, 0, 0, 28), profile, 0, 0, 0), 0)
		assert.equal(#rules.fit(bridge("StartWestBridgeExtra", -64, 0, 0, 28), profile, 0, 0, 0), 0)
		local lane = bridge("StartWestBridge", -64, 0, 0, 28)
		lane.kind = "CenterLane"
		assert.equal(#rules.fit(lane, profile, 0, 0, 0), 0)
		assert.equal(#rules.fit(bridge("CenterLane", -10, 10, 0, 40), profile, 0, 0, 0), 0)
		assert.equal(#BridgeFitRules.fit(bridge("BossEastBridge", 0, 0, 0, 28), profile, 0, 0, 0), 0)
		assert.equal(#BridgeFitRules.fit(bridge("BossEastBridge", 0, 40, 5, 5), profile, 0, 0, 0), 0)
		assert.equal(#BridgeFitRules.fit(good, profile, 0, -1, 0), 0)
		assert.equal(#BridgeFitRules.fit(good, profile, 0, 0, -0.01), 0)
		assert.equal(#BridgeFitRules.fit(good, profile, nan, 0, 0), 0)
		assert.equal(#BridgeFitRules.fit(good, profile, 0, math.huge, 0), 0)
		assert.equal(#BridgeFitRules.fit(good, profile, 0, 0, -math.huge), 0)
		assert.equal(#rules.fit(bridge("StartWestBridge", nan, 10, 0, 28), profile, 0, 0, 0), 0)
		assert.equal(#BridgeFitRules.fit(good, profile, 0, 40, 30), 0)
		assert.equal(#BridgeFitRules.fit(good, { boxes = {} }, 0, 0, 0), 0)
		assert.equal(
			#BridgeFitRules.fit(good, { boxes = {}, span = 0, deckWidth = 10, deckY = 0, yawFix = 0 }, 0, 0, 0),
			0
		)
		assert.equal(
			#BridgeFitRules.fit(good, { boxes = {}, span = 18, deckWidth = 10, deckY = 0, yawFix = nan }, 0, 0, 0),
			0
		)
		assert.equal(#rules.fit(good, nil, 0, 0, 0), 0)
	end)

	t.test("matches deck ends on 15 floors and corrects a negative pivot", function()
		local data = DungeonTableLoader.build({
			consts = readRows("ConstDataSheet.txt"),
			dungeons = readRows("DungeonDataSheet.txt"),
			monsters = readRows("MonsterDataSheet.txt"),
			bossParts = readRows("BossPartDataSheet.txt"),
			bossPatterns = readRows("BossPatternDataSheet.txt"),
		})
		assert.equal(#data.floorList, 15)
		local longPlaced = 0
		local placedByProfile: { [string]: number } = {}
		local twinChecked = false
		for _, row in data.floorList do
			local layout = DungeonLayoutRules.computeFloorLayout(row.floor, -500, 500, {
				bossArenaDiameter = row.bossArenaDiameter,
				portalToBossDist = row.portalToBossDist,
				arenaShape = row.arenaShape,
			})
			local map = LegoTerrainRules.computeDungeonWalkableMap(layout, row.layoutVariant, false)
			local deckY = layout.originY + LegoTerrainRules.ACCENT_PATH_TOP_OFFSET
			local byId: { [string]: LegoTerrainRules.Rect2D } = {}
			for _, block in map.rects do
				if block.kind == "Bridge" then
					byId[block.id] = block
				end
			end
			for _, block in map.rects do
				if block.kind ~= "Bridge" then
					continue
				end
				local alongX = block.id == "RearBridge"
					or block.id == "StartWestBridge"
					or block.id == "StartEastBridge"
					or block.id == "BossWestBridge"
					or block.id == "BossEastBridge"
				local travelMin = if alongX then block.minX else block.minZ
				local travelMax = if alongX then block.maxX else block.maxZ
				for _, name in PROFILES do
					local profile = EnvironmentProfiles.get(name) :: EnvironmentProfiles.Profile
					local fits = BridgeFitRules.fit(block, profile, deckY, 0, 0)
					if block.id == "StartWestBridge" or block.id == "StartEastBridge" then
						if #fits > 0 then
							longPlaced += 1
						end
					end
					if #fits == 0 then
						continue
					end
					placedByProfile[name] = (placedByProfile[name] or 0) + 1
					local span = (profile.span :: number) * fits[1].scale
					local first = travelOf(fits[1])
					local last = travelOf(fits[#fits])
					assert.near(first - span * 0.5, travelMin, 0.05, block.id)
					assert.near(last + span * 0.5, travelMax, 0.05, block.id)
					assert.near(fits[1].gapA, 0, 1e-4)
					assert.near(fits[1].gapB, 0, 1e-4)
					assert.near(fits[1].y, deckY, 1e-6)
					local expectedYaw = if alongX then math.pi * 0.5 else 0
					for index, fit in fits do
						assert.equal(fit.axis, if alongX then "X" else "Z")
						assert.near(fit.yaw, expectedYaw, 1e-9)
						local center = travelOf(fit)
						assert.truthy(center - span * 0.5 >= travelMin - 1e-4, block.id)
						assert.truthy(center + span * 0.5 <= travelMax + 1e-4, block.id)
						if index > 1 then
							assert.near(center - travelOf(fits[index - 1]), span, 1e-4)
						end
					end
				end
			end
			if row.layoutVariant == "TwinBridge" then
				local west = byId.BossWestBridge
				local east = byId.BossEastBridge
				assert.truthy(west and east)
				local westFit = BridgeFitRules.fit(west :: LegoTerrainRules.Rect2D, timber :: any, deckY, 0, 0)
				local eastFit = BridgeFitRules.fit(east :: LegoTerrainRules.Rect2D, timber :: any, deckY, 0, 0)
				assert.truthy(#westFit > 0 and #eastFit > 0)
				assert.near(westFit[1].z, ((west :: any).minZ + (west :: any).maxZ) * 0.5, 1e-6)
				assert.near(eastFit[1].z, ((east :: any).minZ + (east :: any).maxZ) * 0.5, 1e-6)
				assert.near(eastFit[1].z - westFit[1].z, 0, 1e-6)
				twinChecked = true
			end
		end
		assert.truthy(longPlaced > 0, "long start bridges were all empty")
		assert.truthy(twinChecked)
		for _, name in PROFILES do
			assert.truthy((placedByProfile[name] or 0) > 0, name)
		end

		local lifted = BridgeFitRules.fit(bridge("BossEastBridge", 0, 27, -10, 10), {
			boxes = {},
			span = 18,
			deckWidth = 10,
			deckY = -0.8,
			yawFix = -0.25,
		}, 5, 0, 0)
		assert.equal(#lifted, 1)
		assert.near(lifted[1].y, 6.2, 1e-9)
		assert.near(lifted[1].yaw, -0.25 + math.pi * 0.5, 1e-9)
		assert.equal(lifted[1].axis, "X")
		local flat = BridgeFitRules.fit(bridge("CenterSouthBridge", -18, 18, 0, 27), {
			boxes = {},
			span = 18,
			deckWidth = 10,
			deckY = -0.8,
			yawFix = -0.25,
		}, 5, 0, 0)
		assert.equal(#flat, 1)
		assert.near(flat[1].yaw, -0.25, 1e-9)
		assert.near(flat[1].y, 6.2, 1e-9)
		assert.equal(flat[1].axis, "Z")
	end)
end
