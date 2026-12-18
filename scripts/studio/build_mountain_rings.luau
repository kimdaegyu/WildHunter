--!strict
-- WildHunter Studio Command Bar: clear leftover Smooth Terrain and author mountain ring prefabs.
-- Paste into the command bar, or run once through Studio MCP execute_luau.
-- MountainRing_500 encircles the 500-stud dungeon deck. MountainRing_200 encircles the 200-stud tutorial.

local Workspace = game:GetService("Workspace")
local ServerStorage = game:GetService("ServerStorage")

local COLOR_HILL = Color3.fromRGB(64, 164, 78)
local COLOR_HILL_DARK = Color3.fromRGB(46, 140, 62)
local COLOR_ROCK = Color3.fromRGB(146, 156, 168)
local COLOR_ROCK_DARK = Color3.fromRGB(118, 128, 142)
local COLOR_SNOW = Color3.fromRGB(232, 236, 242)
local COLOR_TRUNK = Color3.fromRGB(110, 78, 46)
local COLOR_PINE = Color3.fromRGB(34, 112, 48)

local function unit(index: number, salt: number): number
	local value = math.sin(index * 12.9898 + salt * 78.233) * 43758.5453
	return value - math.floor(value)
end

local function radialFrame(position: Vector3, angle: number): CFrame
	local radial = Vector3.new(math.cos(angle), 0, math.sin(angle))
	local right = Vector3.new(math.sin(angle), 0, -math.cos(angle))
	return CFrame.fromMatrix(position, right, Vector3.new(0, 1, 0), radial)
end

local function makePart(
	parent: Instance,
	className: string,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	kind: string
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
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part:SetAttribute("MountainPartKind", kind)
	part.Parent = parent
	return part
end

local function countParts(root: Instance): number
	local count = 0
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BasePart") then
			count += 1
		end
	end
	return count
end

local function sideAngle(side: number): number
	if side == 1 then
		return math.pi / 2
	elseif side == 2 then
		return 0
	elseif side == 3 then
		return -math.pi / 2
	end
	return math.pi
end

local function sideCenter(inner: number, side: number, along: number, outwardDist: number, y: number): Vector3
	if side == 1 then
		return Vector3.new(along, y, inner + outwardDist)
	elseif side == 2 then
		return Vector3.new(inner + outwardDist, y, along)
	elseif side == 3 then
		return Vector3.new(along, y, -(inner + outwardDist))
	end
	return Vector3.new(-(inner + outwardDist), y, along)
end

local function spreadAlong(inner: number, count: number, slot: number, width: number): number
	local span = math.max(inner * 1.4, width)
	if count <= 1 then
		return 0
	end
	local step = span / count
	return -span * 0.5 + step * (slot - 0.5)
end

local function buildRing(
	name: string,
	inner: number,
	budget: number,
	hills: number,
	rocks: number,
	trees: number
): Model
	local ring = Instance.new("Model")
	ring.Name = name
	ring.WorldPivot = CFrame.new(0, 0, 0)

	local hillIndex = 0
	for side = 1, 4 do
		local count = math.floor(hills / 4) + (if side <= (hills % 4) then 1 else 0)
		for slot = 1, count do
			hillIndex += 1
			local height = 22 + unit(hillIndex, 1) * 26
			local radialLen = 36 + unit(hillIndex, 2) * 10
			local width = math.clamp((inner * 1.4) / math.max(count, 1) - 4, 14, 48)
			local along = spreadAlong(inner, count, slot, width)
			local position = sideCenter(inner, side, along, radialLen * 0.5 + 4, height * 0.5 - 4)
			local color = if unit(hillIndex, 3) > 0.55 then COLOR_HILL_DARK else COLOR_HILL
			makePart(
				ring,
				"WedgePart",
				string.format("Hill_%02d", hillIndex),
				Vector3.new(width, height, radialLen),
				radialFrame(position, sideAngle(side)),
				color,
				"Hill"
			)
		end
	end

	local rockIndex = 0
	for side = 1, 4 do
		local count = math.floor(rocks / 4) + (if side <= (rocks % 4) then 1 else 0)
		for slot = 1, count do
			rockIndex += 1
			local height = 48 + unit(rockIndex, 4) * 36
			local width = 22 + unit(rockIndex, 5) * 12
			local radialLen = 28 + unit(rockIndex, 6) * 8
			local along = spreadAlong(inner, count, slot, width)
			local outward = radialLen * 0.5 + 48
			local position = sideCenter(inner, side, along, outward, height * 0.35 - 6)
			local angle = sideAngle(side)
			local color = if unit(rockIndex, 7) > 0.6 then COLOR_ROCK_DARK else COLOR_ROCK
			makePart(
				ring,
				"WedgePart",
				string.format("Rock_%02d", rockIndex),
				Vector3.new(width, height, radialLen),
				radialFrame(position, angle),
				color,
				"Rock"
			)
			local crest = position
				+ Vector3.new(math.cos(angle), 0, math.sin(angle)) * (radialLen * 0.28)
				+ Vector3.new(0, height * 0.28, 0)
			makePart(
				ring,
				"WedgePart",
				string.format("Snow_%02d", rockIndex),
				Vector3.new(width * 0.42, height * 0.18, radialLen * 0.35),
				radialFrame(crest, angle),
				COLOR_SNOW,
				"Rock"
			)
		end
	end

	local treeIndex = 0
	for side = 1, 4 do
		local count = math.floor(trees / 4) + (if side <= (trees % 4) then 1 else 0)
		for slot = 1, count do
			treeIndex += 1
			local along = spreadAlong(inner, math.max(count, 1), slot, 8) + (unit(treeIndex, 8) - 0.5) * 10
			local position = sideCenter(inner, side, along, 10, 0)
			makePart(
				ring,
				"Part",
				string.format("Trunk_%02d", treeIndex),
				Vector3.new(2.2, 8, 2.2),
				CFrame.new(position + Vector3.new(0, 4, 0)),
				COLOR_TRUNK,
				"Tree"
			)
			makePart(
				ring,
				"WedgePart",
				string.format("Pine_%02d", treeIndex),
				Vector3.new(8, 12, 8),
				CFrame.new(position + Vector3.new(0, 12, 0)),
				COLOR_PINE,
				"Tree"
			)
		end
	end

	for _, descendant in ring:GetDescendants() do
		if descendant:IsA("BasePart") then
			local cf = descendant.CFrame
			local half = descendant.Size * 0.5
			local minX, maxX = math.huge, -math.huge
			local minZ, maxZ = math.huge, -math.huge
			for _, sx in { -1, 1 } do
				for _, sy in { -1, 1 } do
					for _, sz in { -1, 1 } do
						local world = cf * Vector3.new(sx * half.X, sy * half.Y, sz * half.Z)
						minX = math.min(minX, world.X)
						maxX = math.max(maxX, world.X)
						minZ = math.min(minZ, world.Z)
						maxZ = math.max(maxZ, world.Z)
					end
				end
			end
			local overlaps = maxX > -inner and minX < inner and maxZ > -inner and minZ < inner
			if overlaps then
				ring:Destroy()
				error(string.format("%s %s overlaps the inner square", name, descendant.Name))
			end
		end
	end

	local parts = countParts(ring)
	if parts > budget then
		ring:Destroy()
		error(string.format("%s has %d parts (budget %d)", name, parts, budget))
	end
	ring.WorldPivot = CFrame.new(0, 0, 0)
	return ring
end

local terrain = Workspace.Terrain
local cleared = pcall(function()
	terrain:Clear()
end)
if not cleared then
	error("Smooth Terrain clear failed")
end

local prefabs = ServerStorage:FindFirstChild("Prefabs")
if prefabs == nil then
	prefabs = Instance.new("Folder")
	prefabs.Name = "Prefabs"
	prefabs.Parent = ServerStorage
end
local maps = prefabs:FindFirstChild("Maps")
if maps == nil then
	maps = Instance.new("Folder")
	maps.Name = "Maps"
	maps.Parent = prefabs
end

local previousLarge = maps:FindFirstChild("MountainRing_500")
if previousLarge ~= nil then
	previousLarge:Destroy()
end
local previousSmall = maps:FindFirstChild("MountainRing_200")
if previousSmall ~= nil then
	previousSmall:Destroy()
end

-- Outside [-260, +260] for the 500 deck, and outside [-105, +105] for the 200 tutorial.
local large = buildRing("MountainRing_500", 260, 80, 18, 8, 6)
local small = buildRing("MountainRing_200", 105, 60, 12, 6, 4)
large.Parent = maps
small.Parent = maps

return string.format(
	"MountainRing_500=%d MountainRing_200=%d terrainCleared=true",
	countParts(large),
	countParts(small)
)
