--!strict
-- 1F Lobby opt-in PVP. Eligibility, range, spawn protection, and anti-oneshot caps.
-- No Roblox globals. Callers pass positions, clocks, and config in.

local LobbyPvpRules = {}

export type PvpConfig = {
	damageScale: number,
	maxHpFractionPerHit: number,
	spawnProtectionSec: number,
	duelRangeGraceStuds: number,
}

export type PvpParticipant = {
	userId: number,
	inLobby: boolean,
	pvpEnabled: boolean,
	alive: boolean,
	pos: { x: number, z: number },
	maxHp: number,
	currentHp: number,
	hasIFrame: boolean?,
	spawnProtectedUntil: number?,
}

export type PvpHitInput = {
	attacker: PvpParticipant,
	defender: PvpParticipant,
	rawDamage: number,
	isCritical: boolean?,
	weaponRangeStuds: number,
	now: number,
}

export type PvpHitResult = {
	accepted: boolean,
	reason: string?,
	evaded: boolean,
	damage: number,
	isCritical: boolean,
	defenderNextHp: number,
	defenderDefeated: boolean,
}

local DEFAULT_CONFIG: PvpConfig = {
	damageScale = 0.35,
	maxHpFractionPerHit = 0.45,
	spawnProtectionSec = 3.0,
	duelRangeGraceStuds = 4.0,
}

LobbyPvpRules.DEFAULT_CONFIG = DEFAULT_CONFIG

local function finiteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function finitePositive(value: any): boolean
	return finiteNumber(value) and value > 0
end

local function safeHp(value: any): number
	if finiteNumber(value) and value >= 0 then
		return value
	end
	return 0
end

local function positionFinite(pos: any): boolean
	if type(pos) ~= "table" then
		return false
	end
	return finiteNumber(pos.x) and finiteNumber(pos.z)
end

local function rejected(reason: string, defenderNextHp: number): PvpHitResult
	return {
		accepted = false,
		reason = reason,
		evaded = false,
		damage = 0,
		isCritical = false,
		defenderNextHp = defenderNextHp,
		defenderDefeated = false,
	}
end

function LobbyPvpRules.canDuel(attacker: PvpParticipant, defender: PvpParticipant): (boolean, string?)
	if attacker.userId == defender.userId then
		return false, "SamePlayer"
	end
	if not attacker.inLobby or not defender.inLobby then
		return false, "NotInLobby"
	end
	if not attacker.pvpEnabled then
		return false, "AttackerPvpOff"
	end
	if not defender.pvpEnabled then
		return false, "DefenderPvpOff"
	end
	if not attacker.alive or not finitePositive(attacker.currentHp) then
		return false, "AttackerDead"
	end
	if not defender.alive or not finitePositive(defender.currentHp) then
		return false, "DefenderDead"
	end
	return true, nil
end

function LobbyPvpRules.isSpawnProtected(participant: PvpParticipant, now: number): boolean
	local untilTime = participant.spawnProtectedUntil
	if not finiteNumber(now) or not finiteNumber(untilTime) then
		return false
	end
	return now < (untilTime :: number)
end

local function hitInputValid(input: PvpHitInput): boolean
	local attacker = input.attacker
	local defender = input.defender
	if attacker == nil or defender == nil then
		return false
	end
	return finiteNumber(attacker.userId)
		and finiteNumber(defender.userId)
		and positionFinite(attacker.pos)
		and positionFinite(defender.pos)
		and finiteNumber(attacker.maxHp)
		and finiteNumber(attacker.currentHp)
		and finiteNumber(defender.maxHp)
		and finiteNumber(defender.currentHp)
		and finiteNumber(input.rawDamage)
		and finiteNumber(input.weaponRangeStuds)
		and finiteNumber(input.now)
		and defender.maxHp > 0
		and input.weaponRangeStuds >= 0
		and input.rawDamage >= 0
end

function LobbyPvpRules.resolveHit(input: PvpHitInput, config: PvpConfig?): PvpHitResult
	local cfg = if config ~= nil then config else DEFAULT_CONFIG
	if not hitInputValid(input) then
		local defenderHp = 0
		if input.defender ~= nil then
			defenderHp = safeHp(input.defender.currentHp)
		end
		return rejected("InvalidInput", defenderHp)
	end

	local attacker = input.attacker
	local defender = input.defender
	local canFight, duelReason = LobbyPvpRules.canDuel(attacker, defender)
	if not canFight then
		local reason = if duelReason ~= nil then duelReason else "SamePlayer"
		return rejected(reason, defender.currentHp)
	end

	local grace = cfg.duelRangeGraceStuds
	if not finiteNumber(grace) then
		grace = 0
	end
	local maxRange = input.weaponRangeStuds + math.max(0, grace)
	local dx = attacker.pos.x - defender.pos.x
	local dz = attacker.pos.z - defender.pos.z
	local distSq = (dx * dx) + (dz * dz)
	local rangeSq = maxRange * maxRange
	if distSq ~= distSq or distSq == math.huge or distSq > rangeSq then
		return rejected("OutOfRange", defender.currentHp)
	end
	if LobbyPvpRules.isSpawnProtected(defender, input.now) then
		return rejected("SpawnProtected", defender.currentHp)
	end
	if defender.hasIFrame == true then
		return {
			accepted = true,
			reason = "Evaded",
			evaded = true,
			damage = 0,
			isCritical = false,
			defenderNextHp = defender.currentHp,
			defenderDefeated = false,
		}
	end

	local scale = cfg.damageScale
	if not finiteNumber(scale) then
		scale = 0
	end
	local fraction = cfg.maxHpFractionPerHit
	if not finiteNumber(fraction) then
		fraction = DEFAULT_CONFIG.maxHpFractionPerHit
	end
	local scaled = input.rawDamage * math.max(0, scale)
	local capFraction = math.clamp(fraction, 0.05, 1.0)
	local hitCap = math.max(1, math.floor((defender.maxHp * capFraction) + 0.5))
	local damage = if scaled > 0 then math.min(hitCap, math.max(1, math.floor(scaled + 0.5))) else 0
	local defenderNextHp = math.max(0, defender.currentHp - damage)
	return {
		accepted = true,
		reason = nil,
		evaded = false,
		damage = damage,
		isCritical = input.isCritical == true,
		defenderNextHp = defenderNextHp,
		defenderDefeated = defenderNextHp <= 0,
	}
end

return LobbyPvpRules
