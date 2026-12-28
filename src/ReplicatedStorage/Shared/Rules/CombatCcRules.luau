--!strict
-- Pure player crowd-control rules: Flinch / Knockback / Launch / Knockdown / Getup i-frames / Super-Armor clash.
-- Callers supply dt and impact data. Inputs are never mutated and no engine globals are touched.

local CombatCcRules = {}

export type Vec2 = { x: number, z: number }
export type CcPhase = "None" | "Flinch" | "Knockback" | "Launched" | "KnockedDown" | "Getup" | "RoarStun" | "Stunned"
export type ImpactType = "Flinch" | "Knockback" | "Launch" | "Knockdown" | "RoarStun" | "Stun"

export type CcState = {
	phase: CcPhase,
	elapsedSec: number,
	durationSec: number,
	downDurationSec: number,
	getupDurationSec: number,
	getupIFrameEndSec: number,
	launchHeight: number,
	knockbackDist: number,
	movedDist: number,
	impactDir: Vec2,
	hasIFrame: boolean,
	canAct: boolean,
	animClipName: string,
}

export type ImpactInput = {
	impactType: ImpactType,
	rawDamage: number,
	impactDir: Vec2?,
	knockbackDist: number?,
	launchHeight: number?,
	downDurationSec: number?,
	stunDurationSec: number?,
	targetHasIFrame: boolean?,
	targetHasSuperArmor: boolean?,
	targetSuperArmorDmgMult: number?,
	damageOnly: boolean?,
}

export type ImpactOutcome = {
	state: CcState,
	appliedDamage: number,
	evaded: boolean,
	resistedBySuperArmor: boolean,
	interruptedAction: boolean,
	events: { string },
}

export type CcStepResult = {
	state: CcState,
	displacementX: number,
	displacementZ: number,
	heightY: number,
	hasIFrame: boolean,
	canAct: boolean,
	events: { string },
}

export type ClashInput = {
	playerDamage: number,
	playerStunDamage: number,
	playerHasIFrame: boolean,
	playerHasSuperArmor: boolean,
	playerSuperArmorDmgMult: number?,
	bossRawDamage: number,
	bossImpactType: ImpactType,
	bossKnockbackDist: number?,
	bossLaunchHeight: number?,
	bossDownDurationSec: number?,
	bossImpactDir: Vec2?,
}

export type ClashOutcome = {
	playerOutcome: ImpactOutcome,
	playerHitLanded: boolean,
	playerDamageDealt: number,
	playerStunDealt: number,
	clashedWithSuperArmor: boolean,
}

CombatCcRules.FLINCH_SEC = 0.35
CombatCcRules.KNOCKBACK_SEC = 0.45
CombatCcRules.LAUNCH_AIR_SEC = 0.65
CombatCcRules.DEFAULT_DOWN_SEC = 1.2
CombatCcRules.ROAR_STUN_SEC = 1.1
CombatCcRules.GETUP_SEC = 0.60
CombatCcRules.GETUP_IFRAME_END_SEC = 0.45

local MAX_PHASE_TRANSITIONS = 8
local DEFAULT_DIR: Vec2 = { x = 0, z = 1 }

local function isFinite(value: number?): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function nonNeg(value: number?): number
	if value == nil or not isFinite(value) or value < 0 then
		return 0
	end
	return value
end

local function finiteOr(value: number?, fallback: number): number
	if value == nil or not isFinite(value) then
		return fallback
	end
	return value
end

local function normalizeDir(dir: Vec2?): Vec2
	if dir == nil or not isFinite(dir.x) or not isFinite(dir.z) then
		return { x = DEFAULT_DIR.x, z = DEFAULT_DIR.z }
	end
	local length = math.sqrt(dir.x * dir.x + dir.z * dir.z)
	if length < 1e-6 or not isFinite(length) then
		return { x = DEFAULT_DIR.x, z = DEFAULT_DIR.z }
	end
	return { x = dir.x / length, z = dir.z / length }
end

local function clipFor(phase: CcPhase): string
	if phase == "Flinch" or phase == "Knockback" or phase == "RoarStun" or phase == "Stunned" then
		return "Player_Common_Hit"
	end
	if phase == "Launched" then
		return "Player_Common_Launch"
	end
	if phase == "KnockedDown" then
		return "Player_Common_Knockdown"
	end
	if phase == "Getup" then
		return "Player_Common_Getup"
	end
	return ""
end

local function copyState(state: CcState): CcState
	return {
		phase = state.phase,
		elapsedSec = state.elapsedSec,
		durationSec = state.durationSec,
		downDurationSec = state.downDurationSec,
		getupDurationSec = state.getupDurationSec,
		getupIFrameEndSec = state.getupIFrameEndSec,
		launchHeight = state.launchHeight,
		knockbackDist = state.knockbackDist,
		movedDist = state.movedDist,
		impactDir = { x = state.impactDir.x, z = state.impactDir.z },
		hasIFrame = state.hasIFrame,
		canAct = state.canAct,
		animClipName = state.animClipName,
	}
end

local function enterPhase(state: CcState, phase: CcPhase, duration: number)
	state.phase = phase
	state.elapsedSec = 0
	state.durationSec = duration
	state.animClipName = clipFor(phase)
	state.canAct = phase == "None"
	state.hasIFrame = phase == "Getup" and state.getupIFrameEndSec > 0
end

local function outcome(
	state: CcState,
	appliedDamage: number,
	evaded: boolean,
	resisted: boolean,
	interrupted: boolean,
	events: { string }
): ImpactOutcome
	return {
		state = state,
		appliedDamage = appliedDamage,
		evaded = evaded,
		resistedBySuperArmor = resisted,
		interruptedAction = interrupted,
		events = events,
	}
end

function CombatCcRules.createNone(): CcState
	return {
		phase = "None",
		elapsedSec = 0,
		durationSec = 0,
		downDurationSec = 0,
		getupDurationSec = CombatCcRules.GETUP_SEC,
		getupIFrameEndSec = CombatCcRules.GETUP_IFRAME_END_SEC,
		launchHeight = 0,
		knockbackDist = 0,
		movedDist = 0,
		impactDir = { x = DEFAULT_DIR.x, z = DEFAULT_DIR.z },
		hasIFrame = false,
		canAct = true,
		animClipName = "",
	}
end

function CombatCcRules.applyImpact(state: CcState, input: ImpactInput): ImpactOutcome
	local rawDamage = nonNeg(input.rawDamage)

	if input.targetHasIFrame == true or state.hasIFrame == true then
		return outcome(copyState(state), 0, true, false, false, { "CcEvaded" })
	end

	if input.targetHasSuperArmor == true then
		local mult = math.clamp(finiteOr(input.targetSuperArmorDmgMult, 1), 0, 1)
		return outcome(copyState(state), rawDamage * mult, false, true, false, { "SuperArmorTanked" })
	end

	if input.damageOnly == true then
		return outcome(copyState(state), rawDamage, false, false, false, { "DamageOnlyTick" })
	end

	local nextState = copyState(state)
	nextState.impactDir = normalizeDir(input.impactDir)
	nextState.knockbackDist = nonNeg(input.knockbackDist)
	nextState.launchHeight = nonNeg(input.launchHeight)
	nextState.movedDist = 0
	nextState.getupDurationSec = CombatCcRules.GETUP_SEC
	nextState.getupIFrameEndSec = CombatCcRules.GETUP_IFRAME_END_SEC

	local downDuration = CombatCcRules.DEFAULT_DOWN_SEC
	if input.downDurationSec ~= nil and isFinite(input.downDurationSec) then
		downDuration = nonNeg(input.downDurationSec)
	end

	local impactType = input.impactType
	if impactType == "Launch" then
		nextState.downDurationSec = downDuration
		enterPhase(nextState, "Launched", CombatCcRules.LAUNCH_AIR_SEC)
	elseif impactType == "Knockdown" then
		nextState.downDurationSec = downDuration
		enterPhase(nextState, "KnockedDown", downDuration)
	elseif impactType == "Knockback" then
		nextState.downDurationSec = 0
		enterPhase(nextState, "Knockback", CombatCcRules.KNOCKBACK_SEC)
	elseif impactType == "Stun" then
		local stunSec = if input.stunDurationSec ~= nil
				and isFinite(input.stunDurationSec)
				and (input.stunDurationSec :: number) > 0
			then input.stunDurationSec :: number
			else CombatCcRules.ROAR_STUN_SEC
		nextState.downDurationSec = 0
		enterPhase(nextState, "Stunned", stunSec)
	elseif impactType == "RoarStun" then
		local stunSec = if input.stunDurationSec ~= nil
				and isFinite(input.stunDurationSec)
				and (input.stunDurationSec :: number) > 0
			then input.stunDurationSec :: number
			else CombatCcRules.ROAR_STUN_SEC
		nextState.downDurationSec = 0
		enterPhase(nextState, "RoarStun", stunSec)
	else
		nextState.downDurationSec = 0
		enterPhase(nextState, "Flinch", CombatCcRules.FLINCH_SEC)
	end

	return outcome(nextState, rawDamage, false, false, true, { "CcEntered:" .. nextState.phase })
end

-- Horizontal travel along impactDir for the phases that move the player.
local function travelAt(state: CcState, elapsed: number): number
	if state.phase ~= "Launched" and state.phase ~= "Knockback" then
		return 0
	end
	if state.durationSec <= 0 then
		return state.knockbackDist
	end
	return state.knockbackDist * math.clamp(elapsed / state.durationSec, 0, 1)
end

local function finishPhase(state: CcState, events: { string })
	local phase = state.phase
	if phase == "Launched" then
		table.insert(events, "Landed")
		if state.downDurationSec > 0 then
			enterPhase(state, "KnockedDown", state.downDurationSec)
		else
			enterPhase(state, "Getup", state.getupDurationSec)
			table.insert(events, "GetupStarted")
		end
	elseif phase == "KnockedDown" then
		enterPhase(state, "Getup", state.getupDurationSec)
		table.insert(events, "GetupStarted")
	else
		-- Flinch / Knockback / RoarStun / Getup all end back at None.
		enterPhase(state, "None", 0)
		table.insert(events, "CcEnded")
	end
end

function CombatCcRules.step(state: CcState, dt: number): CcStepResult
	local current = copyState(state)
	local events: { string } = {}
	local displacementX = 0
	local displacementZ = 0
	local remaining = dt
	if not isFinite(remaining) or remaining < 0 then
		remaining = 0
	end

	local guard = 0
	while current.phase ~= "None" and guard < MAX_PHASE_TRANSITIONS do
		guard += 1
		local room = math.max(0, current.durationSec - current.elapsedSec)
		local slice = math.min(remaining, room)
		local oldElapsed = current.elapsedSec
		local newElapsed = oldElapsed + slice

		local delta = travelAt(current, newElapsed) - travelAt(current, oldElapsed)
		displacementX += current.impactDir.x * delta
		displacementZ += current.impactDir.z * delta
		current.movedDist += delta
		current.elapsedSec = newElapsed
		remaining -= slice

		if current.phase == "Getup" then
			if oldElapsed < current.getupIFrameEndSec and newElapsed >= current.getupIFrameEndSec then
				table.insert(events, "GetupIFrameEnd")
			end
			current.hasIFrame = newElapsed < current.getupIFrameEndSec
		end

		if newElapsed + 1e-9 >= current.durationSec then
			finishPhase(current, events)
		else
			break
		end
	end

	local heightY = 0
	if current.phase == "Launched" and current.durationSec > 0 then
		local u = math.clamp(current.elapsedSec / current.durationSec, 0, 1)
		heightY = current.launchHeight * 4 * u * (1 - u)
	end

	return {
		state = current,
		displacementX = displacementX,
		displacementZ = displacementZ,
		heightY = heightY,
		hasIFrame = current.hasIFrame,
		canAct = current.canAct,
		events = events,
	}
end

function CombatCcRules.resolveClash(playerCc: CcState, input: ClashInput): ClashOutcome
	local playerOutcome = CombatCcRules.applyImpact(playerCc, {
		impactType = input.bossImpactType,
		rawDamage = input.bossRawDamage,
		impactDir = input.bossImpactDir,
		knockbackDist = input.bossKnockbackDist,
		launchHeight = input.bossLaunchHeight,
		downDurationSec = input.bossDownDurationSec,
		targetHasIFrame = input.playerHasIFrame,
		targetHasSuperArmor = input.playerHasSuperArmor,
		targetSuperArmorDmgMult = input.playerSuperArmorDmgMult,
	})
	local landed = not playerOutcome.interruptedAction
	return {
		playerOutcome = playerOutcome,
		playerHitLanded = landed,
		playerDamageDealt = if landed then nonNeg(input.playerDamage) else 0,
		playerStunDealt = if landed then nonNeg(input.playerStunDamage) else 0,
		clashedWithSuperArmor = playerOutcome.resistedBySuperArmor,
	}
end

return CombatCcRules
