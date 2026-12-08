--!strict
-- Boss action FSM: four damage channels, one-time part breaks, and pattern timelines.
-- Phase timings come from BossPatternDataSheet. Stun and knockdown lengths are status windows.

local loadModule = require :: any
local WeightedRollRules = if script
	then require((script.Parent :: any).WeightedRollRules)
	else loadModule("./WeightedRollRules")

local BossCombatFSM = {}

export type BossPhase = "Idle" | "Telegraph" | "Active" | "Recovery" | "Stunned" | "KnockedDown" | "Dead"

export type HitZone = "Weak" | "Normal" | "Armored"

export type BossPartConfig = {
	breakPartId: string,
	hitZone: HitZone,
	hitZoneMult: number,
	breakThresholdRatio: number,
	breakRewardItemId: number,
	breakRewardCount: number,
}

export type BossPatternConfig = {
	id: number,
	patternCode: string,
	weight: number,
	minRange: number,
	maxRange: number,
	telegraphSec: number,
	hitStartSec: number,
	hitEndSec: number,
	recoveryEndSec: number,
	damageMult: number,
	targetThreatWeight: number,
	targetDistWeight: number,
	animClipName: string,
}

export type BossPartRuntime = {
	breakPartId: string,
	threshold: number,
	accumulated: number,
	broken: boolean,
}

export type BossState = {
	phase: BossPhase,
	hp: number,
	maxHp: number,
	stunAccum: number,
	stunThreshold: number,
	knockdownAccum: number,
	knockdownThreshold: number,
	phaseElapsed: number,
	statusDuration: number,
	activePattern: BossPatternConfig?,
	parts: { [string]: BossPartRuntime },
}

export type BossHitInput = {
	damage: number,
	stunDamage: number,
	knockdownDamage: number,
	partBreakDamage: number,
	partId: string?,
}

export type BonusDrop = {
	itemId: number,
	count: number,
}

export type BossHitResult = {
	state: BossState,
	appliedHpDamage: number,
	triggeredStun: boolean,
	triggeredKnockdown: boolean,
	brokenPartId: string?,
	bonusDrop: BonusDrop?,
	bossKilled: boolean,
}

local STUN_SEC = 3
local KNOCKDOWN_SEC = 3.5
local THRESHOLD_GROWTH = 1.25

local function nonNegative(value: number): number
	if value ~= value or value < 0 or value == math.huge then
		return 0
	end
	return value
end

local function finiteMult(value: number): number
	if value ~= value or value == math.huge or value == -math.huge then
		return 1
	end
	return value
end

local function usableWeight(weight: number): boolean
	return weight == weight and weight > 0 and weight < math.huge
end

local function copyPattern(pattern: BossPatternConfig): BossPatternConfig
	return {
		id = pattern.id,
		patternCode = pattern.patternCode,
		weight = pattern.weight,
		minRange = pattern.minRange,
		maxRange = pattern.maxRange,
		telegraphSec = pattern.telegraphSec,
		hitStartSec = pattern.hitStartSec,
		hitEndSec = pattern.hitEndSec,
		recoveryEndSec = pattern.recoveryEndSec,
		damageMult = pattern.damageMult,
		targetThreatWeight = pattern.targetThreatWeight,
		targetDistWeight = pattern.targetDistWeight,
		animClipName = pattern.animClipName,
	}
end

local function copyParts(parts: { [string]: BossPartRuntime }): { [string]: BossPartRuntime }
	local copy: { [string]: BossPartRuntime } = {}
	for partId, part in parts do
		copy[partId] = {
			breakPartId = part.breakPartId,
			threshold = part.threshold,
			accumulated = part.accumulated,
			broken = part.broken,
		}
	end
	return copy
end

local function copyState(state: BossState): BossState
	return {
		phase = state.phase,
		hp = state.hp,
		maxHp = state.maxHp,
		stunAccum = state.stunAccum,
		stunThreshold = state.stunThreshold,
		knockdownAccum = state.knockdownAccum,
		knockdownThreshold = state.knockdownThreshold,
		phaseElapsed = state.phaseElapsed,
		statusDuration = state.statusDuration,
		activePattern = if state.activePattern ~= nil then copyPattern(state.activePattern) else nil,
		parts = copyParts(state.parts),
	}
end

local function enterStatus(state: BossState, phase: BossPhase, duration: number)
	state.phase = phase
	state.phaseElapsed = 0
	state.statusDuration = duration
	state.activePattern = nil
end

function BossCombatFSM.createInitial(
	maxHp: number,
	stunThreshold: number,
	knockdownThreshold: number,
	parts: { BossPartConfig }
): BossState
	local hp = nonNegative(maxHp)
	local runtime: { [string]: BossPartRuntime } = {}
	for _, part in parts do
		local ratio = part.breakThresholdRatio
		if ratio ~= ratio or ratio < 0 or ratio == math.huge then
			ratio = 0
		end
		runtime[part.breakPartId] = {
			breakPartId = part.breakPartId,
			threshold = math.max(1, math.floor(hp * ratio + 0.5)),
			accumulated = 0,
			broken = false,
		}
	end
	return {
		phase = "Idle",
		hp = hp,
		maxHp = hp,
		stunAccum = 0,
		stunThreshold = nonNegative(stunThreshold),
		knockdownAccum = 0,
		knockdownThreshold = nonNegative(knockdownThreshold),
		phaseElapsed = 0,
		statusDuration = 0,
		activePattern = nil,
		parts = runtime,
	}
end

function BossCombatFSM.applyHit(
	state: BossState,
	hit: BossHitInput,
	partsById: { [string]: BossPartConfig }
): BossHitResult
	if state.phase == "Dead" or state.hp <= 0 then
		return {
			state = copyState(state),
			appliedHpDamage = 0,
			triggeredStun = false,
			triggeredKnockdown = false,
			brokenPartId = nil,
			bonusDrop = nil,
			bossKilled = false,
		}
	end

	local mult = 1
	if hit.partId ~= nil then
		local partConfig = partsById[hit.partId]
		if partConfig ~= nil then
			mult = finiteMult(partConfig.hitZoneMult)
		end
	end

	local nextState = copyState(state)
	local applied = nonNegative(hit.damage) * mult
	local hp = state.hp - applied
	local bossKilled = false
	if hp ~= hp or hp <= 0 then
		hp = 0
		bossKilled = true
	end
	nextState.hp = hp

	local triggeredStun = false
	local triggeredKnockdown = false
	if bossKilled then
		nextState.phase = "Dead"
		nextState.phaseElapsed = 0
		nextState.statusDuration = 0
		nextState.activePattern = nil
	else
		if nextState.stunThreshold > 0 then
			nextState.stunAccum += nonNegative(hit.stunDamage)
			if nextState.stunAccum >= nextState.stunThreshold then
				nextState.stunAccum = 0
				nextState.stunThreshold *= THRESHOLD_GROWTH
				triggeredStun = true
			end
		end
		if nextState.knockdownThreshold > 0 then
			nextState.knockdownAccum += nonNegative(hit.knockdownDamage)
			if nextState.knockdownAccum >= nextState.knockdownThreshold then
				nextState.knockdownAccum = 0
				nextState.knockdownThreshold *= THRESHOLD_GROWTH
				triggeredKnockdown = true
			end
		end
		if triggeredKnockdown then
			enterStatus(nextState, "KnockedDown", KNOCKDOWN_SEC)
		elseif triggeredStun then
			enterStatus(nextState, "Stunned", STUN_SEC)
		end
	end

	local brokenPartId: string? = nil
	local bonusDrop: BonusDrop? = nil
	if hit.partId ~= nil then
		local part = nextState.parts[hit.partId]
		if part ~= nil and not part.broken then
			part.accumulated += nonNegative(hit.partBreakDamage)
			if part.accumulated >= part.threshold then
				part.broken = true
				brokenPartId = part.breakPartId
				local partConfig = partsById[hit.partId]
				if partConfig ~= nil then
					bonusDrop = {
						itemId = partConfig.breakRewardItemId,
						count = partConfig.breakRewardCount,
					}
				end
			end
		end
	end

	return {
		state = nextState,
		appliedHpDamage = applied,
		triggeredStun = triggeredStun,
		triggeredKnockdown = triggeredKnockdown,
		brokenPartId = brokenPartId,
		bonusDrop = bonusDrop,
		bossKilled = bossKilled,
	}
end

function BossCombatFSM.choosePattern(
	patterns: { BossPatternConfig },
	targetDistance: number,
	rng: () -> number
): BossPatternConfig?
	local distance = targetDistance
	if distance ~= distance or distance == math.huge or distance == -math.huge then
		distance = 0
	end

	local function collect(
		list: { BossPatternConfig }
	): ({ WeightedRollRules.WeightedEntry }, { [number]: BossPatternConfig })
		local entries: { WeightedRollRules.WeightedEntry } = {}
		local byId: { [number]: BossPatternConfig } = {}
		for _, pattern in list do
			if usableWeight(pattern.weight) and byId[pattern.id] == nil then
				table.insert(entries, {
					id = pattern.id,
					weight = pattern.weight,
				})
				byId[pattern.id] = pattern
			end
		end
		return entries, byId
	end

	local matching: { BossPatternConfig } = {}
	for _, pattern in patterns do
		if distance >= pattern.minRange and distance <= pattern.maxRange then
			table.insert(matching, pattern)
		end
	end
	local pool = if #matching > 0 then matching else patterns
	local entries, byId = collect(pool)
	if #entries == 0 then
		return nil
	end
	return byId[WeightedRollRules.roll(entries, rng)]
end

function BossCombatFSM.startPattern(state: BossState, pattern: BossPatternConfig): BossState
	if state.phase == "Dead" then
		return copyState(state)
	end
	local nextState = copyState(state)
	nextState.phase = "Telegraph"
	nextState.phaseElapsed = 0
	nextState.statusDuration = 0
	nextState.activePattern = copyPattern(pattern)
	return nextState
end

local function advanceStatus(state: BossState, dt: number): BossState
	local nextState = copyState(state)
	local duration = state.statusDuration
	if duration <= 0 or state.phaseElapsed + dt >= duration then
		nextState.phase = "Idle"
		nextState.phaseElapsed = 0
		nextState.statusDuration = 0
		nextState.activePattern = nil
		return nextState
	end
	nextState.phaseElapsed = state.phaseElapsed + dt
	return nextState
end

local function advancePattern(state: BossState, dt: number): (BossState, { string })
	local pattern = state.activePattern
	if pattern == nil then
		local nextState = copyState(state)
		nextState.phase = "Idle"
		nextState.phaseElapsed = 0
		nextState.statusDuration = 0
		return nextState, {}
	end

	local events: { string } = {}
	local oldElapsed = state.phaseElapsed
	local newElapsed = oldElapsed + dt
	if oldElapsed < pattern.hitStartSec and newElapsed >= pattern.hitStartSec then
		table.insert(events, "HitStart")
	end
	if oldElapsed < pattern.hitEndSec and newElapsed >= pattern.hitEndSec then
		table.insert(events, "HitEnd")
	end

	local nextState = copyState(state)
	if newElapsed >= pattern.recoveryEndSec then
		nextState.phase = "Idle"
		nextState.phaseElapsed = 0
		nextState.statusDuration = 0
		nextState.activePattern = nil
		return nextState, events
	end

	nextState.phaseElapsed = newElapsed
	if newElapsed < pattern.hitStartSec then
		nextState.phase = "Telegraph"
	elseif newElapsed < pattern.hitEndSec then
		nextState.phase = "Active"
	else
		nextState.phase = "Recovery"
	end
	return nextState, events
end

function BossCombatFSM.step(state: BossState, dt: number): (BossState, { string })
	local elapsed = dt
	if elapsed ~= elapsed or elapsed < 0 or elapsed == math.huge then
		elapsed = 0
	end
	if state.phase == "Dead" or state.phase == "Idle" then
		return copyState(state), {}
	end
	if state.phase == "Stunned" or state.phase == "KnockedDown" then
		return advanceStatus(state, elapsed), {}
	end
	return advancePattern(state, elapsed)
end

return BossCombatFSM
