--!strict
-- Ground and garden transforms shared by the authored lobby and Lune.
local loadModule = require :: any
local LobbyLayoutRules = if script
	then require((script.Parent :: any).LobbyLayoutRules)
	else loadModule("./LobbyLayoutRules")
local LegoTerrainRules = if script
	then require((script.Parent :: any).LegoTerrainRules)
	else loadModule("./LegoTerrainRules")
local GroundPatchRules = if script
	then require((script.Parent :: any).GroundPatchRules)
	else loadModule("./GroundPatchRules")
local SceneryBoxRules = if script
	then require((script.Parent :: any).SceneryBoxRules)
	else loadModule("./SceneryBoxRules")
local Profiles = if script
	then require((script.Parent :: any).Parent.Config.EnvironmentProfiles)
	else loadModule("../Config/EnvironmentProfiles")

local LobbyGardenRules = {}
export type Prop = { name: string, pose: SceneryBoxRules.Pose }
export type Garden = { patches: { GroundPatchRules.Patch }, props: { Prop } }
type Box = SceneryBoxRules.Box
type Config = LobbyLayoutRules.LobbyLayoutConfig
type Plot = LobbyLayoutRules.PlotTransform

LobbyGardenRules.PATH_INNER = 73
LobbyGardenRules.PATH_OUTER = 106
LobbyGardenRules.PATH_COUNT = 12
local STEP = 2 * math.pi / LobbyGardenRules.PATH_COUNT
local BED = "Env_Lobby_FlowerBed"
local PLANTER = "Env_Lobby_GardenPlanter"

-- Local X is viewer-left, Z is outward, matching the plot pivot.
local function point(angle: number, r: number, side: number): GroundPatchRules.Point
	local c, s = math.cos(angle), math.sin(angle)
	return { x = c * r + s * side, z = s * r - c * side }
end

local function area(p: GroundPatchRules.Point, w: number, d: number, yaw: number): Box
	return { x = p.x, y = 0, z = p.z, w = w, h = 1, d = d, yaw = yaw }
end

local function append(to: { Box }, from: { Box })
	for _, v in from do
		table.insert(to, v)
	end
end

local function reservations(config: Config, plots: { Plot }, exitOffset: number): { Box }
	local reserved = {}
	local depth = config.plotDepth or config.plotSideLength
	local front = config.plotCenterDist - depth / 2
	local signX = -(math.clamp(config.plotSideLength * 0.28, 4, config.plotSideLength / 2) / 2 + 4.2)
	local function reservePost(name: string, angle: number, r: number)
		local pos = point(angle, r, 0)
		append(
			reserved,
			SceneryBoxRules.worldBoxes(
				Profiles.get(name),
				{ x = pos.x, y = 0, z = pos.z, scale = 1, yaw = math.pi / 2 - angle }
			)
		)
	end
	for i, plot in plots do
		local a = plot.angleRad
		local yaw = math.pi / 2 - a
		local spawn = LobbyLayoutRules.computeLobbySpawn(plot, depth, exitOffset)
		table.insert(reserved, area(plot.plotCenter, config.plotSideLength, depth, yaw))
		table.insert(reserved, area(plot.dummyPos, 18, 18, yaw))
		table.insert(reserved, area(spawn.position, 10, 10, yaw))
		table.insert(reserved, area(point(a, front - 0.35, signX), 12, 12, yaw))
		table.insert(reserved, area(point(a, 89.5, 0), 12, 33, yaw))
		table.insert(reserved, area(point(a, 79, 0), 20, 10, yaw))
		local gap = a + STEP / 2
		reservePost("Env_GymBannerPost", gap, 71)
		if i % 2 == 0 then
			reservePost("Env_BrazierPillar", gap + math.rad(6), 69)
		end
	end
	return reserved
end

local function approach(patches: { GroundPatchRules.Patch }, plot: Plot, top: number)
	local a = plot.angleRad
	local yaw = math.pi / 2 - a
	local base = top - 0.07
	local function add(p: GroundPatchRules.Patch?)
		if p then
			table.insert(patches, p)
		end
	end
	-- The two outside triangles share the road's straight edge. Turning
	-- the second triangle a quarter turn exchanges its width and depth.
	local shoulder = 3.8
	local start, run = 75, 10
	local edge = 6 + shoulder / 2
	add(GroundPatchRules.corner(point(a, start + run / 2, edge), shoulder, run, yaw, base, 2, "Path"))
	add(GroundPatchRules.corner(point(a, start + run / 2, -edge), run, shoulder, yaw - math.pi / 2, base, 2, "Path"))
	add(GroundPatchRules.segment(point(a, LobbyGardenRules.PATH_INNER, 0), point(a, 99, 0), 12, base, 2, "Path"))
	add(GroundPatchRules.cap(point(a, 99, 0), 12.6, base, 1, "Path"))
	local flip = if plot.slotIndex % 2 == 0 then 1 else -1
	local offset = (plot.slotIndex % 3 - 1) * 0.55
	if flip > 0 then
		add(GroundPatchRules.segment(point(a, 88 + offset, -5.8), point(a, 89 + offset, 5.8), 1.35, base, 3, "Rim"))
	end
	add(GroundPatchRules.cap(point(a, 99.4 + offset, flip * 3.1), 4.3, base, 3, "Rim"))
	add(GroundPatchRules.cap(point(a, 103.9, -flip * 1.6), 3.9, base, 3, "Rim"))
end

local function cluster(garden: Garden, reserved: { Box }, plot: Plot, y: number)
	local angle = plot.angleRad + STEP / 2
	local kind = (plot.slotIndex - 1) % 3
	local turn = math.pi / 2 - angle
	local flip = if plot.slotIndex % 2 == 0 then 1 else -1
	local function prop(name: string, r: number, lateral: number, scale: number, yaw: number): Prop
		local p = point(angle, r, lateral)
		return { name = name, pose = { x = p.x, z = p.z, y = y, yaw = yaw, scale = scale } }
	end
	-- Each retry moves the entire group. A rock never survives a rejected
	-- tree, and the low flowers reserve planting space without a collider.
	for _, shift in { 0, -2, 2, -4, 4 } do
		local r = 84 + shift + flip
		local candidates: { Prop } = {}
		if kind == 0 then
			table.insert(candidates, prop(PLANTER, r, 3, 1, turn))
		elseif kind == 1 then
			table.insert(
				candidates,
				prop(if flip > 0 then "Env_PineTree_A" else "Env_PineTree_B", r + 7, 8.5, 0.88, turn + 0.35)
			)
			table.insert(
				candidates,
				prop(if flip > 0 then "Env_BoulderCluster_A" else "Env_BoulderCluster_B", r, 1.5, 0.73, turn - 0.25)
			)
		else
			table.insert(candidates, prop(BED, r, 3, 1, turn + flip * 0.16))
		end
		local pending: { Box } = {}
		local clear = true
		for _, v in candidates do
			local boxes = if v.name == BED
				then { area(v.pose, 9, 7, v.pose.yaw) }
				else SceneryBoxRules.worldBoxes(Profiles.get(v.name), v.pose)
			if not SceneryBoxRules.allowed(boxes, reserved, 2) or not SceneryBoxRules.allowed(boxes, pending, 2) then
				clear = false
				break
			end
			append(pending, boxes)
		end
		if clear then
			append(reserved, pending)
			for _, v in candidates do
				table.insert(garden.props, v)
			end
			local patch = GroundPatchRules.cap(point(angle, r, 4 + flip), if kind == 1 then 14 else 12.5, y, 1, "Patch")
			if patch then
				table.insert(garden.patches, patch)
			end
			-- Alternate a second, off-centre grass lobe with the diagonal paving band.
			if flip < 0 then
				local lobe = GroundPatchRules.cap(point(angle, r + 5, 6.5), 8.5, y, 2, "Patch")
				if lobe then
					table.insert(garden.patches, lobe)
				end
			end
			return
		end
	end
end

function LobbyGardenRules.plan(config: Config, exitOffsetRightStuds: number?): Garden
	local garden: Garden = { patches = {}, props = {} }
	if config.maxPlayers ~= LobbyGardenRules.PATH_COUNT then
		return garden
	end
	local plots = LobbyLayoutRules.computeAllPlots(config)
	local origin = config.groundY or 0
	local reserved = reservations(config, plots, exitOffsetRightStuds or -14)
	for _, plot in plots do
		approach(garden.patches, plot, origin + LegoTerrainRules.LOBBY_PATH_TOP_OFFSET)
		cluster(garden, reserved, plot, origin + LegoTerrainRules.LOBBY_GRASS_TOP_OFFSET)
	end
	return garden
end

return LobbyGardenRules
