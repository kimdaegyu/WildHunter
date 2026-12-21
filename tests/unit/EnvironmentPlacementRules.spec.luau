--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")
local DungeonLayoutRules = require("../../src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules")
local LegoTerrainRules = require("../../src/ReplicatedStorage/Shared/Rules/LegoTerrainRules")
local FieldMobDomain = require("../../src/ServerScriptService/Server/Domain/FieldMobDomain")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"

local function readRows(fileName: string): { { [string]: string } }
	local content = fs.readFile(TABLE_ROOT .. fileName) :: string
	return CsvParser.parseRows(content)
end

local function loadData()
	local tables: DungeonTableLoader.DungeonTablesInput = {
		consts = readRows("ConstDataSheet.txt"),
		dungeons = readRows("DungeonDataSheet.txt"),
		monsters = readRows("MonsterDataSheet.txt"),
		bossParts = readRows("BossPartDataSheet.txt"),
		bossPatterns = readRows("BossPatternDataSheet.txt"),
	}
	tables.mobWeapons = readRows("MobWeaponDataSheet.txt")
	return DungeonTableLoader.build(tables)
end

local Profiles = require("../../src/ReplicatedStorage/Shared/Config/EnvironmentProfiles")
local Boxes = require("../../src/ReplicatedStorage/Shared/Rules/SceneryBoxRules")
local Environment = require("../../src/ReplicatedStorage/Shared/Rules/EnvironmentRules")
local Rules = require("../../src/ReplicatedStorage/Shared/Rules/EnvironmentPlacementRules")
local Timber = "Env_Bridge_Zone1_Timber"

return function(t: any)
	local assert = t.assert
	local data = loadData()
	local function scenario(floor: number)
		local cfg = data.floorsByNumber[floor]
		local layout = DungeonLayoutRules.computeFloorLayout(floor, -1500, data.dungeonSizeStuds, {
			bossArenaDiameter = cfg.bossArenaDiameter,
			portalToBossDist = cfg.portalToBossDist,
			arenaShape = cfg.arenaShape,
		})
		local map = LegoTerrainRules.computeDungeonWalkableMap(layout, cfg.layoutVariant)
		local name = LegoTerrainRules.resolveBridgePrefabName(Environment.resolveBiomeId(floor), cfg.bridgeStyle)
		return layout, map, name
	end

	t.test("15 floors cover each crossing once on its travel axis, including both approaches", function()
		for floor = 1, 15 do
			local layout, map, name = scenario(floor)
			local plan = Rules.plan(layout, map, name)
			local profile = Profiles.get(name) :: Profiles.Profile
			local top = map.originY - 0.04
			for _, b in map.rects do
				if b.kind ~= "Bridge" then
					continue
				end
				local x = string.match(b.id, "^Start") or string.match(b.id, "^Boss")
				local lo, hi = if x then b.minX else b.minZ, if x then b.maxX else b.maxZ
				local cross = if x then (b.minZ + b.maxZ) / 2 else (b.minX + b.maxX) / 2
				local count, landings = 0, 0
				local first, last = math.huge, -math.huge
				for _, spot in plan do
					if spot.id ~= b.id then
						continue
					end
					local p = spot.pose
					assert.near(p.yaw, if x then math.pi / 2 else 0, 1e-6)
					if spot.kind == "Landing" and string.match(b.id, "^Boss") then
						local half = (profile.deckWidth :: number) * p.scale / 2
						assert.truthy(p.z - half >= b.minZ and p.z + half <= b.maxZ)
						assert.truthy(math.abs(p.z - layout.bossArenaCenter.z) + half < 9.2)
					else
						assert.near(if x then p.z else p.x, cross, 1e-6)
					end
					assert.near(p.y, top, 1e-6)
					assert.equal(spot.name, name)
					local center = if x then p.x else p.z
					if spot.kind == "Landing" then
						landings += 1
						assert.near(center, (lo + hi) / 2, 1e-6)
					else
						assert.equal(spot.kind, "Bridge")
						assert.truthy((profile.deckWidth :: number) * p.scale >= 12 - 1e-6)
						local half = (profile.span :: number) * p.scale / 2
						if count > 0 then
							assert.near(center - half - last, profile.endInset, 1e-6)
						end
						first = math.min(first, center - half)
						last = center + half
						count += 1
					end
				end
				assert.truthy((landings == 1 and count == 0) or (landings == 0 and count > 0), b.id)
				if string.match(b.id, "^Start") then
					assert.truthy(count > 0)
					assert.near(first - lo, hi - last, 1e-6)
				end
				if not x then
					assert.equal(landings, 1)
				end
				if count > 0 then
					assert.truthy(first >= lo - 1e-6 and last <= hi + 1e-6)
					if b.id == "BossEastBridge" then
						assert.truthy(first > layout.bossArenaRadius + 6.45)
					end
					if b.id == "BossWestBridge" then
						assert.truthy(last < -layout.bossArenaRadius - 6.45)
					end
				end
			end
		end
	end)

	t.test("all solid placements clear actual pack homes, gates, landmarks and other solids", function()
		for floor = 1, 15 do
			local layout, map, name = scenario(floor)
			local reserved: { Boxes.Box } = {}
			local function reserve(x: number, z: number, r: number)
				table.insert(reserved, { x = x, y = 0, z = z, w = r * 2, h = 1, d = r * 2, yaw = 0 })
			end
			local cfg = data.floorsByNumber[floor]
			local swarm = FieldMobDomain.createFloorSwarm(cfg, data)
			local players = {}
			for i, pack in swarm.packs do
				table.insert(players, { userId = i, x = pack.anchorX, z = pack.anchorZ, alive = true })
			end
			local active = FieldMobDomain.stepSwarm(swarm, cfg, data, players, 1, 0.01, function()
				return 0
			end)
			assert.truthy(#active.mobs > 0)
			for _, mob in active.mobs do
				reserve(mob.homeX, mob.homeZ, 1.5)
			end
			for _, v in { layout.leftElitePos, layout.rightShrinePos } do
				reserve(v.x, v.z, 12)
			end
			reserve(layout.dungeonEntrance.x, layout.dungeonEntrance.z, layout.warpSafeRadius)
			reserve(layout.bossArenaCenter.x, layout.bossArenaCenter.z, layout.bossArenaRadius)
			reserve(layout.bossEntrance.x, layout.bossEntrance.z, layout.bossEntranceSafeRadius)
			local gate = Profiles.get(LegoTerrainRules.resolveBossGatePrefabName(Environment.resolveBiomeId(floor)))
			for _, door in layout.bossDoorways do
				for _, box in
					Boxes.worldBoxes(gate, {
						x = door.center.x,
						y = 0,
						z = door.center.z,
						scale = 1,
						yaw = math.atan2(-math.cos(door.angleRad), -math.sin(door.angleRad)),
					})
				do
					table.insert(reserved, box)
				end
			end
			for _, v in LegoTerrainRules.computeArenaLandmarkPlacements(layout, map) do
				if v.kind == "BrazierPillar" then
					reserve(v.x, v.z, 2.15)
				end
			end
			local plan = Rules.plan(layout, map, name)
			assert.deepEqual(plan, Rules.plan(layout, map, name))
			local left, right, shore = 0, 0, 0
			for _, spot in plan do
				if spot.kind == "Landing" then
					continue
				end
				local p = spot.pose
				local boxes = Boxes.worldBoxes(Profiles.get(spot.name), p)
				assert.truthy(Boxes.allowed(boxes, reserved, 0), floor .. " " .. spot.id)
				for _, box in boxes do
					table.insert(reserved, box)
				end
				if spot.kind == "Prop" then
					assert.near(p.y, map.originY - 0.22, 1e-6)
					assert.truthy(LegoTerrainRules.isWalkablePoint(p.x, p.z, map, 8 * p.scale))
					local target = if p.x < 0 then layout.leftElitePos else layout.rightShrinePos
					if (p.x - target.x) ^ 2 + (p.z - target.z) ^ 2 <= 48 ^ 2 then
						if p.x < 0 then
							left += 1
						else
							right += 1
						end
					else
						shore += 1
					end
				end
			end
			assert.truthy(left >= 2 and right >= 2 and shore >= 4, "clusters B" .. floor)
		end
	end)

	t.test("gate and arena trims form one union at either bank", function()
		local layout, map, name = scenario(7)
		local profile = Profiles.get(name) :: Profiles.Profile
		-- Two overlapping land strips at one end and an independent outer trim.
		local z = layout.bossArenaCenter.z
		for _, side in { -1, 1 } do
			for _, range in { { 71, 78 }, { 71, 80 }, { 110, 116 } } do
				local a, b = side * range[1], side * range[2]
				table.insert(map.rects, {
					id = "Bank",
					kind = "CenterLane",
					minX = math.min(a, b),
					maxX = math.max(a, b),
					minZ = z - 10,
					maxZ = z + 10,
				})
			end
		end
		local seen = 0
		for _, v in Rules.plan(layout, map, name, {}) do
			if string.match(v.id, "^Boss") then
				assert.equal(v.kind, "Bridge")
				local half = (profile.span :: number) * v.pose.scale / 2
				assert.near(math.abs(v.pose.x) - half, 75 + 6.45 + 2, 1e-6)
				assert.near(math.abs(v.pose.x) + half, 110, 1e-6)
				seen += 1
			end
		end
		assert.equal(seen, 2)
	end)

	t.test("timber fallback refits side islands along Z but keeps center spawns rail-free", function()
		for _, floor in { 5, 13 } do
			local layout, map = scenario(floor)
			local sides, center = 0, 0
			for _, v in Rules.plan(layout, map, Timber) do
				if string.match(v.id, "^Center") then
					assert.equal(v.kind, "Landing")
					center += 1
				elseif string.match(v.id, "^Left") or string.match(v.id, "^Right") then
					assert.equal(v.kind, "Bridge")
					assert.equal(v.name, Timber)
					assert.near(v.pose.yaw, 0, 1e-6)
					assert.near(v.pose.scale * 18, 22, 1e-6)
					sides += 1
				end
			end
			assert.equal(center, 2)
			assert.equal(sides, 4)
		end
	end)

	t.test("B3 uses moss on forest, missing prefabs refit timber or leave the original plate", function()
		local layout, map, name = scenario(3)
		assert.equal(name, "Env_Bridge_Zone2_MossStone")
		local function firstScale(selected: string): number
			for _, spot in Rules.plan(layout, map, selected) do
				if spot.kind == "Bridge" then
					assert.equal(spot.name, selected)
					return spot.pose.scale
				end
			end
			return 0
		end
		assert.truthy(firstScale(name) > 0 and firstScale(Timber) > 0)
		for _, spot in Rules.plan(layout, map, "") do
			assert.equal(spot.kind, "Prop")
		end
		local final, ice = scenario(15)
		assert.truthy(LegoTerrainRules.crownPosition(final.floor, ice))
	end)
end
