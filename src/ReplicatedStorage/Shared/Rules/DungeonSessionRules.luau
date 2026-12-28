--!strict
-- Vertical B1F–B15F sessions: party HP scaling, boss-arena lock, and respawn routing.
-- Every transition returns a new state table and does not mutate the caller's tables.

local DungeonSessionRules = {}

export type HpMultipliers = {
	[number]: number,
}

export type PendingScaleDown = {
	targetCount: number,
	applyAt: number,
}

export type ScaledEntity = {
	baseMaxHp: number,
	maxHp: number,
	currentHp: number,
	effectivePlayerCount: number,
	pendingScaleDown: PendingScaleDown?,
}

export type DungeonSessionState = {
	floor: number,
	maxPlayers: number,
	scaleDownDelaySec: number,
	dungeonPlayers: { [number]: boolean },
	bossZonePlayers: { [number]: boolean },
	encounterParticipants: { [number]: boolean },
	bossEncounterActive: boolean,
	barrierActive: boolean,
	fieldMobScaling: ScaledEntity,
	bossScaling: ScaledEntity,
}

export type RespawnDestination = "BossEntrance" | "DungeonEntrance"

local function nonNegative(value: number): number
	if value ~= value or value < 0 or value == math.huge then
		return 0
	end
	return value
end

local function nonNegativeDelay(value: number): number
	if value ~= value or value < 0 or value == math.huge then
		return 0
	end
	return value
end

local function wholePlayers(value: number): number
	if value ~= value or value < 1 or value == math.huge then
		return 0
	end
	return math.floor(value)
end

local function freshEntity(baseHp: number): ScaledEntity
	return {
		baseMaxHp = baseHp,
		maxHp = baseHp,
		currentHp = baseHp,
		effectivePlayerCount = 1,
		pendingScaleDown = nil,
	}
end

local function normalizePlayerCount(targetCount: number): number
	if targetCount ~= targetCount or targetCount == math.huge or targetCount == -math.huge then
		return 1
	end
	return math.clamp(math.floor(targetCount), 1, 4)
end

local function multiplierFor(hpMults: HpMultipliers, playerCount: number): number
	local mult = hpMults[playerCount]
	if mult == nil or mult ~= mult or mult < 0 or mult == math.huge then
		return 1
	end
	return mult
end

local function copyFlags(source: { [number]: boolean }): { [number]: boolean }
	local copy: { [number]: boolean } = {}
	for userId, present in source do
		if present then
			copy[userId] = true
		end
	end
	return copy
end

local function countFlags(source: { [number]: boolean }): number
	local total = 0
	for _, present in source do
		if present then
			total += 1
		end
	end
	return total
end

local function copyEntity(entity: ScaledEntity): ScaledEntity
	local pending: PendingScaleDown? = nil
	if entity.pendingScaleDown ~= nil then
		pending = {
			targetCount = entity.pendingScaleDown.targetCount,
			applyAt = entity.pendingScaleDown.applyAt,
		}
	end
	return {
		baseMaxHp = entity.baseMaxHp,
		maxHp = entity.maxHp,
		currentHp = entity.currentHp,
		effectivePlayerCount = entity.effectivePlayerCount,
		pendingScaleDown = pending,
	}
end

local function scaledEntity(entity: ScaledEntity, playerCount: number, mult: number): ScaledEntity
	local ratio = 0
	if entity.maxHp > 0 then
		ratio = entity.currentHp / entity.maxHp
	end
	if ratio ~= ratio or ratio < 0 then
		ratio = 0
	elseif ratio > 1 then
		ratio = 1
	end
	local maxHp = entity.baseMaxHp * mult
	if maxHp ~= maxHp or maxHp < 0 or maxHp == math.huge then
		maxHp = 0
	end
	return {
		baseMaxHp = entity.baseMaxHp,
		maxHp = maxHp,
		currentHp = maxHp * ratio,
		effectivePlayerCount = playerCount,
		pendingScaleDown = nil,
	}
end

local function copyState(state: DungeonSessionState): DungeonSessionState
	return {
		floor = state.floor,
		maxPlayers = state.maxPlayers,
		scaleDownDelaySec = state.scaleDownDelaySec,
		dungeonPlayers = copyFlags(state.dungeonPlayers),
		bossZonePlayers = copyFlags(state.bossZonePlayers),
		encounterParticipants = copyFlags(state.encounterParticipants),
		bossEncounterActive = state.bossEncounterActive,
		barrierActive = state.barrierActive,
		fieldMobScaling = copyEntity(state.fieldMobScaling),
		bossScaling = copyEntity(state.bossScaling),
	}
end

local function unlockIfBossZoneEmpty(state: DungeonSessionState, wasInBossZone: boolean)
	if not wasInBossZone or countFlags(state.bossZonePlayers) > 0 then
		return
	end
	state.barrierActive = false
	state.bossEncounterActive = false
	state.encounterParticipants = {}
	state.bossScaling = freshEntity(state.bossScaling.baseMaxHp)
end

function DungeonSessionRules.canAccessFloor(floor: number, highestClearedFloor: number, totalFloors: number?): boolean
	if type(floor) ~= "number" or floor ~= floor or floor < 1 or floor == math.huge then
		return false
	end
	local total = if type(totalFloors) == "number"
			and totalFloors == totalFloors
			and totalFloors < math.huge
		then math.max(0, math.floor(totalFloors))
		else 15
	local cleared = 0
	if
		type(highestClearedFloor) == "number"
		and highestClearedFloor == highestClearedFloor
		and highestClearedFloor < math.huge
	then
		cleared = math.max(0, math.floor(highestClearedFloor))
	end
	local accessible = math.min(total, cleared + 1)
	return math.floor(floor) <= accessible
end

function DungeonSessionRules.getFloorOriginY(floor: number, sizeStuds: number?): number
	local size = if sizeStuds ~= nil then sizeStuds else 500
	if size ~= size or size == math.huge or size == -math.huge then
		size = 500
	end
	local level = floor
	if level ~= level or level == math.huge or level == -math.huge then
		level = 0
	end
	return -size * level
end

function DungeonSessionRules.createSession(
	floor: number,
	maxPlayers: number,
	scaleDownDelaySec: number,
	sampleMobBaseHp: number,
	bossBaseHp: number
): DungeonSessionState
	local mobHp = nonNegative(sampleMobBaseHp)
	local bossHp = nonNegative(bossBaseHp)
	local level = floor
	if level ~= level or level == math.huge or level == -math.huge then
		level = 0
	end
	return {
		floor = level,
		maxPlayers = wholePlayers(maxPlayers),
		scaleDownDelaySec = nonNegativeDelay(scaleDownDelaySec),
		dungeonPlayers = {},
		bossZonePlayers = {},
		encounterParticipants = {},
		bossEncounterActive = false,
		barrierActive = false,
		fieldMobScaling = freshEntity(mobHp),
		bossScaling = freshEntity(bossHp),
	}
end

function DungeonSessionRules.updateEntityScaling(
	entity: ScaledEntity,
	targetCount: number,
	now: number,
	hpMults: HpMultipliers,
	delaySec: number
): ScaledEntity
	local clamped = normalizePlayerCount(targetCount)
	if clamped > entity.effectivePlayerCount then
		return scaledEntity(entity, clamped, multiplierFor(hpMults, clamped))
	end
	if clamped < entity.effectivePlayerCount then
		local copy = copyEntity(entity)
		local delay = nonNegativeDelay(delaySec)
		local applyAt = now + delay
		if applyAt ~= applyAt or applyAt == math.huge or applyAt == -math.huge then
			applyAt = now
		end
		copy.pendingScaleDown = {
			targetCount = clamped,
			applyAt = applyAt,
		}
		return copy
	end
	local copy = copyEntity(entity)
	copy.pendingScaleDown = nil
	return copy
end

function DungeonSessionRules.tickScaling(entity: ScaledEntity, now: number, hpMults: HpMultipliers): ScaledEntity
	local pending = entity.pendingScaleDown
	if pending == nil or now < pending.applyAt then
		return copyEntity(entity)
	end
	return scaledEntity(entity, pending.targetCount, multiplierFor(hpMults, pending.targetCount))
end

function DungeonSessionRules.joinDungeon(
	state: DungeonSessionState,
	userId: number,
	now: number,
	hpMults: HpMultipliers
): DungeonSessionState | string
	if state.dungeonPlayers[userId] then
		return copyState(state)
	end
	if countFlags(state.dungeonPlayers) >= state.maxPlayers then
		return "DungeonFull"
	end
	local nextState = copyState(state)
	nextState.dungeonPlayers[userId] = true
	nextState.fieldMobScaling = DungeonSessionRules.updateEntityScaling(
		nextState.fieldMobScaling,
		countFlags(nextState.dungeonPlayers),
		now,
		hpMults,
		nextState.scaleDownDelaySec
	)
	return nextState
end

function DungeonSessionRules.leaveDungeon(
	state: DungeonSessionState,
	userId: number,
	now: number,
	hpMults: HpMultipliers
): DungeonSessionState
	local nextState = copyState(state)
	if not nextState.dungeonPlayers[userId] then
		return nextState
	end
	local wasInBossZone = nextState.bossZonePlayers[userId] == true
	nextState.dungeonPlayers[userId] = nil
	nextState.bossZonePlayers[userId] = nil
	nextState.encounterParticipants[userId] = nil
	nextState.fieldMobScaling = DungeonSessionRules.updateEntityScaling(
		nextState.fieldMobScaling,
		countFlags(nextState.dungeonPlayers),
		now,
		hpMults,
		nextState.scaleDownDelaySec
	)
	nextState.bossScaling = DungeonSessionRules.updateEntityScaling(
		nextState.bossScaling,
		countFlags(nextState.bossZonePlayers),
		now,
		hpMults,
		nextState.scaleDownDelaySec
	)
	unlockIfBossZoneEmpty(nextState, wasInBossZone)
	return nextState
end

function DungeonSessionRules.enterBossZone(
	state: DungeonSessionState,
	userId: number,
	now: number,
	hpMults: HpMultipliers
): DungeonSessionState | string
	if not state.dungeonPlayers[userId] then
		return "NotInDungeon"
	end
	if state.bossZonePlayers[userId] then
		return copyState(state)
	end
	if state.barrierActive and not state.encounterParticipants[userId] then
		return "BarrierLocked"
	end
	local nextState = copyState(state)
	nextState.bossZonePlayers[userId] = true
	nextState.bossScaling = DungeonSessionRules.updateEntityScaling(
		nextState.bossScaling,
		countFlags(nextState.bossZonePlayers),
		now,
		hpMults,
		nextState.scaleDownDelaySec
	)
	return nextState
end

function DungeonSessionRules.leaveBossZone(
	state: DungeonSessionState,
	userId: number,
	now: number,
	hpMults: HpMultipliers
): DungeonSessionState | string
	if not state.bossZonePlayers[userId] then
		return copyState(state)
	end
	if state.barrierActive then
		return "BarrierLocked"
	end
	local nextState = copyState(state)
	nextState.bossZonePlayers[userId] = nil
	nextState.bossScaling = DungeonSessionRules.updateEntityScaling(
		nextState.bossScaling,
		countFlags(nextState.bossZonePlayers),
		now,
		hpMults,
		nextState.scaleDownDelaySec
	)
	unlockIfBossZoneEmpty(nextState, true)
	return nextState
end

function DungeonSessionRules.startBossEncounter(state: DungeonSessionState): (boolean, DungeonSessionState | string)
	if countFlags(state.bossZonePlayers) < 1 then
		return false, "NoPlayersInBossZone"
	end
	local nextState = copyState(state)
	nextState.encounterParticipants = copyFlags(state.bossZonePlayers)
	nextState.bossEncounterActive = true
	nextState.barrierActive = true
	return true, nextState
end

function DungeonSessionRules.onPlayerDeath(
	state: DungeonSessionState,
	userId: number,
	now: number,
	hpMults: HpMultipliers
): (DungeonSessionState, RespawnDestination)
	if not state.bossZonePlayers[userId] then
		return copyState(state), "DungeonEntrance"
	end
	local nextState = copyState(state)
	nextState.bossZonePlayers[userId] = nil
	nextState.encounterParticipants[userId] = nil
	nextState.bossScaling = DungeonSessionRules.updateEntityScaling(
		nextState.bossScaling,
		countFlags(nextState.bossZonePlayers),
		now,
		hpMults,
		nextState.scaleDownDelaySec
	)
	unlockIfBossZoneEmpty(nextState, true)
	return nextState, "BossEntrance"
end

function DungeonSessionRules.tick(state: DungeonSessionState, now: number, hpMults: HpMultipliers): DungeonSessionState
	local nextState = copyState(state)
	nextState.fieldMobScaling = DungeonSessionRules.tickScaling(nextState.fieldMobScaling, now, hpMults)
	nextState.bossScaling = DungeonSessionRules.tickScaling(nextState.bossScaling, now, hpMults)
	return nextState
end

return DungeonSessionRules
