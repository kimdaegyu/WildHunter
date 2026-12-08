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
}

export type LoadedCombatData = {
	weaponsByType: { [CombatActionFSM.WeaponType]: WeaponStatsEntry },
	configsByType: { [CombatActionFSM.WeaponType]: CombatActionFSM.CombatConfig },
	masteryDamagePctPerPoint: number,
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
	"Special",
	"Skill1",
	"Skill2",
}

local DEFAULT_CONSTS: { [string]: number } = {
	InputBufferWindowSec = 0.2,
	BaseDodgeCooldownSec = 1.2,
	DodgeIFrameStartSec = 0.05,
	DodgeIFrameEndSec = 0.32,
	DodgeDurationSec = 0.45,
	DodgeMoveDist = 11,
	MasteryDamagePctPerPoint = 1,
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

local function copyModifiers(modifiers: SkillTreeRules.CombatModifiers?): SkillTreeRules.CombatModifiers
	if modifiers == nil then
		return {
			attackSpeedMult = 1,
			chargeTimeMult = 1,
			damageMult = 1,
			dodgeCooldownMult = 1,
			criRateAdd = 0,
			gaugeGainMult = 1,
		}
	end
	local function finiteOr(value: number, fallback: number): number
		if value == value and value > -math.huge and value < math.huge then
			return value
		end
		return fallback
	end
	return {
		attackSpeedMult = finiteOr(modifiers.attackSpeedMult, 1),
		chargeTimeMult = finiteOr(modifiers.chargeTimeMult, 1),
		damageMult = finiteOr(modifiers.damageMult, 1),
		dodgeCooldownMult = finiteOr(modifiers.dodgeCooldownMult, 1),
		criRateAdd = finiteOr(modifiers.criRateAdd, 0),
		gaugeGainMult = finiteOr(modifiers.gaugeGainMult, 1),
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
	moveSlot: CombatActionFSM.MoveSlot
): CleaveSpec
	local maxTargets = 8
	if weaponType == "Greatsword" then
		local wide = moveSlot == "Special" or moveSlot == "Skill2"
		return {
			range = 14,
			halfAngleDeg = if wide then 180 else 75,
			maxTargets = maxTargets,
		}
	end
	if weaponType == "Hammer" then
		local wide = moveSlot == "Special" or moveSlot == "Charge2" or moveSlot == "Skill2"
		return {
			range = 13,
			halfAngleDeg = if wide then 180 else 70,
			maxTargets = maxTargets,
		}
	end
	if weaponType == "DualBlades" then
		local wide = moveSlot == "Special" or moveSlot == "Skill1"
		return {
			range = 11,
			halfAngleDeg = if wide then 180 else 60,
			maxTargets = maxTargets,
		}
	end
	if weaponType == "Staff" then
		local wide = moveSlot == "Special" or moveSlot == "Skill2"
		return {
			range = 32,
			halfAngleDeg = if wide then 180 else 55,
			maxTargets = maxTargets,
		}
	end
	return {
		range = CombatTableLoader.MELEE_REACH,
		halfAngleDeg = 70,
		maxTargets = maxTargets,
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
				weaponsByType[weaponType :: CombatActionFSM.WeaponType] = {
					id = id,
					weaponType = weaponType :: CombatActionFSM.WeaponType,
					nameKey = nameKey,
					baseDamage = baseDamage,
					baseCriRate = baseCriRate,
					gaugeMax = gaugeMax,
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
	}
end

return CombatTableLoader
