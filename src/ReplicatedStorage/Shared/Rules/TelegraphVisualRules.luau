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

export type TelegraphVisualMode =
	"LimbFlashOnly"
	| "GroundFillTelegraph"
	| "ChargeFissure"
	| "LandingShadow"
	| "WaveWall3D"
	| "FissurePillar"
	| "BreathStream3D"
	| "ResidualPool3D"
	| "DonutFissureBurst"
	| "FrostWall3D"
	| "SafeObject3D"
local modes: { [string]: TelegraphVisualMode } = {
	N01 = "GroundFillTelegraph",
	N02 = "GroundFillTelegraph",
	N03 = "GroundFillTelegraph",
	N04 = "GroundFillTelegraph",
	N05 = "GroundFillTelegraph",
	N08 = "GroundFillTelegraph",
	BasicAttack = "GroundFillTelegraph",
	P065 = "GroundFillTelegraph",
	N06 = "ChargeFissure",
	P002 = "ChargeFissure",
	P044 = "ChargeFissure",
	P044_Hyper = "ChargeFissure",
	P002_Magma = "ChargeFissure",
	N07 = "LandingShadow",
	P006 = "LandingShadow",
	P066_LeapSlam = "LandingShadow",
	P032 = "ChargeFissure",
	P062 = "LandingShadow",
	N09 = "WaveWall3D",
	P010 = "WaveWall3D",
	P047 = "WaveWall3D",
	G03_SquatWave = "WaveWall3D",
	G03_Finisher = "WaveWall3D",
	P015 = "FissurePillar",
	N10 = "BreathStream3D",
	P023 = "BreathStream3D",
	P035 = "BreathStream3D",
	P038 = "BreathStream3D",
	P042 = "ResidualPool3D",
	P059 = "DonutFissureBurst",
	P025 = "FrostWall3D",
	P056 = "SafeObject3D",
	P014 = "SafeObject3D",
	P058 = "SafeObject3D",
	P054 = "SafeObject3D",
	P034 = "SafeObject3D",
	P022 = "SafeObject3D",
	P028 = "SafeObject3D",
	P031 = "SafeObject3D",
	P051 = "SafeObject3D",
	P061 = "SafeObject3D",
}
function TelegraphVisualRules.resolveTelegraphVisualMode(patternCode: string, shape: string?): TelegraphVisualMode
	if (patternCode == "P006" or patternCode == "P035") and (shape == "ExpandingJumpRing" or shape == "Wave") then
		return "WaveWall3D"
	end
	if patternCode == "P002_Magma" and (shape == "Circle" or shape == "Pool") then
		return "ResidualPool3D"
	end
	if patternCode == "P014" and (shape == "Cone" or shape == "Line" or shape == "Breath") then
		return "BreathStream3D"
	end
	return modes[patternCode] or "LimbFlashOnly"
end

export type TelegraphThreatTier = "NormalMelee" | "HeavyDanger" | "JumpRing" | "SafeZone"

export type ThreatPaletteSpec = {
	tier: TelegraphThreatTier,
	fillRgb: ColorRgb,
	rimRgb: ColorRgb,
	lockFlashRgb: ColorRgb,
}

export type LeapSlamTelegraphSpec = {
	outerRadiusStuds: number,
	fillRadiusStuds: number,
	fillTransparency: number,
	rimThicknessStuds: number,
	isLockFlash: boolean,
}

export type JumpRingPreLaunchSpec = {
	isWindup: boolean,
	convergingRadiusStuds: number,
	ringTransparency: number,
	pulseAlpha: number,
	smoothSegmentCount: number,
	gapFillOverlap: number,
}

export type BossHighlightKind = "HitFlash" | "StatusTint" | "DamageReduction" | "Afterimage"

export type BossHighlightSpec = {
	fillTransparency: number,
	outlineTransparency: number,
	durationSec: number,
}

local THREAT_COLORS: { [string]: ColorRgb } = {
	NormalMelee = rgb(251, 168, 36),
	HeavyDanger = rgb(239, 48, 48),
	JumpRing = rgb(56, 210, 255),
	SafeZone = rgb(52, 211, 153),
}

local THREAT_TIERS: { [string]: TelegraphThreatTier } = {
	N01 = "NormalMelee",
	N04 = "NormalMelee",
	BasicAttack = "NormalMelee",
	P065 = "NormalMelee",
	N09 = "JumpRing",
	P010 = "JumpRing",
	P047 = "JumpRing",
}

-- `shape` lets multi-form patterns (P006, P035) color only their ring stages as JumpRing.
function TelegraphVisualRules.resolveThreatPalette(
	patternCode: string,
	isSafeArea: boolean?,
	shape: string?
): ThreatPaletteSpec
	local tier: TelegraphThreatTier = "HeavyDanger"
	if isSafeArea == true then
		tier = "SafeZone"
	elseif type(patternCode) == "string" then
		local known = THREAT_TIERS[patternCode]
		if known ~= nil then
			tier = known
		elseif TelegraphVisualRules.resolveTelegraphVisualMode(patternCode, shape) == "WaveWall3D" then
			tier = "JumpRing"
		else
			local base, suffix = string.match(patternCode, "^(P%d+)[_:%-](.+)$")
			if
				(base == "P006" or base == "P035")
				and suffix ~= nil
				and (
					string.find(string.lower(suffix), "ring", 1, true) ~= nil
					or string.find(string.lower(suffix), "wave", 1, true) ~= nil
				)
			then
				tier = "JumpRing"
			end
		end
	end
	local threat = THREAT_COLORS[tier]
	return {
		tier = tier,
		fillRgb = copyRgb(threat),
		rimRgb = copyRgb(threat),
		lockFlashRgb = rgb(255, 255, 255),
	}
end

local LEAP_LOCK_FLASH_SEC = 0.25
local LEAP_FILL_START = 0.62
local LEAP_FILL_END = 0.32
local MAX_TELEGRAPH_RADIUS = 500

TelegraphVisualRules.LEAP_LOCK_FLASH_SEC = LEAP_LOCK_FLASH_SEC

local function boundedRadius(value: any, fallback: number): number
	if not isFinite(value) or value <= 0 then
		return fallback
	end
	return math.min(value, MAX_TELEGRAPH_RADIUS)
end

-- Exact-radius rim with a fill that grows to meet it. The rim flashes white for the final 0.25s.
function TelegraphVisualRules.computeLeapSlamTelegraphSpec(
	radiusStuds: number,
	progress: number,
	timeToHitSec: number
): LeapSlamTelegraphSpec
	local radius = boundedRadius(radiusStuds, DEFAULT_FOOTPRINT_RADIUS)
	local t = clamp01(progress)
	local isLockFlash = isFinite(timeToHitSec) and timeToHitSec > 0 and timeToHitSec <= LEAP_LOCK_FLASH_SEC
	local thickness = math.clamp(radius * 0.04, 0.35, 0.9)
	return {
		outerRadiusStuds = radius,
		fillRadiusStuds = radius * t,
		fillTransparency = LEAP_FILL_START + (LEAP_FILL_END - LEAP_FILL_START) * t,
		rimThicknessStuds = if isLockFlash then thickness * 1.5 else thickness,
		isLockFlash = isLockFlash,
	}
end

local JUMP_PRELAUNCH_SEC = 0.90
local JUMP_PRELAUNCH_SPREAD = 14
local DEFAULT_RING_START_RADIUS = 4

TelegraphVisualRules.JUMP_PRELAUNCH_SEC = JUMP_PRELAUNCH_SEC

-- Warning ring that contracts onto the launch radius over the final 0.90s before a jump wave.
function TelegraphVisualRules.computeJumpRingPreLaunchSpec(
	startRadiusStuds: number,
	progress: number,
	timeToHitSec: number,
	isMobile: boolean?
): JumpRingPreLaunchSpec
	local radius = boundedRadius(startRadiusStuds, DEFAULT_RING_START_RADIUS)
	local t = clamp01(progress)
	local isWindup = isFinite(timeToHitSec) and timeToHitSec > 0 and timeToHitSec <= JUMP_PRELAUNCH_SEC
	local u = if isWindup then 1 - timeToHitSec / JUMP_PRELAUNCH_SEC else 1
	-- Stages shorter than the window still contract across their whole length.
	if isWindup and t < 1 and timeToHitSec / (1 - t) < JUMP_PRELAUNCH_SEC then
		u = t
	end
	local remaining = 1 - u
	return {
		isWindup = isWindup,
		convergingRadiusStuds = radius + JUMP_PRELAUNCH_SPREAD * remaining * remaining,
		ringTransparency = if isWindup then 0.10 + 0.35 * remaining else 1,
		pulseAlpha = if isWindup then clamp01(0.5 + 0.5 * math.sin(u * math.pi * 6 - math.pi / 2)) else 0,
		smoothSegmentCount = if isMobile == true then 36 else 56,
		gapFillOverlap = 1.2,
	}
end

local MIN_BOSS_FILL_TRANSPARENCY = 0.84
local BOSS_HIGHLIGHTS: { [string]: BossHighlightSpec } = {
	HitFlash = { fillTransparency = 0.88, outlineTransparency = 0.12, durationSec = 0.12 },
	StatusTint = { fillTransparency = 0.90, outlineTransparency = 0.25, durationSec = 1.0 },
	DamageReduction = { fillTransparency = 0.86, outlineTransparency = 0.10, durationSec = 1.0 },
	Afterimage = { fillTransparency = 0.86, outlineTransparency = 0.20, durationSec = 0.24 },
}

-- Keeps boss highlights to a crisp outline so the pose underneath stays readable.
function TelegraphVisualRules.resolveBossHighlightSpec(kind: BossHighlightKind, reducedVfx: boolean?): BossHighlightSpec
	local spec = (if type(kind) == "string" then BOSS_HIGHLIGHTS[kind] else nil) or BOSS_HIGHLIGHTS.StatusTint
	local reduced = reducedVfx == true
	return {
		fillTransparency = math.clamp(
			spec.fillTransparency + (if reduced then 0.04 else 0),
			MIN_BOSS_FILL_TRANSPARENCY,
			1
		),
		outlineTransparency = math.clamp(spec.outlineTransparency + (if reduced then 0.08 else 0), 0.05, 0.35),
		durationSec = spec.durationSec,
	}
end

export type DashEchoSpec = {
	startTransparency: number,
	durationSec: number,
}

-- Separate translucent ghost spec for trailing charge afterimages (distinct from live-body highlights).
function TelegraphVisualRules.resolveDashEchoSpec(reducedVfx: boolean?): DashEchoSpec
	if reducedVfx == true then
		return { startTransparency = 0.62, durationSec = 0.26 }
	end
	return { startTransparency = 0.45, durationSec = 0.36 }
end

TelegraphVisualRules.OVERLAY = table.freeze({ gap = 12, width = 266, height = 42, edgeBottom = 0.65 })
function TelegraphVisualRules.resolveStrikeLimbName(patternCode: string, stageId: number): string
	if patternCode == "N05" or patternCode == "N08" then
		return "LeftFoot"
	end
	if patternCode == "N04" then
		return if stageId == 2 then "RightHand" else "LeftHand"
	end
	return if stageId % 2 == 0 then "LeftHand" else "RightHand"
end

local fullBudget = table.freeze({ rate = 1, echoes = 5 })
local reducedBudget = table.freeze({ rate = 0.5, echoes = 2 })
function TelegraphVisualRules.vfxBudget(reduced: boolean)
	return if reduced then reducedBudget else fullBudget
end
function TelegraphVisualRules.burstCount(count: number, reduced: boolean): number
	return math.max(0, math.ceil(count * TelegraphVisualRules.vfxBudget(reduced).rate))
end

function TelegraphVisualRules.hasFlashCue(code: string, stage: number): boolean
	return code == "N03" or code == "N08" or (code == "N02" and stage == 3)
end

function TelegraphVisualRules.isEffectVisible(effect: string, reducedVfx: boolean): boolean
	return effect ~= "Decoration" or not reducedVfx
end

export type BossThemePalette = { primary: ColorRgb, accent: ColorRgb, particle: ColorRgb, motif: string }
local function theme(motif: string, primary: ColorRgb, accent: ColorRgb, particle: ColorRgb): BossThemePalette
	return table.freeze({
		motif = motif,
		primary = table.freeze(primary),
		accent = table.freeze(accent),
		particle = table.freeze(particle),
	})
end
local themes: { [number]: BossThemePalette } = {
	[100] = theme("SunFeather", rgb(255, 189, 30), rgb(255, 251, 180), rgb(255, 224, 74)),
	[101] = theme("ForestLeaf", rgb(75, 169, 67), rgb(204, 255, 125), rgb(155, 113, 65)),
	[102] = theme("EmberWind", rgb(255, 110, 22), rgb(255, 225, 140), rgb(255, 159, 48)),
	[103] = theme("MoonClaw", rgb(173, 195, 232), rgb(251, 254, 255), rgb(192, 226, 255)),
	[104] = theme("MudRock", rgb(127, 78, 49), rgb(226, 185, 122), rgb(150, 108, 73)),
	[105] = theme("ToxicBubble", rgb(142, 239, 26), rgb(225, 255, 92), rgb(91, 218, 60)),
	[106] = theme("MossBoulder", rgb(69, 115, 83), rgb(170, 244, 87), rgb(130, 155, 104)),
	[107] = theme("BrassSand", rgb(175, 43, 38), rgb(255, 204, 86), rgb(224, 139, 66)),
	[108] = theme("TigerLightning", rgb(255, 197, 35), rgb(255, 255, 255), rgb(255, 235, 125)),
	[109] = theme("SolarFlame", rgb(255, 151, 11), rgb(255, 246, 158), rgb(255, 205, 48)),
	[110] = theme("Magma", rgb(217, 64, 9), rgb(255, 200, 31), rgb(255, 121, 23)),
	[111] = theme("ChainFire", rgb(247, 84, 17), rgb(255, 228, 105), rgb(254, 151, 34)),
	[112] = theme("Dragonfire", rgb(197, 19, 48), rgb(255, 209, 58), rgb(255, 87, 53)),
	[113] = theme("FrostMist", rgb(133, 214, 251), rgb(255, 184, 85), rgb(214, 248, 255)),
	[114] = theme("Glacier", rgb(49, 163, 235), rgb(190, 253, 255), rgb(235, 251, 255)),
	[115] = theme("HeartStars", rgb(255, 104, 190), rgb(255, 211, 66), rgb(255, 206, 240)),
}
function TelegraphVisualRules.resolveBossThemePalette(monsterId: number): BossThemePalette
	return themes[monsterId] or themes[100]
end

export type DebugTelegraphPhase = "Pending" | "Aiming" | "Locked" | "ActiveHit" | "Expired"

export type DebugTelegraphStyle = {
	phase: DebugTelegraphPhase,
	progress: number,
	rimRgb: ColorRgb,
	fillRgb: ColorRgb,
	fillTransparency: number,
	rimTransparency: number,
}

export type DebugTimingInput = {
	patternCode: string,
	stageId: number,
	shape: string,
	radius: number?,
	innerRadius: number?,
	outerRadius: number?,
	length: number?,
	width: number?,
	halfAngleDeg: number?,
	elapsedFromStartSec: number,
	castDurationSec: number,
	hitWindowSec: number,
	phase: DebugTelegraphPhase,
	bossPhase: string?,
	bossAnimClip: string?,
	bossLastMarker: string?,
}

local DEBUG_FILL_START = 0.72
local DEBUG_FILL_END = 0.38

local function debugRgb(r: number, g: number, b: number): ColorRgb
	return { r = r, g = g, b = b }
end

local function finiteOr(value: any, fallback: number): number
	if isFinite(value) then
		return value
	end
	return fallback
end

local function formatDim(value: any): string
	if not isFinite(value) then
		return "?"
	end
	return string.format("%.1f", value)
end

local function formatSec(value: any): string
	if not isFinite(value) then
		return "?"
	end
	return string.format("%.2f", value)
end

function TelegraphVisualRules.resolveDebugTelegraphState(
	now: number,
	startServerTime: number,
	hitStartServerTime: number,
	hitEndServerTime: number,
	isLocked: boolean,
	defenseTag: string?,
	isSafeArea: boolean?
): DebugTelegraphStyle
	local safeNow = finiteOr(now, 0)
	local startAt = finiteOr(startServerTime, 0)
	local hitStart = finiteOr(hitStartServerTime, startAt)
	local hitEnd = finiteOr(hitEndServerTime, hitStart)
	local duration = math.max(0.001, hitStart - startAt)
	local progress = clamp01((safeNow - startAt) / duration)

	if not isFinite(now) or not isFinite(startServerTime) or safeNow < startAt then
		return {
			phase = "Pending",
			progress = 0,
			rimRgb = debugRgb(180, 180, 180),
			fillRgb = debugRgb(140, 140, 140),
			fillTransparency = DEBUG_FILL_START,
			rimTransparency = 0.28,
		}
	end
	if isFinite(hitEndServerTime) and safeNow > hitEnd then
		return {
			phase = "Expired",
			progress = 1,
			rimRgb = debugRgb(90, 90, 90),
			fillRgb = debugRgb(70, 70, 70),
			fillTransparency = DEBUG_FILL_END,
			rimTransparency = 0.45,
		}
	end
	if safeNow >= hitStart and (not isFinite(hitEndServerTime) or safeNow <= hitEnd) then
		local jump = defenseTag == "Jump"
		return {
			phase = "ActiveHit",
			progress = 1,
			rimRgb = debugRgb(255, 255, 255),
			fillRgb = if jump then debugRgb(255, 64, 210) else debugRgb(0, 235, 255),
			fillTransparency = 0.25,
			rimTransparency = 0.05,
		}
	end

	local fillTransparency = DEBUG_FILL_START - (DEBUG_FILL_START - DEBUG_FILL_END) * progress
	if isSafeArea == true then
		return {
			phase = if isLocked == true then "Locked" else "Aiming",
			progress = progress,
			rimRgb = debugRgb(64, 240, 140),
			fillRgb = debugRgb(40, 200, 110),
			fillTransparency = fillTransparency,
			rimTransparency = if isLocked == true then 0.10 else 0.20,
		}
	end
	if defenseTag == "Jump" then
		return {
			phase = if isLocked == true then "Locked" else "Aiming",
			progress = progress,
			rimRgb = debugRgb(70, 210, 255),
			fillRgb = debugRgb(40, 150, 235),
			fillTransparency = fillTransparency,
			rimTransparency = if isLocked == true then 0.10 else 0.20,
		}
	end
	if isLocked == true then
		return {
			phase = "Locked",
			progress = progress,
			rimRgb = debugRgb(255, 55, 55),
			fillRgb = debugRgb(225, 35, 35),
			fillTransparency = fillTransparency,
			rimTransparency = 0.10,
		}
	end
	return {
		phase = "Aiming",
		progress = progress,
		rimRgb = debugRgb(255, 190, 45),
		fillRgb = debugRgb(240, 140, 25),
		fillTransparency = fillTransparency,
		rimTransparency = 0.22,
	}
end

function TelegraphVisualRules.formatDebugTelegraphLine(input: DebugTimingInput): string
	local data: any = if type(input) == "table" then input else {}
	local patternCode = if type(data.patternCode) == "string" and data.patternCode ~= "" then data.patternCode else "?"
	local stageId = if isFinite(data.stageId) then tostring(math.floor(data.stageId)) else "?"
	local shape = if type(data.shape) == "string" and data.shape ~= "" then data.shape else "?"
	local dims = shape
	if shape == "Circle" or shape == "Pizza" or shape == "ExpandingJumpRing" then
		dims ..= " r=" .. formatDim(data.radius)
	elseif shape == "Cone" then
		dims ..= " r=" .. formatDim(data.radius) .. " a=" .. formatDim(data.halfAngleDeg)
	elseif shape == "Donut" then
		dims ..= " in=" .. formatDim(data.innerRadius) .. " out=" .. formatDim(data.outerRadius)
	elseif shape == "Rect" or shape == "Line" or shape == "Cross" or shape == "Star" then
		dims ..= " l=" .. formatDim(data.length) .. " w=" .. formatDim(data.width)
	end
	local phase = if type(data.phase) == "string" and data.phase ~= "" then data.phase else "?"
	local line = patternCode
		.. " #"
		.. stageId
		.. " "
		.. dims
		.. " cast="
		.. formatSec(data.elapsedFromStartSec)
		.. "/"
		.. formatSec(data.castDurationSec)
		.. " hit="
		.. formatSec(data.hitWindowSec)
		.. " "
		.. phase
	if type(data.bossPhase) == "string" and data.bossPhase ~= "" then
		line ..= " boss=" .. data.bossPhase
	end
	if type(data.bossAnimClip) == "string" and data.bossAnimClip ~= "" then
		line ..= " anim=" .. data.bossAnimClip
	end
	if type(data.bossLastMarker) == "string" and data.bossLastMarker ~= "" then
		line ..= " mk=" .. data.bossLastMarker
	end
	return line
end

return TelegraphVisualRules
