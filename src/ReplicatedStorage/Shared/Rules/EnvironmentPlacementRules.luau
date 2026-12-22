--!strict
-- Scenery footprints exclude the walkable decks and gate openings.
local loadModule = require :: any
local DungeonLayoutRules = if script
	then require((script.Parent :: any).DungeonLayoutRules)
	else loadModule("./DungeonLayoutRules")
local LegoTerrainRules = if script
	then require((script.Parent :: any).LegoTerrainRules)
	else loadModule("./LegoTerrainRules")
local EnvironmentRules = if script
	then require((script.Parent :: any).EnvironmentRules)
	else loadModule("./EnvironmentRules")
local SceneryBoxRules = if script
	then require((script.Parent :: any).SceneryBoxRules)
	else loadModule("./SceneryBoxRules")
local BiomePathRules = if script then require((script.Parent :: any).BiomePathRules) else loadModule("./BiomePathRules")
local GroundPatchRules = if script
	then require((script.Parent :: any).GroundPatchRules)
	else loadModule("./GroundPatchRules")
local Profiles = if script
	then require((script.Parent :: any).Parent.Config.EnvironmentProfiles)
	else loadModule("../Config/EnvironmentProfiles")

local EnvironmentPlacementRules = {}
type Box = SceneryBoxRules.Box
type Map = LegoTerrainRules.DungeonWalkableMap
type Layout = DungeonLayoutRules.FloorLayout
export type Placement = { id: string, name: string, pose: SceneryBoxRules.Pose, kind: "Prop" }

local CLEARANCE = 2
local function box(x: number, z: number, w: number, d: number, yaw: number?): Box
	return { x = x, y = 0, z = z, w = w, h = 1, d = d, yaw = yaw or 0 }
end

local function gateFootings(layout: Layout, biome: string): { Box }
	local gate = Profiles.get(LegoTerrainRules.resolveBossGatePrefabName(biome))
	local result = {}
	for _, door in layout.bossDoorways do
		local pose = {
			x = door.center.x,
			y = layout.originY,
			z = door.center.z,
			yaw = math.atan2(-math.cos(door.angleRad), -math.sin(door.angleRad)),
			scale = 1,
		}
		for _, b in SceneryBoxRules.worldBoxes(gate, pose) do
			table.insert(result, b)
		end
	end
	return result
end

local function protected(layout: Layout, map: Map, gates: { Box }, patches: { GroundPatchRules.Patch }): { Box }
	local reserved = table.clone(gates)
	local function keep(point: DungeonLayoutRules.Vec3, r: number)
		table.insert(reserved, box(point.x, point.z, 2 * r, 2 * r))
	end
	keep(layout.dungeonEntrance, layout.warpSafeRadius)
	keep(layout.bossEntrance, layout.bossEntranceSafeRadius)
	keep(layout.bossArenaCenter, layout.bossArenaRadius + 12)
	keep(layout.leftElitePos, 16)
	keep(layout.rightShrinePos, 16)
	for _, door in layout.bossDoorways do
		keep(door.outsidePos, door.widthStuds / 2 + 4)
	end
	for _, r in map.rects do
		if r.kind == "Bridge" then
			table.insert(reserved, box((r.minX + r.maxX) / 2, (r.minZ + r.maxZ) / 2, r.maxX - r.minX, r.maxZ - r.minZ))
			if r.id == "RearBridge" then
				-- Allow a turn onto either side lane beyond the ends of the deck.
				table.insert(
					reserved,
					box(0, (r.minZ + r.maxZ) / 2, 2 * (math.abs(layout.laneWaypoints.Left[2].x) + 10), 24)
				)
			end
		end
	end
	for _, p in LegoTerrainRules.computeArenaLandmarkPlacements(layout, map) do
		table.insert(reserved, box(p.x, p.z, 5, 5))
	end
	-- Cover the entire spawn corridor, including lateral pack offsets (14)
	-- and the maximum home radius (12), independently of pack count.
	for _, points in layout.laneWaypoints do
		for i = 2, #points do
			local a, b = points[i - 1], points[i]
			local dx, dz = b.x - a.x, b.z - a.z
			table.insert(
				reserved,
				box((a.x + b.x) / 2, (a.z + b.z) / 2, 52, math.sqrt(dx * dx + dz * dz) + 52, math.atan2(dx, dz))
			)
		end
	end
	for _, p in patches do
		if p.role ~= "Patch" then
			table.insert(reserved, box(p.x, p.z, p.w, p.d, p.yaw))
		end
	end
	return reserved
end

local CLUSTERS: { [string]: string } = {
	MossyMire = "Env_Mire_Props",
	SunlitCanyon = "Env_Canyon_Props",
	VolcanicDepths = "Env_Volcanic_Props",
	FrostAbyss = "Env_Frost_Props",
}

local function props(out: { Placement }, layout: Layout, map: Map, biome: string, reserved: { Box })
	local y = LegoTerrainRules.dungeonSurface(map.originY, "Island").topY
	local function place(name: string, x: number, z: number, yaw: number, scale: number)
		-- Includes overhanging foliage and the raised shoreline courses.
		local margin = 8 * scale + CLEARANCE
		local supported = false
		for _, land in map.rects do
			if
				(land.kind == "LeftLane" or land.kind == "RightLane")
				and x - margin >= land.minX
				and x + margin <= land.maxX
				and z - margin >= land.minZ
				and z + margin <= land.maxZ
			then
				supported = true
				break
			end
		end
		if not supported then
			return
		end
		local pose = { x = x, y = y, z = z, yaw = yaw, scale = scale }
		local boxes = SceneryBoxRules.worldBoxes(Profiles.get(name), pose)
		if not SceneryBoxRules.allowed(boxes, reserved, CLEARANCE) then
			return
		end
		for _, b in boxes do
			table.insert(reserved, b)
		end
		table.insert(out, { id = "Prop_" .. tostring(#out + 1), name = name, kind = "Prop", pose = pose })
	end
	for _, side in { -1, 1 } do
		local goal = if side < 0 then layout.leftElitePos else layout.rightShrinePos
		local lane = if side < 0 then "LeftLane" else "RightLane"
		local seed = layout.floor + side
		local function cluster(x: number, z: number, index: number)
			local yaw = -side * math.pi / 2 + ((index + seed) % 5 - 2) * 0.2
			local dir = if (index + seed) % 2 == 0 then 1 else -1
			local main = CLUSTERS[biome] or (if dir > 0 then "Env_PineTree_A" else "Env_PineTree_B")
			place(main, x, z, yaw, if index == 0 then 1.08 else 0.95)
			place(
				if dir > 0 then "Env_BoulderCluster_A" else "Env_BoulderCluster_B",
				x + side * (if index == 0 then 3 else -7),
				z + (if index == 0 then -17 else dir * 13),
				yaw + 1.2,
				0.74
			)
			place(
				if biome == "ForestCavern" then "Env_PineTree_B" else main,
				x + side * 5,
				z - dir * 11,
				yaw - 0.45,
				0.68
			)
		end
		cluster(goal.x + side * 37, goal.z + side * 4, 0)
		cluster(goal.x - side * 35, goal.z + 16, 1)
		local index = 1
		for _, land in map.rects do
			if land.kind ~= lane or land.maxZ - land.minZ < 40 then
				continue
			end
			index += 1
			local inner = if side < 0 then land.maxX else land.minX
			local outer = if side < 0 then land.minX else land.maxX
			local bend = if (index + seed) % 2 == 0 then land.minZ + 23 else land.maxZ - 23
			cluster(outer - side * 17, bend, index)
			cluster(inner + side * 15, land.minZ + 0.44 * (land.maxZ - land.minZ), index + 1)
		end
	end
end

function EnvironmentPlacementRules.plan(layout: Layout, map: Map, patches: { GroundPatchRules.Patch }?): { Placement }
	local out: { Placement } = {}
	local biome = EnvironmentRules.resolveBiomeId(layout.floor)
	local gates = gateFootings(layout, biome)
	props(out, layout, map, biome, protected(layout, map, gates, patches or BiomePathRules.plan(layout, map)))
	return out
end

return EnvironmentPlacementRules
