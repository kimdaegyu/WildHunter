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
}

export type HitValidationInput = {
	weaponType: CombatActionFSM.WeaponType,
	moveSlot: CombatActionFSM.MoveSlot,
	attackerPos: SoftAimRules.Vec2,
	targetPos: SoftAimRules.Vec2,
	masteryPoints: number,
	targetDefense: number?,
	targetHasIFrame: boolean?,
	now: number,
	critRoll: number,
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
		or value == "Special"
		or value == "Skill1"
		or value == "Skill2"
end

local function isFinite(value: number?): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function copyState(state: CombatantState): CombatantState
	return {
		weaponType = state.weaponType,
		combatGauge = state.combatGauge,
		lastMoveAt = state.lastMoveAt,
		dodgeCooldownEnd = state.dodgeCooldownEnd,
		skill1CooldownEnd = state.skill1CooldownEnd,
		skill2CooldownEnd = state.skill2CooldownEnd,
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
	}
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
	return true, nextState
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
	if badPosition(input.attackerPos) or badPosition(input.targetPos) or not isFinite(input.now) then
		return reject(state, "BadPosition")
	end

	local dx = input.attackerPos.x - input.targetPos.x
	local dz = input.attackerPos.z - input.targetPos.z
	local distance = math.sqrt(dx * dx + dz * dz)
	if distance > CombatTableLoader.reachFor(weaponType) then
		return reject(state, "OutOfRange")
	end

	if moveSlot == "Special" then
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

	local mastery = input.masteryPoints
	if not isFinite(mastery) or mastery < 0 then
		mastery = 0
	end
	local pct = data.masteryDamagePctPerPoint
	if not isFinite(pct) or pct < 0 then
		pct = 0
	end
	local critRoll = input.critRoll
	local isCritical = isFinite(critRoll) and critRoll < stats.baseCriRate
	local hit = DamageRules.calculateHit({
		baseAttack = stats.baseDamage,
		motionValue = move.motionValue,
		idlePowerMultiplier = 1 + (mastery * pct / 100),
		isCritical = isCritical,
		targetDefense = input.targetDefense,
		targetHasIFrame = input.targetHasIFrame,
	})

	local nextState = copyState(state)
	nextState.lastMoveAt = input.now
	if move.gaugeDelta < 0 then
		nextState.combatGauge = math.max(0, state.combatGauge - math.abs(move.gaugeDelta))
	elseif not hit.evaded then
		local gainMult = config.modifiers.gaugeGainMult
		if not isFinite(gainMult) or gainMult < 0 then
			gainMult = 1
		end
		local gaugeMax = stats.gaugeMax
		if not isFinite(gaugeMax) or gaugeMax < 0 then
			gaugeMax = 0
		end
		nextState.combatGauge = math.clamp(state.combatGauge + move.gaugeDelta * gainMult, 0, gaugeMax)
	end
	if moveSlot == "Skill1" then
		nextState.skill1CooldownEnd = input.now + math.max(0, move.cooldownSec)
	elseif moveSlot == "Skill2" then
		nextState.skill2CooldownEnd = input.now + math.max(0, move.cooldownSec)
	end

	return {
		accepted = true,
		reason = nil,
		nextState = nextState,
		damage = hit.damage,
		isCritical = hit.isCritical,
		evaded = hit.evaded,
		stunDamage = if hit.evaded then 0 else move.stunDamage,
		knockdownDamage = if hit.evaded then 0 else move.knockdownDamage,
	}
end

return CombatSessionDomain
