--!strict
-- Pure floor-layer elevations and per-biome atmosphere presets.
-- Zero Roblox engine globals so Lune can verify telegraph contracts and biome routing.

local EnvironmentRules = {}

export type BiomeId = "Lobby" | "ForestCavern" | "MossyMire" | "SunlitCanyon" | "VolcanicDepths" | "FrostAbyss"

export type ColorRgb = { r: number, g: number, b: number }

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
}

EnvironmentRules.DEFAULT_WORLD_SIZE = 500

EnvironmentRules.LOBBY_FLOOR_LAYERS = {
	plazaTopOffset = -0.04,
	plazaThickness = 1.0,
	plotGroundTopOffset = 0.0,
	plotGroundThickness = 1.0,
}

EnvironmentRules.DUNGEON_FLOOR_LAYERS = {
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
	},
	VolcanicDepths = {
		biomeId = "VolcanicDepths",
		clockTime = 12,
		brightness = 2.5,
		ambient = rgb(138, 117, 112),
		outdoorAmbient = rgb(166, 141, 129),
		density = 0.25,
		offset = 0.12,
		color = rgb(232, 179, 145),
		decay = rgb(155, 88, 65),
		glare = 0.12,
		haze = 1.35,
		sunRaysIntensity = 0.05,
		sunRaysSpread = 0.75,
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
	},
}

local function copyRgb(color: ColorRgb): ColorRgb
	return { r = color.r, g = color.g, b = color.b }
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
	}
end

function EnvironmentRules.computeSlabCenterY(originY: number, topOffset: number, thickness: number): number
	local safeOriginY = finiteOr(originY, 0)
	local safeTopOffset = finiteOr(topOffset, 0)
	local safeThickness = math.max(0, finiteOr(thickness, 0))
	return safeOriginY + safeTopOffset - safeThickness * 0.5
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

function EnvironmentRules.resolveLightingTier(activeFloor: number?): number
	if activeFloor == nil or not isFinite(activeFloor) or activeFloor <= 0 then
		return 1
	end
	local f = math.floor(activeFloor)
	return ((f - 1) % 3) + 1
end

function EnvironmentRules.applyLightingTier(preset: AtmospherePreset, lightingTier: number?): AtmospherePreset
	local result = copyPreset(preset)
	local tier = math.clamp(math.floor(finiteOr(lightingTier or 1, 1)), 1, 3)
	if tier == 2 then
		result.clockTime = math.clamp(preset.clockTime + 1.1, 6, 22)
		result.brightness = math.max(0.8, preset.brightness * 0.92)
		result.density = math.clamp(preset.density + 0.04, 0, 0.75)
		result.haze = math.clamp(preset.haze + 0.2, 0, 4)
	elseif tier == 3 then
		result.clockTime = math.clamp(preset.clockTime + 2, 6, 22)
		result.brightness = math.max(0.7, preset.brightness * 0.84)
		result.density = math.clamp(preset.density + 0.08, 0, 0.75)
		result.haze = math.clamp(preset.haze + 0.4, 0, 4)
		result.glare = math.clamp(preset.glare + 0.1, 0, 1)
	end
	-- Keep the volcanic floor in daylight, including the deepest lighting tier.
	if preset.biomeId == "VolcanicDepths" then
		result.clockTime = preset.clockTime
	elseif preset.biomeId == "MossyMire" or preset.biomeId == "SunlitCanyon" then
		-- Late tiers were pushing daylight biomes past sunset.
		result.clockTime = math.min(result.clockTime, 16.8)
	end
	return result
end

function EnvironmentRules.getAtmospherePreset(activeFloor: number?): AtmospherePreset
	local biomeId = EnvironmentRules.resolveBiomeId(activeFloor)
	return copyPreset(PRESETS[biomeId])
end

export type ArenaFloorPalette = {
	floorColor: ColorRgb,
	accentColor: ColorRgb,
	material: string,
	isOverride: boolean,
}

local function arenaPalette(floorColor: ColorRgb, accentColor: ColorRgb, material: string, isOverride: boolean)
	return { floorColor = floorColor, accentColor = accentColor, material = material, isOverride = isOverride }
end

-- Biome defaults mirror the arena plate colors authored in DungeonDataSheet.
local ARENA_BY_BIOME: { [BiomeId]: ArenaFloorPalette } = {
	Lobby = arenaPalette(rgb(199, 155, 104), rgb(169, 180, 194), "Limestone", false),
	ForestCavern = arenaPalette(rgb(199, 155, 104), rgb(169, 180, 194), "Sandstone", false),
	MossyMire = arenaPalette(rgb(143, 122, 84), rgb(132, 148, 140), "Slate", false),
	SunlitCanyon = arenaPalette(rgb(184, 122, 75), rgb(181, 152, 118), "Sandstone", false),
	VolcanicDepths = arenaPalette(rgb(110, 88, 82), rgb(92, 84, 94), "Basalt", false),
	FrostAbyss = arenaPalette(rgb(158, 194, 224), rgb(178, 198, 219), "Glacier", false),
}

local ARENA_OVERRIDES: { [number]: ArenaFloorPalette } = {
	-- B8 Sunstripe Temple: muted golden sandstone, kept duller than the amber melee telegraphs.
	[8] = arenaPalette(rgb(154, 136, 78), rgb(214, 172, 72), "Limestone", true),
}

function EnvironmentRules.resolveArenaFloorPalette(activeFloor: number?): ArenaFloorPalette
	local override = if activeFloor ~= nil and isFinite(activeFloor) then ARENA_OVERRIDES[activeFloor] else nil
	local source = override or ARENA_BY_BIOME[EnvironmentRules.resolveBiomeId(activeFloor)]
	return arenaPalette(copyRgb(source.floorColor), copyRgb(source.accentColor), source.material, source.isOverride)
end

return EnvironmentRules
