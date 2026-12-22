--!strict
-- Pure Lego walk-plane contract. Lobby grass is 0.30 below accents, dungeon island is 0.22.
-- Dungeon floors use the 3-lane island from DungeonLayoutRules plus a water moat. Zero Roblox globals.

local loadModule = require :: any
local BiomeShoreRules = if script
	then require((script.Parent :: any).BiomeShoreRules)
	else loadModule("./BiomeShoreRules")
local DungeonLayoutRules = if script
	then require((script.Parent :: any).DungeonLayoutRules)
	else loadModule("./DungeonLayoutRules")

local LegoTerrainRules = {}
LegoTerrainRules.PLAZA_BACK = 22
LegoTerrainRules.BANNER_INSET = 12
LegoTerrainRules.BANNER_X = 16

export type RgbColor = { r: number, g: number, b: number }

export type PlateElevation = {
	topY: number,
	centerY: number,
	thickness: number,
}

export type LobbyLegoSpec = {
	worldSize: number,
	grassTopY: number,
	grassThickness: number,
	accentTopY: number,
	accentThickness: number,
	plazaRadius: number,
	pathWidth: number,
	dummyPadRadius: number,
	studTileSizeStuds: number,
	mountainInnerRadius: number,
	mountainOuterRadius: number,
	colors: {
		grass: RgbColor,
		plaza: RgbColor,
		path: RgbColor,
		dirt: RgbColor,
		dirtRim: RgbColor,
		mountainGrass: RgbColor,
		mountainRock: RgbColor,
	},
}

export type LayoutVariantId =
	"Classic"
	| "NarrowCenter"
	| "WideCenter"
	| "TwinBridge"
	| "PinchedGate"
	| "SteppingIsles"
	| "SunkenCourtyard"
	| "ZigZagCauseway"
	| "RingSanctuary"

export type RectKind = "StartPlaza" | "CenterLane" | "LeftLane" | "RightLane" | "Bridge"

export type Rect2D = {
	id: string,
	kind: RectKind,
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
}

export type LegoWallBlock = {
	name: string,
	centerX: number,
	centerY: number,
	centerZ: number,
	sizeX: number,
	sizeY: number,
	sizeZ: number,
	yawRad: number,
	isSafetyBarrier: boolean,
	lanternEligible: boolean?,
}

export type LanternSpot = { x: number, y: number, z: number, yawRad: number }
export type DungeonWalkableMap = {
	originY: number,
	worldSize: number,
	variant: LayoutVariantId,
	rects: { Rect2D },
	bossArenaCenterX: number,
	bossArenaCenterZ: number,
	bossArenaRadius: number,
	bossArenaShape: DungeonLayoutRules.ArenaShapeId?,
	waterLevelY: number,
	waterWalls: { LegoWallBlock },
}

export type GridTile2D = {
	name: string,
	centerX: number,
	centerZ: number,
	sizeX: number,
	sizeZ: number,
}

export type DummyPadTile = {
	name: string,
	kind: "Tan" | "Rim",
	centerX: number,
	centerY: number,
	centerZ: number,
	sizeX: number,
	sizeY: number,
	sizeZ: number,
	topY: number,
}

export type DungeonSurfaceKind = "Island" | "AccentPath" | "Accent" | "Water"

-- Canonical MaterialService variant names. Native materials draw in the opaque pass,
-- so they have none of the overlay Texture depth bias that bled through at distance.
LegoTerrainRules.LEGO_STUD_MATERIAL_VARIANT = "WildHunterLegoStuds"
LegoTerrainRules.CARTOON_WATER_MATERIAL_VARIANT = "WildHunterCartoonWater"

LegoTerrainRules.LOBBY_GRASS_TOP_OFFSET = -0.30
LegoTerrainRules.LOBBY_PATH_TOP_OFFSET = -0.05
LegoTerrainRules.LOBBY_PATH_THICKNESS = 0.35
LegoTerrainRules.LOBBY_ACCENT_TOP_OFFSET = 0.0
LegoTerrainRules.LOBBY_ACCENT_THICKNESS = 0.40

LegoTerrainRules.BASE_GRASS_TOP_OFFSET = -0.22
LegoTerrainRules.ACCENT_PATH_TOP_OFFSET = -0.04
LegoTerrainRules.ACCENT_PLATE_TOP_OFFSET = 0.0
LegoTerrainRules.BASE_GRASS_THICKNESS = 1.0
LegoTerrainRules.ACCENT_PLATE_THICKNESS = 0.40
LegoTerrainRules.DEFAULT_STUD_TILE_STUDS = 4
LegoTerrainRules.DEFAULT_WATER_TILE_STUDS = 24
LegoTerrainRules.DUNGEON_WATER_PLANE_SIZE = 2200
LegoTerrainRules.DUNGEON_PART_BUDGET = 240
LegoTerrainRules.MOUNTAIN_RING_PART_BUDGET = 6

local function isFinite(value: number): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function finiteOr(value: number?, fallback: number): number
	if value ~= nil and isFinite(value) then
		return value
	end
	return fallback
end

local function channel(value: any): number
	if type(value) == "number" and isFinite(value) then
		return value
	end
	return 0
end

local function copyRgb(color: RgbColor?): RgbColor
	if type(color) ~= "table" then
		return { r = 0, g = 0, b = 0 }
	end
	return {
		r = channel(color.r),
		g = channel(color.g),
		b = channel(color.b),
	}
end

local function rgb(r: number, g: number, b: number): RgbColor
	return { r = r, g = g, b = b }
end

export type SurfaceRole = "Ground" | "Path" | "Arena" | "Wall" | "Dirt"
export type SurfaceMaterialSpec = { baseMaterial: string, materialVariant: string? }
export type ArenaLandmarkKind = "GymBanner" | "BrazierPillar"
export type ArenaLandmarkPlacement = { kind: ArenaLandmarkKind, x: number, y: number, z: number, yawRad: number }

local SURFACES: { [string]: { [string]: string } } = {
	Lobby = { Ground = "Grass", Path = "Cobblestone", Arena = "Limestone", Dirt = "WoodPlanks", Wall = "Limestone" },
	WH_ForestGrass = { Ground = "Grass", Path = "Sand", Arena = "Sandstone", Dirt = "Ground", Wall = "Limestone" },
	WH_DeepForest = {
		Ground = "LeafyGrass",
		Path = "Cobblestone",
		Arena = "Sandstone",
		Dirt = "Ground",
		Wall = "Limestone",
	},
	WH_MireMoss = { Ground = "LeafyGrass", Path = "Cobblestone", Arena = "Slate", Dirt = "Mud", Wall = "Rock" },
	WH_JungleRuins = { Ground = "Ground", Path = "Cobblestone", Arena = "Slate", Dirt = "Mud", Wall = "Cobblestone" },
	WH_CanyonSand = { Ground = "Sand", Path = "Sandstone", Arena = "Sandstone", Dirt = "Sand", Wall = "Sandstone" },
	WH_GoldSandstone = {
		Ground = "Sandstone",
		Path = "Limestone",
		Arena = "Limestone",
		Dirt = "Sand",
		Wall = "Sandstone",
	},
	WH_BasaltTile = { Ground = "Basalt", Path = "Slate", Arena = "Basalt", Dirt = "Basalt", Wall = "Basalt" },
	WH_VolcanicCracks = { Ground = "Basalt", Path = "Slate", Arena = "Slate", Dirt = "Basalt", Wall = "Rock" },
	WH_SnowStuds = { Ground = "Snow", Path = "Limestone", Arena = "Glacier", Dirt = "Snow", Wall = "Glacier" },
	WH_RoyalIceTile = { Ground = "Glacier", Path = "Ice", Arena = "Snow", Dirt = "Snow", Wall = "Glacier" },
}
local LOBBY_VARIANTS: { [string]: string } =
	{ Ground = "WH_LobbyGrass", Path = "WH_LobbyPath", Arena = "WH_LobbyPlaza", Dirt = "WH_LobbyDirt" }

function LegoTerrainRules.resolveSurfaceMaterial(floorMatVariant: string?, role: SurfaceRole): SurfaceMaterialSpec
	local key = string.match(floorMatVariant or "", "^%s*(.-)%s*$") or ""
	local row = SURFACES[key] or SURFACES.WH_ForestGrass
	local resolved = if row[role] then role else "Ground"
	local variant: string? = nil
	if key == "Lobby" then
		variant = LOBBY_VARIANTS[resolved]
	elseif resolved == "Ground" and string.sub(key, 1, 3) == "WH_" then
		variant = key
	end
	return { baseMaterial = row[resolved], materialVariant = variant }
end

local FOREST = "ForestCavern"
local BRIDGES: { [string]: string } = {
	ForestCavern = "Env_Bridge_Zone1_Timber",
	MossyMire = "Env_Bridge_Zone2_MossStone",
	SunlitCanyon = "Env_Bridge_Zone3_RopeSandstone",
	VolcanicDepths = "Env_Bridge_Zone4_IronChain",
	FrostAbyss = "Env_Bridge_Zone5_CrystalArch",
}
local BRIDGE_STYLES = {
	{ biome = "MossyMire", keywords = { "moss", "sunken", "vine", "rotted" } },
	{ biome = "SunlitCanyon", keywords = { "rope", "sandstone", "canyon", "golden" } },
	{ biome = "VolcanicDepths", keywords = { "iron", "obsidian", "bone" } },
	{ biome = "FrostAbyss", keywords = { "ice", "crystal", "royal" } },
	{ biome = FOREST, keywords = { "timber", "bamboo" } },
}
local GATES: { [string]: string } = {
	MossyMire = "Env_BossGate_Zone2_Mire",
	SunlitCanyon = "Env_BossGate_Zone3_Canyon",
	VolcanicDepths = "Env_BossGate_Zone4_Volcanic",
	FrostAbyss = "Env_BossGate_Zone5_Frost",
}
local BANNER_COLORS: { [string]: RgbColor } = {
	ForestCavern = rgb(235, 46, 64),
	MossyMire = rgb(34, 168, 126),
	SunlitCanyon = rgb(204, 44, 52),
	VolcanicDepths = rgb(224, 88, 24),
	FrostAbyss = rgb(34, 96, 212),
}

function LegoTerrainRules.resolveBridgePrefabName(biomeId: string?, bridgeStyle: string?): string
	local style = string.lower(bridgeStyle or "")
	for _, group in BRIDGE_STYLES do
		for _, keyword in group.keywords do
			if string.find(style, keyword, 1, true) then
				return BRIDGES[group.biome]
			end
		end
	end
	return BRIDGES[biomeId or FOREST] or BRIDGES.ForestCavern
end

-- The shore walls are already the railings. Use the original, continuous
-- walk plate as the only deck and retain the floor sheet's material style.
local DECK_MATERIALS: { [string]: string } = {
	[BRIDGES.ForestCavern] = "WoodPlanks",
	[BRIDGES.MossyMire] = "Cobblestone",
	[BRIDGES.SunlitCanyon] = "Sandstone",
	[BRIDGES.VolcanicDepths] = "DiamondPlate",
	[BRIDGES.FrostAbyss] = "Glacier",
}

function LegoTerrainRules.bridgeSurface(biomeId: string?, bridgeStyle: string?): SurfaceMaterialSpec
	return { baseMaterial = DECK_MATERIALS[LegoTerrainRules.resolveBridgePrefabName(biomeId, bridgeStyle)] }
end

function LegoTerrainRules.resolveBossGatePrefabName(biomeId: string?): string
	return GATES[biomeId or FOREST] or "Env_BossColosseumGate"
end

function LegoTerrainRules.resolveBannerClothColor(biomeId: string?): RgbColor
	return copyRgb(BANNER_COLORS[biomeId or FOREST] or BANNER_COLORS.ForestCavern)
end

function LegoTerrainRules.computePlateElevation(originY: number, isAccentPlate: boolean): PlateElevation
	local origin = finiteOr(originY, 0)
	if isAccentPlate == true then
		local topY = origin + LegoTerrainRules.ACCENT_PLATE_TOP_OFFSET
		local thickness = LegoTerrainRules.ACCENT_PLATE_THICKNESS
		return {
			topY = topY,
			centerY = topY - thickness * 0.5,
			thickness = thickness,
		}
	end
	local topY = origin + LegoTerrainRules.BASE_GRASS_TOP_OFFSET
	local thickness = LegoTerrainRules.BASE_GRASS_THICKNESS
	return {
		topY = topY,
		centerY = topY - thickness * 0.5,
		thickness = thickness,
	}
end

function LegoTerrainRules.parseHexColor(hex: string?, fallback: RgbColor): RgbColor
	local safe = copyRgb(fallback)
	if type(hex) ~= "string" then
		return safe
	end
	local trimmed = string.match(hex, "^%s*(.-)%s*$") or ""
	if string.sub(trimmed, 1, 1) == "#" then
		trimmed = string.sub(trimmed, 2)
	end
	if #trimmed ~= 6 or string.match(trimmed, "^[0-9A-Fa-f]+$") == nil then
		return safe
	end
	local r = tonumber(string.sub(trimmed, 1, 2), 16)
	local g = tonumber(string.sub(trimmed, 3, 4), 16)
	local b = tonumber(string.sub(trimmed, 5, 6), 16)
	if r == nil or g == nil or b == nil then
		return safe
	end
	return { r = r, g = g, b = b }
end

function LegoTerrainRules.isValidAssetUri(raw: string?): boolean
	if type(raw) ~= "string" then
		return false
	end
	local trimmed = string.match(raw, "^%s*(.-)%s*$") or ""
	return string.match(trimmed, "^rbxassetid://%d+$") ~= nil
end

function LegoTerrainRules.getLobbyLegoSpec(originY: number?): LobbyLegoSpec
	local origin = finiteOr(originY, 0)
	return {
		worldSize = 520,
		grassTopY = origin + LegoTerrainRules.LOBBY_GRASS_TOP_OFFSET,
		grassThickness = 2.6,
		accentTopY = origin + LegoTerrainRules.LOBBY_ACCENT_TOP_OFFSET,
		accentThickness = LegoTerrainRules.LOBBY_ACCENT_THICKNESS,
		plazaRadius = 75,
		pathWidth = 12,
		dummyPadRadius = 9,
		studTileSizeStuds = LegoTerrainRules.DEFAULT_STUD_TILE_STUDS,
		mountainInnerRadius = 288,
		mountainOuterRadius = 586,
		colors = {
			grass = rgb(72, 186, 74),
			plaza = rgb(182, 178, 168),
			path = rgb(170, 165, 152),
			dirt = rgb(188, 138, 88),
			dirtRim = rgb(156, 108, 66),
			mountainGrass = rgb(64, 164, 78),
			mountainRock = rgb(146, 156, 168),
		},
	}
end

local VARIANTS: { [string]: LayoutVariantId } = {
	Classic = "Classic",
	NarrowCenter = "NarrowCenter",
	WideCenter = "WideCenter",
	TwinBridge = "TwinBridge",
	PinchedGate = "PinchedGate",
	SteppingIsles = "SteppingIsles",
	SunkenCourtyard = "SunkenCourtyard",
	ZigZagCauseway = "ZigZagCauseway",
	RingSanctuary = "RingSanctuary",
}

local CENTER_HALF: { [LayoutVariantId]: number } = {
	Classic = 56,
	NarrowCenter = 42,
	WideCenter = 66,
	TwinBridge = 52,
	PinchedGate = 58,
	SteppingIsles = 48,
	SunkenCourtyard = 70,
	ZigZagCauseway = 46,
	RingSanctuary = 52,
}

-- Inner edge of the side islands. Narrow centers keep a wider moat so the gap stays >= 22.
local SIDE_INNER: { [LayoutVariantId]: number } = {
	Classic = 96,
	NarrowCenter = 104,
	-- Align the bank to the minimum 20-stud side span (75 - 4 + 20).
	WideCenter = 91,
	TwinBridge = 98,
	PinchedGate = 94,
	SteppingIsles = 100,
	SunkenCourtyard = 114,
	ZigZagCauseway = 98,
	RingSanctuary = 104,
}

local CANAL_MIN = 22
local BRIDGE_HALF_Z = 14
local WALL_THICKNESS = 2.6
local WALL_HEIGHTS = { 3.2, 4.2, 5.0 }
local VISIBLE_CAP = 180
local SAFETY_HEIGHT = 30

local function rect(id: string, kind: RectKind, minX: number, maxX: number, minZ: number, maxZ: number): Rect2D
	if minX > maxX then
		minX, maxX = maxX, minX
	end
	if minZ > maxZ then
		minZ, maxZ = maxZ, minZ
	end
	return {
		id = id,
		kind = kind,
		minX = minX,
		maxX = maxX,
		minZ = minZ,
		maxZ = maxZ,
	}
end

function LegoTerrainRules.normalizeLayoutVariant(raw: string?): LayoutVariantId
	if type(raw) ~= "string" then
		return "Classic"
	end
	local trimmed = string.match(raw, "^%s*(.-)%s*$") or ""
	local known = VARIANTS[trimmed]
	if known ~= nil then
		return known
	end
	return "Classic"
end

function LegoTerrainRules.dungeonSurface(originY: number, kind: DungeonSurfaceKind): PlateElevation
	local origin = finiteOr(originY, 0)
	local topOffset = LegoTerrainRules.ACCENT_PLATE_TOP_OFFSET
	local thickness = LegoTerrainRules.ACCENT_PLATE_THICKNESS
	if kind == "Island" then
		topOffset = LegoTerrainRules.BASE_GRASS_TOP_OFFSET
		thickness = 2.6
	elseif kind == "AccentPath" then
		topOffset = LegoTerrainRules.ACCENT_PATH_TOP_OFFSET
		thickness = 0.36
	elseif kind == "Water" then
		topOffset = -2.2
		thickness = 0.5
	end
	local topY = origin + topOffset
	return {
		topY = topY,
		centerY = topY - thickness * 0.5,
		thickness = thickness,
	}
end

function LegoTerrainRules.computeLobbyGrassTiles(worldSize: number?, gridCount: number?): { GridTile2D }
	local world = finiteOr(worldSize, 520)
	if world <= 0 then
		world = 520
	end
	local count = 5
	if gridCount ~= nil and isFinite(gridCount) and gridCount >= 1 then
		count = math.max(1, math.floor(gridCount))
	end
	local tile = world / count
	local half = world * 0.5
	local tiles: { GridTile2D } = {}
	local index = 0
	for row = 0, count - 1 do
		for col = 0, count - 1 do
			index += 1
			table.insert(tiles, {
				name = string.format("GrassFloor_%02d", index),
				centerX = -half + (col + 0.5) * tile,
				centerZ = -half + (row + 0.5) * tile,
				sizeX = tile,
				sizeZ = tile,
			})
		end
	end
	return tiles
end

function LegoTerrainRules.computeDummyDirtPadTiles(centerX: number, centerZ: number, originY: number?): { DummyPadTile }
	local origin = finiteOr(originY, 0)
	local cx = finiteOr(centerX, 0)
	local cz = finiteOr(centerZ, 0)
	local thickness = 0.40
	local centerY = origin - thickness * 0.5
	local function tile(
		name: string,
		kind: "Tan" | "Rim",
		offsetX: number,
		offsetZ: number,
		sizeX: number,
		sizeZ: number
	): DummyPadTile
		return {
			name = name,
			kind = kind,
			centerX = cx + offsetX,
			centerY = centerY,
			centerZ = cz + offsetZ,
			sizeX = sizeX,
			sizeY = thickness,
			sizeZ = sizeZ,
			topY = origin,
		}
	end
	return {
		tile("PadInterior", "Tan", 0, 0, 14, 14),
		tile("PadRimN", "Rim", 0, -8, 18, 2),
		tile("PadRimS", "Rim", 0, 8, 18, 2),
		tile("PadRimW", "Rim", -8, 0, 2, 14),
		tile("PadRimE", "Rim", 8, 0, 2, 14),
	}
end

-- Split both axes at a whole texture repeat. Single Parts clamp at 2048 studs.
function LegoTerrainRules.waterTileSpans(): { { center: number, size: number } }
	local half = LegoTerrainRules.DUNGEON_WATER_PLANE_SIZE / 2
	local tile = LegoTerrainRules.DEFAULT_WATER_TILE_STUDS
	local split = math.ceil(half / tile) * tile - half
	return {
		{ center = (split - half) / 2, size = half + split },
		{ center = (split + half) / 2, size = half - split },
	}
end

local function rectContains(block: Rect2D, x: number, z: number, margin: number): boolean
	local minX = block.minX + margin
	local maxX = block.maxX - margin
	local minZ = block.minZ + margin
	local maxZ = block.maxZ - margin
	if minX > maxX or minZ > maxZ then
		return false
	end
	return x >= minX - 1e-4 and x <= maxX + 1e-4 and z >= minZ - 1e-4 and z <= maxZ + 1e-4
end

local function arenaContains(map: DungeonWalkableMap, x: number, z: number, margin: number): boolean
	local radius = map.bossArenaRadius - margin
	if radius <= 0 then
		return false
	end
	local dx = x - map.bossArenaCenterX
	local dz = z - map.bossArenaCenterZ
	return DungeonLayoutRules.containsArenaOffset(map.bossArenaShape, dx, dz, radius)
end

-- A positive mob margin belongs to the outside of the union, not to each tile.
-- Only run this sweep for a point inside the plates that missed the fast inset test.
local function coversFootprint(rects: { Rect2D }, x: number, z: number, inset: number): boolean
	local row = z - inset
	while row < z + inset - 1e-4 do
		local edge = x - inset
		local nextRow = z + inset
		while edge < x + inset - 1e-4 do
			local start = edge
			for _, b in rects do
				if b.minZ <= row and b.maxZ > row and b.minX <= edge and b.maxX > edge then
					edge = b.maxX
					nextRow = math.min(nextRow, b.maxZ)
				end
			end
			if edge == start then
				return false
			end
		end
		row = nextRow
	end
	return true
end

function LegoTerrainRules.isWalkablePoint(x: number, z: number, map: DungeonWalkableMap, margin: number?): boolean
	if not isFinite(x) or not isFinite(z) or type(map) ~= "table" then
		return false
	end
	local inset = 0
	if margin ~= nil and isFinite(margin) and margin > 0 then
		inset = margin
	end
	local rects = map.rects
	if type(rects) == "table" then
		local inside = false
		for _, block in rects do
			if rectContains(block, x, z, inset) then
				return true
			end
			if inset > 0 and not inside then
				inside = rectContains(block, x, z, 0)
			end
		end
		if inside and coversFootprint(rects, x, z, inset) then
			return true
		end
	end
	return arenaContains(map, x, z, inset)
end

local function fallbackPoint(map: DungeonWalkableMap): (number, number)
	local rects = map.rects
	if type(rects) == "table" then
		for _, block in rects do
			if block.kind == "StartPlaza" then
				return (block.minX + block.maxX) * 0.5, (block.minZ + block.maxZ) * 0.5
			end
		end
	end
	return map.bossArenaCenterX, map.bossArenaCenterZ
end

function LegoTerrainRules.clampToWalkable(
	x: number,
	z: number,
	map: DungeonWalkableMap,
	margin: number?
): (number, number)
	if type(map) ~= "table" then
		return 0, 0
	end
	if not isFinite(x) or not isFinite(z) then
		return fallbackPoint(map)
	end
	if LegoTerrainRules.isWalkablePoint(x, z, map, margin) then
		return x, z
	end
	local inset = 0
	if margin ~= nil and isFinite(margin) and margin > 0 then
		inset = margin
	end
	local bestX, bestZ = fallbackPoint(map)
	local bestDist = math.huge
	local function consider(cx: number, cz: number)
		if not LegoTerrainRules.isWalkablePoint(cx, cz, map, inset) then
			return
		end
		local dx = cx - x
		local dz = cz - z
		local dist = dx * dx + dz * dz
		if dist < bestDist then
			bestDist = dist
			bestX = cx
			bestZ = cz
		end
	end
	local rects = map.rects
	if type(rects) == "table" then
		for _, block in rects do
			local minX = block.minX + inset
			local maxX = block.maxX - inset
			local minZ = block.minZ + inset
			local maxZ = block.maxZ - inset
			if minX <= maxX and minZ <= maxZ then
				consider(math.clamp(x, minX, maxX), math.clamp(z, minZ, maxZ))
			end
		end
	end
	local radius = map.bossArenaRadius - inset
	if radius > 0 then
		local dx = x - map.bossArenaCenterX
		local dz = z - map.bossArenaCenterZ
		-- Keep roundoff from putting projected points just outside a face.
		local r = radius * (1 - 1e-12)
		if map.bossArenaShape == "SquareCourt" or map.bossArenaShape == "Octagon" then
			local ax, az = math.abs(dx), math.abs(dz)
			local px, pz = math.min(ax, r), math.min(az, r)
			if map.bossArenaShape == "Octagon" and px + pz > r * math.sqrt(2) then
				-- Project the original point onto the diagonal, bounded by its two vertices.
				local sum = r * math.sqrt(2)
				px = math.clamp((ax - az + sum) / 2, sum - r, r)
				pz = sum - px
			end
			consider(map.bossArenaCenterX + math.sign(dx) * px, map.bossArenaCenterZ + math.sign(dz) * pz)
		else
			local dist = math.sqrt(dx * dx + dz * dz)
			if dist > 0 then
				consider(map.bossArenaCenterX + dx / dist * r, map.bossArenaCenterZ + dz / dist * r)
			end
		end
	end
	if bestDist == math.huge and inset > 0 then
		return LegoTerrainRules.clampToWalkable(x, z, map, 0)
	end
	return bestX, bestZ
end

type EdgeRun = {
	x0: number,
	z0: number,
	x1: number,
	z1: number,
	nx: number,
	nz: number,
	priority: number,
	length: number,
}

local function addEdge(
	runs: { EdgeRun },
	map: DungeonWalkableMap,
	x0: number,
	z0: number,
	x1: number,
	z1: number,
	nx: number,
	nz: number,
	priority: number
)
	local dx = x1 - x0
	local dz = z1 - z0
	local length = math.sqrt(dx * dx + dz * dz)
	if length < 1e-4 then
		return
	end
	local tx, tz = dx / length, dz / length
	if -tz * nx + tx * nz < 0 then
		x0, z0 = x1, z1
		tx, tz = -tx, -tz
	end

	-- Subtract covered intervals from the edge itself. Sampling every two studs
	-- used to drop short returns and could leave wall stubs across a landing.
	local covered = {}
	local function cover(lo: number, hi: number)
		lo, hi = math.max(0, lo), math.min(length, hi)
		if hi > lo then
			table.insert(covered, { lo = lo, hi = hi })
		end
	end
	local function interval(p: number, dir: number, lo: number, hi: number): (number, number)
		if math.abs(dir) < 1e-8 then
			if p < lo or p > hi then
				return 1, 0
			end
			return 0, length
		end
		local a, b = (lo - p) / dir, (hi - p) / dir
		return math.min(a, b), math.max(a, b)
	end
	local px, pz = x0 + nx * 1e-5, z0 + nz * 1e-5
	for _, b in map.rects do
		local ax, bx = interval(px, tx, b.minX, b.maxX)
		local az, bz = interval(pz, tz, b.minZ, b.maxZ)
		cover(math.max(ax, az), math.min(bx, bz))
	end
	-- Straight plate edges can also terminate inside the round/polygonal arena.
	local radius = map.bossArenaRadius
	if priority ~= 3 and radius > 0 then
		local cx, cz = map.bossArenaCenterX - px, map.bossArenaCenterZ - pz
		local normal = math.abs(cx * nx + cz * nz)
		if normal <= radius then
			local along = cx * tx + cz * tz
			local half = if map.bossArenaShape == "SquareCourt"
				then radius
				elseif map.bossArenaShape == "Octagon" then math.min(radius, radius * math.sqrt(2) - normal)
				else math.sqrt(radius * radius - normal * normal)
			cover(along - half, along + half)
		end
	end
	table.sort(covered, function(a, b)
		return a.lo < b.lo
	end)
	local cursor = 0
	local function emit(stop: number)
		if stop - cursor > 1e-4 then
			local run = {
				x0 = x0 + tx * cursor,
				z0 = z0 + tz * cursor,
				x1 = x0 + tx * stop,
				z1 = z0 + tz * stop,
				nx = nx,
				nz = nz,
				priority = priority,
				length = stop - cursor,
			}
			-- Adjacent slices can share a straight bank. Retain its full length
			-- with a single barrier, never merging across a corner or an opening.
			for i = #runs, 1, -1 do
				local other = runs[i]
				if other.nx ~= nx or other.nz ~= nz or other.priority ~= priority then
					continue
				end
				if other.x1 == run.x0 and other.z1 == run.z0 then
					run.x0, run.z0 = other.x0, other.z0
				elseif other.x0 == run.x1 and other.z0 == run.z1 then
					run.x1, run.z1 = other.x1, other.z1
				else
					continue
				end
				run.length += other.length
				table.remove(runs, i)
			end
			table.insert(runs, run)
		end
	end
	for _, cut in covered do
		emit(cut.lo)
		cursor = math.max(cursor, cut.hi)
	end
	emit(length)
end

local function addRectEdges(runs: { EdgeRun }, map: DungeonWalkableMap, block: Rect2D)
	local northP, southP, eastP, westP = 4, 4, 4, 4
	if block.kind == "CenterLane" then
		eastP, westP = 1, 1
	elseif block.kind == "LeftLane" then
		eastP = 1
	elseif block.kind == "RightLane" then
		westP = 1
	elseif block.kind == "Bridge" then
		-- The rear deck continues the same outer bank as both lanes.
		-- Matching priority merges all three edges under a single safety rail.
		northP = if block.id == "RearBridge" then 4 else 2
		southP, eastP, westP = 2, 2, 2
	end
	local minX, maxX, minZ, maxZ = block.minX, block.maxX, block.minZ, block.maxZ
	addEdge(runs, map, minX, maxZ, maxX, maxZ, 0, 1, southP)
	addEdge(runs, map, maxX, minZ, minX, minZ, 0, -1, northP)
	addEdge(runs, map, maxX, maxZ, maxX, minZ, 1, 0, eastP)
	addEdge(runs, map, minX, minZ, minX, maxZ, -1, 0, westP)
end

local function pushWall(
	walls: { LegoWallBlock },
	name: string,
	centerX: number,
	centerY: number,
	centerZ: number,
	sizeX: number,
	sizeY: number,
	sizeZ: number,
	yawRad: number,
	isSafetyBarrier: boolean
)
	table.insert(walls, {
		name = name,
		centerX = centerX,
		centerY = centerY,
		centerZ = centerZ,
		sizeX = sizeX,
		sizeY = sizeY,
		sizeZ = sizeZ,
		yawRad = yawRad,
		isSafetyBarrier = isSafetyBarrier,
	})
end

local function emitRun(
	walls: { LegoWallBlock },
	run: EdgeRun,
	originY: number,
	brickLength: number,
	state: { safety: number, segment: number }
)
	local tx = run.x1 - run.x0
	local tz = run.z1 - run.z0
	local span = math.sqrt(tx * tx + tz * tz)
	if span < 1e-4 then
		return
	end
	tx /= span
	tz /= span
	local yawRad = math.atan2(-tz, tx)
	-- Straddle the edge so lantern feet are supported on the walkable side.
	local midX = (run.x0 + run.x1) * 0.5 - run.nx * 0.1
	local midZ = (run.z0 + run.z1) * 0.5 - run.nz * 0.1
	state.safety += 1
	pushWall(
		walls,
		string.format("Safety_%03d", state.safety),
		midX,
		originY + SAFETY_HEIGHT * 0.5,
		midZ,
		span,
		SAFETY_HEIGHT,
		WALL_THICKNESS,
		yawRad,
		true
	)
	local cursor = 0
	while cursor < span - 1e-4 do
		local remain = span - cursor
		local piece = math.min(brickLength, remain)
		local along = cursor + piece * 0.5
		local height = WALL_HEIGHTS[(state.segment * 7) % 3 + 1]
		state.segment += 1
		pushWall(
			walls,
			string.format("LegoWall_%03d", state.segment),
			run.x0 + tx * along - run.nx * 0.1,
			originY - 2.5 + height * 0.5,
			run.z0 + tz * along - run.nz * 0.1,
			piece,
			height,
			WALL_THICKNESS,
			yawRad,
			false
		)
		walls[#walls].lanternEligible = run.priority ~= 3
		cursor += piece
	end
end

-- A 3,400+ stud coast cannot fit 180 individual 18-stud bricks. Join pairs on the
-- same straight foundation, shortest returns first; the upper course keeps its joints.
local function joinFoundations(walls: { LegoWallBlock }, excess: number)
	local pairsByLength = {}
	local previous: number? = nil
	for i, wall in walls do
		if wall.isSafetyBarrier then
			previous = nil
		elseif previous then
			table.insert(pairsByLength, { index = previous, length = walls[previous].sizeX + wall.sizeX })
			previous = nil
		else
			previous = i
		end
	end
	table.sort(pairsByLength, function(a, b)
		if a.length == b.length then
			return a.index < b.index
		end
		return a.length < b.length
	end)
	local remove = {}
	for i = 1, math.min(excess, #pairsByLength) do
		local index = pairsByLength[i].index
		local first, second = walls[index], walls[index + 1]
		first.centerX += math.cos(first.yawRad) * second.sizeX / 2
		first.centerZ -= math.sin(first.yawRad) * second.sizeX / 2
		first.sizeX += second.sizeX
		remove[index + 1] = true
	end
	for i = #walls, 1, -1 do
		if remove[i] then
			table.remove(walls, i)
		end
	end
end

function LegoTerrainRules.computeSteppedBorderWalls(map: DungeonWalkableMap): { LegoWallBlock }
	local walls: { LegoWallBlock } = {}
	if type(map) ~= "table" or type(map.rects) ~= "table" then
		return walls
	end
	local runs: { EdgeRun } = {}
	for _, block in map.rects do
		addRectEdges(runs, map, block)
	end
	local radius = map.bossArenaRadius
	if isFinite(radius) and radius > 4 then
		local samples = if map.bossArenaShape == "SquareCourt"
			then 4
			elseif map.bossArenaShape == "Octagon" then 8
			else 20
		local offset = if samples == 20 then 0 else math.pi / samples
		radius /= math.cos(offset)
		for index = 0, samples - 1 do
			local a0 = (index / samples) * math.pi * 2 - offset
			local a1 = ((index + 1) / samples) * math.pi * 2 - offset
			local am = (a0 + a1) * 0.5
			addEdge(
				runs,
				map,
				map.bossArenaCenterX + math.cos(a0) * radius,
				map.bossArenaCenterZ + math.sin(a0) * radius,
				map.bossArenaCenterX + math.cos(a1) * radius,
				map.bossArenaCenterZ + math.sin(a1) * radius,
				math.cos(am),
				math.sin(am),
				3
			)
		end
	end
	table.sort(runs, function(a: EdgeRun, b: EdgeRun): boolean
		if a.priority ~= b.priority then
			return a.priority < b.priority
		end
		return a.length > b.length
	end)
	-- Reserve one safety barrier per run, the decks, arena, water and mountain ring.
	local reserved = #runs + #map.rects + 5 + LegoTerrainRules.MOUNTAIN_RING_PART_BUDGET
	local limit = math.min(VISIBLE_CAP, LegoTerrainRules.DUNGEON_PART_BUDGET - reserved)
	-- Short island returns cannot be joined across corners. Lengthen bricks only
	-- when even joining every available pair would exceed the visible budget.
	local brickLength = 18
	while #runs <= limit do
		local joinedCount = 0
		for _, run in runs do
			joinedCount += math.ceil(run.length / (2 * brickLength))
		end
		if joinedCount <= limit then
			break
		end
		brickLength += 2
	end
	local state = { safety = 0, segment = 0 }
	for _, run in runs do
		emitRun(walls, run, finiteOr(map.originY, 0), brickLength, state)
	end
	if state.segment > limit then
		joinFoundations(walls, state.segment - limit)
	end
	for _, wall in walls do
		if not wall.isSafetyBarrier then
			local dx, dz = wall.centerX - map.bossArenaCenterX, wall.centerZ - map.bossArenaCenterZ
			wall.lanternEligible = wall.lanternEligible
				and wall.sizeX >= 4
				and dx * dx + dz * dz > (map.bossArenaRadius + 10) ^ 2
				and (math.abs(wall.centerX) > 24 or map.worldSize == 200)
				-- Gate and brazier lights already cover the side approaches.
				and (map.worldSize == 200 or math.abs(math.abs(dx) - map.bossArenaRadius) > 32 or math.abs(dz) > 28)
		end
	end
	return walls
end

function LegoTerrainRules.computeWallLanternPositions(
	walls: { LegoWallBlock },
	spacingStuds: number?,
	maxCount: number?
): { LanternSpot }
	local spacing = math.max(0, finiteOr(spacingStuds, 38))
	local limit = math.max(0, math.floor(finiteOr(maxCount, 22)))
	local spots: { LanternSpot } = {}
	-- Farthest-first sampling distributes a limited number of lights across all coasts.
	local nearest = {}
	for i, wall in walls do
		if not wall.isSafetyBarrier and wall.lanternEligible ~= false then
			nearest[i] = math.huge
		end
	end
	while #spots < limit do
		local best, distance = 0, -1
		for i, wall in walls do
			local d = nearest[i]
			if d then
				local last = spots[#spots]
				if last then
					d = math.min(d, (last.x - wall.centerX) ^ 2 + (last.z - wall.centerZ) ^ 2)
					nearest[i] = d
				end
				if d >= spacing * spacing and d > distance then
					best, distance = i, d
				end
			end
		end
		if best == 0 then
			break
		end
		nearest[best] = nil
		local wall = walls[best]
		table.insert(spots, {
			x = wall.centerX,
			z = wall.centerZ,
			yawRad = wall.yawRad,
			y = wall.centerY - wall.sizeY / 2 + 2.5 + 3.2,
		})
	end
	return spots
end

local RUNES: { [string]: string } = {
	ForestCavern = "rbxassetid://135511423268385",
	MossyMire = "rbxassetid://83555020558126",
	SunlitCanyon = "rbxassetid://79372395063174",
	VolcanicDepths = "rbxassetid://103065683423678",
	FrostAbyss = "rbxassetid://121590507060994",
}

-- Match the contrast of the five floor materials under Studio lighting.
local RUNE_TRANSPARENCY: { [string]: number } = { SunlitCanyon = 0.76, VolcanicDepths = 0.48, FrostAbyss = 0.45 }

function LegoTerrainRules.arenaRune(
	biome: string,
	originY: number,
	radius: number
): { texture: string, size: number, topY: number, transparency: number }?
	local texture = RUNES[biome]
	if not texture or not isFinite(originY) or not isFinite(radius) or radius <= 0 then
		return nil
	end
	return {
		texture = texture,
		size = radius * 1.84,
		topY = originY + 0.01,
		transparency = RUNE_TRANSPARENCY[biome] or 0.65,
	}
end

function LegoTerrainRules.crownPosition(floor: number, map: DungeonWalkableMap): { x: number, y: number, z: number }?
	if floor ~= 15 then
		return nil
	end
	-- Half-depth 9, with 7 studs for the rear parapet. Sink the ice foot into the canal.
	return { x = map.bossArenaCenterX, y = map.waterLevelY - 0.25, z = map.bossArenaCenterZ - map.bossArenaRadius - 16 }
end

function LegoTerrainRules.wallBarrierCovers(barrier: LegoWallBlock, brick: LegoWallBlock): boolean
	if type(barrier) ~= "table" or type(brick) ~= "table" then
		return false
	end
	if barrier.isSafetyBarrier ~= true or brick.isSafetyBarrier == true then
		return false
	end
	local yaw = if isFinite(barrier.yawRad) then barrier.yawRad else 0
	local dx = brick.centerX - barrier.centerX
	local dz = brick.centerZ - barrier.centerZ
	local cosine = math.cos(yaw)
	local sine = math.sin(yaw)
	local localX = dx * cosine - dz * sine
	local localZ = dx * sine + dz * cosine
	return math.abs(localX) <= barrier.sizeX * 0.5 + 0.8 and math.abs(localZ) <= barrier.sizeZ * 0.5 + 0.8
end

function LegoTerrainRules.estimateDungeonInstanceParts(map: DungeonWalkableMap, mountainParts: number?): number
	local mountains = LegoTerrainRules.MOUNTAIN_RING_PART_BUDGET
	if mountainParts ~= nil and isFinite(mountainParts) and mountainParts >= 0 then
		mountains = mountainParts
	end
	local rectCount = if type(map.rects) == "table" then #map.rects else 0
	local wallCount = if type(map.waterWalls) == "table" then #map.waterWalls else 0
	return wallCount + rectCount + 5 + math.floor(mountains)
end

function LegoTerrainRules.computeTutorialWalls(layout: DungeonLayoutRules.FloorLayout): { LegoWallBlock }
	local half = layout.sizeStuds / 2
	return LegoTerrainRules.computeSteppedBorderWalls({
		originY = layout.originY,
		worldSize = layout.sizeStuds,
		variant = "Classic",
		rects = { rect("TutorialGrass", "StartPlaza", -half, half, -half, half) },
		bossArenaCenterX = layout.bossArenaCenter.x,
		bossArenaCenterZ = layout.bossArenaCenter.z,
		bossArenaRadius = layout.bossArenaRadius,
		bossArenaShape = layout.bossArenaShape,
		waterLevelY = layout.originY - 2.2,
		waterWalls = {},
	})
end

local function bridgeOuter(sideInner: number, doorwayX: number): number
	local outer = sideInner
	if outer < doorwayX + 20 then
		outer = doorwayX + 20
	end
	return outer
end

export type ArenaDecorPlacement = { kind: "GymRack", x: number, y: number, z: number, yawRad: number }

function LegoTerrainRules.computeArenaLandmarkPlacements(
	layout: DungeonLayoutRules.FloorLayout,
	map: DungeonWalkableMap?
): { ArenaLandmarkPlacement }
	local placements: { ArenaLandmarkPlacement } = {}
	local y = finiteOr(layout.originY, 0)
	local function add(kind: ArenaLandmarkKind, x: number, z: number, yawRad: number)
		table.insert(
			placements,
			{ kind = kind, x = finiteOr(x, 0), y = y, z = finiteOr(z, 0), yawRad = finiteOr(yawRad, 0) }
		)
	end
	for _, door in layout.bossDoorways do
		local nx, nz = math.cos(door.angleRad), math.sin(door.angleRad)
		-- Dungeon flames flank the far bank, clear of the gate footings and rails.
		-- Keep the original arena layout for the separate tutorial.
		local x, z = door.center.x, door.center.z
		local offset = if map then 12 else 7.5
		local lateral = 15.5
		if map and door.id ~= "South" then
			for _, bridge in map.rects do
				if bridge.id == "Boss" .. door.id .. "Bridge" then
					x = if door.id == "West" then bridge.minX else bridge.maxX
					z = (bridge.minZ + bridge.maxZ) / 2
					lateral = (bridge.maxZ - bridge.minZ) / 2 + 5
					offset = 9
					break
				end
			end
		end
		for _, side in { -lateral, lateral } do
			add("BrazierPillar", x + offset * nx - side * nz, z + offset * nz + side * nx, math.atan2(-nx, -nz))
			if map then
				placements[#placements].y = LegoTerrainRules.dungeonSurface(map.originY, "Island").topY
			end
		end
	end
	local center = layout.bossArenaCenter
	local radius = math.max(14, layout.bossArenaRadius - 5.5)
	for _, fraction in { 0.25, 0.75, -0.42, -0.58 } do
		local dx, dz = radius * math.cos(fraction * math.pi), radius * math.sin(fraction * math.pi)
		add("GymBanner", center.x + dx, center.z + dz, math.atan2(dx, dz))
	end
	local entrance = layout.dungeonEntrance
	if entrance and layout.sizeStuds >= 300 then
		for _, offset in { -LegoTerrainRules.BANNER_X, LegoTerrainRules.BANNER_X } do
			add("GymBanner", entrance.x + offset, entrance.z - LegoTerrainRules.BANNER_INSET, math.pi)
		end
	end
	return placements
end

function LegoTerrainRules.computeArenaGymRackPlacements(layout: DungeonLayoutRules.FloorLayout): { ArenaDecorPlacement }
	local spots: { ArenaDecorPlacement } = {}
	local center = layout.bossArenaCenter
	local r = math.max(12, layout.bossArenaRadius - 12)
	for _, angle in { -math.pi * 0.28, -math.pi * 0.72 } do
		local dx, dz = math.cos(angle) * r, math.sin(angle) * r
		-- Local -Z faces back toward the center.
		table.insert(
			spots,
			{ kind = "GymRack", x = center.x + dx, y = layout.originY, z = center.z + dz, yawRad = math.atan2(dx, dz) }
		)
	end
	return spots
end

function LegoTerrainRules.computeDungeonWalkableMap(
	layout: DungeonLayoutRules.FloorLayout,
	variant: string?,
	includeWalls: boolean?
): DungeonWalkableMap
	local resolved = LegoTerrainRules.normalizeLayoutVariant(variant)
	local originY = 0
	local worldSize = 500
	local portalZ = 210
	local arenaX = 0
	local arenaZ = -59
	local radius = 75
	if type(layout) == "table" then
		originY = finiteOr(layout.originY, 0)
		worldSize = finiteOr(layout.sizeStuds, 500)
		if worldSize <= 0 then
			worldSize = 500
		end
		if type(layout.dungeonEntrance) == "table" then
			portalZ = finiteOr(layout.dungeonEntrance.z, portalZ)
		end
		if type(layout.bossArenaCenter) == "table" then
			arenaX = finiteOr(layout.bossArenaCenter.x, 0)
			arenaZ = finiteOr(layout.bossArenaCenter.z, arenaZ)
		end
		radius = finiteOr(layout.bossArenaRadius, radius)
		if radius <= 0 then
			radius = 75
		end
	end
	local centerHalf = CENTER_HALF[resolved]
	local sideInner = SIDE_INNER[resolved]
	if sideInner < centerHalf + CANAL_MIN then
		sideInner = centerHalf + CANAL_MIN
	end
	local doorwayX = math.max(8, radius - 4)
	local northInner = if resolved == "ZigZagCauseway" then 116 else sideInner
	local outer = bridgeOuter(northInner, doorwayX)
	local bridgeHalf = if resolved == "SunkenCourtyard" then 16 else BRIDGE_HALF_Z
	local centerMinZ = arenaZ + radius - 4
	local centerMaxZ = portalZ - 26
	if centerMaxZ < centerMinZ + 8 then
		centerMaxZ = centerMinZ + 8
	end
	local laneMinZ = -216
	local laneMaxZ = portalZ + 20
	local rects: { Rect2D } = {}
	local function islands(
		prefix: string,
		kind: RectKind,
		minX: number,
		maxX: number,
		minZ: number,
		maxZ: number,
		north: number,
		south: number,
		halfWidth: number
	)
		local mid = (minX + maxX) / 2
		table.insert(rects, rect(prefix .. "North", kind, minX, maxX, minZ, north - 9))
		table.insert(rects, rect(prefix .. "Mid", kind, minX, maxX, north + 9, south - 9))
		table.insert(rects, rect(prefix .. "South", kind, minX, maxX, south + 9, maxZ))
		for index, seam in { north, south } do
			local name = if index == 1 then "North" else "South"
			table.insert(
				rects,
				rect(prefix .. name .. "Bridge", "Bridge", mid - halfWidth, mid + halfWidth, seam - 11, seam + 11)
			)
		end
	end
	local third = (centerMaxZ - centerMinZ) / 3
	if resolved == "SteppingIsles" and third > 18 then
		islands(
			"Center",
			"CenterLane",
			-centerHalf,
			centerHalf,
			centerMinZ,
			centerMaxZ,
			centerMinZ + third,
			centerMaxZ - third,
			18
		)
	elseif resolved == "RingSanctuary" then
		local north, south = centerMinZ + third, centerMaxZ - third
		table.insert(rects, rect("CenterSouth", "CenterLane", -48, 48, south, centerMaxZ))
		table.insert(rects, rect("CenterSanctuaryHub", "CenterLane", -64, 64, north - 2, south + 2))
		table.insert(rects, rect("CenterNorth", "CenterLane", -48, 48, centerMinZ, north))
	elseif resolved == "PinchedGate" then
		local neckMax = math.min(centerMaxZ, centerMinZ + 52)
		local bodyMin = math.min(centerMaxZ - 8, centerMinZ + 48)
		table.insert(rects, rect("CenterLaneNeck", "CenterLane", -24, 24, centerMinZ, neckMax))
		table.insert(rects, rect("CenterLane", "CenterLane", -centerHalf, centerHalf, bodyMin, centerMaxZ))
	else
		table.insert(rects, rect("CenterLane", "CenterLane", -centerHalf, centerHalf, centerMinZ, centerMaxZ))
	end
	for _, sign in { -1, 1 } do
		local prefix = if sign < 0 then "Left" else "Right"
		local kind: RectKind = if sign < 0 then "LeftLane" else "RightLane"
		local function flank(suffix: string, inner: number, edge: number, minZ: number, maxZ: number)
			table.insert(
				rects,
				rect(
					prefix .. suffix,
					kind,
					math.min(sign * inner, sign * edge),
					math.max(sign * inner, sign * edge),
					minZ,
					maxZ
				)
			)
		end
		if resolved == "SteppingIsles" then
			-- Keep the north water gap beyond the boss bridge and the other near the lane midpoint.
			islands(
				prefix,
				kind,
				if sign < 0 then -222 else sideInner,
				if sign < 0 then -sideInner else 222,
				laneMinZ,
				laneMaxZ,
				(laneMinZ + arenaZ) / 2,
				(portalZ + arenaZ) / 2,
				14
			)
		elseif resolved == "ZigZagCauseway" then
			local span = (laneMaxZ - laneMinZ) / 3
			flank("North", northInner, 222, laneMinZ, laneMinZ + span + 8)
			flank("Mid", sideInner, 198, laneMinZ + span - 8, laneMaxZ - span + 8)
			flank("South", 116, 222, laneMaxZ - span - 8, laneMaxZ)
		else
			flank("Lane", sideInner, 222, laneMinZ, laneMaxZ)
		end
	end
	table.insert(rects, rect("StartPlaza", "StartPlaza", -32, 32, portalZ - 30, portalZ + LegoTerrainRules.PLAZA_BACK))
	table.insert(rects, rect("StartWestBridge", "Bridge", -outer, -32, portalZ - bridgeHalf, portalZ + bridgeHalf))
	table.insert(rects, rect("StartEastBridge", "Bridge", 32, outer, portalZ - bridgeHalf, portalZ + bridgeHalf))
	table.insert(
		rects,
		rect("BossWestBridge", "Bridge", -outer, arenaX - doorwayX, arenaZ - bridgeHalf, arenaZ + bridgeHalf)
	)
	table.insert(
		rects,
		rect("BossEastBridge", "Bridge", arenaX + doorwayX, outer, arenaZ - bridgeHalf, arenaZ + bridgeHalf)
	)
	-- The 200-stud tutorial shares B1's floor number but has a separate square map.
	if type(layout) == "table" and worldSize ~= 200 then
		-- Share both north banks before extracting the shoreline. This leaves
		-- the mouths open, with rails only on the exposed water edges.
		table.insert(rects, rect("RearBridge", "Bridge", -northInner, northInner, laneMinZ, laneMinZ + 48))
		rects = BiomeShoreRules.reshape(layout.floor, resolved, rects)
	end
	local map: DungeonWalkableMap = {
		originY = originY,
		worldSize = worldSize,
		variant = resolved,
		rects = rects,
		bossArenaCenterX = arenaX,
		bossArenaCenterZ = arenaZ,
		bossArenaRadius = radius,
		bossArenaShape = DungeonLayoutRules.normalizeArenaShape(
			if type(layout) == "table" then layout.bossArenaShape else nil
		),
		waterLevelY = originY - 2.2,
		waterWalls = {},
	}
	if includeWalls ~= false then
		map.waterWalls = LegoTerrainRules.computeSteppedBorderWalls(map)
	end
	return map
end

return LegoTerrainRules
