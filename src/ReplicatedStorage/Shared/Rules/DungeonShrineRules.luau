--!strict
-- One-time dungeon buff shrine. Pure: no Roblox globals, no mutation of inputs.

local DungeonShrineRules = {}

export type ShrineState = {
	activated: boolean,
	activatedByUserId: number?,
	activatedAt: number?,
}

export type ShrineBuffState = {
	atkMult: number,
	moveSpeedBonus: number,
	expiresAt: number,
}

export type ActivateResult = {
	accepted: boolean,
	reason: string?,
	nextState: ShrineState,
	buff: ShrineBuffState?,
}

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function finiteNonNeg(value: number, fallback: number): number
	if not isFinite(value) or value < 0 then
		return fallback
	end
	return value
end

local function finiteOr(value: unknown, fallback: number): number
	if type(value) ~= "number" or not isFinite(value) then
		return fallback
	end
	return value
end

local function copyState(state: ShrineState): ShrineState
	return {
		activated = state.activated == true,
		activatedByUserId = state.activatedByUserId,
		activatedAt = state.activatedAt,
	}
end

function DungeonShrineRules.createInitial(): ShrineState
	return {
		activated = false,
		activatedByUserId = nil,
		activatedAt = nil,
	}
end

function DungeonShrineRules.activate(
	state: ShrineState,
	userId: number,
	now: number,
	durationSec: number,
	atkBonus: number,
	moveSpeedBonus: number
): ActivateResult
	if state.activated == true then
		return {
			accepted = false,
			reason = "AlreadyActivated",
			nextState = copyState(state),
			buff = nil,
		}
	end
	if not isFinite(now) or not isFinite(durationSec) or durationSec <= 0 then
		return {
			accepted = false,
			reason = "InvalidInput",
			nextState = copyState(state),
			buff = nil,
		}
	end
	local clampedAtk = math.clamp(finiteNonNeg(atkBonus, 0), 0, 1)
	local clampedMove = math.clamp(finiteNonNeg(moveSpeedBonus, 0), 0, 0.5)
	return {
		accepted = true,
		nextState = {
			activated = true,
			activatedByUserId = userId,
			activatedAt = now,
		},
		buff = {
			atkMult = 1 + clampedAtk,
			moveSpeedBonus = clampedMove,
			expiresAt = now + durationSec,
		},
	}
end

function DungeonShrineRules.isBuffActive(buff: ShrineBuffState?, now: number): boolean
	if buff == nil or not isFinite(now) or not isFinite(buff.expiresAt) then
		return false
	end
	return now < buff.expiresAt
end

function DungeonShrineRules.resolveActiveMultipliers(
	atkMult: unknown,
	moveSpeedBonus: unknown,
	untilServer: unknown,
	nowServer: number
): (number, number, number)
	if
		type(untilServer) ~= "number"
		or not isFinite(untilServer)
		or not isFinite(nowServer)
		or untilServer <= nowServer
	then
		return 1, 0, 0
	end
	return math.clamp(finiteOr(atkMult, 1), 1, 2),
		math.clamp(finiteOr(moveSpeedBonus, 0), 0, 0.5),
		math.max(0, untilServer - nowServer)
end

return DungeonShrineRules
