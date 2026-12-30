--!strict
-- Pure B1F–B15F floor and boss-encounter orchestration. Inputs are never mutated.
-- Shared rules resolve through script ancestry in Roblox and relative requires under Lune.

local loadModule = require :: any
local gameRoot = if script then script.Parent.Parent.Parent.Parent :: any else nil
local rulesFolder = if gameRoot then gameRoot.ReplicatedStorage.Shared.Rules else nil
local configFolder = if gameRoot then gameRoot.ReplicatedStorage.Shared.Config else nil

local DungeonSessionRules = if rulesFolder
	then require(rulesFolder.DungeonSessionRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/DungeonSessionRules")
local DungeonLayoutRules = if rulesFolder
	then require(rulesFolder.DungeonLayoutRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/DungeonLayoutRules")
local BossCombatFSM = if rulesFolder
	then require(rulesFolder.BossCombatFSM)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/BossCombatFSM")
local BossAggroRules = if rulesFolder
	then require(rulesFolder.BossAggroRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/BossAggroRules")
local BossMultiStageRules = if rulesFolder
	then require(rulesFolder.BossMultiStageRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/BossMultiStageRules")
local BossGimmickRules = if rulesFolder
	then require(rulesFolder.BossGimmickRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/BossGimmickRules")
local DungeonTableLoader = if configFolder
	then require(configFolder.DungeonTableLoader)
	else loadModule("../../../ReplicatedStorage/Shared/Config/DungeonTableLoader")
local BossCutsceneRules = if rulesFolder
	then require(rulesFolder.BossCutsceneRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/BossCutsceneRules")
local BossSignatureBudgetRules = if rulesFolder
	then require(rulesFolder.BossSignatureBudgetRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/BossSignatureBudgetRules")
local BossNeutralHabitRules = if rulesFolder
	then require(rulesFolder.BossNeutralHabitRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/BossNeutralHabitRules")
local TutorialRules = if rulesFolder
	then require(rulesFolder.TutorialRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/TutorialRules")
local BossReviveRules = if rulesFolder
	then require(rulesFolder.BossReviveRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/BossReviveRules")

local DungeonRuntimeDomain = {}

export type FloorRuntimeState = {
	floor: number,
	ownerUserId: number,
	originY: number,
	entryMode: DungeonTableLoader.DungeonEntryMode,
	session: DungeonSessionRules.DungeonSessionState,
	boss: BossCombatFSM.BossState,
	aggro: BossAggroRules.AggroState,
	bossMainTargetUserId: number?,
	bossPatternTargetUserId: number?,
	bossTargetUserId: number?,
	bossRespawnAt: number?,
	bossCleared: boolean,
	clearReturnAt: number?,
	bossResetSeq: number,
	-- Never rewound on reset, so (bossResetSeq, bossCastSeq) stays unique for telegraph packets.
	bossCastSeq: number,
	bossIntroFreezeUntil: number?,
	threatByUserId: { [number]: number },
	patternCooldownUntil: { [number]: number },
	reflectCooldownUntil: number,
	lastMajorPatternCode: string?,
	lastPatternCode: string?,
	p047Triggered70: boolean,
	p047Triggered35: boolean,
	pendingP047WaveCount: number?,
	signatureBudget: BossSignatureBudgetRules.SignatureBudgetState,
	neutralSwingIndex: number,
	bossEntryReadyAt: number?,
	nextPatternAllowedAt: number?,
	pendingPostAttackDelaySec: number?,
	isTutorial: boolean?,
	downedPlayers: { [number]: BossReviveRules.DownedPlayerState }?,
	revivesUsedByUserId: { [number]: number }?,
	bossTimerStartedAt: number?,
	bossTimerExpiresAt: number?,
	bossTimerExpiredSeq: number?,
}

export type DungeonWorldState = {
	floors: { [number]: FloorRuntimeState },
	playerFloor: { [number]: number },
	memberOwner: { [number]: number },
}

export type PlayerCandidateInput = {
	userId: number,
	distance: number,
	alive: boolean?,
}

export type BossHitCommand = {
	userId: number,
	damage: number,
	stunDamage: number,
	knockdownDamage: number,
	partBreakDamage: number,
	partId: string?,
	attackSerial: number?,
	attackStartedAt: number?,
	weaponType: string?,
	isMaxChargeOrSpecial: boolean?,
}

export type BossHitOutcome = {
	accepted: boolean,
	reason: string?,
	nextWorld: DungeonWorldState,
	appliedHpDamage: number,
	triggeredStun: boolean,
	triggeredKnockdown: boolean,
	brokenPartId: string?,
	bonusDrop: BossCombatFSM.BonusDrop?,
	bossKilled: boolean,
	participantUserIds: { number },
	hunterExpReward: number,
	goldReward: number,
	triggeredPartBreakStagger: boolean,
	triggeredFlinch: boolean,
	breakRecipientUserIds: { number },
	damageState: BossCombatFSM.BossDamageState,
	-- False for Invulnerable/Reflect/rejected hits: callers must not grant gauge, buffs, or lifesteal.
	grantHitRewards: boolean,
	reflectedDamage: number,
}

export type FloorStepEvent = {
	floor: number,
	kind: "PatternStarted"
		| "PatternCancelled"
		| "BossTrackStop"
		| "BossHitStart"
		| "BossHitEnd"
		| "BossRespawned"
		| "BossReset"
		| "ClearReturnExpired"
		| "MainTargetChanged"
		| "ApproachStarted"
		| "ApproachEnded"
		| "BossTimerStarted"
		| "BossTimerExpired"
		| "PlayerAutoRevivedOutside",
	castId: number?,
	stageId: number?,
	resetSeq: number?,
	patternCode: string?,
	targetUserId: number?,
	ejectedUserIds: { number }?,
	mainTargetUserId: number?,
	patternTargetUserId: number?,
	p047WaveCount: number?,
	p065Variant: ("LeftSwipe" | "RightSwipe" | "FlankCheck")?,
	basicAttackVariant: BossMultiStageRules.BasicAttackVariant?,
	damage: number?,
	impactType: string?,
	knockbackDist: number?,
	launchHeight: number?,
	downDurationSec: number?,
	hitstopSec: number?,
	cameraShakePreset: string?,
	moveDist: number?,
	effectiveHitboxRange: number?,
}

-- Attaches pattern impact/feel metadata (nil fields for legacy synthetic patterns stay nil).
local function withPatternFeel(event: FloorStepEvent, pattern: BossCombatFSM.BossPatternConfig): FloorStepEvent
	event.impactType = pattern.impactType
	event.knockbackDist = pattern.knockbackDist
	event.launchHeight = pattern.launchHeight
	event.downDurationSec = pattern.downDurationSec
	event.hitstopSec = pattern.hitstopSec
	event.cameraShakePreset = pattern.cameraShakePreset
	event.moveDist = pattern.moveDist
	return event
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

local function copyThreat(source: { [number]: number }): { [number]: number }
	local copy: { [number]: number } = {}
	for userId, threat in source do
		copy[userId] = threat
	end
	return copy
end

local function copyDowned(
	source: { [number]: BossReviveRules.DownedPlayerState }?
): { [number]: BossReviveRules.DownedPlayerState }
	local copy: { [number]: BossReviveRules.DownedPlayerState } = {}
	if source ~= nil then
		for userId, entry in source do
			copy[userId] = {
				downedAt = entry.downedAt,
				reviveReadyAt = entry.reviveReadyAt,
				autoOutsideAt = entry.autoOutsideAt,
			}
		end
	end
	return copy
end

local function reviveConfigFrom(data: DungeonTableLoader.LoadedDungeonData): BossReviveRules.ReviveConfig
	return BossReviveRules.normalizeConfig(data)
end

local function copyPattern(pattern: BossCombatFSM.BossPatternConfig): BossCombatFSM.BossPatternConfig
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
		patternCategory = pattern.patternCategory,
		moveDist = pattern.moveDist,
		moveStartSec = pattern.moveStartSec,
		moveEndSec = pattern.moveEndSec,
		trackStopSec = pattern.trackStopSec,
		telegraphShape = pattern.telegraphShape,
		hitboxRange = pattern.hitboxRange,
		hitboxWidth = pattern.hitboxWidth,
		impactType = pattern.impactType,
		knockbackDist = pattern.knockbackDist,
		launchHeight = pattern.launchHeight,
		downDurationSec = pattern.downDurationSec,
		hitstopSec = pattern.hitstopSec,
		cameraShakePreset = pattern.cameraShakePreset,
		cooldownSec = pattern.cooldownSec,
		minHpRatio = pattern.minHpRatio,
		maxHpRatio = pattern.maxHpRatio,
		enrageWeightMult = pattern.enrageWeightMult,
		requiredUnbrokenPart = pattern.requiredUnbrokenPart,
		requiredBrokenPart = pattern.requiredBrokenPart,
		weakenedByBrokenPart = pattern.weakenedByBrokenPart,
		brokenDamageMult = pattern.brokenDamageMult,
		brokenRangeMult = pattern.brokenRangeMult,
		castDamageState = pattern.castDamageState,
		activeDamageState = pattern.activeDamageState,
		recoveryDamageState = pattern.recoveryDamageState,
		superArmorHardDmgMult = pattern.superArmorHardDmgMult,
		reflectDamageRatio = pattern.reflectDamageRatio,
		targetRule = pattern.targetRule,
	}
end

local function copyBoss(state: BossCombatFSM.BossState): BossCombatFSM.BossState
	local parts: { [string]: BossCombatFSM.BossPartRuntime } = {}
	for partId, part in state.parts do
		parts[partId] = {
			breakPartId = part.breakPartId,
			threshold = part.threshold,
			accumulated = part.accumulated,
			broken = part.broken,
		}
	end
	local reflectedSerials: { [string]: boolean } = {}
	for serial, present in state.reflectedAttackSerials or {} do
		reflectedSerials[serial] = present
	end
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
		parts = parts,
		stunDurationSec = state.stunDurationSec,
		knockdownDurationSec = state.knockdownDurationSec,
		enrageHpRatio = state.enrageHpRatio,
		enrageSpeedMult = state.enrageSpeedMult,
		enrageDamageMult = state.enrageDamageMult,
		headHitHeightStuds = state.headHitHeightStuds,
		isEnraged = state.isEnraged,
		facingLocked = state.facingLocked,
		movedDistInPattern = state.movedDistInPattern,
		flinchAccum = state.flinchAccum,
		flinchDamageRatio = state.flinchDamageRatio,
		flinchDurationSec = state.flinchDurationSec,
		damageStateOverride = state.damageStateOverride,
		reflectActive = state.reflectActive,
		damageReductionRatio = state.damageReductionRatio,
		reflectStartedAt = state.reflectStartedAt,
		reflectedAttackSerials = reflectedSerials,
		pendingStatusBreak = state.pendingStatusBreak,
	}
end

local function copyEntity(entity: DungeonSessionRules.ScaledEntity): DungeonSessionRules.ScaledEntity
	local pending: DungeonSessionRules.PendingScaleDown? = nil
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

local function copySession(state: DungeonSessionRules.DungeonSessionState): DungeonSessionRules.DungeonSessionState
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

local function copyAggro(source: BossAggroRules.AggroState?): BossAggroRules.AggroState
	if source == nil then
		return BossAggroRules.createInitial()
	end
	return {
		threatByUserId = copyThreat(source.threatByUserId),
		mainTargetUserId = source.mainTargetUserId,
		mainTargetLockedUntil = source.mainTargetLockedUntil,
		noDamageSecByUserId = copyThreat(source.noDamageSecByUserId),
		lastFarthestTargetUserId = source.lastFarthestTargetUserId,
	}
end

local function finiteCooldownClock(value: any): number
	if type(value) ~= "number" or value ~= value or math.abs(value) == math.huge or value < 0 then
		return 0
	end
	return value
end

local function copyFloor(floorState: FloorRuntimeState): FloorRuntimeState
	local aggroCopy = copyAggro(floorState.aggro)
	-- Keep direct threatByUserId mutations from legacy callers/tests reflected inside aggro.
	for userId, value in floorState.threatByUserId do
		if aggroCopy.threatByUserId[userId] ~= value then
			aggroCopy.threatByUserId[userId] = value
		end
	end
	return {
		floor = floorState.floor,
		ownerUserId = floorState.ownerUserId,
		originY = floorState.originY,
		entryMode = floorState.entryMode,
		session = copySession(floorState.session),
		boss = copyBoss(floorState.boss),
		aggro = aggroCopy,
		bossMainTargetUserId = floorState.bossMainTargetUserId,
		bossPatternTargetUserId = floorState.bossPatternTargetUserId,
		bossTargetUserId = floorState.bossTargetUserId,
		bossRespawnAt = floorState.bossRespawnAt,
		bossCleared = floorState.bossCleared == true,
		clearReturnAt = floorState.clearReturnAt,
		bossResetSeq = floorState.bossResetSeq,
		bossCastSeq = floorState.bossCastSeq,
		bossIntroFreezeUntil = floorState.bossIntroFreezeUntil,
		threatByUserId = aggroCopy.threatByUserId,
		patternCooldownUntil = copyThreat(floorState.patternCooldownUntil),
		reflectCooldownUntil = finiteCooldownClock(floorState.reflectCooldownUntil),
		lastMajorPatternCode = floorState.lastMajorPatternCode,
		lastPatternCode = floorState.lastPatternCode,
		p047Triggered70 = floorState.p047Triggered70 == true,
		p047Triggered35 = floorState.p047Triggered35 == true,
		pendingP047WaveCount = floorState.pendingP047WaveCount,
		signatureBudget = if floorState.signatureBudget ~= nil
			then BossSignatureBudgetRules.onHpRatioChanged(floorState.signatureBudget, 1, 1)
			else BossSignatureBudgetRules.createInitial(0),
		neutralSwingIndex = floorState.neutralSwingIndex or 0,
		bossEntryReadyAt = floorState.bossEntryReadyAt,
		nextPatternAllowedAt = floorState.nextPatternAllowedAt,
		pendingPostAttackDelaySec = floorState.pendingPostAttackDelaySec,
		isTutorial = if floorState.isTutorial == true then true else nil,
		downedPlayers = copyDowned(floorState.downedPlayers),
		revivesUsedByUserId = copyThreat(floorState.revivesUsedByUserId or {}),
		bossTimerStartedAt = floorState.bossTimerStartedAt,
		bossTimerExpiresAt = floorState.bossTimerExpiresAt,
		bossTimerExpiredSeq = floorState.bossTimerExpiredSeq or 0,
	}
end

local function copyWorld(world: DungeonWorldState): DungeonWorldState
	local floors: { [number]: FloorRuntimeState } = {}
	for floorNumber, floorState in world.floors do
		floors[floorNumber] = copyFloor(floorState)
	end
	local playerFloor: { [number]: number } = {}
	for userId, floorNumber in world.playerFloor do
		playerFloor[userId] = floorNumber
	end
	local memberOwner: { [number]: number } = {}
	for userId, ownerId in world.memberOwner do
		memberOwner[userId] = ownerId
	end
	return {
		floors = floors,
		playerFloor = playerFloor,
		memberOwner = memberOwner,
	}
end

local function sortedUserIds(flags: { [number]: boolean }): { number }
	local ids: { number } = {}
	for userId, present in flags do
		if present then
			table.insert(ids, userId)
		end
	end
	table.sort(ids)
	return ids
end

local function fieldMobBaseHp(
	data: DungeonTableLoader.LoadedDungeonData,
	floorCfg: DungeonTableLoader.FloorConfig
): number
	local first = floorCfg.mobPool[1]
	if first ~= nil then
		local monster = data.monstersById[first.monsterId]
		if monster ~= nil then
			return monster.baseHp
		end
	end
	return 100
end

local function freshBoss(
	data: DungeonTableLoader.LoadedDungeonData,
	monsterId: number,
	maxHp: number
): BossCombatFSM.BossState
	local monster = data.monstersById[monsterId]
	local parts = data.bossPartsByMonsterId[monsterId] or {}
	local tuning: BossCombatFSM.BossTuningOptions? = nil
	if monster ~= nil then
		tuning = {
			stunDurationSec = monster.stunDurationSec,
			knockdownDurationSec = monster.knockdownDurationSec,
			enrageHpRatio = monster.enrageHpRatio,
			enrageSpeedMult = monster.enrageSpeedMult,
			enrageDamageMult = monster.enrageDamageMult,
			headHitHeightStuds = monster.headHitHeightStuds,
			flinchDamageRatio = 0.14,
			flinchDurationSec = 1.5,
		}
	end
	return BossCombatFSM.createInitial(
		maxHp,
		if monster ~= nil then monster.stunThreshold else 0,
		if monster ~= nil then monster.knockdownThreshold else 0,
		parts,
		tuning
	)
end

local function syncBossHp(
	boss: BossCombatFSM.BossState,
	scaling: DungeonSessionRules.ScaledEntity,
	partConfigs: { BossCombatFSM.BossPartConfig }?
): BossCombatFSM.BossState
	local copy = copyBoss(boss)
	local previousMax = copy.maxHp
	copy.maxHp = scaling.maxHp
	if boss.phase == "Dead" then
		copy.hp = 0
		return copy
	end
	copy.hp = scaling.currentHp
	if previousMax == scaling.maxHp or partConfigs == nil then
		return copy
	end
	local configById: { [string]: BossCombatFSM.BossPartConfig } = {}
	for _, partConfig in partConfigs do
		configById[partConfig.breakPartId] = partConfig
	end
	for _, part in copy.parts do
		local partConfig = configById[part.breakPartId]
		local ratio = if partConfig ~= nil then partConfig.breakThresholdRatio else 0
		if partConfig ~= nil and not part.broken and part.threshold > 0 and ratio > 0 then
			local progress = part.accumulated / part.threshold
			local nextThreshold = math.max(1, math.floor(scaling.maxHp * ratio + 0.5))
			part.threshold = nextThreshold
			part.accumulated = progress * nextThreshold
		end
	end
	return copy
end

local function resolveBossMonsterId(
	data: DungeonTableLoader.LoadedDungeonData,
	floorCfg: DungeonTableLoader.FloorConfig,
	isTutorial: boolean?
): number
	return TutorialRules.resolveBossMonsterId(
		isTutorial,
		floorCfg.bossMonsterId,
		data.monstersById[TutorialRules.BOSS_MONSTER_ID] ~= nil
	)
end

local function resetEncounterBoss(
	floorState: FloorRuntimeState,
	data: DungeonTableLoader.LoadedDungeonData,
	floorCfg: DungeonTableLoader.FloorConfig
)
	local session = copySession(floorState.session)
	session.bossZonePlayers = {}
	session.encounterParticipants = {}
	session.bossEncounterActive = false
	session.barrierActive = false
	local baseHp = session.bossScaling.baseMaxHp
	session.bossScaling = {
		baseMaxHp = baseHp,
		maxHp = baseHp,
		currentHp = baseHp,
		effectivePlayerCount = 1,
		pendingScaleDown = nil,
	}
	local bossMonsterId = resolveBossMonsterId(data, floorCfg, floorState.isTutorial)
	local freshAggro = BossAggroRules.createInitial()
	floorState.session = session
	floorState.boss = freshBoss(data, bossMonsterId, baseHp)
	floorState.aggro = freshAggro
	floorState.threatByUserId = freshAggro.threatByUserId
	floorState.patternCooldownUntil = {}
	floorState.reflectCooldownUntil = 0
	floorState.bossMainTargetUserId = nil
	floorState.bossPatternTargetUserId = nil
	floorState.bossTargetUserId = nil
	floorState.lastMajorPatternCode = nil
	floorState.lastPatternCode = nil
	floorState.p047Triggered70 = false
	floorState.p047Triggered35 = false
	floorState.pendingP047WaveCount = nil
	floorState.signatureBudget = BossSignatureBudgetRules.reset(bossMonsterId)
	floorState.neutralSwingIndex = 0
	floorState.bossEntryReadyAt = nil
	floorState.nextPatternAllowedAt = nil
	floorState.pendingPostAttackDelaySec = nil
	floorState.bossRespawnAt = nil
	floorState.bossResetSeq += 1
	floorState.bossIntroFreezeUntil = nil
	floorState.downedPlayers = {}
	floorState.revivesUsedByUserId = {}
	floorState.bossTimerStartedAt = nil
	floorState.bossTimerExpiresAt = nil
end

local function bossAggroRadius(monster: DungeonTableLoader.MonsterConfig?): number
	local radius = if monster ~= nil then monster.aggroRadius else nil
	if radius ~= nil and radius == radius and radius > 0 and radius < math.huge then
		return radius
	end
	return 48
end

local function bossPartConfigs(
	data: DungeonTableLoader.LoadedDungeonData,
	monsterId: number
): { BossCombatFSM.BossPartConfig }?
	return data.bossPartsByMonsterId[monsterId]
end

local function zoneShouldReset(
	wasActive: boolean,
	wasInZone: boolean,
	session: DungeonSessionRules.DungeonSessionState
): boolean
	return wasActive and wasInZone and countFlags(session.bossZonePlayers) == 0 and not session.barrierActive
end

local function partsById(
	data: DungeonTableLoader.LoadedDungeonData,
	monsterId: number
): { [string]: BossCombatFSM.BossPartConfig }
	local map: { [string]: BossCombatFSM.BossPartConfig } = {}
	local list = data.bossPartsByMonsterId[monsterId]
	if list ~= nil then
		for _, part in list do
			map[part.breakPartId] = part
		end
	end
	return map
end

local function rejectedHit(world: DungeonWorldState, reason: string): BossHitOutcome
	return {
		accepted = false,
		reason = reason,
		nextWorld = copyWorld(world),
		appliedHpDamage = 0,
		triggeredStun = false,
		triggeredKnockdown = false,
		brokenPartId = nil,
		bonusDrop = nil,
		bossKilled = false,
		participantUserIds = {},
		hunterExpReward = 0,
		goldReward = 0,
		triggeredPartBreakStagger = false,
		triggeredFlinch = false,
		breakRecipientUserIds = {},
		damageState = "Vulnerable",
		grantHitRewards = false,
		reflectedDamage = 0,
	}
end

local function findPatternByCode(
	patterns: { BossCombatFSM.BossPatternConfig },
	code: string
): BossCombatFSM.BossPatternConfig?
	for _, pattern in patterns do
		if pattern.patternCode == code then
			return pattern
		end
	end
	return nil
end

local function isAliveAggroCandidate(candidates: { BossAggroRules.AggroCandidate }, userId: number): boolean
	for _, candidate in candidates do
		if candidate.userId == userId and candidate.alive ~= false and candidate.inArena ~= false then
			return true
		end
	end
	return false
end

local function distanceOfAggro(candidates: { BossAggroRules.AggroCandidate }, userId: number): number
	for _, candidate in candidates do
		if candidate.userId == userId then
			return candidate.distance
		end
	end
	return 0
end

local function removeAggroUser(floorState: FloorRuntimeState, userId: number)
	floorState.aggro = BossAggroRules.removeParticipant(floorState.aggro, userId)
	floorState.threatByUserId = floorState.aggro.threatByUserId
	floorState.bossMainTargetUserId = floorState.aggro.mainTargetUserId
	if floorState.bossPatternTargetUserId == userId then
		floorState.bossPatternTargetUserId = nil
	end
	if floorState.bossTargetUserId == userId then
		floorState.bossTargetUserId = nil
	end
end

local function resolvePatternTargetRule(pattern: BossCombatFSM.BossPatternConfig): BossAggroRules.PatternTargetRule
	local rule = pattern.targetRule
	if rule == "Farthest" or rule == "RandomSubTarget" or rule == "AllInArena" or rule == "MainAggro" then
		return rule :: BossAggroRules.PatternTargetRule
	end
	if pattern.patternCode == "P002" or pattern.patternCode == "P044" then
		return "Farthest"
	elseif pattern.patternCode == "P015" or pattern.patternCode == "P036" or pattern.patternCode == "P047" then
		return "AllInArena"
	end
	return "MainAggro"
end

local function brokenPartFlags(boss: BossCombatFSM.BossState): { [string]: boolean }
	local flags: { [string]: boolean } = {}
	for partId, part in boss.parts do
		if part.broken then
			flags[partId] = true
		end
	end
	return flags
end

local function sessionCap(floorCfg: DungeonTableLoader.FloorConfig): number
	if floorCfg.entryMode == "Solo" then
		return 1
	end
	local cap = floorCfg.maxPlayers
	if cap ~= cap or cap < 1 or cap >= math.huge then
		return 1
	end
	return math.floor(cap)
end

local function resolvedEntry(
	floorCfg: DungeonTableLoader.FloorConfig,
	requestedMode: DungeonTableLoader.DungeonEntryMode?
): (DungeonTableLoader.DungeonEntryMode, number)
	-- Solo-only floors ignore a Party request. Party floors default to Party unless Solo was asked for.
	if floorCfg.entryMode ~= "Party" or requestedMode == "Solo" then
		return "Solo", 1
	end
	return "Party", sessionCap(floorCfg)
end

local function makeRuntime(
	data: DungeonTableLoader.LoadedDungeonData,
	floorCfg: DungeonTableLoader.FloorConfig,
	ownerUserId: number,
	originY: number,
	entryMode: DungeonTableLoader.DungeonEntryMode,
	maxPlayers: number
): FloorRuntimeState
	local monster = data.monstersById[floorCfg.bossMonsterId]
	local bossHp = if monster ~= nil then monster.baseHp else 0
	local initialAggro = BossAggroRules.createInitial()
	return {
		floor = floorCfg.floor,
		ownerUserId = ownerUserId,
		originY = originY,
		entryMode = entryMode,
		session = DungeonSessionRules.createSession(
			floorCfg.floor,
			maxPlayers,
			data.scaleDownDelaySec,
			fieldMobBaseHp(data, floorCfg),
			bossHp
		),
		boss = freshBoss(data, floorCfg.bossMonsterId, bossHp),
		aggro = initialAggro,
		bossMainTargetUserId = nil,
		bossPatternTargetUserId = nil,
		bossTargetUserId = nil,
		bossRespawnAt = nil,
		bossCleared = false,
		clearReturnAt = nil,
		bossResetSeq = 0,
		bossCastSeq = 0,
		threatByUserId = initialAggro.threatByUserId,
		patternCooldownUntil = {},
		reflectCooldownUntil = 0,
		lastMajorPatternCode = nil,
		lastPatternCode = nil,
		p047Triggered70 = false,
		p047Triggered35 = false,
		pendingP047WaveCount = nil,
		signatureBudget = BossSignatureBudgetRules.createInitial(floorCfg.bossMonsterId),
		neutralSwingIndex = 0,
		bossEntryReadyAt = nil,
		nextPatternAllowedAt = nil,
		pendingPostAttackDelaySec = nil,
		downedPlayers = {},
		revivesUsedByUserId = {},
		bossTimerStartedAt = nil,
		bossTimerExpiresAt = nil,
		bossTimerExpiredSeq = 0,
	}
end

local function memberRuntime(world: DungeonWorldState, userId: number): (number?, FloorRuntimeState?)
	local ownerId = world.memberOwner[userId]
	if ownerId == nil then
		return nil, nil
	end
	local runtime = world.floors[ownerId]
	if runtime == nil then
		return nil, nil
	end
	return ownerId, runtime
end

local function resolvedClearedFloor(highestClearedFloor: number?): number
	if type(highestClearedFloor) == "number" then
		return highestClearedFloor
	end
	-- Adapters still omit this field until TASK-201; treat omitted as fully cleared.
	return 15
end

local function floorIsAccessible(floorNumber: number, highestClearedFloor: number?): boolean
	return DungeonSessionRules.canAccessFloor(floorNumber, resolvedClearedFloor(highestClearedFloor), 15)
end

function DungeonRuntimeDomain.createWorld(data: DungeonTableLoader.LoadedDungeonData): DungeonWorldState
	local floorCount = #data.floorList
	if floorCount < 0 then
		error("DungeonRuntimeDomain.createWorld requires loaded floor content")
	end
	return {
		floors = {},
		playerFloor = {},
		memberOwner = {},
	}
end

function DungeonRuntimeDomain.createInstance(
	world: DungeonWorldState,
	data: DungeonTableLoader.LoadedDungeonData,
	userId: number,
	slotIndex: number,
	floorNumber: number,
	_hunterLevel: number,
	now: number,
	requestedMode: DungeonTableLoader.DungeonEntryMode?,
	highestClearedFloor: number?
): (boolean, DungeonWorldState | string)
	local floorCfg = data.floorsByNumber[floorNumber]
	if floorCfg == nil then
		return false, "InvalidFloor"
	end
	local originY = DungeonLayoutRules.originYForSlot(slotIndex)
	if originY == nil then
		return false, "InvalidSlot"
	end
	if not floorIsAccessible(floorNumber, highestClearedFloor) then
		return false, "FloorLocked"
	end

	local owned = world.floors[userId]
	if owned ~= nil and owned.floor == floorNumber then
		if world.memberOwner[userId] == userId then
			return true, copyWorld(world)
		end
		if world.memberOwner[userId] ~= nil then
			return false, "AlreadyInDungeon"
		end
		return DungeonRuntimeDomain.joinInstance(world, data, userId, userId, _hunterLevel, now, highestClearedFloor)
	end
	if world.memberOwner[userId] ~= nil then
		return false, "AlreadyInDungeon"
	end
	if owned ~= nil then
		return false, "InstanceOccupied"
	end

	local nextWorld = copyWorld(world)
	local entryMode, maxPlayers = resolvedEntry(floorCfg, requestedMode)
	local runtime = makeRuntime(data, floorCfg, userId, originY, entryMode, maxPlayers)
	local joined = DungeonSessionRules.joinDungeon(runtime.session, userId, now, floorCfg.hpMults)
	if type(joined) == "string" then
		return false, joined
	end
	runtime.session = joined
	nextWorld.floors[userId] = runtime
	nextWorld.memberOwner[userId] = userId
	nextWorld.playerFloor[userId] = floorNumber
	return true, nextWorld
end

function DungeonRuntimeDomain.createTutorialInstance(
	world: DungeonWorldState,
	data: DungeonTableLoader.LoadedDungeonData,
	userId: number,
	slotIndex: number,
	now: number
): (boolean, DungeonWorldState | string)
	local floorCfg = data.floorsByNumber[1]
	if floorCfg == nil then
		return false, "InvalidFloor"
	end
	local originY = DungeonLayoutRules.originYForSlot(slotIndex)
	if originY == nil then
		return false, "InvalidSlot"
	end
	if world.memberOwner[userId] ~= nil or world.floors[userId] ~= nil then
		return false, "AlreadyInDungeon"
	end

	local nextWorld = copyWorld(world)
	local runtime = makeRuntime(data, floorCfg, userId, originY, "Solo", 1)
	runtime.isTutorial = true
	local joined = DungeonSessionRules.joinDungeon(runtime.session, userId, now, floorCfg.hpMults)
	if type(joined) == "string" then
		return false, joined
	end
	runtime.session = joined
	local bossMonsterId = resolveBossMonsterId(data, floorCfg, true)
	local monster = data.monstersById[bossMonsterId]
	local baseHp = if monster ~= nil then monster.baseHp else 1
	local scaledHp = math.max(1, math.floor(baseHp * TutorialRules.BOSS_HP_MULT))
	runtime.session.bossScaling.baseMaxHp = scaledHp
	runtime.session.bossScaling.maxHp = scaledHp
	runtime.session.bossScaling.currentHp = scaledHp
	runtime.session.fieldMobScaling.baseMaxHp = 0
	runtime.session.fieldMobScaling.maxHp = 0
	runtime.session.fieldMobScaling.currentHp = 0
	runtime.boss = freshBoss(data, bossMonsterId, scaledHp)
	runtime.boss.phase = "Idle"
	nextWorld.floors[userId] = runtime
	nextWorld.memberOwner[userId] = userId
	nextWorld.playerFloor[userId] = floorCfg.floor
	return true, nextWorld
end

function DungeonRuntimeDomain.openInstanceToParty(
	world: DungeonWorldState,
	data: DungeonTableLoader.LoadedDungeonData,
	userId: number
): (boolean, DungeonWorldState | string)
	local owned = world.floors[userId]
	if owned == nil or world.memberOwner[userId] ~= userId then
		return false, "NotInstanceOwner"
	end
	local floorCfg = data.floorsByNumber[owned.floor]
	if floorCfg == nil then
		return false, "InvalidFloor"
	end
	if floorCfg.entryMode ~= "Party" then
		return false, "PartyNotSupported"
	end
	if owned.bossCleared == true then
		return false, "BossAlreadyCleared"
	end
	if owned.entryMode == "Party" then
		return true, copyWorld(world)
	end
	local nextWorld = copyWorld(world)
	local nextFloor = nextWorld.floors[userId]
	if nextFloor == nil then
		return false, "NotInstanceOwner"
	end
	nextFloor.entryMode = "Party"
	nextFloor.session.maxPlayers = math.max(1, math.floor(floorCfg.maxPlayers))
	return true, nextWorld
end

function DungeonRuntimeDomain.joinInstance(
	world: DungeonWorldState,
	data: DungeonTableLoader.LoadedDungeonData,
	userId: number,
	ownerUserId: number,
	_hunterLevel: number,
	now: number,
	highestClearedFloor: number?
): (boolean, DungeonWorldState | string)
	local runtime = world.floors[ownerUserId]
	if runtime == nil then
		return false, "InvalidFloor"
	end
	local floorCfg = data.floorsByNumber[runtime.floor]
	if floorCfg == nil then
		return false, "InvalidFloor"
	end
	local currentOwner = world.memberOwner[userId]
	if currentOwner == ownerUserId then
		return true, copyWorld(world)
	end
	if currentOwner ~= nil then
		return false, "AlreadyInDungeon"
	end
	if runtime.bossCleared == true then
		return false, "BossAlreadyCleared"
	end
	if runtime.entryMode ~= "Party" and userId ~= ownerUserId then
		return false, "SoloInstance"
	end
	if not floorIsAccessible(runtime.floor, highestClearedFloor) then
		return false, "FloorLocked"
	end

	local joined = DungeonSessionRules.joinDungeon(runtime.session, userId, now, floorCfg.hpMults)
	if type(joined) == "string" then
		return false, joined
	end
	local nextWorld = copyWorld(world)
	nextWorld.floors[ownerUserId].session = joined
	nextWorld.memberOwner[userId] = ownerUserId
	nextWorld.playerFloor[userId] = runtime.floor
	return true, nextWorld
end

function DungeonRuntimeDomain.dissolveInstance(
	world: DungeonWorldState,
	ownerUserId: number
): (DungeonWorldState, { number })
	local nextWorld = copyWorld(world)
	local ejected: { number } = {}
	if nextWorld.floors[ownerUserId] == nil then
		return nextWorld, ejected
	end
	for userId, ownerId in nextWorld.memberOwner do
		if ownerId == ownerUserId then
			table.insert(ejected, userId)
			nextWorld.memberOwner[userId] = nil
			nextWorld.playerFloor[userId] = nil
		end
	end
	nextWorld.floors[ownerUserId] = nil
	return nextWorld, ejected
end

function DungeonRuntimeDomain.enterFloor(
	world: DungeonWorldState,
	data: DungeonTableLoader.LoadedDungeonData,
	userId: number,
	floorNumber: number,
	hunterLevel: number,
	now: number,
	slotIndex: number?,
	highestClearedFloor: number?
): (boolean, DungeonWorldState | string)
	local floorCfg = data.floorsByNumber[floorNumber]
	if floorCfg == nil then
		return false, "InvalidFloor"
	end
	local _, currentRuntime = memberRuntime(world, userId)
	if currentRuntime ~= nil then
		if currentRuntime.floor == floorNumber then
			return true, copyWorld(world)
		end
		return false, "AlreadyInDungeon"
	end
	if not floorIsAccessible(floorNumber, highestClearedFloor) then
		return false, "FloorLocked"
	end

	local bestOwner: number? = nil
	local sawParty = false
	for ownerId, runtime in world.floors do
		if runtime.floor == floorNumber and runtime.entryMode == "Party" and runtime.bossCleared ~= true then
			sawParty = true
			local count = countFlags(runtime.session.dungeonPlayers)
			if count > 0 and count < runtime.session.maxPlayers and (bestOwner == nil or ownerId < bestOwner) then
				bestOwner = ownerId
			end
		end
	end
	if bestOwner ~= nil then
		return DungeonRuntimeDomain.joinInstance(world, data, userId, bestOwner, hunterLevel, now, highestClearedFloor)
	end
	if sawParty then
		return false, "DungeonFull"
	end
	local slot = if slotIndex ~= nil then slotIndex else 1
	return DungeonRuntimeDomain.createInstance(
		world,
		data,
		userId,
		slot,
		floorNumber,
		hunterLevel,
		now,
		nil,
		highestClearedFloor
	)
end

function DungeonRuntimeDomain.leaveFloor(
	world: DungeonWorldState,
	data: DungeonTableLoader.LoadedDungeonData,
	userId: number,
	now: number
): DungeonWorldState
	local ownerId, runtime = memberRuntime(world, userId)
	local nextWorld = copyWorld(world)
	if ownerId == nil or runtime == nil then
		return nextWorld
	end
	nextWorld.playerFloor[userId] = nil
	nextWorld.memberOwner[userId] = nil

	local floorCfg = data.floorsByNumber[runtime.floor]
	local nextFloor = nextWorld.floors[ownerId]
	if floorCfg == nil or nextFloor == nil then
		return nextWorld
	end

	local wasActive = runtime.session.bossEncounterActive
	local wasInZone = runtime.session.bossZonePlayers[userId] == true
	local nextSession = DungeonSessionRules.leaveDungeon(runtime.session, userId, now, floorCfg.hpMults)
	nextFloor.session = nextSession
	removeAggroUser(nextFloor, userId)
	if nextFloor.downedPlayers ~= nil then
		nextFloor.downedPlayers[userId] = nil
	end
	if nextFloor.revivesUsedByUserId ~= nil then
		nextFloor.revivesUsedByUserId[userId] = nil
	end
	if countFlags(nextSession.dungeonPlayers) == 0 then
		nextWorld.floors[ownerId] = nil
		return nextWorld
	end
	if not runtime.bossCleared and zoneShouldReset(wasActive, wasInZone, nextSession) then
		resetEncounterBoss(nextFloor, data, floorCfg)
	else
		local bossMonsterId = resolveBossMonsterId(data, floorCfg, runtime.isTutorial)
		nextFloor.boss = syncBossHp(runtime.boss, nextSession.bossScaling, bossPartConfigs(data, bossMonsterId))
	end
	return nextWorld
end

function DungeonRuntimeDomain.enterBossZone(
	world: DungeonWorldState,
	data: DungeonTableLoader.LoadedDungeonData,
	userId: number,
	now: number
): (boolean, DungeonWorldState | string)
	local ownerId, runtime = memberRuntime(world, userId)
	if ownerId == nil or runtime == nil then
		return false, "NotInDungeon"
	end
	local floorCfg = data.floorsByNumber[runtime.floor]
	if floorCfg == nil then
		return false, "NotInDungeon"
	end

	local entered = DungeonSessionRules.enterBossZone(runtime.session, userId, now, floorCfg.hpMults)
	if type(entered) == "string" then
		return false, entered
	end

	local session = entered :: DungeonSessionRules.DungeonSessionState
	local nextWorld = copyWorld(world)
	local nextFloor = nextWorld.floors[ownerId]
	local bossMonsterId = resolveBossMonsterId(data, floorCfg, runtime.isTutorial)
	nextFloor.session = session
	nextFloor.boss = syncBossHp(runtime.boss, session.bossScaling, bossPartConfigs(data, bossMonsterId))
	if
		not runtime.bossCleared
		and runtime.boss.hp > 0
		and not runtime.session.bossEncounterActive
		and countFlags(runtime.session.bossZonePlayers) == 0
		and now == now
		and now < math.huge
		and now > -math.huge
	then
		nextFloor.bossIntroFreezeUntil = now + BossCutsceneRules.INTRO_FREEZE_SEC
	end
	return true, nextWorld
end

function DungeonRuntimeDomain.leaveBossZone(
	world: DungeonWorldState,
	data: DungeonTableLoader.LoadedDungeonData,
	userId: number,
	now: number
): (boolean, DungeonWorldState | string)
	local ownerId, runtime = memberRuntime(world, userId)
	if ownerId == nil or runtime == nil then
		return false, "NotInDungeon"
	end
	local floorCfg = data.floorsByNumber[runtime.floor]
	if floorCfg == nil then
		return false, "NotInDungeon"
	end

	local left = DungeonSessionRules.leaveBossZone(runtime.session, userId, now, floorCfg.hpMults)
	if type(left) == "string" then
		return false, left
	end

	local session = left :: DungeonSessionRules.DungeonSessionState
	local nextWorld = copyWorld(world)
	local nextFloor = nextWorld.floors[ownerId]
	nextFloor.session = session
	local wasActive = runtime.session.bossEncounterActive
	local wasInZone = runtime.session.bossZonePlayers[userId] == true
	if not runtime.bossCleared and zoneShouldReset(wasActive, wasInZone, session) then
		resetEncounterBoss(nextFloor, data, floorCfg)
	else
		local bossMonsterId = resolveBossMonsterId(data, floorCfg, runtime.isTutorial)
		nextFloor.boss = syncBossHp(runtime.boss, session.bossScaling, bossPartConfigs(data, bossMonsterId))
		removeAggroUser(nextFloor, userId)
	end
	return true, nextWorld
end

function DungeonRuntimeDomain.applyBossHit(
	world: DungeonWorldState,
	data: DungeonTableLoader.LoadedDungeonData,
	cmd: BossHitCommand,
	now: number
): BossHitOutcome
	local ownerId, runtime = memberRuntime(world, cmd.userId)
	if ownerId == nil or runtime == nil then
		return rejectedHit(world, "NotInDungeon")
	end
	local floorCfg = data.floorsByNumber[runtime.floor]
	if floorCfg == nil then
		return rejectedHit(world, "NotInDungeon")
	end
	if runtime.bossCleared or runtime.boss.phase == "Dead" then
		return rejectedHit(world, "BossDead")
	end
	if runtime.downedPlayers ~= nil and runtime.downedPlayers[cmd.userId] ~= nil then
		return rejectedHit(world, "PlayerDowned")
	end
	local session = runtime.session
	if not session.bossEncounterActive then
		if session.bossZonePlayers[cmd.userId] ~= true then
			return rejectedHit(world, "NotBossParticipant")
		end
		local startedOk, started = DungeonSessionRules.startBossEncounter(session)
		if not startedOk then
			return rejectedHit(world, if type(started) == "string" then started else "NotBossParticipant")
		end
		session = started :: DungeonSessionRules.DungeonSessionState
	elseif session.encounterParticipants[cmd.userId] ~= true then
		return rejectedHit(world, "NotBossParticipant")
	end

	local bossMonsterId = resolveBossMonsterId(data, floorCfg, runtime.isTutorial)
	local monster = data.monstersById[bossMonsterId]
	local hitResult = BossCombatFSM.applyHit(runtime.boss, {
		damage = cmd.damage,
		stunDamage = cmd.stunDamage,
		knockdownDamage = cmd.knockdownDamage,
		partBreakDamage = cmd.partBreakDamage,
		partId = cmd.partId,
		attackSerial = cmd.attackSerial,
		attackerUserId = cmd.userId,
		attackStartedAt = cmd.attackStartedAt,
		now = now,
	}, partsById(data, bossMonsterId))

	local nextWorld = copyWorld(world)
	local nextFloor = nextWorld.floors[ownerId]
	local nextSession = copySession(session)
	nextSession.bossScaling.currentHp = hitResult.state.hp
	nextFloor.boss = hitResult.state
	nextFloor.session = nextSession
	nextFloor.aggro = BossAggroRules.recordHitThreat(nextFloor.aggro, {
		userId = cmd.userId,
		appliedDamage = hitResult.appliedHpDamage,
		weaponType = cmd.weaponType,
		partId = cmd.partId,
		isMaxChargeOrSpecial = cmd.isMaxChargeOrSpecial,
		triggeredStunOrBreak = hitResult.triggeredStun or hitResult.brokenPartId ~= nil,
		grantHitRewards = hitResult.grantHitRewards,
	})
	nextFloor.threatByUserId = nextFloor.aggro.threatByUserId
	local prevHpRatio = if runtime.boss.maxHp > 0 then runtime.boss.hp / runtime.boss.maxHp else 1
	if not hitResult.bossKilled and hitResult.state.maxHp > 0 then
		local curHpRatio = hitResult.state.hp / hitResult.state.maxHp
		local budget = nextFloor.signatureBudget
		if budget == nil or budget.monsterId ~= bossMonsterId then
			budget = BossSignatureBudgetRules.createInitial(bossMonsterId)
		end
		budget = BossSignatureBudgetRules.onHpRatioChanged(budget, prevHpRatio, curHpRatio)
		nextFloor.signatureBudget = budget
		-- Keep legacy P047 mirror fields in sync for callers/tests inspecting them directly.
		local schedule = BossSignatureBudgetRules.getSchedule(bossMonsterId)
		if #schedule == 0 then
			local patterns = data.bossPatternsByMonsterId[bossMonsterId] or {}
			if findPatternByCode(patterns, "P047") ~= nil then
				local waves, trig70, trig35 = BossMultiStageRules.resolveP047Threshold(
					curHpRatio,
					nextFloor.p047Triggered70,
					nextFloor.p047Triggered35
				)
				nextFloor.p047Triggered70 = trig70
				nextFloor.p047Triggered35 = trig35
				if waves ~= nil then
					nextFloor.pendingP047WaveCount = math.max(nextFloor.pendingP047WaveCount or 0, waves)
				end
			end
		else
			if bossMonsterId == 103 then
				nextFloor.p047Triggered70 = budget.triggeredSlots[1] == true
				nextFloor.p047Triggered35 = budget.triggeredSlots[2] == true
				if budget.pendingSlot ~= nil and budget.pendingSlot.patternCode == "P047" then
					nextFloor.pendingP047WaveCount = budget.pendingSlot.waveCount
				end
			end
		end
	end

	local participantUserIds: { number } = {}
	local hunterExpReward = 0
	local goldReward = 0
	local breakRecipientUserIds: { number } = {}
	if hitResult.brokenPartId ~= nil then
		breakRecipientUserIds = sortedUserIds(session.encounterParticipants)
	end
	if hitResult.bossKilled then
		nextFloor.bossCleared = true
		nextFloor.bossRespawnAt = nil
		local configuredDelay = data.bossClearReturnDelaySec
		local clearDelay = if configuredDelay ~= nil and configuredDelay >= 0 then configuredDelay else 10
		nextFloor.clearReturnAt = now + clearDelay
		nextSession.barrierActive = false
		nextSession.bossEncounterActive = false
		nextSession.encounterParticipants = {}
		participantUserIds = sortedUserIds(session.encounterParticipants)
		hunterExpReward = if monster ~= nil then monster.hunterExp else 0
		local goldDrop = if monster ~= nil then monster.goldDrop else nil
		if type(goldDrop) == "number" and goldDrop == goldDrop and goldDrop > 0 and goldDrop < math.huge then
			goldReward = goldDrop
		end
		nextFloor.bossMainTargetUserId = nil
		nextFloor.bossPatternTargetUserId = nil
		nextFloor.bossTargetUserId = nil
		nextFloor.pendingP047WaveCount = nil
		nextFloor.signatureBudget = BossSignatureBudgetRules.clearPending(nextFloor.signatureBudget)
		nextFloor.downedPlayers = {}
		nextFloor.bossTimerStartedAt = nil
		nextFloor.bossTimerExpiresAt = nil
	end

	return {
		accepted = true,
		reason = nil,
		nextWorld = nextWorld,
		appliedHpDamage = hitResult.appliedHpDamage,
		triggeredStun = hitResult.triggeredStun,
		triggeredKnockdown = hitResult.triggeredKnockdown,
		brokenPartId = hitResult.brokenPartId,
		bonusDrop = hitResult.bonusDrop,
		bossKilled = hitResult.bossKilled,
		participantUserIds = participantUserIds,
		hunterExpReward = hunterExpReward,
		goldReward = goldReward,
		triggeredPartBreakStagger = hitResult.triggeredPartBreakStagger,
		triggeredFlinch = hitResult.triggeredFlinch,
		breakRecipientUserIds = breakRecipientUserIds,
		damageState = hitResult.damageState,
		grantHitRewards = hitResult.grantHitRewards,
		reflectedDamage = hitResult.reflectedDamage,
	}
end

function DungeonRuntimeDomain.onPlayerDeath(
	world: DungeonWorldState,
	data: DungeonTableLoader.LoadedDungeonData,
	userId: number,
	now: number
): (DungeonWorldState, DungeonSessionRules.RespawnDestination?)
	local ownerId, runtime = memberRuntime(world, userId)
	if ownerId == nil or runtime == nil then
		return copyWorld(world), nil
	end
	local floorCfg = data.floorsByNumber[runtime.floor]
	if floorCfg == nil then
		return copyWorld(world), nil
	end

	local wasActive = runtime.session.bossEncounterActive
	local wasInZone = runtime.session.bossZonePlayers[userId] == true
	local nextSession, destination = DungeonSessionRules.onPlayerDeath(runtime.session, userId, now, floorCfg.hpMults)
	local nextWorld = copyWorld(world)
	local nextFloor = nextWorld.floors[ownerId]
	nextFloor.session = nextSession
	removeAggroUser(nextFloor, userId)
	if nextFloor.downedPlayers ~= nil then
		nextFloor.downedPlayers[userId] = nil
	end
	if not runtime.bossCleared and zoneShouldReset(wasActive, wasInZone, nextSession) then
		resetEncounterBoss(nextFloor, data, floorCfg)
	else
		local bossMonsterId = resolveBossMonsterId(data, floorCfg, runtime.isTutorial)
		nextFloor.boss = syncBossHp(runtime.boss, nextSession.bossScaling, bossPartConfigs(data, bossMonsterId))
	end
	return nextWorld, destination
end

function DungeonRuntimeDomain.getReviveConfig(data: DungeonTableLoader.LoadedDungeonData): BossReviveRules.ReviveConfig
	return reviveConfigFrom(data)
end

function DungeonRuntimeDomain.markPlayerDownedInBoss(
	world: DungeonWorldState,
	data: DungeonTableLoader.LoadedDungeonData,
	userId: number,
	now: number
): (boolean, DungeonWorldState | string)
	local ownerId, runtime = memberRuntime(world, userId)
	if ownerId == nil or runtime == nil then
		return false, "NotInDungeon"
	end
	if runtime.isTutorial == true then
		return false, "TutorialExcluded"
	end
	if runtime.bossCleared or runtime.boss.phase == "Dead" then
		return false, "BossDead"
	end
	if not runtime.session.bossZonePlayers[userId] then
		return false, "NotInBossZone"
	end
	local existingDowned = runtime.downedPlayers
	if existingDowned ~= nil and existingDowned[userId] ~= nil then
		return false, "AlreadyDowned"
	end

	local nextWorld = copyWorld(world)
	local nextFloor = nextWorld.floors[ownerId]
	local downedMap = nextFloor.downedPlayers or {}
	downedMap[userId] = BossReviveRules.createDownedState(now, reviveConfigFrom(data))
	nextFloor.downedPlayers = downedMap
	removeAggroUser(nextFloor, userId)
	return true, nextWorld
end

function DungeonRuntimeDomain.revivePlayerInDungeon(
	world: DungeonWorldState,
	data: DungeonTableLoader.LoadedDungeonData,
	userId: number,
	hasMonthlyBoost: boolean,
	now: number
): (boolean, DungeonWorldState | string)
	local ownerId, runtime = memberRuntime(world, userId)
	if ownerId == nil or runtime == nil then
		return false, "NotInDungeon"
	end
	if runtime.isTutorial == true then
		return false, "TutorialExcluded"
	end
	if runtime.bossCleared or runtime.boss.phase == "Dead" then
		return false, "BossDead"
	end
	if not runtime.session.bossZonePlayers[userId] then
		return false, "NotInBossZone"
	end

	local downedMap = runtime.downedPlayers or {}
	local downed = downedMap[userId]
	local usedMap = runtime.revivesUsedByUserId or {}
	local usedCount = usedMap[userId] or 0
	local eligibility = BossReviveRules.evaluateRevive(downed, usedCount, hasMonthlyBoost, now, reviveConfigFrom(data))
	if not eligibility.canReviveInDungeon then
		return false, eligibility.reason
	end

	local nextWorld = copyWorld(world)
	local nextFloor = nextWorld.floors[ownerId]
	local nextDowned = nextFloor.downedPlayers or {}
	nextDowned[userId] = nil
	nextFloor.downedPlayers = nextDowned
	local nextUsed = nextFloor.revivesUsedByUserId or {}
	nextUsed[userId] = usedCount + 1
	nextFloor.revivesUsedByUserId = nextUsed
	return true, nextWorld
end

function DungeonRuntimeDomain.revivePlayerOutside(
	world: DungeonWorldState,
	data: DungeonTableLoader.LoadedDungeonData,
	userId: number,
	now: number
): (boolean, DungeonWorldState | string)
	local ownerId, runtime = memberRuntime(world, userId)
	if ownerId == nil or runtime == nil then
		return false, "NotInDungeon"
	end
	if not runtime.session.bossZonePlayers[userId] then
		return false, "NotInBossZone"
	end

	local nextWorld, _ = DungeonRuntimeDomain.onPlayerDeath(world, data, userId, now)
	return true, nextWorld
end

function DungeonRuntimeDomain.stepFloor(
	world: DungeonWorldState,
	data: DungeonTableLoader.LoadedDungeonData,
	ownerUserId: number,
	now: number,
	dt: number,
	candidates: { PlayerCandidateInput },
	rng: () -> number
): (DungeonWorldState, { FloorStepEvent })
	local runtime = world.floors[ownerUserId]
	if runtime == nil then
		return copyWorld(world), {}
	end
	local floorNumber = runtime.floor
	local floorCfg = data.floorsByNumber[floorNumber]
	if floorCfg == nil then
		return copyWorld(world), {}
	end

	local bossMonsterId = resolveBossMonsterId(data, floorCfg, runtime.isTutorial)
	local events: { FloorStepEvent } = {}
	local nextWorld = copyWorld(world)
	local nextFloor = nextWorld.floors[ownerUserId]
	local oldScaling = runtime.session.bossScaling
	local session = DungeonSessionRules.tick(runtime.session, now, floorCfg.hpMults)
	local boss = runtime.boss

	-- Auto-eject AFK downed players whose decision timeout has elapsed.
	local downedMap = nextFloor.downedPlayers
	if downedMap ~= nil and not runtime.bossCleared then
		local expiredDownedIds: { number } = {}
		for userId, downedEntry in downedMap do
			if BossReviveRules.isAutoOutsideExpired(downedEntry, now) then
				table.insert(expiredDownedIds, userId)
			end
		end
		table.sort(expiredDownedIds)
		if #expiredDownedIds > 0 then
			local wasActiveBeforeAuto = session.bossEncounterActive
			local removedAnyFromZone = false
			for _, userId in expiredDownedIds do
				local inZone = session.bossZonePlayers[userId] == true
				downedMap[userId] = nil
				removeAggroUser(nextFloor, userId)
				if inZone then
					removedAnyFromZone = true
					local afterDeathSession, _ =
						DungeonSessionRules.onPlayerDeath(session, userId, now, floorCfg.hpMults)
					session = afterDeathSession
				end
				table.insert(events, {
					floor = floorNumber,
					kind = "PlayerAutoRevivedOutside",
					targetUserId = userId,
				})
			end
			nextFloor.session = session
			if zoneShouldReset(wasActiveBeforeAuto, removedAnyFromZone, session) then
				resetEncounterBoss(nextFloor, data, floorCfg)
				table.insert(events, {
					floor = floorNumber,
					kind = "BossReset",
				})
				return nextWorld, events
			end
		end
	end

	-- 3-minute boss encounter time limit expiration (B1F-B15F non-tutorial only).
	if
		runtime.isTutorial ~= true
		and not runtime.bossCleared
		and boss.phase ~= "Dead"
		and nextFloor.bossTimerExpiresAt ~= nil
		and now >= (nextFloor.bossTimerExpiresAt :: number)
	then
		local ejected = sortedUserIds(session.bossZonePlayers)
		nextFloor.bossTimerExpiredSeq = (nextFloor.bossTimerExpiredSeq or 0) + 1
		resetEncounterBoss(nextFloor, data, floorCfg)
		table.insert(events, {
			floor = floorNumber,
			kind = "BossTimerExpired",
			resetSeq = nextFloor.bossResetSeq,
			ejectedUserIds = ejected,
		})
		table.insert(events, {
			floor = floorNumber,
			kind = "BossReset",
		})
		return nextWorld, events
	end

	if
		not runtime.bossCleared
		and boss.phase == "Dead"
		and runtime.bossRespawnAt ~= nil
		and now >= runtime.bossRespawnAt
	then
		session = copySession(session)
		session.bossScaling.currentHp = session.bossScaling.maxHp
		boss = freshBoss(data, bossMonsterId, session.bossScaling.maxHp)
		local respawnAggro = BossAggroRules.createInitial()
		nextFloor.aggro = respawnAggro
		nextFloor.threatByUserId = respawnAggro.threatByUserId
		nextFloor.bossMainTargetUserId = nil
		nextFloor.bossPatternTargetUserId = nil
		nextFloor.bossTargetUserId = nil
		nextFloor.lastMajorPatternCode = nil
		nextFloor.lastPatternCode = nil
		nextFloor.p047Triggered70 = false
		nextFloor.p047Triggered35 = false
		nextFloor.pendingP047WaveCount = nil
		nextFloor.signatureBudget = BossSignatureBudgetRules.reset(bossMonsterId)
		nextFloor.neutralSwingIndex = 0
		nextFloor.bossEntryReadyAt = nil
		nextFloor.nextPatternAllowedAt = nil
		nextFloor.pendingPostAttackDelaySec = nil
		nextFloor.bossRespawnAt = nil
		nextFloor.patternCooldownUntil = {}
		nextFloor.reflectCooldownUntil = 0
		nextFloor.bossIntroFreezeUntil = nil
		table.insert(events, {
			floor = floorNumber,
			kind = "BossRespawned",
		})
	elseif session.bossScaling.maxHp ~= oldScaling.maxHp or session.bossScaling.currentHp ~= oldScaling.currentHp then
		boss = syncBossHp(boss, session.bossScaling, bossPartConfigs(data, bossMonsterId))
	end

	if not runtime.bossCleared and boss.phase ~= "Dead" and not session.bossEncounterActive then
		local aggro = bossAggroRadius(data.monstersById[bossMonsterId])
		local engaged = false
		for _, candidate in candidates do
			if
				candidate.alive ~= false
				and session.bossZonePlayers[candidate.userId] == true
				and candidate.distance <= aggro
			then
				engaged = true
				break
			end
		end
		if engaged then
			local startedOk, started = DungeonSessionRules.startBossEncounter(session)
			if startedOk then
				session = started :: DungeonSessionRules.DungeonSessionState
				local budget = nextFloor.signatureBudget
				if budget == nil or budget.monsterId ~= bossMonsterId then
					budget = BossSignatureBudgetRules.createInitial(bossMonsterId)
				end
				nextFloor.signatureBudget = BossSignatureBudgetRules.onEncounterStart(budget)
				nextFloor.bossEntryReadyAt = now + 0.50
			end
		end
	end

	local freezeUntil = nextFloor.bossIntroFreezeUntil
	local introFrozen = false
	if
		type(freezeUntil) == "number"
		and freezeUntil == freezeUntil
		and freezeUntil < math.huge
		and freezeUntil > -math.huge
	then
		if now < freezeUntil then
			introFrozen = true
		else
			nextFloor.bossIntroFreezeUntil = nil
		end
	end

	local brokenParts = brokenPartFlags(boss)
	local patterns = data.bossPatternsByMonsterId[bossMonsterId] or {}
	local activeDowned = nextFloor.downedPlayers
	local aggroCandidates: { BossAggroRules.AggroCandidate } = {}
	for _, candidate in candidates do
		local isDowned = activeDowned ~= nil and activeDowned[candidate.userId] ~= nil
		if not isDowned then
			table.insert(aggroCandidates, {
				userId = candidate.userId,
				distance = candidate.distance,
				alive = candidate.alive,
				inArena = true,
			})
		end
	end

	local mainTargetId: number? = nextFloor.bossMainTargetUserId
	if mainTargetId ~= nil and activeDowned ~= nil and activeDowned[mainTargetId] ~= nil then
		mainTargetId = nil
		nextFloor.bossMainTargetUserId = nil
	end
	if session.bossEncounterActive and boss.phase ~= "Dead" then
		local budgetNow = nextFloor.signatureBudget
		if budgetNow == nil or budgetNow.monsterId ~= bossMonsterId then
			budgetNow = BossSignatureBudgetRules.createInitial(bossMonsterId)
		end
		if not budgetNow.encounterStarted then
			nextFloor.signatureBudget = BossSignatureBudgetRules.onEncounterStart(budgetNow)
		end
		local excludeAntiKite = BossCombatFSM.resolveDamageState(boss) == "Invulnerable"
		nextFloor.aggro = BossAggroRules.stepDecay(nextFloor.aggro, dt, aggroCandidates, excludeAntiKite)
		nextFloor.threatByUserId = nextFloor.aggro.threatByUserId
		if #aggroCandidates > 0 then
			local canSwitchMain = boss.phase == "Idle" or boss.phase == "Approach"
			local resolvedAggro, resolvedMain, didSwitch =
				BossAggroRules.resolveMainTarget(nextFloor.aggro, aggroCandidates, now, canSwitchMain)
			nextFloor.aggro = resolvedAggro
			nextFloor.threatByUserId = resolvedAggro.threatByUserId
			mainTargetId = resolvedMain
			nextFloor.bossMainTargetUserId = resolvedMain
			if didSwitch and resolvedMain ~= nil then
				table.insert(events, {
					floor = floorNumber,
					kind = "MainTargetChanged",
					mainTargetUserId = resolvedMain,
					targetUserId = resolvedMain,
				})
			end
		elseif #candidates > 0 then
			mainTargetId = nil
			nextFloor.bossMainTargetUserId = nil
		end

		-- Start 3-minute boss encounter timer when the boss acquires its first aggro target after intro freeze.
		if
			runtime.isTutorial ~= true
			and not runtime.bossCleared
			and not introFrozen
			and mainTargetId ~= nil
			and nextFloor.bossTimerExpiresAt == nil
		then
			local reviveCfg = reviveConfigFrom(data)
			nextFloor.bossTimerStartedAt = now
			nextFloor.bossTimerExpiresAt = now + reviveCfg.timeLimitSec
			table.insert(events, {
				floor = floorNumber,
				kind = "BossTimerStarted",
				resetSeq = nextFloor.bossResetSeq,
				targetUserId = mainTargetId,
			})
		end

		-- Pre-lock target loss: cancel and immediately re-evaluate instead of throwing a cast at a dead/absent target.
		if
			boss.phase == "Telegraph"
			and not boss.facingLocked
			and nextFloor.bossPatternTargetUserId ~= nil
			and #candidates > 0
			and not isAliveAggroCandidate(aggroCandidates, nextFloor.bossPatternTargetUserId)
		then
			if BossAggroRules.resolveTargetLossOutcome(false) == "CancelAndRecast" then
				boss = copyBoss(boss)
				boss.phase = "Idle"
				boss.phaseElapsed = 0
				boss.statusDuration = 0
				boss.activePattern = nil
				boss.facingLocked = false
				boss.movedDistInPattern = 0
				nextFloor.bossPatternTargetUserId = nil
				table.insert(events, {
					floor = floorNumber,
					kind = "PatternCancelled",
					castId = nextFloor.bossCastSeq,
					resetSeq = nextFloor.bossResetSeq,
				})
			end
		end
	end

	local function validatePatternCandidate(candidate: BossCombatFSM.BossPatternConfig): boolean
		if BossGimmickRules.isBackToBackDowntimeBlocked(nextFloor.lastPatternCode, candidate.patternCode) then
			return false
		end
		if candidate.patternCode == "P046" then
			if boss.reflectActive == true then
				return false
			end
			local clock = finiteCooldownClock(now)
			local cooldownUntil = finiteCooldownClock(nextFloor.reflectCooldownUntil)
			if clock < cooldownUntil then
				return false
			end
		end
		local rule = resolvePatternTargetRule(candidate)
		if rule == "Farthest" then
			local _, previewTarget =
				BossAggroRules.selectPatternTarget(nextFloor.aggro, "Farthest", aggroCandidates, rng)
			if previewTarget == nil then
				return false
			end
			local dist = distanceOfAggro(aggroCandidates, previewTarget)
			return dist >= candidate.minRange and dist <= candidate.maxRange
		end
		return true
	end

	local signatureCodeSet = BossSignatureBudgetRules.getSignatureCodeSet(bossMonsterId)

	local function buildSelectContext(
		hpRatio: number,
		requireMidRange: boolean?,
		distToMain: number?
	): BossCombatFSM.PatternSelectContext
		local evalDist = if distToMain ~= nil then distToMain else 12
		return {
			hpRatio = hpRatio,
			isEnraged = boss.isEnraged,
			brokenParts = brokenParts,
			cooldownUntil = nextFloor.patternCooldownUntil,
			now = now,
			strictRange = true,
			lastMajorPatternCode = nextFloor.lastMajorPatternCode,
			excludedPatternCodes = signatureCodeSet,
			validateCandidate = function(candidate: BossCombatFSM.BossPatternConfig): boolean
				if requireMidRange == true and candidate.maxRange < 30 then
					return false
				end
				return validatePatternCandidate(candidate)
			end,
			weightMultiplier = function(candidate: BossCombatFSM.BossPatternConfig): number
				return BossNeutralHabitRules.computeWeightMultiplier(bossMonsterId, candidate.patternCode, {
					distance = evalDist,
					targetBehindBoss = false,
					lastPatternCode = nextFloor.lastPatternCode,
					tailBroken = brokenParts.Tail == true,
					isEnraged = boss.isEnraged,
				})
			end,
		}
	end

	local POST_PATTERN_IDLE_SEC = 0.80

	local function trySelectOrApproach(allowEnterApproach: boolean)
		if introFrozen or not session.bossEncounterActive or boss.phase ~= "Idle" or mainTargetId == nil then
			return
		end
		local hpRatio = if boss.maxHp > 0 then boss.hp / boss.maxHp else 1
		local distToMain = distanceOfAggro(aggroCandidates, mainTargetId)
		if nextFloor.nextPatternAllowedAt ~= nil and now < (nextFloor.nextPatternAllowedAt :: number) then
			if allowEnterApproach and BossCombatFSM.shouldEnterApproach(distToMain) then
				boss = BossCombatFSM.startApproach(boss)
				nextFloor.bossPatternTargetUserId = nil
				nextFloor.bossTargetUserId = mainTargetId
				table.insert(events, {
					floor = floorNumber,
					kind = "ApproachStarted",
					mainTargetUserId = mainTargetId,
					targetUserId = mainTargetId,
				})
			end
			return
		end

		-- Priority 1: unified HP-milestone signature slot (2-3 casts/encounter, suppressed <= 10% HP).
		local budget = nextFloor.signatureBudget
		if budget == nil or budget.monsterId ~= bossMonsterId then
			budget = BossSignatureBudgetRules.createInitial(bossMonsterId)
			nextFloor.signatureBudget = budget
		end
		local readySlot = BossSignatureBudgetRules.peekReadySlot(budget, hpRatio)
		local entrySettled = nextFloor.bossEntryReadyAt == nil or now >= (nextFloor.bossEntryReadyAt :: number)
		if readySlot ~= nil and (readySlot.triggerOnStart ~= true or entrySettled) then
			local sigPattern = findPatternByCode(patterns, readySlot.patternCode)
			if sigPattern ~= nil and validatePatternCandidate(sigPattern) then
				local rule = resolvePatternTargetRule(sigPattern)
				local nextAggro, patternTargetId =
					BossAggroRules.selectPatternTarget(nextFloor.aggro, rule, aggroCandidates, rng)
				nextFloor.aggro = nextAggro
				nextFloor.threatByUserId = nextAggro.threatByUserId
				local chosenTarget = patternTargetId or mainTargetId
				boss = BossCombatFSM.startPattern(boss, sigPattern)
				nextFloor.bossPatternTargetUserId = chosenTarget
				nextFloor.bossTargetUserId = chosenTarget
				nextFloor.lastMajorPatternCode = sigPattern.patternCode
				nextFloor.lastPatternCode = sigPattern.patternCode
				nextFloor.signatureBudget = BossSignatureBudgetRules.markSlotConsumed(budget, readySlot.slotIndex)
				if sigPattern.patternCode == "P047" then
					nextFloor.pendingP047WaveCount = nil
				end
				local cooldownSec = sigPattern.cooldownSec
				if cooldownSec ~= nil and cooldownSec > 0 then
					nextFloor.patternCooldownUntil[sigPattern.id] = now + cooldownSec
				end
				if sigPattern.patternCode == "P046" then
					local clock = finiteCooldownClock(now)
					local prevUntil = finiteCooldownClock(nextFloor.reflectCooldownUntil)
					nextFloor.reflectCooldownUntil =
						math.max(prevUntil, clock + BossGimmickRules.P046_POST_REFLECT_COOLDOWN_SEC)
				end
				nextFloor.bossCastSeq += 1
				table.insert(
					events,
					withPatternFeel({
						floor = floorNumber,
						kind = "PatternStarted",
						castId = nextFloor.bossCastSeq,
						stageId = 1,
						resetSeq = nextFloor.bossResetSeq,
						patternCode = sigPattern.patternCode,
						targetUserId = chosenTarget,
						mainTargetUserId = mainTargetId,
						patternTargetUserId = chosenTarget,
						p047WaveCount = readySlot.waveCount,
					}, sigPattern)
				)
				return
			end
		end

		-- Legacy fallback for synthetic test monsters with P047 outside the 100..115 schedule table.
		if nextFloor.pendingP047WaveCount ~= nil and #BossSignatureBudgetRules.getSchedule(bossMonsterId) == 0 then
			local p047 = findPatternByCode(patterns, "P047")
			if p047 ~= nil then
				local waves = nextFloor.pendingP047WaveCount
				nextFloor.pendingP047WaveCount = nil
				local nextAggro, patternTargetId =
					BossAggroRules.selectPatternTarget(nextFloor.aggro, "AllInArena", aggroCandidates, rng)
				nextFloor.aggro = nextAggro
				nextFloor.threatByUserId = nextAggro.threatByUserId
				local chosenTarget = patternTargetId or mainTargetId
				boss = BossCombatFSM.startPattern(boss, p047)
				nextFloor.bossPatternTargetUserId = chosenTarget
				nextFloor.bossTargetUserId = chosenTarget
				nextFloor.lastMajorPatternCode = p047.patternCode
				nextFloor.lastPatternCode = p047.patternCode
				local cooldownSec = p047.cooldownSec
				if cooldownSec ~= nil and cooldownSec > 0 then
					nextFloor.patternCooldownUntil[p047.id] = now + cooldownSec
				end
				nextFloor.bossCastSeq += 1
				table.insert(
					events,
					withPatternFeel({
						floor = floorNumber,
						kind = "PatternStarted",
						castId = nextFloor.bossCastSeq,
						stageId = 1,
						resetSeq = nextFloor.bossResetSeq,
						patternCode = p047.patternCode,
						targetUserId = chosenTarget,
						mainTargetUserId = mainTargetId,
						patternTargetUserId = chosenTarget,
						p047WaveCount = waves,
					}, p047)
				)
				return
			end
		end

		local selectContext = buildSelectContext(hpRatio, false, distToMain)
		local pattern = BossCombatFSM.choosePattern(patterns, distToMain, rng, selectContext)
		if pattern ~= nil then
			local rule = resolvePatternTargetRule(pattern)
			local nextAggro, patternTargetId =
				BossAggroRules.selectPatternTarget(nextFloor.aggro, rule, aggroCandidates, rng)
			nextFloor.aggro = nextAggro
			nextFloor.threatByUserId = nextAggro.threatByUserId
			local chosenTarget = patternTargetId or mainTargetId
			local p065Variant: ("LeftSwipe" | "RightSwipe" | "FlankCheck")? = nil
			local basicAttackVariant: BossMultiStageRules.BasicAttackVariant? = nil
			local activePattern = pattern
			if BossNeutralHabitRules.isNeutralCode(pattern.patternCode) then
				local tunedPattern = table.clone(pattern)
				tunedPattern.preserveTimingFloors = true
				local tailBroken = brokenParts.Tail == true
				if
					(pattern.patternCode == "N02" or pattern.patternCode == "N07" or pattern.patternCode == "N09")
					and tailBroken
				then
					tunedPattern.recoveryEndSec = pattern.recoveryEndSec + 0.40
				elseif pattern.patternCode == "N03" and tailBroken then
					tunedPattern.recoveryEndSec = pattern.recoveryEndSec + 0.60
				elseif pattern.patternCode == "N05" then
					tunedPattern.telegraphSec = 0.90
					tunedPattern.hitStartSec = 0.90
					tunedPattern.hitEndSec = 1.15
					tunedPattern.recoveryEndSec = 2.85
					tunedPattern.trackStopSec = 0.60
				elseif pattern.patternCode == "N06" then
					-- Smooth 0.55s sprint charge (prevents 0.30s teleport-like snap).
					tunedPattern.hitEndSec = pattern.hitStartSec + 0.55
					tunedPattern.moveEndSec = tunedPattern.hitEndSec
					if tailBroken then
						tunedPattern.recoveryEndSec = tunedPattern.hitEndSec + 2.20
					else
						tunedPattern.recoveryEndSec = math.max(pattern.recoveryEndSec, tunedPattern.hitEndSec + 1.80)
					end
				elseif pattern.patternCode == "N08" then
					tunedPattern.moveDist = -16
					tunedPattern.moveStartSec = 0
					tunedPattern.moveEndSec = 0.55
					tunedPattern.moveDist2 = if tailBroken then 26 else 34
					tunedPattern.moveStartSec2 = if tailBroken then 1.31 else 1.20
					tunedPattern.moveEndSec2 = if tailBroken then 1.73 else 1.62
				end
				activePattern = tunedPattern
				nextFloor.pendingPostAttackDelaySec = nil
			elseif pattern.patternCode == "BasicAttack" then
				local swingIdx = nextFloor.neutralSwingIndex or 0
				nextFloor.neutralSwingIndex = swingIdx + 1
				basicAttackVariant = BossMultiStageRules.pickBasicAttackVariant(swingIdx)
				local timing = BossMultiStageRules.getBasicAttackTiming(
					basicAttackVariant :: BossMultiStageRules.BasicAttackVariant
				)
				local tunedPattern = table.clone(pattern)
				tunedPattern.telegraphSec = timing.telegraphSec
				tunedPattern.hitStartSec = timing.hitStartSec
				tunedPattern.hitEndSec = timing.hitEndSec
				tunedPattern.recoveryEndSec = timing.recoveryEndSec
				tunedPattern.moveDist = timing.moveDist
				tunedPattern.moveStartSec = timing.moveStartSec
				tunedPattern.moveEndSec = timing.moveEndSec
				tunedPattern.trackStopSec = timing.trackStopSec
				activePattern = tunedPattern
				nextFloor.pendingPostAttackDelaySec = timing.postAttackDelaySec
			elseif pattern.patternCode == "P065" then
				nextFloor.pendingPostAttackDelaySec = nil
				local idx = (nextFloor.neutralSwingIndex or 0) % 3
				nextFloor.neutralSwingIndex = (nextFloor.neutralSwingIndex or 0) + 1
				if idx == 0 then
					p065Variant = "LeftSwipe"
				elseif idx == 1 then
					p065Variant = "RightSwipe"
				else
					p065Variant = "FlankCheck"
				end
			else
				nextFloor.pendingPostAttackDelaySec = nil
			end
			boss = BossCombatFSM.startPattern(boss, activePattern)
			nextFloor.bossPatternTargetUserId = chosenTarget
			nextFloor.bossTargetUserId = chosenTarget
			nextFloor.lastPatternCode = activePattern.patternCode
			nextFloor.signatureBudget = BossSignatureBudgetRules.markNeutralExchangeStarted(nextFloor.signatureBudget)
			if
				activePattern.patternCode ~= "BasicAttack"
				and activePattern.patternCode ~= "P065"
				and activePattern.patternCode ~= "ClawSwipe"
				and not BossNeutralHabitRules.isNeutralCode(activePattern.patternCode)
			then
				nextFloor.lastMajorPatternCode = activePattern.patternCode
			end
			local cooldownSec = activePattern.cooldownSec
			if cooldownSec ~= nil and cooldownSec > 0 then
				nextFloor.patternCooldownUntil[activePattern.id] = now + cooldownSec
			end
			if activePattern.patternCode == "P046" then
				local clock = finiteCooldownClock(now)
				local prevUntil = finiteCooldownClock(nextFloor.reflectCooldownUntil)
				nextFloor.reflectCooldownUntil =
					math.max(prevUntil, clock + BossGimmickRules.P046_POST_REFLECT_COOLDOWN_SEC)
			end
			nextFloor.bossCastSeq += 1
			table.insert(
				events,
				withPatternFeel({
					floor = floorNumber,
					kind = "PatternStarted",
					castId = nextFloor.bossCastSeq,
					stageId = 1,
					resetSeq = nextFloor.bossResetSeq,
					patternCode = activePattern.patternCode,
					targetUserId = chosenTarget,
					mainTargetUserId = mainTargetId,
					patternTargetUserId = chosenTarget,
					p065Variant = p065Variant,
					basicAttackVariant = basicAttackVariant,
				}, activePattern)
			)
		elseif allowEnterApproach and BossCombatFSM.shouldEnterApproach(distToMain) then
			boss = BossCombatFSM.startApproach(boss)
			nextFloor.bossPatternTargetUserId = nil
			nextFloor.bossTargetUserId = mainTargetId
			table.insert(events, {
				floor = floorNumber,
				kind = "ApproachStarted",
				mainTargetUserId = mainTargetId,
				targetUserId = mainTargetId,
			})
		end
	end

	-- Exit Approach only when target is lost, an HP-queued P047 is ready, we closed to melee range (<= 13),
	-- or an actual eligible mid-range pattern can immediately fire (<= 32) without stalling in Idle.
	if session.bossEncounterActive and boss.phase == "Approach" then
		if mainTargetId == nil or #aggroCandidates == 0 then
			boss = BossCombatFSM.stopApproach(boss)
			table.insert(events, { floor = floorNumber, kind = "ApproachEnded" })
		else
			local hpRatio = if boss.maxHp > 0 then boss.hp / boss.maxHp else 1
			local distToMain = distanceOfAggro(aggroCandidates, mainTargetId)
			local readySignature = BossSignatureBudgetRules.peekReadySlot(nextFloor.signatureBudget, hpRatio)
			local readySigPattern = if readySignature ~= nil
				then findPatternByCode(patterns, readySignature.patternCode)
				else nil
			local hasQueuedSignature = readySigPattern ~= nil and validatePatternCandidate(readySigPattern)
			local hasLegacyP047 = nextFloor.pendingP047WaveCount ~= nil
				and #BossSignatureBudgetRules.getSchedule(bossMonsterId) == 0
				and findPatternByCode(patterns, "P047") ~= nil
			local midReady =
				BossCombatFSM.hasEligiblePattern(patterns, distToMain, buildSelectContext(hpRatio, true, distToMain))
			if hasQueuedSignature or hasLegacyP047 or BossCombatFSM.shouldExitApproach(distToMain, midReady) then
				boss = BossCombatFSM.stopApproach(boss)
				table.insert(events, {
					floor = floorNumber,
					kind = "ApproachEnded",
					mainTargetUserId = mainTargetId,
					targetUserId = mainTargetId,
				})
			end
		end
	end

	trySelectOrApproach(true)

	local activePattern = boss.activePattern
	local stepped, fsmEvents = BossCombatFSM.step(boss, dt)
	local approachTimedOut = false
	local monster = data.monstersById[bossMonsterId]
	local baseDamage = if monster ~= nil then monster.baseDamage else 0
	for _, eventName in fsmEvents do
		if eventName == "ApproachTimeout" then
			approachTimedOut = true
			table.insert(events, {
				floor = floorNumber,
				kind = "ApproachEnded",
				mainTargetUserId = mainTargetId,
				targetUserId = mainTargetId,
			})
		elseif eventName == "TrackStop" then
			table.insert(events, {
				floor = floorNumber,
				kind = "BossTrackStop",
				castId = nextFloor.bossCastSeq,
				stageId = 1,
				resetSeq = nextFloor.bossResetSeq,
				patternCode = if activePattern ~= nil then activePattern.patternCode else nil,
				targetUserId = nextFloor.bossTargetUserId,
			})
		elseif eventName == "HitStart" then
			local effective = if activePattern ~= nil
				then BossCombatFSM.resolvePatternEffectiveStats(activePattern, brokenParts)
				else nil
			local damageMult = if effective ~= nil then effective.damageMult else 1
			local enrageMult = if boss.isEnraged then boss.enrageDamageMult else 1
			local hitEvent: FloorStepEvent = {
				floor = floorNumber,
				kind = "BossHitStart",
				castId = nextFloor.bossCastSeq,
				stageId = 1,
				resetSeq = nextFloor.bossResetSeq,
				patternCode = if activePattern ~= nil then activePattern.patternCode else nil,
				targetUserId = nextFloor.bossTargetUserId,
				damage = baseDamage * damageMult * enrageMult,
			}
			if activePattern ~= nil and effective ~= nil then
				withPatternFeel(hitEvent, activePattern)
				hitEvent.moveDist = effective.moveDist
				hitEvent.effectiveHitboxRange = effective.hitboxRange
			end
			table.insert(events, hitEvent)
		elseif eventName == "HitEnd" then
			table.insert(events, {
				floor = floorNumber,
				kind = "BossHitEnd",
				castId = nextFloor.bossCastSeq,
				stageId = 1,
				resetSeq = nextFloor.bossResetSeq,
				patternCode = if activePattern ~= nil then activePattern.patternCode else nil,
				targetUserId = nextFloor.bossTargetUserId,
			})
		end
	end

	local wasPatternActive = activePattern ~= nil
	if wasPatternActive and stepped.phase == "Idle" then
		local extraDelay = nextFloor.pendingPostAttackDelaySec or 0
		nextFloor.pendingPostAttackDelaySec = nil
		nextFloor.nextPatternAllowedAt = now + POST_PATTERN_IDLE_SEC + extraDelay
		if nextFloor.signatureBudget ~= nil then
			nextFloor.signatureBudget = BossSignatureBudgetRules.collapsePendingToLowest(nextFloor.signatureBudget)
		end
	elseif stepped.phase ~= "Telegraph" and stepped.phase ~= "Active" and stepped.phase ~= "Recovery" then
		nextFloor.pendingPostAttackDelaySec = nil
	end
	boss = stepped
	if approachTimedOut then
		-- Immediately re-evaluate patterns (e.g., long-range P002/P015) after 3.0s Approach timeout,
		-- and seamlessly resume Approach if still out of range with no ready pattern.
		trySelectOrApproach(true)
	end

	nextFloor.session = session
	nextFloor.boss = boss
	if nextFloor.bossResetSeq ~= runtime.bossResetSeq then
		table.insert(events, {
			floor = floorNumber,
			kind = "BossReset",
		})
	end
	if nextFloor.bossCleared and nextFloor.clearReturnAt ~= nil and now >= nextFloor.clearReturnAt then
		nextFloor.clearReturnAt = nil
		table.insert(events, {
			floor = floorNumber,
			kind = "ClearReturnExpired",
		})
	end
	return nextWorld, events
end

return DungeonRuntimeDomain
