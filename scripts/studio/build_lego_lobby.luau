--!strict
-- Run in Edit after normalize_env_prefabs and Rojo sync. Only replace the authored lobby.

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local env = game:GetService("ServerStorage").Prefabs.Environment
local rules = require(ReplicatedStorage.Shared.Rules.LegoTerrainRules)
local Garden = require(ReplicatedStorage.Shared.Rules.LobbyGardenRules)
local adapters = game:GetService("ServerScriptService").Server.Adapters
local LobbyDaylight = require(adapters.LobbyDaylight)
local GroundPatchRenderer = require(adapters.GroundPatchRenderer)
local SceneryCollider = require(adapters.SceneryCollider)
local LobbyWhiteboxAdapter = require(adapters.LobbyWhiteboxAdapter)
local spec = rules.getLobbyLegoSpec(0)
assert(spec.worldSize == 520 and rules.waterTileSpans, "Sync TASK-126 terrain rules before building")

local MAP_NAME = "WildHunterLobbyMap"
local PATH_CENTER_Y = rules.LOBBY_PATH_TOP_OFFSET - rules.LOBBY_PATH_THICKNESS / 2
local PATH_INNER = Garden.PATH_INNER
local PATH_OUTER = Garden.PATH_OUTER
local PATH_COUNT = Garden.PATH_COUNT

local TableData = require(ReplicatedStorage.Core.TableData)
local LegoMaterialUtil = require(ReplicatedStorage.Core.LegoMaterialUtil)

local function constString(key: string, fallback: string): string
	if TableData == nil or type(TableData.rows) ~= "function" then
		return fallback
	end
	local ok, rows = pcall(function()
		return TableData.rows("ConstDataSheet")
	end)
	if not ok or type(rows) ~= "table" then
		return fallback
	end
	for _, row in rows do
		if type(row) == "table" and row.Key == key and type(row.Value) == "string" and row.Value ~= "" then
			return row.Value
		end
	end
	return fallback
end

local WATER_TEXTURE_ID = constString("CartoonWaterTextureId", "rbxassetid://112673744194176")

local function place(parent: Instance, name: string, cf: CFrame, optional: boolean?, scale: number?)
	local source = env:FindFirstChild(name)
	if optional and not (source and source:IsA("Model")) then
		return
	end
	assert(source and source:IsA("Model"), "Normalize environment first: " .. name)
	local model = source:Clone()
	if scale then
		model:ScaleTo(model:GetScale() * scale)
	end
	model:PivotTo(cf)
	if name ~= "LowPoly_MountainRing_500" then
		local _, yaw = cf:ToOrientation()
		SceneryCollider.attach(model, name, { x = cf.X, y = cf.Y, z = cf.Z, yaw = yaw, scale = scale or 1 })
	end
	model.Parent = parent
end

local function surface(part: Part, role: rules.SurfaceRole)
	LegoMaterialUtil.applyBiomeSurface(part, rules.resolveSurfaceMaterial("Lobby", role))
end

local function makeBlock(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	walkable: boolean
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = walkable
	part.CanQuery = walkable
	part.CanTouch = walkable
	part.CastShadow = walkable
	part.Parent = parent
	return part
end

local function buildGrass(map: Model)
	local centerY = spec.grassTopY - spec.grassThickness / 2
	for _, tile in rules.computeLobbyGrassTiles(spec.worldSize, 5) do
		local grass = makeBlock(
			map,
			tile.name,
			Vector3.new(tile.sizeX, spec.grassThickness, tile.sizeZ),
			CFrame.new(tile.centerX, centerY, tile.centerZ),
			Color3.fromRGB(152, 232, 126),
			true
		)
		grass.CanCollide = true
		grass.CanQuery = true
		surface(grass, "Ground")
	end
end

local function buildPlaza(map: Model)
	local stone = Color3.fromRGB(242, 236, 224)
	local trim = Color3.fromRGB(220, 212, 196)
	local function disc(
		name: string,
		radius: number,
		thickness: number,
		topY: number,
		color: Color3,
		role: rules.SurfaceRole,
		walkable: boolean
	)
		local part = makeBlock(
			map,
			name,
			Vector3.new(thickness, 2 * radius, 2 * radius),
			CFrame.new(0, topY - thickness / 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
			color,
			walkable
		)
		part.Shape = Enum.PartType.Cylinder
		surface(part, role)
	end
	disc("CenterPlaza", spec.plazaRadius, spec.accentThickness, spec.accentTopY, stone, "Arena", true)
	-- Overlapping discs expose only the outer 1.2 studs of each trim, with distinct top heights.
	disc("PlazaOuterRim", 76.2, 0.06, spec.accentTopY - 0.04, trim, "Path", false)
	disc("PlazaInnerRing", 36, 0.06, spec.accentTopY + 0.03, trim, "Path", false)
	disc("PlazaStoneInset", 34.8, 0.06, spec.accentTopY + 0.05, stone, "Arena", false)

	local center = Vector3.new(0, spec.accentTopY, 0)
	local function post(name: string, radius: number, angle: number)
		local position = center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius
		place(map, name, CFrame.lookAt(position, center), true)
	end
	for i = 1, PATH_COUNT do
		local angle = (i - 0.5) * 2 * math.pi / PATH_COUNT
		post("Env_GymBannerPost", 71, angle)
		if i % 2 == 0 then
			-- Leave room for the banner base within the same radial gap.
			post("Env_BrazierPillar", 69, angle + math.rad(6))
		end
	end

	local preview = Instance.new("Model")
	preview.Name = "PortalPreview"
	local fountain = env:FindFirstChild("Env_Lobby_BluePortalFountain")
	place(preview, if fountain and fountain:IsA("Model") then fountain.Name else "Env_PortalAltar", CFrame.identity)
	local altar = preview:FindFirstChild("Env_Lobby_BluePortalFountain")
	if altar and altar:IsA("Model") then
		LobbyDaylight.fountain(altar)
	end
	local pit = makeBlock(
		preview,
		"PortalPit",
		Vector3.new(0.08, 32, 32),
		CFrame.new(0, 0.12, 0) * CFrame.Angles(0, 0, math.pi / 2),
		Color3.fromRGB(18, 24, 36),
		false
	)
	pit.Shape = Enum.PartType.Cylinder
	pit.Material = Enum.Material.Slate
	preview.Parent = map
end

local function buildPaths(map: Model)
	local length = PATH_OUTER - PATH_INNER
	local mid = (PATH_INNER + PATH_OUTER) * 0.5
	for index = 1, PATH_COUNT do
		local angle = (index - 1) * (2 * math.pi / PATH_COUNT)
		local radial = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local path = makeBlock(
			map,
			string.format("RadialPath_%02d", index),
			Vector3.new(spec.pathWidth, rules.LOBBY_PATH_THICKNESS, length),
			CFrame.lookAt(radial * mid + Vector3.new(0, PATH_CENTER_Y, 0), Vector3.new(0, PATH_CENTER_Y, 0)),
			Color3.fromRGB(220, 212, 196),
			true
		)
		-- Preserve the full continuous floor for movement and ground queries.
		-- The opaque garden pieces provide the rounded visible outline.
		path.Transparency = 1
		path.CastShadow = false
	end
end

local function buildFlowers(parent: Model, prop: Garden.Prop, cf: CFrame)
	local pot = prop.name == "Env_Lobby_GardenPlanter"
	local model = Instance.new("Model")
	model.Name = prop.name
	model.WorldPivot = CFrame.identity
	local function disc(name: string, r: number, y: number, h: number, color: Color3)
		local p = makeBlock(
			model,
			name,
			Vector3.new(h, r * 2, r * 2),
			CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.pi / 2),
			color,
			false
		)
		p.Shape = Enum.PartType.Cylinder
		surface(p, if name == "Soil" then "Dirt" else "Arena")
	end
	local cream = Color3.fromRGB(255, 237, 192)
	local gold = Color3.fromRGB(255, 178, 51)
	local leaf = Color3.fromRGB(43, 133, 66)
	local lime = Color3.fromRGB(137, 203, 60)
	local soilY = if pot then 2.48 else 0.09
	if pot then
		disc("Foot", 3.65, 0.24, 0.48, cream)
		disc("Bowl", 3.48, 1.23, 1.5, Color3.fromRGB(190, 100, 63))
		disc("Band", 3.66, 1.88, 0.24, gold)
		disc("Lip", 4, 2.25, 0.5, cream)
		disc("Soil", 3.44, 2.51, 0.1, Color3.fromRGB(108, 72, 42))
	end
	-- Broad low leaves, with taller grass only inside the raised bowls.
	for i = 1, 9 do
		local angle = i * math.pi * 2 / 9
		local height = if pot then 1.7 + i % 3 * 0.52 else 0.85 + i % 3 * 0.24
		local pivot = CFrame.Angles(0, angle, 0) * CFrame.new(0, soilY + height * 0.29, 2.1) * CFrame.Angles(0.7, 0, 0)
		makeBlock(model, "Leaf", Vector3.new(1.35, height, 0.75), pivot, if i % 2 == 0 then lime else leaf, false)
	end
	local colors =
		{ Color3.fromRGB(255, 93, 87), cream, Color3.fromRGB(245, 136, 187), cream, Color3.fromRGB(255, 112, 53) }
	for i, color in colors do
		local a = i * math.pi * 2 / #colors
		local ring = if pot then 1.42 else 1.91
		local height = if pot then 1.65 + (i % 3) * 0.34 else 0.87 + (i % 3) * 0.16
		local base = CFrame.Angles(0, a, 0) * CFrame.new(0, soilY, ring)
		makeBlock(model, "Stem", Vector3.new(0.34, height, 0.34), base * CFrame.new(0, height / 2, 0), leaf, false)
		local head = base * CFrame.new(0, height, 0) * CFrame.Angles(0.38, 0, 0.12)
		for j = 0, 1 do
			makeBlock(
				model,
				"Petals",
				Vector3.new(1.75, 0.32, 0.78),
				head * CFrame.Angles(0, j * math.pi / 2, 0),
				color,
				false
			)
		end
		makeBlock(model, "Pollen", Vector3.new(0.7, 0.34, 0.7), head * CFrame.new(0, 0.21, 0), gold, false)
	end
	model:ScaleTo(prop.pose.scale)
	model:PivotTo(cf)
	if pot then
		assert(SceneryCollider.attach(model, prop.name, prop.pose) == 1, "Sync the lobby planter profile")
	end
	model.Parent = parent
end

local function buildGarden(map: Model)
	local config, exitOffset = LobbyWhiteboxAdapter.readLayoutConfig(TableData.rows("ConstDataSheet"))
	assert(config.maxPlayers == PATH_COUNT, "Lobby path count must match the plot sheet")
	local garden = Garden.plan(config, exitOffset)
	-- Extend the paving edges down to the grass without moving the walk plane.
	for _, patch in garden.patches do
		if patch.role ~= "Patch" then
			patch.thickness = patch.topY - spec.grassTopY
		end
	end
	local details = GroundPatchRenderer.render(map, garden.patches, "Lobby", {
		Path = Color3.fromRGB(225, 211, 182),
		Rim = Color3.fromRGB(253, 237, 199),
		Patch = Color3.fromRGB(91, 182, 82),
	})
	-- The shared renderer defaults rims to grass. Inlays here use plaza stone.
	for _, part in details:GetChildren() do
		if part.Name == "Rim" and part:IsA("Part") then
			surface(part, "Arena")
		end
	end
	local beds = Instance.new("Model")
	beds.Name = "LobbyGarden"
	for _, prop in garden.props do
		local p = prop.pose
		local cf = CFrame.new(p.x, p.y, p.z) * CFrame.Angles(0, p.yaw, 0)
		if prop.name == "Env_Lobby_GardenPlanter" or prop.name == "Env_Lobby_FlowerBed" then
			buildFlowers(beds, prop, cf)
		else
			place(beds, prop.name, cf, false, p.scale)
		end
	end
	beds.Parent = map
end

local function buildWater(map: Model)
	local water = Instance.new("Model")
	water.Name = "WaterPlane"
	local plane = rules.dungeonSurface(0, "Water")
	local spans = rules.waterTileSpans()
	for _, x in spans do
		for _, z in spans do
			local tile = makeBlock(
				water,
				"WaterTile",
				Vector3.new(x.size, plane.thickness, z.size),
				CFrame.new(x.center, plane.centerY, z.center),
				Color3.fromRGB(56, 198, 244),
				false
			)
			LegoMaterialUtil.applyCartoonWater(tile, WATER_TEXTURE_ID)
		end
	end
	water.Parent = map
end

local function brick(parent: Model, name: string, cf: CFrame, size: Vector3, color: Color3)
	local part = makeBlock(parent, name, size, cf, color, true)
	surface(part, "Wall")
end

local function buildSide(index: number): Model
	local side = Instance.new("Model")
	side.Name = "Coast_" .. index
	local rotation = CFrame.Angles(0, index * math.pi / 2, 0)
	local half = spec.worldSize / 2
	local length = (spec.worldSize - 4) / 24
	-- Wind each run around one corner so adjacent sides butt together without shared top faces.
	for i = 1, 24 do
		local cf = rotation * CFrame.new(-half + (i - 0.5) * length, 0, half - 2)
		local color = if i % 2 == 0 then Color3.fromRGB(139, 151, 168) else Color3.fromRGB(158, 172, 186)
		brick(side, "LegoWall", cf * CFrame.new(0, -0.55, 0), Vector3.new(length, 4.1, 4), color)
		local capColor = if i % 5 == 0 then Color3.fromRGB(92, 134, 102) else Color3.fromRGB(184, 194, 204)
		brick(side, "LegoWallCap", cf * CFrame.new(0, 2.35, 0), Vector3.new(length, 1.7, 3.6), capColor)
		if i % 2 == 0 then
			brick(side, "Merlon", cf * CFrame.new(0, 4.1, 0), Vector3.new(6, 1.8, 3.2), color)
		else
			place(side, "Env_LegoLanternPost", cf * CFrame.new(0, 3.2, 0))
		end
	end
	local rail = makeBlock(
		side,
		"WoodRail",
		Vector3.new(spec.worldSize - 4, 0.65, 0.65),
		rotation * CFrame.new(0, 4.35, half - 2),
		Color3.fromRGB(97, 63, 42),
		true
	)
	rail.Material = Enum.Material.Wood
	brick(
		side,
		"CornerPost",
		rotation * CFrame.new(-half + 2, 4.4, half - 2),
		Vector3.new(3.2, 2.4, 3.2),
		Color3.fromRGB(139, 151, 168)
	)
	for _, prop in
		{
			{ name = "Env_PineTree_B", x = 226, z = 232 },
			{ name = "Env_PineTree_A", x = 206, z = 239 },
			{ name = "Env_PineTree_A", x = 239, z = 196 },
			{ name = "Env_BoulderCluster_A", x = 216, z = 217 },
			{ name = "Env_BoulderCluster_B", x = 237, z = 222 },
			{ name = "Env_BoulderCluster_A", x = 192, z = 242 },
		}
	do
		place(side, prop.name, rotation * CFrame.new(prop.x, spec.grassTopY, prop.z) * CFrame.Angles(0, prop.x, 0))
	end
	return side
end

local map = Instance.new("Model")
map.Name = MAP_NAME
map:SetAttribute("AuthoredLegoFloorY", 0)
map:SetAttribute("EnvironmentOriginY", 0)
map:AddTag("WildHunterEnvironment")
buildGrass(map)
buildPlaza(map)
buildPaths(map)
buildGarden(map)
place(map, "Env_Lobby_GuildPavilion", CFrame.new(0, spec.grassTopY, -236), true)
buildWater(map)
place(map, "LowPoly_MountainRing_500", CFrame.identity)
for i = 1, 4 do
	buildSide(i).Parent = map
	task.wait()
end
-- Complete the new map before replacing the prior authored model.
LobbyDaylight.landscape(map)
for _, previous in Workspace:GetChildren() do
	if previous.Name == MAP_NAME and previous:IsA("Model") and previous:GetAttribute("AuthoredLegoFloorY") ~= nil then
		previous:Destroy()
	end
end
map.Parent = Workspace
game:GetService("ChangeHistoryService"):SetWaypoint("Build WildHunter Lego lobby")
return string.format(
	"WildHunterLobbyMap: %d descendants, water %d",
	#map:GetDescendants(),
	rules.DUNGEON_WATER_PLANE_SIZE
)
