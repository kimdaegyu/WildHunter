--!strict
-- Authoritative combat hit checks for the training dummy. Inputs are never mutated.
-- Shared rules resolve through script ancestry in Roblox and relative requires under Lune.

local loadModule = require :: any
local gameRoot = if script then script.Parent.Parent.Parent.Parent :: any else nil
local rulesFolder = if gameRoot then gameRoot.ReplicatedStorage.Shared.Rules else nil
local configFolder = if gameRoot then gameRoot.ReplicatedStorage.Shared.Config else nil

local CombatActionFSM = if rulesFolder
	then require(rulesFolder.CombatActionFSM)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/CombatActionFSM")
local SoftAimRules = if rulesFolder
	then require(rulesFolder.SoftAimRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/SoftAimRules")
local DamageRules = if rulesFolder
	then require(rulesFolder.DamageRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/DamageRules")
local EquipmentAffixRules = if rulesFolder
	then require(rulesFolder.EquipmentAffixRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/EquipmentAffixRules")
local CombatTableLoader = if configFolder
	then require(configFolder.CombatTableLoader)
	else loadModule("../../../ReplicatedStorage/Shared/Config/CombatTableLoader")

local CombatSessionDomain = {}

export type CombatantState = {
	weaponType: CombatActionFSM.WeaponType,
	combatGauge: number,
	lastMoveAt: number,
	dodgeCooldownEnd: number,
	skill1CooldownEnd: number,
	skill2CooldownEnd: number,
	lastAttackSerial: number,
	consumedHitTicks: { [number]: boolean },
	fullChargeBuffUntil: number, -- 0 when inactive
	fullChargeBuffMult: number, -- 1 when inactive
	fullChargeBuffVfx: string, -- "" when inactive
	specialPaidSerial: number, -- -1 when no Special cost has been charged
}

export type SpecialStartResult = { accepted: boolean, reason: string?, nextState: CombatantState }

export type TempShieldState = {
	amount: number,
	expiresAt: number,
}

export type IncomingDamageResult = {
	mitigatedDamage: number,
	shieldAbsorbed: number,
	hpDamage: number,
	nextShield: TempShieldState?,
}

export type SpecialHealResult = {
	hpHealed: number,
	shieldGranted: number,
	nextShield: TempShieldState?,
}

export type CombatEquipmentStats = {
	totalDamage: number,
	criRate: number,
	critDamageAdd: number?,
	stunMult: number?,
	partBreakMult: number?,
	gaugeGainMult: number?,
	useStarterWeaponFloor: boolean?,
	skill1Unlocked: boolean?,
	skill2Unlocked: boolean?,
	skill1DamageMult: number?,
	skill2DamageMult: number?,
	skill1CooldownMult: number?,
	skill2CooldownMult: number?,
	skill2RangeMult: number?,
	skill1MoveDistMult: number?,
	skillPartBreakMult: number?,
	skillStunMult: number?,
	specialDamagePct: number?,
	knockdownPct: number?,
	overdriveDurationPct: number?,
	bossDamagePct: number?,
	focusMaxPerkActive: boolean?,
	skillHealBonusMult: number?,
	skillHealMaxPerkActive: boolean?,
	energyGainMaxPerkActive: boolean?,
}

export type HitValidationInput = {
	weaponType: CombatActionFSM.WeaponType,
	moveSlot: CombatActionFSM.MoveSlot,
	attackerPos: SoftAimRules.Vec2,
	targetPos: SoftAimRules.Vec2,
	masteryPoints: number,
	targetDefense: number?,
	targetHasIFrame: boolean?,
	targetIsBossOrElite: boolean?,
	now: number,
	critRoll: number,
	equipmentStats: CombatEquipmentStats?,
	chargeDamageMult: number?,
	attackSerial: number?,
	hitIndex: number?,
}

export type HitValidationResult = {
	accepted: boolean,
	reason: string?,
	nextState: CombatantState,
	damage: number,
	isCritical: boolean,
	evaded: boolean,
	stunDamage: number,
	knockdownDamage: number,
	partBreakDamage: number,
	hitstopSec: number,
	cameraShakePreset: string,
	impactType: string,
	knockbackDist: number,
	launchHeight: number,
	fullChargeBuffTriggered: boolean, -- true when THIS hit activated/refreshed the full-charge buff
	fullChargeBuffApplied: boolean, -- true when THIS hit's damage was multiplied by an active buff
	fullChargeBuffMult: number, -- active multiplier after resolving this hit (1 when inactive)
	fullChargeBuffUntil: number, -- expiry timestamp after resolving this hit (0 when inactive)
	fullChargeBuffVfx: string, -- active VFX name after resolving this hit ("" when inactive)
	isOverdriveFinish: boolean, -- true when moveSlot == "Special" and fullChargeBuffApplied == true
	lifestealHeal: number, -- Special HP restore from resolved swing damage * LifestealPct (runtime uses actual HP lost)
}

local function isWeapon(value: string): boolean
	return value == "Greatsword" or value == "Hammer" or value == "DualBlades" or value == "Staff"
end

local function isSlot(value: string): boolean
	return value == "Normal1"
		or value == "Normal2"
		or value == "Normal3"
		or value == "Charge1"
		or value == "Charge2"
		or value == "Charge3"
		or value == "Special"
		or value == "Skill1"
		or value == "Skill2"
end

local function isFinite(value: number?): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function finiteNonNeg(value: number?, fallback: number): number
	if not isFinite(value) or (value :: number) < 0 then
		return fallback
	end
	return value :: number
end

local function optionalMult(value: number?, fallback: number): number
	local mult = finiteNonNeg(value, fallback)
	if mult <= 0 then
		return fallback
	end
	return mult
end

local function finiteOr(value: number?, fallback: number): number
	if not isFinite(value) then
		return fallback
	end
	return value :: number
end

local function boostedTen(value: number): number
	if not isFinite(value) or value <= 0 then
		return 0
	end
	local scaled = value * 1.1
	if not isFinite(scaled) or scaled <= 0 then
		return 0
	end
	return math.floor(scaled + 0.5)
end

local function activeShield(shield: TempShieldState?, now: number): TempShieldState?
	if shield == nil or not isFinite(shield.amount) or shield.amount <= 0 or not isFinite(shield.expiresAt) then
		return nil
	end
	if not isFinite(now) or now >= shield.expiresAt then
		return nil
	end
	return {
		amount = shield.amount,
		expiresAt = shield.expiresAt,
	}
end

local function skillLocked(moveSlot: string, equipment: CombatEquipmentStats?): boolean
	if equipment == nil then
		return false
	end
	if moveSlot == "Skill1" then
		return equipment.skill1Unlocked == false
	end
	if moveSlot == "Skill2" then
		return equipment.skill2Unlocked == false
	end
	return false
end

local function finiteOutput(value: number): number
	if not isFinite(value) or value < 0 then
		return 0
	end
	return value
end

local function copyTicks(source: { [number]: boolean }?): { [number]: boolean }
	local copy: { [number]: boolean } = {}
	if type(source) == "table" then
		for index, used in source do
			if used == true and type(index) == "number" then
				copy[index] = true
			end
		end
	end
	return copy
end

local function serialOf(state: CombatantState): number
	local serial = state.lastAttackSerial
	if type(serial) ~= "number" or serial ~= serial or serial >= math.huge or serial <= -math.huge then
		return 0
	end
	return serial
end

local function hasConsumedTick(state: CombatantState): boolean
	local ticks = state.consumedHitTicks
	if type(ticks) ~= "table" then
		return false
	end
	for _, used in ticks do
		if used == true then
			return true
		end
	end
	return false
end

local function buffUntilOf(state: CombatantState): number
	local value = state.fullChargeBuffUntil
	if not isFinite(value) then
		return 0
	end
	return value
end

local function buffMultOf(state: CombatantState): number
	local value = state.fullChargeBuffMult
	if not isFinite(value) or value < 1 then
		return 1
	end
	return value
end

local function buffVfxOf(state: CombatantState): string
	local value = state.fullChargeBuffVfx
	if type(value) ~= "string" then
		return ""
	end
	return value
end

local function paidSerialOf(state: CombatantState): number
	local serial = state.specialPaidSerial
	if type(serial) ~= "number" or serial ~= serial or serial >= math.huge or serial <= -math.huge then
		return -1
	end
	return serial
end

local function copyState(state: CombatantState): CombatantState
	return {
		weaponType = state.weaponType,
		combatGauge = state.combatGauge,
		lastMoveAt = state.lastMoveAt,
		dodgeCooldownEnd = state.dodgeCooldownEnd,
		skill1CooldownEnd = state.skill1CooldownEnd,
		skill2CooldownEnd = state.skill2CooldownEnd,
		lastAttackSerial = serialOf(state),
		consumedHitTicks = copyTicks(state.consumedHitTicks),
		fullChargeBuffUntil = buffUntilOf(state),
		fullChargeBuffMult = buffMultOf(state),
		fullChargeBuffVfx = buffVfxOf(state),
		specialPaidSerial = paidSerialOf(state),
	}
end

local function reject(state: CombatantState, reason: string): HitValidationResult
	return {
		accepted = false,
		reason = reason,
		nextState = copyState(state),
		damage = 0,
		isCritical = false,
		evaded = false,
		stunDamage = 0,
		knockdownDamage = 0,
		partBreakDamage = 0,
		hitstopSec = 0,
		cameraShakePreset = "None",
		impactType = "Light",
		knockbackDist = 0,
		launchHeight = 0,
		fullChargeBuffTriggered = false,
		fullChargeBuffApplied = false,
		fullChargeBuffMult = 1,
		fullChargeBuffUntil = 0,
		fullChargeBuffVfx = "",
		isOverdriveFinish = false,
		lifestealHeal = 0,
	}
end

function CombatSessionDomain.resolvePlayerIncomingDamage(
	rawDamage: number,
	defense: number,
	defenseConstantK: number?,
	shield: TempShieldState?,
	now: number
): IncomingDamageResult
	local kept = activeShield(shield, now)
	if not isFinite(rawDamage) or rawDamage <= 0 then
		return {
			mitigatedDamage = 0,
			shieldAbsorbed = 0,
			hpDamage = 0,
			nextShield = kept,
		}
	end
	local constantK = if isFinite(defenseConstantK) and (defenseConstantK :: number) > 0 then defenseConstantK else 250
	local mitigated =
		math.max(1, math.floor(rawDamage * EquipmentAffixRules.computeDefenseMultiplier(defense, constantK) + 0.5))
	if kept == nil then
		return {
			mitigatedDamage = mitigated,
			shieldAbsorbed = 0,
			hpDamage = mitigated,
			nextShield = nil,
		}
	end
	local absorbed = math.min(kept.amount, mitigated)
	local remaining = kept.amount - absorbed
	return {
		mitigatedDamage = mitigated,
		shieldAbsorbed = absorbed,
		hpDamage = mitigated - absorbed,
		nextShield = if remaining > 0 then { amount = remaining, expiresAt = kept.expiresAt } else nil,
	}
end

function CombatSessionDomain.stepEnergyRegen(
	state: CombatantState,
	gaugeMax: number,
	energyMaxPerkActive: boolean,
	inCombat: boolean,
	dt: number
): CombatantState
	local nextState = copyState(state)
	if
		energyMaxPerkActive ~= true
		or inCombat ~= true
		or not isFinite(dt)
		or dt <= 0
		or not isFinite(gaugeMax)
		or gaugeMax <= 0
	then
		return nextState
	end
	local current = nextState.combatGauge
	if not isFinite(current) or current < 0 then
		current = 0
	end
	local gained = current + (2 * dt)
	if not isFinite(gained) then
		return nextState
	end
	nextState.combatGauge = math.clamp(gained, 0, gaugeMax)
	return nextState
end

function CombatSessionDomain.computeSpecialHealAndShield(
	actualHpLost: number,
	lifestealPct: number?,
	evaded: boolean?,
	currentHp: number,
	maxHp: number,
	maxHealPctOfMaxHp: number,
	hitCount: number,
	skillHealBonusMult: number?,
	maxPerkActive: boolean?,
	existingShield: TempShieldState?,
	now: number
): SpecialHealResult
	local healMult = math.max(1, finiteOr(skillHealBonusMult, 1))
	local safeMaxHp = if isFinite(maxHp) and maxHp > 0 then maxHp else 0
	local safeCurrent = if isFinite(currentHp) and currentHp > 0 then currentHp else 0
	local hits = hitCount
	if not isFinite(hits) or hits < 1 then
		hits = 1
	else
		hits = math.max(1, math.floor(hits))
	end
	local baseRaw = CombatSessionDomain.computeSpecialLifesteal("Special", actualHpLost, lifestealPct, evaded)
	local rawHeal = baseRaw * healMult
	if not isFinite(rawHeal) or rawHeal < 0 then
		rawHeal = 0
	end
	local pct = if isFinite(maxHealPctOfMaxHp) then math.clamp(maxHealPctOfMaxHp, 0, 1) else 0
	local tickCap = (safeMaxHp * pct * healMult) / hits
	if not isFinite(tickCap) or tickCap < 0 then
		tickCap = 0
	end
	local cappedRaw = math.min(rawHeal, tickCap)
	local missing = math.max(0, safeMaxHp - safeCurrent)
	local hpHealed = math.min(cappedRaw, missing)
	if not isFinite(hpHealed) or hpHealed < 0 then
		hpHealed = 0
	end
	local kept = activeShield(existingShield, now)
	local activeAmount = if kept ~= nil then kept.amount else 0
	local shieldGranted = 0
	local nextShield = kept
	if maxPerkActive == true and cappedRaw > missing and safeMaxHp > 0 and isFinite(now) then
		local overheal = cappedRaw - missing
		local shieldCap = safeMaxHp * 0.25
		local shieldAdd = overheal * 0.50
		if not isFinite(shieldAdd) or shieldAdd < 0 then
			shieldAdd = 0
		end
		local newAmount = math.min(shieldCap, activeAmount + shieldAdd)
		if not isFinite(newAmount) or newAmount < 0 then
			newAmount = 0
		end
		shieldGranted = math.max(0, newAmount - activeAmount)
		nextShield = if newAmount > 0 then { amount = newAmount, expiresAt = now + 8.0 } else nil
	end
	return {
		hpHealed = hpHealed,
		shieldGranted = shieldGranted,
		nextShield = nextShield,
	}
end

function CombatSessionDomain.computeSpecialLifesteal(
	moveSlot: string,
	damage: number,
	lifestealPct: number?,
	evaded: boolean?
): number
	if moveSlot ~= "Special" or evaded == true then
		return 0
	end
	if not isFinite(damage) or damage <= 0 then
		return 0
	end
	local pct = lifestealPct
	if not isFinite(pct) or (pct :: number) <= 0 then
		return 0
	end
	pct = math.clamp(pct :: number, 0, 1)
	local heal = damage * (pct :: number)
	if not isFinite(heal) or heal <= 0 then
		return 0
	end
	return heal
end

-- HP actually removed from a target. Overkill past remaining HP is ignored.
function CombatSessionDomain.actualHpLost(remainingHp: number, incomingDamage: number): number
	if not isFinite(remainingHp) or remainingHp <= 0 then
		return 0
	end
	if not isFinite(incomingDamage) or incomingDamage <= 0 then
		return 0
	end
	return math.min(remainingHp, incomingDamage)
end

-- Sum of finite HP-lost values greater than 0.
function CombatSessionDomain.sumActualHpLost(values: { number }): number
	if type(values) ~= "table" then
		return 0
	end
	local total = 0
	for _, value in values do
		if isFinite(value) and value > 0 then
			total += value
		end
	end
	if not isFinite(total) or total <= 0 then
		return 0
	end
	return total
end

local function badPosition(pos: SoftAimRules.Vec2?): boolean
	if pos == nil then
		return true
	end
	return not isFinite(pos.x) or not isFinite(pos.z)
end

function CombatSessionDomain.createState(weaponType: CombatActionFSM.WeaponType?): CombatantState
	local resolved: CombatActionFSM.WeaponType = "Greatsword"
	if weaponType ~= nil and isWeapon(weaponType) then
		resolved = weaponType
	end
	return {
		weaponType = resolved,
		combatGauge = 0,
		lastMoveAt = 0,
		dodgeCooldownEnd = 0,
		skill1CooldownEnd = 0,
		skill2CooldownEnd = 0,
		lastAttackSerial = 0,
		consumedHitTicks = {},
		fullChargeBuffUntil = 0,
		fullChargeBuffMult = 1,
		fullChargeBuffVfx = "",
		specialPaidSerial = -1,
	}
end

function CombatSessionDomain.switchWeapon(state: CombatantState, weaponType: string): (boolean, CombatantState | string)
	if not isWeapon(weaponType) then
		return false, "InvalidWeapon"
	end
	local nextState = copyState(state)
	if nextState.weaponType ~= weaponType then
		nextState.weaponType = weaponType :: CombatActionFSM.WeaponType
		nextState.combatGauge = 0
	end
	nextState.fullChargeBuffUntil = 0
	nextState.fullChargeBuffMult = 1
	nextState.fullChargeBuffVfx = ""
	nextState.specialPaidSerial = -1
	return true, nextState
end

-- Charges the Special cost at the moment of use. Rejects with "InsufficientGauge" when
-- state.combatGauge < |move.gaugeDelta|, "InvalidMove" when the weapon has no Special, and
-- "InvalidHitTick" for non-finite attackSerial. On success: combatGauge -= cost (floor 0),
-- specialPaidSerial = attackSerial. Re-sending the same attackSerial is a no-op accept
-- (never double charges).
function CombatSessionDomain.startSpecial(
	state: CombatantState,
	data: CombatTableLoader.LoadedCombatData,
	attackSerial: number,
	freeSpecial: boolean?
): SpecialStartResult
	if not isFinite(attackSerial) then
		return {
			accepted = false,
			reason = "InvalidHitTick",
			nextState = copyState(state),
		}
	end
	local config = data.configsByType[state.weaponType]
	local move = if config ~= nil then config.moves.Special else nil
	if move == nil then
		return {
			accepted = false,
			reason = "InvalidMove",
			nextState = copyState(state),
		}
	end
	if paidSerialOf(state) == attackSerial then
		return {
			accepted = true,
			reason = nil,
			nextState = copyState(state),
		}
	end
	local cost = math.abs(move.gaugeDelta)
	if not isFinite(cost) then
		cost = 0
	end
	local waived = freeSpecial == true
	if not waived and state.combatGauge < cost then
		return {
			accepted = false,
			reason = "InsufficientGauge",
			nextState = copyState(state),
		}
	end
	local nextState = copyState(state)
	if not waived then
		nextState.combatGauge = math.max(0, state.combatGauge - cost)
	end
	nextState.specialPaidSerial = attackSerial
	return {
		accepted = true,
		reason = nil,
		nextState = nextState,
	}
end

function CombatSessionDomain.validateAndResolveHit(
	state: CombatantState,
	data: CombatTableLoader.LoadedCombatData,
	input: HitValidationInput
): HitValidationResult
	local weaponType = state.weaponType
	local stats = data.weaponsByType[weaponType]
	local config = data.configsByType[weaponType]
	local moveSlot = input.moveSlot
	if
		stats == nil
		or config == nil
		or input.weaponType ~= weaponType
		or not isWeapon(input.weaponType)
		or not isSlot(moveSlot)
	then
		return reject(state, "InvalidMove")
	end
	local move = config.moves[moveSlot]
	if move == nil then
		return reject(state, "InvalidMove")
	end
	if skillLocked(moveSlot, input.equipmentStats) then
		return reject(state, "SkillLocked")
	end
	if badPosition(input.attackerPos) or badPosition(input.targetPos) or not isFinite(input.now) then
		return reject(state, "BadPosition")
	end

	local dx = input.attackerPos.x - input.targetPos.x
	local dz = input.attackerPos.z - input.targetPos.z
	local distance = math.sqrt(dx * dx + dz * dz)
	local reach = CombatTableLoader.reachFor(weaponType)
	if moveSlot == "Skill2" then
		local hitbox = move.hitboxRange
		if isFinite(hitbox) and (hitbox :: number) > 0 then
			local rangeMult = 1
			if input.equipmentStats ~= nil then
				rangeMult = optionalMult(input.equipmentStats.skill2RangeMult, 1)
			end
			reach = (hitbox :: number) * rangeMult
		end
	end
	if distance > reach then
		return reject(state, "OutOfRange")
	end

	local attackSerial = input.attackSerial
	local hitIndex = input.hitIndex
	local serialProvided = attackSerial ~= nil
	local indexProvided = hitIndex ~= nil
	if serialProvided ~= indexProvided then
		return reject(state, "InvalidHitTick")
	end
	local hitCount = move.hitCount
	if type(hitCount) ~= "number" or hitCount ~= hitCount or hitCount < 1 or hitCount >= math.huge then
		hitCount = 1
	else
		hitCount = math.floor(hitCount)
	end
	local useTicks = serialProvided and indexProvided
	local tickIndex = 0
	if useTicks then
		if
			type(attackSerial) ~= "number"
			or attackSerial ~= attackSerial
			or attackSerial >= math.huge
			or attackSerial <= -math.huge
		then
			return reject(state, "InvalidHitTick")
		end
		if
			type(hitIndex) ~= "number"
			or hitIndex ~= hitIndex
			or hitIndex < 1
			or hitIndex > hitCount
			or hitIndex ~= math.floor(hitIndex)
		then
			return reject(state, "InvalidHitTick")
		end
		tickIndex = hitIndex
		local ticks = state.consumedHitTicks
		if serialOf(state) == attackSerial and type(ticks) == "table" and ticks[tickIndex] == true then
			return reject(state, "DuplicateHitTick")
		end
	end
	local continuingSerial = useTicks and serialOf(state) == (attackSerial :: number) and hasConsumedTick(state)
	local specialAlreadyPaid = useTicks and moveSlot == "Special" and paidSerialOf(state) == (attackSerial :: number)

	if not continuingSerial then
		if moveSlot == "Special" and not specialAlreadyPaid then
			local cost = math.abs(move.gaugeDelta)
			if state.combatGauge < cost then
				return reject(state, "InsufficientGauge")
			end
		end
		if moveSlot == "Skill1" and input.now < state.skill1CooldownEnd then
			return reject(state, "Cooldown")
		end
		if moveSlot == "Skill2" and input.now < state.skill2CooldownEnd then
			return reject(state, "Cooldown")
		end
	end

	-- MasteryMult is permanently removed (1.0x).
	local baseAttack = stats.baseDamage
	local idlePowerMultiplier = 1
	local effectiveCriRate = stats.baseCriRate
	local critMultiplier: number? = nil
	local stunMult = 1
	local knockdownMult = 1
	local overdriveDurationMult = 1
	local bossDamageMult = 1
	local partBreakStatMult = 1
	local gaugeGainMult = config.modifiers.gaugeGainMult
	local skillMotionMult = 1
	local skillCooldownMult = 1
	local equipment = input.equipmentStats
	if equipment ~= nil then
		local totalDamage = finiteNonNeg(equipment.totalDamage, 0)
		if equipment.useStarterWeaponFloor == true then
			baseAttack = math.max(totalDamage, stats.baseDamage)
		else
			baseAttack = totalDamage
		end
		idlePowerMultiplier = 1
		effectiveCriRate = math.clamp(finiteNonNeg(equipment.criRate, 0), 0, 1)
		critMultiplier = 1.5 + finiteNonNeg(equipment.critDamageAdd, 0)
		stunMult = finiteNonNeg(equipment.stunMult, 1) * optionalMult(equipment.skillStunMult, 1)
		knockdownMult = 1 + finiteNonNeg(equipment.knockdownPct, 0)
		overdriveDurationMult = 1 + finiteNonNeg(equipment.overdriveDurationPct, 0)
		if input.targetIsBossOrElite == true then
			bossDamageMult = 1 + finiteNonNeg(equipment.bossDamagePct, 0)
		end
		partBreakStatMult = finiteNonNeg(equipment.partBreakMult, 1) * optionalMult(equipment.skillPartBreakMult, 1)
		gaugeGainMult = finiteNonNeg(equipment.gaugeGainMult, config.modifiers.gaugeGainMult)
		if moveSlot == "Skill1" then
			skillMotionMult = optionalMult(equipment.skill1DamageMult, 1)
			skillCooldownMult = optionalMult(equipment.skill1CooldownMult, 1)
		elseif moveSlot == "Skill2" then
			skillMotionMult = optionalMult(equipment.skill2DamageMult, 1)
			skillCooldownMult = optionalMult(equipment.skill2CooldownMult, 1)
		elseif moveSlot == "Special" then
			skillMotionMult = 1 + finiteNonNeg(equipment.specialDamagePct, 0)
		end
	end
	local critRoll = input.critRoll
	local isCritical = isFinite(critRoll) and critRoll < effectiveCriRate
	local chargeMult = 1
	local rawChargeMult = input.chargeDamageMult
	if isFinite(rawChargeMult) and (rawChargeMult :: number) > 0 then
		chargeMult = math.clamp(rawChargeMult :: number, 0.1, 2.0)
	end
	local tickScale = if useTicks and hitCount > 1 then hitCount else 1
	local hit = DamageRules.calculateHit({
		baseAttack = baseAttack,
		motionValue = move.motionValue * chargeMult * skillMotionMult * bossDamageMult / tickScale,
		idlePowerMultiplier = idlePowerMultiplier,
		isCritical = isCritical,
		critMultiplier = critMultiplier,
		targetDefense = input.targetDefense,
		targetHasIFrame = input.targetHasIFrame,
	})

	local nextState = copyState(state)
	nextState.lastMoveAt = input.now
	if not continuingSerial then
		if move.gaugeDelta < 0 then
			if not specialAlreadyPaid then
				nextState.combatGauge = math.max(0, state.combatGauge - math.abs(move.gaugeDelta))
			end
		elseif not hit.evaded then
			local gainMult = gaugeGainMult
			if not isFinite(gainMult) or gainMult < 0 then
				gainMult = 1
			end
			local gaugeMax = stats.gaugeMax
			if not isFinite(gaugeMax) or gaugeMax < 0 then
				gaugeMax = 0
			end
			local gained = state.combatGauge + move.gaugeDelta * gainMult
			if not isFinite(gained) then
				gained = state.combatGauge
			end
			nextState.combatGauge = math.clamp(gained, 0, gaugeMax)
		end
		if moveSlot == "Skill1" then
			nextState.skill1CooldownEnd = input.now + math.max(0, move.cooldownSec * skillCooldownMult)
		elseif moveSlot == "Skill2" then
			nextState.skill2CooldownEnd = input.now + math.max(0, move.cooldownSec * skillCooldownMult)
		end
	end
	if useTicks then
		local ticks = if serialOf(state) == (attackSerial :: number) then copyTicks(state.consumedHitTicks) else {}
		ticks[tickIndex] = true
		nextState.lastAttackSerial = attackSerial :: number
		nextState.consumedHitTicks = ticks
	end

	local movePartBreak = move.partBreakMult
	if not isFinite(movePartBreak) then
		movePartBreak = 1
	end
	local stunDamage = 0
	local knockdownDamage = 0
	local partBreakDamage = 0
	if not hit.evaded then
		stunDamage = finiteOutput(move.stunDamage * stunMult / tickScale)
		knockdownDamage = finiteOutput(move.knockdownDamage * knockdownMult / tickScale)
		partBreakDamage = finiteOutput(hit.damage * movePartBreak * partBreakStatMult)
	end

	local hitstopSec = 0
	local cameraShakePreset = "None"
	local impactType = "Light"
	local knockbackDist = 0
	local launchHeight = 0
	if not hit.evaded then
		hitstopSec = finiteNonNeg(move.hitstopSec, 0.03)
		cameraShakePreset = move.cameraShakePreset or "Light"
		impactType = move.impactType or "Light"
		knockbackDist = finiteNonNeg(move.knockbackDist, 0)
		launchHeight = finiteNonNeg(move.launchHeight, 0)
	end

	local damage = hit.damage
	local isMaxCharge = CombatActionFSM.isMaxChargeSlot(config, moveSlot)
	local buffActive = not isMaxCharge
		and nextState.fullChargeBuffUntil > input.now
		and nextState.fullChargeBuffMult > 1
	local fullChargeBuffApplied = false
	local isOverdriveFinish = false
	if buffActive and not hit.evaded then
		damage = finiteOutput(damage * nextState.fullChargeBuffMult)
		partBreakDamage = finiteOutput(partBreakDamage * nextState.fullChargeBuffMult)
		fullChargeBuffApplied = true
		if moveSlot == "Special" then
			isOverdriveFinish = true
		end
	end

	local fullChargeBuffTriggered = false
	local weaponBuffSec = finiteNonNeg(stats.fullChargeBuffSec, 0) * overdriveDurationMult
	local weaponBuffMult = stats.fullChargeBuffMult
	if not isFinite(weaponBuffMult) or weaponBuffMult < 1 then
		weaponBuffMult = 1
	end
	local weaponBuffVfx = if type(stats.fullChargeBuffVfx) == "string" then stats.fullChargeBuffVfx else ""
	if isMaxCharge and not hit.evaded and weaponBuffSec > 0 and weaponBuffMult > 1 then
		nextState.fullChargeBuffUntil = input.now + weaponBuffSec
		nextState.fullChargeBuffMult = weaponBuffMult
		nextState.fullChargeBuffVfx = weaponBuffVfx
		fullChargeBuffTriggered = true
	end
	if not fullChargeBuffTriggered and nextState.fullChargeBuffUntil <= input.now then
		nextState.fullChargeBuffUntil = 0
		nextState.fullChargeBuffMult = 1
		nextState.fullChargeBuffVfx = ""
	end

	if equipment ~= nil and equipment.focusMaxPerkActive == true and not hit.evaded then
		if isMaxCharge or fullChargeBuffApplied then
			damage = boostedTen(damage)
			partBreakDamage = boostedTen(partBreakDamage)
		end
	end

	local reportedMult = 1
	local reportedUntil = 0
	local reportedVfx = ""
	if nextState.fullChargeBuffUntil > input.now and nextState.fullChargeBuffMult > 1 then
		reportedMult = nextState.fullChargeBuffMult
		reportedUntil = nextState.fullChargeBuffUntil
		reportedVfx = nextState.fullChargeBuffVfx
	end

	return {
		accepted = true,
		reason = nil,
		nextState = nextState,
		damage = damage,
		isCritical = hit.isCritical,
		evaded = hit.evaded,
		stunDamage = stunDamage,
		knockdownDamage = knockdownDamage,
		partBreakDamage = partBreakDamage,
		hitstopSec = hitstopSec,
		cameraShakePreset = cameraShakePreset,
		impactType = impactType,
		knockbackDist = knockbackDist,
		launchHeight = launchHeight,
		fullChargeBuffTriggered = fullChargeBuffTriggered,
		fullChargeBuffApplied = fullChargeBuffApplied,
		fullChargeBuffMult = reportedMult,
		fullChargeBuffUntil = reportedUntil,
		fullChargeBuffVfx = reportedVfx,
		isOverdriveFinish = isOverdriveFinish,
		lifestealHeal = CombatSessionDomain.computeSpecialLifesteal(moveSlot, damage, move.lifestealPct, hit.evaded),
	}
end

function CombatSessionDomain.applyFieldKillCooldownReduce(
	state: CombatantState,
	now: number,
	killCount: number,
	reducePerKillSec: number
): CombatantState
	local nextState = copyState(state)
	if not isFinite(now) or not isFinite(killCount) or not isFinite(reducePerKillSec) then
		return nextState
	end
	if killCount <= 0 or reducePerKillSec <= 0 then
		return nextState
	end
	local reduceSec = killCount * reducePerKillSec
	if not isFinite(reduceSec) or reduceSec <= 0 then
		return nextState
	end
	nextState.skill1CooldownEnd = math.max(now, nextState.skill1CooldownEnd - reduceSec)
	nextState.skill2CooldownEnd = math.max(now, nextState.skill2CooldownEnd - reduceSec)
	return nextState
end

return CombatSessionDomain
