--!strict
-- WildHunter Studio Command Bar: replace the 1F lobby Smooth Terrain band with a Lego floor.
-- Paste this file into the command bar, or run it once through Studio MCP execute_luau.
-- Clears only Terrain Y in [-40, +80] so B1F (Y=-500) stays until TASK-124.
-- Mirrors LegoTerrainRules: grass top -0.08, accent top 0.0, stud tile 8.

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MAP_NAME = "WildHunterLobbyMap"
local PART_BUDGET = 220
local GRASS_TOP_Y = -0.08
local GRASS_THICKNESS = 1
local ACCENT_TOP_Y = 0
local ACCENT_THICKNESS = 0.2
local ACCENT_CENTER_Y = ACCENT_TOP_Y - ACCENT_THICKNESS * 0.5
local STUD_TILE = 8
local PLAZA_RADIUS = 74
local PATH_INNER = 75
local PATH_OUTER = 104.5
local PATH_WIDTH = 12
local PATH_COUNT = 12

-- Uploaded lego stud checker. A non-empty ConstDataSheet value wins.
local FALLBACK_STUD_TEXTURE_ID = "rbxassetid://76344608851675"

local COLOR_GRASS = Color3.fromRGB(72, 186, 74)
local COLOR_PLAZA = Color3.fromRGB(182, 178, 168)
local COLOR_PATH = Color3.fromRGB(170, 165, 152)
local COLOR_HILL = Color3.fromRGB(64, 164, 78)
local COLOR_HILL_DARK = Color3.fromRGB(46, 140, 62)
local COLOR_ROCK = Color3.fromRGB(146, 156, 168)
local COLOR_ROCK_DARK = Color3.fromRGB(118, 128, 142)
local COLOR_SNOW = Color3.fromRGB(232, 236, 242)
local COLOR_TRUNK = Color3.fromRGB(110, 78, 46)
local COLOR_PINE = Color3.fromRGB(34, 112, 48)
local COLOR_BASE = Color3.fromRGB(48, 120, 56)

local function tryRequire(moduleScript: Instance?): any
	if moduleScript == nil or not moduleScript:IsA("ModuleScript") then
		return nil
	end
	local ok, result = pcall(require, moduleScript)
	if ok then
		return result
	end
	return nil
end

local function findChild(parent: Instance?, name: string): Instance?
	if parent == nil then
		return nil
	end
	return parent:FindFirstChild(name)
end

local TableData = tryRequire(findChild(findChild(ReplicatedStorage, "Core"), "TableData"))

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

local STUD_TEXTURE_ID = constString("LegoStudTextureId", FALLBACK_STUD_TEXTURE_ID)

local function unit(index: number, salt: number): number
	local value = math.sin(index * 12.9898 + salt * 78.233) * 43758.5453
	return value - math.floor(value)
end

local function smoothFaces(part: BasePart)
	part.BackSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.FrontSurface = Enum.SurfaceType.Smooth
	part.LeftSurface = Enum.SurfaceType.Smooth
	part.RightSurface = Enum.SurfaceType.Smooth
	part.TopSurface = Enum.SurfaceType.Smooth
end

local function applyWalkStuds(part: BasePart, color: Color3)
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	smoothFaces(part)
	if string.match(STUD_TEXTURE_ID, "^rbxassetid://%d+$") ~= nil then
		local texture = Instance.new("Texture")
		texture.Name = "LegoStuds"
		texture.Face = Enum.NormalId.Top
		texture.Texture = STUD_TEXTURE_ID
		texture.StudsPerTileU = STUD_TILE
		texture.StudsPerTileV = STUD_TILE
		texture.Color3 = color
		texture.Parent = part
	else
		part.TopSurface = Enum.SurfaceType.Studs
	end
end

local function makeBlock(
	parent: Instance,
	className: string,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	walkable: boolean
): BasePart
	local part = if className == "WedgePart" then Instance.new("WedgePart") else Instance.new("Part")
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
	if walkable then
		applyWalkStuds(part, color)
	end
	part.Parent = parent
	return part
end

local function clearLobbyTerrainBand()
	local terrain = Workspace.Terrain
	local step = 200
	local yCenter = 20
	local ySize = 120
	local chunk = 0
	for x = -300, 299, step do
		for z = -300, 299, step do
			local cf = CFrame.new(x + step * 0.5, yCenter, z + step * 0.5)
			local size = Vector3.new(step, ySize, step)
			local ok, err = pcall(function()
				terrain:FillBlock(cf, size, Enum.Material.Air)
			end)
			if not ok then
				error("Lobby terrain clear failed: " .. tostring(err))
			end
			chunk += 1
			if chunk % 2 == 0 then
				task.wait()
			end
		end
	end
end

local function hideBaseplate()
	local baseplate = Workspace:FindFirstChild("Baseplate")
	if baseplate ~= nil and baseplate:IsA("BasePart") then
		baseplate.Transparency = 1
		baseplate.CanCollide = false
		baseplate.CanQuery = false
		baseplate.CastShadow = false
	end
end

local function radialFrame(position: Vector3, angle: number, inwardZ: boolean): CFrame
	local radial = Vector3.new(math.cos(angle), 0, math.sin(angle))
	local right = Vector3.new(math.sin(angle), 0, -math.cos(angle))
	local zAxis = if inwardZ then -radial else radial
	return CFrame.fromMatrix(position, right, Vector3.new(0, 1, 0), zAxis)
end

local function buildGrass(map: Model)
	local centerY = GRASS_TOP_Y - GRASS_THICKNESS * 0.5
	makeBlock(
		map,
		"Part",
		"GrassFloor",
		Vector3.new(520, GRASS_THICKNESS, 520),
		CFrame.new(0, centerY, 0),
		COLOR_GRASS,
		true
	)
end

local function buildPlaza(map: Model)
	local plaza = Instance.new("Model")
	plaza.Name = "CenterPlaza"
	plaza.Parent = map
	local row = 12
	local index = 0
	local z = -PLAZA_RADIUS
	while z < PLAZA_RADIUS - 1e-3 do
		local z0 = z
		local z1 = math.min(PLAZA_RADIUS, z + row)
		local zFar = math.max(math.abs(z0), math.abs(z1))
		local reach = PLAZA_RADIUS * PLAZA_RADIUS - zFar * zFar
		if reach > 36 then
			local halfX = math.floor(math.sqrt(reach))
			if halfX >= 6 then
				index += 1
				local depth = z1 - z0
				makeBlock(
					plaza,
					"Part",
					string.format("PlazaStrip_%02d", index),
					Vector3.new(halfX * 2, ACCENT_THICKNESS, depth),
					CFrame.new(0, ACCENT_CENTER_Y, (z0 + z1) * 0.5),
					COLOR_PLAZA,
					true
				)
			end
		end
		z = z1
	end
end

local function buildPaths(map: Model)
	local length = PATH_OUTER - PATH_INNER
	local mid = (PATH_INNER + PATH_OUTER) * 0.5
	for index = 1, PATH_COUNT do
		local angle = (index - 1) * (2 * math.pi / PATH_COUNT)
		local radial = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local path = Instance.new("Model")
		path.Name = string.format("RadialPath_%02d", index)
		path.Parent = map
		makeBlock(
			path,
			"Part",
			"Strip",
			Vector3.new(PATH_WIDTH, ACCENT_THICKNESS, length),
			radialFrame(radial * mid + Vector3.new(0, ACCENT_CENTER_Y, 0), angle, false),
			COLOR_PATH,
			true
		)
	end
end

local function buildMountains(map: Model)
	local ring = Instance.new("Model")
	ring.Name = "OuterMountains"
	ring.Parent = map

	-- Sits under the grass slab (grass bottom is -1.08) so the outer ring has a floor without a shared face.
	makeBlock(ring, "Part", "MountainBase", Vector3.new(760, 4, 760), CFrame.new(0, -3.2, 0), COLOR_BASE, false)

	-- Wedge tall face is +Z. Point +Z outward so the slope falls toward the lobby.
	local hillCount = 24
	for index = 1, hillCount do
		local angle = (index - 1) * (2 * math.pi / hillCount)
		local height = 18 + unit(index, 1) * 28
		local radialLen = 52
		local width = (2 * math.pi * 272 / hillCount) - 3
		local bottom = -4
		local position = Vector3.new(math.cos(angle) * 272, bottom + height * 0.5, math.sin(angle) * 272)
		local color = if unit(index, 2) > 0.55 then COLOR_HILL_DARK else COLOR_HILL
		makeBlock(
			ring,
			"WedgePart",
			string.format("Hill_%02d", index),
			Vector3.new(width, height, radialLen),
			radialFrame(position, angle, false),
			color,
			false
		)
	end

	local peakCount = 16
	for index = 1, peakCount do
		local angle = (index - 0.5) * (2 * math.pi / peakCount)
		local height = 58 + unit(index, 3) * 62
		local width = 36 + unit(index, 4) * 16
		local radialLen = 64
		local bottom = -8
		local radius = 332
		local outward = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local position = outward * radius + Vector3.new(0, bottom + height * 0.5, 0)
		local color = if unit(index, 5) > 0.6 then COLOR_ROCK_DARK else COLOR_ROCK
		makeBlock(
			ring,
			"WedgePart",
			string.format("Peak_%02d", index),
			Vector3.new(width, height, radialLen),
			radialFrame(position, angle, false),
			color,
			false
		)
		local crest = position + outward * (radialLen * 0.4) + Vector3.new(0, height * 0.38, 0)
		makeBlock(
			ring,
			"WedgePart",
			string.format("Snow_%02d", index),
			Vector3.new(width * 0.38, height * 0.22, radialLen * 0.28),
			radialFrame(crest, angle, false),
			COLOR_SNOW,
			false
		)
	end

	for index = 1, 10 do
		local angle = (index - 0.25) * (2 * math.pi / 10)
		local radius = 258 + unit(index, 6) * 10
		local outward = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local position = outward * radius
		makeBlock(
			ring,
			"Part",
			string.format("PineTrunk_%02d", index),
			Vector3.new(2.4, 10, 2.4),
			CFrame.new(position + Vector3.new(0, 6, 0)),
			COLOR_TRUNK,
			false
		)
		makeBlock(
			ring,
			"WedgePart",
			string.format("Pine_%02d", index),
			Vector3.new(10, 16, 10),
			CFrame.new(position + Vector3.new(0, 16, 0)),
			COLOR_PINE,
			false
		)
	end
end

local function countParts(root: Instance): number
	local count = 0
	for _, desc in root:GetDescendants() do
		if desc:IsA("BasePart") then
			count += 1
		end
	end
	return count
end

local previous = Workspace:FindFirstChild(MAP_NAME)
if previous ~= nil then
	previous:Destroy()
end
hideBaseplate()
clearLobbyTerrainBand()

local map = Instance.new("Model")
map.Name = MAP_NAME
map:SetAttribute("AuthoredLegoFloorY", 0)
buildGrass(map)
buildPlaza(map)
buildPaths(map)
buildMountains(map)
map.Parent = Workspace

local partCount = countParts(map)
if partCount >= PART_BUDGET then
	map:Destroy()
	error(string.format("WildHunterLobbyMap has %d parts (budget %d)", partCount, PART_BUDGET))
end

return string.format(
	"WildHunterLobbyMap parts=%d studTexture=%s",
	partCount,
	if STUD_TEXTURE_ID == "" then "studs" else "texture"
)
