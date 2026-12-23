--!strict
-- Pure 2-4P boss aggro: MainTarget vs PatternTarget, threat decay, lock/hysteresis, anti-kite.
-- Zero Roblox engine globals; callers inject clocks, candidates, and RNG.

local BossAggroRules = {}

BossAggroRules.THREAT_HALF_LIFE_SEC = 12.0
BossAggroRules.THREAT_DECAY_LAMBDA = math.log(2) / 12.0
BossAggroRules.MIN_LOCK_SEC = 3.0
BossAggroRules.CLOSE_CHALLENGER_DIST = 30.0
BossAggroRules.CURRENT_MELEE_DIST = 22.0
BossAggroRules.CLOSE_SWITCH_MULT = 1.20
BossAggroRules.FAR_VS_MELEE_SWITCH_MULT = 1.35
BossAggroRules.ANTI_KITE_DIST = 48.0
BossAggroRules.ANTI_KITE_DURATION_SEC = 4.0
BossAggroRules.ANTI_KITE_DECAY_MULT = 2.5
BossAggroRules.STUN_OR_BREAK_TOP_THREAT_RATIO = 0.15
BossAggroRules.GUARD_BLOCK_THREAT_BONUS = 0.12
BossAggroRules.PERFECT_GUARD_THREAT_BONUS = 0.25
BossAggroRules.PROXIMITY_PRESENCE_RATE = 0
BossAggroRules.WEAPON_THREAT_MULT = {
	Hammer = 1.20,
	Greatsword = 1.15,
	DualBlades = 1.00,
	Staff = 0.85,
}
BossAggroRules.PART_THREAT_MULT = {
	Body = 1.00,
	Default = 1.00,
	Tail = 0.90,
}

export type PatternTargetRule = "MainAggro" | "Farthest" | "RandomSubTarget" | "AllInArena"
export type TargetLossOutcome = "CancelAndRecast" | "HoldLockedPosition"

export type AggroState = {
	threatByUserId: { [number]: number },
	mainTargetUserId: number?,
	mainTargetLockedUntil: number,
	noDamageSecByUserId: { [number]: number },
	lastFarthestTargetUserId: number?,
}

export type AggroCandidate = {
	userId: number,
	distance: number,
	alive: boolean?,
	inArena: boolean?,
}

export type ThreatHitInput = {
	userId: number,
	appliedDamage: number,
	weaponType: string?,
	partId: string?,
	isMaxChargeOrSpecial: boolean?,
	triggeredStunOrBreak: boolean?,
	grantHitRewards: boolean?,
}

local DUST = 1e-6

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function nonNegativeFinite(value: any): number
	if not isFiniteNumber(value) or value < 0 then
		return 0
	end
	return value
end

local function copyNumberMap(source: { [number]: number }?): { [number]: number }
	local copy: { [number]: number } = {}
	if source ~= nil then
		for key, value in source do
			copy[key] = value
		end
	end
	return copy
end

local function copyState(state: AggroState): AggroState
	return {
		threatByUserId = copyNumberMap(state.threatByUserId),
		mainTargetUserId = state.mainTargetUserId,
		mainTargetLockedUntil = state.mainTargetLockedUntil,
		noDamageSecByUserId = copyNumberMap(state.noDamageSecByUserId),
		lastFarthestTargetUserId = state.lastFarthestTargetUserId,
	}
end

local function isEligibleCandidate(candidate: AggroCandidate): boolean
	if type(candidate) ~= "table" then
		return false
	end
	if not isFiniteNumber(candidate.userId) then
		return false
	end
	if candidate.alive == false or candidate.inArena == false then
		return false
	end
	return isFiniteNumber(candidate.distance) and candidate.distance >= 0
end

local function collectEligible(candidates: { AggroCandidate }?): { AggroCandidate }
	local eligible: { AggroCandidate } = {}
	local seen: { [number]: boolean } = {}
	if type(candidates) ~= "table" then
		return eligible
	end
	for _, candidate in candidates do
		if isEligibleCandidate(candidate) and seen[candidate.userId] ~= true then
			seen[candidate.userId] = true
			table.insert(eligible, {
				userId = candidate.userId,
				distance = candidate.distance,
				alive = candidate.alive,
				inArena = candidate.inArena,
			})
		end
	end
	return eligible
end

local function findCandidate(eligible: { AggroCandidate }, userId: number): AggroCandidate?
	for _, candidate in eligible do
		if candidate.userId == userId then
			return candidate
		end
	end
	return nil
end

local function betterByThreat(
	aThreat: number,
	aDist: number,
	aId: number,
	bThreat: number,
	bDist: number,
	bId: number
): boolean
	if aThreat ~= bThreat then
		return aThreat > bThreat
	end
	if aDist ~= bDist then
		return aDist < bDist
	end
	return aId < bId
end

local function nearestEligible(eligible: { AggroCandidate }): number
	local bestId = eligible[1].userId
	local bestDist = eligible[1].distance
	for index = 2, #eligible do
		local candidate = eligible[index]
		if candidate.distance < bestDist or (candidate.distance == bestDist and candidate.userId < bestId) then
			bestId = candidate.userId
			bestDist = candidate.distance
		end
	end
	return bestId
end

local function pickByThreatOrNearest(state: AggroState, eligible: { AggroCandidate }): number
	local anyPositive = false
	for _, candidate in eligible do
		if (state.threatByUserId[candidate.userId] or 0) > 0 then
			anyPositive = true
			break
		end
	end
	if not anyPositive then
		return nearestEligible(eligible)
	end
	local bestId = eligible[1].userId
	local bestThreat = state.threatByUserId[bestId] or 0
	local bestDist = eligible[1].distance
	for index = 2, #eligible do
		local candidate = eligible[index]
		local threat = state.threatByUserId[candidate.userId] or 0
		if
			threat > 0
			and (
				bestThreat <= 0
				or betterByThreat(threat, candidate.distance, candidate.userId, bestThreat, bestDist, bestId)
			)
		then
			bestId = candidate.userId
			bestThreat = threat
			bestDist = candidate.distance
		end
	end
	return bestId
end

function BossAggroRules.createInitial(): AggroState
	return {
		threatByUserId = {},
		mainTargetUserId = nil,
		mainTargetLockedUntil = 0,
		noDamageSecByUserId = {},
		lastFarthestTargetUserId = nil,
	}
end

function BossAggroRules.recordHitThreat(state: AggroState, input: ThreatHitInput): AggroState
	local nextState = copyState(state)
	if type(input) ~= "table" then
		return nextState
	end
	if input.grantHitRewards == false or not isFiniteNumber(input.userId) then
		return nextState
	end
	local uid = input.userId
	local dmg = nonNegativeFinite(input.appliedDamage)
	local weaponKey = if type(input.weaponType) == "string" then input.weaponType else ""
	local partKey = if type(input.partId) == "string" then input.partId else ""
	local mWeapon = BossAggroRules.WEAPON_THREAT_MULT[weaponKey] or 1.00
	local mPart = BossAggroRules.PART_THREAT_MULT[partKey] or 1.00
	local mAction = if input.isMaxChargeOrSpecial == true then 1.25 else 1.00
	local delta = dmg * mWeapon * mPart * mAction

	local topThreat = 0
	for _, threat in nextState.threatByUserId do
		if isFiniteNumber(threat) and threat > topThreat then
			topThreat = threat
		end
	end
	local afterHit = (nextState.threatByUserId[uid] or 0) + delta
	if afterHit > topThreat then
		topThreat = afterHit
	end
	nextState.threatByUserId[uid] = afterHit
	if input.triggeredStunOrBreak == true and topThreat > 0 then
		nextState.threatByUserId[uid] = (nextState.threatByUserId[uid] or 0)
			+ topThreat * BossAggroRules.STUN_OR_BREAK_TOP_THREAT_RATIO
	end
	if dmg > 0 then
		nextState.noDamageSecByUserId[uid] = 0
	end
	return nextState
end

function BossAggroRules.stepDecay(
	state: AggroState,
	dt: number,
	candidates: { AggroCandidate }?,
	excludeAntiKite: boolean?
): AggroState
	local nextState = copyState(state)
	if not isFiniteNumber(dt) or dt <= 0 then
		return nextState
	end

	local byUserId: { [number]: AggroCandidate } = {}
	if type(candidates) == "table" then
		for _, candidate in candidates do
			if
				type(candidate) == "table"
				and isFiniteNumber(candidate.userId)
				and candidate.alive ~= false
				and candidate.inArena ~= false
				and byUserId[candidate.userId] == nil
			then
				byUserId[candidate.userId] = candidate
			end
		end
	end

	local mainId = nextState.mainTargetUserId
	local mainCandidate = if mainId ~= nil then byUserId[mainId] else nil
	local mainEligible = mainCandidate ~= nil
	if mainId ~= nil and mainEligible and excludeAntiKite ~= true then
		if isFiniteNumber(mainCandidate.distance) and mainCandidate.distance >= BossAggroRules.ANTI_KITE_DIST then
			nextState.noDamageSecByUserId[mainId] = (nextState.noDamageSecByUserId[mainId] or 0) + dt
		else
			nextState.noDamageSecByUserId[mainId] = 0
		end
	end

	for userId, threat in nextState.threatByUserId do
		local currentThreat = if isFiniteNumber(threat) then threat else 0
		local isAntiKite = userId == nextState.mainTargetUserId
			and excludeAntiKite ~= true
			and mainCandidate ~= nil
			and isFiniteNumber(mainCandidate.distance)
			and mainCandidate.distance >= BossAggroRules.ANTI_KITE_DIST
			and (nextState.noDamageSecByUserId[userId] or 0) >= BossAggroRules.ANTI_KITE_DURATION_SEC
		local mult = if isAntiKite then BossAggroRules.ANTI_KITE_DECAY_MULT else 1.0
		local decayed = currentThreat * math.exp(-BossAggroRules.THREAT_DECAY_LAMBDA * dt * mult)
		if decayed < DUST then
			decayed = 0
		end
		nextState.threatByUserId[userId] = decayed
	end
	return nextState
end

function BossAggroRules.removeParticipant(state: AggroState, userId: number): AggroState
	local nextState = copyState(state)
	if not isFiniteNumber(userId) then
		return nextState
	end
	nextState.threatByUserId[userId] = nil
	nextState.noDamageSecByUserId[userId] = nil
	if nextState.mainTargetUserId == userId then
		nextState.mainTargetUserId = nil
		nextState.mainTargetLockedUntil = 0
	end
	if nextState.lastFarthestTargetUserId == userId then
		nextState.lastFarthestTargetUserId = nil
	end
	return nextState
end

function BossAggroRules.resolveMainTarget(
	state: AggroState,
	candidates: { AggroCandidate },
	now: number,
	bossIsIdle: boolean
): (AggroState, number?, boolean)
	local nextState = copyState(state)
	local eligible = collectEligible(candidates)
	if #eligible == 0 then
		local hadTarget = state.mainTargetUserId ~= nil
		nextState.mainTargetUserId = nil
		nextState.mainTargetLockedUntil = 0
		return nextState, nil, hadTarget
	end

	local currentId = nextState.mainTargetUserId
	local currentCandidate = if currentId ~= nil then findCandidate(eligible, currentId) else nil
	if currentId == nil or currentCandidate == nil then
		local picked = pickByThreatOrNearest(nextState, eligible)
		nextState.mainTargetUserId = picked
		nextState.mainTargetLockedUntil = (if isFiniteNumber(now) then now else 0) + BossAggroRules.MIN_LOCK_SEC
		return nextState, picked, picked ~= state.mainTargetUserId
	end

	local clock = if isFiniteNumber(now) then now else 0
	if bossIsIdle ~= true or clock < state.mainTargetLockedUntil then
		return nextState, currentId, false
	end

	local currentThreat = nextState.threatByUserId[currentId] or 0
	local currentDist = currentCandidate.distance
	local winnerId: number? = nil
	local winnerThreat = 0
	local winnerDist = 0
	for _, candidate in eligible do
		if candidate.userId ~= currentId then
			local cThreat = nextState.threatByUserId[candidate.userId] or 0
			if cThreat > 0 then
				local threshold = if candidate.distance <= BossAggroRules.CLOSE_CHALLENGER_DIST
					then BossAggroRules.CLOSE_SWITCH_MULT
					elseif currentDist <= BossAggroRules.CURRENT_MELEE_DIST then BossAggroRules.FAR_VS_MELEE_SWITCH_MULT
					else BossAggroRules.CLOSE_SWITCH_MULT
				local canSteal = (currentThreat <= 0 and cThreat > 0) or (cThreat >= currentThreat * threshold)
				if canSteal then
					if
						winnerId == nil
						or betterByThreat(
							cThreat,
							candidate.distance,
							candidate.userId,
							winnerThreat,
							winnerDist,
							winnerId
						)
					then
						winnerId = candidate.userId
						winnerThreat = cThreat
						winnerDist = candidate.distance
					end
				end
			end
		end
	end

	if winnerId ~= nil then
		nextState.mainTargetUserId = winnerId
		nextState.mainTargetLockedUntil = clock + BossAggroRules.MIN_LOCK_SEC
		return nextState, winnerId, true
	end
	return nextState, currentId, false
end

function BossAggroRules.selectPatternTarget(
	state: AggroState,
	rule: PatternTargetRule,
	candidates: { AggroCandidate },
	rng: () -> number
): (AggroState, number?)
	local nextState = copyState(state)
	local eligible = collectEligible(candidates)
	if #eligible == 0 then
		return nextState, nil
	end
	if #eligible == 1 then
		return nextState, eligible[1].userId
	end

	if rule == "Farthest" then
		table.sort(eligible, function(a: AggroCandidate, b: AggroCandidate): boolean
			if a.distance ~= b.distance then
				return a.distance > b.distance
			end
			return a.userId < b.userId
		end)
		local picked = eligible[1].userId
		if picked == state.lastFarthestTargetUserId and #eligible >= 2 then
			picked = eligible[2].userId
		end
		nextState.lastFarthestTargetUserId = picked
		return nextState, picked
	end

	if rule == "RandomSubTarget" then
		local pool: { AggroCandidate } = {}
		for _, candidate in eligible do
			if candidate.userId ~= state.mainTargetUserId then
				table.insert(pool, candidate)
			end
		end
		table.sort(pool, function(a: AggroCandidate, b: AggroCandidate): boolean
			return a.userId < b.userId
		end)
		if #pool > 0 then
			local roll = 0
			if type(rng) == "function" then
				roll = rng()
			end
			if not isFiniteNumber(roll) then
				roll = 0
			end
			local index = math.clamp(math.floor(roll * #pool) + 1, 1, #pool)
			return nextState, pool[index].userId
		end
		return nextState, state.mainTargetUserId
	end

	-- MainAggro / AllInArena (and unknown rules fall back to MainAggro).
	local mainId = state.mainTargetUserId
	if mainId ~= nil and findCandidate(eligible, mainId) ~= nil then
		return nextState, mainId
	end
	return nextState, nearestEligible(eligible)
end

function BossAggroRules.resolveTargetLossOutcome(locked: boolean): TargetLossOutcome
	if locked == true then
		return "HoldLockedPosition"
	end
	return "CancelAndRecast"
end

return BossAggroRules
