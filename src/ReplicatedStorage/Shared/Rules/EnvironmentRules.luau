--!strict
-- Pure floor-layer elevations, 4-stud Terrain slab snapping, and per-biome atmosphere presets.
-- Zero Roblox engine globals so Lune can verify Z-fighting contracts and biome routing.

local EnvironmentRules = {}

export type BiomeId = "Lobby" | "ForestCavern" | "MossyMire" | "SunlitCanyon" | "VolcanicDepths" | "FrostAbyss"

export type ColorRgb = { r: number, g: number, b: number }

export type BiomeTerrainMaterials = {
	primary: string,
	path: string,
	arena: string,
	accent: string,
}

export type AtmospherePreset = {
	biomeId: BiomeId,
	clockTime: number,
	brightness: number,
	ambient: ColorRgb,
	outdoorAmbient: ColorRgb,
	density: number,
	offset: number,
	color: ColorRgb,
	decay: ColorRgb,
	glare: number,
	haze: number,
	sunRaysIntensity: number,
	sunRaysSpread: number,
	terrainMaterials: BiomeTerrainMaterials,
}

export type TerrainSlabBox = {
	topY: number,
	centerY: number,
	sizeX: number,
	sizeY: number,
	sizeZ: number,
}

export type FlatTerrainCap = {
	surfaceY: number,
	solidMinY: number,
	airMaxY: number,
}

export type LobbyFloorPaint = {
	decorationEnabled: boolean,
	lawnMaterial: string,
	stoneMaterial: string,
	dirtMaterial: string,
	plazaRadius: number,
	pathWidth: number,
	dummyPadRadius: number,
	lawnColor: ColorRgb,
	dirtColor: ColorRgb,
	stoneColor: ColorRgb,
}

EnvironmentRules.TERRAIN_VOXEL_SIZE = 4
EnvironmentRules.TERRAIN_SLAB_THICKNESS = 8
EnvironmentRules.DEFAULT_WORLD_SIZE = 500
-- FillBlock's walk surface sits ~2 studs above the filled top. Sink the fill so feet land on originY.
EnvironmentRules.TERRAIN_FILL_SINK = 2

EnvironmentRules.LOBBY_FLOOR_LAYERS = {
	plazaTopOffset = -0.04,
	plazaThickness = 1.0,
	plotGroundTopOffset = 0.0,
	plotGroundThickness = 1.0,
}

EnvironmentRules.DUNGEON_FLOOR_LAYERS = {
	deckTopOffset = 0.0,
	deckThickness = 2.0,
	fieldHuntTopOffset = 0.04,
	fieldHuntThickness = 0.04,
	guidePathTopOffset = 0.08,
	guidePathThickness = 0.04,
	bossArenaTopOffset = 0.10,
	bossArenaThickness = 0.04,
	safePadTopOffset = 0.12,
	safePadThickness = 0.04,
	-- Flush with the flat Lego walk plane. The old 0.65/0.95 offsets floated above Smooth Terrain.
	telegraphBaseTopOffset = 0.12,
	telegraphBaseThickness = 0.18,
	telegraphFillTopOffset = 0.18,
	telegraphFillThickness = 0.18,
}

local function isFinite(value: number): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function finiteOr(value: number, fallback: number): number
	if isFinite(value) then
		return value
	end
	return fallback
end

local function rgb(r: number, g: number, b: number): ColorRgb
	return { r = r, g = g, b = b }
end

-- LeafyGrass stands in for 3D grass blades. Decoration stays off so paths stay readable.
-- Lawn/dirt tints keep the reference field's hue: sunlit grass (32, 144, 44), dirt (131, 93, 75).
-- Pavement is the lobby stone because Slate's collision surface wobbles by about 0.7 studs.
EnvironmentRules.LOBBY_FLOOR_PAINT = {
	decorationEnabled = false,
	lawnMaterial = "LeafyGrass",
	stoneMaterial = "Pavement",
	dirtMaterial = "Ground",
	plazaRadius = 75,
	pathWidth = 12,
	dummyPadRadius = 10,
	lawnColor = rgb(37, 166, 51),
	dirtColor = rgb(151, 107, 86),
	stoneColor = rgb(164, 158, 146),
}

local function materials(primary: string, path: string, arena: string, accent: string): BiomeTerrainMaterials
	return {
		primary = primary,
		path = path,
		arena = arena,
		accent = accent,
	}
end

local PRESETS: { [BiomeId]: AtmospherePreset } = {
	Lobby = {
		biomeId = "Lobby",
		clockTime = 14.2,
		brightness = 2.6,
		ambient = rgb(112, 126, 148),
		outdoorAmbient = rgb(138, 154, 174),
		density = 0.24,
		offset = 0.15,
		color = rgb(184, 218, 248),
		decay = rgb(112, 152, 206),
		glare = 0.35,
		haze = 1.6,
		sunRaysIntensity = 0.08,
		sunRaysSpread = 0.85,
		terrainMaterials = materials("LeafyGrass", "Pavement", "Ground", "Rock"),
	},
	ForestCavern = {
		biomeId = "ForestCavern",
		clockTime = 13.5,
		brightness = 2.1,
		ambient = rgb(92, 112, 108),
		outdoorAmbient = rgb(118, 138, 136),
		density = 0.30,
		offset = 0.12,
		color = rgb(152, 198, 206),
		decay = rgb(86, 124, 146),
		glare = 0.25,
		haze = 1.8,
		sunRaysIntensity = 0.06,
		sunRaysSpread = 0.8,
		terrainMaterials = materials("Grass", "Ground", "Limestone", "LeafyGrass"),
	},
	MossyMire = {
		biomeId = "MossyMire",
		clockTime = 16.0,
		brightness = 1.75,
		ambient = rgb(74, 98, 88),
		outdoorAmbient = rgb(96, 122, 110),
		density = 0.36,
		offset = 0.1,
		color = rgb(126, 176, 156),
		decay = rgb(64, 104, 92),
		glare = 0.15,
		haze = 2.1,
		sunRaysIntensity = 0.04,
		sunRaysSpread = 0.7,
		terrainMaterials = materials("LeafyGrass", "Mud", "Limestone", "Rock"),
	},
	SunlitCanyon = {
		biomeId = "SunlitCanyon",
		clockTime = 16.8,
		brightness = 2.3,
		ambient = rgb(122, 104, 84),
		outdoorAmbient = rgb(158, 132, 104),
		density = 0.28,
		offset = 0.15,
		color = rgb(234, 196, 148),
		decay = rgb(168, 118, 76),
		glare = 0.4,
		haze = 1.7,
		sunRaysIntensity = 0.08,
		sunRaysSpread = 0.9,
		terrainMaterials = materials("Sand", "Sandstone", "Pavement", "Rock"),
	},
	VolcanicDepths = {
		biomeId = "VolcanicDepths",
		clockTime = 18.2,
		brightness = 1.6,
		ambient = rgb(110, 68, 56),
		outdoorAmbient = rgb(138, 86, 68),
		density = 0.38,
		offset = 0.08,
		color = rgb(216, 118, 78),
		decay = rgb(128, 48, 36),
		glare = 0.3,
		haze = 2.2,
		sunRaysIntensity = 0.05,
		sunRaysSpread = 0.75,
		terrainMaterials = materials("Basalt", "Asphalt", "CrackedLava", "Rock"),
	},
	FrostAbyss = {
		biomeId = "FrostAbyss",
		clockTime = 20.5,
		brightness = 1.85,
		ambient = rgb(86, 108, 148),
		outdoorAmbient = rgb(112, 142, 188),
		density = 0.34,
		offset = 0.12,
		color = rgb(148, 196, 242),
		decay = rgb(68, 102, 168),
		glare = 0.28,
		haze = 2.0,
		sunRaysIntensity = 0.05,
		sunRaysSpread = 0.8,
		terrainMaterials = materials("Snow", "Ice", "Glacier", "Slate"),
	},
}

local function copyRgb(color: ColorRgb): ColorRgb
	return { r = color.r, g = color.g, b = color.b }
end

local function copyMaterials(source: BiomeTerrainMaterials): BiomeTerrainMaterials
	return {
		primary = source.primary,
		path = source.path,
		arena = source.arena,
		accent = source.accent,
	}
end

local function copyPreset(source: AtmospherePreset): AtmospherePreset
	return {
		biomeId = source.biomeId,
		clockTime = source.clockTime,
		brightness = source.brightness,
		ambient = copyRgb(source.ambient),
		outdoorAmbient = copyRgb(source.outdoorAmbient),
		density = source.density,
		offset = source.offset,
		color = copyRgb(source.color),
		decay = copyRgb(source.decay),
		glare = source.glare,
		haze = source.haze,
		sunRaysIntensity = source.sunRaysIntensity,
		sunRaysSpread = source.sunRaysSpread,
		terrainMaterials = copyMaterials(source.terrainMaterials),
	}
end

function EnvironmentRules.computeSlabCenterY(originY: number, topOffset: number, thickness: number): number
	local safeOriginY = finiteOr(originY, 0)
	local safeTopOffset = finiteOr(topOffset, 0)
	local safeThickness = math.max(0, finiteOr(thickness, 0))
	return safeOriginY + safeTopOffset - safeThickness * 0.5
end

function EnvironmentRules.computeTerrainSlabBox(
	originY: number,
	sizeStuds: number?,
	thicknessStuds: number?
): TerrainSlabBox
	local voxel = EnvironmentRules.TERRAIN_VOXEL_SIZE
	local safeOriginY = finiteOr(originY, 0)
	local safeSize = if sizeStuds ~= nil
		then finiteOr(sizeStuds, EnvironmentRules.DEFAULT_WORLD_SIZE)
		else EnvironmentRules.DEFAULT_WORLD_SIZE
	local safeThickness = if thicknessStuds ~= nil
		then finiteOr(thicknessStuds, EnvironmentRules.TERRAIN_SLAB_THICKNESS)
		else EnvironmentRules.TERRAIN_SLAB_THICKNESS
	local topY = math.floor(safeOriginY / voxel + 0.5) * voxel
	local sizeX = math.max(voxel, math.ceil(safeSize / voxel) * voxel)
	local sizeY = math.max(voxel, math.ceil(safeThickness / voxel) * voxel)
	return {
		topY = topY,
		centerY = topY - sizeY * 0.5,
		sizeX = sizeX,
		sizeY = sizeY,
		sizeZ = sizeX,
	}
end

function EnvironmentRules.computeTerrainFillBox(
	originY: number,
	sizeStuds: number?,
	thicknessStuds: number?
): TerrainSlabBox
	local box = EnvironmentRules.computeTerrainSlabBox(originY, sizeStuds, thicknessStuds)
	local sink = finiteOr(EnvironmentRules.TERRAIN_FILL_SINK, 0)
	return {
		topY = box.topY,
		centerY = box.centerY - sink,
		sizeX = box.sizeX,
		sizeY = box.sizeY,
		sizeZ = box.sizeZ,
	}
end

function EnvironmentRules.resolveTelegraphSurfaceY(floorY: number, raycastHitY: number?): number
	local floor = finiteOr(floorY, 0)
	if raycastHitY == nil or not isFinite(raycastHitY) then
		return floor
	end
	if raycastHitY < floor - 2 or raycastHitY > floor + 6 then
		return floor
	end
	return raycastHitY
end

function EnvironmentRules.flatTerrainCap(surfaceY: number): FlatTerrainCap
	local voxel = EnvironmentRules.TERRAIN_VOXEL_SIZE
	local top = math.floor(finiteOr(surfaceY, 0) / voxel + 0.5) * voxel
	return {
		surfaceY = top,
		solidMinY = top - voxel,
		airMaxY = top + voxel,
	}
end

export type FlatFillLayer = {
	voxelY: number,
	occupancy: number,
}

export type DungeonTerrainKind = "arena" | "path" | "field"

export type DungeonTerrainLayout = {
	dungeonEntrance: { x: number, z: number },
	bossEntrance: { x: number, z: number },
	bossArenaCenter: { x: number, z: number },
	bossArenaRadius: number,
	warpSafeRadius: number,
	bossEntranceSafeRadius: number,
	guidePathStart: { z: number },
	guidePathEnd: { z: number },
}

-- FillBlock of the sunk 8-stud slab. The top voxel stays half full.
-- Occupancy 1 on that voxel lifts the walk surface by about 2 studs.
function EnvironmentRules.flatFillLayers(surfaceY: number): { FlatFillLayer }
	local voxel = EnvironmentRules.TERRAIN_VOXEL_SIZE
	local top = math.floor(finiteOr(surfaceY, 0) / voxel + 0.5) * voxel
	return {
		{ voxelY = top - voxel * 3, occupancy = 0.5 },
		{ voxelY = top - voxel * 2, occupancy = 1 },
		{ voxelY = top - voxel, occupancy = 0.5 },
	}
end

local function inDisc(x: number, z: number, centerX: number, centerZ: number, radius: number): boolean
	if not isFinite(x) or not isFinite(z) or not isFinite(centerX) or not isFinite(centerZ) then
		return false
	end
	if not isFinite(radius) or radius <= 0 then
		return false
	end
	local dx = x - centerX
	local dz = z - centerZ
	return dx * dx + dz * dz <= radius * radius
end

function EnvironmentRules.dungeonTerrainKind(
	x: number,
	z: number,
	layout: DungeonTerrainLayout,
	pathHalfWidth: number?
): DungeonTerrainKind
	if not isFinite(x) or not isFinite(z) or type(layout) ~= "table" then
		return "field"
	end
	local arena = layout.bossArenaCenter
	if arena ~= nil and inDisc(x, z, arena.x, arena.z, layout.bossArenaRadius) then
		return "arena"
	end
	local halfWidth = 6
	if pathHalfWidth ~= nil and isFinite(pathHalfWidth) and pathHalfWidth > 0 then
		halfWidth = pathHalfWidth
	end
	local entrance = layout.dungeonEntrance
	local pathX = if entrance ~= nil and isFinite(entrance.x) then entrance.x else 0
	local startZ = if layout.guidePathStart ~= nil then layout.guidePathStart.z else 0
	local endZ = if layout.guidePathEnd ~= nil then layout.guidePathEnd.z else 0
	if isFinite(startZ) and isFinite(endZ) and math.abs(x - pathX) <= halfWidth then
		local minZ = math.min(startZ, endZ)
		local maxZ = math.max(startZ, endZ)
		if z >= minZ and z <= maxZ then
			return "path"
		end
	end
	if entrance ~= nil and inDisc(x, z, entrance.x, entrance.z, layout.warpSafeRadius) then
		return "path"
	end
	local gate = layout.bossEntrance
	if gate ~= nil and inDisc(x, z, gate.x, gate.z, layout.bossEntranceSafeRadius) then
		return "path"
	end
	return "field"
end

function EnvironmentRules.voxelOverlapsDisc(
	minX: number,
	minZ: number,
	centerX: number,
	centerZ: number,
	radius: number
): boolean
	if
		not isFinite(minX)
		or not isFinite(minZ)
		or not isFinite(centerX)
		or not isFinite(centerZ)
		or not isFinite(radius)
	then
		return false
	end
	if radius <= 0 then
		return false
	end
	local voxel = EnvironmentRules.TERRAIN_VOXEL_SIZE
	local dx = minX + voxel * 0.5 - centerX
	local dz = minZ + voxel * 0.5 - centerZ
	local reach = radius + voxel * 0.5
	return dx * dx + dz * dz <= reach * reach
end

function EnvironmentRules.hasAuthoredTerrainFloor(solidSampleCount: number, totalSampleCount: number): boolean
	if not isFinite(solidSampleCount) or not isFinite(totalSampleCount) then
		return false
	end
	if totalSampleCount <= 0 or solidSampleCount <= 0 then
		return false
	end
	return solidSampleCount >= math.ceil(totalSampleCount * 0.6)
end

function EnvironmentRules.resolveBiomeId(activeFloor: number?): BiomeId
	if type(activeFloor) ~= "number" or not isFinite(activeFloor) or activeFloor <= 0 then
		return "Lobby"
	end
	if activeFloor <= 3 then
		return "ForestCavern"
	end
	if activeFloor <= 6 then
		return "MossyMire"
	end
	if activeFloor <= 9 then
		return "SunlitCanyon"
	end
	if activeFloor <= 12 then
		return "VolcanicDepths"
	end
	return "FrostAbyss"
end

function EnvironmentRules.getLobbyFloorPaint(): LobbyFloorPaint
	local source = EnvironmentRules.LOBBY_FLOOR_PAINT
	return {
		decorationEnabled = source.decorationEnabled,
		lawnMaterial = source.lawnMaterial,
		stoneMaterial = source.stoneMaterial,
		dirtMaterial = source.dirtMaterial,
		plazaRadius = source.plazaRadius,
		pathWidth = source.pathWidth,
		dummyPadRadius = source.dummyPadRadius,
		lawnColor = copyRgb(source.lawnColor),
		dirtColor = copyRgb(source.dirtColor),
		stoneColor = copyRgb(source.stoneColor),
	}
end

function EnvironmentRules.lobbyPenYardSize(penInnerHalfSize: number?, plotSideLength: number?): number
	if penInnerHalfSize ~= nil and isFinite(penInnerHalfSize) and penInnerHalfSize > 0 then
		return penInnerHalfSize * 2
	end
	if plotSideLength ~= nil and isFinite(plotSideLength) and plotSideLength > 0 then
		return math.max(8, plotSideLength - 6)
	end
	return 38
end

local function lobbyYardSpan(innerHalf: number?, plotSpan: number?): number
	if innerHalf ~= nil and isFinite(innerHalf) and innerHalf > 0 then
		return innerHalf * 2
	end
	if plotSpan ~= nil and isFinite(plotSpan) and plotSpan > 0 then
		return math.max(8, plotSpan - 6)
	end
	return 38
end

function EnvironmentRules.lobbyPenYardDimensions(
	innerHalfWidth: number?,
	innerHalfDepth: number?,
	plotWidth: number?,
	plotDepth: number?
): (number, number)
	return lobbyYardSpan(innerHalfWidth, plotWidth), lobbyYardSpan(innerHalfDepth, plotDepth)
end

function EnvironmentRules.borderMaterial(activeFloor: number?): string
	local biomeId = EnvironmentRules.resolveBiomeId(activeFloor)
	if biomeId == "ForestCavern" or biomeId == "MossyMire" then
		return "Grass"
	end
	return "Rock"
end

function EnvironmentRules.getAtmospherePreset(activeFloor: number?): AtmospherePreset
	local biomeId = EnvironmentRules.resolveBiomeId(activeFloor)
	return copyPreset(PRESETS[biomeId])
end

return EnvironmentRules
