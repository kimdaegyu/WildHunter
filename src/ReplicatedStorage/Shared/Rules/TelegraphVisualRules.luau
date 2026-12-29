--!strict
-- Pure boss-telegraph visual state: fill ramp, peak pulse, lock snap, rim curtain budget, biome backing,
-- Layer 4 impact, boss element themes, and ForceField MeshPart scale math.
-- Zero Roblox engine globals so Lune can verify countdown and contrast contracts.

local loadModule = require :: any
local EnvironmentRules = if script
	then require((script.Parent :: any).EnvironmentRules)
	else loadModule("./EnvironmentRules")

local TelegraphVisualRules = {}

export type FillVisualState = {
	fillTransparency: number,
	footprintTransparency: number,
	leadingEdgeWidth: number,
	leadingEdgeTransparency: number,
	peakPulseAlpha: number,
	lockSnapScale: number,
	lockFlashAlpha: number,
}

export type VerticalCurtainSpec = {
	enabled: boolean,
	heightStuds: number,
	baseTransparency: number,
	textureSpeed: number,
	segments: number,
}

export type BiomeBackingSpec = {
	backingTransparency: number,
	backingWidthMult: number,
	footprintContrastBoost: number,
}

export type BurstImpactSpec = {
	shockwaveDiameterStuds: number,
	shockwaveDurationSec: number,
	pillarHeightStuds: number,
	pillarRadiusStuds: number,
	sparkCount: number,
	pointLightRange: number,
	pointLightBrightness: number,
	pointLightDurationSec: number,
	aftermathDurationSec: number,
	aftermathDiameterStuds: number,
	maxConcurrentAftermaths: number,
}

export type JumpWaveWallSpec = {
	wallHeightStuds: number,
	crestThicknessStuds: number,
	textureScrollSpeed: number,
	wallSegments: number,
	showWallBeam: boolean,
}

export type ColorRgb = { r: number, g: number, b: number }

export type BossElementTheme = "Physical" | "Venom" | "Earth" | "Fire" | "Frost"

export type ElementThemeSpec = {
	theme: BossElementTheme,
	aftermathDecalKey: "DecalCrack" | "DecalVenom" | "DecalScorch" | "DecalFrost",
	burstAccentRgb: ColorRgb, -- spark/ember/shard secondary tint
	residualRgb: ColorRgb, -- bubbling residual zone particle tint
	forceFieldTextureKey: "FillGridNoise" | "DiscRadial" | "DonutRing",
}

export type ConeMeshTransformSpec = {
	scaleX: number, -- chord half-width matching sin(halfRad) for canonical 45-deg mesh
	scaleZ: number, -- radius scale
	forwardOffset: number, -- distance from apex to bounding-box center along cone forward axis
	useMesh: boolean, -- true only when halfAngleDeg matches canonical 45-deg sector within +/-2 deg
}

export type MeshScaleSpec = {
	sizeX: number,
	sizeY: number,
	sizeZ: number,
}

export type GroundChevronLocalBasis = {
	axisX: number,
	axisY: number,
	axisZ: number,
	secondaryAxisX: number,
	secondaryAxisY: number,
	secondaryAxisZ: number,
	normalX: number,
	normalY: number,
	normalZ: number,
}

local FILL_START = 0.68
local FILL_RANGE = 0.44
local FILL_EXPONENT = 0.85
local FOOTPRINT_BASE = 0.54
local LEADING_WIDTH_MIN = 0.12
local LEADING_WIDTH_MAX = 0.22
local LEADING_T_MAX = 0.20
local LEADING_T_MIN = 0.05
local PEAK_WINDOW_SEC = 0.25
local LOCK_SNAP_SEC = 0.12
local CURTAIN_SEGMENTS_PC = 36
local CURTAIN_SEGMENTS_MOBILE = 24
local DEFAULT_FOOTPRINT_RADIUS = 8
local DEFAULT_WAVE_HEIGHT = 4.0
local SHOCKWAVE_DIAMETER_MIN = 8
local SHOCKWAVE_DIAMETER_MAX = 64
local AFTERMATH_DIAMETER_MIN = 8
local AFTERMATH_DIAMETER_MAX = 48
local PILLAR_HEIGHT_MIN = 18
local PILLAR_HEIGHT_MAX = 28
local PILLAR_RADIUS_MIN = 2.5
local PILLAR_RADIUS_MAX = 10
local SPARK_COUNT_MAX = 20
local SPARK_COUNT_REDUCED_MAX = 4
local POINT_LIGHT_RANGE_MIN = 20
local POINT_LIGHT_RANGE_MAX = 36
local POINT_LIGHT_BRIGHTNESS_MIN = 2.2
local POINT_LIGHT_BRIGHTNESS_MAX = 3.6
local POINT_LIGHT_DURATION_SEC = 0.18
local AFTERMATH_DURATION_SEC = 1.5
local AFTERMATH_HOLD_RATIO = 0.35
local AFTERMATH_CAP_MOBILE = 8
local AFTERMATH_CAP_PC = 12
local JUMP_WALL_HEIGHT_MIN = 2.4
local JUMP_WALL_HEIGHT_MAX = 3.8
local JUMP_WALL_HEIGHT_SCALE = 0.78
local JUMP_CREST_THICKNESS = 0.32
local JUMP_TEXTURE_SCROLL = 2.8
local JUMP_WALL_SEGMENTS_PC = 36
local JUMP_WALL_SEGMENTS_MOBILE = 24
local FLAT_MESH_HEIGHT = 0.06
local SHOCKWAVE_MESH_CANONICAL_DIAMETER = 2
local SHOCKWAVE_MESH_CANONICAL_HEIGHT = 0.65
local SHOCKWAVE_EXPAND_START = 0.2
local DONUT_RATIO_MIN = 0.47
local DONUT_RATIO_MAX = 0.53
local CONE_HALF_ANGLE_MIN = 43
local CONE_HALF_ANGLE_MAX = 47
local DEFAULT_MESH_RADIUS = 0.05

local DEFAULT_BACKING: BiomeBackingSpec = {
	backingTransparency = 0.54,
	backingWidthMult = 1.0,
	footprintContrastBoost = 0,
}

local BACKING_BY_BIOME: { [string]: BiomeBackingSpec } = {
	FrostAbyss = {
		backingTransparency = 0.36,
		backingWidthMult = 1.20,
		footprintContrastBoost = 0.08,
	},
	VolcanicDepths = {
		backingTransparency = 0.38,
		backingWidthMult = 1.20,
		footprintContrastBoost = 0.05,
	},
	SunlitCanyon = {
		backingTransparency = 0.46,
		backingWidthMult = 1.08,
		footprintContrastBoost = 0.03,
	},
}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

local function clamp01(value: number): number
	if not isFinite(value) then
		return 0
	end
	return math.clamp(value, 0, 1)
end

local function copyBacking(spec: BiomeBackingSpec): BiomeBackingSpec
	return {
		backingTransparency = spec.backingTransparency,
		backingWidthMult = spec.backingWidthMult,
		footprintContrastBoost = spec.footprintContrastBoost,
	}
end

local function rgb(r: number, g: number, b: number): ColorRgb
	return { r = r, g = g, b = b }
end

local function copyRgb(color: ColorRgb): ColorRgb
	return { r = color.r, g = color.g, b = color.b }
end

local function copyThemeSpec(spec: ElementThemeSpec): ElementThemeSpec
	return {
		theme = spec.theme,
		aftermathDecalKey = spec.aftermathDecalKey,
		burstAccentRgb = copyRgb(spec.burstAccentRgb),
		residualRgb = copyRgb(spec.residualRgb),
		forceFieldTextureKey = spec.forceFieldTextureKey,
	}
end

local THEME_SPECS: { [BossElementTheme]: ElementThemeSpec } = {
	Physical = {
		theme = "Physical",
		aftermathDecalKey = "DecalCrack",
		burstAccentRgb = rgb(255, 224, 150),
		residualRgb = rgb(255, 224, 150),
		forceFieldTextureKey = "FillGridNoise",
	},
	Venom = {
		theme = "Venom",
		aftermathDecalKey = "DecalVenom",
		burstAccentRgb = rgb(132, 240, 96),
		residualRgb = rgb(132, 240, 96),
		forceFieldTextureKey = "DiscRadial",
	},
	Earth = {
		theme = "Earth",
		aftermathDecalKey = "DecalCrack",
		burstAccentRgb = rgb(251, 191, 72),
		residualRgb = rgb(251, 191, 72),
		forceFieldTextureKey = "FillGridNoise",
	},
	Fire = {
		theme = "Fire",
		aftermathDecalKey = "DecalScorch",
		burstAccentRgb = rgb(255, 118, 42),
		residualRgb = rgb(255, 118, 42),
		forceFieldTextureKey = "FillGridNoise",
	},
	Frost = {
		theme = "Frost",
		aftermathDecalKey = "DecalFrost",
		burstAccentRgb = rgb(165, 243, 252),
		residualRgb = rgb(165, 243, 252),
		forceFieldTextureKey = "DiscRadial",
	},
}

local PATTERN_THEME_OVERRIDES: { [string]: BossElementTheme } = {
	P042 = "Venom",
	P051 = "Venom",
	P022 = "Frost",
	P025 = "Frost",
}

local BIOME_THEME: { [string]: BossElementTheme } = {
	ForestCavern = "Physical",
	Lobby = "Physical",
	MossyMire = "Venom",
	SunlitCanyon = "Earth",
	VolcanicDepths = "Fire",
	FrostAbyss = "Frost",
}

local function resolveMeshRadius(radiusStuds: number): number
	if not isFinite(radiusStuds) or radiusStuds <= 0 then
		return DEFAULT_MESH_RADIUS
	end
	return radiusStuds
end

function TelegraphVisualRules.computeFillVisualState(
	progress: number,
	isLocked: boolean,
	timeToHitSec: number,
	timeSinceLockSec: number?,
	reducedVfx: boolean?
): FillVisualState
	local clamped = clamp01(progress)
	local fillTransparency = FILL_START - FILL_RANGE * (clamped ^ FILL_EXPONENT)
	local leadingEdgeWidth = LEADING_WIDTH_MIN + (LEADING_WIDTH_MAX - LEADING_WIDTH_MIN) * clamped
	local leadingEdgeTransparency = LEADING_T_MAX - (LEADING_T_MAX - LEADING_T_MIN) * clamped
	if isLocked == true then
		leadingEdgeTransparency = math.max(LEADING_T_MIN, leadingEdgeTransparency - 0.02)
	end

	local peakPulseAlpha = 0
	if reducedVfx ~= true and isFinite(timeToHitSec) and timeToHitSec > 0 and timeToHitSec <= PEAK_WINDOW_SEC then
		peakPulseAlpha = 0.5 + 0.5 * math.sin((PEAK_WINDOW_SEC - timeToHitSec) * math.pi * 16)
	end

	local lockSnapScale = 1
	local lockFlashAlpha = 0
	if
		isFinite(timeSinceLockSec)
		and (timeSinceLockSec :: number) >= 0
		and (timeSinceLockSec :: number) < LOCK_SNAP_SEC
	then
		local u = 1 - (timeSinceLockSec :: number) / LOCK_SNAP_SEC
		lockSnapScale = 1 + 0.06 * u
		lockFlashAlpha = u
	end

	return {
		fillTransparency = fillTransparency,
		footprintTransparency = FOOTPRINT_BASE,
		leadingEdgeWidth = leadingEdgeWidth,
		leadingEdgeTransparency = leadingEdgeTransparency,
		peakPulseAlpha = peakPulseAlpha,
		lockSnapScale = lockSnapScale,
		lockFlashAlpha = lockFlashAlpha,
	}
end

function TelegraphVisualRules.computeVerticalCurtainSpec(
	defenseTag: string,
	isLocked: boolean,
	reducedVfx: boolean?,
	isMobile: boolean?
): VerticalCurtainSpec
	local tall = defenseTag == "SafeArea" or defenseTag == "Jump"
	local heightStuds = if isLocked ~= true then 0.75 elseif tall then 1.20 else 0.95
	return {
		enabled = reducedVfx ~= true,
		heightStuds = heightStuds,
		baseTransparency = if isLocked == true then 0.28 else 0.48,
		textureSpeed = if tall then 2.6 else 1.8,
		segments = if isMobile == true then CURTAIN_SEGMENTS_MOBILE else CURTAIN_SEGMENTS_PC,
	}
end

function TelegraphVisualRules.resolveBiomeBackingSpec(activeFloor: number?): BiomeBackingSpec
	local biomeId = EnvironmentRules.resolveBiomeId(activeFloor)
	local preset = BACKING_BY_BIOME[biomeId]
	if preset ~= nil then
		return copyBacking(preset)
	end
	return copyBacking(DEFAULT_BACKING)
end

local function resolveFootprintRadius(footprintRadiusStuds: number): number
	if not isFinite(footprintRadiusStuds) or footprintRadiusStuds <= 0 then
		return DEFAULT_FOOTPRINT_RADIUS
	end
	return footprintRadiusStuds
end

local function isSafeOrGimmick(defenseTag: string): boolean
	return defenseTag == "SafeArea" or defenseTag == "Gimmick"
end

function TelegraphVisualRules.resolveBurstImpactSpec(
	footprintRadiusStuds: number,
	defenseTag: string,
	isHeavy: boolean,
	reducedVfx: boolean?,
	isMobile: boolean?
): BurstImpactSpec
	local radius = resolveFootprintRadius(footprintRadiusStuds)
	local reduced = reducedVfx == true
	local mobile = isMobile == true
	local safe = isSafeOrGimmick(defenseTag)
	local heavy = isHeavy == true and not safe
	local diameter = math.clamp(radius * 2, SHOCKWAVE_DIAMETER_MIN, SHOCKWAVE_DIAMETER_MAX)
	local pillarT = math.clamp((radius - DEFAULT_FOOTPRINT_RADIUS) / 24, 0, 1)
	local sparkCount = if heavy then SPARK_COUNT_MAX else 14
	if mobile then
		sparkCount = math.floor(sparkCount * 0.6)
	end
	if reduced then
		sparkCount = math.min(SPARK_COUNT_REDUCED_MAX, sparkCount)
	end
	sparkCount = math.clamp(sparkCount, 0, SPARK_COUNT_MAX)

	local pillarHeight = 0
	if heavy and not reduced then
		pillarHeight = PILLAR_HEIGHT_MIN + (PILLAR_HEIGHT_MAX - PILLAR_HEIGHT_MIN) * pillarT
	end

	local pointLightRange = 0
	local pointLightBrightness = 0
	if not reduced then
		pointLightRange = math.clamp(POINT_LIGHT_RANGE_MIN + radius * 0.5, POINT_LIGHT_RANGE_MIN, POINT_LIGHT_RANGE_MAX)
		local brightness = if heavy then 3.4 else 2.4
		pointLightBrightness = math.clamp(brightness, POINT_LIGHT_BRIGHTNESS_MIN, POINT_LIGHT_BRIGHTNESS_MAX)
	end

	return {
		shockwaveDiameterStuds = diameter,
		shockwaveDurationSec = if heavy then 0.45 else 0.34,
		pillarHeightStuds = pillarHeight,
		pillarRadiusStuds = math.clamp(radius * 0.3, PILLAR_RADIUS_MIN, PILLAR_RADIUS_MAX),
		sparkCount = sparkCount,
		pointLightRange = pointLightRange,
		pointLightBrightness = pointLightBrightness,
		pointLightDurationSec = POINT_LIGHT_DURATION_SEC,
		aftermathDurationSec = if reduced or safe then 0 else AFTERMATH_DURATION_SEC,
		aftermathDiameterStuds = math.clamp(radius * 2, AFTERMATH_DIAMETER_MIN, AFTERMATH_DIAMETER_MAX),
		maxConcurrentAftermaths = if mobile then AFTERMATH_CAP_MOBILE else AFTERMATH_CAP_PC,
	}
end

function TelegraphVisualRules.computeJumpWaveWallSpec(
	waveHeightStuds: number?,
	reducedVfx: boolean?,
	isMobile: boolean?
): JumpWaveWallSpec
	local waveHeight = DEFAULT_WAVE_HEIGHT
	if isFinite(waveHeightStuds) and (waveHeightStuds :: number) > 0 then
		waveHeight = waveHeightStuds :: number
	end
	return {
		wallHeightStuds = math.clamp(waveHeight * JUMP_WALL_HEIGHT_SCALE, JUMP_WALL_HEIGHT_MIN, JUMP_WALL_HEIGHT_MAX),
		crestThicknessStuds = JUMP_CREST_THICKNESS,
		textureScrollSpeed = JUMP_TEXTURE_SCROLL,
		wallSegments = if isMobile == true then JUMP_WALL_SEGMENTS_MOBILE else JUMP_WALL_SEGMENTS_PC,
		showWallBeam = reducedVfx ~= true,
	}
end

function TelegraphVisualRules.computeAftermathAlpha(ageSec: number, durationSec: number): number
	if not isFinite(durationSec) or durationSec <= 0 then
		return 0
	end
	if not isFinite(ageSec) or ageSec <= 0 then
		return 1
	end
	if ageSec >= durationSec then
		return 0
	end
	local holdSec = durationSec * AFTERMATH_HOLD_RATIO
	if ageSec <= holdSec then
		return 1
	end
	local fadeSpan = durationSec - holdSec
	if fadeSpan <= 0 then
		return 0
	end
	local u = math.clamp((ageSec - holdSec) / fadeSpan, 0, 1)
	-- QuadOut ease on the fade progress, then invert so visibility falls 1 -> 0.
	local eased = 1 - (1 - u) * (1 - u)
	return 1 - eased
end

function TelegraphVisualRules.resolveBossElementTheme(activeFloor: number?, patternCode: string?): BossElementTheme
	if type(patternCode) == "string" then
		local override = PATTERN_THEME_OVERRIDES[patternCode]
		if override ~= nil then
			return override
		end
	end
	local biomeId = EnvironmentRules.resolveBiomeId(activeFloor)
	local theme = BIOME_THEME[biomeId]
	if theme ~= nil then
		return theme
	end
	return "Physical"
end

function TelegraphVisualRules.resolveElementThemeSpec(activeFloor: number?, patternCode: string?): ElementThemeSpec
	local theme = TelegraphVisualRules.resolveBossElementTheme(activeFloor, patternCode)
	return copyThemeSpec(THEME_SPECS[theme])
end

function TelegraphVisualRules.computeConeMeshTransform(radiusStuds: number, halfAngleDeg: number): ConeMeshTransformSpec
	local radiusOk = isFinite(radiusStuds) and radiusStuds > 0
	local angleOk = isFinite(halfAngleDeg) and halfAngleDeg > 0 and halfAngleDeg < 180
	local useMesh = radiusOk and angleOk and halfAngleDeg >= CONE_HALF_ANGLE_MIN and halfAngleDeg <= CONE_HALF_ANGLE_MAX
	if not radiusOk or not angleOk then
		return {
			scaleX = 0,
			scaleZ = 0,
			forwardOffset = 0,
			useMesh = false,
		}
	end
	return {
		scaleX = radiusStuds * math.sin(math.rad(halfAngleDeg)),
		scaleZ = radiusStuds,
		forwardOffset = radiusStuds * 0.5,
		useMesh = useMesh,
	}
end

function TelegraphVisualRules.computeFlatMeshScale(radiusStuds: number): MeshScaleSpec
	local radius = resolveMeshRadius(radiusStuds)
	return {
		sizeX = radius * 2,
		sizeY = FLAT_MESH_HEIGHT,
		sizeZ = radius * 2,
	}
end

function TelegraphVisualRules.canUseDonutMesh(innerRadius: number, outerRadius: number): boolean
	if not isFinite(innerRadius) or not isFinite(outerRadius) or outerRadius <= 0 or innerRadius < 0 then
		return false
	end
	if innerRadius >= outerRadius then
		return false
	end
	local ratio = innerRadius / outerRadius
	return ratio >= DONUT_RATIO_MIN and ratio <= DONUT_RATIO_MAX
end

function TelegraphVisualRules.computeShockwaveRingMeshScale(diameterStuds: number, expandAlpha: number): MeshScaleSpec
	local diameter = if isFinite(diameterStuds) and diameterStuds > 0 then diameterStuds else 8
	local alpha = clamp01(expandAlpha)
	local current = diameter * (SHOCKWAVE_EXPAND_START + (1 - SHOCKWAVE_EXPAND_START) * alpha)
	local height = SHOCKWAVE_MESH_CANONICAL_HEIGHT * (current / SHOCKWAVE_MESH_CANONICAL_DIAMETER)
	return {
		sizeX = current,
		sizeY = height,
		sizeZ = current,
	}
end

-- Local attachment basis for a horizontal ground Beam (FaceCamera = false) whose carrier
-- faces the charge direction along local -Z. Width expands along SecondaryAxis (local -X,
-- flat on the ground) so Axis x SecondaryAxis = (0, +1, 0) points skyward instead of standing vertically.
function TelegraphVisualRules.computeGroundChevronLocalBasis(): GroundChevronLocalBasis
	return {
		axisX = 0,
		axisY = 0,
		axisZ = -1,
		secondaryAxisX = -1,
		secondaryAxisY = 0,
		secondaryAxisZ = 0,
		normalX = 0,
		normalY = 1,
		normalZ = 0,
	}
end

return TelegraphVisualRules
