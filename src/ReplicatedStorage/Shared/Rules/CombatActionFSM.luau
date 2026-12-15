--!strict
-- Deterministic combat action FSM: combos, charges, dodge, gauge, and input buffer.
-- Roblox adapters supply dt, aim targets, and config. This module never touches engine globals.

local loadModule = require :: any
local SkillTreeRules = if script then require((script.Parent :: any).SkillTreeRules) else loadModule("./SkillTreeRules")
local SoftAimRules = if script then require((script.Parent :: any).SoftAimRules) else loadModule("./SoftAimRules")

local CombatActionFSM = {}

export type WeaponType = "Greatsword" | "Hammer" | "DualBlades" | "Staff"
export type MoveSlot =
	"Normal1"
	| "Normal2"
	| "Normal3"
	| "Charge1"
	| "Charge2"
	| "Charge3"
	| "Special"
	| "Skill1"
	| "Skill2"
export type Phase = "Idle" | "Charging" | "Attacking" | "Dodging"
export type InputType =
	"NormalAttack"
	| "ChargeStart"
	| "ChargeRelease"
	| "ChargeCancel"
	| "Dodge"
	| "Special"
	| "Skill1"
	| "Skill2"
export type HitboxShape = "Arc" | "Box" | "Line" | "Sphere"
export type CameraShakePreset = "None" | "Light" | "Medium" | "Heavy" | "Ultra"
export type MoveImpactType = "Light" | "Heavy" | "Launch" | "Knockdown"

export type MoveConfig = {
	id: number,
	weaponType: WeaponType,
	moveSlot: MoveSlot,
	motionValue: number,
	stunDamage: number,
	knockdownDamage: number,
	partBreakMult: number,
	gaugeDelta: number,
	chargeSec: number,
	cooldownSec: number,
	attackMoveDist: number,
	hitStartSec: number,
	hitEndSec: number,
	comboWindowSec: number,
	dodgeCancelSec: number,
	recoveryEndSec: number,
	animClipName: string,
	-- MHW precision extension (all optional so legacy synthetic rows stay valid).
	chargeLevel: number?,
	overchargeSec: number?,
	overchargeMult: number?,
	moveStartSec: number?,
	moveEndSec: number?,
	hitboxShape: HitboxShape?,
	hitboxRange: number?,
	hitboxWidthDeg: number?,
	hitCount: number?,
	superArmorStartSec: number?,
	superArmorEndSec: number?,
	superArmorDmgMult: number?,
	hitstopSec: number?,
	cameraShakePreset: CameraShakePreset?,
	impactType: MoveImpactType?,
	knockbackDist: number?,
	launchHeight: number?,
	cancelToSlots: { string }?,
	lifestealPct: number?,
}

export type CombatConfig = {
	weaponType: WeaponType,
	gaugeMax: number,
	moves: { [MoveSlot]: MoveConfig },
	modifiers: SkillTreeRules.CombatModifiers,
	inputBufferWindowSec: number,
	baseDodgeCooldownSec: number,
	dodgeIFrameStartSec: number,
	dodgeIFrameEndSec: number,
	dodgeDurationSec: number,
	dodgeMoveDist: number,
	evadeDistanceMult: number?,
	focusChargeReduce: number?,
	freeSpecial: boolean?,
}

export type BufferedInput = {
	inputType: InputType,
	desiredDir: SoftAimRules.Vec2,
	bufferedAt: number,
}

export type CombatState = {
	phase: Phase,
	now: number,
	facing: SoftAimRules.Vec2,
	activeMove: MoveSlot?,
	phaseElapsed: number,
	chargeElapsed: number,
	combatGauge: number,
	dodgeCooldownEnd: number,
	skill1CooldownEnd: number,
	skill2CooldownEnd: number,
	buffered: BufferedInput?,
	hitActive: boolean,
	-- True after at least one hit connects during the current Attacking phase.
	-- Reset on every phase entry so a confirm never leaks into the next move.
	hitConnectedInPhase: boolean,
	hasIFrame: boolean,
	movedDistInPhase: number,
	hasSuperArmor: boolean,
	superArmorDmgMult: number,
	chargeStep: number,
	lastReleaseOvercharged: boolean,
	lastChargeDamageMult: number,
}

export type StepResult = {
	state: CombatState,
	displacement: SoftAimRules.Vec2,
	canFreeMove: boolean,
	directionLocked: boolean,
	hitActive: boolean,
	hasIFrame: boolean,
	hasSuperArmor: boolean,
	superArmorDmgMult: number,
	events: { string },
}

export type AimConfig = {
	origin: SoftAimRules.Vec2?,
	maxAngleDeg: number?,
	maxDist: number?,
	assistStrength: number?,
}

type BufferAction = "combo" | "dodge" | "cancel" | "recovery"

local EPS = 1e-5
local BUFFER_GRACE_SEC = 0.05

local function copyDir(v: SoftAimRules.Vec2): SoftAimRules.Vec2
	return { x = v.x, z = v.z }
end

local function copyState(state: CombatState): CombatState
	local buffered: BufferedInput? = nil
	if state.buffered ~= nil then
		buffered = {
			inputType = state.buffered.inputType,
			desiredDir = copyDir(state.buffered.desiredDir),
			bufferedAt = state.buffered.bufferedAt,
		}
	end
	return {
		phase = state.phase,
		now = state.now,
		facing = copyDir(state.facing),
		activeMove = state.activeMove,
		phaseElapsed = state.phaseElapsed,
		chargeElapsed = state.chargeElapsed,
		combatGauge = state.combatGauge,
		dodgeCooldownEnd = state.dodgeCooldownEnd,
		skill1CooldownEnd = state.skill1CooldownEnd,
		skill2CooldownEnd = state.skill2CooldownEnd,
		buffered = buffered,
		hitActive = state.hitActive,
		hitConnectedInPhase = state.hitConnectedInPhase,
		hasIFrame = state.hasIFrame,
		movedDistInPhase = state.movedDistInPhase,
		hasSuperArmor = state.hasSuperArmor,
		superArmorDmgMult = state.superArmorDmgMult,
		chargeStep = state.chargeStep,
		lastReleaseOvercharged = state.lastReleaseOvercharged,
		lastChargeDamageMult = state.lastChargeDamageMult,
	}
end

local function attackSpeed(config: CombatConfig): number
	local value = config.modifiers.attackSpeedMult
	if value ~= value or value <= 0 or value == math.huge then
		return 1
	end
	return value
end

local function scaled(seconds: number, config: CombatConfig): number
	return seconds / attackSpeed(config)
end

local function finiteMult(value: number, fallback: number): number
	if value ~= value or value < 0 or value == math.huge then
		return fallback
	end
	return value
end

local function positiveMult(value: number?, fallback: number): number
	if type(value) ~= "number" or value ~= value or value <= 0 or value >= math.huge then
		return fallback
	end
	return value
end

-- Greatsword/Hammer/Staff charge time shrinks by Focus. Dual Blades keeps the sheet time.
local function focusChargeScale(config: CombatConfig): number
	if config.weaponType == "DualBlades" then
		return 1
	end
	local reduce = config.focusChargeReduce
	if type(reduce) ~= "number" or reduce ~= reduce or reduce <= 0 or reduce >= math.huge then
		return 1
	end
	local clamped = math.min(reduce, 0.5)
	return math.max(0.50, 1 - clamped)
end

-- Nil unlock stays available so synthetic configs and legacy callers are not soft-locked.
-- SkillTreeRules.computeModifiers always returns an explicit boolean.
local function skillInputAllowed(config: CombatConfig, inputType: InputType): boolean
	if inputType == "Skill1" then
		return config.modifiers.skill1Unlocked ~= false
	end
	if inputType == "Skill2" then
		return config.modifiers.skill2Unlocked ~= false
	end
	return true
end

local function skillCooldownSeconds(config: CombatConfig, slot: MoveSlot, move: MoveConfig): number
	local raw = if slot == "Skill1" then config.modifiers.skill1CooldownMult else config.modifiers.skill2CooldownMult
	local mult = if type(raw) == "number" then finiteMult(raw, 1) else 1
	return move.cooldownSec * mult
end

local function skillMoveDistance(config: CombatConfig, move: MoveConfig): number
	local dist = move.attackMoveDist
	if move.moveSlot ~= "Skill1" then
		return dist
	end
	local raw = config.modifiers.skill1MoveDistMult
	local mult = if type(raw) == "number" then finiteMult(raw, 1) else 1
	return dist * mult
end

local function distanceAt(elapsed: number, moveEnd: number, totalDist: number): number
	if totalDist == 0 then
		return 0
	end
	if moveEnd <= 0 then
		return if elapsed > 0 then totalDist else 0
	end
	return totalDist * math.clamp(elapsed / moveEnd, 0, 1)
end

-- Forward lunge synced to moveStart..moveEnd. With moveStart == 0 this is bit-identical to distanceAt.
local function lungeDistanceAt(elapsed: number, moveStart: number, moveEnd: number, totalDist: number): number
	if moveStart <= 0 then
		return distanceAt(elapsed, moveEnd, totalDist)
	end
	if totalDist == 0 then
		return 0
	end
	if moveEnd <= moveStart then
		return if elapsed >= moveStart then totalDist else 0
	end
	return totalDist * math.clamp((elapsed - moveStart) / (moveEnd - moveStart), 0, 1)
end

local function superArmorMult(move: MoveConfig): number
	local value = move.superArmorDmgMult
	if value == nil or value ~= value or value < 0 or value == math.huge then
		return 1
	end
	return value
end

local function appendEvents(into: { string }, extra: { string })
	for _, eventName in extra do
		table.insert(into, eventName)
	end
end

local function crossHit(
	events: { string },
	oldElapsed: number,
	newElapsed: number,
	hitStart: number,
	hitEnd: number
): boolean
	if oldElapsed < hitStart and newElapsed >= hitStart then
		table.insert(events, "HitStart")
	end
	if oldElapsed < hitEnd and newElapsed >= hitEnd then
		table.insert(events, "HitEnd")
	end
	return newElapsed >= hitStart and newElapsed < hitEnd
end

local function aimFacing(
	fallback: SoftAimRules.Vec2,
	desiredDir: SoftAimRules.Vec2,
	targets: { SoftAimRules.AimTarget }?,
	aimConfig: AimConfig?
): SoftAimRules.Vec2
	local desired = SoftAimRules.normalize(desiredDir, fallback)
	if targets == nil then
		return desired
	end
	local origin = { x = 0, z = 0 }
	local maxAngle = 30
	local maxDist = 18
	local strength: number? = nil
	if aimConfig ~= nil then
		if aimConfig.origin ~= nil then
			origin = aimConfig.origin
		end
		if aimConfig.maxAngleDeg ~= nil then
			maxAngle = aimConfig.maxAngleDeg
		end
		if aimConfig.maxDist ~= nil then
			maxDist = aimConfig.maxDist
		end
		strength = aimConfig.assistStrength
	end
	local result = SoftAimRules.resolveAim(origin, desired, targets, maxAngle, maxDist, strength)
	return result.dir
end

local function enterIdle(state: CombatState): CombatState
	local nextState = copyState(state)
	nextState.phase = "Idle"
	nextState.activeMove = nil
	nextState.phaseElapsed = 0
	nextState.chargeElapsed = 0
	nextState.buffered = nil
	nextState.hitActive = false
	nextState.hitConnectedInPhase = false
	nextState.hasIFrame = false
	nextState.movedDistInPhase = 0
	nextState.hasSuperArmor = false
	nextState.superArmorDmgMult = 1
	nextState.chargeStep = 0
	return nextState
end

local function enterAttack(
	state: CombatState,
	slot: MoveSlot,
	facing: SoftAimRules.Vec2,
	events: { string }
): CombatState
	local nextState = copyState(state)
	if nextState.hitActive then
		table.insert(events, "HitEnd")
		nextState.hitActive = false
	end
	if nextState.phase == "Attacking" then
		table.insert(events, "MoveEnded")
	end
	nextState.phase = "Attacking"
	nextState.activeMove = slot
	nextState.facing = copyDir(facing)
	nextState.phaseElapsed = 0
	nextState.chargeElapsed = 0
	nextState.buffered = nil
	nextState.hitActive = false
	nextState.hitConnectedInPhase = false
	nextState.hasIFrame = false
	nextState.movedDistInPhase = 0
	nextState.hasSuperArmor = false
	nextState.superArmorDmgMult = 1
	nextState.chargeStep = 0
	table.insert(events, "MoveStarted:" .. slot)
	return nextState
end

local function enterDodge(
	state: CombatState,
	config: CombatConfig,
	facing: SoftAimRules.Vec2,
	events: { string },
	cancelCharge: boolean
): CombatState
	local nextState = copyState(state)
	if nextState.hitActive then
		table.insert(events, "HitEnd")
		nextState.hitActive = false
	end
	if cancelCharge then
		table.insert(events, "ChargeCancelled")
	elseif nextState.phase == "Attacking" then
		table.insert(events, "MoveEnded")
	end
	table.insert(events, "DodgeStarted")
	nextState.phase = "Dodging"
	nextState.activeMove = nil
	nextState.facing = copyDir(facing)
	nextState.phaseElapsed = 0
	nextState.chargeElapsed = 0
	nextState.buffered = nil
	nextState.hitActive = false
	nextState.hitConnectedInPhase = false
	nextState.hasIFrame = false
	nextState.movedDistInPhase = 0
	nextState.hasSuperArmor = false
	nextState.superArmorDmgMult = 1
	nextState.chargeStep = 0
	local cooldown = config.baseDodgeCooldownSec * finiteMult(config.modifiers.dodgeCooldownMult, 1)
	nextState.dodgeCooldownEnd = state.now + cooldown
	return nextState
end

local function enterCharge(state: CombatState): CombatState
	local nextState = copyState(state)
	nextState.phase = "Charging"
	nextState.activeMove = nil
	nextState.phaseElapsed = 0
	nextState.chargeElapsed = 0
	nextState.buffered = nil
	nextState.hitActive = false
	nextState.hitConnectedInPhase = false
	nextState.hasIFrame = false
	nextState.movedDistInPhase = 0
	nextState.hasSuperArmor = false
	nextState.superArmorDmgMult = 1
	return nextState
end

local function makeBuffer(state: CombatState, inputType: InputType, desiredDir: SoftAimRules.Vec2): BufferedInput
	return {
		inputType = inputType,
		desiredDir = SoftAimRules.normalize(desiredDir, state.facing),
		bufferedAt = state.now,
	}
end

local function storeBuffer(state: CombatState, inputType: InputType, desiredDir: SoftAimRules.Vec2): CombatState
	local nextState = copyState(state)
	nextState.buffered = makeBuffer(state, inputType, desiredDir)
	return nextState
end

local function nextComboSlot(slot: MoveSlot): MoveSlot?
	if slot == "Normal1" then
		return "Normal2"
	end
	if slot == "Normal2" then
		return "Normal3"
	end
	return nil
end

local function chargeThreshold(config: CombatConfig, slot: MoveSlot): number
	local move = config.moves[slot]
	if move == nil then
		return math.huge
	end
	return move.chargeSec * finiteMult(config.modifiers.chargeTimeMult, 1) * focusChargeScale(config)
end

local function dodgeReady(state: CombatState): boolean
	return state.now + EPS >= state.dodgeCooldownEnd
end

local function canCancelTo(move: MoveConfig, target: string): boolean
	local list = move.cancelToSlots
	if list == nil then
		return false
	end
	for _, entry in list do
		if entry == target then
			return true
		end
	end
	return false
end

local function isSkillCancelInput(inputType: InputType): boolean
	return inputType == "Skill1" or inputType == "Skill2" or inputType == "Special"
end

local function skillCancelSlot(inputType: InputType): MoveSlot?
	if inputType == "Skill1" then
		return "Skill1"
	end
	if inputType == "Skill2" then
		return "Skill2"
	end
	if inputType == "Special" then
		return "Special"
	end
	return nil
end

local function skillCancelReady(state: CombatState, config: CombatConfig, inputType: InputType, atTime: number): boolean
	local slot = skillCancelSlot(inputType)
	if slot == nil then
		return false
	end
	local targetMove = config.moves[slot]
	if targetMove == nil then
		return false
	end
	if inputType == "Special" then
		if targetMove.gaugeDelta >= 0 then
			return false
		end
		if config.freeSpecial == true then
			return true
		end
		return state.combatGauge >= math.abs(targetMove.gaugeDelta)
	end
	if not skillInputAllowed(config, inputType) then
		return false
	end
	local cooldownEnd = if slot == "Skill1" then state.skill1CooldownEnd else state.skill2CooldownEnd
	return atTime + EPS >= cooldownEnd
end

-- Skill1 is the gap-closer exception. Every other skill cancel waits for a hit in this phase.
local function skillCancelUnlocked(state: CombatState, activeSlot: MoveSlot): boolean
	return activeSlot == "Skill1" or state.hitConnectedInPhase == true
end

local function enterSkillCancel(
	state: CombatState,
	config: CombatConfig,
	inputType: InputType,
	desiredDir: SoftAimRules.Vec2,
	targets: { SoftAimRules.AimTarget }?,
	aimConfig: AimConfig?,
	events: { string }
): CombatState
	local slot = skillCancelSlot(inputType) :: MoveSlot
	local targetMove = config.moves[slot] :: MoveConfig
	local facing = aimFacing(state.facing, desiredDir, targets, aimConfig)
	local nextState = enterAttack(state, slot, facing, events)
	if inputType == "Special" then
		if config.freeSpecial ~= true then
			nextState.combatGauge = math.max(0, state.combatGauge - math.abs(targetMove.gaugeDelta))
		end
	elseif slot == "Skill1" then
		nextState.skill1CooldownEnd = state.now + skillCooldownSeconds(config, slot, targetMove)
	else
		nextState.skill2CooldownEnd = state.now + skillCooldownSeconds(config, slot, targetMove)
	end
	return nextState
end

local function chargeTierRank(slot: MoveSlot): number
	if slot == "Charge3" then
		return 3
	end
	if slot == "Charge2" then
		return 2
	end
	if slot == "Charge1" then
		return 1
	end
	return 0
end

local CHARGE_FLASH_SLOTS: { { slot: MoveSlot, name: string } } = {
	{ slot = "Charge1", name = "ChargeFlash:1" },
	{ slot = "Charge2", name = "ChargeFlash:2" },
	{ slot = "Charge3", name = "ChargeFlash:3" },
}

local applyInput: (
	state: CombatState,
	config: CombatConfig,
	inputType: InputType,
	desiredDir: SoftAimRules.Vec2,
	targets: { SoftAimRules.AimTarget }?,
	aimConfig: AimConfig?,
	force: boolean
) -> (CombatState, { string })

applyInput = function(
	state: CombatState,
	config: CombatConfig,
	inputType: InputType,
	desiredDir: SoftAimRules.Vec2,
	targets: { SoftAimRules.AimTarget }?,
	aimConfig: AimConfig?,
	force: boolean
): (CombatState, { string })
	local events: { string } = {}
	local window = config.inputBufferWindowSec

	if state.phase == "Idle" then
		if inputType == "NormalAttack" then
			local facing = aimFacing(state.facing, desiredDir, targets, aimConfig)
			return enterAttack(state, "Normal1", facing, events), events
		end
		if inputType == "ChargeStart" then
			return enterCharge(state), events
		end
		if inputType == "Dodge" then
			if not dodgeReady(state) then
				return copyState(state), events
			end
			local facing = SoftAimRules.normalize(desiredDir, state.facing)
			return enterDodge(state, config, facing, events, false), events
		end
		if inputType == "Special" then
			local move = config.moves.Special
			if move == nil or move.gaugeDelta >= 0 then
				return copyState(state), events
			end
			local freeSpecial = config.freeSpecial == true
			if not freeSpecial and state.combatGauge < math.abs(move.gaugeDelta) then
				return copyState(state), events
			end
			local facing = aimFacing(state.facing, desiredDir, targets, aimConfig)
			local nextState = enterAttack(state, "Special", facing, events)
			if not freeSpecial then
				nextState.combatGauge = math.max(0, state.combatGauge - math.abs(move.gaugeDelta))
			end
			return nextState, events
		end
		if inputType == "Skill1" or inputType == "Skill2" then
			if not skillInputAllowed(config, inputType) then
				return copyState(state), events
			end
			local slot: MoveSlot = if inputType == "Skill1" then "Skill1" else "Skill2"
			local move = config.moves[slot]
			if move == nil then
				return copyState(state), events
			end
			local cooldownEnd = if slot == "Skill1" then state.skill1CooldownEnd else state.skill2CooldownEnd
			if state.now + EPS < cooldownEnd then
				return copyState(state), events
			end
			local facing = aimFacing(state.facing, desiredDir, targets, aimConfig)
			local nextState = enterAttack(state, slot, facing, events)
			local readyAt = state.now + skillCooldownSeconds(config, slot, move)
			if slot == "Skill1" then
				nextState.skill1CooldownEnd = readyAt
			else
				nextState.skill2CooldownEnd = readyAt
			end
			return nextState, events
		end
		return copyState(state), events
	end

	if state.phase == "Charging" then
		if inputType == "ChargeCancel" then
			table.insert(events, "ChargeCancelled")
			return enterIdle(state), events
		end
		if inputType == "Dodge" then
			if not dodgeReady(state) then
				return copyState(state), events
			end
			local facing = SoftAimRules.normalize(desiredDir, state.facing)
			return enterDodge(state, config, facing, events, true), events
		end
		if inputType == "ChargeRelease" then
			local held = state.chargeElapsed + EPS
			local tier: MoveSlot = "Normal1"
			if config.moves.Charge3 ~= nil and held >= chargeThreshold(config, "Charge3") then
				tier = "Charge3"
			elseif held >= chargeThreshold(config, "Charge2") then
				tier = "Charge2"
			elseif held >= chargeThreshold(config, "Charge1") then
				tier = "Charge1"
			end
			if state.chargeStep > 0 and held >= chargeThreshold(config, "Charge1") then
				local minTier: MoveSlot = if state.chargeStep >= 2 and config.moves.Charge3 ~= nil
					then "Charge3"
					else "Charge2"
				if config.moves[minTier] ~= nil and chargeTierRank(tier) < chargeTierRank(minTier) then
					tier = minTier
				end
			end
			local move = config.moves[tier]
			if move == nil then
				return copyState(state), events
			end
			local maxChargeSlot: MoveSlot = if config.moves.Charge3 ~= nil then "Charge3" else "Charge2"
			local overchargeSec = move.overchargeSec or 0
			local overcharged = overchargeSec > 0
				and state.chargeElapsed > chargeThreshold(config, maxChargeSlot) + overchargeSec + EPS
			local facing = aimFacing(state.facing, desiredDir, targets, aimConfig)
			local nextState = enterAttack(state, tier, facing, events)
			if overcharged then
				nextState.lastReleaseOvercharged = true
				nextState.lastChargeDamageMult = move.overchargeMult or 1
				table.insert(events, "ChargeOvercharged")
			else
				nextState.lastReleaseOvercharged = false
				nextState.lastChargeDamageMult = 1
			end
			return nextState, events
		end
		return copyState(state), events
	end

	if state.phase == "Attacking" then
		local activeSlot = state.activeMove
		local move = if activeSlot ~= nil then config.moves[activeSlot] else nil
		if move == nil or activeSlot == nil then
			return copyState(state), events
		end
		local comboSlot = nextComboSlot(activeSlot)
		if inputType == "NormalAttack" and comboSlot ~= nil and move.comboWindowSec > 0 then
			local comboAt = scaled(move.comboWindowSec, config)
			if force or state.phaseElapsed + EPS >= comboAt then
				if config.moves[comboSlot] ~= nil then
					local facing = aimFacing(state.facing, desiredDir, targets, aimConfig)
					return enterAttack(state, comboSlot, facing, events), events
				end
			elseif state.phaseElapsed + EPS >= comboAt - window then
				return storeBuffer(state, inputType, desiredDir), events
			end
		end
		if inputType == "Dodge" and dodgeReady(state) then
			local dodgeAt = scaled(move.dodgeCancelSec, config)
			if force or state.phaseElapsed + EPS >= dodgeAt then
				local facing = SoftAimRules.normalize(desiredDir, state.facing)
				return enterDodge(state, config, facing, events, false), events
			elseif not force and state.phaseElapsed + EPS >= dodgeAt - window then
				return storeBuffer(state, inputType, desiredDir), events
			end
		end
		if isSkillCancelInput(inputType) and canCancelTo(move, inputType) then
			local cancelAt = scaled(move.hitEndSec, config)
			local gateReached = force or state.phaseElapsed + EPS >= cancelAt
			local projectedNow = if gateReached
				then state.now
				else state.now + math.max(0, cancelAt - state.phaseElapsed)
			if skillCancelReady(state, config, inputType, projectedNow) then
				if gateReached then
					-- A whiffed hit-confirm move falls through to the recovery buffer below.
					if skillCancelUnlocked(state, activeSlot) then
						return enterSkillCancel(state, config, inputType, desiredDir, targets, aimConfig, events),
							events
					end
				elseif not force and state.phaseElapsed + EPS >= cancelAt - window then
					-- Buffer before HitEndSec even if the blade has not connected yet.
					return storeBuffer(state, inputType, desiredDir), events
				end
			end
		end
		local recoveryAt = scaled(move.recoveryEndSec, config)
		local bufferable = inputType == "NormalAttack"
			or inputType == "Special"
			or inputType == "Skill1"
			or inputType == "Skill2"
			or inputType == "Dodge"
		if
			not force
			and bufferable
			and skillInputAllowed(config, inputType)
			and state.phaseElapsed + EPS >= recoveryAt - window
		then
			return storeBuffer(state, inputType, desiredDir), events
		end
		return copyState(state), events
	end

	return copyState(state), events
end

local function applyAttackSlice(
	state: CombatState,
	move: MoveConfig,
	config: CombatConfig,
	slice: number,
	displacement: SoftAimRules.Vec2,
	events: { string }
)
	local oldElapsed = state.phaseElapsed
	local newElapsed = oldElapsed + slice
	local hitEnd = scaled(move.hitEndSec, config)
	local moveStart = scaled(move.moveStartSec or 0, config)
	local moveEnd = scaled(move.moveEndSec or move.hitEndSec, config)
	local travel = skillMoveDistance(config, move)
	local delta = lungeDistanceAt(newElapsed, moveStart, moveEnd, travel)
		- lungeDistanceAt(oldElapsed, moveStart, moveEnd, travel)
	displacement.x += state.facing.x * delta
	displacement.z += state.facing.z * delta
	state.movedDistInPhase += delta
	state.phaseElapsed = newElapsed
	state.now += slice
	state.hitActive = crossHit(events, oldElapsed, newElapsed, scaled(move.hitStartSec, config), hitEnd)

	local saStart = scaled(move.superArmorStartSec or 0, config)
	local saEnd = scaled(move.superArmorEndSec or 0, config)
	if saEnd > saStart then
		if (oldElapsed < saStart or (saStart <= 0 and oldElapsed <= 0)) and newElapsed >= saStart then
			table.insert(events, "SuperArmorStart")
		end
		if oldElapsed < saEnd and newElapsed >= saEnd then
			table.insert(events, "SuperArmorEnd")
		end
		state.hasSuperArmor = newElapsed >= saStart and newElapsed < saEnd
		state.superArmorDmgMult = if state.hasSuperArmor then superArmorMult(move) else 1
	else
		state.hasSuperArmor = false
		state.superArmorDmgMult = 1
	end
end

local function bufferPlan(state: CombatState, config: CombatConfig, move: MoveConfig): (number, BufferAction?)
	local recoveryAt = scaled(move.recoveryEndSec, config)
	local buffered = state.buffered
	if buffered == nil then
		return recoveryAt, nil
	end
	local activeSlot = state.activeMove
	if
		buffered.inputType == "NormalAttack"
		and activeSlot ~= nil
		and nextComboSlot(activeSlot) ~= nil
		and move.comboWindowSec > 0
	then
		local comboAt = scaled(move.comboWindowSec, config)
		if comboAt < recoveryAt - EPS then
			return comboAt, "combo"
		end
	end
	if buffered.inputType == "Dodge" then
		local dodgeAt = scaled(move.dodgeCancelSec, config)
		if dodgeAt < recoveryAt - EPS then
			return dodgeAt, "dodge"
		end
	end
	if
		isSkillCancelInput(buffered.inputType)
		and activeSlot ~= nil
		and canCancelTo(move, buffered.inputType)
		and skillCancelUnlocked(state, activeSlot)
	then
		local cancelAt = scaled(move.hitEndSec, config)
		if cancelAt < recoveryAt - EPS then
			local projectedNow = state.now + math.max(0, cancelAt - state.phaseElapsed)
			if skillCancelReady(state, config, buffered.inputType, projectedNow) then
				return cancelAt, "cancel"
			end
		end
	end
	return recoveryAt, "recovery"
end

local function fireBuffer(
	state: CombatState,
	config: CombatConfig,
	events: { string },
	targets: { SoftAimRules.AimTarget }?,
	aimConfig: AimConfig?,
	action: BufferAction
): CombatState
	local buffered = state.buffered
	if buffered == nil then
		return state
	end
	local inputType = buffered.inputType
	local desired = copyDir(buffered.desiredDir)
	local armed = copyState(state)
	armed.buffered = nil
	if action == "recovery" then
		if armed.hitActive then
			table.insert(events, "HitEnd")
			armed.hitActive = false
		end
		table.insert(events, "MoveEnded")
		armed = enterIdle(armed)
		local nextState, moreEvents = applyInput(armed, config, inputType, desired, targets, aimConfig, false)
		appendEvents(events, moreEvents)
		return nextState
	end
	local nextState, moreEvents = applyInput(armed, config, inputType, desired, targets, aimConfig, true)
	appendEvents(events, moreEvents)
	return nextState
end

local function advanceAttack(
	current: CombatState,
	config: CombatConfig,
	remaining: number,
	displacement: SoftAimRules.Vec2,
	events: { string },
	targets: { SoftAimRules.AimTarget }?,
	aimConfig: AimConfig?
): (CombatState, number)
	local slot = current.activeMove
	local move = if slot ~= nil then config.moves[slot] else nil
	if move == nil then
		if current.hitActive then
			table.insert(events, "HitEnd")
		end
		table.insert(events, "MoveEnded")
		return enterIdle(current), 0
	end

	local working = copyState(current)
	local lifetime = config.inputBufferWindowSec + BUFFER_GRACE_SEC
	if working.buffered ~= nil and working.now - working.buffered.bufferedAt > lifetime then
		working.buffered = nil
	end

	local gate, action = bufferPlan(working, config, move)
	local timeToGate = gate - working.phaseElapsed
	if timeToGate < 0 then
		timeToGate = 0
	end

	if working.buffered ~= nil and action ~= nil then
		local bufferedAt = working.buffered.bufferedAt
		local expireIn = (bufferedAt + lifetime) - working.now
		if timeToGate > expireIn + EPS then
			if expireIn <= EPS then
				working.buffered = nil
				return working, 0
			end
			local slice = math.min(remaining, expireIn)
			if slice < 0 then
				slice = 0
			end
			if slice > 0 then
				applyAttackSlice(working, move, config, slice, displacement, events)
			end
			if working.now - bufferedAt >= lifetime - EPS then
				working.buffered = nil
			end
			return working, slice
		end
	end

	local slice = math.min(remaining, timeToGate)
	if slice < 0 then
		slice = 0
	end
	if slice > 0 then
		applyAttackSlice(working, move, config, slice, displacement, events)
	end

	if working.phaseElapsed + EPS < gate then
		return working, slice
	end

	if action == nil or working.buffered == nil then
		if working.hitActive then
			table.insert(events, "HitEnd")
			working.hitActive = false
		end
		table.insert(events, "MoveEnded")
		return enterIdle(working), slice
	end

	return fireBuffer(working, config, events, targets, aimConfig, action), slice
end

local function advanceDodge(
	current: CombatState,
	config: CombatConfig,
	remaining: number,
	displacement: SoftAimRules.Vec2,
	events: { string }
): (CombatState, number)
	local working = copyState(current)
	local duration = config.dodgeDurationSec
	if duration < 0 then
		duration = 0
	end
	local room = duration - working.phaseElapsed
	if room < 0 then
		room = 0
	end
	local slice = math.min(remaining, room)
	if slice < 0 then
		slice = 0
	end
	if slice > 0 then
		local oldElapsed = working.phaseElapsed
		local newElapsed = oldElapsed + slice
		local dodgeDist = config.dodgeMoveDist * positiveMult(config.evadeDistanceMult, 1)
		local delta = distanceAt(newElapsed, duration, dodgeDist) - distanceAt(oldElapsed, duration, dodgeDist)
		displacement.x += working.facing.x * delta
		displacement.z += working.facing.z * delta
		working.movedDistInPhase += delta
		working.phaseElapsed = newElapsed
		working.now += slice
	end
	working.hitActive = false
	working.hasIFrame = working.phaseElapsed >= config.dodgeIFrameStartSec
		and working.phaseElapsed < config.dodgeIFrameEndSec
	if working.phaseElapsed + EPS >= duration then
		table.insert(events, "DodgeEnded")
		return enterIdle(working), slice
	end
	return working, slice
end

local function tookProgress(before: CombatState, after: CombatState, consumed: number): boolean
	if consumed > EPS then
		return true
	end
	if before.phase ~= after.phase or before.activeMove ~= after.activeMove then
		return true
	end
	if before.phaseElapsed ~= after.phaseElapsed or before.now ~= after.now then
		return true
	end
	if (before.buffered ~= nil) ~= (after.buffered ~= nil) then
		return true
	end
	if before.hitActive ~= after.hitActive or before.hasIFrame ~= after.hasIFrame then
		return true
	end
	return false
end

function CombatActionFSM.createInitial(initialFacing: SoftAimRules.Vec2?, startTime: number?): CombatState
	local now = if startTime ~= nil and startTime == startTime and startTime ~= math.huge then startTime else 0
	return {
		phase = "Idle",
		now = now,
		facing = SoftAimRules.normalize(initialFacing or { x = 0, z = 1 }, { x = 0, z = 1 }),
		activeMove = nil,
		phaseElapsed = 0,
		chargeElapsed = 0,
		combatGauge = 0,
		dodgeCooldownEnd = 0,
		skill1CooldownEnd = 0,
		skill2CooldownEnd = 0,
		buffered = nil,
		hitActive = false,
		hitConnectedInPhase = false,
		hasIFrame = false,
		movedDistInPhase = 0,
		hasSuperArmor = false,
		superArmorDmgMult = 1,
		chargeStep = 0,
		lastReleaseOvercharged = false,
		lastChargeDamageMult = 1,
	}
end

function CombatActionFSM.markHitConnected(state: CombatState): CombatState
	local nextState = copyState(state)
	if state.phase ~= "Attacking" then
		nextState.hitConnectedInPhase = false
		return nextState
	end
	nextState.hitConnectedInPhase = true
	return nextState
end

function CombatActionFSM.submitInput(
	state: CombatState,
	config: CombatConfig,
	inputType: InputType,
	desiredDir: SoftAimRules.Vec2,
	targets: { SoftAimRules.AimTarget }?,
	aimConfig: AimConfig?
): (CombatState, { string })
	return applyInput(state, config, inputType, desiredDir, targets, aimConfig, false)
end

function CombatActionFSM.step(
	state: CombatState,
	config: CombatConfig,
	dt: number,
	targets: { SoftAimRules.AimTarget }?,
	aimConfig: AimConfig?
): StepResult
	local current = copyState(state)
	local events: { string } = {}
	local displacement: SoftAimRules.Vec2 = { x = 0, z = 0 }
	local remaining = dt
	if remaining ~= remaining or remaining < 0 or remaining == math.huge then
		remaining = 0
	end

	local guard = 0
	while remaining > EPS and guard < 12 do
		guard += 1
		local before = current
		local consumed = 0
		if current.phase == "Idle" then
			current = copyState(current)
			current.now += remaining
			consumed = remaining
			remaining = 0
		elseif current.phase == "Charging" then
			current = copyState(current)
			local oldCharge = current.chargeElapsed
			current.now += remaining
			current.chargeElapsed += remaining
			for _, flash in CHARGE_FLASH_SLOTS do
				if config.moves[flash.slot] ~= nil then
					local threshold = chargeThreshold(config, flash.slot)
					if oldCharge + EPS < threshold and current.chargeElapsed + EPS >= threshold then
						table.insert(events, flash.name)
					end
				end
			end
			consumed = remaining
			remaining = 0
		elseif current.phase == "Dodging" then
			local nextState, slice = advanceDodge(current, config, remaining, displacement, events)
			current = nextState
			consumed = slice
			remaining -= slice
		else
			local nextState, slice = advanceAttack(current, config, remaining, displacement, events, targets, aimConfig)
			current = nextState
			consumed = slice
			remaining -= slice
		end
		if remaining < 0 then
			remaining = 0
		end
		if not tookProgress(before, current, consumed) then
			break
		end
	end

	return {
		state = current,
		displacement = displacement,
		canFreeMove = current.phase == "Idle",
		directionLocked = current.phase == "Attacking" or current.phase == "Dodging",
		hitActive = current.hitActive,
		hasIFrame = current.hasIFrame,
		hasSuperArmor = current.hasSuperArmor,
		superArmorDmgMult = current.superArmorDmgMult,
		events = events,
	}
end

function CombatActionFSM.isMaxChargeSlot(config: CombatConfig, slot: MoveSlot): boolean
	local maxSlot: MoveSlot = if config.moves.Charge3 ~= nil then "Charge3" else "Charge2"
	return slot == maxSlot
end

function CombatActionFSM.reduceSkillCooldowns(state: CombatState, reduceSec: number): CombatState
	local nextState = copyState(state)
	if type(reduceSec) ~= "number" or reduceSec ~= reduceSec or reduceSec <= 0 or reduceSec >= math.huge then
		return nextState
	end
	nextState.skill1CooldownEnd = math.max(state.now, state.skill1CooldownEnd - reduceSec)
	nextState.skill2CooldownEnd = math.max(state.now, state.skill2CooldownEnd - reduceSec)
	return nextState
end

function CombatActionFSM.applyGaugeOnHit(state: CombatState, config: CombatConfig, moveSlot: MoveSlot): CombatState
	local nextState = copyState(state)
	local move = config.moves[moveSlot]
	if move == nil or move.gaugeDelta <= 0 then
		return nextState
	end
	local gain = move.gaugeDelta * finiteMult(config.modifiers.gaugeGainMult, 1)
	local gauge = nextState.combatGauge + gain
	if gauge < 0 then
		gauge = 0
	elseif gauge > config.gaugeMax then
		gauge = config.gaugeMax
	end
	nextState.combatGauge = gauge
	return nextState
end

function CombatActionFSM.syncGaugeFromServer(state: CombatState, config: CombatConfig, serverGauge: number): CombatState
	local nextState = copyState(state)
	if
		type(serverGauge) ~= "number"
		or serverGauge ~= serverGauge
		or serverGauge >= math.huge
		or serverGauge <= -math.huge
	then
		return nextState
	end
	local gaugeMax = config.gaugeMax
	if type(gaugeMax) ~= "number" or gaugeMax ~= gaugeMax or gaugeMax < 0 or gaugeMax >= math.huge then
		gaugeMax = 0
	end
	nextState.combatGauge = math.clamp(serverGauge, 0, gaugeMax)
	return nextState
end

return CombatActionFSM
