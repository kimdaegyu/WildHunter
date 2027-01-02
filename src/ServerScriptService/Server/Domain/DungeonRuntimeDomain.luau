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
local BossGymComedyRules = if rulesFolder
	then require(rulesFolder.BossGymComedyRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/BossGymComedyRules")
local BossNeutralComboRules = if rulesFolder
	then require(rulesFolder.BossNeutralComboRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/BossNeutralComboRules")

local DungeonRuntimeDomain = {}

DungeonRuntimeDomain.N06_BASE_WIDTH = 11.0
DungeonRuntimeDomain.N06_BASE_DIST = 32
DungeonRuntimeDomain.N06_BASE_TRAVEL_SEC = 0.55
DungeonRuntimeDomain.N06_BASE_CHARGE_SPEED = 32 / 0.55
DungeonRuntimeDomain.MIN_N06_ESCAPE_LANE_STUDS = 6.0
DungeonRuntimeDomain.MIN_N06_CLAMPED_WIDTH = 4.0
DungeonRuntimeDomain.B2_ENRAGE_BACKSTEP_WEIGHT_MULT = 1.65
DungeonRuntimeDomain.B2_ENRAGE_N17_CHANCE_MULT = 1.45
DungeonRuntimeDomain.B10_ENRAGE_MAGMA_TRAIL_BONUS_SEC = 4.0
DungeonRuntimeDomain.DEFAULT_WHIFF_BONUS_SEC = 0.35
DungeonRuntimeDomain.WHIFF_BONUS_EXPOSURE_SEC_BY_PATTERN = {
	N03 = 0.45,
	N06 = 0.55,
	N07 = 0.45,
	N08 = 0.50,
	N16 = 0.55,
	N17 = 0.50,
	N18 = 0.55,
	N20 = 0.55,
	P002 = 0.55,
	P002_Magma = 0.55,
} :: { [string]: number }

export type ComedyStepContext = {
	bossX: number,
	bossZ: number,
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	bossScale: number?,
	doorways: { BossGymComedyRules.ArenaDoorwaySample }?,
	forbiddenCircles: { BossGymComedyRules.ForbiddenCircle }?,
	baseAngleRad: number?,
	candidateRoll: number?,
	aimTargetX: number?,
	aimTargetZ: number?,
	players: { BossGymComedyRules.CheatDayPlayerSample }?,
	safeArenaRadius: number?,
	activeGroundHazards: { { x: number, z: number, radius: number } }?,
}

export type BossCastPlanMultipliers = {
	neutralSpeedMult: number,
	patternCastSpeedMult: number,
	chargeWidthMult: number,
	chargeSpeedMult: number,
	recoveryMult: number,
}

export type SafeChargeWidthResult = {
	viable: boolean,
	finalWidth: number,
	clamped: boolean,
	maxSafeWidth: number,
}

export type CastPlanFsmSyncResult = {
	synced: boolean,
	dashDurationSec: number?,
}

export type ComedyMirrorHitOutcome = {
	accepted: boolean,
	reason: string?,
	nextWorld: DungeonWorldState,
	shatteredNow: boolean,
	instanceId: number,
	mirrorHp: number,
	mirrorMaxHp: number,
	mirrorX: number,
	mirrorZ: number,
	mirrorScale: number,
}

export type ComedyTreadmillHitOutcome = {
	accepted: boolean,
	reason: string?,
	nextWorld: DungeonWorldState,
	tierIncreased: boolean,
	reachedOverdrive999: boolean,
	instanceId: number,
	speedTier: number,
	speedValue: number,
	buttonHitCount: number,
	treadmillX: number,
	treadmillZ: number,
	treadmillScale: number,
	consoleX: number,
	consoleZ: number,
}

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
	bossEncounterElapsedSec: number?,
	comedyScheduler: BossGymComedyRules.SchedulerState?,
	comedyClearsByUser: { [number]: number }?,
	comedyRepeatClear: boolean?,
	activeComedy: BossGymComedyRules.ActiveComedyState?,
	proteinBuff: BossGymComedyRules.ProteinBuffState?,
	cheatDayBuffs: { [number]: BossGymComedyRules.CheatDayBuffState }?,
	comedySeq: number?,
	activeComboCode: BossNeutralComboRules.ComboCode?,
	activeComboSteps: { string }?,
	activeComboRecoverySec: number?,
	habitMemoryByUserId: { [number]: BossNeutralHabitRules.TargetHabitMemory }?,
	castHitUserCount: number?,
	castHitUserIds: { [number]: boolean }?,
	castWallCrashed: boolean?,
	castOutcomeResolvedCastId: number?,
	lastAttackExposure: BossCombatFSM.ExposureResolution?,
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
	comedyCancelledReason: string?,
	comedyCancelledPattern: BossGymComedyRules.ComedyPatternId?,
	comedyCancelledInstanceId: number?,
	comedyCancelledPlatePairs: number?,
	comedyCancelledLiquidStage: number?,
	comedySquatToppled: boolean?,
	comedySquatInstanceId: number?,
	comedySquatPlatePairs: number?,
	comedyProteinInterrupted: boolean?,
	comedyProteinInstanceId: number?,
	comedyProteinLiquidStage: number?,
	comedyKettlebellToppled: boolean?,
	comedyKettlebellInstanceId: number?,
	comedyPushUpPlateIncreased: boolean?,
	comedyPushUpCrushed: boolean?,
	comedyPushUpInstanceId: number?,
	comedyPushUpBackPlates: number?,
	comedyFlexBattleHit: {
		outcome: BossGymComedyRules.FlexBattleHitOutcome,
		instanceId: number,
		roundIndex: number,
		playerWins: number,
		bossWins: number,
		userId: number,
		podiumX: number,
		podiumZ: number,
	}?,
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
		| "PlayerAutoRevivedOutside"
		| "ComedyMirrorSpawned"
		| "ComedyMirrorRunStarted"
		| "ComedyMirrorFlexStarted"
		| "ComedyMirrorFlexBeat"
		| "ComedyMirrorShatterDown"
		| "ComedyMirrorEnded"
		| "ComedySquatSpawned"
		| "ComedySquatRunStarted"
		| "ComedySquatLiftStarted"
		| "ComedySquatRepStarted"
		| "ComedySquatShockwave"
		| "ComedySquatFinisherSlam"
		| "ComedySquatExhausted"
		| "ComedySquatToppleDown"
		| "ComedySquatEnded"
		| "ComedyProteinSpawned"
		| "ComedyProteinRunStarted"
		| "ComedyProteinDrinkStarted"
		| "ComedyProteinGulpBeat"
		| "ComedyProteinLiquidDrained"
		| "ComedyProteinDrinkCompleted"
		| "ComedyProteinBottleTossed"
		| "ComedyProteinInterruptDown"
		| "ComedyProteinRageStarted"
		| "ComedyProteinExhaustedStarted"
		| "ComedyProteinBuffEnded"
		| "ComedyProteinEnded"
		| "ComedyKettlebellSpawned"
		| "ComedyKettlebellRunStarted"
		| "ComedyKettlebellPickupStarted"
		| "ComedyKettlebellSwingStarted"
		| "ComedyKettlebellAimLocked"
		| "ComedyKettlebellSlipLaunched"
		| "ComedyKettlebellWallBounced"
		| "ComedyKettlebellBounceLanded"
		| "ComedyKettlebellOffBalanceStarted"
		| "ComedyKettlebellToppleDown"
		| "ComedyKettlebellEnded"
		| "ComedyTreadmillSpawned"
		| "ComedyTreadmillRunStarted"
		| "ComedyTreadmillMounted"
		| "ComedyTreadmillLaunched"
		| "ComedyTreadmillWallImpact"
		| "ComedyTreadmillCrashDown"
		| "ComedyTreadmillEnded"
		| "ComedyPushUpSpawned"
		| "ComedyPushUpRunStarted"
		| "ComedyPushUpStarted"
		| "ComedyPushUpRepStarted"
		| "ComedyPushUpShockwave"
		| "ComedyPushUpCrushKnockdown"
		| "ComedyPushUpFinisherFlex"
		| "ComedyPushUpFinisherPulse"
		| "ComedyPushUpExhausted"
		| "ComedyPushUpEnded"
		| "ComedyCheatDaySpawned"
		| "ComedyCheatDayRaceStarted"
		| "ComedyCheatDayPlayerClaimed"
		| "ComedyCheatDayBossRetargeted"
		| "ComedyCheatDayBossClaimed"
		| "ComedyCheatDayBellySlamStarted"
		| "ComedyCheatDayBellySlamImpact"
		| "ComedyCheatDayRaceResumed"
		| "ComedyCheatDayTantrumStarted"
		| "ComedyCheatDayTantrumKnockdown"
		| "ComedyCheatDayExhausted"
		| "ComedyCheatDayEnded"
		| "ComedyFlexBattleSpawned"
		| "ComedyFlexBattleRunStarted"
		| "ComedyFlexBattleRoundStarted"
		| "ComedyFlexBattleWindowOpened"
		| "ComedyFlexBattleEarlyMiss"
		| "ComedyFlexBattleRoundWonByPlayer"
		| "ComedyFlexBattleRoundWonByBoss"
		| "ComedyFlexBattleShockwaveImpact"
		| "ComedyFlexBattlePrideCollapseStarted"
		| "ComedyFlexBattleCollapseKnockdown"
		| "ComedyFlexBattleChampionPoseStarted"
		| "ComedyFlexBattleExhausted"
		| "ComedyFlexBattleEnded",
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
	comedyInstanceId: number?,
	comedyReason: string?,
	mirrorX: number?,
	mirrorZ: number?,
	mirrorScale: number?,
	showTailHint: boolean?,
	flexBeatCount: number?,
	barbellX: number?,
	barbellZ: number?,
	barAxisX: number?,
	barAxisZ: number?,
	barbellScale: number?,
	repIndex: number?,
	totalReps: number?,
	platePairs: number?,
	waveTier: BossGymComedyRules.SquatWaveTier?,
	ringSpeed: number?,
	telegraphLeadSec: number?,
	isFinisher: boolean?,
	exhaustedSec: number?,
	shakerX: number?,
	shakerZ: number?,
	shakerScale: number?,
	liquidStage: number?,
	interruptThreshold: number?,
	drinkDurationSec: number?,
	rageDurationSec: number?,
	rageDamageMult: number?,
	rageSpeedMult: number?,
	kettlebellX: number?,
	kettlebellZ: number?,
	kettlebellScale: number?,
	swingIndex: number?,
	totalSwings: number?,
	swingSpeedMult: number?,
	trajectory: BossGymComedyRules.KettlebellTrajectory?,
	counterThreshold: number?,
	flightDamage: number?,
	bounceDamage: number?,
	offBalanceSec: number?,
	treadmillX: number?,
	treadmillZ: number?,
	treadmillScale: number?,
	bossDeckX: number?,
	bossDeckZ: number?,
	consoleX: number?,
	consoleZ: number?,
	wallImpactX: number?,
	wallImpactZ: number?,
	reboundX: number?,
	reboundZ: number?,
	speedTier: number?,
	speedValue: number?,
	launchDurationSec: number?,
	launchApexHeight: number?,
	matX: number?,
	matZ: number?,
	matScale: number?,
	faceX: number?,
	faceZ: number?,
	wavePattern: BossGymComedyRules.PushUpWavePattern?,
	repDurationSec: number?,
	laneHalfWidth: number?,
	laneLength: number?,
	backPlates: number?,
	shockwaveDamage: number?,
	finisherDamage: number?,
	foodScale: number?,
	pickupRadius: number?,
	cheatDayFoods: { BossGymComedyRules.CheatDayFoodSlot }?,
	foodSlotIndex: number?,
	foodKind: BossGymComedyRules.CheatDayFoodKind?,
	claimedBy: BossGymComedyRules.CheatDayClaimer?,
	playerClaimedCount: number?,
	bossClaimedCount: number?,
	cheatDayBuffStacks: number?,
	healRatio: number?,
	foodX: number?,
	foodZ: number?,
	bellySlamOriginX: number?,
	bellySlamOriginZ: number?,
	bellySlamRadius: number?,
	bellySlamDamage: number?,
	targetSlotIndex: number?,
	podiumX: number?,
	podiumZ: number?,
	facingYawRad: number?,
	podiumScale: number?,
	deckTopY: number?,
	outerRingRadius: number?,
	innerRingRadius: number?,
	roundIndex: number?,
	playerWins: number?,
	bossWins: number?,
	telegraphSec: number?,
	windowSec: number?,
	shockwaveRadius: number?,
	isChampion: boolean?,
	comboCode: string?,
	comboSteps: { string }?,
	comboRecoverySec: number?,
	comboCancelReason: BossNeutralComboRules.ComboCancelReason?,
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

local function copyHabitMemoryByUserId(
	source: { [number]: BossNeutralHabitRules.TargetHabitMemory }?
): { [number]: BossNeutralHabitRules.TargetHabitMemory }
	local copy: { [number]: BossNeutralHabitRules.TargetHabitMemory } = {}
	if source ~= nil then
		for userId, memory in source do
			local scores: { [BossNeutralHabitRules.BehaviorTag]: number } = {}
			if type(memory.scores) == "table" then
				for tag, score in memory.scores do
					scores[tag] = score
				end
			end
			copy[userId] = {
				scores = scores,
				lastUpdatedAt = memory.lastUpdatedAt,
			}
		end
	end
	return copy
end

local function resetCastOutcomeTracking(floorState: FloorRuntimeState)
	floorState.castHitUserCount = 0
	floorState.castHitUserIds = {}
	floorState.castWallCrashed = false
	floorState.castOutcomeResolvedCastId = nil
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
		bossEncounterElapsedSec = floorState.bossEncounterElapsedSec or 0,
		comedyScheduler = if floorState.comedyScheduler ~= nil
			then BossGymComedyRules.markComedyEnded(floorState.comedyScheduler, 0 / 0)
			else nil,
		comedyClearsByUser = copyThreat(floorState.comedyClearsByUser or {}),
		comedyRepeatClear = floorState.comedyRepeatClear,
		activeComedy = if floorState.activeComedy ~= nil then table.clone(floorState.activeComedy) else nil,
		proteinBuff = if floorState.proteinBuff ~= nil then table.clone(floorState.proteinBuff) else nil,
		cheatDayBuffs = (function(): { [number]: BossGymComedyRules.CheatDayBuffState }
			local copied: { [number]: BossGymComedyRules.CheatDayBuffState } = {}
			if floorState.cheatDayBuffs ~= nil then
				for uid, buff in floorState.cheatDayBuffs do
					copied[uid] = table.clone(buff)
				end
			end
			return copied
		end)(),
		comedySeq = floorState.comedySeq or 0,
		activeComboCode = floorState.activeComboCode,
		activeComboSteps = if floorState.activeComboSteps ~= nil then table.clone(floorState.activeComboSteps) else nil,
		activeComboRecoverySec = floorState.activeComboRecoverySec,
		habitMemoryByUserId = copyHabitMemoryByUserId(floorState.habitMemoryByUserId),
		castHitUserCount = floorState.castHitUserCount or 0,
		castHitUserIds = copyFlags(floorState.castHitUserIds or {}),
		castWallCrashed = floorState.castWallCrashed == true,
		castOutcomeResolvedCastId = floorState.castOutcomeResolvedCastId,
		lastAttackExposure = if floorState.lastAttackExposure ~= nil
			then table.clone(floorState.lastAttackExposure)
			else nil,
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
	floorState.bossEncounterElapsedSec = 0
	floorState.comedyScheduler = BossGymComedyRules.resetScheduler(bossMonsterId)
	floorState.comedyRepeatClear = nil
	floorState.activeComedy = nil
	floorState.proteinBuff = nil
	floorState.cheatDayBuffs = {}
	floorState.activeComboCode = nil
	floorState.activeComboSteps = nil
	floorState.activeComboRecoverySec = nil
	floorState.habitMemoryByUserId = {}
	resetCastOutcomeTracking(floorState)
	floorState.lastAttackExposure = nil
end

local function comedyConfigFrom(data: DungeonTableLoader.LoadedDungeonData): BossGymComedyRules.ComedyConfig
	if data.bossComedyConfig ~= nil then
		return data.bossComedyConfig
	end
	return BossGymComedyRules.getDefaultConfig()
end

local function ensureComedyScheduler(
	floorState: FloorRuntimeState,
	bossMonsterId: number
): BossGymComedyRules.SchedulerState
	local scheduler = floorState.comedyScheduler
	if scheduler == nil or scheduler.monsterId ~= bossMonsterId then
		scheduler = BossGymComedyRules.createSchedulerState(bossMonsterId)
	end
	return scheduler
end

local function setUserComedyClearedFloor(floorState: FloorRuntimeState, userId: number, highestClearedFloor: number?)
	local clears = floorState.comedyClearsByUser
	if clears == nil then
		clears = {}
		floorState.comedyClearsByUser = clears
	end
	if type(highestClearedFloor) == "number" then
		clears[userId] = highestClearedFloor
	else
		clears[userId] = nil
	end
end

local function isRepeatParty(floor: number, userIds: { number }, clears: { [number]: number }?): boolean
	if type(floor) ~= "number" or floor ~= floor or math.abs(floor) == math.huge then
		return false
	end
	if #userIds == 0 or clears == nil then
		return false
	end
	for _, userId in userIds do
		local cleared = clears[userId]
		if
			type(cleared) ~= "number"
			or cleared ~= cleared
			or math.abs(cleared) == math.huge
			or math.floor(cleared) ~= cleared
			or cleared < floor
		then
			return false
		end
	end
	return true
end

local function isB15ClimaxConsumed(
	budget: BossSignatureBudgetRules.SignatureBudgetState?,
	bossMonsterId: number
): boolean
	if bossMonsterId ~= 115 or budget == nil then
		return true
	end
	local schedule = BossSignatureBudgetRules.getSchedule(115)
	for _, slot in schedule do
		if slot.patternCode == "P035" then
			if budget.triggeredSlots[slot.slotIndex] ~= true then
				return false
			end
			if budget.pendingSlot ~= nil and budget.pendingSlot.patternCode == "P035" then
				return false
			end
			if type(budget.queuedSlots) == "table" then
				for _, queued in budget.queuedSlots do
					if queued.patternCode == "P035" then
						return false
					end
				end
			end
			return true
		end
	end
	return true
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

-- Combo parents are synthesized by the selector. Only their individual steps have sheet rows.
function DungeonRuntimeDomain.resolveStartedPattern(
	runtime: FloorRuntimeState,
	event: FloorStepEvent,
	patterns: { BossCombatFSM.BossPatternConfig }
): BossCombatFSM.BossPatternConfig?
	local code = event.patternCode
	if event.kind ~= "PatternStarted" or code == nil then
		return nil
	end
	if BossMultiStageRules.isPilotComboPattern(code) then
		local active = runtime.boss.activePattern
		if
			event.castId == runtime.bossCastSeq
			and event.resetSeq == runtime.bossResetSeq
			and active ~= nil
			and active.patternCode == code
		then
			return active
		end
		return nil
	end
	return findPatternByCode(patterns, code)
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
		bossEncounterElapsedSec = 0,
		comedyScheduler = BossGymComedyRules.createSchedulerState(floorCfg.bossMonsterId),
		comedyClearsByUser = {},
		comedyRepeatClear = nil,
		activeComedy = nil,
		proteinBuff = nil,
		cheatDayBuffs = {},
		comedySeq = 0,
		activeComboCode = nil,
		activeComboSteps = nil,
		activeComboRecoverySec = nil,
		habitMemoryByUserId = {},
		castHitUserCount = 0,
		castHitUserIds = {},
		castWallCrashed = false,
		castOutcomeResolvedCastId = nil,
		lastAttackExposure = nil,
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
			local existingWorld = copyWorld(world)
			setUserComedyClearedFloor(existingWorld.floors[userId], userId, highestClearedFloor)
			return true, existingWorld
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
	setUserComedyClearedFloor(runtime, userId, highestClearedFloor)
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
		local existingWorld = copyWorld(world)
		setUserComedyClearedFloor(existingWorld.floors[ownerUserId], userId, highestClearedFloor)
		return true, existingWorld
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
	setUserComedyClearedFloor(nextWorld.floors[ownerUserId], userId, highestClearedFloor)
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
	if nextFloor.cheatDayBuffs ~= nil then
		nextFloor.cheatDayBuffs[userId] = nil
	end
	if nextFloor.comedyClearsByUser ~= nil then
		nextFloor.comedyClearsByUser[userId] = nil
	end
	if nextFloor.habitMemoryByUserId ~= nil then
		nextFloor.habitMemoryByUserId[userId] = nil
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
		if nextFloor.cheatDayBuffs ~= nil then
			nextFloor.cheatDayBuffs[userId] = nil
		end
		if nextFloor.habitMemoryByUserId ~= nil then
			nextFloor.habitMemoryByUserId[userId] = nil
		end
	end
	return true, nextWorld
end

function DungeonRuntimeDomain.getPlayerCheatDayAtkMult(world: DungeonWorldState, userId: number, now: number): number
	local _, runtime = memberRuntime(world, userId)
	if runtime == nil or runtime.cheatDayBuffs == nil then
		return 1
	end
	return BossGymComedyRules.getCheatDayBuffAtkMult(runtime.cheatDayBuffs[userId], now)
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
	local startedEncounterNow = false
	if not session.bossEncounterActive then
		if session.bossZonePlayers[cmd.userId] ~= true then
			return rejectedHit(world, "NotBossParticipant")
		end
		local startedOk, started = DungeonSessionRules.startBossEncounter(session)
		if not startedOk then
			return rejectedHit(world, if type(started) == "string" then started else "NotBossParticipant")
		end
		session = started :: DungeonSessionRules.DungeonSessionState
		startedEncounterNow = true
	elseif session.encounterParticipants[cmd.userId] ~= true then
		return rejectedHit(world, "NotBossParticipant")
	end

	local bossMonsterId = resolveBossMonsterId(data, floorCfg, runtime.isTutorial)
	local monster = data.monstersById[bossMonsterId]
	local comedyCfg = comedyConfigFrom(data)
	local tailRuntimeBefore = runtime.boss.parts.Tail
	local tailBrokenBefore = tailRuntimeBefore ~= nil and tailRuntimeBefore.broken == true
	local partBreakMult = if cmd.partId == "Tail"
		then BossGymComedyRules.getTailBreakMultiplier(runtime.activeComedy, tailBrokenBefore, comedyCfg)
		else 1
	local cheatDayAtkMult = if runtime.cheatDayBuffs ~= nil
		then BossGymComedyRules.getCheatDayBuffAtkMult(runtime.cheatDayBuffs[cmd.userId], now)
		else 1
	local hitResult = BossCombatFSM.applyHit(runtime.boss, {
		damage = cmd.damage * cheatDayAtkMult,
		suppressFlinch = runtime.activeComedy ~= nil,
		stunDamage = cmd.stunDamage,
		knockdownDamage = cmd.knockdownDamage,
		partBreakDamage = cmd.partBreakDamage * partBreakMult,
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
	if startedEncounterNow then
		nextFloor.comedyRepeatClear = isRepeatParty(
			nextFloor.floor,
			sortedUserIds(nextSession.encounterParticipants),
			nextFloor.comedyClearsByUser
		)
	end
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
	local comedyCancelledReason: string? = nil
	local comedyCancelledPattern: BossGymComedyRules.ComedyPatternId? = nil
	local comedyCancelledInstanceId: number? = nil
	local comedyCancelledPlatePairs: number? = nil
	local comedyCancelledLiquidStage: number? = nil
	local comedySquatToppled = false
	local comedySquatInstanceId: number? = nil
	local comedySquatPlatePairs: number? = nil
	local comedyProteinInterrupted = false
	local comedyProteinInstanceId: number? = nil
	local comedyProteinLiquidStage: number? = nil
	local comedyKettlebellToppled = false
	local comedyKettlebellInstanceId: number? = nil
	local comedyPushUpPlateIncreased = false
	local comedyPushUpCrushed = false
	local comedyPushUpInstanceId: number? = nil
	local comedyPushUpBackPlates: number? = nil
	local comedyFlexBattleHit: {
		outcome: BossGymComedyRules.FlexBattleHitOutcome,
		instanceId: number,
		roundIndex: number,
		playerWins: number,
		bossWins: number,
		userId: number,
		podiumX: number,
		podiumZ: number,
	}? =
		nil
	if hitResult.brokenPartId ~= nil then
		breakRecipientUserIds = sortedUserIds(session.encounterParticipants)
	end
	if nextFloor.activeComedy ~= nil then
		local activeComedy = nextFloor.activeComedy
		if activeComedy.patternId == "G02" then
			local activeMirror = activeComedy :: BossGymComedyRules.MirrorState
			if hitResult.bossKilled then
				BossGymComedyRules.cancelMirror(activeMirror)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				comedyCancelledReason = "BossDead"
				comedyCancelledPattern = "G02"
				comedyCancelledInstanceId = activeMirror.instanceId
			elseif hitResult.brokenPartId == "Tail" then
				local _, cancelledNow = BossGymComedyRules.onBossTailBroken(activeMirror)
				if cancelledNow then
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					comedyCancelledReason = "TailBroken"
					comedyCancelledPattern = "G02"
					comedyCancelledInstanceId = activeMirror.instanceId
				end
			elseif
				hitResult.state.phase == "KnockedDown"
				or (
					activeMirror.subPhase ~= "ShockFreeze"
					and (hitResult.triggeredStun or hitResult.triggeredPartBreakStagger)
				)
			then
				BossGymComedyRules.cancelMirror(activeMirror)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				comedyCancelledReason = "Interrupted"
				comedyCancelledPattern = "G02"
				comedyCancelledInstanceId = activeMirror.instanceId
			end
		elseif activeComedy.patternId == "G03" then
			local activeSquat = activeComedy :: BossGymComedyRules.SquatState
			if hitResult.bossKilled then
				BossGymComedyRules.cancelSquat(activeSquat)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				comedyCancelledReason = "BossDead"
				comedyCancelledPattern = "G03"
				comedyCancelledInstanceId = activeSquat.instanceId
				comedyCancelledPlatePairs = activeSquat.platePairs
			elseif hitResult.brokenPartId == "Tail" then
				local _, cancelledNow = BossGymComedyRules.onSquatBossTailBroken(activeSquat)
				if cancelledNow then
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					comedyCancelledReason = "TailBroken"
					comedyCancelledPattern = "G03"
					comedyCancelledInstanceId = activeSquat.instanceId
					comedyCancelledPlatePairs = activeSquat.platePairs
				end
			elseif
				hitResult.state.phase == "KnockedDown"
				or (
					activeSquat.subPhase ~= "ToppleFall"
					and (hitResult.triggeredStun or hitResult.triggeredPartBreakStagger)
				)
			then
				BossGymComedyRules.cancelSquat(activeSquat)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				comedyCancelledReason = "Interrupted"
				comedyCancelledPattern = "G03"
				comedyCancelledInstanceId = activeSquat.instanceId
				comedyCancelledPlatePairs = activeSquat.platePairs
			elseif activeSquat.subPhase == "Squatting" and hitResult.grantHitRewards then
				local nextSquat, toppledNow =
					BossGymComedyRules.applySquatKnockdownBuildup(activeSquat, cmd.knockdownDamage, comedyCfg)
				nextFloor.activeComedy = nextSquat
				if toppledNow then
					comedySquatToppled = true
					comedySquatInstanceId = nextSquat.instanceId
					comedySquatPlatePairs = nextSquat.platePairs
				end
			end
		elseif activeComedy.patternId == "G01" then
			local activeProtein = activeComedy :: BossGymComedyRules.ProteinState
			if hitResult.bossKilled then
				BossGymComedyRules.cancelProtein(activeProtein)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				comedyCancelledReason = "BossDead"
				comedyCancelledPattern = "G01"
				comedyCancelledInstanceId = activeProtein.instanceId
				comedyCancelledLiquidStage = activeProtein.liquidStage
			elseif hitResult.brokenPartId == "Tail" then
				local _, cancelledNow = BossGymComedyRules.onProteinBossTailBroken(activeProtein)
				if cancelledNow then
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					comedyCancelledReason = "TailBroken"
					comedyCancelledPattern = "G01"
					comedyCancelledInstanceId = activeProtein.instanceId
					comedyCancelledLiquidStage = activeProtein.liquidStage
				end
			elseif
				hitResult.state.phase == "KnockedDown"
				or (
					activeProtein.subPhase ~= "SpitTake"
					and (hitResult.triggeredStun or hitResult.triggeredPartBreakStagger)
				)
			then
				BossGymComedyRules.cancelProtein(activeProtein)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				comedyCancelledReason = "Interrupted"
				comedyCancelledPattern = "G01"
				comedyCancelledInstanceId = activeProtein.instanceId
				comedyCancelledLiquidStage = activeProtein.liquidStage
			elseif
				activeProtein.subPhase == "Drinking"
				and hitResult.grantHitRewards
				and hitResult.appliedHpDamage > 0
			then
				local nextProtein, interruptedNow =
					BossGymComedyRules.applyProteinDamage(activeProtein, hitResult.appliedHpDamage, comedyCfg)
				nextFloor.activeComedy = nextProtein
				if interruptedNow then
					comedyProteinInterrupted = true
					comedyProteinInstanceId = nextProtein.instanceId
					comedyProteinLiquidStage = nextProtein.liquidStage
				end
			end
		elseif activeComedy.patternId == "G04" then
			local activeKb = activeComedy :: BossGymComedyRules.KettlebellState
			if hitResult.bossKilled then
				BossGymComedyRules.cancelKettlebell(activeKb)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				comedyCancelledReason = "BossDead"
				comedyCancelledPattern = "G04"
				comedyCancelledInstanceId = activeKb.instanceId
			elseif hitResult.brokenPartId == "Tail" then
				local _, cancelledNow = BossGymComedyRules.onKettlebellBossTailBroken(activeKb)
				if cancelledNow then
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					comedyCancelledReason = "TailBroken"
					comedyCancelledPattern = "G04"
					comedyCancelledInstanceId = activeKb.instanceId
				end
			elseif
				hitResult.state.phase == "KnockedDown"
				or (
					activeKb.subPhase ~= "ToppleFall"
					and (hitResult.triggeredStun or hitResult.triggeredPartBreakStagger)
				)
			then
				BossGymComedyRules.cancelKettlebell(activeKb)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				comedyCancelledReason = "Interrupted"
				comedyCancelledPattern = "G04"
				comedyCancelledInstanceId = activeKb.instanceId
			elseif
				(activeKb.subPhase == "SlipRecoil" or activeKb.subPhase == "OffBalance")
				and hitResult.grantHitRewards
				and hitResult.appliedHpDamage > 0
			then
				local nextKb, toppledNow =
					BossGymComedyRules.applyKettlebellCounterDamage(activeKb, hitResult.appliedHpDamage, comedyCfg)
				nextFloor.activeComedy = nextKb
				if toppledNow then
					comedyKettlebellToppled = true
					comedyKettlebellInstanceId = nextKb.instanceId
				end
			end
		elseif activeComedy.patternId == "G06" then
			local activeTm = activeComedy :: BossGymComedyRules.TreadmillState
			if hitResult.bossKilled then
				BossGymComedyRules.cancelTreadmill(activeTm)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				comedyCancelledReason = "BossDead"
				comedyCancelledPattern = "G06"
				comedyCancelledInstanceId = activeTm.instanceId
			elseif hitResult.brokenPartId == "Tail" then
				local _, cancelledNow = BossGymComedyRules.onTreadmillBossTailBroken(activeTm)
				if cancelledNow then
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					comedyCancelledReason = "TailBroken"
					comedyCancelledPattern = "G06"
					comedyCancelledInstanceId = activeTm.instanceId
				end
			elseif
				hitResult.state.phase == "KnockedDown"
				or (
					activeTm.subPhase ~= "WallCrashFall"
					and (hitResult.triggeredStun or hitResult.triggeredPartBreakStagger)
				)
			then
				BossGymComedyRules.cancelTreadmill(activeTm)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				comedyCancelledReason = "Interrupted"
				comedyCancelledPattern = "G06"
				comedyCancelledInstanceId = activeTm.instanceId
			end
		elseif activeComedy.patternId == "G05" then
			local activePushUp = activeComedy :: BossGymComedyRules.PushUpState
			if hitResult.bossKilled then
				BossGymComedyRules.cancelPushUp(activePushUp)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				comedyCancelledReason = "BossDead"
				comedyCancelledPattern = "G05"
				comedyCancelledInstanceId = activePushUp.instanceId
			elseif hitResult.brokenPartId == "Tail" then
				local _, cancelledNow = BossGymComedyRules.onPushUpBossTailBroken(activePushUp)
				if cancelledNow then
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					comedyCancelledReason = "TailBroken"
					comedyCancelledPattern = "G05"
					comedyCancelledInstanceId = activePushUp.instanceId
				end
			elseif
				hitResult.state.phase == "KnockedDown"
				or (
					activePushUp.subPhase ~= "CrushCollapse"
					and (hitResult.triggeredStun or hitResult.triggeredPartBreakStagger)
				)
			then
				BossGymComedyRules.cancelPushUp(activePushUp)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				comedyCancelledReason = "Interrupted"
				comedyCancelledPattern = "G05"
				comedyCancelledInstanceId = activePushUp.instanceId
			elseif
				activePushUp.subPhase == "PushUpMadness"
				and hitResult.grantHitRewards
				and hitResult.appliedHpDamage > 0
			then
				local nextPushUp, plateIncreased, crushedNow =
					BossGymComedyRules.applyPushUpBackDamage(activePushUp, hitResult.appliedHpDamage, comedyCfg)
				nextFloor.activeComedy = nextPushUp
				if plateIncreased or crushedNow then
					comedyPushUpPlateIncreased = plateIncreased
					comedyPushUpCrushed = crushedNow
					comedyPushUpInstanceId = nextPushUp.instanceId
					comedyPushUpBackPlates = nextPushUp.backPlates
				end
			end
		elseif activeComedy.patternId == "G07" then
			local activeCd = activeComedy :: BossGymComedyRules.CheatDayState
			if hitResult.bossKilled then
				BossGymComedyRules.cancelCheatDay(activeCd)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				comedyCancelledReason = "BossDead"
				comedyCancelledPattern = "G07"
				comedyCancelledInstanceId = activeCd.instanceId
			elseif hitResult.brokenPartId == "Tail" then
				local _, cancelledNow = BossGymComedyRules.onCheatDayBossTailBroken(activeCd)
				if cancelledNow then
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					comedyCancelledReason = "TailBroken"
					comedyCancelledPattern = "G07"
					comedyCancelledInstanceId = activeCd.instanceId
				end
			elseif
				hitResult.state.phase == "KnockedDown"
				or hitResult.triggeredStun
				or hitResult.triggeredPartBreakStagger
			then
				BossGymComedyRules.cancelCheatDay(activeCd)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				comedyCancelledReason = "Interrupted"
				comedyCancelledPattern = "G07"
				comedyCancelledInstanceId = activeCd.instanceId
			end
		elseif activeComedy.patternId == "G08" then
			local activeFlex = activeComedy :: BossGymComedyRules.FlexBattleState
			if hitResult.bossKilled then
				BossGymComedyRules.cancelFlexBattle(activeFlex)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				comedyCancelledReason = "BossDead"
				comedyCancelledPattern = "G08"
				comedyCancelledInstanceId = activeFlex.instanceId
			elseif hitResult.brokenPartId == "Tail" then
				local _, cancelledNow = BossGymComedyRules.onFlexBattleBossTailBroken(activeFlex)
				if cancelledNow then
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					comedyCancelledReason = "TailBroken"
					comedyCancelledPattern = "G08"
					comedyCancelledInstanceId = activeFlex.instanceId
				end
			elseif
				hitResult.state.phase == "KnockedDown"
				or hitResult.triggeredStun
				or hitResult.triggeredPartBreakStagger
			then
				BossGymComedyRules.cancelFlexBattle(activeFlex)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				comedyCancelledReason = "Interrupted"
				comedyCancelledPattern = "G08"
				comedyCancelledInstanceId = activeFlex.instanceId
			elseif hitResult.grantHitRewards and hitResult.appliedHpDamage > 0 then
				local nextFlex, flexOutcome = BossGymComedyRules.onFlexBattleBossHit(activeFlex, cmd.userId, comedyCfg)
				nextFloor.activeComedy = nextFlex
				if flexOutcome == "EarlyLockedOut" or flexOutcome == "PlayerRoundWon" then
					comedyFlexBattleHit = {
						outcome = flexOutcome,
						instanceId = nextFlex.instanceId,
						roundIndex = nextFlex.roundIndex,
						playerWins = nextFlex.playerWins,
						bossWins = nextFlex.bossWins,
						userId = cmd.userId,
						podiumX = nextFlex.podiumX,
						podiumZ = nextFlex.podiumZ,
					}
				end
			end
		end
	end
	if
		hitResult.bossKilled
		or hitResult.triggeredStun
		or hitResult.triggeredKnockdown
		or hitResult.triggeredPartBreakStagger
		or hitResult.triggeredFlinch
	then
		nextFloor.activeComboCode = nil
		nextFloor.activeComboSteps = nil
		nextFloor.activeComboRecoverySec = nil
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
		nextFloor.comedyRepeatClear = nil
		nextFloor.activeComedy = nil
		nextFloor.proteinBuff = nil
		nextFloor.cheatDayBuffs = {}
		nextFloor.habitMemoryByUserId = {}
		resetCastOutcomeTracking(nextFloor)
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
		comedyCancelledReason = comedyCancelledReason,
		comedyCancelledPattern = comedyCancelledPattern,
		comedyCancelledInstanceId = comedyCancelledInstanceId,
		comedyCancelledPlatePairs = comedyCancelledPlatePairs,
		comedyCancelledLiquidStage = comedyCancelledLiquidStage,
		comedySquatToppled = comedySquatToppled,
		comedySquatInstanceId = comedySquatInstanceId,
		comedySquatPlatePairs = comedySquatPlatePairs,
		comedyProteinInterrupted = comedyProteinInterrupted,
		comedyProteinInstanceId = comedyProteinInstanceId,
		comedyProteinLiquidStage = comedyProteinLiquidStage,
		comedyKettlebellToppled = comedyKettlebellToppled,
		comedyKettlebellInstanceId = comedyKettlebellInstanceId,
		comedyPushUpPlateIncreased = comedyPushUpPlateIncreased,
		comedyPushUpCrushed = comedyPushUpCrushed,
		comedyPushUpInstanceId = comedyPushUpInstanceId,
		comedyPushUpBackPlates = comedyPushUpBackPlates,
		comedyFlexBattleHit = comedyFlexBattleHit,
	}
end

function DungeonRuntimeDomain.applyComedyMirrorHit(
	world: DungeonWorldState,
	data: DungeonTableLoader.LoadedDungeonData,
	userId: number,
	damage: number,
	_now: number
): ComedyMirrorHitOutcome
	local function rejected(reason: string): ComedyMirrorHitOutcome
		return {
			accepted = false,
			reason = reason,
			nextWorld = world,
			shatteredNow = false,
			instanceId = 0,
			mirrorHp = 0,
			mirrorMaxHp = 0,
			mirrorX = 0,
			mirrorZ = 0,
			mirrorScale = 1.4,
		}
	end
	if type(damage) ~= "number" or damage ~= damage or damage <= 0 or damage == math.huge then
		return rejected("InvalidDamage")
	end
	local ownerId, runtime = memberRuntime(world, userId)
	if ownerId == nil or runtime == nil then
		return rejected("NotInDungeon")
	end
	if data.floorsByNumber[runtime.floor] == nil then
		return rejected("NotInDungeon")
	end
	if runtime.bossCleared or runtime.boss.phase == "Dead" then
		return rejected("BossDead")
	end
	if runtime.downedPlayers ~= nil and runtime.downedPlayers[userId] ~= nil then
		return rejected("PlayerDowned")
	end
	if runtime.session.bossZonePlayers[userId] ~= true and runtime.session.encounterParticipants[userId] ~= true then
		return rejected("NotBossParticipant")
	end
	local activeComedy = runtime.activeComedy
	if
		activeComedy == nil
		or activeComedy.patternId ~= "G02"
		or activeComedy.resolved
		or activeComedy.subPhase == "ShockFreeze"
	then
		return rejected("NoActiveMirror")
	end
	local activeMirror = activeComedy :: BossGymComedyRules.MirrorState
	local nextMirror, shatteredNow = BossGymComedyRules.damageMirror(activeMirror, damage)
	if nextMirror.mirrorHp == activeMirror.mirrorHp and not shatteredNow then
		return rejected("MirrorNotDamageable")
	end
	local nextWorld = copyWorld(world)
	local nextFloor = nextWorld.floors[ownerId]
	nextFloor.activeComedy = nextMirror
	return {
		accepted = true,
		reason = nil,
		nextWorld = nextWorld,
		shatteredNow = shatteredNow,
		instanceId = nextMirror.instanceId,
		mirrorHp = nextMirror.mirrorHp,
		mirrorMaxHp = nextMirror.mirrorMaxHp,
		mirrorX = nextMirror.mirrorX,
		mirrorZ = nextMirror.mirrorZ,
		mirrorScale = nextMirror.mirrorScale,
	}
end

function DungeonRuntimeDomain.applyComedyTreadmillHit(
	world: DungeonWorldState,
	data: DungeonTableLoader.LoadedDungeonData,
	userId: number,
	_now: number
): ComedyTreadmillHitOutcome
	local function rejected(reason: string): ComedyTreadmillHitOutcome
		return {
			accepted = false,
			reason = reason,
			nextWorld = world,
			tierIncreased = false,
			reachedOverdrive999 = false,
			instanceId = 0,
			speedTier = 1,
			speedValue = 10,
			buttonHitCount = 0,
			treadmillX = 0,
			treadmillZ = 0,
			treadmillScale = 2.0,
			consoleX = 0,
			consoleZ = 0,
		}
	end
	local ownerId, runtime = memberRuntime(world, userId)
	if ownerId == nil or runtime == nil then
		return rejected("NotInDungeon")
	end
	if data.floorsByNumber[runtime.floor] == nil then
		return rejected("NotInDungeon")
	end
	if runtime.bossCleared or runtime.boss.phase == "Dead" then
		return rejected("BossDead")
	end
	if runtime.downedPlayers ~= nil and runtime.downedPlayers[userId] ~= nil then
		return rejected("PlayerDowned")
	end
	if runtime.session.bossZonePlayers[userId] ~= true and runtime.session.encounterParticipants[userId] ~= true then
		return rejected("NotBossParticipant")
	end
	local activeComedy = runtime.activeComedy
	if
		activeComedy == nil
		or activeComedy.patternId ~= "G06"
		or activeComedy.resolved
		or activeComedy.subPhase ~= "RunningOnBelt"
	then
		return rejected("NoActiveTreadmill")
	end
	local activeTm = activeComedy :: BossGymComedyRules.TreadmillState
	local comedyCfg = data.bossGymComedyConfig or BossGymComedyRules.getDefaultConfig()
	local nextTm, tierIncreased, reachedOverdrive999 = BossGymComedyRules.hitTreadmillSpeedButton(activeTm, comedyCfg)
	if not tierIncreased then
		return rejected("ButtonOnCooldown")
	end
	local nextWorld = copyWorld(world)
	local nextFloor = nextWorld.floors[ownerId]
	nextFloor.activeComedy = nextTm
	return {
		accepted = true,
		reason = nil,
		nextWorld = nextWorld,
		tierIncreased = true,
		reachedOverdrive999 = reachedOverdrive999,
		instanceId = nextTm.instanceId,
		speedTier = nextTm.speedTier,
		speedValue = nextTm.speedValue,
		buttonHitCount = nextTm.buttonHitCount,
		treadmillX = nextTm.treadmillX,
		treadmillZ = nextTm.treadmillZ,
		treadmillScale = nextTm.treadmillScale,
		consoleX = nextTm.consoleX,
		consoleZ = nextTm.consoleZ,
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
	rng: () -> number,
	comedyContext: ComedyStepContext?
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
		nextFloor.bossEncounterElapsedSec = 0
		nextFloor.comedyScheduler = BossGymComedyRules.resetScheduler(bossMonsterId)
		nextFloor.comedyRepeatClear = nil
		nextFloor.activeComedy = nil
		nextFloor.activeComboCode = nil
		nextFloor.activeComboSteps = nil
		nextFloor.activeComboRecoverySec = nil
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
				nextFloor.comedyRepeatClear = isRepeatParty(
					nextFloor.floor,
					sortedUserIds(session.encounterParticipants),
					nextFloor.comedyClearsByUser
				)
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
		if
			not introFrozen
			and not runtime.bossCleared
			and type(dt) == "number"
			and dt == dt
			and dt > 0
			and dt < math.huge
		then
			nextFloor.bossEncounterElapsedSec = (nextFloor.bossEncounterElapsedSec or 0) + dt
		end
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
		-- Mid-combo target loss: cancel remaining combo steps and never snap a locked strike onto a new target.
		if
			nextFloor.bossPatternTargetUserId ~= nil
			and #candidates > 0
			and not isAliveAggroCandidate(aggroCandidates, nextFloor.bossPatternTargetUserId)
		then
			if boss.phase == "Telegraph" and not boss.facingLocked then
				if BossAggroRules.resolveTargetLossOutcome(false) == "CancelAndRecast" then
					local wasCombo = nextFloor.activeComboCode ~= nil
					boss = copyBoss(boss)
					boss.phase = "Idle"
					boss.phaseElapsed = 0
					boss.statusDuration = 0
					boss.activePattern = nil
					boss.facingLocked = false
					boss.movedDistInPattern = 0
					nextFloor.bossPatternTargetUserId = nil
					nextFloor.activeComboCode = nil
					nextFloor.activeComboSteps = nil
					nextFloor.activeComboRecoverySec = nil
					table.insert(events, {
						floor = floorNumber,
						kind = "PatternCancelled",
						castId = nextFloor.bossCastSeq,
						resetSeq = nextFloor.bossResetSeq,
						comboCancelReason = if wasCombo then "TargetLost" else nil,
					})
				end
			elseif nextFloor.activeComboCode ~= nil then
				-- Current step is already locked/active: clear remaining combo tracking so no follow-up snaps to another player.
				nextFloor.activeComboCode = nil
				nextFloor.activeComboSteps = nil
				nextFloor.activeComboRecoverySec = nil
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
				if candidate.patternCode == "N06" and comedyContext ~= nil then
					local mults = DungeonRuntimeDomain.resolveBossCastPlanMultipliers(data.monstersById[bossMonsterId])
					local safeRadius = comedyContext.safeArenaRadius or comedyContext.arenaRadius
					local dirX = 0
					local dirZ = 1
					if comedyContext.aimTargetX ~= nil and comedyContext.aimTargetZ ~= nil then
						local dx = comedyContext.aimTargetX - comedyContext.bossX
						local dz = comedyContext.aimTargetZ - comedyContext.bossZ
						local len = math.sqrt(dx * dx + dz * dz)
						if len > 1e-4 then
							dirX = dx / len
							dirZ = dz / len
						end
					end
					local widthCheck = DungeonRuntimeDomain.resolveSafeN06ChargeWidth(
						DungeonRuntimeDomain.N06_BASE_WIDTH * mults.chargeWidthMult,
						safeRadius,
						comedyContext.arenaCenterX,
						comedyContext.arenaCenterZ,
						comedyContext.bossX,
						comedyContext.bossZ,
						dirX,
						dirZ,
						DungeonRuntimeDomain.N06_BASE_DIST,
						comedyContext.activeGroundHazards
					)
					if not widthCheck.viable then
						return false
					end
				end
				return validatePatternCandidate(candidate)
			end,
			weightMultiplier = function(candidate: BossCombatFSM.BossPatternConfig): number
				local mult = BossNeutralHabitRules.computeWeightMultiplier(bossMonsterId, candidate.patternCode, {
					distance = evalDist,
					targetBehindBoss = false,
					lastPatternCode = nextFloor.lastPatternCode,
					tailBroken = brokenParts.Tail == true,
					isEnraged = boss.isEnraged,
				})
				if mainTargetId ~= nil and nextFloor.habitMemoryByUserId ~= nil then
					local rawMemory = nextFloor.habitMemoryByUserId[mainTargetId]
					if rawMemory ~= nil then
						local decayed = BossNeutralHabitRules.decayBehaviorMemory(rawMemory, now)
						mult *= BossNeutralHabitRules.computeAdaptiveWeightMultiplier(
							bossMonsterId,
							candidate.patternCode,
							decayed,
							brokenParts.Tail == true
						)
					end
				end
				-- Pilot enrage evolution (B2 Fox): increase backstep-counter (N08) preference on next safe exchange.
				if bossMonsterId == 102 and boss.isEnraged == true and candidate.patternCode == "N08" then
					mult *= DungeonRuntimeDomain.B2_ENRAGE_BACKSTEP_WEIGHT_MULT
				end
				return mult
			end,
		}
	end

	local POST_PATTERN_IDLE_SEC = 0.80
	local comedyCfg = comedyConfigFrom(data)

	local function trySelectOrApproach(allowEnterApproach: boolean)
		if
			introFrozen
			or not session.bossEncounterActive
			or boss.phase ~= "Idle"
			or mainTargetId == nil
			or nextFloor.activeComedy ~= nil
			or (nextFloor.proteinBuff ~= nil and nextFloor.proteinBuff.phase == "Exhausted")
		then
			return
		end
		local hpRatio = if boss.maxHp > 0 then boss.hp / boss.maxHp else 1
		local distToMain = distanceOfAggro(aggroCandidates, mainTargetId)
		-- Hold the recovery position. Evaluate attacks before committing to locomotion.
		if nextFloor.nextPatternAllowedAt ~= nil and now < (nextFloor.nextPatternAllowedAt :: number) then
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
		local p044BlockedAfterN20 = readySlot ~= nil
			and readySlot.patternCode == "P044_Hyper"
			and nextFloor.lastPatternCode == "N20"
		if readySlot ~= nil and not p044BlockedAfterN20 and (readySlot.triggerOnStart ~= true or entrySettled) then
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
				resetCastOutcomeTracking(nextFloor)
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
				resetCastOutcomeTracking(nextFloor)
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

		-- Priority 2: Gym-comedy patterns from the floor BossComedyPool,
		-- strictly AFTER signature budget & B15 P035.
		if comedyContext ~= nil and nextFloor.activeComedy == nil then
			local scheduler = ensureComedyScheduler(nextFloor, bossMonsterId)
			local roll = if comedyContext.candidateRoll ~= nil
				then comedyContext.candidateRoll
				elseif type(rng) == "function" then rng()
				else nil
			local comedyId = BossGymComedyRules.trySelectComedy(scheduler, {
				now = now,
				elapsedSec = nextFloor.bossEncounterElapsedSec or 0,
				hpRatio = hpRatio,
				bossPhase = boss.phase,
				introFrozen = introFrozen,
				hasActiveComedy = false,
				hasReadySignatureSlot = readySlot ~= nil,
				b15ClimaxConsumed = isB15ClimaxConsumed(budget, bossMonsterId),
				candidateRoll = roll,
				pool = if runtime.isTutorial == true then nil else floorCfg.bossComedyPool,
				isTutorial = runtime.isTutorial == true,
				repeatClear = nextFloor.comedyRepeatClear == true,
			}, comedyCfg)
			if comedyId == "G02" then
				local placement = BossGymComedyRules.resolveMirrorPlacement({
					arenaCenterX = comedyContext.arenaCenterX,
					arenaCenterZ = comedyContext.arenaCenterZ,
					arenaRadius = comedyContext.arenaRadius,
					bossX = comedyContext.bossX,
					bossZ = comedyContext.bossZ,
					bossScale = comedyContext.bossScale or floorCfg.bossScale,
					doorways = comedyContext.doorways,
					forbiddenCircles = comedyContext.forbiddenCircles,
					baseAngleRad = comedyContext.baseAngleRad,
				})
				if placement ~= nil then
					local instanceId = (nextFloor.comedySeq or 0) + 1
					nextFloor.comedySeq = instanceId
					local mirrorMaxHp = BossGymComedyRules.computeMirrorMaxHp(boss.maxHp, comedyCfg)
					local mirrorState = BossGymComedyRules.createMirrorState(
						instanceId,
						placement,
						mirrorMaxHp,
						brokenParts.Tail == true,
						now,
						comedyCfg
					)
					nextFloor.comedyScheduler = BossGymComedyRules.markComedyStarted(scheduler, "G02")
					nextFloor.activeComedy = mirrorState
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyMirrorSpawned",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = instanceId,
						mirrorX = mirrorState.mirrorX,
						mirrorZ = mirrorState.mirrorZ,
						mirrorScale = mirrorState.mirrorScale,
						showTailHint = mirrorState.showTailHint,
					})
					return
				end
			elseif comedyId == "G03" then
				local placement = BossGymComedyRules.resolveBarbellPlacement({
					arenaCenterX = comedyContext.arenaCenterX,
					arenaCenterZ = comedyContext.arenaCenterZ,
					arenaRadius = comedyContext.arenaRadius,
					bossX = comedyContext.bossX,
					bossZ = comedyContext.bossZ,
					bossScale = comedyContext.bossScale or floorCfg.bossScale,
					monsterId = bossMonsterId,
					doorways = comedyContext.doorways,
					forbiddenCircles = comedyContext.forbiddenCircles,
					baseAngleRad = comedyContext.baseAngleRad,
				})
				if placement ~= nil then
					local instanceId = (nextFloor.comedySeq or 0) + 1
					nextFloor.comedySeq = instanceId
					local baseKdThreshold = if boss.knockdownThreshold > 0 then boss.knockdownThreshold else 100
					local squatState =
						BossGymComedyRules.createSquatState(instanceId, placement, baseKdThreshold, now, comedyCfg)
					nextFloor.comedyScheduler = BossGymComedyRules.markComedyStarted(scheduler, "G03")
					nextFloor.activeComedy = squatState
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedySquatSpawned",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = instanceId,
						barbellX = squatState.barbellX,
						barbellZ = squatState.barbellZ,
						barAxisX = squatState.barAxisX,
						barAxisZ = squatState.barAxisZ,
						barbellScale = squatState.barbellScale,
						totalReps = squatState.totalReps,
						platePairs = squatState.platePairs,
					})
					return
				end
			elseif comedyId == "G01" then
				local placement = BossGymComedyRules.resolveShakerPlacement({
					arenaCenterX = comedyContext.arenaCenterX,
					arenaCenterZ = comedyContext.arenaCenterZ,
					arenaRadius = comedyContext.arenaRadius,
					bossX = comedyContext.bossX,
					bossZ = comedyContext.bossZ,
					bossScale = comedyContext.bossScale or floorCfg.bossScale,
					monsterId = bossMonsterId,
					doorways = comedyContext.doorways,
					forbiddenCircles = comedyContext.forbiddenCircles,
					baseAngleRad = comedyContext.baseAngleRad,
				})
				if placement ~= nil then
					local instanceId = (nextFloor.comedySeq or 0) + 1
					nextFloor.comedySeq = instanceId
					local proteinState =
						BossGymComedyRules.createProteinState(instanceId, placement, boss.maxHp, now, comedyCfg)
					nextFloor.comedyScheduler = BossGymComedyRules.markComedyStarted(scheduler, "G01")
					nextFloor.activeComedy = proteinState
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyProteinSpawned",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = instanceId,
						shakerX = proteinState.shakerX,
						shakerZ = proteinState.shakerZ,
						shakerScale = proteinState.shakerScale,
						liquidStage = proteinState.liquidStage,
						interruptThreshold = proteinState.interruptThreshold,
					})
					return
				end
			elseif comedyId == "G04" then
				local placement = BossGymComedyRules.resolveKettlebellPlacement({
					arenaCenterX = comedyContext.arenaCenterX,
					arenaCenterZ = comedyContext.arenaCenterZ,
					arenaRadius = comedyContext.arenaRadius,
					bossX = comedyContext.bossX,
					bossZ = comedyContext.bossZ,
					bossScale = comedyContext.bossScale or floorCfg.bossScale,
					monsterId = bossMonsterId,
					doorways = comedyContext.doorways,
					forbiddenCircles = comedyContext.forbiddenCircles,
					baseAngleRad = comedyContext.baseAngleRad,
				})
				if placement ~= nil then
					local instanceId = (nextFloor.comedySeq or 0) + 1
					nextFloor.comedySeq = instanceId
					local kbState = BossGymComedyRules.createKettlebellState(
						instanceId,
						placement,
						comedyContext.arenaCenterX,
						comedyContext.arenaCenterZ,
						comedyContext.arenaRadius,
						bossMonsterId,
						boss.maxHp,
						now,
						comedyCfg
					)
					nextFloor.comedyScheduler = BossGymComedyRules.markComedyStarted(scheduler, "G04")
					nextFloor.activeComedy = kbState
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyKettlebellSpawned",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = instanceId,
						kettlebellX = kbState.kettlebellX,
						kettlebellZ = kbState.kettlebellZ,
						kettlebellScale = kbState.kettlebellScale,
						totalSwings = kbState.totalSwings,
						counterThreshold = kbState.counterThreshold,
					})
					return
				end
			elseif comedyId == "G06" then
				local placement = BossGymComedyRules.resolveTreadmillPlacement({
					arenaCenterX = comedyContext.arenaCenterX,
					arenaCenterZ = comedyContext.arenaCenterZ,
					arenaRadius = comedyContext.arenaRadius,
					bossX = comedyContext.bossX,
					bossZ = comedyContext.bossZ,
					bossScale = comedyContext.bossScale or floorCfg.bossScale,
					monsterId = bossMonsterId,
					doorways = comedyContext.doorways,
					forbiddenCircles = comedyContext.forbiddenCircles,
					baseAngleRad = comedyContext.baseAngleRad,
				})
				if placement ~= nil then
					local instanceId = (nextFloor.comedySeq or 0) + 1
					nextFloor.comedySeq = instanceId
					local tmState =
						BossGymComedyRules.createTreadmillState(instanceId, placement, bossMonsterId, now, comedyCfg)
					nextFloor.comedyScheduler = BossGymComedyRules.markComedyStarted(scheduler, "G06")
					nextFloor.activeComedy = tmState
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyTreadmillSpawned",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = instanceId,
						treadmillX = tmState.treadmillX,
						treadmillZ = tmState.treadmillZ,
						treadmillScale = tmState.treadmillScale,
						bossDeckX = tmState.bossDeckX,
						bossDeckZ = tmState.bossDeckZ,
						consoleX = tmState.consoleX,
						consoleZ = tmState.consoleZ,
						speedTier = tmState.speedTier,
						speedValue = tmState.speedValue,
					})
					return
				end
			elseif comedyId == "G05" then
				local placement = BossGymComedyRules.resolvePushUpPlacement({
					arenaCenterX = comedyContext.arenaCenterX,
					arenaCenterZ = comedyContext.arenaCenterZ,
					arenaRadius = comedyContext.arenaRadius,
					bossX = comedyContext.bossX,
					bossZ = comedyContext.bossZ,
					bossScale = comedyContext.bossScale or floorCfg.bossScale,
					monsterId = bossMonsterId,
					doorways = comedyContext.doorways,
					forbiddenCircles = comedyContext.forbiddenCircles,
					baseAngleRad = comedyContext.baseAngleRad,
				})
				if placement ~= nil then
					local instanceId = (nextFloor.comedySeq or 0) + 1
					nextFloor.comedySeq = instanceId
					local refDps = boss.maxHp / math.max(1, comedyCfg.g01TargetClearSec)
					local pushUpState = BossGymComedyRules.createPushUpState(
						instanceId,
						placement,
						bossMonsterId,
						refDps,
						now,
						comedyCfg
					)
					nextFloor.comedyScheduler = BossGymComedyRules.markComedyStarted(scheduler, "G05")
					nextFloor.activeComedy = pushUpState
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyPushUpSpawned",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = instanceId,
						matX = pushUpState.matX,
						matZ = pushUpState.matZ,
						matScale = pushUpState.matScale,
						faceX = pushUpState.faceX,
						faceZ = pushUpState.faceZ,
						totalReps = pushUpState.totalReps,
					})
					return
				end
			elseif comedyId == "G07" then
				local placement = BossGymComedyRules.resolveCheatDayPlacement({
					arenaCenterX = comedyContext.arenaCenterX,
					arenaCenterZ = comedyContext.arenaCenterZ,
					arenaRadius = comedyContext.arenaRadius,
					bossX = comedyContext.bossX,
					bossZ = comedyContext.bossZ,
					doorways = comedyContext.doorways,
					forbiddenCircles = comedyContext.forbiddenCircles,
					baseAngleRad = comedyContext.baseAngleRad,
				}, comedyCfg)
				if placement ~= nil then
					local instanceId = (nextFloor.comedySeq or 0) + 1
					nextFloor.comedySeq = instanceId
					local cdState =
						BossGymComedyRules.createCheatDayState(instanceId, placement, bossMonsterId, now, comedyCfg)
					nextFloor.comedyScheduler = BossGymComedyRules.markComedyStarted(scheduler, "G07")
					nextFloor.activeComedy = cdState
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyCheatDaySpawned",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = instanceId,
						foodScale = cdState.foodScale,
						pickupRadius = cdState.pickupRadius,
						cheatDayFoods = cdState.foods,
					})
					return
				end
			elseif comedyId == "G08" then
				local placement = BossGymComedyRules.resolveFlexBattlePlacement({
					arenaCenterX = comedyContext.arenaCenterX,
					arenaCenterZ = comedyContext.arenaCenterZ,
					arenaRadius = comedyContext.arenaRadius,
					bossX = comedyContext.bossX,
					bossZ = comedyContext.bossZ,
					monsterId = bossMonsterId,
					doorways = comedyContext.doorways,
					forbiddenCircles = comedyContext.forbiddenCircles,
					baseAngleRad = comedyContext.baseAngleRad,
				}, comedyCfg)
				if placement ~= nil then
					local instanceId = (nextFloor.comedySeq or 0) + 1
					nextFloor.comedySeq = instanceId
					local flexState =
						BossGymComedyRules.createFlexBattleState(instanceId, placement, bossMonsterId, now, comedyCfg)
					nextFloor.comedyScheduler = BossGymComedyRules.markComedyStarted(scheduler, "G08")
					nextFloor.activeComedy = flexState
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyFlexBattleSpawned",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = instanceId,
						podiumX = flexState.podiumX,
						podiumZ = flexState.podiumZ,
						facingYawRad = flexState.facingYawRad,
						podiumScale = flexState.podiumScale,
						deckTopY = flexState.deckTopY,
						outerRingRadius = flexState.outerRingRadius,
						innerRingRadius = flexState.innerRingRadius,
					})
					return
				end
			end
		end

		-- Priority 3A: Neutral combos N11..N20 — never consumes HP signature slots
		-- and only runs when no signature slot or comedy gimmick is pending at this safe exchange boundary.
		-- B7 Bull (N18) and B15 Pomeranian (N20) unlock on enrage at the next safe exchange.
		local bossMonster = data.monstersById[bossMonsterId]
		if
			bossMonster ~= nil
			and bossMonster.maxComboCount >= 2
			and DungeonRuntimeDomain.isPilotComboUnlocked(bossMonsterId, boss.isEnraged)
		then
			local availableCodes: { [string]: boolean } = {}
			local cooldownReadyByCode: { [string]: boolean } = {}
			local patternByCode: { [string]: BossCombatFSM.BossPatternConfig } = {}
			local comboSelectCtx = buildSelectContext(hpRatio, false, distToMain)
			for _, candidate in patterns do
				if BossNeutralHabitRules.isNeutralCode(candidate.patternCode) then
					patternByCode[candidate.patternCode] = candidate
					local cdUntil = nextFloor.patternCooldownUntil[candidate.id]
					local cdReady = cdUntil == nil or now >= cdUntil
					cooldownReadyByCode[candidate.patternCode] = cdReady
					local valid = true
					if comboSelectCtx.validateCandidate ~= nil then
						valid = comboSelectCtx.validateCandidate(candidate)
					end
					if valid then
						availableCodes[candidate.patternCode] = true
					end
				end
			end
			local effectiveComboChance = bossMonster.comboContinueChance
			if bossMonsterId == 102 and boss.isEnraged == true then
				effectiveComboChance =
					math.min(0.90, effectiveComboChance * DungeonRuntimeDomain.B2_ENRAGE_N17_CHANCE_MULT)
			end
			if
				(bossMonsterId == 102 or bossMonsterId == 107 or bossMonsterId == 110 or bossMonsterId == 115)
				and mainTargetId ~= nil
				and nextFloor.habitMemoryByUserId ~= nil
			then
				local rawMemory = nextFloor.habitMemoryByUserId[mainTargetId]
				if rawMemory ~= nil then
					local decayed = BossNeutralHabitRules.decayBehaviorMemory(rawMemory, now)
					local adaptiveCode = if bossMonsterId == 102
						then "N08"
						elseif bossMonsterId == 107 then "N18"
						elseif bossMonsterId == 115 then "N20"
						else "N06"
					local adaptiveMult = BossNeutralHabitRules.computeAdaptiveWeightMultiplier(
						bossMonsterId,
						adaptiveCode,
						decayed,
						brokenParts.Tail == true
					)
					effectiveComboChance = math.min(0.90, effectiveComboChance * adaptiveMult)
				end
			end
			local comboPlan = BossNeutralComboRules.selectPilotCombo({
				isEnraged = boss.isEnraged,
				monsterId = bossMonsterId,
				distance = distToMain,
				tailBroken = brokenParts.Tail == true,
				lastPatternCode = nextFloor.lastPatternCode,
				minComboCount = bossMonster.minComboCount,
				maxComboCount = bossMonster.maxComboCount,
				comboContinueChance = effectiveComboChance,
				comboRecoverySec = bossMonster.comboRecoverySec,
				availableCodes = availableCodes,
				cooldownReadyByCode = cooldownReadyByCode,
				arenaHasSpace = true,
				bossCanAct = true,
				targetPresent = mainTargetId ~= nil,
				inExhaustedOrRecovery = false,
				atSafeExchangeBoundary = true,
				pendingSignature = readySlot ~= nil or (budget ~= nil and budget.pendingSlot ~= nil),
				pendingComedyGimmick = false,
			}, rng)
			if comboPlan ~= nil and comboPlan.comboCode ~= nil and #comboPlan.steps >= 2 then
				local comboCode = comboPlan.comboCode
				local firstStepPattern = patternByCode[comboPlan.steps[1]]
				if firstStepPattern ~= nil then
					local rule = resolvePatternTargetRule(firstStepPattern)
					local nextAggro, patternTargetId =
						BossAggroRules.selectPatternTarget(nextFloor.aggro, rule, aggroCandidates, rng)
					nextFloor.aggro = nextAggro
					nextFloor.threatByUserId = nextAggro.threatByUserId
					local chosenTarget = patternTargetId or mainTargetId
					local comboPattern = table.clone(firstStepPattern)
					comboPattern.patternCode = comboCode
					comboPattern.patternCategory = "Combo"
					local landing = patternByCode["N07"]
					if comboPlan.steps[#comboPlan.steps] == "N07" and landing ~= nil then
						comboPattern.hitboxRange = landing.hitboxRange
					end
					comboPattern.preserveTimingFloors = true
					comboPattern.moveDist = nil
					comboPattern.moveStartSec = nil
					comboPattern.moveEndSec = nil
					comboPattern.moveDist2 = nil
					comboPattern.moveStartSec2 = nil
					comboPattern.moveEndSec2 = nil

					local mults = DungeonRuntimeDomain.resolveBossCastPlanMultipliers(bossMonster)
					local previewPlan = BossMultiStageRules.buildCastPlan(comboCode, {
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq + 1,
						originX = if comedyContext ~= nil then comedyContext.bossX else 0,
						originZ = if comedyContext ~= nil then comedyContext.bossZ else 0,
						dirX = 0,
						dirZ = 1,
						floorY = 0,
						startServerTime = 0,
						baseDamage = bossMonster.baseDamage,
						arenaShape = floorCfg.arenaShape,
						arenaRadius = if comedyContext ~= nil then comedyContext.arenaRadius else 75,
						arenaCenterX = if comedyContext ~= nil then comedyContext.arenaCenterX else 0,
						arenaCenterZ = if comedyContext ~= nil then comedyContext.arenaCenterZ else 0,
						isEnraged = boss.isEnraged,
						brokenParts = brokenParts,
						monsterId = bossMonsterId,
						neutralSpeedMult = mults.neutralSpeedMult,
						patternCastSpeedMult = mults.patternCastSpeedMult,
						chargeWidthMult = mults.chargeWidthMult,
						chargeSpeedMult = mults.chargeSpeedMult,
						recoveryMult = mults.recoveryMult,
						comboSteps = comboPlan.steps,
						leapSlamRadius = comboPattern.hitboxRange,
						comboRecoverySec = bossMonster.comboRecoverySec,
					})
					if previewPlan ~= nil and #previewPlan.stages > 0 then
						local firstStage = previewPlan.stages[1].stage
						local lastStage = previewPlan.stages[#previewPlan.stages].stage
						comboPattern.telegraphSec = firstStage.hitStartServerTime
						comboPattern.hitStartSec = firstStage.hitStartServerTime
						comboPattern.hitEndSec = lastStage.hitEndServerTime
						comboPattern.trackStopSec = firstStage.lockAtServerTime
						comboPattern.recoveryEndSec = previewPlan.recoveryEndServerTime
					end

					boss = BossCombatFSM.startPattern(boss, comboPattern)
					nextFloor.bossPatternTargetUserId = chosenTarget
					nextFloor.bossTargetUserId = chosenTarget
					nextFloor.lastPatternCode = comboCode
					nextFloor.activeComboCode = comboCode
					nextFloor.activeComboSteps = table.clone(comboPlan.steps)
					nextFloor.activeComboRecoverySec = bossMonster.comboRecoverySec
					nextFloor.pendingPostAttackDelaySec = nil
					nextFloor.signatureBudget =
						BossSignatureBudgetRules.markNeutralExchangeStarted(nextFloor.signatureBudget)
					for _, stepCode in comboPlan.steps do
						local stepPat = patternByCode[stepCode]
						if stepPat ~= nil and stepPat.cooldownSec ~= nil and stepPat.cooldownSec > 0 then
							nextFloor.patternCooldownUntil[stepPat.id] = now + stepPat.cooldownSec
						end
					end
					nextFloor.bossCastSeq += 1
					resetCastOutcomeTracking(nextFloor)
					table.insert(
						events,
						withPatternFeel({
							floor = floorNumber,
							kind = "PatternStarted",
							castId = nextFloor.bossCastSeq,
							stageId = 1,
							resetSeq = nextFloor.bossResetSeq,
							patternCode = comboCode,
							targetUserId = chosenTarget,
							mainTargetUserId = mainTargetId,
							patternTargetUserId = chosenTarget,
							comboCode = comboCode,
							comboSteps = table.clone(comboPlan.steps),
							comboRecoverySec = bossMonster.comboRecoverySec,
						}, comboPattern)
					)
					return
				end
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
					local hitStartSec = if tailBroken then 1.31 else 1.20
					local hitEndSec = hitStartSec + 0.42
					local recoverySec = if tailBroken then 3.10 else 2.70
					tunedPattern.telegraphSec = hitStartSec
					tunedPattern.hitStartSec = hitStartSec
					tunedPattern.hitEndSec = hitEndSec
					tunedPattern.recoveryEndSec = math.max(pattern.recoveryEndSec, hitEndSec + recoverySec)
					tunedPattern.trackStopSec = 0.85
					tunedPattern.moveDist = -16
					tunedPattern.moveStartSec = 0
					tunedPattern.moveEndSec = 0.55
					-- Post-backstep pounce movement is owned by lock-time lockedChargeEndX/Z in DungeonRuntimeAdapter.
					tunedPattern.moveDist2 = nil
					tunedPattern.moveStartSec2 = nil
					tunedPattern.moveEndSec2 = nil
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
			resetCastOutcomeTracking(nextFloor)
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

	-- Step post-drink ProteinRage -> Exhausted buff before approach/pattern evaluation.
	if nextFloor.cheatDayBuffs ~= nil then
		if not session.bossEncounterActive or boss.phase == "Dead" then
			nextFloor.cheatDayBuffs = {}
		else
			for uid, buff in nextFloor.cheatDayBuffs do
				local nextBuff = BossGymComedyRules.stepCheatDayBuff(buff, now)
				nextFloor.cheatDayBuffs[uid] = nextBuff
			end
		end
	end
	if nextFloor.proteinBuff ~= nil then
		if not session.bossEncounterActive or boss.phase == "Dead" then
			nextFloor.proteinBuff = nil
			table.insert(events, {
				floor = floorNumber,
				kind = "ComedyProteinBuffEnded",
				resetSeq = nextFloor.bossResetSeq,
				castId = nextFloor.bossCastSeq,
			})
		else
			local nextBuff, buffEvents = BossGymComedyRules.stepProteinBuff(nextFloor.proteinBuff, dt)
			if nextBuff.phase == "Ended" then
				nextFloor.proteinBuff = nil
			else
				nextFloor.proteinBuff = nextBuff
			end
			for _, buffEvent in buffEvents do
				if buffEvent == "ProteinExhaustedStarted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyProteinExhaustedStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						exhaustedSec = nextBuff.exhaustedSec,
					})
				elseif buffEvent == "ProteinBuffEnded" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyProteinBuffEnded",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
					})
				end
			end
		end
	end

	-- Exit Approach only when target is lost, boss enters post-rage Exhausted, an HP-queued P047 is ready,
	-- we closed to melee range (<= 13), or an actual eligible mid-range pattern can immediately fire (<= 32) without stalling in Idle.
	if session.bossEncounterActive and boss.phase == "Approach" then
		if
			mainTargetId == nil
			or #aggroCandidates == 0
			or (nextFloor.proteinBuff ~= nil and nextFloor.proteinBuff.phase == "Exhausted")
		then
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

	if nextFloor.activeComedy ~= nil then
		local activeComedy = nextFloor.activeComedy
		if activeComedy.patternId == "G02" then
			local activeMirror = activeComedy :: BossGymComedyRules.MirrorState
			if
				not session.bossEncounterActive
				or boss.phase == "Dead"
				or boss.phase == "KnockedDown"
				or (activeMirror.subPhase ~= "ShockFreeze" and (boss.phase == "Stunned" or boss.phase == "PartBreak"))
			then
				BossGymComedyRules.cancelMirror(activeMirror)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				table.insert(events, {
					floor = floorNumber,
					kind = "ComedyMirrorEnded",
					resetSeq = nextFloor.bossResetSeq,
					castId = nextFloor.bossCastSeq,
					comedyInstanceId = activeMirror.instanceId,
					comedyReason = "Interrupted",
					mirrorX = activeMirror.mirrorX,
					mirrorZ = activeMirror.mirrorZ,
				})
			end
		elseif activeComedy.patternId == "G03" then
			local activeSquat = activeComedy :: BossGymComedyRules.SquatState
			if
				not session.bossEncounterActive
				or boss.phase == "Dead"
				or boss.phase == "KnockedDown"
				or (activeSquat.subPhase ~= "ToppleFall" and (boss.phase == "Stunned" or boss.phase == "PartBreak"))
			then
				BossGymComedyRules.cancelSquat(activeSquat)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				table.insert(events, {
					floor = floorNumber,
					kind = "ComedySquatEnded",
					resetSeq = nextFloor.bossResetSeq,
					castId = nextFloor.bossCastSeq,
					comedyInstanceId = activeSquat.instanceId,
					comedyReason = "Interrupted",
					barbellX = activeSquat.barbellX,
					barbellZ = activeSquat.barbellZ,
					platePairs = activeSquat.platePairs,
				})
			end
		elseif activeComedy.patternId == "G01" then
			local activeProtein = activeComedy :: BossGymComedyRules.ProteinState
			if
				not session.bossEncounterActive
				or boss.phase == "Dead"
				or boss.phase == "KnockedDown"
				or (activeProtein.subPhase ~= "SpitTake" and (boss.phase == "Stunned" or boss.phase == "PartBreak"))
			then
				BossGymComedyRules.cancelProtein(activeProtein)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				table.insert(events, {
					floor = floorNumber,
					kind = "ComedyProteinEnded",
					resetSeq = nextFloor.bossResetSeq,
					castId = nextFloor.bossCastSeq,
					comedyInstanceId = activeProtein.instanceId,
					comedyReason = "Interrupted",
					shakerX = activeProtein.shakerX,
					shakerZ = activeProtein.shakerZ,
					shakerScale = activeProtein.shakerScale,
					liquidStage = activeProtein.liquidStage,
				})
			end
		elseif activeComedy.patternId == "G04" then
			local activeKb = activeComedy :: BossGymComedyRules.KettlebellState
			if
				not session.bossEncounterActive
				or boss.phase == "Dead"
				or boss.phase == "KnockedDown"
				or (activeKb.subPhase ~= "ToppleFall" and (boss.phase == "Stunned" or boss.phase == "PartBreak"))
			then
				BossGymComedyRules.cancelKettlebell(activeKb)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				table.insert(events, {
					floor = floorNumber,
					kind = "ComedyKettlebellEnded",
					resetSeq = nextFloor.bossResetSeq,
					castId = nextFloor.bossCastSeq,
					comedyInstanceId = activeKb.instanceId,
					comedyReason = "Interrupted",
					kettlebellX = activeKb.kettlebellX,
					kettlebellZ = activeKb.kettlebellZ,
					kettlebellScale = activeKb.kettlebellScale,
				})
			end
		elseif activeComedy.patternId == "G06" then
			local activeTm = activeComedy :: BossGymComedyRules.TreadmillState
			if
				not session.bossEncounterActive
				or boss.phase == "Dead"
				or boss.phase == "KnockedDown"
				or (activeTm.subPhase ~= "WallCrashFall" and (boss.phase == "Stunned" or boss.phase == "PartBreak"))
			then
				BossGymComedyRules.cancelTreadmill(activeTm)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				table.insert(events, {
					floor = floorNumber,
					kind = "ComedyTreadmillEnded",
					resetSeq = nextFloor.bossResetSeq,
					castId = nextFloor.bossCastSeq,
					comedyInstanceId = activeTm.instanceId,
					comedyReason = "Interrupted",
					treadmillX = activeTm.treadmillX,
					treadmillZ = activeTm.treadmillZ,
					treadmillScale = activeTm.treadmillScale,
				})
			end
		elseif activeComedy.patternId == "G05" then
			local activePushUp = activeComedy :: BossGymComedyRules.PushUpState
			if
				not session.bossEncounterActive
				or boss.phase == "Dead"
				or boss.phase == "KnockedDown"
				or (activePushUp.subPhase ~= "CrushCollapse" and (boss.phase == "Stunned" or boss.phase == "PartBreak"))
			then
				BossGymComedyRules.cancelPushUp(activePushUp)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				table.insert(events, {
					floor = floorNumber,
					kind = "ComedyPushUpEnded",
					resetSeq = nextFloor.bossResetSeq,
					castId = nextFloor.bossCastSeq,
					comedyInstanceId = activePushUp.instanceId,
					comedyReason = "Interrupted",
					matX = activePushUp.matX,
					matZ = activePushUp.matZ,
					matScale = activePushUp.matScale,
				})
			end
		elseif activeComedy.patternId == "G07" then
			local activeCd = activeComedy :: BossGymComedyRules.CheatDayState
			if
				not session.bossEncounterActive
				or boss.phase == "Dead"
				or boss.phase == "KnockedDown"
				or boss.phase == "Stunned"
				or boss.phase == "PartBreak"
			then
				BossGymComedyRules.cancelCheatDay(activeCd)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				table.insert(events, {
					floor = floorNumber,
					kind = "ComedyCheatDayEnded",
					resetSeq = nextFloor.bossResetSeq,
					castId = nextFloor.bossCastSeq,
					comedyInstanceId = activeCd.instanceId,
					comedyReason = "Interrupted",
				})
			end
		elseif activeComedy.patternId == "G08" then
			local activeFlex = activeComedy :: BossGymComedyRules.FlexBattleState
			if
				not session.bossEncounterActive
				or boss.phase == "Dead"
				or boss.phase == "KnockedDown"
				or boss.phase == "Stunned"
				or boss.phase == "PartBreak"
			then
				BossGymComedyRules.cancelFlexBattle(activeFlex)
				nextFloor.activeComedy = nil
				nextFloor.comedyScheduler =
					BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
				table.insert(events, {
					floor = floorNumber,
					kind = "ComedyFlexBattleEnded",
					resetSeq = nextFloor.bossResetSeq,
					castId = nextFloor.bossCastSeq,
					comedyInstanceId = activeFlex.instanceId,
					comedyReason = "Interrupted",
					playerWins = activeFlex.playerWins,
					bossWins = activeFlex.bossWins,
				})
			end
		end
	end

	trySelectOrApproach(true)

	local monster = data.monstersById[bossMonsterId]
	local baseDamage = if monster ~= nil then monster.baseDamage else 0
	local bossStepDt = dt
	if nextFloor.activeComedy ~= nil then
		local activeComedy = nextFloor.activeComedy
		if activeComedy.patternId == "G02" then
			local activeMirror = activeComedy :: BossGymComedyRules.MirrorState
			local bossPosX = if comedyContext ~= nil then comedyContext.bossX else activeMirror.mirrorX
			local bossPosZ = if comedyContext ~= nil then comedyContext.bossZ else activeMirror.mirrorZ
			local nextMirror, comedyEvents =
				BossGymComedyRules.stepMirror(activeMirror, dt, bossPosX, bossPosZ, comedyCfg)
			nextFloor.activeComedy = nextMirror
			for _, comedyEvent in comedyEvents do
				if comedyEvent == "RunStarted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyMirrorRunStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextMirror.instanceId,
						mirrorX = nextMirror.mirrorX,
						mirrorZ = nextMirror.mirrorZ,
					})
				elseif comedyEvent == "FlexStarted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyMirrorFlexStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextMirror.instanceId,
						mirrorX = nextMirror.mirrorX,
						mirrorZ = nextMirror.mirrorZ,
						showTailHint = nextMirror.showTailHint,
					})
				elseif comedyEvent == "FlexSparkleBeat" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyMirrorFlexBeat",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextMirror.instanceId,
						mirrorX = nextMirror.mirrorX,
						mirrorZ = nextMirror.mirrorZ,
						flexBeatCount = nextMirror.flexBeatCount,
					})
				elseif comedyEvent == "MirrorShatterKnockdown" then
					local downedBoss, appliedDown = BossCombatFSM.applyComedyKnockdown(boss, nextMirror.downDurationSec)
					if appliedDown then
						boss = downedBoss
						-- Only time after ShockFreeze expires belongs to the new down window.
						local freezeRemaining = math.max(0, nextMirror.subPhaseElapsed - activeMirror.subPhaseElapsed)
						bossStepDt = math.max(0, dt - freezeRemaining)
					end
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					nextFloor.nextPatternAllowedAt = now + POST_PATTERN_IDLE_SEC
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyMirrorShatterDown",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextMirror.instanceId,
						mirrorX = nextMirror.mirrorX,
						mirrorZ = nextMirror.mirrorZ,
						mirrorScale = nextMirror.mirrorScale,
						downDurationSec = nextMirror.downDurationSec,
					})
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyMirrorEnded",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextMirror.instanceId,
						comedyReason = "MirrorShattered",
						mirrorX = nextMirror.mirrorX,
						mirrorZ = nextMirror.mirrorZ,
					})
				elseif comedyEvent == "MirrorExpired" then
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					nextFloor.nextPatternAllowedAt = now + POST_PATTERN_IDLE_SEC
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyMirrorEnded",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextMirror.instanceId,
						comedyReason = "Expired",
						mirrorX = nextMirror.mirrorX,
						mirrorZ = nextMirror.mirrorZ,
					})
				end
			end
		elseif activeComedy.patternId == "G03" then
			local activeSquat = activeComedy :: BossGymComedyRules.SquatState
			local bossPosX = if comedyContext ~= nil then comedyContext.bossX else activeSquat.standX
			local bossPosZ = if comedyContext ~= nil then comedyContext.bossZ else activeSquat.standZ
			local nextSquat, squatEvents = BossGymComedyRules.stepSquat(activeSquat, dt, bossPosX, bossPosZ, comedyCfg)
			nextFloor.activeComedy = nextSquat
			local startedRep = activeSquat.repIndex
			local emittedWaveRep = activeSquat.shockwavesEmitted
			for _, squatEvent in squatEvents do
				if squatEvent == "SquatRunStarted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedySquatRunStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextSquat.instanceId,
						barbellX = nextSquat.barbellX,
						barbellZ = nextSquat.barbellZ,
					})
				elseif squatEvent == "SquatLiftStarted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedySquatLiftStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextSquat.instanceId,
						barbellX = nextSquat.barbellX,
						barbellZ = nextSquat.barbellZ,
						barbellScale = nextSquat.barbellScale,
						totalReps = nextSquat.totalReps,
						platePairs = 1,
					})
				elseif squatEvent == "SquatRepStarted" then
					startedRep = math.clamp(startedRep + 1, 1, nextSquat.totalReps)
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedySquatRepStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextSquat.instanceId,
						barbellX = nextSquat.barbellX,
						barbellZ = nextSquat.barbellZ,
						barbellScale = nextSquat.barbellScale,
						repIndex = startedRep,
						totalReps = nextSquat.totalReps,
						platePairs = math.clamp(startedRep, 1, 5),
					})
				elseif squatEvent == "SquatShockwave" or squatEvent == "SquatFinisherSlam" then
					local isFinisher = squatEvent == "SquatFinisherSlam"
					local waveRep: number
					if isFinisher then
						waveRep = nextSquat.totalReps
					else
						emittedWaveRep = math.clamp(emittedWaveRep + 1, 1, math.max(1, nextSquat.totalReps - 1))
						waveRep = emittedWaveRep
					end
					local profile = BossGymComedyRules.getSquatWaveProfile(waveRep, nextSquat.totalReps, comedyCfg)
					local waveDamage = math.max(1, math.floor(baseDamage * profile.damageMult + 0.5))
					table.insert(events, {
						floor = floorNumber,
						kind = if isFinisher then "ComedySquatFinisherSlam" else "ComedySquatShockwave",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextSquat.instanceId,
						barbellX = nextSquat.barbellX,
						barbellZ = nextSquat.barbellZ,
						barbellScale = nextSquat.barbellScale,
						repIndex = waveRep,
						totalReps = nextSquat.totalReps,
						platePairs = math.clamp(waveRep, 1, 5),
						waveTier = profile.tier,
						ringSpeed = profile.ringSpeed,
						damage = waveDamage,
						telegraphLeadSec = profile.telegraphLeadSec,
						isFinisher = profile.isFinisher,
					})
				elseif squatEvent == "SquatExhaustedStarted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedySquatExhausted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextSquat.instanceId,
						barbellX = nextSquat.barbellX,
						barbellZ = nextSquat.barbellZ,
						barbellScale = nextSquat.barbellScale,
						platePairs = nextSquat.platePairs,
						exhaustedSec = comedyCfg.g03ExhaustedSec,
					})
				elseif squatEvent == "SquatToppleKnockdown" then
					local downedBoss, appliedDown = BossCombatFSM.applyComedyKnockdown(boss, nextSquat.downDurationSec)
					if appliedDown then
						boss = downedBoss
						-- Only time after ToppleFall expires belongs to the new GroggyExpose down window.
						local fallRemaining = math.max(0, nextSquat.subPhaseElapsed - activeSquat.subPhaseElapsed)
						bossStepDt = math.max(0, dt - fallRemaining)
					end
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					nextFloor.nextPatternAllowedAt = now + POST_PATTERN_IDLE_SEC
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedySquatToppleDown",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextSquat.instanceId,
						downDurationSec = nextSquat.downDurationSec,
						platePairs = nextSquat.platePairs,
					})
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedySquatEnded",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextSquat.instanceId,
						comedyReason = "Toppled",
						barbellX = nextSquat.barbellX,
						barbellZ = nextSquat.barbellZ,
						platePairs = nextSquat.platePairs,
					})
				elseif squatEvent == "SquatCompleted" then
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					nextFloor.nextPatternAllowedAt = now + POST_PATTERN_IDLE_SEC
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedySquatEnded",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextSquat.instanceId,
						comedyReason = "Completed",
						barbellX = nextSquat.barbellX,
						barbellZ = nextSquat.barbellZ,
						platePairs = nextSquat.platePairs,
					})
				end
			end
		elseif activeComedy.patternId == "G01" then
			local activeProtein = activeComedy :: BossGymComedyRules.ProteinState
			local bossPosX = if comedyContext ~= nil then comedyContext.bossX else activeProtein.standX
			local bossPosZ = if comedyContext ~= nil then comedyContext.bossZ else activeProtein.standZ
			local nextProtein, proteinEvents =
				BossGymComedyRules.stepProtein(activeProtein, dt, bossPosX, bossPosZ, comedyCfg)
			nextFloor.activeComedy = nextProtein
			for _, proteinEvent in proteinEvents do
				if proteinEvent == "ProteinRunStarted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyProteinRunStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextProtein.instanceId,
						shakerX = nextProtein.shakerX,
						shakerZ = nextProtein.shakerZ,
						shakerScale = nextProtein.shakerScale,
					})
				elseif proteinEvent == "ProteinDrinkStarted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyProteinDrinkStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextProtein.instanceId,
						shakerX = nextProtein.shakerX,
						shakerZ = nextProtein.shakerZ,
						shakerScale = nextProtein.shakerScale,
						liquidStage = nextProtein.liquidStage,
						drinkDurationSec = comedyCfg.g01DrinkDurationSec,
						interruptThreshold = nextProtein.interruptThreshold,
					})
				elseif proteinEvent == "ProteinGulpBeat" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyProteinGulpBeat",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextProtein.instanceId,
						shakerX = nextProtein.shakerX,
						shakerZ = nextProtein.shakerZ,
						liquidStage = nextProtein.liquidStage,
					})
				elseif proteinEvent == "ProteinLiquidDrained" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyProteinLiquidDrained",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextProtein.instanceId,
						liquidStage = nextProtein.liquidStage,
					})
				elseif proteinEvent == "ProteinDrinkCompleted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyProteinDrinkCompleted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextProtein.instanceId,
						shakerScale = nextProtein.shakerScale,
						liquidStage = 0,
					})
				elseif proteinEvent == "ProteinBottleTossed" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyProteinBottleTossed",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextProtein.instanceId,
						shakerScale = nextProtein.shakerScale,
					})
				elseif proteinEvent == "ProteinInterruptKnockdown" then
					local downedBoss, appliedDown =
						BossCombatFSM.applyComedyKnockdown(boss, nextProtein.downDurationSec)
					if appliedDown then
						boss = downedBoss
						local spitRemaining = math.max(0, nextProtein.subPhaseElapsed - activeProtein.subPhaseElapsed)
						bossStepDt = math.max(0, dt - spitRemaining)
					end
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					nextFloor.nextPatternAllowedAt = now + POST_PATTERN_IDLE_SEC
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyProteinInterruptDown",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextProtein.instanceId,
						downDurationSec = nextProtein.downDurationSec,
						liquidStage = nextProtein.liquidStage,
					})
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyProteinEnded",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextProtein.instanceId,
						comedyReason = "Interrupted",
						shakerX = nextProtein.shakerX,
						shakerZ = nextProtein.shakerZ,
						shakerScale = nextProtein.shakerScale,
						liquidStage = nextProtein.liquidStage,
					})
				elseif proteinEvent == "ProteinRageGranted" then
					local newBuff = BossGymComedyRules.createProteinBuffState(comedyCfg)
					nextFloor.proteinBuff = newBuff
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					nextFloor.nextPatternAllowedAt = now + 0.35
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyProteinRageStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextProtein.instanceId,
						rageDurationSec = newBuff.remainingSec,
						rageDamageMult = newBuff.damageMult,
						rageSpeedMult = newBuff.speedMult,
						exhaustedSec = newBuff.exhaustedSec,
					})
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyProteinEnded",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextProtein.instanceId,
						comedyReason = "Enraged",
						shakerX = nextProtein.shakerX,
						shakerZ = nextProtein.shakerZ,
						shakerScale = nextProtein.shakerScale,
						liquidStage = 0,
					})
				end
			end
		elseif activeComedy.patternId == "G04" then
			local activeKb = activeComedy :: BossGymComedyRules.KettlebellState
			local bossPosX = if comedyContext ~= nil then comedyContext.bossX else activeKb.standX
			local bossPosZ = if comedyContext ~= nil then comedyContext.bossZ else activeKb.standZ
			local aimX = if comedyContext ~= nil then comedyContext.aimTargetX else nil
			local aimZ = if comedyContext ~= nil then comedyContext.aimTargetZ else nil
			local nextKb, kbEvents =
				BossGymComedyRules.stepKettlebell(activeKb, dt, bossPosX, bossPosZ, aimX, aimZ, comedyCfg)
			nextFloor.activeComedy = nextKb
			local kbDmgMods = BossGymComedyRules.resolveProteinCombatModifiers(
				boss.enrageSpeedMult,
				boss.enrageDamageMult,
				boss.isEnraged,
				nextFloor.proteinBuff,
				comedyCfg
			)
			for _, kbEvent in kbEvents do
				if kbEvent == "KettlebellRunStarted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyKettlebellRunStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextKb.instanceId,
						kettlebellX = nextKb.kettlebellX,
						kettlebellZ = nextKb.kettlebellZ,
						kettlebellScale = nextKb.kettlebellScale,
					})
				elseif kbEvent == "KettlebellPickupStarted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyKettlebellPickupStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextKb.instanceId,
						kettlebellX = nextKb.kettlebellX,
						kettlebellZ = nextKb.kettlebellZ,
						kettlebellScale = nextKb.kettlebellScale,
						totalSwings = nextKb.totalSwings,
					})
				elseif kbEvent == "KettlebellSwingStarted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyKettlebellSwingStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextKb.instanceId,
						swingIndex = nextKb.swingIndex,
						totalSwings = nextKb.totalSwings,
						swingSpeedMult = nextKb.swingSpeedMult,
						kettlebellScale = nextKb.kettlebellScale,
					})
				elseif kbEvent == "KettlebellAimLocked" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyKettlebellAimLocked",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextKb.instanceId,
						kettlebellScale = nextKb.kettlebellScale,
						trajectory = nextKb.trajectory,
					})
				elseif kbEvent == "KettlebellSlipLaunched" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyKettlebellSlipLaunched",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextKb.instanceId,
						kettlebellScale = nextKb.kettlebellScale,
						trajectory = nextKb.trajectory,
						flightDamage = baseDamage * comedyCfg.g04FlightDamageMult * kbDmgMods.damageMult,
					})
				elseif kbEvent == "KettlebellWallBounced" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyKettlebellWallBounced",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextKb.instanceId,
						kettlebellScale = nextKb.kettlebellScale,
						trajectory = nextKb.trajectory,
					})
				elseif kbEvent == "KettlebellBounceLanded" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyKettlebellBounceLanded",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextKb.instanceId,
						kettlebellScale = nextKb.kettlebellScale,
						trajectory = nextKb.trajectory,
						bounceDamage = baseDamage * comedyCfg.g04BounceDamageMult * kbDmgMods.damageMult,
					})
				elseif kbEvent == "KettlebellOffBalanceStarted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyKettlebellOffBalanceStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextKb.instanceId,
						offBalanceSec = comedyCfg.g04OffBalanceSec,
						counterThreshold = nextKb.counterThreshold,
					})
				elseif kbEvent == "KettlebellToppleKnockdown" then
					local downedBoss, appliedDown = BossCombatFSM.applyComedyKnockdown(boss, nextKb.downDurationSec)
					if appliedDown then
						boss = downedBoss
						local fallRemaining = math.max(0, nextKb.subPhaseElapsed - activeKb.subPhaseElapsed)
						bossStepDt = math.max(0, dt - fallRemaining)
					end
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					nextFloor.nextPatternAllowedAt = now + POST_PATTERN_IDLE_SEC
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyKettlebellToppleDown",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextKb.instanceId,
						downDurationSec = nextKb.downDurationSec,
						kettlebellScale = nextKb.kettlebellScale,
					})
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyKettlebellEnded",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextKb.instanceId,
						comedyReason = "Toppled",
						kettlebellX = nextKb.kettlebellX,
						kettlebellZ = nextKb.kettlebellZ,
						kettlebellScale = nextKb.kettlebellScale,
					})
				elseif kbEvent == "KettlebellRecovered" then
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					nextFloor.nextPatternAllowedAt = now + POST_PATTERN_IDLE_SEC
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyKettlebellEnded",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextKb.instanceId,
						comedyReason = "Recovered",
						kettlebellX = nextKb.kettlebellX,
						kettlebellZ = nextKb.kettlebellZ,
						kettlebellScale = nextKb.kettlebellScale,
					})
				end
			end
		elseif activeComedy.patternId == "G06" then
			local activeTm = activeComedy :: BossGymComedyRules.TreadmillState
			local bossPosX = if comedyContext ~= nil then comedyContext.bossX else activeTm.bossDeckX
			local bossPosZ = if comedyContext ~= nil then comedyContext.bossZ else activeTm.bossDeckZ
			local nextTm, tmEvents = BossGymComedyRules.stepTreadmill(activeTm, dt, bossPosX, bossPosZ, comedyCfg)
			nextFloor.activeComedy = nextTm
			for _, tmEvent in tmEvents do
				if tmEvent == "TreadmillRunStarted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyTreadmillRunStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextTm.instanceId,
						treadmillX = nextTm.treadmillX,
						treadmillZ = nextTm.treadmillZ,
						bossDeckX = nextTm.bossDeckX,
						bossDeckZ = nextTm.bossDeckZ,
						treadmillScale = nextTm.treadmillScale,
					})
				elseif tmEvent == "TreadmillMounted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyTreadmillMounted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextTm.instanceId,
						treadmillX = nextTm.treadmillX,
						treadmillZ = nextTm.treadmillZ,
						bossDeckX = nextTm.bossDeckX,
						bossDeckZ = nextTm.bossDeckZ,
						consoleX = nextTm.consoleX,
						consoleZ = nextTm.consoleZ,
						treadmillScale = nextTm.treadmillScale,
						speedTier = nextTm.speedTier,
						speedValue = nextTm.speedValue,
					})
				elseif tmEvent == "TreadmillLaunched" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyTreadmillLaunched",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextTm.instanceId,
						treadmillX = nextTm.treadmillX,
						treadmillZ = nextTm.treadmillZ,
						bossDeckX = nextTm.bossDeckX,
						bossDeckZ = nextTm.bossDeckZ,
						wallImpactX = nextTm.wallImpactX,
						wallImpactZ = nextTm.wallImpactZ,
						reboundX = nextTm.reboundX,
						reboundZ = nextTm.reboundZ,
						treadmillScale = nextTm.treadmillScale,
						launchDurationSec = nextTm.launchDurationSec,
						launchApexHeight = nextTm.launchApexHeight,
					})
				elseif tmEvent == "TreadmillWallImpact" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyTreadmillWallImpact",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextTm.instanceId,
						wallImpactX = nextTm.wallImpactX,
						wallImpactZ = nextTm.wallImpactZ,
						reboundX = nextTm.reboundX,
						reboundZ = nextTm.reboundZ,
						treadmillScale = nextTm.treadmillScale,
					})
				elseif tmEvent == "TreadmillCrashKnockdown" then
					local downedBoss, appliedDown = BossCombatFSM.applyComedyKnockdown(boss, nextTm.downDurationSec)
					if appliedDown then
						boss = downedBoss
						local fallRemaining = math.max(0, nextTm.subPhaseElapsed - activeTm.subPhaseElapsed)
						bossStepDt = math.max(0, dt - fallRemaining)
					end
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					nextFloor.nextPatternAllowedAt = now + POST_PATTERN_IDLE_SEC
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyTreadmillCrashDown",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextTm.instanceId,
						reboundX = nextTm.reboundX,
						reboundZ = nextTm.reboundZ,
						downDurationSec = nextTm.downDurationSec,
						treadmillScale = nextTm.treadmillScale,
					})
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyTreadmillEnded",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextTm.instanceId,
						comedyReason = "WallCrashed",
						treadmillX = nextTm.treadmillX,
						treadmillZ = nextTm.treadmillZ,
						reboundX = nextTm.reboundX,
						reboundZ = nextTm.reboundZ,
						treadmillScale = nextTm.treadmillScale,
					})
				elseif tmEvent == "TreadmillFinished" then
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					nextFloor.nextPatternAllowedAt = now + POST_PATTERN_IDLE_SEC
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyTreadmillEnded",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextTm.instanceId,
						comedyReason = "Finished",
						treadmillX = nextTm.treadmillX,
						treadmillZ = nextTm.treadmillZ,
						treadmillScale = nextTm.treadmillScale,
					})
				end
			end
		elseif activeComedy.patternId == "G05" then
			local activePushUp = activeComedy :: BossGymComedyRules.PushUpState
			local bossPosX = if comedyContext ~= nil then comedyContext.bossX else activePushUp.matX
			local bossPosZ = if comedyContext ~= nil then comedyContext.bossZ else activePushUp.matZ
			local preWaveRep = activePushUp.repIndex
			local preWavePattern = activePushUp.wavePattern
			local nextPushUp, pushUpEvents =
				BossGymComedyRules.stepPushUp(activePushUp, dt, bossPosX, bossPosZ, comedyCfg)
			nextFloor.activeComedy = nextPushUp
			local pushUpDmgMods = BossGymComedyRules.resolveProteinCombatModifiers(
				boss.enrageSpeedMult,
				boss.enrageDamageMult,
				boss.isEnraged,
				nextFloor.proteinBuff,
				comedyCfg
			)
			for _, pushUpEvent in pushUpEvents do
				if pushUpEvent == "PushUpRunStarted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyPushUpRunStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextPushUp.instanceId,
						matX = nextPushUp.matX,
						matZ = nextPushUp.matZ,
						matScale = nextPushUp.matScale,
					})
				elseif pushUpEvent == "PushUpStarted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyPushUpStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextPushUp.instanceId,
						matX = nextPushUp.matX,
						matZ = nextPushUp.matZ,
						matScale = nextPushUp.matScale,
						faceX = nextPushUp.faceX,
						faceZ = nextPushUp.faceZ,
						totalReps = nextPushUp.totalReps,
					})
				elseif pushUpEvent == "PushUpRepStarted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyPushUpRepStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextPushUp.instanceId,
						matX = nextPushUp.matX,
						matZ = nextPushUp.matZ,
						matScale = nextPushUp.matScale,
						faceX = nextPushUp.faceX,
						faceZ = nextPushUp.faceZ,
						repIndex = nextPushUp.repIndex,
						totalReps = nextPushUp.totalReps,
						wavePattern = nextPushUp.wavePattern,
						repDurationSec = nextPushUp.repDurationSec,
						laneHalfWidth = nextPushUp.laneHalfWidth,
						laneLength = nextPushUp.laneLength,
						backPlates = nextPushUp.backPlates,
					})
				elseif pushUpEvent == "PushUpShockwave" then
					local waveRep = if preWaveRep >= 1 then preWaveRep else nextPushUp.repIndex
					local wavePat = if preWaveRep >= 1 then preWavePattern else nextPushUp.wavePattern
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyPushUpShockwave",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextPushUp.instanceId,
						matX = nextPushUp.matX,
						matZ = nextPushUp.matZ,
						matScale = nextPushUp.matScale,
						faceX = nextPushUp.faceX,
						faceZ = nextPushUp.faceZ,
						repIndex = waveRep,
						totalReps = nextPushUp.totalReps,
						wavePattern = wavePat,
						laneHalfWidth = nextPushUp.laneHalfWidth,
						laneLength = nextPushUp.laneLength,
						shockwaveDamage = baseDamage * nextPushUp.shockwaveDamageMult * pushUpDmgMods.damageMult,
					})
				elseif pushUpEvent == "PushUpCrushKnockdown" then
					local downedBoss, appliedDown = BossCombatFSM.applyComedyKnockdown(boss, nextPushUp.downDurationSec)
					if appliedDown then
						boss = downedBoss
						local collapseRemaining = math.max(0, nextPushUp.subPhaseElapsed - activePushUp.subPhaseElapsed)
						bossStepDt = math.max(0, dt - collapseRemaining)
					end
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					nextFloor.nextPatternAllowedAt = now + POST_PATTERN_IDLE_SEC
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyPushUpCrushKnockdown",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextPushUp.instanceId,
						matX = nextPushUp.matX,
						matZ = nextPushUp.matZ,
						matScale = nextPushUp.matScale,
						downDurationSec = nextPushUp.downDurationSec,
					})
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyPushUpEnded",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextPushUp.instanceId,
						comedyReason = "Crushed",
						matX = nextPushUp.matX,
						matZ = nextPushUp.matZ,
						matScale = nextPushUp.matScale,
					})
				elseif pushUpEvent == "PushUpFinisherFlex" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyPushUpFinisherFlex",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextPushUp.instanceId,
						matX = nextPushUp.matX,
						matZ = nextPushUp.matZ,
						matScale = nextPushUp.matScale,
					})
				elseif pushUpEvent == "PushUpFinisherPulse" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyPushUpFinisherPulse",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextPushUp.instanceId,
						matX = nextPushUp.matX,
						matZ = nextPushUp.matZ,
						matScale = nextPushUp.matScale,
						finisherDamage = baseDamage * nextPushUp.finisherDamageMult * pushUpDmgMods.damageMult,
					})
				elseif pushUpEvent == "PushUpExhausted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyPushUpExhausted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextPushUp.instanceId,
						matX = nextPushUp.matX,
						matZ = nextPushUp.matZ,
						matScale = nextPushUp.matScale,
						exhaustedSec = comedyCfg.g05ExhaustedSec,
					})
				elseif pushUpEvent == "PushUpCompleted" then
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					nextFloor.nextPatternAllowedAt = now + POST_PATTERN_IDLE_SEC
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyPushUpEnded",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextPushUp.instanceId,
						comedyReason = "Completed",
						matX = nextPushUp.matX,
						matZ = nextPushUp.matZ,
						matScale = nextPushUp.matScale,
					})
				end
			end
		elseif activeComedy.patternId == "G07" then
			local activeCd = activeComedy :: BossGymComedyRules.CheatDayState
			local bossPosX = if comedyContext ~= nil then comedyContext.bossX else 0
			local bossPosZ = if comedyContext ~= nil then comedyContext.bossZ else 0
			local playerSamples = if comedyContext ~= nil then comedyContext.players else nil
			local nextCd, cdEvents =
				BossGymComedyRules.stepCheatDay(activeCd, dt, bossPosX, bossPosZ, playerSamples, comedyCfg)
			nextFloor.activeComedy = nextCd
			local cdDmgMods = BossGymComedyRules.resolveProteinCombatModifiers(
				boss.enrageSpeedMult,
				boss.enrageDamageMult,
				boss.isEnraged,
				nextFloor.proteinBuff,
				comedyCfg
			)
			for _, cdEvent in cdEvents do
				if cdEvent.kind == "CheatDayRaceStarted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyCheatDayRaceStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextCd.instanceId,
						targetSlotIndex = cdEvent.targetSlotIndex,
					})
				elseif cdEvent.kind == "CheatDayPlayerClaimed" then
					local claimerId = cdEvent.userId
					local stacks = 1
					if claimerId ~= nil then
						local buffs = nextFloor.cheatDayBuffs
						if buffs == nil then
							buffs = {}
							nextFloor.cheatDayBuffs = buffs
						end
						local granted = BossGymComedyRules.grantCheatDayBuff(buffs[claimerId], now, comedyCfg)
						buffs[claimerId] = granted
						stacks = granted.stacks
					end
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyCheatDayPlayerClaimed",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextCd.instanceId,
						targetUserId = claimerId,
						foodSlotIndex = cdEvent.slotIndex,
						foodKind = cdEvent.foodKind,
						claimedBy = "Player",
						playerClaimedCount = nextCd.playerClaimedCount,
						bossClaimedCount = nextCd.bossClaimedCount,
						cheatDayBuffStacks = stacks,
						healRatio = comedyCfg.g07PlayerHealRatio,
						foodX = cdEvent.x,
						foodZ = cdEvent.z,
					})
				elseif cdEvent.kind == "CheatDayBossRetargeted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyCheatDayBossRetargeted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextCd.instanceId,
						targetSlotIndex = cdEvent.targetSlotIndex,
					})
				elseif cdEvent.kind == "CheatDayBossClaimed" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyCheatDayBossClaimed",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextCd.instanceId,
						foodSlotIndex = cdEvent.slotIndex,
						foodKind = cdEvent.foodKind,
						claimedBy = "Boss",
						playerClaimedCount = nextCd.playerClaimedCount,
						bossClaimedCount = nextCd.bossClaimedCount,
						foodX = cdEvent.x,
						foodZ = cdEvent.z,
					})
				elseif cdEvent.kind == "CheatDayBellySlamStarted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyCheatDayBellySlamStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextCd.instanceId,
						bellySlamOriginX = cdEvent.x,
						bellySlamOriginZ = cdEvent.z,
						bellySlamRadius = cdEvent.radius or nextCd.bellySlamRadius,
					})
				elseif cdEvent.kind == "CheatDayBellySlamImpact" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyCheatDayBellySlamImpact",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextCd.instanceId,
						bellySlamOriginX = cdEvent.x,
						bellySlamOriginZ = cdEvent.z,
						bellySlamRadius = cdEvent.radius or nextCd.bellySlamRadius,
						bellySlamDamage = baseDamage * nextCd.bellySlamDamageMult * cdDmgMods.damageMult,
					})
				elseif cdEvent.kind == "CheatDayRaceResumed" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyCheatDayRaceResumed",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextCd.instanceId,
						targetSlotIndex = cdEvent.targetSlotIndex,
					})
				elseif cdEvent.kind == "CheatDayTantrumStarted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyCheatDayTantrumStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextCd.instanceId,
					})
				elseif cdEvent.kind == "CheatDayTantrumKnockdown" then
					local downedBoss, appliedDown = BossCombatFSM.applyComedyKnockdown(boss, nextCd.downDurationSec)
					if appliedDown then
						boss = downedBoss
						local tantrumStep = math.max(0, nextCd.subPhaseElapsed - activeCd.subPhaseElapsed)
						bossStepDt = math.max(0, dt - tantrumStep)
					end
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					nextFloor.nextPatternAllowedAt = now + POST_PATTERN_IDLE_SEC
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyCheatDayTantrumKnockdown",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextCd.instanceId,
						downDurationSec = nextCd.downDurationSec,
					})
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyCheatDayEnded",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextCd.instanceId,
						comedyReason = "TantrumDown",
					})
				elseif cdEvent.kind == "CheatDayExhausted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyCheatDayExhausted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextCd.instanceId,
						exhaustedSec = comedyCfg.g07ExhaustedSec,
					})
				elseif cdEvent.kind == "CheatDayCompleted" then
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					nextFloor.nextPatternAllowedAt = now + POST_PATTERN_IDLE_SEC
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyCheatDayEnded",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextCd.instanceId,
						comedyReason = "Fed",
					})
				end
			end
		elseif activeComedy.patternId == "G08" then
			local activeFlex = activeComedy :: BossGymComedyRules.FlexBattleState
			local bossPosX = if comedyContext ~= nil then comedyContext.bossX else activeFlex.podiumX
			local bossPosZ = if comedyContext ~= nil then comedyContext.bossZ else activeFlex.podiumZ
			local nextFlex, flexEvents =
				BossGymComedyRules.stepFlexBattle(activeFlex, dt, bossPosX, bossPosZ, comedyCfg)
			nextFloor.activeComedy = nextFlex
			local flexDmgMods = BossGymComedyRules.resolveProteinCombatModifiers(
				boss.enrageSpeedMult,
				boss.enrageDamageMult,
				boss.isEnraged,
				nextFloor.proteinBuff,
				comedyCfg
			)
			for _, flexEvent in flexEvents do
				if flexEvent.kind == "FlexBattleRunStarted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyFlexBattleRunStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextFlex.instanceId,
						podiumX = nextFlex.podiumX,
						podiumZ = nextFlex.podiumZ,
					})
				elseif flexEvent.kind == "FlexBattleRoundStarted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyFlexBattleRoundStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextFlex.instanceId,
						podiumX = nextFlex.podiumX,
						podiumZ = nextFlex.podiumZ,
						roundIndex = flexEvent.roundIndex or nextFlex.roundIndex,
						playerWins = flexEvent.playerWins or nextFlex.playerWins,
						bossWins = flexEvent.bossWins or nextFlex.bossWins,
						telegraphSec = flexEvent.telegraphSec or nextFlex.roundTelegraphSec,
						windowSec = flexEvent.windowSec or nextFlex.roundWindowSec,
						outerRingRadius = nextFlex.outerRingRadius,
						innerRingRadius = nextFlex.innerRingRadius,
					})
				elseif flexEvent.kind == "FlexBattleWindowOpened" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyFlexBattleWindowOpened",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextFlex.instanceId,
						podiumX = nextFlex.podiumX,
						podiumZ = nextFlex.podiumZ,
						roundIndex = flexEvent.roundIndex or nextFlex.roundIndex,
						playerWins = flexEvent.playerWins or nextFlex.playerWins,
						bossWins = flexEvent.bossWins or nextFlex.bossWins,
						windowSec = flexEvent.windowSec or nextFlex.roundWindowSec,
						outerRingRadius = nextFlex.outerRingRadius,
						innerRingRadius = nextFlex.innerRingRadius,
					})
				elseif flexEvent.kind == "FlexBattleRoundWonByBoss" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyFlexBattleRoundWonByBoss",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextFlex.instanceId,
						podiumX = nextFlex.podiumX,
						podiumZ = nextFlex.podiumZ,
						roundIndex = flexEvent.roundIndex or nextFlex.roundIndex,
						playerWins = flexEvent.playerWins or nextFlex.playerWins,
						bossWins = flexEvent.bossWins or nextFlex.bossWins,
						shockwaveRadius = flexEvent.radius or comedyCfg.g08RoundShockwaveRadius,
					})
				elseif flexEvent.kind == "FlexBattleShockwaveImpact" then
					local mult = flexEvent.damageMult or comedyCfg.g08RoundShockwaveDamageMult
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyFlexBattleShockwaveImpact",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextFlex.instanceId,
						podiumX = flexEvent.x or nextFlex.podiumX,
						podiumZ = flexEvent.z or nextFlex.podiumZ,
						roundIndex = flexEvent.roundIndex or nextFlex.roundIndex,
						shockwaveRadius = flexEvent.radius or comedyCfg.g08RoundShockwaveRadius,
						shockwaveDamage = baseDamage * mult * flexDmgMods.damageMult,
						isChampion = flexEvent.isChampion == true,
					})
				elseif flexEvent.kind == "FlexBattlePrideCollapseStarted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyFlexBattlePrideCollapseStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextFlex.instanceId,
						podiumX = nextFlex.podiumX,
						podiumZ = nextFlex.podiumZ,
						playerWins = flexEvent.playerWins or nextFlex.playerWins,
						bossWins = flexEvent.bossWins or nextFlex.bossWins,
					})
				elseif flexEvent.kind == "FlexBattleCollapseKnockdown" then
					local downedBoss, appliedDown = BossCombatFSM.applyComedyKnockdown(boss, nextFlex.downDurationSec)
					if appliedDown then
						boss = downedBoss
						local collapseStep = math.max(0, nextFlex.subPhaseElapsed - activeFlex.subPhaseElapsed)
						bossStepDt = math.max(0, dt - collapseStep)
					end
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					nextFloor.nextPatternAllowedAt = now + POST_PATTERN_IDLE_SEC
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyFlexBattleCollapseKnockdown",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextFlex.instanceId,
						podiumX = nextFlex.podiumX,
						podiumZ = nextFlex.podiumZ,
						playerWins = flexEvent.playerWins or nextFlex.playerWins,
						bossWins = flexEvent.bossWins or nextFlex.bossWins,
						downDurationSec = nextFlex.downDurationSec,
					})
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyFlexBattleEnded",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextFlex.instanceId,
						comedyReason = "PlayerWin",
						playerWins = flexEvent.playerWins or nextFlex.playerWins,
						bossWins = flexEvent.bossWins or nextFlex.bossWins,
					})
				elseif flexEvent.kind == "FlexBattleChampionPoseStarted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyFlexBattleChampionPoseStarted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextFlex.instanceId,
						podiumX = nextFlex.podiumX,
						podiumZ = nextFlex.podiumZ,
						playerWins = flexEvent.playerWins or nextFlex.playerWins,
						bossWins = flexEvent.bossWins or nextFlex.bossWins,
						shockwaveRadius = flexEvent.radius or comedyCfg.g08ChampionShockwaveRadius,
					})
				elseif flexEvent.kind == "FlexBattleExhausted" then
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyFlexBattleExhausted",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextFlex.instanceId,
						playerWins = flexEvent.playerWins or nextFlex.playerWins,
						bossWins = flexEvent.bossWins or nextFlex.bossWins,
						exhaustedSec = comedyCfg.g08ExhaustedSec,
					})
				elseif flexEvent.kind == "FlexBattleCompleted" then
					nextFloor.activeComedy = nil
					nextFloor.comedyScheduler =
						BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
					nextFloor.nextPatternAllowedAt = now + POST_PATTERN_IDLE_SEC
					table.insert(events, {
						floor = floorNumber,
						kind = "ComedyFlexBattleEnded",
						resetSeq = nextFloor.bossResetSeq,
						castId = nextFloor.bossCastSeq,
						comedyInstanceId = nextFlex.instanceId,
						comedyReason = "BossWin",
						playerWins = flexEvent.playerWins or nextFlex.playerWins,
						bossWins = flexEvent.bossWins or nextFlex.bossWins,
					})
				end
			end
		end
	end

	local proteinMods = BossGymComedyRules.resolveProteinCombatModifiers(
		boss.enrageSpeedMult,
		boss.enrageDamageMult,
		boss.isEnraged,
		nextFloor.proteinBuff,
		comedyCfg
	)
	local activePattern = boss.activePattern
	local stepped, fsmEvents =
		BossCombatFSM.step(boss, bossStepDt, if proteinMods.isRageActive then proteinMods.speedMult else nil)
	local approachTimedOut = false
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
			local hitEvent: FloorStepEvent = {
				floor = floorNumber,
				kind = "BossHitStart",
				castId = nextFloor.bossCastSeq,
				stageId = 1,
				resetSeq = nextFloor.bossResetSeq,
				patternCode = if activePattern ~= nil then activePattern.patternCode else nil,
				targetUserId = nextFloor.bossTargetUserId,
				damage = baseDamage * damageMult * proteinMods.damageMult,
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
		nextFloor.activeComboCode = nil
		nextFloor.activeComboSteps = nil
		nextFloor.activeComboRecoverySec = nil
		local intervalMult = if monster ~= nil then monster.attackIntervalMult else 1
		local idleWait = BossCombatFSM.computeAttackIntervalWait(POST_PATTERN_IDLE_SEC + extraDelay, intervalMult)
		nextFloor.nextPatternAllowedAt = now + idleWait
		if nextFloor.signatureBudget ~= nil then
			nextFloor.signatureBudget = BossSignatureBudgetRules.collapsePendingToLowest(nextFloor.signatureBudget)
		end
	elseif stepped.phase ~= "Telegraph" and stepped.phase ~= "Active" and stepped.phase ~= "Recovery" then
		nextFloor.pendingPostAttackDelaySec = nil
		nextFloor.activeComboCode = nil
		nextFloor.activeComboSteps = nil
		nextFloor.activeComboRecoverySec = nil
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

local function appendInterruptedComedyEvents(
	events: { FloorStepEvent },
	nextFloor: FloorRuntimeState,
	floorNumber: number,
	now: number,
	bossMonsterId: number
)
	local activeComedy = nextFloor.activeComedy
	if activeComedy == nil then
		return
	end
	if activeComedy.patternId == "G02" then
		local activeMirror = activeComedy :: BossGymComedyRules.MirrorState
		BossGymComedyRules.cancelMirror(activeMirror)
		nextFloor.activeComedy = nil
		nextFloor.comedyScheduler =
			BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
		table.insert(events, {
			floor = floorNumber,
			kind = "ComedyMirrorEnded",
			resetSeq = nextFloor.bossResetSeq,
			castId = nextFloor.bossCastSeq,
			comedyInstanceId = activeMirror.instanceId,
			comedyReason = "Interrupted",
			mirrorX = activeMirror.mirrorX,
			mirrorZ = activeMirror.mirrorZ,
		})
	elseif activeComedy.patternId == "G03" then
		local activeSquat = activeComedy :: BossGymComedyRules.SquatState
		BossGymComedyRules.cancelSquat(activeSquat)
		nextFloor.activeComedy = nil
		nextFloor.comedyScheduler =
			BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
		table.insert(events, {
			floor = floorNumber,
			kind = "ComedySquatEnded",
			resetSeq = nextFloor.bossResetSeq,
			castId = nextFloor.bossCastSeq,
			comedyInstanceId = activeSquat.instanceId,
			comedyReason = "Interrupted",
			barbellX = activeSquat.barbellX,
			barbellZ = activeSquat.barbellZ,
			platePairs = activeSquat.platePairs,
		})
	elseif activeComedy.patternId == "G01" then
		local activeProtein = activeComedy :: BossGymComedyRules.ProteinState
		BossGymComedyRules.cancelProtein(activeProtein)
		nextFloor.activeComedy = nil
		nextFloor.comedyScheduler =
			BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
		table.insert(events, {
			floor = floorNumber,
			kind = "ComedyProteinEnded",
			resetSeq = nextFloor.bossResetSeq,
			castId = nextFloor.bossCastSeq,
			comedyInstanceId = activeProtein.instanceId,
			comedyReason = "Interrupted",
			shakerX = activeProtein.shakerX,
			shakerZ = activeProtein.shakerZ,
			shakerScale = activeProtein.shakerScale,
			liquidStage = activeProtein.liquidStage,
		})
	elseif activeComedy.patternId == "G04" then
		local activeKb = activeComedy :: BossGymComedyRules.KettlebellState
		BossGymComedyRules.cancelKettlebell(activeKb)
		nextFloor.activeComedy = nil
		nextFloor.comedyScheduler =
			BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
		table.insert(events, {
			floor = floorNumber,
			kind = "ComedyKettlebellEnded",
			resetSeq = nextFloor.bossResetSeq,
			castId = nextFloor.bossCastSeq,
			comedyInstanceId = activeKb.instanceId,
			comedyReason = "Interrupted",
			kettlebellX = activeKb.kettlebellX,
			kettlebellZ = activeKb.kettlebellZ,
			kettlebellScale = activeKb.kettlebellScale,
		})
	elseif activeComedy.patternId == "G06" then
		local activeTm = activeComedy :: BossGymComedyRules.TreadmillState
		BossGymComedyRules.cancelTreadmill(activeTm)
		nextFloor.activeComedy = nil
		nextFloor.comedyScheduler =
			BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
		table.insert(events, {
			floor = floorNumber,
			kind = "ComedyTreadmillEnded",
			resetSeq = nextFloor.bossResetSeq,
			castId = nextFloor.bossCastSeq,
			comedyInstanceId = activeTm.instanceId,
			comedyReason = "Interrupted",
			treadmillX = activeTm.treadmillX,
			treadmillZ = activeTm.treadmillZ,
			treadmillScale = activeTm.treadmillScale,
		})
	elseif activeComedy.patternId == "G05" then
		local activePushUp = activeComedy :: BossGymComedyRules.PushUpState
		BossGymComedyRules.cancelPushUp(activePushUp)
		nextFloor.activeComedy = nil
		nextFloor.comedyScheduler =
			BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
		table.insert(events, {
			floor = floorNumber,
			kind = "ComedyPushUpEnded",
			resetSeq = nextFloor.bossResetSeq,
			castId = nextFloor.bossCastSeq,
			comedyInstanceId = activePushUp.instanceId,
			comedyReason = "Interrupted",
			matX = activePushUp.matX,
			matZ = activePushUp.matZ,
			matScale = activePushUp.matScale,
		})
	elseif activeComedy.patternId == "G07" then
		local activeCd = activeComedy :: BossGymComedyRules.CheatDayState
		BossGymComedyRules.cancelCheatDay(activeCd)
		nextFloor.activeComedy = nil
		nextFloor.comedyScheduler =
			BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
		table.insert(events, {
			floor = floorNumber,
			kind = "ComedyCheatDayEnded",
			resetSeq = nextFloor.bossResetSeq,
			castId = nextFloor.bossCastSeq,
			comedyInstanceId = activeCd.instanceId,
			comedyReason = "Interrupted",
		})
	elseif activeComedy.patternId == "G08" then
		local activeFlex = activeComedy :: BossGymComedyRules.FlexBattleState
		BossGymComedyRules.cancelFlexBattle(activeFlex)
		nextFloor.activeComedy = nil
		nextFloor.comedyScheduler =
			BossGymComedyRules.markComedyEnded(ensureComedyScheduler(nextFloor, bossMonsterId), now)
		table.insert(events, {
			floor = floorNumber,
			kind = "ComedyFlexBattleEnded",
			resetSeq = nextFloor.bossResetSeq,
			castId = nextFloor.bossCastSeq,
			comedyInstanceId = activeFlex.instanceId,
			comedyReason = "Interrupted",
			playerWins = activeFlex.playerWins,
			bossWins = activeFlex.bossWins,
		})
	end
end

-- Studio cheat: spawn a chosen gym-comedy pattern immediately, skipping live gates.
function DungeonRuntimeDomain.forceTriggerGymComedy(
	world: DungeonWorldState,
	data: DungeonTableLoader.LoadedDungeonData,
	userId: number,
	patternId: BossGymComedyRules.ComedyPatternId,
	now: number,
	comedyContext: ComedyStepContext
): (boolean, string, DungeonWorldState, { FloorStepEvent })
	local ownerId, runtime = memberRuntime(world, userId)
	if ownerId == nil or runtime == nil then
		return false, "NotInBossFight", world, {}
	end
	local floorCfg = data.floorsByNumber[runtime.floor]
	if floorCfg == nil or not runtime.session.bossEncounterActive then
		return false, "NotInBossFight", world, {}
	end
	if runtime.bossCleared or runtime.boss.phase == "Dead" then
		return false, "BossDead", world, {}
	end

	local floorNumber = runtime.floor
	local bossMonsterId = resolveBossMonsterId(data, floorCfg, runtime.isTutorial)
	local comedyCfg = comedyConfigFrom(data)
	local nextWorld = copyWorld(world)
	local nextFloor = nextWorld.floors[ownerId]
	local events: { FloorStepEvent } = {}
	local boss = nextFloor.boss
	local brokenParts = brokenPartFlags(boss)

	appendInterruptedComedyEvents(events, nextFloor, floorNumber, now, bossMonsterId)

	boss.phase = "Idle"
	boss.activePattern = nil
	boss.statusDuration = 0
	nextFloor.boss = boss
	nextFloor.bossIntroFreezeUntil = nil
	nextFloor.nextPatternAllowedAt = nil

	local spawned = false
	if patternId == "G02" then
		local placement = BossGymComedyRules.resolveMirrorPlacement({
			arenaCenterX = comedyContext.arenaCenterX,
			arenaCenterZ = comedyContext.arenaCenterZ,
			arenaRadius = comedyContext.arenaRadius,
			bossX = comedyContext.bossX,
			bossZ = comedyContext.bossZ,
			bossScale = comedyContext.bossScale or floorCfg.bossScale,
			doorways = comedyContext.doorways,
			forbiddenCircles = comedyContext.forbiddenCircles,
			baseAngleRad = comedyContext.baseAngleRad,
		})
		if placement ~= nil then
			local instanceId = (nextFloor.comedySeq or 0) + 1
			nextFloor.comedySeq = instanceId
			local mirrorMaxHp = BossGymComedyRules.computeMirrorMaxHp(boss.maxHp, comedyCfg)
			local mirrorState = BossGymComedyRules.createMirrorState(
				instanceId,
				placement,
				mirrorMaxHp,
				brokenParts.Tail == true,
				now,
				comedyCfg
			)
			nextFloor.comedyScheduler =
				BossGymComedyRules.markComedyStarted(ensureComedyScheduler(nextFloor, bossMonsterId), "G02")
			nextFloor.activeComedy = mirrorState
			table.insert(events, {
				floor = floorNumber,
				kind = "ComedyMirrorSpawned",
				resetSeq = nextFloor.bossResetSeq,
				castId = nextFloor.bossCastSeq,
				comedyInstanceId = instanceId,
				mirrorX = mirrorState.mirrorX,
				mirrorZ = mirrorState.mirrorZ,
				mirrorScale = mirrorState.mirrorScale,
				showTailHint = mirrorState.showTailHint,
			})
			spawned = true
		end
	elseif patternId == "G03" then
		local placement = BossGymComedyRules.resolveBarbellPlacement({
			arenaCenterX = comedyContext.arenaCenterX,
			arenaCenterZ = comedyContext.arenaCenterZ,
			arenaRadius = comedyContext.arenaRadius,
			bossX = comedyContext.bossX,
			bossZ = comedyContext.bossZ,
			bossScale = comedyContext.bossScale or floorCfg.bossScale,
			monsterId = bossMonsterId,
			doorways = comedyContext.doorways,
			forbiddenCircles = comedyContext.forbiddenCircles,
			baseAngleRad = comedyContext.baseAngleRad,
		})
		if placement ~= nil then
			local instanceId = (nextFloor.comedySeq or 0) + 1
			nextFloor.comedySeq = instanceId
			local baseKdThreshold = if boss.knockdownThreshold > 0 then boss.knockdownThreshold else 100
			local squatState =
				BossGymComedyRules.createSquatState(instanceId, placement, baseKdThreshold, now, comedyCfg)
			nextFloor.comedyScheduler =
				BossGymComedyRules.markComedyStarted(ensureComedyScheduler(nextFloor, bossMonsterId), "G03")
			nextFloor.activeComedy = squatState
			table.insert(events, {
				floor = floorNumber,
				kind = "ComedySquatSpawned",
				resetSeq = nextFloor.bossResetSeq,
				castId = nextFloor.bossCastSeq,
				comedyInstanceId = instanceId,
				barbellX = squatState.barbellX,
				barbellZ = squatState.barbellZ,
				barAxisX = squatState.barAxisX,
				barAxisZ = squatState.barAxisZ,
				barbellScale = squatState.barbellScale,
				totalReps = squatState.totalReps,
				platePairs = squatState.platePairs,
			})
			spawned = true
		end
	elseif patternId == "G01" then
		local placement = BossGymComedyRules.resolveShakerPlacement({
			arenaCenterX = comedyContext.arenaCenterX,
			arenaCenterZ = comedyContext.arenaCenterZ,
			arenaRadius = comedyContext.arenaRadius,
			bossX = comedyContext.bossX,
			bossZ = comedyContext.bossZ,
			bossScale = comedyContext.bossScale or floorCfg.bossScale,
			monsterId = bossMonsterId,
			doorways = comedyContext.doorways,
			forbiddenCircles = comedyContext.forbiddenCircles,
			baseAngleRad = comedyContext.baseAngleRad,
		})
		if placement ~= nil then
			local instanceId = (nextFloor.comedySeq or 0) + 1
			nextFloor.comedySeq = instanceId
			local proteinState =
				BossGymComedyRules.createProteinState(instanceId, placement, boss.maxHp, now, comedyCfg)
			nextFloor.comedyScheduler =
				BossGymComedyRules.markComedyStarted(ensureComedyScheduler(nextFloor, bossMonsterId), "G01")
			nextFloor.activeComedy = proteinState
			table.insert(events, {
				floor = floorNumber,
				kind = "ComedyProteinSpawned",
				resetSeq = nextFloor.bossResetSeq,
				castId = nextFloor.bossCastSeq,
				comedyInstanceId = instanceId,
				shakerX = proteinState.shakerX,
				shakerZ = proteinState.shakerZ,
				shakerScale = proteinState.shakerScale,
				liquidStage = proteinState.liquidStage,
				interruptThreshold = proteinState.interruptThreshold,
			})
			spawned = true
		end
	elseif patternId == "G04" then
		local placement = BossGymComedyRules.resolveKettlebellPlacement({
			arenaCenterX = comedyContext.arenaCenterX,
			arenaCenterZ = comedyContext.arenaCenterZ,
			arenaRadius = comedyContext.arenaRadius,
			bossX = comedyContext.bossX,
			bossZ = comedyContext.bossZ,
			bossScale = comedyContext.bossScale or floorCfg.bossScale,
			monsterId = bossMonsterId,
			doorways = comedyContext.doorways,
			forbiddenCircles = comedyContext.forbiddenCircles,
			baseAngleRad = comedyContext.baseAngleRad,
		})
		if placement ~= nil then
			local instanceId = (nextFloor.comedySeq or 0) + 1
			nextFloor.comedySeq = instanceId
			local kbState = BossGymComedyRules.createKettlebellState(
				instanceId,
				placement,
				comedyContext.arenaCenterX,
				comedyContext.arenaCenterZ,
				comedyContext.arenaRadius,
				bossMonsterId,
				boss.maxHp,
				now,
				comedyCfg
			)
			nextFloor.comedyScheduler =
				BossGymComedyRules.markComedyStarted(ensureComedyScheduler(nextFloor, bossMonsterId), "G04")
			nextFloor.activeComedy = kbState
			table.insert(events, {
				floor = floorNumber,
				kind = "ComedyKettlebellSpawned",
				resetSeq = nextFloor.bossResetSeq,
				castId = nextFloor.bossCastSeq,
				comedyInstanceId = instanceId,
				kettlebellX = kbState.kettlebellX,
				kettlebellZ = kbState.kettlebellZ,
				kettlebellScale = kbState.kettlebellScale,
				totalSwings = kbState.totalSwings,
				counterThreshold = kbState.counterThreshold,
			})
			spawned = true
		end
	elseif patternId == "G06" then
		local placement = BossGymComedyRules.resolveTreadmillPlacement({
			arenaCenterX = comedyContext.arenaCenterX,
			arenaCenterZ = comedyContext.arenaCenterZ,
			arenaRadius = comedyContext.arenaRadius,
			bossX = comedyContext.bossX,
			bossZ = comedyContext.bossZ,
			bossScale = comedyContext.bossScale or floorCfg.bossScale,
			monsterId = bossMonsterId,
			doorways = comedyContext.doorways,
			forbiddenCircles = comedyContext.forbiddenCircles,
			baseAngleRad = comedyContext.baseAngleRad,
		})
		if placement ~= nil then
			local instanceId = (nextFloor.comedySeq or 0) + 1
			nextFloor.comedySeq = instanceId
			local tmState =
				BossGymComedyRules.createTreadmillState(instanceId, placement, bossMonsterId, now, comedyCfg)
			nextFloor.comedyScheduler =
				BossGymComedyRules.markComedyStarted(ensureComedyScheduler(nextFloor, bossMonsterId), "G06")
			nextFloor.activeComedy = tmState
			table.insert(events, {
				floor = floorNumber,
				kind = "ComedyTreadmillSpawned",
				resetSeq = nextFloor.bossResetSeq,
				castId = nextFloor.bossCastSeq,
				comedyInstanceId = instanceId,
				treadmillX = tmState.treadmillX,
				treadmillZ = tmState.treadmillZ,
				treadmillScale = tmState.treadmillScale,
				bossDeckX = tmState.bossDeckX,
				bossDeckZ = tmState.bossDeckZ,
				consoleX = tmState.consoleX,
				consoleZ = tmState.consoleZ,
				speedTier = tmState.speedTier,
				speedValue = tmState.speedValue,
			})
			spawned = true
		end
	elseif patternId == "G05" then
		local placement = BossGymComedyRules.resolvePushUpPlacement({
			arenaCenterX = comedyContext.arenaCenterX,
			arenaCenterZ = comedyContext.arenaCenterZ,
			arenaRadius = comedyContext.arenaRadius,
			bossX = comedyContext.bossX,
			bossZ = comedyContext.bossZ,
			bossScale = comedyContext.bossScale or floorCfg.bossScale,
			monsterId = bossMonsterId,
			doorways = comedyContext.doorways,
			forbiddenCircles = comedyContext.forbiddenCircles,
			baseAngleRad = comedyContext.baseAngleRad,
		})
		if placement ~= nil then
			local instanceId = (nextFloor.comedySeq or 0) + 1
			nextFloor.comedySeq = instanceId
			local refDps = boss.maxHp / math.max(1, comedyCfg.g01TargetClearSec)
			local pushUpState =
				BossGymComedyRules.createPushUpState(instanceId, placement, bossMonsterId, refDps, now, comedyCfg)
			nextFloor.comedyScheduler =
				BossGymComedyRules.markComedyStarted(ensureComedyScheduler(nextFloor, bossMonsterId), "G05")
			nextFloor.activeComedy = pushUpState
			table.insert(events, {
				floor = floorNumber,
				kind = "ComedyPushUpSpawned",
				resetSeq = nextFloor.bossResetSeq,
				castId = nextFloor.bossCastSeq,
				comedyInstanceId = instanceId,
				matX = pushUpState.matX,
				matZ = pushUpState.matZ,
				matScale = pushUpState.matScale,
				faceX = pushUpState.faceX,
				faceZ = pushUpState.faceZ,
				totalReps = pushUpState.totalReps,
			})
			spawned = true
		end
	elseif patternId == "G07" then
		local placement = BossGymComedyRules.resolveCheatDayPlacement({
			arenaCenterX = comedyContext.arenaCenterX,
			arenaCenterZ = comedyContext.arenaCenterZ,
			arenaRadius = comedyContext.arenaRadius,
			bossX = comedyContext.bossX,
			bossZ = comedyContext.bossZ,
			doorways = comedyContext.doorways,
			forbiddenCircles = comedyContext.forbiddenCircles,
			baseAngleRad = comedyContext.baseAngleRad,
		}, comedyCfg)
		if placement ~= nil then
			local instanceId = (nextFloor.comedySeq or 0) + 1
			nextFloor.comedySeq = instanceId
			local cdState = BossGymComedyRules.createCheatDayState(instanceId, placement, bossMonsterId, now, comedyCfg)
			nextFloor.comedyScheduler =
				BossGymComedyRules.markComedyStarted(ensureComedyScheduler(nextFloor, bossMonsterId), "G07")
			nextFloor.activeComedy = cdState
			table.insert(events, {
				floor = floorNumber,
				kind = "ComedyCheatDaySpawned",
				resetSeq = nextFloor.bossResetSeq,
				castId = nextFloor.bossCastSeq,
				comedyInstanceId = instanceId,
				foodScale = cdState.foodScale,
				pickupRadius = cdState.pickupRadius,
				cheatDayFoods = cdState.foods,
			})
			spawned = true
		end
	elseif patternId == "G08" then
		local placement = BossGymComedyRules.resolveFlexBattlePlacement({
			arenaCenterX = comedyContext.arenaCenterX,
			arenaCenterZ = comedyContext.arenaCenterZ,
			arenaRadius = comedyContext.arenaRadius,
			bossX = comedyContext.bossX,
			bossZ = comedyContext.bossZ,
			monsterId = bossMonsterId,
			doorways = comedyContext.doorways,
			forbiddenCircles = comedyContext.forbiddenCircles,
			baseAngleRad = comedyContext.baseAngleRad,
		}, comedyCfg)
		if placement ~= nil then
			local instanceId = (nextFloor.comedySeq or 0) + 1
			nextFloor.comedySeq = instanceId
			local flexState =
				BossGymComedyRules.createFlexBattleState(instanceId, placement, bossMonsterId, now, comedyCfg)
			nextFloor.comedyScheduler =
				BossGymComedyRules.markComedyStarted(ensureComedyScheduler(nextFloor, bossMonsterId), "G08")
			nextFloor.activeComedy = flexState
			table.insert(events, {
				floor = floorNumber,
				kind = "ComedyFlexBattleSpawned",
				resetSeq = nextFloor.bossResetSeq,
				castId = nextFloor.bossCastSeq,
				comedyInstanceId = instanceId,
				podiumX = flexState.podiumX,
				podiumZ = flexState.podiumZ,
				facingYawRad = flexState.facingYawRad,
				podiumScale = flexState.podiumScale,
				deckTopY = flexState.deckTopY,
				outerRingRadius = flexState.outerRingRadius,
				innerRingRadius = flexState.innerRingRadius,
			})
			spawned = true
		end
	end

	if not spawned then
		return false, "NoPlacement", world, {}
	end
	return true, "GymComedyTriggered", nextWorld, events
end

local function positiveFiniteMultiplier(raw: any, fallback: number): number
	if type(raw) == "number" and raw == raw and raw > 0 and raw < math.huge then
		return raw
	end
	return fallback
end

function DungeonRuntimeDomain.resolveBossCastPlanMultipliers(
	monster: DungeonTableLoader.MonsterConfig?
): BossCastPlanMultipliers
	return {
		neutralSpeedMult = positiveFiniteMultiplier(if monster ~= nil then monster.attackSpeedMult else nil, 1),
		patternCastSpeedMult = positiveFiniteMultiplier(
			if monster ~= nil then monster.patternCastSpeedMult else nil,
			1
		),
		chargeWidthMult = positiveFiniteMultiplier(if monster ~= nil then monster.chargeWidthMult else nil, 1),
		chargeSpeedMult = positiveFiniteMultiplier(if monster ~= nil then monster.chargeSpeedMult else nil, 1),
		recoveryMult = positiveFiniteMultiplier(if monster ~= nil then monster.recoveryMult else nil, 1),
	}
end

local function subtractIntervals(
	baseStart: number,
	baseEnd: number,
	blocked: { { a: number, b: number } }
): { { a: number, b: number } }
	if baseEnd <= baseStart then
		return {}
	end
	local current: { { a: number, b: number } } = { { a = baseStart, b = baseEnd } }
	for _, hole in blocked do
		local nextList: { { a: number, b: number } } = {}
		for _, seg in current do
			if hole.b <= seg.a or hole.a >= seg.b then
				table.insert(nextList, seg)
			else
				if hole.a > seg.a then
					table.insert(nextList, { a = seg.a, b = hole.a })
				end
				if hole.b < seg.b then
					table.insert(nextList, { a = hole.b, b = seg.b })
				end
			end
		end
		current = nextList
		if #current == 0 then
			break
		end
	end
	return current
end

function DungeonRuntimeDomain.resolveSafeN06ChargeWidth(
	requestedWidth: number,
	effectiveArenaRadius: number,
	arenaCenterX: number,
	arenaCenterZ: number,
	originX: number,
	originZ: number,
	dirX: number,
	dirZ: number,
	chargeLength: number?,
	activeGroundHazards: { { x: number, z: number, radius: number } }?
): SafeChargeWidthResult
	local reqW = positiveFiniteMultiplier(requestedWidth, DungeonRuntimeDomain.N06_BASE_WIDTH)
	local radius = if type(effectiveArenaRadius) == "number"
			and effectiveArenaRadius == effectiveArenaRadius
			and effectiveArenaRadius > 0
			and effectiveArenaRadius < math.huge
		then effectiveArenaRadius
		else 75
	local len = if type(chargeLength) == "number"
			and chargeLength == chargeLength
			and chargeLength >= 0
			and chargeLength < math.huge
		then chargeLength
		else DungeonRuntimeDomain.N06_BASE_DIST

	local ndx = if type(dirX) == "number" and dirX == dirX then dirX else 0
	local ndz = if type(dirZ) == "number" and dirZ == dirZ then dirZ else 1
	local dLen = math.sqrt(ndx * ndx + ndz * ndz)
	if dLen <= 1e-6 then
		ndx, ndz = 0, 1
	else
		ndx /= dLen
		ndz /= dLen
	end
	local perpX = -ndz
	local perpZ = ndx

	local relX = originX - arenaCenterX
	local relZ = originZ - arenaCenterZ
	local tClosest = math.clamp(-(relX * ndx + relZ * ndz), 0, len)
	local sampleX = originX + ndx * tClosest
	local sampleZ = originZ + ndz * tClosest
	local dAlong = (sampleX - arenaCenterX) * ndx + (sampleZ - arenaCenterZ) * ndz
	local dPerp = (sampleX - arenaCenterX) * perpX + (sampleZ - arenaCenterZ) * perpZ

	local chordHalfSq = radius * radius - dAlong * dAlong
	if chordHalfSq <= 0 then
		return {
			viable = false,
			finalWidth = 0,
			clamped = true,
			maxSafeWidth = 0,
		}
	end
	local chordHalf = math.sqrt(chordHalfSq)
	local posBoundary = math.max(0, chordHalf - dPerp)
	local negBoundary = math.max(0, chordHalf + dPerp)

	local posBlocked: { { a: number, b: number } } = {}
	local negBlocked: { { a: number, b: number } } = {}
	if type(activeGroundHazards) == "table" then
		for _, hazard in activeGroundHazards do
			if
				type(hazard) == "table"
				and type(hazard.x) == "number"
				and type(hazard.z) == "number"
				and type(hazard.radius) == "number"
				and hazard.radius > 0
			then
				local hAlong = (hazard.x - originX) * ndx + (hazard.z - originZ) * ndz
				if hAlong >= -hazard.radius and hAlong <= len + hazard.radius then
					local hPerp = (hazard.x - originX) * perpX + (hazard.z - originZ) * perpZ
					local lo = hPerp - hazard.radius
					local hi = hPerp + hazard.radius
					if hi > 0 then
						table.insert(posBlocked, { a = math.max(0, lo), b = hi })
					end
					if lo < 0 then
						table.insert(negBlocked, { a = math.max(0, -hi), b = -lo })
					end
				end
			end
		end
	end

	local minLane = DungeonRuntimeDomain.MIN_N06_ESCAPE_LANE_STUDS
	local maxHalfWidth = -1
	local function scanIntervals(intervals: { { a: number, b: number } })
		for _, seg in intervals do
			if seg.b - seg.a >= minLane then
				local candidateHalf = seg.b - minLane
				if candidateHalf > maxHalfWidth then
					maxHalfWidth = candidateHalf
				end
			end
		end
	end
	scanIntervals(subtractIntervals(0, posBoundary, posBlocked))
	scanIntervals(subtractIntervals(0, negBoundary, negBlocked))

	local maxSafeWidth = if maxHalfWidth > 0 then maxHalfWidth * 2 else 0
	if maxSafeWidth < DungeonRuntimeDomain.MIN_N06_CLAMPED_WIDTH then
		return {
			viable = false,
			finalWidth = 0,
			clamped = true,
			maxSafeWidth = maxSafeWidth,
		}
	end
	local finalWidth = math.min(reqW, maxSafeWidth)
	return {
		viable = true,
		finalWidth = finalWidth,
		clamped = finalWidth < reqW - 1e-6,
		maxSafeWidth = maxSafeWidth,
	}
end

function DungeonRuntimeDomain.syncActivePatternWithCastPlan(
	boss: BossCombatFSM.BossState,
	plan: BossMultiStageRules.CastPlan,
	now: number,
	multipliers: BossCastPlanMultipliers?
): CastPlanFsmSyncResult
	local livePattern = boss.activePattern
	if livePattern == nil or livePattern.patternCode ~= plan.patternCode then
		return { synced = false, dashDurationSec = nil }
	end
	local hasCustomMult = multipliers ~= nil
		and (
			multipliers.neutralSpeedMult ~= 1
			or multipliers.patternCastSpeedMult ~= 1
			or multipliers.chargeSpeedMult ~= 1
			or multipliers.recoveryMult ~= 1
		)
	if plan.syncFsmTiming ~= true and not hasCustomMult then
		return { synced = false, dashDurationSec = nil }
	end

	-- Prevent double speed multiplication in BossCombatFSM.step now that the CastPlan owns the timeline.
	livePattern.preserveTimingFloors = true
	local elapsed = boss.phaseElapsed
	local function toFsm(at: number): number
		return math.max(0, elapsed + (at - now))
	end

	local firstBp = plan.stages[1]
	local lastBp = plan.stages[#plan.stages]
	local firstStage = if firstBp ~= nil then firstBp.stage else nil
	local lastStage = if lastBp ~= nil then lastBp.stage else nil

	if plan.damageStateOverride ~= nil and lastStage ~= nil then
		livePattern.telegraphSec = toFsm(lastStage.hitStartServerTime)
		livePattern.hitStartSec = livePattern.telegraphSec
		livePattern.hitEndSec = math.max(livePattern.hitStartSec, toFsm(lastStage.hitEndServerTime))
		if livePattern.activeDamageState == "Reflect" then
			livePattern.activeDamageState = "HyperArmor"
		end
	elseif firstStage ~= nil and lastStage ~= nil then
		livePattern.telegraphSec = toFsm(firstStage.hitStartServerTime)
		livePattern.hitStartSec = livePattern.telegraphSec
		livePattern.hitEndSec = math.max(livePattern.hitStartSec, toFsm(lastStage.hitEndServerTime))
		livePattern.trackStopSec = toFsm(firstStage.lockAtServerTime)
	end
	livePattern.recoveryEndSec = math.max(livePattern.hitEndSec, toFsm(plan.recoveryEndServerTime))

	local dashDurationSec: number? = nil
	if
		(plan.patternCode == "N06" or BossMultiStageRules.isPilotComboPattern(plan.patternCode))
		and firstStage ~= nil
	then
		if plan.patternCode == "N06" then
			dashDurationSec = math.max(0.05, firstStage.hitEndServerTime - firstStage.hitStartServerTime)
		end
		-- Charge/combo movement is driven by lock-time lockedChargeEndX/Z and per-stage trajectories in the adapter.
		livePattern.moveDist = nil
		livePattern.moveStartSec = nil
		livePattern.moveEndSec = nil
		livePattern.moveDist2 = nil
		livePattern.moveStartSec2 = nil
		livePattern.moveEndSec2 = nil
	end

	return {
		synced = true,
		dashDurationSec = dashDurationSec,
	}
end

function DungeonRuntimeDomain.applySingleWallCrash(
	boss: BossCombatFSM.BossState,
	castId: number,
	lastWallCrashCastId: number?
): (BossCombatFSM.BossState, boolean, number)
	if lastWallCrashCastId ~= nil and lastWallCrashCastId == castId then
		return boss, false, lastWallCrashCastId
	end
	local stunnedBoss, applied = BossCombatFSM.applyWallCrashStun(boss, BossCombatFSM.WALL_CRASH_STUN_SEC)
	if not applied then
		return boss, false, lastWallCrashCastId or 0
	end
	return stunnedBoss, true, castId
end

function DungeonRuntimeDomain.cancelActiveCombo(
	floorState: FloorRuntimeState,
	reason: BossNeutralComboRules.ComboCancelReason
): boolean
	if floorState.activeComboCode == nil then
		return false
	end
	local inExhaustedOrRecovery = floorState.boss.phase == "Recovery"
	if not BossNeutralComboRules.shouldCancelRemainingSteps(reason, inExhaustedOrRecovery) then
		return false
	end
	floorState.activeComboCode = nil
	floorState.activeComboSteps = nil
	floorState.activeComboRecoverySec = nil
	if
		not inExhaustedOrRecovery
		and (floorState.boss.phase == "Telegraph" or floorState.boss.phase == "Active")
		and floorState.boss.activePattern ~= nil
		and BossMultiStageRules.isPilotComboPattern(floorState.boss.activePattern.patternCode)
	then
		local nextBoss = copyBoss(floorState.boss)
		nextBoss.phase = "Idle"
		nextBoss.phaseElapsed = 0
		nextBoss.statusDuration = 0
		nextBoss.activePattern = nil
		nextBoss.facingLocked = false
		nextBoss.movedDistInPattern = 0
		floorState.boss = nextBoss
		floorState.bossPatternTargetUserId = nil
	end
	return true
end

-- Pilot enrage combo unlock gate:
function DungeonRuntimeDomain.isPilotComboUnlocked(monsterId: number, isEnraged: boolean): boolean
	return BossNeutralComboRules.canUseCombos(monsterId, isEnraged)
end

-- Records a server-observed target behavior at an exchange boundary.
-- Never mutates an in-flight attack's direction, target, or selection.
function DungeonRuntimeDomain.recordObservedTargetBehavior(
	world: DungeonWorldState,
	ownerUserId: number,
	targetUserId: number,
	tag: BossNeutralHabitRules.BehaviorTag,
	now: number,
	amount: number?
): DungeonWorldState
	local nextWorld = copyWorld(world)
	local nextFloor = nextWorld.floors[ownerUserId]
	if nextFloor == nil or nextFloor.session.bossZonePlayers[targetUserId] ~= true then
		return nextWorld
	end
	local map = nextFloor.habitMemoryByUserId
	if map == nil then
		map = {}
		nextFloor.habitMemoryByUserId = map
	end
	map[targetUserId] = BossNeutralHabitRules.recordObservedBehavior(map[targetUserId], tag, now, amount)
	return nextWorld
end

-- Tracks unique players hit by the current cast so whiff exposure only triggers when castHitUserCount == 0.
function DungeonRuntimeDomain.recordCastPlayerHit(floorState: FloorRuntimeState, castId: number, userId: number): number
	if floorState.bossCastSeq ~= castId then
		return floorState.castHitUserCount or 0
	end
	local hitIds = floorState.castHitUserIds
	if hitIds == nil then
		hitIds = {}
		floorState.castHitUserIds = hitIds
	end
	if hitIds[userId] ~= true then
		hitIds[userId] = true
		floorState.castHitUserCount = (floorState.castHitUserCount or 0) + 1
	end
	return floorState.castHitUserCount or 0
end

-- Resolves AllMissed vs HitAny vs WallCrash exposure once per cast on active window end.
-- Whiff bonus applies ONLY when castHitUserCount == 0 and NEVER stacks with WallCrash.
function DungeonRuntimeDomain.resolveCastActiveWindowEnd(
	floorState: FloorRuntimeState,
	castId: number,
	baseRecoverySec: number,
	whiffBonusSec: number?,
	wallCrashBonusSec: number?
): BossCombatFSM.ExposureResolution?
	if floorState.bossCastSeq ~= castId then
		return nil
	end
	if floorState.castOutcomeResolvedCastId == castId then
		return floorState.lastAttackExposure
	end
	local outcome: BossCombatFSM.AttackOutcome
	if floorState.castWallCrashed == true then
		outcome = "WallCrash"
	elseif (floorState.castHitUserCount or 0) > 0 then
		outcome = "HitAny"
	else
		outcome = "AllMissed"
	end
	local patternCode = if floorState.boss.activePattern ~= nil
		then floorState.boss.activePattern.patternCode
		else floorState.lastPatternCode
	local defaultWhiff = if type(patternCode) == "string"
		then (
			DungeonRuntimeDomain.WHIFF_BONUS_EXPOSURE_SEC_BY_PATTERN[patternCode]
			or DungeonRuntimeDomain.DEFAULT_WHIFF_BONUS_SEC
		)
		else DungeonRuntimeDomain.DEFAULT_WHIFF_BONUS_SEC
	local resolvedWhiff = if whiffBonusSec ~= nil then whiffBonusSec else defaultWhiff
	local resolvedWall = if wallCrashBonusSec ~= nil then wallCrashBonusSec else BossCombatFSM.WALL_CRASH_STUN_SEC
	local resolution = BossCombatFSM.resolveAttackOutcomeExposure(outcome, baseRecoverySec, resolvedWhiff, resolvedWall)
	floorState.castOutcomeResolvedCastId = castId
	floorState.lastAttackExposure = resolution
	if
		resolution.outcome == "AllMissed"
		and resolution.bonusExposureSec > 0
		and floorState.boss.activePattern ~= nil
	then
		floorState.boss.activePattern.recoveryEndSec += resolution.bonusExposureSec
	end
	return resolution
end

-- Pilot enrage evolution (B10 Magma Rhino): enhances magma trail persistence ONLY when escape-lane check passes.
function DungeonRuntimeDomain.resolveB10EnrageMagmaTrailPersistence(
	monsterId: number,
	isEnraged: boolean,
	baseDurationSec: number,
	effectiveArenaRadius: number,
	arenaCenterX: number,
	arenaCenterZ: number,
	originX: number,
	originZ: number,
	dirX: number,
	dirZ: number,
	chargeLength: number?,
	activeGroundHazards: { { x: number, z: number, radius: number } }?
): {
	enhanced: boolean,
	durationSec: number,
	bonusSec: number,
}
	local safeBase = if type(baseDurationSec) == "number"
			and baseDurationSec == baseDurationSec
			and baseDurationSec >= 0
			and baseDurationSec < math.huge
		then baseDurationSec
		else 0
	if monsterId ~= 110 or isEnraged ~= true then
		return {
			enhanced = false,
			durationSec = safeBase,
			bonusSec = 0,
		}
	end
	local widthCheck = DungeonRuntimeDomain.resolveSafeN06ChargeWidth(
		DungeonRuntimeDomain.N06_BASE_WIDTH * 1.60,
		effectiveArenaRadius,
		arenaCenterX,
		arenaCenterZ,
		originX,
		originZ,
		dirX,
		dirZ,
		chargeLength,
		activeGroundHazards
	)
	if not widthCheck.viable then
		return {
			enhanced = false,
			durationSec = safeBase,
			bonusSec = 0,
		}
	end
	local bonus = DungeonRuntimeDomain.B10_ENRAGE_MAGMA_TRAIL_BONUS_SEC
	return {
		enhanced = true,
		durationSec = safeBase + bonus,
		bonusSec = bonus,
	}
end

return DungeonRuntimeDomain
