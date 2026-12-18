--!strict
-- Run in Edit after normalize_env_prefabs and Rojo sync. Only replace the authored lobby.

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local env = game:GetService("ServerStorage").Prefabs.Environment
local rules = require(ReplicatedStorage.Shared.Rules.LegoTerrainRules)
local spec = rules.getLobbyLegoSpec(0)
assert(spec.worldSize == 520 and rules.waterTileSpans, "Sync TASK-126 terrain rules before building")

local MAP_NAME = "WildHunterLobbyMap"
local ACCENT_CENTER_Y = spec.accentTopY - spec.accentThickness / 2
local PATH_INNER = spec.plazaRadius
local PATH_OUTER = 104.5
local PATH_COUNT = 12

local function rgb(color: rules.RgbColor): Color3
	return Color3.fromRGB(color.r, color.g, color.b)
end

local TableData = require(ReplicatedStorage.Core.TableData)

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

local STUD_TEXTURE_ID = constString("LegoStudTextureId", "rbxassetid://76344608851675")
local WATER_TEXTURE_ID = constString("CartoonWaterTextureId", "rbxassetid://112673744194176")

local function place(parent: Instance, name: string, cf: CFrame)
	local source = env:FindFirstChild(name)
	assert(source and source:IsA("Model"), "Normalize environment first: " .. name)
	local model = source:Clone()
	model:PivotTo(cf)
	model.Parent = parent
end

local function textureFace(part: Part, face: Enum.NormalId, water: boolean?)
	local tile = if water then rules.DEFAULT_WATER_TILE_STUDS else spec.studTileSizeStuds
	-- At oblique aerial angles the opaque Texture depth bias can draw water over
	-- grass and grass over paths. Sort the overlays separately without lifting floors.
	local accent = part.Name == "CenterPlaza" or part.Name:match("^RadialPath_") ~= nil
	if water or accent then
		part.Transparency = 0.01
	end
	local texture = Instance.new("Texture")
	texture.ZIndex = if water then 0 elseif accent then 2 else 1
	texture.Name = if water then "CartoonWater" else "LegoStuds"
	texture.Face = face
	texture.Texture = if water then WATER_TEXTURE_ID else STUD_TEXTURE_ID
	texture.StudsPerTileU = tile
	texture.StudsPerTileV = tile
	texture.Color3 = part.Color
	texture.Parent = part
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
	local grass = makeBlock(
		map,
		"GrassFloor",
		Vector3.new(spec.worldSize, spec.grassThickness, spec.worldSize),
		CFrame.new(0, centerY, 0),
		rgb(spec.colors.grass),
		true
	)
	textureFace(grass, Enum.NormalId.Top)
end

local function buildPlaza(map: Model)
	local plaza = makeBlock(
		map,
		"CenterPlaza",
		Vector3.new(spec.accentThickness, 2 * spec.plazaRadius, 2 * spec.plazaRadius),
		CFrame.new(0, ACCENT_CENTER_Y, 0) * CFrame.Angles(0, 0, math.pi / 2),
		rgb(spec.colors.plaza),
		true
	)
	plaza.Shape = Enum.PartType.Cylinder
	textureFace(plaza, Enum.NormalId.Right)
	local preview = Instance.new("Model")
	preview.Name = "PortalPreview"
	place(preview, "Env_PortalAltar", CFrame.identity)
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
			Vector3.new(spec.pathWidth, spec.accentThickness, length),
			CFrame.lookAt(radial * mid + Vector3.new(0, ACCENT_CENTER_Y, 0), Vector3.new(0, ACCENT_CENTER_Y, 0)),
			rgb(spec.colors.path),
			true
		)
		textureFace(path, Enum.NormalId.Top)
	end
end

local function buildWater(map: Model)
	local water = Instance.new("Model")
	water.Name = "WaterPlane"
	local surface = rules.dungeonSurface(0, "Water")
	local spans = rules.waterTileSpans()
	for _, x in spans do
		for _, z in spans do
			local tile = makeBlock(
				water,
				"WaterTile",
				Vector3.new(x.size, surface.thickness, z.size),
				CFrame.new(x.center, surface.centerY, z.center),
				Color3.fromRGB(56, 198, 244),
				false
			)
			textureFace(tile, Enum.NormalId.Top, true)
		end
	end
	water.Parent = map
end

local function brick(parent: Model, name: string, cf: CFrame, size: Vector3, color: Color3)
	local part = makeBlock(parent, name, size, cf, color, true)
	for _, face in
		{ Enum.NormalId.Top, Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right }
	do
		textureFace(part, face)
	end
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
		local capColor = if i % 5 == 0 then Color3.fromRGB(76, 172, 72) else Color3.fromRGB(184, 194, 204)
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
buildWater(map)
place(map, "LowPoly_MountainRing_500", CFrame.identity)
local sides = {}
for i = 1, 4 do
	table.insert(sides, buildSide(i))
	task.wait()
end
local previous = Workspace:FindFirstChild(MAP_NAME)
if previous then
	previous:Destroy()
end
map.Parent = Workspace
for _, side in sides do
	side.Parent = map
	task.wait()
end
game:GetService("ChangeHistoryService"):SetWaypoint("Build WildHunter Lego lobby")
return string.format(
	"WildHunterLobbyMap: %d descendants, stud tile %d, water %d",
	#map:GetDescendants(),
	spec.studTileSizeStuds,
	rules.DUNGEON_WATER_PLANE_SIZE
)
