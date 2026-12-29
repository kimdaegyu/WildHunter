--!strict
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local Profiles = require("../../src/ReplicatedStorage/Shared/Config/EnvironmentProfiles")
local Terrain = require("../../src/ReplicatedStorage/Shared/Rules/LegoTerrainRules")

local function finite(n: number?): boolean
	return n ~= nil and n == n and math.abs(n) < math.huge
end

return function(t: any)
	local check = t.assert
	local function profile(name: string): Profiles.Profile
		return assert(Profiles.get(name), name)
	end

	t.test("every solid in the Studio inventory has finite boxes within its local bounds", function()
		local inventory = serde.decode("json", fs.readFile("docs/references/environment-baseline/prefabs.json"))
		for _, model in inventory do
			local name = model.name
			if name == "LowPoly_MountainRing_200" or name == "LowPoly_MountainRing_500" then
				check.equal(Profiles.get(name), nil)
				continue
			end
			local boxes = profile(name).boxes
			local maxBoxes = if name == "Env_Lobby_BluePortalFountain" then 9 else 3
			check.truthy(#boxes >= 1 and #boxes <= maxBoxes, name)
			for _, b in boxes do
				check.truthy(finite(b.x) and finite(b.y) and finite(b.z) and finite(b.yaw), name)
				check.truthy(finite(b.w) and finite(b.h) and finite(b.d) and b.w > 0 and b.h > 0 and b.d > 0, name)
				local c, s = math.abs(math.cos(b.yaw)), math.abs(math.sin(b.yaw))
				local extent = { (b.w * c + b.d * s) / 2, b.h / 2, (b.d * c + b.w * s) / 2 }
				for axis, center in { b.x, b.y, b.z } do
					check.truthy(
						center - extent[axis] >= model.bounds[axis] - 0.001
							and center + extent[axis] <= model.bounds[axis + 3] + 0.001,
						name
					)
				end
			end
		end
		check.equal(Profiles.get(""), nil)
		check.equal(Profiles.get("Env_NotRegistered"), nil)
		check.equal(#profile("Env_DungeonWarpGate").boxes, 2)
	end)

	local function checkSides(p: Profiles.Profile, clearWidth: number)
		check.equal(#p.boxes, 2)
		local left, right = p.boxes[1], p.boxes[2]
		check.equal(left.yaw, 0)
		check.equal(right.yaw, 0)
		check.truthy(left.x + left.w / 2 <= -clearWidth / 2 + 0.001)
		check.truthy(right.x - right.w / 2 >= clearWidth / 2 - 0.001)
	end
	local biomes = { "ForestCavern", "MossyMire", "SunlitCanyon", "VolcanicDepths", "FrostAbyss" }
	for zone, biome in biomes do
		t.test("measured bridge and open boss gate for " .. biome, function()
			local bridge = profile(Terrain.resolveBridgePrefabName(biome, nil))
			local gate = profile(Terrain.resolveBossGatePrefabName(biome))
			check.truthy(finite(bridge.span) and finite(bridge.deckWidth) and finite(bridge.deckY))
			check.truthy(finite(bridge.yawFix) and finite(bridge.endInset))
			check.equal(bridge.span, 18)
			check.equal(bridge.deckWidth, ({ 10.64, 9.3, 9, 8.92, 9.3 })[zone])
			check.equal(bridge.deckY, 0)
			check.equal(bridge.yawFix, 0)
			local inset = assert(bridge.endInset)
			check.truthy(inset >= 0 and inset < assert(bridge.span) / 2)
			checkSides(bridge, 8)
			checkSides(gate, if zone == 1 then 14.7 else 18.4)
		end)
	end

	t.test("all live floor styles select measured decks, including the B3 moss transition", function()
		local rows = CsvParser.parseRows(fs.readFile("src/ReplicatedStorage/Shared/Table/DungeonDataSheet.txt"))
		local bridges, gates = {}, {}
		check.equal(#rows, 15)
		for _, row in rows do
			local floor = assert(tonumber(row.Floor))
			local biome = biomes[math.ceil(floor / 3)]
			local bridge = Terrain.resolveBridgePrefabName(biome, row.BridgeStyle)
			local gate = Terrain.resolveBossGatePrefabName(biome)
			check.equal(bridge, Terrain.resolveBridgePrefabName(if floor == 3 then "MossyMire" else biome, nil))
			bridges[bridge] = true
			gates[gate] = true
		end
		for _, biome in biomes do
			check.truthy(bridges[Terrain.resolveBridgePrefabName(biome, nil)])
			check.truthy(gates[Terrain.resolveBossGatePrefabName(biome)])
		end
	end)

	t.test("resolver fallback uses measured forest assets", function()
		check.equal(profile(Terrain.resolveBridgePrefabName(nil, nil)), profile("Env_Bridge_Zone1_Timber"))
		check.equal(profile(Terrain.resolveBossGatePrefabName(nil)), profile("Env_BossColosseumGate"))
	end)

	t.test("portal radius 16, pavilion aisle and space below pine crowns remain open", function()
		local fountainBoxes = profile("Env_Lobby_BluePortalFountain").boxes
		check.equal(#fountainBoxes, 9)
		check.equal(fountainBoxes[1].x, 0)
		check.equal(fountainBoxes[1].z, 0)
		check.truthy(fountainBoxes[1].w <= 8 and fountainBoxes[1].d <= 8)
		for index = 2, 9 do
			local b = fountainBoxes[index]
			local c, s = math.cos(b.yaw), math.sin(b.yaw)
			local dx = math.max(0, math.abs(b.x * c - b.z * s) - b.w / 2)
			local dz = math.max(0, math.abs(b.x * s + b.z * c) - b.d / 2)
			check.truthy(dx * dx + dz * dz >= 16 * 16, "Env_Lobby_BluePortalFountain")
		end
		for _, b in profile("Env_PortalAltar").boxes do
			local c, s = math.cos(b.yaw), math.sin(b.yaw)
			local dx = math.max(0, math.abs(b.x * c - b.z * s) - b.w / 2)
			local dz = math.max(0, math.abs(b.x * s + b.z * c) - b.d / 2)
			check.truthy(dx * dx + dz * dz >= 16 * 16, "Env_PortalAltar")
		end
		checkSides(profile("Env_Lobby_GuildPavilion"), 19)
		for _, name in { "Env_PineTree_A", "Env_PineTree_B" } do
			local boxes = profile(name).boxes
			check.equal(#boxes, 1)
			check.truthy(boxes[1].w < 3 and boxes[1].d < 3)
		end
	end)
end
