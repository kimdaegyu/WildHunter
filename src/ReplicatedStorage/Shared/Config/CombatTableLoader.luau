--!strict
-- Builds CombatActionFSM configs from Weapon, WeaponMove, and Const sheets.
-- Pure Luau: callers pass parsed rows. Optional consts fall back to the M2 defaults.

local loadModule = require :: any
local rulesFolder = if script then (script.Parent.Parent :: any).Rules else nil
local CombatActionFSM = if rulesFolder
	then require(rulesFolder.CombatActionFSM)
	else loadModule("../Rules/CombatActionFSM")
local SkillTreeRules = if rulesFolder
	then require(rulesFolder.SkillTreeRules)
	else loadModule("../Rules/SkillTreeRules")

local CombatTableLoader = {}

export type CombatTablesInput = {
	consts: { { [string]: string } },
	weapons: { { [string]: string } },
	weaponMoves: { { [string]: string } },
}

export type WeaponStatsEntry = {
	id: number,
	weaponType: CombatActionFSM.WeaponType,
	nameKey: string,
	baseDamage: number,
	baseCriRate: number,
	gaugeMax: number,
	fullChargeBuffMult: number, -- from FullChargeBuffMult, default 1.0, clamped >= 1.0
	fullChargeBuffSec: number, -- from FullChargeBuffSec, default 0, clamped >= 0
	fullChargeBuffVfx: string, -- from FullChargeBuffVfx, trimmed string, default ""
}

export type LoadedCombatData = {
	weaponsByType: { [CombatActionFSM.WeaponType]: WeaponStatsEntry },
	configsByType: { [CombatActionFSM.WeaponType]: CombatActionFSM.CombatConfig },
	masteryDamagePctPerPoint: number,
	fieldKillSkillCooldownReduceSec: number, -- ConstDataSheet.FieldKillSkillCooldownReduceSec, default 0.5
	fieldMobHitstopSec: number, -- ConstDataSheet.FieldMobHitstopSec, default 0.025
	fieldCleaveMaxTargetsWide: number, -- ConstDataSheet.FieldCleaveMaxTargetsWide, default 16
	lifestealMaxHealPctOfMaxHp: number, -- ConstDataSheet.LifestealMaxHealPctOfMaxHp, default 0.3, clamp [0, 1]
}

export type CleaveSpec = {
	range: number,
	halfAngleDeg: number,
	maxTargets: number,
}

CombatTableLoader.MELEE_REACH = 14
CombatTableLoader.STAFF_REACH = 32

local MOVE_SLOTS: { CombatActionFSM.MoveSlot } = {
	"Normal1",
	"Normal2",
	"Normal3",
	"Charge1",
	"Charge2",
	"Charge3",
	"Special",
	"Skill1",
	"Skill2",
}

-- MHW precision column defaults (docs/DATA_SCHEMA.md §4) for legacy rows that omit them.
local DEFAULT_HITBOX_RANGE = 10
local DEFAULT_HITBOX_WIDTH_DEG = 90
local DEFAULT_HITSTOP_SEC = 0.03
local HITBOX_SHAPES: { string } = { "Arc", "Box", "Line", "Sphere" }
local SHAKE_PRESETS: { string } = { "None", "Light", "Medium", "Heavy", "Ultra" }
local IMPACT_TYPES: { string } = { "Light", "Heavy", "Launch", "Knockdown" }

local DEFAULT_CONSTS: { [string]: number } = {
	InputBufferWindowSec = 0.2,
	BaseDodgeCooldownSec = 1.2,
	DodgeIFrameStartSec = 0.05,
	DodgeIFrameEndSec = 0.32,
	DodgeDurationSec = 0.45,
	DodgeMoveDist = 15,
	MasteryDamagePctPerPoint = 1,
	FieldKillSkillCooldownReduceSec = 0.5,
	FieldMobHitstopSec = 0.025,
	FieldCleaveMaxTargetsWide = 16,
	LifestealMaxHealPctOfMaxHp = 0.3,
}

local function isWeapon(value: string): boolean
	return value == "Greatsword" or value == "Hammer" or value == "DualBlades" or value == "Staff"
end

local function isSlot(value: string): boolean
	for _, slot in MOVE_SLOTS do
		if slot == value then
			return true
		end
	end
	return false
end

local function readNumber(row: { [string]: string }, key: string): number?
	local value = tonumber(row[key])
	if value == nil or value ~= value or value >= math.huge or value <= -math.huge then
		return nil
	end
	return value
end

local function readNonNegative(row: { [string]: string }, key: string, fallback: number): number
	local value = readNumber(row, key)
	if value == nil or value < 0 then
		return fallback
	end
	return value
end

local function readTrimmed(row: { [string]: string }, key: string, fallback: string): string
	local raw = row[key]
	if type(raw) ~= "string" then
		return fallback
	end
	local trimmed = string.match(raw, "^%s*(.-)%s*$")
	if trimmed == nil or trimmed == "" then
		return fallback
	end
	return trimmed
end

local function wideCleaveCap(wideMaxTargets: number?): number
	local raw = wideMaxTargets
	if raw == nil or raw ~= raw or raw >= math.huge or raw <= -math.huge then
		raw = 16
	end
	return math.max(8, math.floor(raw))
end

local function isWideCleave(weaponType: CombatActionFSM.WeaponType, moveSlot: CombatActionFSM.MoveSlot): boolean
	if moveSlot == "Special" then
		return true
	end
	if weaponType == "Greatsword" or weaponType == "Staff" then
		return moveSlot == "Skill2"
	end
	if weaponType == "Hammer" then
		return moveSlot == "Charge2" or moveSlot == "Skill2"
	end
	if weaponType == "DualBlades" then
		return moveSlot == "Skill1"
	end
	return false
end

local function readEnum<T>(row: { [string]: string }, key: string, allowed: { string }, fallback: T): T
	local raw = row[key]
	if type(raw) == "string" then
		for _, name in allowed do
			if name == raw then
				return raw :: any
			end
		end
	end
	return fallback
end

local function readSlotList(row: { [string]: string }, key: string): { string }
	local list: { string } = {}
	local raw = row[key]
	if type(raw) == "string" then
		for segment in string.gmatch(raw, "[^;]+") do
			local trimmed = string.match(segment, "^%s*(.-)%s*$")
			if trimmed ~= nil and trimmed ~= "" then
				table.insert(list, trimmed)
			end
		end
	end
	if #list == 0 then
		table.insert(list, "Dodge")
	end
	return list
end

local function constValue(rows: { { [string]: string } }, key: string): number
	local fallback = DEFAULT_CONSTS[key]
	for _, row in rows do
		if row.Key == key then
			local value = readNumber(row, "Value")
			if value ~= nil then
				return value
			end
		end
	end
	return fallback
end

local function finiteOr(value: number?, fallback: number): number
	if type(value) == "number" and value == value and value > -math.huge and value < math.huge then
		return value
	end
	return fallback
end

local function copyModifiers(modifiers: SkillTreeRules.CombatModifiers?): SkillTreeRules.CombatModifiers
	-- Nil modifiers keep skills unlocked so legacy callers and Studio sessions without a profile
	-- do not soft-lock E/R. An explicit false from SkillTreeRules.computeModifiers stays locked.
	if modifiers == nil then
		return {
			attackSpeedMult = 1,
			chargeTimeMult = 1,
			damageMult = 1,
			dodgeCooldownMult = 1,
			criRateAdd = 0,
			gaugeGainMult = 1,
			skill1Unlocked = true,
			skill1MoveDistMult = 1,
			skill1CooldownMult = 1,
			skill1DamageMult = 1,
			skill2Unlocked = true,
			skill2RangeMult = 1,
			skill2CooldownMult = 1,
			skill2DamageMult = 1,
			partBreakMult = 1,
			stunMult = 1,
			magicFindBonus = 0,
		}
	end
	return {
		attackSpeedMult = finiteOr(modifiers.attackSpeedMult, 1),
		chargeTimeMult = finiteOr(modifiers.chargeTimeMult, 1),
		damageMult = finiteOr(modifiers.damageMult, 1),
		dodgeCooldownMult = finiteOr(modifiers.dodgeCooldownMult, 1),
		criRateAdd = finiteOr(modifiers.criRateAdd, 0),
		gaugeGainMult = finiteOr(modifiers.gaugeGainMult, 1),
		skill1Unlocked = if type(modifiers.skill1Unlocked) == "boolean" then modifiers.skill1Unlocked else true,
		skill1MoveDistMult = finiteOr(modifiers.skill1MoveDistMult, 1),
		skill1CooldownMult = finiteOr(modifiers.skill1CooldownMult, 1),
		skill1DamageMult = finiteOr(modifiers.skill1DamageMult, 1),
		skill2Unlocked = if type(modifiers.skill2Unlocked) == "boolean" then modifiers.skill2Unlocked else true,
		skill2RangeMult = finiteOr(modifiers.skill2RangeMult, 1),
		skill2CooldownMult = finiteOr(modifiers.skill2CooldownMult, 1),
		skill2DamageMult = finiteOr(modifiers.skill2DamageMult, 1),
		partBreakMult = finiteOr(modifiers.partBreakMult, 1),
		stunMult = finiteOr(modifiers.stunMult, 1),
		magicFindBonus = finiteOr(modifiers.magicFindBonus, 0),
	}
end

function CombatTableLoader.reachFor(weaponType: CombatActionFSM.WeaponType): number
	if weaponType == "Staff" then
		return CombatTableLoader.STAFF_REACH
	end
	return CombatTableLoader.MELEE_REACH
end

function CombatTableLoader.cleaveSpecFor(
	weaponType: CombatActionFSM.WeaponType,
	moveSlot: CombatActionFSM.MoveSlot,
	wideMaxTargets: number?
): CleaveSpec
	local wide = isWideCleave(weaponType, moveSlot)
	local maxTargets = if wide then wideCleaveCap(wideMaxTargets) else 8
	if weaponType == "Greatsword" then
		return {
			range = 14,
			halfAngleDeg = if wide then 180 else 75,
			maxTargets = maxTargets,
		}
	end
	if weaponType == "Hammer" then
		return {
			range = 13,
			halfAngleDeg = if wide then 180 else 70,
			maxTargets = maxTargets,
		}
	end
	if weaponType == "DualBlades" then
		return {
			range = 11,
			halfAngleDeg = if wide then 180 else 60,
			maxTargets = maxTargets,
		}
	end
	if weaponType == "Staff" then
		return {
			range = 32,
			halfAngleDeg = if wide then 180 else 55,
			maxTargets = maxTargets,
		}
	end
	return {
		range = CombatTableLoader.MELEE_REACH,
		halfAngleDeg = 70,
		maxTargets = 8,
	}
end

function CombatTableLoader.build(
	tables: CombatTablesInput,
	modifiers: SkillTreeRules.CombatModifiers?
): LoadedCombatData
	local weaponsByType: { [CombatActionFSM.WeaponType]: WeaponStatsEntry } = {}
	for _, row in tables.weapons do
		local weaponType = row.WeaponType
		local nameKey = row.NameKey
		if type(weaponType) == "string" and isWeapon(weaponType) and type(nameKey) == "string" and nameKey ~= "" then
			local id = readNumber(row, "Id")
			local baseDamage = readNumber(row, "BaseDamage")
			local baseCriRate = readNumber(row, "BaseCriRate")
			local gaugeMax = readNumber(row, "GaugeMax")
			if id ~= nil and baseDamage ~= nil and baseCriRate ~= nil and gaugeMax ~= nil then
				local buffMult = readNumber(row, "FullChargeBuffMult")
				local buffSec = readNumber(row, "FullChargeBuffSec")
				weaponsByType[weaponType :: CombatActionFSM.WeaponType] = {
					id = id,
					weaponType = weaponType :: CombatActionFSM.WeaponType,
					nameKey = nameKey,
					baseDamage = baseDamage,
					baseCriRate = baseCriRate,
					gaugeMax = gaugeMax,
					fullChargeBuffMult = if buffMult == nil then 1 else math.max(1, buffMult),
					fullChargeBuffSec = if buffSec == nil then 0 else math.max(0, buffSec),
					fullChargeBuffVfx = readTrimmed(row, "FullChargeBuffVfx", ""),
				}
			end
		end
	end

	local movesByType: { [CombatActionFSM.WeaponType]: { [CombatActionFSM.MoveSlot]: CombatActionFSM.MoveConfig } } = {}
	for _, row in tables.weaponMoves do
		local weaponType = row.WeaponType
		local moveSlot = row.MoveSlot
		if
			type(weaponType) == "string"
			and type(moveSlot) == "string"
			and isWeapon(weaponType)
			and isSlot(moveSlot)
			and weaponsByType[weaponType :: CombatActionFSM.WeaponType] ~= nil
		then
			local id = readNumber(row, "Id")
			local motionValue = readNumber(row, "MotionValue")
			local stunDamage = readNumber(row, "StunDamage")
			local knockdownDamage = readNumber(row, "KnockdownDamage")
			local partBreakMult = readNumber(row, "PartBreakMult")
			local gaugeDelta = readNumber(row, "GaugeDelta")
			local chargeSec = readNumber(row, "ChargeSec")
			local cooldownSec = readNumber(row, "CooldownSec")
			local attackMoveDist = readNumber(row, "AttackMoveDist")
			local hitStartSec = readNumber(row, "HitStartSec")
			local hitEndSec = readNumber(row, "HitEndSec")
			local comboWindowSec = readNumber(row, "ComboWindowSec")
			local dodgeCancelSec = readNumber(row, "DodgeCancelSec")
			local recoveryEndSec = readNumber(row, "RecoveryEndSec")
			if
				id ~= nil
				and motionValue ~= nil
				and stunDamage ~= nil
				and knockdownDamage ~= nil
				and partBreakMult ~= nil
				and gaugeDelta ~= nil
				and chargeSec ~= nil
				and cooldownSec ~= nil
				and attackMoveDist ~= nil
				and hitStartSec ~= nil
				and hitEndSec ~= nil
				and comboWindowSec ~= nil
				and dodgeCancelSec ~= nil
				and recoveryEndSec ~= nil
			then
				local typedWeapon = weaponType :: CombatActionFSM.WeaponType
				local typedSlot = moveSlot :: CombatActionFSM.MoveSlot
				local bucket = movesByType[typedWeapon]
				if bucket == nil then
					bucket = {}
					movesByType[typedWeapon] = bucket
				end
				local clip = row.AnimClipName
				local moveStartSec = readNonNegative(row, "MoveStartSec", 0)
				local moveEndSec = readNonNegative(row, "MoveEndSec", hitEndSec)
				if moveEndSec <= moveStartSec then
					moveStartSec = 0
					moveEndSec = hitEndSec
				end
				bucket[typedSlot] = {
					id = id,
					weaponType = typedWeapon,
					moveSlot = typedSlot,
					motionValue = motionValue,
					stunDamage = stunDamage,
					knockdownDamage = knockdownDamage,
					partBreakMult = partBreakMult,
					gaugeDelta = gaugeDelta,
					chargeSec = chargeSec,
					cooldownSec = cooldownSec,
					attackMoveDist = attackMoveDist,
					hitStartSec = hitStartSec,
					hitEndSec = hitEndSec,
					comboWindowSec = comboWindowSec,
					dodgeCancelSec = dodgeCancelSec,
					recoveryEndSec = recoveryEndSec,
					animClipName = if type(clip) == "string" then clip else "",
					chargeLevel = math.floor(readNonNegative(row, "ChargeLevel", 0)),
					overchargeSec = readNonNegative(row, "OverchargeSec", 0),
					overchargeMult = readNonNegative(row, "OverchargeMult", 1),
					moveStartSec = moveStartSec,
					moveEndSec = moveEndSec,
					hitboxShape = readEnum(row, "HitboxShape", HITBOX_SHAPES, "Arc" :: CombatActionFSM.HitboxShape),
					hitboxRange = readNonNegative(row, "HitboxRange", DEFAULT_HITBOX_RANGE),
					hitboxWidthDeg = readNonNegative(row, "HitboxWidthDeg", DEFAULT_HITBOX_WIDTH_DEG),
					hitCount = math.max(1, math.floor(readNonNegative(row, "HitCount", 1))),
					superArmorStartSec = readNonNegative(row, "SuperArmorStartSec", 0),
					superArmorEndSec = readNonNegative(row, "SuperArmorEndSec", 0),
					superArmorDmgMult = readNonNegative(row, "SuperArmorDmgMult", 1),
					hitstopSec = readNonNegative(row, "HitstopSec", DEFAULT_HITSTOP_SEC),
					cameraShakePreset = readEnum(
						row,
						"CameraShakePreset",
						SHAKE_PRESETS,
						"Light" :: CombatActionFSM.CameraShakePreset
					),
					impactType = readEnum(row, "ImpactType", IMPACT_TYPES, "Light" :: CombatActionFSM.MoveImpactType),
					knockbackDist = readNonNegative(row, "KnockbackDist", 0),
					launchHeight = readNonNegative(row, "LaunchHeight", 0),
					cancelToSlots = readSlotList(row, "CancelToSlots"),
					lifestealPct = math.clamp(readNonNegative(row, "LifestealPct", 0), 0, 1),
				}
			end
		end
	end

	local sharedModifiers = copyModifiers(modifiers)
	local configsByType: { [CombatActionFSM.WeaponType]: CombatActionFSM.CombatConfig } = {}
	for weaponType, stats in weaponsByType do
		configsByType[weaponType] = {
			weaponType = weaponType,
			gaugeMax = stats.gaugeMax,
			moves = movesByType[weaponType] or {},
			modifiers = {
				attackSpeedMult = sharedModifiers.attackSpeedMult,
				chargeTimeMult = sharedModifiers.chargeTimeMult,
				damageMult = sharedModifiers.damageMult,
				dodgeCooldownMult = sharedModifiers.dodgeCooldownMult,
				criRateAdd = sharedModifiers.criRateAdd,
				gaugeGainMult = sharedModifiers.gaugeGainMult,
				skill1Unlocked = sharedModifiers.skill1Unlocked,
				skill1MoveDistMult = sharedModifiers.skill1MoveDistMult,
				skill1CooldownMult = sharedModifiers.skill1CooldownMult,
				skill1DamageMult = sharedModifiers.skill1DamageMult,
				skill2Unlocked = sharedModifiers.skill2Unlocked,
				skill2RangeMult = sharedModifiers.skill2RangeMult,
				skill2CooldownMult = sharedModifiers.skill2CooldownMult,
				skill2DamageMult = sharedModifiers.skill2DamageMult,
				partBreakMult = sharedModifiers.partBreakMult,
				stunMult = sharedModifiers.stunMult,
				magicFindBonus = sharedModifiers.magicFindBonus,
			},
			inputBufferWindowSec = constValue(tables.consts, "InputBufferWindowSec"),
			baseDodgeCooldownSec = constValue(tables.consts, "BaseDodgeCooldownSec"),
			dodgeIFrameStartSec = constValue(tables.consts, "DodgeIFrameStartSec"),
			dodgeIFrameEndSec = constValue(tables.consts, "DodgeIFrameEndSec"),
			dodgeDurationSec = constValue(tables.consts, "DodgeDurationSec"),
			dodgeMoveDist = constValue(tables.consts, "DodgeMoveDist"),
		}
	end

	return {
		weaponsByType = weaponsByType,
		configsByType = configsByType,
		masteryDamagePctPerPoint = constValue(tables.consts, "MasteryDamagePctPerPoint"),
		fieldKillSkillCooldownReduceSec = constValue(tables.consts, "FieldKillSkillCooldownReduceSec"),
		fieldMobHitstopSec = constValue(tables.consts, "FieldMobHitstopSec"),
		fieldCleaveMaxTargetsWide = constValue(tables.consts, "FieldCleaveMaxTargetsWide"),
		lifestealMaxHealPctOfMaxHp = math.clamp(constValue(tables.consts, "LifestealMaxHealPctOfMaxHp"), 0, 1),
	}
end

return CombatTableLoader
