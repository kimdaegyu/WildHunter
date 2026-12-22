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
		return layout, map
	end

	t.test("one visible deck per crossing, with both bridge mouths centered on the gate axis", function()
		local styles = { "WoodPlanks", "Cobblestone", "Sandstone", "DiamondPlate", "Glacier" }
		for floor = 1, 15 do
			local layout, map = scenario(floor)
			local deck = LegoTerrainRules.bridgeSurface(
				Environment.resolveBiomeId(floor),
				data.floorsByNumber[floor].bridgeStyle
			)
			assert.equal(deck.baseMaterial, styles[if floor == 3 then 2 else math.ceil(floor / 3)])
			local crossings = {}
			local sides = 0
			for _, r in map.rects do
				if r.kind == "Bridge" then
					assert.falsy(crossings[r.id])
					crossings[r.id] = true
					if r.id:match("^Boss") then
						sides += 1
						assert.near((r.minZ + r.maxZ) / 2, layout.bossArenaCenter.z, 1e-6)
					end
				end
			end
			assert.equal(sides, 2)
			for _, spot in Rules.plan(layout, map) do
				assert.falsy(crossings[spot.id])
				assert.falsy(spot.name:find("Env_Bridge_"))
			end
		end
	end)

	t.test("walls terminate inside both piers and seals cover the opening on all floors", function()
		for floor = 1, 15 do
			local layout, map = scenario(floor)
			local gate =
				Profiles.get(LegoTerrainRules.resolveBossGatePrefabName(Environment.resolveBiomeId(floor))) :: Profiles.Profile
			local pier = gate.boxes[2]
			local segments = DungeonLayoutRules.computeArenaPerimeter(layout, 36, 12, pier.x)
			for _, door in layout.bossDoorways do
				local nx, nz = math.cos(door.angleRad), math.sin(door.angleRad)
				local ends, seals = 0, 0
				for _, seg in segments do
					if seg.doorwayId == door.id then
						assert.near(seg.sizeX, 2 * pier.x + 1.5, 1e-5)
						seals += 1
					elseif seg.kind == "Wall" then
						for _, side in { -1, 1 } do
							local dx = seg.center.x - door.center.x - side * math.sin(seg.angleRad) * seg.sizeX / 2
							local dz = seg.center.z - door.center.z + side * math.cos(seg.angleRad) * seg.sizeX / 2
							local u, v = math.abs(-nz * dx + nx * dz), math.abs(nx * dx + nz * dz)
							if v < pier.d / 2 and u < pier.x + pier.w / 2 then
								assert.truthy(math.abs(u - pier.x) + seg.sizeZ / 2 < pier.w / 2)
								assert.truthy(v + seg.sizeZ / 2 < pier.d / 2)
								ends += 1
							end
						end
					end
				end
				assert.equal(ends, 2)
				assert.equal(seals, 1)
			end
			for _, spot in LegoTerrainRules.computeArenaLandmarkPlacements(layout, map) do
				if spot.kind == "BrazierPillar" then
					assert.truthy(
						math.abs(spot.x - layout.bossInfoSignPos.x) > 6
							or math.abs(spot.z - layout.bossInfoSignPos.z) > 3
					)
				end
			end
		end
	end)

	t.test("all solid placements clear actual pack homes, gates, landmarks and other solids", function()
		for floor = 1, 15 do
			local layout, map = scenario(floor)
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
			-- Leave the center of the crossing and the turns into both lanes clear.
			table.insert(reserved, { x = 0, y = 0, z = -192, w = 310, h = 1, d = 24, yaw = 0 })
			local plan = Rules.plan(layout, map)
			assert.deepEqual(plan, Rules.plan(layout, map))
			local left, right, shore = 0, 0, 0
			for _, spot in plan do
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
end
