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
		-- CombatHit (9)
		entry("VFX_Hit_Normal", "CombatHit", true, 0.4, 0.03),
		entry("VFX_Hit_Crit", "CombatHit", true, 0.55, 0.05),
		entry("VFX_Hit_WeakPoint", "CombatHit", true, 0.6, 0.05),
		entry("VFX_Boss_PartBreak", "CombatHit", true, 1.0, 0.25),
		entry("VFX_Seal_HeadCrown", "CombatHit", true, 1.2, 0),
		entry("VFX_Seal_BackChains", "CombatHit", true, 1.2, 0),
		entry("VFX_Seal_TailShackle", "CombatHit", true, 1.2, 0),
		entry("VFX_Player_Hit", "CombatHit", true, 0.5, 0.1),
		entry("VFX_Player_LaunchDust", "CombatHit", true, 0.8, 0.2),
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
	if breakFxStyle == "HeadCrown" then
		return "VFX_Seal_HeadCrown"
	end
	if breakFxStyle == "BackChains" then
		return "VFX_Seal_BackChains"
	end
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

return VfxContractRules
