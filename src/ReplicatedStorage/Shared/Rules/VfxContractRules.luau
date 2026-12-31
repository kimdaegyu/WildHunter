--!strict
-- Pure VFX contract: Zone 1 manifest (docs/ASSET_SPEC.md 6.3), name resolvers, Reduced VFX / Mobile budgets,
-- and burst throttling. No Roblox globals; callers inject settings, counts, and clock values.

local VfxContractRules = {}

export type VfxCategory = "CombatHit" | "WeaponTrail" | "Telegraph" | "World"

export type VfxManifestEntry = {
	vfxName: string,
	category: VfxCategory,
	essential: boolean,
	defaultLifetimeSec: number,
	minCooldownSec: number,
}

export type VfxBudget = {
	rateScale: number,
	burstScale: number,
	lifetimeScale: number,
	maxConcurrentBursts: number,
	allowNonEssential: boolean,
}

export type ScaledParticleParams = {
	rate: number,
	burstCount: number,
	lifetimeSec: number,
	enabled: boolean,
}

export type RgbColor = {
	r: number, -- 0..255
	g: number, -- 0..255
	b: number, -- 0..255
}

export type HitFlashSpec = {
	tier: "Normal" | "Crit" | "WeakPoint" | "PartBreak",
	color: RgbColor,
	fillTransparency: number, -- [0, 1]
	durationSec: number, -- > 0
}

export type SlashArcSpec = {
	radiusStuds: number,
	arcAngleDeg: number, -- total angular span of the arc ribbon
	tiltDeg: number, -- roll tilt around forward axis (-50..50 or 85 for vertical slam)
	sweepDeg: number, -- signed yaw rotation swept during playback
	durationSec: number,
	thicknessStuds: number,
	ribbonWidthStuds: number, -- radial blade width of the crescent ribbon (e.g. 2.2..4.2 studs)
	color: RgbColor,
	coreColor: RgbColor, -- hot white/tinted inner edge ({ r = 255, g = 255, b = 255 } or warm white)
	sparkCount: number, -- swept spark burst count (0..18, scaled down under reducedVfx)
	hasShockwave: boolean, -- true for Charge2, Charge3, Special (false under reducedVfx except Charge3/Special)
	essential: boolean, -- true for Charge2/Charge3/Special so Reduced VFX still shows big finishers
}

export type ChargePulseSpec = {
	stage: number, -- clamped integer 1..3
	color: RgbColor,
	ringDiameter: number,
	sparkCount: number,
	durationSec: number,
	essential: boolean,
}

export type CharacterAuraSpec = {
	vfxName: string,
	primaryColor: RgbColor,
	rimColor: RgbColor,
	particleRate: number,
	fillTransparency: number,
	essential: boolean,
}

export type DummyTierRingSpec = {
	tier: number, -- 3..30
	ringDiameterStuds: number, -- baseRingDiameter + 2.4
	intensity: number, -- 0.125..1.0 for Lv.3..15, 1.05..1.45 for Lv.16..30
	primaryColor: RgbColor,
	secondaryColor: RgbColor,
	riseHeightStuds: number,
	particleCount: number,
	emitterPoints: number,
	ringThicknessStuds: number,
	pillarCount: number,
	hasDoubleRing: boolean,
	durationSec: number,
	minCooldownSec: number,
}

local WEAPON_TYPES: { [string]: boolean } = {
	Greatsword = true,
	Hammer = true,
	DualBlades = true,
	Staff = true,
}

local function entry(
	vfxName: string,
	category: VfxCategory,
	essential: boolean,
	defaultLifetimeSec: number,
	minCooldownSec: number
): VfxManifestEntry
	return {
		vfxName = vfxName,
		category = category,
		essential = essential,
		defaultLifetimeSec = defaultLifetimeSec,
		minCooldownSec = minCooldownSec,
	}
end

local function isFinite(value: number): boolean
	return value == value and value ~= math.huge and value ~= -math.huge
end

local function sanitize(value: number): number
	if type(value) ~= "number" or not isFinite(value) or value < 0 then
		return 0
	end
	return value
end

function VfxContractRules.defaultZone1VfxManifest(): { VfxManifestEntry }
	return {
		-- CombatHit (11)
		entry("VFX_Hit_Normal", "CombatHit", true, 0.4, 0.03),
		entry("VFX_Hit_Crit", "CombatHit", true, 0.55, 0.05),
		entry("VFX_Hit_WeakPoint", "CombatHit", true, 0.6, 0.05),
		entry("VFX_Boss_PartBreak", "CombatHit", true, 1.0, 0.25),
		entry("VFX_Seal_TailShackle", "CombatHit", true, 1.2, 0),
		entry("VFX_Player_Hit", "CombatHit", true, 0.5, 0.1),
		entry("VFX_Player_LaunchDust", "CombatHit", true, 0.8, 0.2),
		entry("VFX_Buff_Overdrive_Greatsword", "CombatHit", true, 4.5, 0),
		entry("VFX_Buff_Overdrive_Hammer", "CombatHit", true, 4.5, 0),
		entry("VFX_Buff_Overdrive_DualBlades", "CombatHit", true, 4.5, 0),
		entry("VFX_Buff_Overdrive_Staff", "CombatHit", true, 4.5, 0),
		-- WeaponTrail (4)
		entry("VFX_Weapon_Trail_Greatsword", "WeaponTrail", false, 0.35, 0),
		entry("VFX_Weapon_Trail_Hammer", "WeaponTrail", false, 0.35, 0),
		entry("VFX_Weapon_Trail_DualBlades", "WeaponTrail", false, 0.25, 0),
		entry("VFX_Weapon_Trail_Staff", "WeaponTrail", false, 0.3, 0),
		-- Telegraph (3)
		entry("VFX_Telegraph_Circle", "Telegraph", true, 1.2, 0),
		entry("VFX_Telegraph_Cone", "Telegraph", true, 1.2, 0),
		entry("VFX_Telegraph_Line", "Telegraph", true, 1.2, 0),
		-- World (10)
		entry("VFX_Cage_Aura_G1", "World", false, 2.0, 0),
		entry("VFX_Cage_Aura_G2", "World", false, 2.0, 0),
		entry("VFX_Cage_Aura_G3", "World", false, 2.0, 0),
		entry("VFX_Cage_Aura_G4", "World", false, 2.0, 0),
		entry("VFX_Cage_Aura_G5", "World", false, 2.0, 0),
		entry("VFX_Cage_Open", "World", true, 1.2, 0.3),
		entry("VFX_Facility_Upgrade", "World", true, 1.5, 0.5),
		entry("VFX_Dummy_HitSpark", "World", false, 0.35, 0.05),
		entry("VFX_Warp_Portal", "World", true, 1.5, 0.5),
		entry("VFX_CarryCage_AutoReturn", "World", true, 1.2, 0.5),
	}
end

function VfxContractRules.bossPatternPhase2VfxManifest(): { VfxManifestEntry }
	return {
		entry("VFX_Telegraph_Donut", "Telegraph", true, 1.2, 0),
		entry("VFX_Telegraph_Cross", "Telegraph", true, 1.2, 0),
		entry("VFX_Telegraph_JumpRing", "Telegraph", true, 1.5, 0),
		entry("VFX_Boss_DetonatePillar", "Telegraph", false, 0.45, 0.05),
		entry("VFX_Boss_ResidualZone", "Telegraph", true, 6.0, 0),
		entry("VFX_JustDodge_Flash", "CombatHit", true, 0.4, 0.08),
	}
end

function VfxContractRules.bossPatternPhase3VfxManifest(): { VfxManifestEntry }
	return {
		entry("VFX_Boss_AggroMark", "Telegraph", true, 1.0, 0.10),
		entry("VFX_Boss_EyeLockTether", "Telegraph", true, 1.5, 0.10),
		entry("VFX_Boss_ApproachDust", "World", false, 0.5, 0.20),
	}
end

function VfxContractRules.bossPatternPhase4AVfxManifest(): { VfxManifestEntry }
	return {
		entry("VFX_Telegraph_Pizza", "Telegraph", true, 1.5, 0),
		entry("VFX_Telegraph_SafeArea", "Telegraph", true, 2.0, 0),
		entry("VFX_Boss_BeamStream", "Telegraph", true, 4.8, 0.10),
		entry("VFX_Boss_StateGroggy", "CombatHit", true, 3.0, 0.10),
	}
end

function VfxContractRules.bossPatternPhase4BVfxManifest(): { VfxManifestEntry }
	return {
		entry("VFX_Telegraph_Star", "Telegraph", true, 1.6, 0),
		entry("VFX_Boss_CoverRock", "World", true, 6.0, 0.10),
		entry("VFX_Boss_TrackingDumbbell", "Telegraph", true, 8.0, 0.10),
	}
end

function VfxContractRules.bossPatternPhase4CVfxManifest(): { VfxManifestEntry }
	return {
		entry("VFX_Boss_StateReflect", "Telegraph", true, 4.0, 0.10),
		entry("VFX_Boss_StateInvuln", "Telegraph", true, 1.2, 0.10),
		entry("VFX_Boss_PrisonWall", "World", true, 4.5, 0.10),
		entry("VFX_Boss_CloneStrike", "Telegraph", true, 1.5, 0.10),
	}
end

function VfxContractRules.bossPatternPhase4DVfxManifest(): { VfxManifestEntry }
	return {
		entry("VFX_Boss_ChainTether", "World", true, 4.5, 0.10),
		entry("VFX_Boss_SpearBarrier", "World", true, 6.0, 0.10),
		entry("VFX_Boss_GazeFlash", "Telegraph", true, 2.2, 0.10),
		entry("VFX_Boss_SafeDome", "Telegraph", true, 4.8, 0.10),
	}
end

function VfxContractRules.bossPatternPhase5VfxManifest(): { VfxManifestEntry }
	return {
		entry("VFX_Boss_BrazierWarmth", "World", true, 14.0, 0.10),
		entry("VFX_Boss_FrostShrink", "Telegraph", true, 18.0, 0.10),
		entry("VFX_Boss_MovingSafeRing", "Telegraph", true, 6.0, 0.10),
		entry("VFX_Boss_ClimaxBeam", "Telegraph", true, 2.0, 0.10),
	}
end

function VfxContractRules.isKnownVfx(vfxName: string): boolean
	if type(vfxName) ~= "string" then
		return false
	end
	for _, item in ipairs(VfxContractRules.defaultZone1VfxManifest()) do
		if item.vfxName == vfxName then
			return true
		end
	end
	return false
end

function VfxContractRules.resolveBossSealVfx(breakFxStyle: string?): string?
	if breakFxStyle == "TailShackle" then
		return "VFX_Seal_TailShackle"
	end
	return nil
end

function VfxContractRules.resolveHitVfx(isCritical: boolean, isWeakPoint: boolean, isPartBreak: boolean): string
	if isPartBreak then
		return "VFX_Boss_PartBreak"
	end
	if isWeakPoint then
		return "VFX_Hit_WeakPoint"
	end
	if isCritical then
		return "VFX_Hit_Crit"
	end
	return "VFX_Hit_Normal"
end

function VfxContractRules.resolveWeaponTrailVfx(weaponType: string): string
	if type(weaponType) == "string" and WEAPON_TYPES[weaponType] == true then
		return "VFX_Weapon_Trail_" .. weaponType
	end
	return "VFX_Weapon_Trail_Greatsword"
end

function VfxContractRules.resolveTelegraphVfx(shape: string): string
	if shape == "Cone" then
		return "VFX_Telegraph_Cone"
	end
	if shape == "Line" or shape == "Rect" then
		return "VFX_Telegraph_Line"
	end
	return "VFX_Telegraph_Circle"
end

function VfxContractRules.resolveCageAuraVfx(gradeId: number): string
	local grade = 1
	if type(gradeId) == "number" and gradeId == gradeId then
		if gradeId >= 5 then
			grade = 5
		elseif gradeId > 1 then
			grade = math.floor(gradeId)
		end
	end
	return "VFX_Cage_Aura_G" .. tostring(grade)
end

function VfxContractRules.computeBudget(reducedVfx: boolean, isMobile: boolean): VfxBudget
	if reducedVfx then
		return {
			rateScale = 0.35,
			burstScale = 0.4,
			lifetimeScale = 0.75,
			maxConcurrentBursts = if isMobile then 8 else 10,
			allowNonEssential = false,
		}
	end
	if isMobile then
		return {
			rateScale = 0.7,
			burstScale = 0.7,
			lifetimeScale = 0.9,
			maxConcurrentBursts = 16,
			allowNonEssential = true,
		}
	end
	return {
		rateScale = 1.0,
		burstScale = 1.0,
		lifetimeScale = 1.0,
		maxConcurrentBursts = 24,
		allowNonEssential = true,
	}
end

function VfxContractRules.scaleParticleParams(
	baseRate: number,
	baseBurstCount: number,
	baseLifetimeSec: number,
	budget: VfxBudget,
	essential: boolean?
): ScaledParticleParams
	if essential == false and not budget.allowNonEssential then
		return { rate = 0, burstCount = 0, lifetimeSec = 0, enabled = false }
	end
	local rate = math.max(0, sanitize(baseRate) * sanitize(budget.rateScale))
	local baseBurst = sanitize(baseBurstCount)
	local burstCount = 0
	if baseBurst > 0 then
		burstCount = math.max(1, math.floor(baseBurst * sanitize(budget.burstScale) + 0.5))
	end
	local lifetimeSec = math.max(0, sanitize(baseLifetimeSec) * sanitize(budget.lifetimeScale))
	return {
		rate = rate,
		burstCount = burstCount,
		lifetimeSec = lifetimeSec,
		enabled = rate > 0 or burstCount > 0,
	}
end

function VfxContractRules.shouldThrottleSpawn(
	activeCount: number,
	maxActive: number,
	lastSpawnAt: number?,
	now: number,
	minCooldownSec: number
): boolean
	if
		type(activeCount) ~= "number"
		or type(maxActive) ~= "number"
		or type(now) ~= "number"
		or type(minCooldownSec) ~= "number"
		or not isFinite(activeCount)
		or not isFinite(maxActive)
		or not isFinite(now)
		or not isFinite(minCooldownSec)
	then
		return true
	end
	if lastSpawnAt ~= nil and (type(lastSpawnAt) ~= "number" or not isFinite(lastSpawnAt)) then
		return true
	end
	if maxActive <= 0 or activeCount >= maxActive then
		return true
	end
	if lastSpawnAt ~= nil and minCooldownSec > 0 and (now - lastSpawnAt) < minCooldownSec then
		return true
	end
	return false
end

local WHITE_FLASH: RgbColor = { r = 255, g = 255, b = 255 }
local CRIT_FLASH: RgbColor = { r = 255, g = 214, b = 88 }
local WEAK_FLASH: RgbColor = { r = 255, g = 150, b = 70 }
local BREAK_FLASH: RgbColor = { r = 255, g = 190, b = 80 }

local GOLD_RGB: RgbColor = { r = 250, g = 204, b = 21 }
local AMBER_RGB: RgbColor = { r = 245, g = 158, b = 11 }
local CRIMSON_RGB: RgbColor = { r = 239, g = 68, b = 68 }
local CORE_WHITE: RgbColor = { r = 255, g = 255, b = 255 }
local CORE_WARM: RgbColor = { r = 255, g = 250, b = 220 }
local CORE_HOT: RgbColor = { r = 255, g = 235, b = 200 }

local WEAPON_ARC_COLOR: { [string]: RgbColor } = {
	Greatsword = { r = 220, g = 235, b = 255 },
	Hammer = { r = 255, g = 200, b = 140 },
	DualBlades = { r = 170, g = 255, b = 230 },
	Staff = { r = 200, g = 160, b = 255 },
}

local WEAPON_RADIUS_SCALE: { [string]: number } = {
	Greatsword = 1.0,
	Hammer = 0.95,
	DualBlades = 0.72,
	Staff = 0.85,
}

type SlashMoveProfile = {
	radiusStuds: number,
	arcAngleDeg: number,
	tiltDeg: number,
	sweepDeg: number,
	durationSec: number,
	thicknessStuds: number,
	ribbonWidthStuds: number,
	sparkCount: number,
	hasShockwave: boolean,
	essential: boolean,
}

local SLASH_MOVES: { [string]: SlashMoveProfile } = {
	Normal1 = {
		radiusStuds = 7.2,
		arcAngleDeg = 95,
		tiltDeg = -28,
		sweepDeg = 42,
		durationSec = 0.2,
		thicknessStuds = 0.22,
		ribbonWidthStuds = 2.4,
		sparkCount = 6,
		hasShockwave = false,
		essential = false,
	},
	Normal2 = {
		radiusStuds = 7.4,
		arcAngleDeg = 105,
		tiltDeg = 30,
		sweepDeg = -46,
		durationSec = 0.21,
		thicknessStuds = 0.22,
		ribbonWidthStuds = 2.6,
		sparkCount = 7,
		hasShockwave = false,
		essential = false,
	},
	Normal3 = {
		radiusStuds = 7.8,
		arcAngleDeg = 120,
		tiltDeg = -38,
		sweepDeg = 55,
		durationSec = 0.24,
		thicknessStuds = 0.26,
		ribbonWidthStuds = 3.1,
		sparkCount = 10,
		hasShockwave = false,
		essential = false,
	},
	Charge1 = {
		radiusStuds = 8.0,
		arcAngleDeg = 130,
		tiltDeg = -32,
		sweepDeg = 60,
		durationSec = 0.26,
		thicknessStuds = 0.28,
		ribbonWidthStuds = 3.4,
		sparkCount = 12,
		hasShockwave = false,
		essential = false,
	},
	Charge2 = {
		radiusStuds = 8.6,
		arcAngleDeg = 150,
		tiltDeg = 36,
		sweepDeg = -70,
		durationSec = 0.3,
		thicknessStuds = 0.32,
		ribbonWidthStuds = 3.8,
		sparkCount = 15,
		hasShockwave = true,
		essential = true,
	},
	Charge3 = {
		radiusStuds = 9.2,
		arcAngleDeg = 170,
		tiltDeg = -42,
		sweepDeg = 80,
		durationSec = 0.34,
		thicknessStuds = 0.36,
		ribbonWidthStuds = 4.4,
		sparkCount = 18,
		hasShockwave = true,
		essential = true,
	},
	Special = {
		radiusStuds = 9.0,
		arcAngleDeg = 160,
		tiltDeg = 22,
		sweepDeg = 75,
		durationSec = 0.32,
		thicknessStuds = 0.34,
		ribbonWidthStuds = 4.2,
		sparkCount = 18,
		hasShockwave = true,
		essential = true,
	},
}

local function copyColor(color: RgbColor): RgbColor
	return { r = color.r, g = color.g, b = color.b }
end

local function clampStage(stage: number): number
	if type(stage) ~= "number" or not isFinite(stage) or stage <= 1 then
		return 1
	end
	if stage >= 3 then
		return 3
	end
	return math.floor(stage)
end

-- Priority: PartBreak > WeakPoint > Crit > Normal.
-- Normal: white (255,255,255), fillTransparency 0.56, duration 0.08s
-- Crit: gold (255,214,88), fillTransparency 0.44, duration 0.11s
-- WeakPoint: amber-orange (255,150,70), fillTransparency 0.40, duration 0.12s
-- PartBreak: intense amber-white (255,190,80), fillTransparency 0.24, duration 0.18s
-- When reducedVfx == true: durationSec *= 0.55 and fillTransparency = math.min(0.85, fillTransparency + 0.25).
function VfxContractRules.resolveHitFlashSpec(
	isCritical: boolean?,
	isWeakPoint: boolean?,
	isPartBreak: boolean?,
	reducedVfx: boolean?
): HitFlashSpec
	local tier: "Normal" | "Crit" | "WeakPoint" | "PartBreak" = "Normal"
	local color = WHITE_FLASH
	local fillTransparency = 0.56
	local durationSec = 0.08
	if isPartBreak == true then
		tier = "PartBreak"
		color = BREAK_FLASH
		fillTransparency = 0.24
		durationSec = 0.18
	elseif isWeakPoint == true then
		tier = "WeakPoint"
		color = WEAK_FLASH
		fillTransparency = 0.4
		durationSec = 0.12
	elseif isCritical == true then
		tier = "Crit"
		color = CRIT_FLASH
		fillTransparency = 0.44
		durationSec = 0.11
	end
	if reducedVfx == true then
		durationSec *= 0.55
		fillTransparency = math.min(0.85, fillTransparency + 0.25)
	end
	return {
		tier = tier,
		color = copyColor(color),
		fillTransparency = fillTransparency,
		durationSec = durationSec,
	}
end

-- Returns 3D slash arc parameters for melee/magic attack slots, or nil for non-slash moves (e.g. "Tackle", "Dodge", "").
-- Supports moveSlots: "Normal1", "Normal2", "Normal3", "Charge1", "Charge2", "Charge3", "Special".
-- Weapon scaling: Greatsword (1.0x radius, wide heavy arcs), Hammer (0.95x radius, vertical/heavy tilt),
-- DualBlades (0.72x radius, fast crisp 0.14s arcs), Staff (0.85x radius, violet arcane arcs). Unknown weapon falls back to Greatsword.
-- Color progression: Normal1..3 -> weapon base color; Charge1 -> gold (250,204,21); Charge2 -> amber (245,158,11);
-- Charge3 / Special -> crimson-orange (239,68,68) with essential = true.
-- When reducedVfx == true: durationSec *= 0.8, arcAngleDeg *= 0.85, sparkCount = math.floor(sparkCount * 0.4),
-- ribbonWidthStuds *= 0.85, and hasShockwave stays true only for Charge3/Special.
function VfxContractRules.resolveSlashArcSpec(
	weaponType: string?,
	moveSlot: string?,
	reducedVfx: boolean?
): SlashArcSpec?
	if type(moveSlot) ~= "string" then
		return nil
	end
	local profile = SLASH_MOVES[moveSlot]
	if profile == nil then
		return nil
	end
	local weapon = if type(weaponType) == "string" and WEAPON_TYPES[weaponType] == true
		then weaponType
		else "Greatsword"
	local scale = WEAPON_RADIUS_SCALE[weapon] or 1
	local durationSec = if weapon == "DualBlades" then 0.14 else profile.durationSec
	local tiltDeg = if weapon == "Hammer" then 85 else profile.tiltDeg
	local color: RgbColor
	if moveSlot == "Charge1" then
		color = GOLD_RGB
	elseif moveSlot == "Charge2" then
		color = AMBER_RGB
	elseif moveSlot == "Charge3" or moveSlot == "Special" then
		color = CRIMSON_RGB
	else
		color = WEAPON_ARC_COLOR[weapon] or WEAPON_ARC_COLOR.Greatsword
	end
	local coreColor: RgbColor = CORE_WHITE
	if moveSlot == "Charge1" or moveSlot == "Charge2" then
		coreColor = CORE_WARM
	elseif moveSlot == "Charge3" or moveSlot == "Special" then
		coreColor = CORE_HOT
	end
	local arcAngleDeg = profile.arcAngleDeg
	local ribbonWidthStuds = profile.ribbonWidthStuds * scale
	local sparkCount = profile.sparkCount
	local hasShockwave = profile.hasShockwave
	if reducedVfx == true then
		durationSec *= 0.8
		arcAngleDeg *= 0.85
		sparkCount = math.floor(sparkCount * 0.4)
		ribbonWidthStuds *= 0.85
		hasShockwave = moveSlot == "Charge3" or moveSlot == "Special"
	end
	return {
		radiusStuds = profile.radiusStuds * scale,
		arcAngleDeg = arcAngleDeg,
		tiltDeg = tiltDeg,
		sweepDeg = profile.sweepDeg,
		durationSec = durationSec,
		thicknessStuds = profile.thicknessStuds,
		ribbonWidthStuds = ribbonWidthStuds,
		color = copyColor(color),
		coreColor = copyColor(coreColor),
		sparkCount = sparkCount,
		hasShockwave = hasShockwave,
		essential = profile.essential,
	}
end

-- Stage clamped to integer [1, 3] (non-finite or <= 1 -> 1; >= 3 -> 3).
-- Stage 1: gold (250,204,21), ringDiameter 5.5, sparkCount 8, duration 0.28s, essential = false
-- Stage 2: amber (245,158,11), ringDiameter 7.5, sparkCount 14, duration 0.34s, essential = true
-- Stage 3: crimson (239,68,68), ringDiameter 10.0, sparkCount 22, duration 0.42s, essential = true
-- When reducedVfx == true: sparkCount = math.max(4, math.floor(sparkCount * 0.45)), durationSec *= 0.75.
function VfxContractRules.resolveChargePulseSpec(stage: number, reducedVfx: boolean?): ChargePulseSpec
	local clamped = clampStage(stage)
	local color = GOLD_RGB
	local ringDiameter = 5.5
	local sparkCount = 8
	local durationSec = 0.28
	local essential = false
	if clamped == 2 then
		color = AMBER_RGB
		ringDiameter = 7.5
		sparkCount = 14
		durationSec = 0.34
		essential = true
	elseif clamped == 3 then
		color = CRIMSON_RGB
		ringDiameter = 10.0
		sparkCount = 22
		durationSec = 0.42
		essential = true
	end
	if reducedVfx == true then
		sparkCount = math.max(4, math.floor(sparkCount * 0.45))
		durationSec *= 0.75
	end
	return {
		stage = clamped,
		color = copyColor(color),
		ringDiameter = ringDiameter,
		sparkCount = sparkCount,
		durationSec = durationSec,
		essential = essential,
	}
end

local OVERDRIVE_AURA: {
	[string]: {
		primaryColor: RgbColor,
		rimColor: RgbColor,
	},
} = {
	VFX_Buff_Overdrive_Greatsword = {
		primaryColor = { r = 255, g = 96, b = 48 },
		rimColor = { r = 255, g = 196, b = 64 },
	},
	VFX_Buff_Overdrive_Hammer = {
		primaryColor = { r = 255, g = 190, b = 40 },
		rimColor = { r = 255, g = 235, b = 140 },
	},
	VFX_Buff_Overdrive_DualBlades = {
		primaryColor = { r = 56, g = 216, b = 255 },
		rimColor = { r = 180, g = 120, b = 255 },
	},
	VFX_Buff_Overdrive_Staff = {
		primaryColor = { r = 176, g = 96, b = 255 },
		rimColor = { r = 96, g = 235, b = 255 },
	},
}

function VfxContractRules.resolveCharacterAuraSpec(vfxName: string, reducedVfx: boolean): CharacterAuraSpec?
	if type(vfxName) ~= "string" then
		return nil
	end
	local trimmed = string.match(vfxName, "^%s*(.-)%s*$") or ""
	if trimmed == "" then
		return nil
	end
	local palette = OVERDRIVE_AURA[trimmed]
	if palette == nil then
		return nil
	end
	return {
		vfxName = trimmed,
		primaryColor = copyColor(palette.primaryColor),
		rimColor = copyColor(palette.rimColor),
		particleRate = if reducedVfx == true then 8 else 24,
		fillTransparency = 0.78,
		essential = true,
	}
end

local DUMMY_TIER_PALETTE: { [number]: { primary: RgbColor, secondary: RgbColor } } = {
	[3] = { primary = { r = 203, g = 213, b = 225 }, secondary = { r = 251, g = 191, b = 36 } },
	[4] = { primary = { r = 251, g = 146, b = 60 }, secondary = { r = 254, g = 215, b = 170 } },
	[5] = { primary = { r = 245, g = 158, b = 11 }, secondary = { r = 254, g = 240, b = 138 } },
	[6] = { primary = { r = 239, g = 68, b = 68 }, secondary = { r = 252, g = 165, b = 165 } },
	[7] = { primary = { r = 56, g = 189, b = 248 }, secondary = { r = 224, g = 242, b = 254 } },
	[8] = { primary = { r = 16, g = 185, b = 129 }, secondary = { r = 167, g = 243, b = 208 } },
	[9] = { primary = { r = 217, g = 70, b = 239 }, secondary = { r = 244, g = 63, b = 94 } },
	[10] = { primary = { r = 250, g = 204, b = 21 }, secondary = { r = 255, g = 251, b = 235 } },
	-- Fire Dragon / Magma Golem / Astral Knight
	[16] = { primary = { r = 232, g = 52, b = 28 }, secondary = { r = 255, g = 128, b = 40 } },
	[17] = { primary = { r = 255, g = 106, b = 0 }, secondary = { r = 255, g = 184, b = 28 } },
	[18] = { primary = { r = 99, g = 102, b = 241 }, secondary = { r = 199, g = 210, b = 254 } },
	-- Beast Lion / Solar Paladin / Bamboo Panda / Oni Samurai
	[19] = { primary = { r = 220, g = 38, b = 38 }, secondary = { r = 251, g = 191, b = 36 } },
	[20] = { primary = { r = 255, g = 214, b = 64 }, secondary = { r = 255, g = 244, b = 170 } },
	[21] = { primary = { r = 0, g = 168, b = 107 }, secondary = { r = 110, g = 231, b = 160 } },
	[22] = { primary = { r = 255, g = 36, b = 0 }, secondary = { r = 255, g = 200, b = 60 } },
	-- Kitsune / Coral Shark / Anubis / Emerald Beetle
	[23] = { primary = { r = 255, g = 105, b = 180 }, secondary = { r = 236, g = 72, b = 200 } },
	[24] = { primary = { r = 14, g = 165, b = 233 }, secondary = { r = 103, g = 232, b = 249 } },
	[25] = { primary = { r = 218, g = 165, b = 32 }, secondary = { r = 59, g = 130, b = 246 } },
	[26] = { primary = { r = 34, g = 197, b = 94 }, secondary = { r = 163, g = 230, b = 53 } },
	-- Clockwork Owl / Lunar Rabbit / Phoenix / Cosmic Lion
	[27] = { primary = { r = 205, g = 127, b = 50 }, secondary = { r = 245, g = 158, b = 11 } },
	[28] = { primary = { r = 139, g = 92, b = 246 }, secondary = { r = 221, g = 214, b = 254 } },
	[29] = { primary = { r = 255, g = 69, b = 0 }, secondary = { r = 255, g = 215, b = 0 } },
	[30] = { primary = { r = 255, g = 215, b = 40 }, secondary = { r = 232, g = 40, b = 220 } },
}

local DUMMY_RING_SCALE = 1.2
local DUMMY_RING_MAX_TIER = 30
local DUMMY_RING_LEGACY_MAX_TIER = 10
local DUMMY_RING_EXPANSION_START = 16

type DummyRingBand = {
	firstTier: number,
	lastTier: number,
	minIntensity: number,
	maxIntensity: number,
	pillarCount: number,
}

local DUMMY_RING_EXPANSION_BANDS: { DummyRingBand } = {
	{ firstTier = 16, lastTier = 18, minIntensity = 1.05, maxIntensity = 1.15, pillarCount = 8 },
	{ firstTier = 19, lastTier = 22, minIntensity = 1.18, maxIntensity = 1.26, pillarCount = 10 },
	{ firstTier = 23, lastTier = 26, minIntensity = 1.28, maxIntensity = 1.35, pillarCount = 10 },
	{ firstTier = 27, lastTier = 30, minIntensity = 1.38, maxIntensity = 1.45, pillarCount = 12 },
}

-- Upward ring VFX triggered when striking Training Dummy Lv.3..30.
-- Lv.11..15 share the Lv.10 look; Lv.16..30 escalate further within mobile-safe caps.
-- Spawns around a circle 2.4 studs wider in diameter than the base DummyAutoRing.
-- Returns nil for Lv.1..2 or invalid dummyLevel.
function VfxContractRules.resolveDummyTierRingSpec(
	dummyLevel: number,
	baseRingDiameterStuds: number?,
	reducedVfx: boolean?
): DummyTierRingSpec?
	if type(dummyLevel) ~= "number" or not isFinite(dummyLevel) then
		return nil
	end
	local tier = math.floor(dummyLevel)
	if tier < 3 then
		return nil
	end
	tier = math.clamp(tier, 3, DUMMY_RING_MAX_TIER)
	local baseDiameter = 14.4
	if type(baseRingDiameterStuds) == "number" and isFinite(baseRingDiameterStuds) and baseRingDiameterStuds > 0 then
		baseDiameter = baseRingDiameterStuds
	end
	local ringDiameterStuds = baseDiameter + 2.4
	local legacyTier = math.min(tier, DUMMY_RING_LEGACY_MAX_TIER)
	local step = legacyTier - 3 -- 0..7
	local intensity = (legacyTier - 2) / 8 -- 0.125 .. 1.0
	local paletteTier = if tier >= DUMMY_RING_EXPANSION_START then tier else legacyTier
	local palette = DUMMY_TIER_PALETTE[paletteTier] or DUMMY_TIER_PALETTE[3]

	local riseHeightStuds = (4.5 + step * 1.0) * DUMMY_RING_SCALE -- 5.4 .. 13.8
	local particleCount = 10 + step * 5 -- 10 .. 45
	local emitterPoints = 6 + math.floor(step * 1.5) -- 6 .. 16
	local ringThicknessStuds = (0.18 + step * 0.042) * DUMMY_RING_SCALE -- 0.216 .. 0.5688
	local pillarCount = 0
	if tier >= 9 then
		pillarCount = 8
	elseif tier >= 7 then
		pillarCount = 6
	elseif tier >= 5 then
		pillarCount = 4
	end
	local hasDoubleRing = tier >= 6
	local durationSec = 0.45 + step * 0.05 -- 0.45 .. 0.80

	if tier >= DUMMY_RING_EXPANSION_START then
		local extra = tier - DUMMY_RING_EXPANSION_START + 1 -- 1..15
		local span = DUMMY_RING_MAX_TIER - DUMMY_RING_EXPANSION_START + 1
		local progress = extra / span
		for _, band in ipairs(DUMMY_RING_EXPANSION_BANDS) do
			if tier >= band.firstTier and tier <= band.lastTier then
				local alpha = (tier - band.firstTier) / (band.lastTier - band.firstTier)
				intensity = band.minIntensity + (band.maxIntensity - band.minIntensity) * alpha
				pillarCount = band.pillarCount
				break
			end
		end
		hasDoubleRing = true
		riseHeightStuds = math.min(17.5, riseHeightStuds + (17.5 - riseHeightStuds) * progress) -- .. 17.5
		particleCount = math.min(60, particleCount + extra) -- .. 60
		emitterPoints = math.min(18, emitterPoints + math.ceil(progress * 2)) -- 17 .. 18
		ringThicknessStuds += 0.15 * progress -- .. 0.7188
		durationSec += 0.15 * progress -- .. 0.95
	end

	if reducedVfx == true then
		particleCount = math.max(4, math.floor(particleCount * 0.4))
		emitterPoints = math.max(4, math.floor(emitterPoints * 0.5))
		pillarCount = math.floor(pillarCount * 0.5)
		hasDoubleRing = false
		durationSec *= 0.8
	end

	return {
		tier = tier,
		ringDiameterStuds = ringDiameterStuds,
		intensity = intensity,
		primaryColor = copyColor(palette.primary),
		secondaryColor = copyColor(palette.secondary),
		riseHeightStuds = riseHeightStuds,
		particleCount = particleCount,
		emitterPoints = emitterPoints,
		ringThicknessStuds = ringThicknessStuds,
		pillarCount = pillarCount,
		hasDoubleRing = hasDoubleRing,
		durationSec = durationSec,
		minCooldownSec = 0.2,
	}
end

-- Computes ground-level Y right beneath a character's feet for floor-emitted ring VFX.
-- Formula: rootY - (rootSizeY * 0.5 + hipHeight) + groundOffset (default 0.15 studs).
-- Falls back safely to rootY - 2.85 + groundOffset if rootSizeY or hipHeight is non-finite/negative.
function VfxContractRules.computeGroundFeetY(
	rootY: number,
	rootSizeY: number?,
	hipHeight: number?,
	groundOffset: number?
): number
	if type(rootY) ~= "number" or rootY ~= rootY or rootY <= -math.huge or rootY >= math.huge then
		return 0
	end
	local offset = 0.15
	if
		type(groundOffset) == "number"
		and groundOffset == groundOffset
		and groundOffset > -math.huge
		and groundOffset < math.huge
	then
		offset = groundOffset
	end
	local sizeOk = type(rootSizeY) == "number" and rootSizeY == rootSizeY and rootSizeY > 0 and rootSizeY < math.huge
	local hipOk = type(hipHeight) == "number" and hipHeight == hipHeight and hipHeight >= 0 and hipHeight < math.huge
	if sizeOk and hipOk then
		return rootY - ((rootSizeY :: number) * 0.5 + (hipHeight :: number)) + offset
	end
	return rootY - 2.85 + offset
end

return VfxContractRules
