--!strict
-- All poses are world-space. A crossing has fitted spans OR one continuous
-- low landing. An unavailable bridge leaves its original walk plate visible.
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
local BridgeFitRules = if script then require((script.Parent :: any).BridgeFitRules) else loadModule("./BridgeFitRules")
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
type Rect = LegoTerrainRules.Rect2D
type Map = LegoTerrainRules.DungeonWalkableMap
type Layout = DungeonLayoutRules.FloorLayout
export type Placement = { id: string, name: string, pose: SceneryBoxRules.Pose, kind: "Bridge" | "Landing" | "Prop" }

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

local function crossing(
	out: { Placement },
	layout: Layout,
	map: Map,
	b: Rect,
	name: string,
	profile: Profiles.Profile,
	gates: { Box }
)
	local alongX = b.id == "StartWestBridge"
		or b.id == "StartEastBridge"
		or b.id == "BossWestBridge"
		or b.id == "BossEastBridge"
	local lo, hi = if alongX then b.minX else b.minZ, if alongX then b.maxX else b.maxZ
	local a, c = lo, hi
	-- Each interval clipped to the same end contains that endpoint. Their
	-- union ends at the furthest projection, even where land and posts overlap.
	local function project(x0: number, x1: number, z0: number, z1: number)
		if x1 <= b.minX or x0 >= b.maxX or z1 <= b.minZ or z0 >= b.maxZ then
			return
		end
		local start, stop = if alongX then x0 else z0, if alongX then x1 else z1
		if start <= lo then
			a = math.max(a, stop)
		end
		if stop >= hi then
			c = math.min(c, start)
		end
	end
	for _, land in map.rects do
		if land.kind ~= "Bridge" then
			project(land.minX, land.maxX, land.minZ, land.maxZ)
		end
	end
	local r = map.bossArenaRadius
	local x, z = map.bossArenaCenterX, map.bossArenaCenterZ
	-- Conservative tangent at the two side entrances for all arena shapes.
	project(x - r, x + r, z - r, z + r)
	for _, g in gates do
		local cos, sin = math.abs(math.cos(g.yaw)), math.abs(math.sin(g.yaw))
		local dx = (g.w * cos + g.d * sin) / 2 + CLEARANCE
		local dz = (g.w * sin + g.d * cos) / 2 + CLEARANCE
		project(g.x - dx, g.x + dx, g.z - dz, g.z + dz)
	end
	local top = LegoTerrainRules.dungeonSurface(map.originY, "AccentPath").topY
	-- Posts on both ends are baked into the same material meshes. Separate
	-- neighboring end caps with a paved joint, never delete a whole rail.
	local length = c - a
	local joint = profile.endInset :: number
	local maxSpan = (profile.span :: number) * 1.5
	local count = math.ceil(length / maxSpan)
	local fits: { BridgeFitRules.Fit } = {}
	-- A wider fallback deck can fit the small center islands. Reject its
	-- rails if they would enclose center-pack spawns along the hunting lane.
	local hunt = layout.fieldHuntZone
	local centerHomes = box(layout.bossArenaCenter.x, (hunt.minZ + hunt.maxZ) / 2, 24, hunt.maxZ - hunt.minZ)
	while count > 0 do
		local piece = math.min(maxSpan, (length - (count - 1) * joint) / count)
		local apron = (length - count * piece - (count - 1) * joint) / 2
		-- Let the measured width check reject undersized bays. Retry with
		-- fewer full spans and longer approaches before paving the whole gap.
		local fit = BridgeFitRules.fit(b, profile, top, a - lo + apron, hi - c + apron + (count - 1) * joint)
		if #fit == count then
			for i, f in fit do
				if alongX then
					f.x += (i - 1) * joint
				else
					f.z += (i - 1) * joint
				end
			end
			local clear = true
			for _, f in fit do
				local rails = SceneryBoxRules.worldBoxes(profile, f)
				if
					not SceneryBoxRules.allowed(rails, { centerHomes }, CLEARANCE)
					or not SceneryBoxRules.allowed(rails, gates, 0)
				then
					clear = false
					break
				end
			end
			if clear then
				fits = fit
				break
			end
		end
		count -= 1
	end
	if #fits == 0 then
		-- TwinBridge has a ten-stud stagger. Keep the plate and sill centered
		-- on the original crossing, slide the paving inside the clear aperture.
		local centerZ = (b.minZ + b.maxZ) / 2
		local scale = 1.4
		if b.id == "BossWestBridge" or b.id == "BossEastBridge" then
			local half = math.min(6, (b.maxZ - b.minZ - 1) / 2)
			centerZ = math.clamp(map.bossArenaCenterZ, b.minZ + half + 0.5, b.maxZ - half - 0.5)
			scale = 2 * half / (profile.deckWidth :: number)
		end
		table.insert(out, {
			id = b.id,
			name = name,
			kind = "Landing",
			pose = {
				x = (b.minX + b.maxX) / 2,
				y = top,
				z = centerZ,
				yaw = if alongX then math.pi / 2 else 0,
				scale = scale,
			},
		})
	end
	for _, fit in fits do
		table.insert(out, {
			id = b.id,
			name = name,
			kind = "Bridge",
			pose = { x = fit.x, y = fit.y, z = fit.z, yaw = fit.yaw, scale = fit.scale },
		})
	end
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

function EnvironmentPlacementRules.plan(
	layout: Layout,
	map: Map,
	bridgeName: string,
	patches: { GroundPatchRules.Patch }?
): { Placement }
	local out: { Placement } = {}
	local biome = EnvironmentRules.resolveBiomeId(layout.floor)
	local gates = gateFootings(layout, biome)
	local profile = Profiles.get(bridgeName)
	if profile and profile.span and profile.deckWidth then
		for _, b in map.rects do
			if b.kind == "Bridge" then
				crossing(out, layout, map, b, bridgeName, profile, gates)
			end
		end
	end
	props(out, layout, map, biome, protected(layout, map, gates, patches or BiomePathRules.plan(layout, map)))
	return out
end

return EnvironmentPlacementRules
