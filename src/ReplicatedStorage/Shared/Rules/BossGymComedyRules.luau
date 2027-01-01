--!strict
-- Pure boss gym-comedy scheduler, G02 Ego Mirror, G03 Overhead Squat, G01 Protein Rush, G04 Kettlebell Disaster, G06 Treadmill Overdrive, G05 Push-Up Madness, G07 Cheat Day, and G08 Flex Battle state machines.
-- Zero Roblox engine globals. Callers inject clocks, HP, and arena samples.

local BossGymComedyRules = {}

export type ComedyPatternId = "G02" | "G03" | "G01" | "G04" | "G06" | "G05" | "G07" | "G08"

export type BossEmoteKind = "Surprised" | "Joy" | "Love" | "FiredUp" | "Drool" | "Smug"

export type BossEmoteProfile = {
	patternId: ComedyPatternId,
	initialEmote: BossEmoteKind,
	followUpEmote: BossEmoteKind,
	noticeDelaySec: number,
	flipAtSec: number,
	durationSec: number,
	sfxCue: string,
	accentR: number,
	accentG: number,
	accentB: number,
}

export type ComedyConfig = {
	minElapsedSec: number,
	hpGateRatio: number,
	fallbackElapsedSec: number,
	minHpRatio: number,
	cooldownSec: number,
	maxPerEncounter: number,
	g02MirrorHpRatio: number,
	g02SpottedSec: number,
	g02RunTimeoutSec: number,
	g02FlexDurationSec: number,
	g02ShockFreezeSec: number,
	g02ShatterDownSec: number,
	g02TailBreakMult: number,
	g03TotalReps: number,
	g03DropSec: number,
	g03RunTimeoutSec: number,
	g03LegKnockdownMult: number,
	g03ToppleThresholdRatio: number,
	g03ToppleFallSec: number,
	g03ToppleDownSec: number,
	g03ExhaustedSec: number,
	g03ShockwaveDamageMult: number,
	g01SpottedSec: number,
	g01RunTimeoutSec: number,
	g01DrinkDurationSec: number,
	g01TargetClearSec: number,
	g01InterruptDpsSec: number,
	g01SpitTakeSec: number,
	g01InterruptDownSec: number,
	g01TossFlexSec: number,
	g01RageDurationSec: number,
	g01RageDamageMult: number,
	g01RageSpeedMult: number,
	g01RageExhaustedSec: number,
	g01MaxCombinedSpeedMult: number,
	g04TotalSwings: number,
	g04DropSec: number,
	g04RunTimeoutSec: number,
	g04FlightSpeed: number,
	g04FlightDamageMult: number,
	g04BounceDamageMult: number,
	g04BounceDurationSec: number,
	g04SlipRecoilSec: number,
	g04OffBalanceSec: number,
	g04CounterDpsSec: number,
	g04ToppleFallSec: number,
	g04ToppleDownSec: number,
	g06DropSec: number,
	g06RunTimeoutSec: number,
	g06RunDurationSec: number,
	g06ButtonCooldownSec: number,
	g06OverdriveWindupSec: number,
	g06LaunchDurationSec: number,
	g06WallCrashFallSec: number,
	g06WallCrashDownSec: number,
	g06LaunchApexHeight: number,
	g05DropSec: number,
	g05RunTimeoutSec: number,
	g05TotalReps: number,
	g05ShockwaveDamageMult: number,
	g05FinisherDamageMult: number,
	g05LaneHalfWidth: number,
	g05LaneLength: number,
	g05CrushDpsSec: number,
	g05CrushCollapseSec: number,
	g05CrushDownSec: number,
	g05FinisherFlexSec: number,
	g05ExhaustedSec: number,
	g07DropSec: number,
	g07RaceTimeoutSec: number,
	g07PickupRadius: number,
	g07BossStolenPauseSec: number,
	g07BossEatSec: number,
	g07BellySlamSec: number,
	g07BellySlamRadius: number,
	g07BellySlamDamageMult: number,
	g07PlayerHealRatio: number,
	g07PlayerAtkBonusPerStack: number,
	g07PlayerBuffMaxStacks: number,
	g07PlayerBuffDurationSec: number,
	g07TantrumSec: number,
	g07TantrumDownSec: number,
	g07ExhaustedSec: number,
	g08DropSec: number,
	g08RunTimeoutSec: number,
	g08WinsRequired: number,
	g08TelegraphBaseSec: number,
	g08WindowBaseSec: number,
	g08EarlyGraceSec: number,
	g08EarlyLockoutSec: number,
	g08PlayerWinBeatSec: number,
	g08BossShockwaveSec: number,
	g08RoundShockwaveRadius: number,
	g08RoundShockwaveDamageMult: number,
	g08ChampionPoseSec: number,
	g08ChampionShockwaveRadius: number,
	g08ChampionShockwaveDamageMult: number,
	g08CollapseSec: number,
	g08CollapseDownSec: number,
	g08ExhaustedSec: number,
}

export type SchedulerState = {
	monsterId: number,
	usedCount: number,
	usedPatterns: { [string]: boolean },
	lastEndedAt: number?,
}

export type ComedySelectContext = {
	now: number,
	elapsedSec: number,
	hpRatio: number,
	bossPhase: string,
	introFrozen: boolean?,
	hasActiveComedy: boolean?,
	hasReadySignatureSlot: boolean?,
	b15ClimaxConsumed: boolean?,
	candidateRoll: number?,
	pool: { ComedyPatternId }?,
	repeatClear: boolean?,
	isTutorial: boolean?,
}

export type ForbiddenCircle = {
	x: number,
	z: number,
	radius: number,
}

export type ArenaDoorwaySample = {
	x: number,
	z: number,
	widthStuds: number?,
}

export type MirrorPlacementContext = {
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	bossX: number,
	bossZ: number,
	bossScale: number?,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?,
	baseAngleRad: number?,
}

export type MirrorPlacement = {
	mirrorX: number,
	mirrorZ: number,
	mirrorFaceX: number,
	mirrorFaceZ: number,
	mirrorScale: number,
	standX: number,
	standZ: number,
	bossFaceX: number,
	bossFaceZ: number,
	standOffsetStuds: number,
}

export type G02SubPhase =
	"Spotted"
	| "RunningToMirror"
	| "Flexing"
	| "ShockFreeze"
	| "Resolved_MirrorShattered"
	| "Resolved_Expired"
	| "Cancelled_TailBroken"
	| "Cancelled_Aborted"

export type G02StepEvent = "RunStarted" | "FlexStarted" | "FlexSparkleBeat" | "MirrorShatterKnockdown" | "MirrorExpired"

export type MirrorState = {
	patternId: "G02",
	instanceId: number,
	subPhase: G02SubPhase,
	startedAt: number,
	subPhaseElapsed: number,
	mirrorX: number,
	mirrorZ: number,
	mirrorFaceX: number,
	mirrorFaceZ: number,
	mirrorScale: number,
	standX: number,
	standZ: number,
	bossFaceX: number,
	bossFaceZ: number,
	mirrorHp: number,
	mirrorMaxHp: number,
	tailAlreadyBrokenAtStart: boolean,
	showTailHint: boolean,
	flexCycleElapsed: number,
	nextBeatIndex: number,
	flexBeatCount: number,
	resolved: boolean,
	grantMirrorDownReward: boolean,
	downDurationSec: number,
}

export type BarbellPlacementContext = {
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	bossX: number,
	bossZ: number,
	bossScale: number?,
	monsterId: number?,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?,
	baseAngleRad: number?,
}

export type BarbellPlacement = {
	barbellX: number,
	barbellZ: number,
	barAxisX: number,
	barAxisZ: number,
	barbellScale: number,
	standX: number,
	standZ: number,
	bossFaceX: number,
	bossFaceZ: number,
	standOffsetStuds: number,
	halfLengthStuds: number,
}

export type SquatWaveTier = "Slow" | "Fast" | "Finisher"

export type SquatWaveProfile = {
	tier: SquatWaveTier,
	ringSpeed: number,
	damageMult: number,
	telegraphLeadSec: number,
	defenseTag: "JumpOrDodge",
	isFinisher: boolean,
}

export type G03SubPhase =
	"BarbellDrop"
	| "RunningToBarbell"
	| "Squatting"
	| "ToppleFall"
	| "Exhausted"
	| "Resolved_Toppled"
	| "Resolved_Completed"
	| "Cancelled_TailBroken"
	| "Cancelled_Aborted"

export type G03StepEvent =
	"SquatRunStarted"
	| "SquatLiftStarted"
	| "SquatRepStarted"
	| "SquatShockwave"
	| "SquatFinisherSlam"
	| "SquatExhaustedStarted"
	| "SquatToppleKnockdown"
	| "SquatCompleted"

export type SquatState = {
	patternId: "G03",
	instanceId: number,
	subPhase: G03SubPhase,
	startedAt: number,
	subPhaseElapsed: number,
	barbellX: number,
	barbellZ: number,
	barAxisX: number,
	barAxisZ: number,
	barbellScale: number,
	standX: number,
	standZ: number,
	bossFaceX: number,
	bossFaceZ: number,
	repIndex: number,
	totalReps: number,
	platePairs: number,
	repElapsed: number,
	repShockwaveFired: boolean,
	shockwavesEmitted: number,
	finisherEmitted: boolean,
	legBuildup: number,
	legToppleThreshold: number,
	resolved: boolean,
	grantToppleDownReward: boolean,
	downDurationSec: number,
}

export type ShakerGripSpec = {
	posX: number,
	posY: number,
	posZ: number,
	rotXDeg: number,
	rotYDeg: number,
	rotZDeg: number,
	isOverride: boolean,
}

export type ShakerPlacementContext = {
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	bossX: number,
	bossZ: number,
	bossScale: number?,
	monsterId: number?,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?,
	baseAngleRad: number?,
}

export type ShakerPlacement = {
	shakerX: number,
	shakerZ: number,
	shakerScale: number,
	standX: number,
	standZ: number,
	bossFaceX: number,
	bossFaceZ: number,
	standOffsetStuds: number,
}

export type G01SubPhase =
	"Spotted"
	| "RunningToShaker"
	| "Drinking"
	| "SpitTake"
	| "TossAndFlex"
	| "Resolved_Interrupted"
	| "Resolved_Enraged"
	| "Cancelled_TailBroken"
	| "Cancelled_Aborted"

export type G01StepEvent =
	"ProteinRunStarted"
	| "ProteinDrinkStarted"
	| "ProteinGulpBeat"
	| "ProteinLiquidDrained"
	| "ProteinDrinkCompleted"
	| "ProteinBottleTossed"
	| "ProteinInterruptKnockdown"
	| "ProteinRageGranted"

export type ProteinState = {
	patternId: "G01",
	instanceId: number,
	subPhase: G01SubPhase,
	startedAt: number,
	subPhaseElapsed: number,
	shakerX: number,
	shakerZ: number,
	shakerScale: number,
	standX: number,
	standZ: number,
	bossFaceX: number,
	bossFaceZ: number,
	liquidStage: number,
	drinkCycleElapsed: number,
	nextGulpBeatIndex: number,
	gulpBeatCount: number,
	damageDealt: number,
	interruptThreshold: number,
	tossReleased: boolean,
	resolved: boolean,
	grantInterruptDownReward: boolean,
	downDurationSec: number,
	grantProteinRageBuff: boolean,
	rageDurationSec: number,
	rageExhaustedSec: number,
}

export type ProteinBuffPhase = "Rage" | "Exhausted" | "Ended"
export type ProteinBuffEvent = "ProteinExhaustedStarted" | "ProteinBuffEnded"

export type ProteinBuffState = {
	phase: ProteinBuffPhase,
	remainingSec: number,
	exhaustedSec: number,
	damageMult: number,
	speedMult: number,
}

export type ProteinCombatModifiers = {
	damageMult: number,
	speedMult: number,
	isRageActive: boolean,
	isExhausted: boolean,
}

export type KettlebellReleaseOffset = {
	right: number,
	height: number,
	forward: number,
}

export type KettlebellPlacementContext = {
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	bossX: number,
	bossZ: number,
	bossScale: number?,
	monsterId: number?,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?,
	baseAngleRad: number?,
}

export type KettlebellPlacement = {
	kettlebellX: number,
	kettlebellZ: number,
	kettlebellScale: number,
	standX: number,
	standZ: number,
	bossFaceX: number,
	bossFaceZ: number,
	standOffsetStuds: number,
}

export type KettlebellTrajectory = {
	startX: number,
	startZ: number,
	startHeight: number,
	dirX: number,
	dirZ: number,
	impactX: number,
	impactZ: number,
	flightDist: number,
	flightDurationSec: number,
	lineHalfWidth: number,
	bounceX: number,
	bounceZ: number,
	bounceDist: number,
	bounceDurationSec: number,
	bounceRadius: number,
	bounceApexHeight: number,
}

export type KettlebellProjectilePhase = "Held" | "Flying" | "Bouncing" | "Landed" | "Cancelled"

export type KettlebellProjectileSample = {
	phase: KettlebellProjectilePhase,
	x: number,
	y: number,
	z: number,
	progress: number,
	activeHazard: boolean,
}

export type G04SubPhase =
	"KettlebellDrop"
	| "RunningToKettlebell"
	| "Swinging"
	| "SlipRecoil"
	| "OffBalance"
	| "ToppleFall"
	| "Resolved_Toppled"
	| "Resolved_Recovered"
	| "Cancelled_TailBroken"
	| "Cancelled_Aborted"

export type G04StepEvent =
	"KettlebellRunStarted"
	| "KettlebellPickupStarted"
	| "KettlebellSwingStarted"
	| "KettlebellAimLocked"
	| "KettlebellSlipLaunched"
	| "KettlebellWallBounced"
	| "KettlebellBounceLanded"
	| "KettlebellOffBalanceStarted"
	| "KettlebellToppleKnockdown"
	| "KettlebellRecovered"

export type KettlebellState = {
	patternId: "G04",
	instanceId: number,
	subPhase: G04SubPhase,
	startedAt: number,
	subPhaseElapsed: number,
	kettlebellX: number,
	kettlebellZ: number,
	kettlebellScale: number,
	standX: number,
	standZ: number,
	bossFaceX: number,
	bossFaceZ: number,
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	monsterId: number,
	swingIndex: number,
	totalSwings: number,
	swingElapsed: number,
	swingSpeedMult: number,
	aimLocked: boolean,
	aimDirX: number,
	aimDirZ: number,
	trajectory: KettlebellTrajectory?,
	projectilePhase: KettlebellProjectilePhase,
	projectileElapsed: number,
	counterDamageDealt: number,
	counterThreshold: number,
	resolved: boolean,
	grantToppleDownReward: boolean,
	downDurationSec: number,
}

export type TreadmillSpeedTierInfo = {
	tier: number,
	speedLabel: number,
	clipName: string,
	animSpeed: number,
	trimKind: "walk" | "chase" | "sprint",
}

export type TreadmillContactTrims = {
	walk: number,
	chase: number,
	sprint: number,
}

export type TreadmillReboundProfile = {
	wallInsetStuds: number,
	lateralOffsetStuds: number,
	yawOffsetDeg: number,
}

export type TreadmillPlacementContext = {
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	bossX: number,
	bossZ: number,
	bossScale: number?,
	monsterId: number?,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?,
	baseAngleRad: number?,
}

export type TreadmillPlacement = {
	treadmillX: number,
	treadmillZ: number,
	treadmillScale: number,
	beltTopY: number,
	bossDeckX: number,
	bossDeckZ: number,
	consoleX: number,
	consoleZ: number,
	faceX: number,
	faceZ: number,
	rearX: number,
	rearZ: number,
	wallImpactX: number,
	wallImpactZ: number,
	reboundX: number,
	reboundZ: number,
	reboundFaceX: number,
	reboundFaceZ: number,
	reboundYawOffsetDeg: number,
}

export type TreadmillFlightSample = {
	x: number,
	y: number,
	z: number,
	progress: number,
	inFlight: boolean,
}

export type G06SubPhase =
	"TreadmillDrop"
	| "RunningToTreadmill"
	| "RunningOnBelt"
	| "OverdriveSpin"
	| "LaunchingBackward"
	| "WallCrashFall"
	| "Resolved_WallCrashed"
	| "Resolved_Finished"
	| "Cancelled_TailBroken"
	| "Cancelled_Aborted"

export type G06StepEvent =
	"TreadmillRunStarted"
	| "TreadmillMounted"
	| "TreadmillSpeedUp"
	| "TreadmillOverdrive999"
	| "TreadmillLaunched"
	| "TreadmillWallImpact"
	| "TreadmillCrashKnockdown"
	| "TreadmillFinished"

export type TreadmillState = {
	patternId: "G06",
	instanceId: number,
	subPhase: G06SubPhase,
	startedAt: number,
	subPhaseElapsed: number,
	treadmillX: number,
	treadmillZ: number,
	treadmillScale: number,
	beltTopY: number,
	bossDeckX: number,
	bossDeckZ: number,
	consoleX: number,
	consoleZ: number,
	faceX: number,
	faceZ: number,
	rearX: number,
	rearZ: number,
	wallImpactX: number,
	wallImpactZ: number,
	reboundX: number,
	reboundZ: number,
	reboundFaceX: number,
	reboundFaceZ: number,
	reboundYawOffsetDeg: number,
	monsterId: number,
	speedTier: number,
	speedValue: number,
	buttonHitCount: number,
	buttonCooldownRemaining: number,
	launchStartX: number,
	launchStartZ: number,
	launchDurationSec: number,
	launchApexHeight: number,
	despawnTreadmillOnLaunch: boolean,
	resolved: boolean,
	grantWallCrashDownReward: boolean,
	downDurationSec: number,
}

export type PushUpWavePattern = "Plus" | "Cross"

export type PushUpPitchProfile = {
	spineBaseY: number,
	spineSpan: number,
	dipPitchDeg: number,
	extendPitchDeg: number,
}

export type PushUpBackPlateProfile = {
	plateScale: number,
	stackSpacingStuds: number,
	backHeightFactor: number,
	backHeightDropU: number,
	backOffsetZFactor: number,
	backTiltDeg: number,
}

export type PushUpPlacementContext = {
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	bossX: number,
	bossZ: number,
	bossScale: number?,
	monsterId: number?,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?,
	baseAngleRad: number?,
}

export type PushUpPlacement = {
	matX: number,
	matZ: number,
	matScale: number,
	matTopY: number,
	faceX: number,
	faceZ: number,
	rearX: number,
	rearZ: number,
}

export type G05SubPhase =
	"MatDrop"
	| "RunningToMat"
	| "PushUpMadness"
	| "CrushCollapse"
	| "FinisherFlex"
	| "Exhausted"
	| "Resolved_Crushed"
	| "Resolved_Completed"
	| "Cancelled_TailBroken"
	| "Cancelled_Aborted"

export type G05StepEvent =
	"PushUpRunStarted"
	| "PushUpStarted"
	| "PushUpRepStarted"
	| "PushUpShockwave"
	| "PushUpCrushCollapse"
	| "PushUpCrushKnockdown"
	| "PushUpFinisherFlex"
	| "PushUpFinisherPulse"
	| "PushUpExhausted"
	| "PushUpCompleted"

export type PushUpState = {
	patternId: "G05",
	instanceId: number,
	subPhase: G05SubPhase,
	startedAt: number,
	subPhaseElapsed: number,
	matX: number,
	matZ: number,
	matScale: number,
	matTopY: number,
	faceX: number,
	faceZ: number,
	rearX: number,
	rearZ: number,
	monsterId: number,
	repIndex: number,
	totalReps: number,
	repElapsed: number,
	repDurationSec: number,
	repSpeedMult: number,
	wavePattern: PushUpWavePattern,
	repShockwaveFired: boolean,
	shockwavesEmitted: number,
	finisherPulseFired: boolean,
	backLoadDamage: number,
	backLoadThreshold: number,
	backPlates: number,
	laneHalfWidth: number,
	laneLength: number,
	shockwaveDamageMult: number,
	finisherDamageMult: number,
	resolved: boolean,
	grantCrushDownReward: boolean,
	downDurationSec: number,
}

export type CheatDayFoodKind = "Burger" | "Pizza" | "Chicken"
export type CheatDayClaimer = "None" | "Player" | "Boss"

export type CheatDayFoodSpawn = {
	slotIndex: number,
	kind: CheatDayFoodKind,
	prefabName: string,
	x: number,
	z: number,
}

export type CheatDayFoodSlot = {
	slotIndex: number,
	kind: CheatDayFoodKind,
	prefabName: string,
	x: number,
	z: number,
	claimedBy: CheatDayClaimer,
	claimedByUserId: number?,
}

export type CheatDayPlacementContext = {
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	bossX: number,
	bossZ: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?,
	baseAngleRad: number?,
}

export type CheatDayPlacement = {
	foodScale: number,
	pickupRadius: number,
	foods: { CheatDayFoodSpawn },
}

export type CheatDayPlayerSample = {
	userId: number,
	x: number,
	z: number,
	alive: boolean?,
}

export type CheatDayBuffState = {
	stacks: number,
	atkBonus: number,
	atkMult: number,
	expiresAt: number,
}

export type G07SubPhase =
	"FoodDrop"
	| "FoodRace"
	| "BossEat"
	| "BellySlam"
	| "Tantrum"
	| "Exhausted"
	| "Resolved_TantrumDown"
	| "Resolved_Fed"
	| "Cancelled_TailBroken"
	| "Cancelled_Aborted"

export type G07StepEventKind =
	"CheatDayRaceStarted"
	| "CheatDayPlayerClaimed"
	| "CheatDayBossRetargeted"
	| "CheatDayBossClaimed"
	| "CheatDayBellySlamStarted"
	| "CheatDayBellySlamImpact"
	| "CheatDayRaceResumed"
	| "CheatDayTantrumStarted"
	| "CheatDayTantrumKnockdown"
	| "CheatDayExhausted"
	| "CheatDayCompleted"

export type G07StepEvent = {
	kind: G07StepEventKind,
	slotIndex: number?,
	foodKind: CheatDayFoodKind?,
	userId: number?,
	x: number?,
	z: number?,
	radius: number?,
	targetSlotIndex: number?,
}

export type CheatDayState = {
	patternId: "G07",
	instanceId: number,
	subPhase: G07SubPhase,
	startedAt: number,
	subPhaseElapsed: number,
	raceElapsed: number,
	monsterId: number,
	foodScale: number,
	pickupRadius: number,
	foods: { CheatDayFoodSlot },
	targetSlotIndex: number?,
	activeEatSlotIndex: number?,
	bossStolenPauseRemaining: number,
	playerClaimedCount: number,
	bossClaimedCount: number,
	bellySlamCount: number,
	bellySlamImpactFired: boolean,
	bellySlamOriginX: number,
	bellySlamOriginZ: number,
	bellySlamRadius: number,
	bellySlamDamageMult: number,
	resolved: boolean,
	grantTantrumDownReward: boolean,
	downDurationSec: number,
}

export type FlexBattleTimingRadii = {
	outerRadius: number,
	innerRadius: number,
}

export type FlexBattlePlacementContext = {
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	bossX: number,
	bossZ: number,
	monsterId: number?,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?,
	baseAngleRad: number?,
}

export type FlexBattlePlacement = {
	podiumX: number,
	podiumZ: number,
	facingYawRad: number,
	podiumScale: number,
	deckTopY: number,
	outerRingRadius: number,
	innerRingRadius: number,
}

export type G08SubPhase =
	"PodiumDrop"
	| "RunToPodium"
	| "RoundTelegraph"
	| "FlexWindow"
	| "RoundResult"
	| "PrideCollapse"
	| "ChampionPose"
	| "Exhausted"
	| "Resolved_PlayerWin"
	| "Resolved_BossWin"
	| "Cancelled_TailBroken"
	| "Cancelled_Aborted"

export type G08StepEventKind =
	"FlexBattleRunStarted"
	| "FlexBattleRoundStarted"
	| "FlexBattleWindowOpened"
	| "FlexBattleEarlyMiss"
	| "FlexBattleRoundWonByPlayer"
	| "FlexBattleRoundWonByBoss"
	| "FlexBattleShockwaveImpact"
	| "FlexBattlePrideCollapseStarted"
	| "FlexBattleCollapseKnockdown"
	| "FlexBattleChampionPoseStarted"
	| "FlexBattleExhausted"
	| "FlexBattleCompleted"

export type G08StepEvent = {
	kind: G08StepEventKind,
	roundIndex: number?,
	playerWins: number?,
	bossWins: number?,
	userId: number?,
	x: number?,
	z: number?,
	radius: number?,
	damageMult: number?,
	isChampion: boolean?,
	telegraphSec: number?,
	windowSec: number?,
}

export type FlexBattleHitOutcome = "Ignored" | "EarlyLockedOut" | "LockedOut" | "PlayerRoundWon"

export type FlexBattleState = {
	patternId: "G08",
	instanceId: number,
	subPhase: G08SubPhase,
	startedAt: number,
	totalElapsed: number,
	subPhaseElapsed: number,
	monsterId: number,
	podiumX: number,
	podiumZ: number,
	facingYawRad: number,
	podiumScale: number,
	deckTopY: number,
	outerRingRadius: number,
	innerRingRadius: number,
	roundIndex: number,
	roundTelegraphSec: number,
	roundWindowSec: number,
	playerWins: number,
	bossWins: number,
	lastRoundWinner: "None" | "Player" | "Boss",
	lastWinnerUserId: number?,
	earlyLockoutUntil: { [number]: number },
	roundShockwaveFired: boolean,
	shockwaveCount: number,
	resolved: boolean,
	grantCollapseDownReward: boolean,
	downDurationSec: number,
}

export type ActiveComedyState =
	MirrorState
	| SquatState
	| ProteinState
	| KettlebellState
	| TreadmillState
	| PushUpState
	| CheatDayState
	| FlexBattleState

BossGymComedyRules.MIRROR_DIST_RATIO = 0.72
BossGymComedyRules.FLEX_CLIP_NAME = "Boss_Gym_Intro_Flex"
BossGymComedyRules.FLEX_CLIP_LENGTH_SEC = 59 / 30
BossGymComedyRules.FLEX_POSE_BEATS_SEC = { 0.0, 1.2 }
BossGymComedyRules.FLEX_VFX_DELAY_SEC = 0.20
BossGymComedyRules.MIRROR_ARRIVAL_TOLERANCE_STUDS = 2.5
BossGymComedyRules.MIN_MIRROR_HP = 100
BossGymComedyRules.B15_CLIMAX_HP_THRESHOLD = 0.30
BossGymComedyRules.SQUAT_CLIP_NAME = "Boss_Gym_Exercise_OverheadSquat"
BossGymComedyRules.SQUAT_CLIP_LENGTH_SEC = 56 / 30
BossGymComedyRules.SQUAT_WINDOW_START_SEC = 0
BossGymComedyRules.SQUAT_BOTTOM_SEC = 27 / 30
BossGymComedyRules.SQUAT_WINDOW_END_SEC = 53 / 30
BossGymComedyRules.FALLBACK_CLIP_NAME = "Boss_Gym_Defeat_FallBack"
BossGymComedyRules.FALLBACK_CLIP_LENGTH_SEC = 59 / 30
BossGymComedyRules.FALLBACK_BLEND_OUT_SEC = 1.15
BossGymComedyRules.BARBELL_DIST_RATIO = 38 / 75
BossGymComedyRules.BARBELL_STAND_OFFSET_STUDS = 15
BossGymComedyRules.BARBELL_BASE_HALF_LENGTH_STUDS = 13.05
BossGymComedyRules.BARBELL_PLATE_RADII = { 1.65, 1.94, 2.22, 2.52, 3.00 }
BossGymComedyRules.BARBELL_FLOOR_LIFT_MARGIN = 0.05
BossGymComedyRules.BARBELL_ARRIVAL_TOLERANCE_STUDS = 2.5
BossGymComedyRules.MIN_TOPPLE_THRESHOLD = 50
BossGymComedyRules.PROTEIN_DRINK_CLIP_NAME = "Boss_Gym_Comedy_ProteinDrink"
BossGymComedyRules.PROTEIN_DRINK_CLIP_LENGTH_SEC = 1.8
BossGymComedyRules.PROTEIN_GULP_BEATS_SEC = { 0.65, 1.10 }
BossGymComedyRules.PROTEIN_THROW_CLIP_NAME = "Boss_Common_Throw_Dumbbell"
BossGymComedyRules.PROTEIN_THROW_RELEASE_SEC = 31 / 30
BossGymComedyRules.SHAKER_REST_OFFSET_Y = 2.20
BossGymComedyRules.SHAKER_DIST_RATIO = 51 / 75
BossGymComedyRules.SHAKER_STAND_OFFSET_STUDS = 10
BossGymComedyRules.SHAKER_ARRIVAL_TOLERANCE_STUDS = 2.5
BossGymComedyRules.SHAKER_LIQUID_MAX_STAGE = 4
BossGymComedyRules.SHAKER_SPOUT_LOCAL = { x = 0, y = 3.36, z = 0.69 }
BossGymComedyRules.MIN_PROTEIN_INTERRUPT_DAMAGE = 100
BossGymComedyRules.KETTLEBELL_SWING_CLIP_NAME = "Boss_Gym_Exercise_KettlebellSwing"
BossGymComedyRules.KETTLEBELL_SWING_CLIP_LENGTH_SEC = 59 / 30
BossGymComedyRules.KETTLEBELL_SWING_BOTTOM_SEC = 0
BossGymComedyRules.KETTLEBELL_SWING_RELEASE_SEC = 11 / 30
BossGymComedyRules.KETTLEBELL_STUMBLE_ENTRY_CLIP_NAME = "Boss_Common_Brake"
BossGymComedyRules.KETTLEBELL_STUMBLE_LOOP_CLIP_NAME = "Boss_Common_Stun_Loop"
BossGymComedyRules.KETTLEBELL_REST_OFFSET_Y = 0.81
BossGymComedyRules.KETTLEBELL_BODY_RADIUS_STUDS = 1.40
BossGymComedyRules.KETTLEBELL_DIST_RATIO = 40 / 75
BossGymComedyRules.KETTLEBELL_STAND_OFFSET_STUDS = 10
BossGymComedyRules.KETTLEBELL_ARRIVAL_TOLERANCE_STUDS = 2.5
BossGymComedyRules.MIN_KETTLEBELL_COUNTER_DAMAGE = 80
BossGymComedyRules.TREADMILL_WALK_CLIP_NAME = "Boss_Common_Walk_Loop"
BossGymComedyRules.TREADMILL_CHASE_CLIP_NAME = "Boss_Common_Chase_Loop"
BossGymComedyRules.TREADMILL_SPRINT_CLIP_NAME = "Boss_Common_Charge_Sprint_Loop"
BossGymComedyRules.TREADMILL_FLAIL_CLIP_NAME = "Boss_Common_Knockdown_Flail_Loop"
BossGymComedyRules.TREADMILL_FLAIL_ANIM_SPEED = 1.30
BossGymComedyRules.TREADMILL_SPEED_VALUES = { 10, 20, 40, 80, 999 }
BossGymComedyRules.TREADMILL_DIST_RATIO = 28 / 75
BossGymComedyRules.TREADMILL_BELT_TOP_Y = 1.28
BossGymComedyRules.TREADMILL_BOSS_DECK_OFFSET_Z = 1.55
BossGymComedyRules.TREADMILL_CONSOLE_HITBOX_OFFSET_Z = -5.80
BossGymComedyRules.TREADMILL_REAR_LIP_OFFSET_Z = 7.67
BossGymComedyRules.TREADMILL_ARRIVAL_TOLERANCE_STUDS = 2.5
BossGymComedyRules.TREADMILL_FLIGHT_APEX_HEIGHT = 10.0
BossGymComedyRules.PUSHUP_CLIP_NAME = "Boss_Gym_Exercise_PushUp"
BossGymComedyRules.PUSHUP_CRUSH_CLIP_NAME = "Boss_Common_Knockdown_Loop"
BossGymComedyRules.PUSHUP_CLIP_LENGTH_SEC = 1.5333333
BossGymComedyRules.PUSHUP_BOTTOM_NORMALIZED = 1 / 46
BossGymComedyRules.PUSHUP_IMPACT_NORMALIZED = 45 / 46
BossGymComedyRules.PUSHUP_REP_SPEED_MULTS = { 1.00, 1.10, 1.22, 1.38, 1.55 }
BossGymComedyRules.PUSHUP_MAX_BACK_PLATES = 3
BossGymComedyRules.PUSHUP_MAT_DIST_RATIO = 18 / 75
BossGymComedyRules.PUSHUP_MAT_TOP_Y = 0.43
BossGymComedyRules.PUSHUP_BOSS_FORWARD_OFFSET_Z = 0
BossGymComedyRules.PUSHUP_ARRIVAL_TOLERANCE_STUDS = 2.5
BossGymComedyRules.CHEAT_DAY_TANTRUM_CLIP_NAME = "Boss_Common_Knockdown_Flail_Loop"
BossGymComedyRules.CHEAT_DAY_TANTRUM_CLIP_LENGTH_SEC = 0.800
BossGymComedyRules.CHEAT_DAY_TANTRUM_GROGGY_CROSSFADE_SEC = 0.35
BossGymComedyRules.CHEAT_DAY_BELLY_SLAM_CLIP_NAME = "Boss_Common_LeapSlam"
BossGymComedyRules.CHEAT_DAY_BELLY_SLAM_SPEED_MULT = 2.20
BossGymComedyRules.CHEAT_DAY_BELLY_SLAM_CAST_SEC = 1.250
BossGymComedyRules.CHEAT_DAY_BELLY_SLAM_IMPACT_NORMALIZED = 1.25 / 2.75
BossGymComedyRules.CHEAT_DAY_BOSS_EAT_CLIP_NAME = "Boss_Gym_Comedy_ProteinDrink"
BossGymComedyRules.CHEAT_DAY_BOSS_EAT_SPEED_MULT = 2.10
BossGymComedyRules.CHEAT_DAY_BOSS_EAT_SEC = 0.857
BossGymComedyRules.CHEAT_DAY_FOOD_SCALE = 1.20
BossGymComedyRules.CHEAT_DAY_FOOD_DIST_RATIO = 24 / 75
BossGymComedyRules.CHEAT_DAY_PICKUP_RADIUS = 7.0
BossGymComedyRules.CHEAT_DAY_BOSS_RUN_SPEED = 14.0
BossGymComedyRules.FLEX_BATTLE_PODIUM_PREFAB_NAME = "G08FlexPodium"
BossGymComedyRules.FLEX_BATTLE_POSE_CLIP_NAME = "Boss_Gym_Intro_Flex"
BossGymComedyRules.FLEX_BATTLE_POSE_CLIP_LENGTH_SEC = 1.967
BossGymComedyRules.FLEX_BATTLE_POSE_SPEED_MULT = 1.0
BossGymComedyRules.FLEX_BATTLE_POSE_LOOPED = true
BossGymComedyRules.FLEX_BATTLE_FLINCH_CLIP_NAME = "Boss_Common_HitFlinch"
BossGymComedyRules.FLEX_BATTLE_FLINCH_CLIP_LENGTH_SEC = 0.320
BossGymComedyRules.FLEX_BATTLE_FLINCH_SPEED_MULT = 0.58181818
BossGymComedyRules.FLEX_BATTLE_COLLAPSE_CLIP_NAME = "Boss_Gym_Defeat_FallBack"
BossGymComedyRules.FLEX_BATTLE_COLLAPSE_CLIP_LENGTH_SEC = 1.967
BossGymComedyRules.FLEX_BATTLE_COLLAPSE_PAUSE_NORMALIZED = 0.97
BossGymComedyRules.FLEX_BATTLE_COLLAPSE_GROGGY_CROSSFADE_SEC = 0.35
BossGymComedyRules.FLEX_BATTLE_SHOCKWAVE_CLIP_NAME = "Boss_Common_StompWave"
BossGymComedyRules.FLEX_BATTLE_SHOCKWAVE_CLIP_LENGTH_SEC = 1.867
BossGymComedyRules.FLEX_BATTLE_SHOCKWAVE_SPEED_MULT = 1.77777778
BossGymComedyRules.FLEX_BATTLE_SHOCKWAVE_IMPACT_NORMALIZED = 0.39285715
BossGymComedyRules.FLEX_BATTLE_ARRIVAL_TOLERANCE_STUDS = 3.5
BossGymComedyRules.FLEX_BATTLE_WALL_CLEARANCE_STUDS = 14.0
BossGymComedyRules.FLEX_BATTLE_DOORWAY_PAD_STUDS = 12.0
BossGymComedyRules.FLEX_BATTLE_FORBIDDEN_PAD_STUDS = 12.0

local PILOT_B13 = 113
local PILOT_B15 = 115
local FLOOR_BOSS_ID_MIN = 101
local FLOOR_BOSS_ID_MAX = 115
local COMEDY_PATTERN_IDS: { [string]: ComedyPatternId } = {
	G01 = "G01",
	G02 = "G02",
	G03 = "G03",
	G04 = "G04",
	G05 = "G05",
	G06 = "G06",
	G07 = "G07",
	G08 = "G08",
}
local ANGLE_SAMPLES = 16
local TWO_PI = math.pi * 2
local WALL_CLEARANCE_STUDS = 12
local STAND_INSET_STUDS = 8
local DOORWAY_PAD_STUDS = 8
local DEFAULT_DOORWAY_WIDTH = 16
local FORBIDDEN_PAD_STUDS = 10
local PREFERRED_DIST_MIN = 14
local PREFERRED_DIST_MAX = 58
local PREFERRED_DIST_TARGET = 32
local BARBELL_WALL_CLEARANCE_STUDS = 10
local BARBELL_PREFERRED_DIST_MIN = 12
local BARBELL_PREFERRED_DIST_MAX = 56
local BARBELL_PREFERRED_DIST_TARGET = 28
local SHAKER_PREFERRED_DIST_MIN = 16
local SHAKER_PREFERRED_DIST_MAX = 56
local SHAKER_PREFERRED_DIST_TARGET = 34
local KETTLEBELL_PREFERRED_DIST_MIN = 14
local KETTLEBELL_PREFERRED_DIST_MAX = 54
local KETTLEBELL_PREFERRED_DIST_TARGET = 30
local TREADMILL_PREFERRED_DIST_MIN = 10
local TREADMILL_PREFERRED_DIST_MAX = 56
local TREADMILL_PREFERRED_DIST_TARGET = 28
local TREADMILL_REAR_LANE_CLEARANCE = 18
local TREADMILL_WALL_IMPACT_PAD = 8
local TREADMILL_WALL_IMPACT_INSET = 5
local TREADMILL_REBOUND_LIP_PAD = 4
local TREADMILL_REBOUND_WALL_INSET = 10
local TREADMILL_LAUNCH_WALL_SPLIT = 0.78
local PUSHUP_DOORWAY_PAD_STUDS = 10
local PUSHUP_FORBIDDEN_PAD_STUDS = 12
local PUSHUP_WALL_CLEARANCE_STUDS = 8.0
local PUSHUP_MAT_HALF_EXTENT = 8.4
local PUSHUP_PREFERRED_DIST_MIN = 8
local PUSHUP_PREFERRED_DIST_MAX = 48
local PUSHUP_PREFERRED_DIST_TARGET = 20
local PUSHUP_FINISHER_PULSE_SEC = 0.55
local CHEAT_DAY_ANGLE_SAMPLES = 12
local CHEAT_DAY_DOORWAY_PAD_STUDS = 10
local CHEAT_DAY_FORBIDDEN_PAD_STUDS = 10
local CHEAT_DAY_WALL_PAD_STUDS = 6.0
local CHEAT_DAY_MIN_DIST_STUDS = 8
local CHEAT_DAY_CLAMP_INSET_STUDS = 8
local CHEAT_DAY_MIN_ARENA_RADIUS = 16
local CHEAT_DAY_BOSS_CLEARANCE_STUDS = 12
local CHEAT_DAY_FOOD_KINDS: { CheatDayFoodKind } = { "Burger", "Pizza", "Chicken" }
local CHEAT_DAY_FOOD_PREFABS: { string } = { "G07CheatBurger", "G07CheatPizza", "G07CheatChicken" }
local FLEX_BATTLE_ANGLE_SAMPLES = 12
local FLEX_BATTLE_RADIAL_DIST_MAX = 20
local FLEX_BATTLE_RADIAL_DIST_RATIO = 0.28
local FLEX_BATTLE_TELEGRAPH_STEP_SEC = 0.15
local FLEX_BATTLE_TELEGRAPH_FLOOR_SEC = 0.55
local FLEX_BATTLE_WINDOW_STEP_SEC = 0.07
local FLEX_BATTLE_WINDOW_FLOOR_SEC = 0.35
local INV_SQRT2 = math.sqrt(0.5)
local DEFAULT_BOSS_SCALE = 1
local BEAT_EPS = 1e-9
local CANDIDATE_ROLL_MAX = 1 - 1e-9
local FLEX_VFX_BEATS_SEC = {
	BossGymComedyRules.FLEX_POSE_BEATS_SEC[1] + BossGymComedyRules.FLEX_VFX_DELAY_SEC,
	BossGymComedyRules.FLEX_POSE_BEATS_SEC[2] + BossGymComedyRules.FLEX_VFX_DELAY_SEC,
}

local DEFAULT_CONFIG: ComedyConfig = {
	minElapsedSec = 12,
	hpGateRatio = 0.65,
	fallbackElapsedSec = 35,
	minHpRatio = 0.15,
	cooldownSec = 40,
	maxPerEncounter = 3,
	g02MirrorHpRatio = 0.04,
	g02SpottedSec = 1.20,
	g02RunTimeoutSec = 3.0,
	g02FlexDurationSec = 7.5,
	g02ShockFreezeSec = 0.55,
	g02ShatterDownSec = 5.5,
	g02TailBreakMult = 3.0,
	g03TotalReps = 5,
	g03DropSec = 1.20,
	g03RunTimeoutSec = 3.0,
	g03LegKnockdownMult = 3.0,
	g03ToppleThresholdRatio = 0.75,
	g03ToppleFallSec = 1.15,
	g03ToppleDownSec = 5.0,
	g03ExhaustedSec = 2.5,
	g03ShockwaveDamageMult = 0.85,
	g01SpottedSec = 1.20,
	g01RunTimeoutSec = 3.0,
	g01DrinkDurationSec = 5.0,
	g01TargetClearSec = 55.0,
	g01InterruptDpsSec = 3.0,
	g01SpitTakeSec = 0.65,
	g01InterruptDownSec = 5.0,
	g01TossFlexSec = 1.65,
	g01RageDurationSec = 8.0,
	g01RageDamageMult = 1.40,
	g01RageSpeedMult = 1.30,
	g01RageExhaustedSec = 2.0,
	g01MaxCombinedSpeedMult = 1.45,
	g04TotalSwings = 3,
	g04DropSec = 1.20,
	g04RunTimeoutSec = 3.0,
	g04FlightSpeed = 184.0,
	g04FlightDamageMult = 1.15,
	g04BounceDamageMult = 0.95,
	g04BounceDurationSec = 0.60,
	g04SlipRecoilSec = 0.70,
	g04OffBalanceSec = 3.80,
	g04CounterDpsSec = 1.60,
	g04ToppleFallSec = 1.15,
	g04ToppleDownSec = 5.00,
	g06DropSec = 1.20,
	g06RunTimeoutSec = 3.00,
	g06RunDurationSec = 10.00,
	g06ButtonCooldownSec = 0.45,
	g06OverdriveWindupSec = 0.45,
	g06LaunchDurationSec = 0.70,
	g06WallCrashFallSec = 1.15,
	g06WallCrashDownSec = 5.00,
	g06LaunchApexHeight = 10.00,
	g05DropSec = 1.20,
	g05RunTimeoutSec = 3.00,
	g05TotalReps = 5,
	g05ShockwaveDamageMult = 0.85,
	g05FinisherDamageMult = 1.10,
	g05LaneHalfWidth = 5.50,
	g05LaneLength = 68.0,
	g05CrushDpsSec = 2.60,
	g05CrushCollapseSec = 0.55,
	g05CrushDownSec = 5.00,
	g05FinisherFlexSec = 1.15,
	g05ExhaustedSec = 2.00,
	g07DropSec = 1.20,
	g07RaceTimeoutSec = 14.0,
	g07PickupRadius = 7.0,
	g07BossStolenPauseSec = 1.10,
	g07BossEatSec = 0.857,
	g07BellySlamSec = 1.25,
	g07BellySlamRadius = 24.0,
	g07BellySlamDamageMult = 1.15,
	g07PlayerHealRatio = 0.25,
	g07PlayerAtkBonusPerStack = 0.25,
	g07PlayerBuffMaxStacks = 2,
	g07PlayerBuffDurationSec = 10.0,
	g07TantrumSec = 1.60,
	g07TantrumDownSec = 5.00,
	g07ExhaustedSec = 1.80,
	g08DropSec = 1.20,
	g08RunTimeoutSec = 4.0,
	g08WinsRequired = 2,
	g08TelegraphBaseSec = 1.15,
	g08WindowBaseSec = 0.65,
	g08EarlyGraceSec = 0.20,
	g08EarlyLockoutSec = 0.40,
	g08PlayerWinBeatSec = 0.55,
	g08BossShockwaveSec = 1.05,
	g08RoundShockwaveRadius = 22.0,
	g08RoundShockwaveDamageMult = 1.00,
	g08ChampionPoseSec = 1.05,
	g08ChampionShockwaveRadius = 26.0,
	g08ChampionShockwaveDamageMult = 1.25,
	g08CollapseSec = 1.90,
	g08CollapseDownSec = 5.50,
	g08ExhaustedSec = 1.80,
}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function finiteOr(value: any, fallback: number): number
	if isFinite(value) then
		return value
	end
	return fallback
end

local function finitePositive(value: any, fallback: number): number
	if isFinite(value) and (value :: number) > 0 then
		return value :: number
	end
	return fallback
end

local function dist(ax: number, az: number, bx: number, bz: number): number
	local dx = ax - bx
	local dz = az - bz
	return math.sqrt(dx * dx + dz * dz)
end

local function copyConfig(config: ComedyConfig): ComedyConfig
	return {
		minElapsedSec = config.minElapsedSec,
		hpGateRatio = config.hpGateRatio,
		fallbackElapsedSec = config.fallbackElapsedSec,
		minHpRatio = config.minHpRatio,
		cooldownSec = config.cooldownSec,
		maxPerEncounter = config.maxPerEncounter,
		g02MirrorHpRatio = config.g02MirrorHpRatio,
		g02SpottedSec = config.g02SpottedSec,
		g02RunTimeoutSec = config.g02RunTimeoutSec,
		g02FlexDurationSec = config.g02FlexDurationSec,
		g02ShockFreezeSec = config.g02ShockFreezeSec,
		g02ShatterDownSec = config.g02ShatterDownSec,
		g02TailBreakMult = config.g02TailBreakMult,
		g03TotalReps = config.g03TotalReps,
		g03DropSec = config.g03DropSec,
		g03RunTimeoutSec = config.g03RunTimeoutSec,
		g03LegKnockdownMult = config.g03LegKnockdownMult,
		g03ToppleThresholdRatio = config.g03ToppleThresholdRatio,
		g03ToppleFallSec = config.g03ToppleFallSec,
		g03ToppleDownSec = config.g03ToppleDownSec,
		g03ExhaustedSec = config.g03ExhaustedSec,
		g03ShockwaveDamageMult = config.g03ShockwaveDamageMult,
		g01SpottedSec = config.g01SpottedSec,
		g01RunTimeoutSec = config.g01RunTimeoutSec,
		g01DrinkDurationSec = config.g01DrinkDurationSec,
		g01TargetClearSec = config.g01TargetClearSec,
		g01InterruptDpsSec = config.g01InterruptDpsSec,
		g01SpitTakeSec = config.g01SpitTakeSec,
		g01InterruptDownSec = config.g01InterruptDownSec,
		g01TossFlexSec = config.g01TossFlexSec,
		g01RageDurationSec = config.g01RageDurationSec,
		g01RageDamageMult = config.g01RageDamageMult,
		g01RageSpeedMult = config.g01RageSpeedMult,
		g01RageExhaustedSec = config.g01RageExhaustedSec,
		g01MaxCombinedSpeedMult = config.g01MaxCombinedSpeedMult,
		g04TotalSwings = config.g04TotalSwings,
		g04DropSec = config.g04DropSec,
		g04RunTimeoutSec = config.g04RunTimeoutSec,
		g04FlightSpeed = config.g04FlightSpeed,
		g04FlightDamageMult = config.g04FlightDamageMult,
		g04BounceDamageMult = config.g04BounceDamageMult,
		g04BounceDurationSec = config.g04BounceDurationSec,
		g04SlipRecoilSec = config.g04SlipRecoilSec,
		g04OffBalanceSec = config.g04OffBalanceSec,
		g04CounterDpsSec = config.g04CounterDpsSec,
		g04ToppleFallSec = config.g04ToppleFallSec,
		g04ToppleDownSec = config.g04ToppleDownSec,
		g06DropSec = config.g06DropSec,
		g06RunTimeoutSec = config.g06RunTimeoutSec,
		g06RunDurationSec = config.g06RunDurationSec,
		g06ButtonCooldownSec = config.g06ButtonCooldownSec,
		g06OverdriveWindupSec = config.g06OverdriveWindupSec,
		g06LaunchDurationSec = config.g06LaunchDurationSec,
		g06WallCrashFallSec = config.g06WallCrashFallSec,
		g06WallCrashDownSec = config.g06WallCrashDownSec,
		g06LaunchApexHeight = config.g06LaunchApexHeight,
		g05DropSec = config.g05DropSec,
		g05RunTimeoutSec = config.g05RunTimeoutSec,
		g05TotalReps = config.g05TotalReps,
		g05ShockwaveDamageMult = config.g05ShockwaveDamageMult,
		g05FinisherDamageMult = config.g05FinisherDamageMult,
		g05LaneHalfWidth = config.g05LaneHalfWidth,
		g05LaneLength = config.g05LaneLength,
		g05CrushDpsSec = config.g05CrushDpsSec,
		g05CrushCollapseSec = config.g05CrushCollapseSec,
		g05CrushDownSec = config.g05CrushDownSec,
		g05FinisherFlexSec = config.g05FinisherFlexSec,
		g05ExhaustedSec = config.g05ExhaustedSec,
		g07DropSec = config.g07DropSec,
		g07RaceTimeoutSec = config.g07RaceTimeoutSec,
		g07PickupRadius = config.g07PickupRadius,
		g07BossStolenPauseSec = config.g07BossStolenPauseSec,
		g07BossEatSec = config.g07BossEatSec,
		g07BellySlamSec = config.g07BellySlamSec,
		g07BellySlamRadius = config.g07BellySlamRadius,
		g07BellySlamDamageMult = config.g07BellySlamDamageMult,
		g07PlayerHealRatio = config.g07PlayerHealRatio,
		g07PlayerAtkBonusPerStack = config.g07PlayerAtkBonusPerStack,
		g07PlayerBuffMaxStacks = config.g07PlayerBuffMaxStacks,
		g07PlayerBuffDurationSec = config.g07PlayerBuffDurationSec,
		g07TantrumSec = config.g07TantrumSec,
		g07TantrumDownSec = config.g07TantrumDownSec,
		g07ExhaustedSec = config.g07ExhaustedSec,
		g08DropSec = config.g08DropSec,
		g08RunTimeoutSec = config.g08RunTimeoutSec,
		g08WinsRequired = config.g08WinsRequired,
		g08TelegraphBaseSec = config.g08TelegraphBaseSec,
		g08WindowBaseSec = config.g08WindowBaseSec,
		g08EarlyGraceSec = config.g08EarlyGraceSec,
		g08EarlyLockoutSec = config.g08EarlyLockoutSec,
		g08PlayerWinBeatSec = config.g08PlayerWinBeatSec,
		g08BossShockwaveSec = config.g08BossShockwaveSec,
		g08RoundShockwaveRadius = config.g08RoundShockwaveRadius,
		g08RoundShockwaveDamageMult = config.g08RoundShockwaveDamageMult,
		g08ChampionPoseSec = config.g08ChampionPoseSec,
		g08ChampionShockwaveRadius = config.g08ChampionShockwaveRadius,
		g08ChampionShockwaveDamageMult = config.g08ChampionShockwaveDamageMult,
		g08CollapseSec = config.g08CollapseSec,
		g08CollapseDownSec = config.g08CollapseDownSec,
		g08ExhaustedSec = config.g08ExhaustedSec,
	}
end

local function copyScheduler(scheduler: SchedulerState): SchedulerState
	local usedPatterns: { [string]: boolean } = {}
	if type(scheduler.usedPatterns) == "table" then
		for patternId, used in scheduler.usedPatterns do
			usedPatterns[patternId] = used
		end
	end
	return {
		monsterId = scheduler.monsterId,
		usedCount = scheduler.usedCount,
		usedPatterns = usedPatterns,
		lastEndedAt = scheduler.lastEndedAt,
	}
end

local function copyMirror(state: MirrorState): MirrorState
	return {
		patternId = "G02",
		instanceId = state.instanceId,
		subPhase = state.subPhase,
		startedAt = state.startedAt,
		subPhaseElapsed = state.subPhaseElapsed,
		mirrorX = state.mirrorX,
		mirrorZ = state.mirrorZ,
		mirrorFaceX = state.mirrorFaceX,
		mirrorFaceZ = state.mirrorFaceZ,
		mirrorScale = state.mirrorScale,
		standX = state.standX,
		standZ = state.standZ,
		bossFaceX = state.bossFaceX,
		bossFaceZ = state.bossFaceZ,
		mirrorHp = state.mirrorHp,
		mirrorMaxHp = state.mirrorMaxHp,
		tailAlreadyBrokenAtStart = state.tailAlreadyBrokenAtStart == true,
		showTailHint = state.showTailHint == true,
		flexCycleElapsed = state.flexCycleElapsed,
		nextBeatIndex = state.nextBeatIndex,
		flexBeatCount = state.flexBeatCount,
		resolved = state.resolved == true,
		grantMirrorDownReward = state.grantMirrorDownReward == true,
		downDurationSec = state.downDurationSec,
	}
end

local function copySquat(state: SquatState): SquatState
	return {
		patternId = "G03",
		instanceId = state.instanceId,
		subPhase = state.subPhase,
		startedAt = state.startedAt,
		subPhaseElapsed = state.subPhaseElapsed,
		barbellX = state.barbellX,
		barbellZ = state.barbellZ,
		barAxisX = state.barAxisX,
		barAxisZ = state.barAxisZ,
		barbellScale = state.barbellScale,
		standX = state.standX,
		standZ = state.standZ,
		bossFaceX = state.bossFaceX,
		bossFaceZ = state.bossFaceZ,
		repIndex = state.repIndex,
		totalReps = state.totalReps,
		platePairs = state.platePairs,
		repElapsed = state.repElapsed,
		repShockwaveFired = state.repShockwaveFired == true,
		shockwavesEmitted = state.shockwavesEmitted,
		finisherEmitted = state.finisherEmitted == true,
		legBuildup = state.legBuildup,
		legToppleThreshold = state.legToppleThreshold,
		resolved = state.resolved == true,
		grantToppleDownReward = state.grantToppleDownReward == true,
		downDurationSec = state.downDurationSec,
	}
end

local function copyProtein(state: ProteinState): ProteinState
	return {
		patternId = "G01",
		instanceId = state.instanceId,
		subPhase = state.subPhase,
		startedAt = state.startedAt,
		subPhaseElapsed = state.subPhaseElapsed,
		shakerX = state.shakerX,
		shakerZ = state.shakerZ,
		shakerScale = state.shakerScale,
		standX = state.standX,
		standZ = state.standZ,
		bossFaceX = state.bossFaceX,
		bossFaceZ = state.bossFaceZ,
		liquidStage = state.liquidStage,
		drinkCycleElapsed = state.drinkCycleElapsed,
		nextGulpBeatIndex = state.nextGulpBeatIndex,
		gulpBeatCount = state.gulpBeatCount,
		damageDealt = state.damageDealt,
		interruptThreshold = state.interruptThreshold,
		tossReleased = state.tossReleased == true,
		resolved = state.resolved == true,
		grantInterruptDownReward = state.grantInterruptDownReward == true,
		downDurationSec = state.downDurationSec,
		grantProteinRageBuff = state.grantProteinRageBuff == true,
		rageDurationSec = state.rageDurationSec,
		rageExhaustedSec = state.rageExhaustedSec,
	}
end

local function copyProteinBuff(buff: ProteinBuffState): ProteinBuffState
	return {
		phase = buff.phase,
		remainingSec = buff.remainingSec,
		exhaustedSec = buff.exhaustedSec,
		damageMult = buff.damageMult,
		speedMult = buff.speedMult,
	}
end

local function copyTrajectory(trajectory: KettlebellTrajectory?): KettlebellTrajectory?
	if trajectory == nil then
		return nil
	end
	return {
		startX = trajectory.startX,
		startZ = trajectory.startZ,
		startHeight = trajectory.startHeight,
		dirX = trajectory.dirX,
		dirZ = trajectory.dirZ,
		impactX = trajectory.impactX,
		impactZ = trajectory.impactZ,
		flightDist = trajectory.flightDist,
		flightDurationSec = trajectory.flightDurationSec,
		lineHalfWidth = trajectory.lineHalfWidth,
		bounceX = trajectory.bounceX,
		bounceZ = trajectory.bounceZ,
		bounceDist = trajectory.bounceDist,
		bounceDurationSec = trajectory.bounceDurationSec,
		bounceRadius = trajectory.bounceRadius,
		bounceApexHeight = trajectory.bounceApexHeight,
	}
end

local function copyKettlebell(state: KettlebellState): KettlebellState
	return {
		patternId = "G04",
		instanceId = state.instanceId,
		subPhase = state.subPhase,
		startedAt = state.startedAt,
		subPhaseElapsed = state.subPhaseElapsed,
		kettlebellX = state.kettlebellX,
		kettlebellZ = state.kettlebellZ,
		kettlebellScale = state.kettlebellScale,
		standX = state.standX,
		standZ = state.standZ,
		bossFaceX = state.bossFaceX,
		bossFaceZ = state.bossFaceZ,
		arenaCenterX = state.arenaCenterX,
		arenaCenterZ = state.arenaCenterZ,
		arenaRadius = state.arenaRadius,
		monsterId = state.monsterId,
		swingIndex = state.swingIndex,
		totalSwings = state.totalSwings,
		swingElapsed = state.swingElapsed,
		swingSpeedMult = state.swingSpeedMult,
		aimLocked = state.aimLocked == true,
		aimDirX = state.aimDirX,
		aimDirZ = state.aimDirZ,
		trajectory = copyTrajectory(state.trajectory),
		projectilePhase = state.projectilePhase,
		projectileElapsed = state.projectileElapsed,
		counterDamageDealt = state.counterDamageDealt,
		counterThreshold = state.counterThreshold,
		resolved = state.resolved == true,
		grantToppleDownReward = state.grantToppleDownReward == true,
		downDurationSec = state.downDurationSec,
	}
end

local function copyTreadmill(state: TreadmillState): TreadmillState
	return {
		patternId = "G06",
		instanceId = state.instanceId,
		subPhase = state.subPhase,
		startedAt = state.startedAt,
		subPhaseElapsed = state.subPhaseElapsed,
		treadmillX = state.treadmillX,
		treadmillZ = state.treadmillZ,
		treadmillScale = state.treadmillScale,
		beltTopY = state.beltTopY,
		bossDeckX = state.bossDeckX,
		bossDeckZ = state.bossDeckZ,
		consoleX = state.consoleX,
		consoleZ = state.consoleZ,
		faceX = state.faceX,
		faceZ = state.faceZ,
		rearX = state.rearX,
		rearZ = state.rearZ,
		wallImpactX = state.wallImpactX,
		wallImpactZ = state.wallImpactZ,
		reboundX = state.reboundX,
		reboundZ = state.reboundZ,
		reboundFaceX = state.reboundFaceX,
		reboundFaceZ = state.reboundFaceZ,
		reboundYawOffsetDeg = state.reboundYawOffsetDeg,
		monsterId = state.monsterId,
		speedTier = state.speedTier,
		speedValue = state.speedValue,
		buttonHitCount = state.buttonHitCount,
		buttonCooldownRemaining = state.buttonCooldownRemaining,
		launchStartX = state.launchStartX,
		launchStartZ = state.launchStartZ,
		launchDurationSec = state.launchDurationSec,
		launchApexHeight = state.launchApexHeight,
		despawnTreadmillOnLaunch = state.despawnTreadmillOnLaunch == true,
		resolved = state.resolved == true,
		grantWallCrashDownReward = state.grantWallCrashDownReward == true,
		downDurationSec = state.downDurationSec,
	}
end

local function copyPushUp(state: PushUpState): PushUpState
	return {
		patternId = "G05",
		instanceId = state.instanceId,
		subPhase = state.subPhase,
		startedAt = state.startedAt,
		subPhaseElapsed = state.subPhaseElapsed,
		matX = state.matX,
		matZ = state.matZ,
		matScale = state.matScale,
		matTopY = state.matTopY,
		faceX = state.faceX,
		faceZ = state.faceZ,
		rearX = state.rearX,
		rearZ = state.rearZ,
		monsterId = state.monsterId,
		repIndex = state.repIndex,
		totalReps = state.totalReps,
		repElapsed = state.repElapsed,
		repDurationSec = state.repDurationSec,
		repSpeedMult = state.repSpeedMult,
		wavePattern = state.wavePattern,
		repShockwaveFired = state.repShockwaveFired == true,
		shockwavesEmitted = state.shockwavesEmitted,
		finisherPulseFired = state.finisherPulseFired == true,
		backLoadDamage = state.backLoadDamage,
		backLoadThreshold = state.backLoadThreshold,
		backPlates = state.backPlates,
		laneHalfWidth = state.laneHalfWidth,
		laneLength = state.laneLength,
		shockwaveDamageMult = state.shockwaveDamageMult,
		finisherDamageMult = state.finisherDamageMult,
		resolved = state.resolved == true,
		grantCrushDownReward = state.grantCrushDownReward == true,
		downDurationSec = state.downDurationSec,
	}
end

local function clampTotalReps(value: any, fallback: number): number
	local raw = finiteOr(value, fallback)
	return math.clamp(math.floor(raw), 1, 5)
end

local function clampTotalSwings(value: any, fallback: number): number
	local raw = finiteOr(value, fallback)
	return math.clamp(math.floor(raw), 2, 5)
end

local function resolveActiveConfig(config: ComedyConfig?): ComedyConfig
	if config == nil then
		return copyConfig(DEFAULT_CONFIG)
	end
	return BossGymComedyRules.resolveConfig(config :: any)
end

local function unusedCandidate(scheduler: SchedulerState, pool: { ComedyPatternId }): ComedyPatternId?
	for _, patternId in pool do
		if scheduler.usedPatterns[patternId] ~= true then
			return patternId
		end
	end
	return nil
end

local function unusedCandidates(scheduler: SchedulerState, pool: { ComedyPatternId }): { ComedyPatternId }
	local remaining: { ComedyPatternId } = {}
	for _, patternId in pool do
		if scheduler.usedPatterns[patternId] ~= true then
			table.insert(remaining, patternId)
		end
	end
	return remaining
end

local function isFloorBossMonsterId(monsterId: any): boolean
	return isFinite(monsterId)
		and monsterId == math.floor(monsterId)
		and monsterId >= FLOOR_BOSS_ID_MIN
		and monsterId <= FLOOR_BOSS_ID_MAX
end

local function resolveSelectPool(ctx: ComedySelectContext): { ComedyPatternId }?
	local pool = ctx.pool
	if type(pool) ~= "table" or #pool == 0 then
		return nil
	end
	return pool
end

local function clampCandidateRoll(roll: any): number
	if not isFinite(roll) then
		return 0
	end
	return math.clamp(roll :: number, 0, CANDIDATE_ROLL_MAX)
end

local function pickRepeatClearFirst(remaining: { ComedyPatternId }, roll: number): ComedyPatternId?
	local size = #remaining
	if size <= 0 then
		return nil
	end
	if size == 1 then
		return remaining[1]
	end
	if size == 2 then
		return if roll < 0.70 then remaining[1] else remaining[2]
	end
	if size == 3 then
		if roll < 0.60 then
			return remaining[1]
		end
		if roll < 0.80 then
			return remaining[2]
		end
		return remaining[3]
	end
	return remaining[math.floor(roll * size) + 1]
end

local function pickComedyPattern(
	scheduler: SchedulerState,
	pool: { ComedyPatternId },
	ctx: ComedySelectContext
): ComedyPatternId?
	local remaining = unusedCandidates(scheduler, pool)
	if #remaining == 0 then
		return nil
	end
	local roll = clampCandidateRoll(ctx.candidateRoll)
	if scheduler.usedCount == 0 then
		if ctx.repeatClear == true then
			return pickRepeatClearFirst(remaining, roll)
		end
		local signature = pool[1]
		if signature ~= nil and scheduler.usedPatterns[signature] ~= true then
			return signature
		end
		return remaining[1]
	end
	return remaining[math.floor(roll * #remaining) + 1]
end

local function doorwayClearance(doorway: ArenaDoorwaySample): number
	local width = DEFAULT_DOORWAY_WIDTH
	if isFinite(doorway.widthStuds) and (doorway.widthStuds :: number) > 0 then
		width = doorway.widthStuds :: number
	end
	return width * 0.5 + DOORWAY_PAD_STUDS
end

local function minObstacleClearance(
	mirrorX: number,
	mirrorZ: number,
	standX: number,
	standZ: number,
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	mirrorDist: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?
): number
	local minClearance = arenaRadius - mirrorDist
	local standWall = (arenaRadius - STAND_INSET_STUDS) - dist(standX, standZ, arenaCenterX, arenaCenterZ)
	if standWall < minClearance then
		minClearance = standWall
	end
	if type(doorways) == "table" then
		for _, doorway in doorways do
			if isFinite(doorway.x) and isFinite(doorway.z) then
				local required = doorwayClearance(doorway)
				local mirrorGap = dist(mirrorX, mirrorZ, doorway.x, doorway.z) - required
				local standGap = dist(standX, standZ, doorway.x, doorway.z) - required
				if mirrorGap < minClearance then
					minClearance = mirrorGap
				end
				if standGap < minClearance then
					minClearance = standGap
				end
			end
		end
	end
	if type(forbiddenCircles) == "table" then
		for _, circle in forbiddenCircles do
			if isFinite(circle.x) and isFinite(circle.z) then
				local radius = 0
				if isFinite(circle.radius) then
					radius = math.max(0, circle.radius)
				end
				local required = radius + FORBIDDEN_PAD_STUDS
				local mirrorGap = dist(mirrorX, mirrorZ, circle.x, circle.z) - required
				local standGap = dist(standX, standZ, circle.x, circle.z) - required
				if mirrorGap < minClearance then
					minClearance = mirrorGap
				end
				if standGap < minClearance then
					minClearance = standGap
				end
			end
		end
	end
	return minClearance
end

local function candidateBlocked(
	mirrorX: number,
	mirrorZ: number,
	standX: number,
	standZ: number,
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	mirrorDist: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?
): boolean
	if arenaRadius - mirrorDist < WALL_CLEARANCE_STUDS then
		return true
	end
	if not (dist(standX, standZ, arenaCenterX, arenaCenterZ) < arenaRadius - STAND_INSET_STUDS) then
		return true
	end
	if type(doorways) == "table" then
		for _, doorway in doorways do
			if isFinite(doorway.x) and isFinite(doorway.z) then
				local required = doorwayClearance(doorway)
				if
					dist(mirrorX, mirrorZ, doorway.x, doorway.z) < required
					or dist(standX, standZ, doorway.x, doorway.z) < required
				then
					return true
				end
			end
		end
	end
	if type(forbiddenCircles) == "table" then
		for _, circle in forbiddenCircles do
			if isFinite(circle.x) and isFinite(circle.z) then
				local radius = 0
				if isFinite(circle.radius) then
					radius = math.max(0, circle.radius)
				end
				local required = radius + FORBIDDEN_PAD_STUDS
				if
					dist(mirrorX, mirrorZ, circle.x, circle.z) < required
					or dist(standX, standZ, circle.x, circle.z) < required
				then
					return true
				end
			end
		end
	end
	return false
end

local function beatTimeSec(beatIndex: number): number
	local zeroBased = beatIndex - 1
	local cycle = math.floor(zeroBased / 2)
	local slot = (zeroBased % 2) + 1
	return cycle * BossGymComedyRules.FLEX_CLIP_LENGTH_SEC + FLEX_VFX_BEATS_SEC[slot]
end

local function emitFlexBeats(state: MirrorState, flexElapsed: number, events: { G02StepEvent })
	while true do
		local nextBeat = beatTimeSec(state.nextBeatIndex)
		if nextBeat <= flexElapsed + BEAT_EPS then
			table.insert(events, "FlexSparkleBeat")
			state.flexBeatCount += 1
			state.nextBeatIndex += 1
		else
			break
		end
	end
end

local function enterFlexing(state: MirrorState, events: { G02StepEvent })
	state.subPhase = "Flexing"
	state.subPhaseElapsed = 0
	state.flexCycleElapsed = 0
	state.nextBeatIndex = 1
	table.insert(events, "FlexStarted")
end

function BossGymComedyRules.getDefaultConfig(): ComedyConfig
	return copyConfig(DEFAULT_CONFIG)
end

function BossGymComedyRules.resolveConfig(overrides: { [string]: any }?): ComedyConfig
	local resolved = copyConfig(DEFAULT_CONFIG)
	if type(overrides) ~= "table" then
		return resolved
	end
	local source = overrides :: { [string]: any }
	resolved.minElapsedSec = finiteOr(source.minElapsedSec, DEFAULT_CONFIG.minElapsedSec)
	resolved.hpGateRatio = finiteOr(source.hpGateRatio, DEFAULT_CONFIG.hpGateRatio)
	resolved.fallbackElapsedSec = finiteOr(source.fallbackElapsedSec, DEFAULT_CONFIG.fallbackElapsedSec)
	resolved.minHpRatio = finiteOr(source.minHpRatio, DEFAULT_CONFIG.minHpRatio)
	resolved.cooldownSec = finiteOr(source.cooldownSec, DEFAULT_CONFIG.cooldownSec)
	resolved.maxPerEncounter = finiteOr(source.maxPerEncounter, DEFAULT_CONFIG.maxPerEncounter)
	resolved.g02MirrorHpRatio = finiteOr(source.g02MirrorHpRatio, DEFAULT_CONFIG.g02MirrorHpRatio)
	resolved.g02SpottedSec = finiteOr(source.g02SpottedSec, DEFAULT_CONFIG.g02SpottedSec)
	resolved.g02RunTimeoutSec = finiteOr(source.g02RunTimeoutSec, DEFAULT_CONFIG.g02RunTimeoutSec)
	resolved.g02FlexDurationSec = finiteOr(source.g02FlexDurationSec, DEFAULT_CONFIG.g02FlexDurationSec)
	resolved.g02ShockFreezeSec = finiteOr(source.g02ShockFreezeSec, DEFAULT_CONFIG.g02ShockFreezeSec)
	resolved.g02ShatterDownSec = finiteOr(source.g02ShatterDownSec, DEFAULT_CONFIG.g02ShatterDownSec)
	resolved.g02TailBreakMult = finiteOr(source.g02TailBreakMult, DEFAULT_CONFIG.g02TailBreakMult)
	resolved.g03TotalReps = clampTotalReps(source.g03TotalReps, DEFAULT_CONFIG.g03TotalReps)
	resolved.g03DropSec = finiteOr(source.g03DropSec, DEFAULT_CONFIG.g03DropSec)
	resolved.g03RunTimeoutSec = finiteOr(source.g03RunTimeoutSec, DEFAULT_CONFIG.g03RunTimeoutSec)
	resolved.g03LegKnockdownMult = finiteOr(source.g03LegKnockdownMult, DEFAULT_CONFIG.g03LegKnockdownMult)
	resolved.g03ToppleThresholdRatio = finiteOr(source.g03ToppleThresholdRatio, DEFAULT_CONFIG.g03ToppleThresholdRatio)
	resolved.g03ToppleFallSec = finiteOr(source.g03ToppleFallSec, DEFAULT_CONFIG.g03ToppleFallSec)
	resolved.g03ToppleDownSec = finiteOr(source.g03ToppleDownSec, DEFAULT_CONFIG.g03ToppleDownSec)
	resolved.g03ExhaustedSec = finiteOr(source.g03ExhaustedSec, DEFAULT_CONFIG.g03ExhaustedSec)
	resolved.g03ShockwaveDamageMult = finiteOr(source.g03ShockwaveDamageMult, DEFAULT_CONFIG.g03ShockwaveDamageMult)
	resolved.g01SpottedSec = finiteOr(source.g01SpottedSec, DEFAULT_CONFIG.g01SpottedSec)
	resolved.g01RunTimeoutSec = finiteOr(source.g01RunTimeoutSec, DEFAULT_CONFIG.g01RunTimeoutSec)
	resolved.g01DrinkDurationSec = finiteOr(source.g01DrinkDurationSec, DEFAULT_CONFIG.g01DrinkDurationSec)
	resolved.g01TargetClearSec = finiteOr(source.g01TargetClearSec, DEFAULT_CONFIG.g01TargetClearSec)
	resolved.g01InterruptDpsSec = finiteOr(source.g01InterruptDpsSec, DEFAULT_CONFIG.g01InterruptDpsSec)
	resolved.g01SpitTakeSec = finiteOr(source.g01SpitTakeSec, DEFAULT_CONFIG.g01SpitTakeSec)
	resolved.g01InterruptDownSec = finiteOr(source.g01InterruptDownSec, DEFAULT_CONFIG.g01InterruptDownSec)
	resolved.g01TossFlexSec = finiteOr(source.g01TossFlexSec, DEFAULT_CONFIG.g01TossFlexSec)
	resolved.g01RageDurationSec = finiteOr(source.g01RageDurationSec, DEFAULT_CONFIG.g01RageDurationSec)
	resolved.g01RageDamageMult = finiteOr(source.g01RageDamageMult, DEFAULT_CONFIG.g01RageDamageMult)
	resolved.g01RageSpeedMult = finiteOr(source.g01RageSpeedMult, DEFAULT_CONFIG.g01RageSpeedMult)
	resolved.g01RageExhaustedSec = finiteOr(source.g01RageExhaustedSec, DEFAULT_CONFIG.g01RageExhaustedSec)
	resolved.g01MaxCombinedSpeedMult = finiteOr(source.g01MaxCombinedSpeedMult, DEFAULT_CONFIG.g01MaxCombinedSpeedMult)
	resolved.g04TotalSwings = clampTotalSwings(source.g04TotalSwings, DEFAULT_CONFIG.g04TotalSwings)
	resolved.g04DropSec = finiteOr(source.g04DropSec, DEFAULT_CONFIG.g04DropSec)
	resolved.g04RunTimeoutSec = finiteOr(source.g04RunTimeoutSec, DEFAULT_CONFIG.g04RunTimeoutSec)
	resolved.g04FlightSpeed = finiteOr(source.g04FlightSpeed, DEFAULT_CONFIG.g04FlightSpeed)
	resolved.g04FlightDamageMult = finiteOr(source.g04FlightDamageMult, DEFAULT_CONFIG.g04FlightDamageMult)
	resolved.g04BounceDamageMult = finiteOr(source.g04BounceDamageMult, DEFAULT_CONFIG.g04BounceDamageMult)
	resolved.g04BounceDurationSec = finiteOr(source.g04BounceDurationSec, DEFAULT_CONFIG.g04BounceDurationSec)
	resolved.g04SlipRecoilSec = finiteOr(source.g04SlipRecoilSec, DEFAULT_CONFIG.g04SlipRecoilSec)
	resolved.g04OffBalanceSec = finiteOr(source.g04OffBalanceSec, DEFAULT_CONFIG.g04OffBalanceSec)
	resolved.g04CounterDpsSec = finiteOr(source.g04CounterDpsSec, DEFAULT_CONFIG.g04CounterDpsSec)
	resolved.g04ToppleFallSec = finiteOr(source.g04ToppleFallSec, DEFAULT_CONFIG.g04ToppleFallSec)
	resolved.g04ToppleDownSec = finiteOr(source.g04ToppleDownSec, DEFAULT_CONFIG.g04ToppleDownSec)
	resolved.g06DropSec = finiteOr(source.g06DropSec, DEFAULT_CONFIG.g06DropSec)
	resolved.g06RunTimeoutSec = finiteOr(source.g06RunTimeoutSec, DEFAULT_CONFIG.g06RunTimeoutSec)
	resolved.g06RunDurationSec = finiteOr(source.g06RunDurationSec, DEFAULT_CONFIG.g06RunDurationSec)
	resolved.g06ButtonCooldownSec = finiteOr(source.g06ButtonCooldownSec, DEFAULT_CONFIG.g06ButtonCooldownSec)
	resolved.g06OverdriveWindupSec = finiteOr(source.g06OverdriveWindupSec, DEFAULT_CONFIG.g06OverdriveWindupSec)
	resolved.g06LaunchDurationSec = finiteOr(source.g06LaunchDurationSec, DEFAULT_CONFIG.g06LaunchDurationSec)
	resolved.g06WallCrashFallSec = finiteOr(source.g06WallCrashFallSec, DEFAULT_CONFIG.g06WallCrashFallSec)
	resolved.g06WallCrashDownSec = finiteOr(source.g06WallCrashDownSec, DEFAULT_CONFIG.g06WallCrashDownSec)
	resolved.g06LaunchApexHeight = finiteOr(source.g06LaunchApexHeight, DEFAULT_CONFIG.g06LaunchApexHeight)
	resolved.g05DropSec = finiteOr(source.g05DropSec, DEFAULT_CONFIG.g05DropSec)
	resolved.g05RunTimeoutSec = finiteOr(source.g05RunTimeoutSec, DEFAULT_CONFIG.g05RunTimeoutSec)
	resolved.g05TotalReps = clampTotalReps(source.g05TotalReps, DEFAULT_CONFIG.g05TotalReps)
	resolved.g05ShockwaveDamageMult = finiteOr(source.g05ShockwaveDamageMult, DEFAULT_CONFIG.g05ShockwaveDamageMult)
	resolved.g05FinisherDamageMult = finiteOr(source.g05FinisherDamageMult, DEFAULT_CONFIG.g05FinisherDamageMult)
	resolved.g05LaneHalfWidth = finiteOr(source.g05LaneHalfWidth, DEFAULT_CONFIG.g05LaneHalfWidth)
	resolved.g05LaneLength = finiteOr(source.g05LaneLength, DEFAULT_CONFIG.g05LaneLength)
	resolved.g05CrushDpsSec = finiteOr(source.g05CrushDpsSec, DEFAULT_CONFIG.g05CrushDpsSec)
	resolved.g05CrushCollapseSec = finiteOr(source.g05CrushCollapseSec, DEFAULT_CONFIG.g05CrushCollapseSec)
	resolved.g05CrushDownSec = finiteOr(source.g05CrushDownSec, DEFAULT_CONFIG.g05CrushDownSec)
	resolved.g05FinisherFlexSec = finiteOr(source.g05FinisherFlexSec, DEFAULT_CONFIG.g05FinisherFlexSec)
	resolved.g05ExhaustedSec = finiteOr(source.g05ExhaustedSec, DEFAULT_CONFIG.g05ExhaustedSec)
	resolved.g07DropSec = finiteOr(source.g07DropSec, DEFAULT_CONFIG.g07DropSec)
	resolved.g07RaceTimeoutSec = finiteOr(source.g07RaceTimeoutSec, DEFAULT_CONFIG.g07RaceTimeoutSec)
	resolved.g07PickupRadius = finiteOr(source.g07PickupRadius, DEFAULT_CONFIG.g07PickupRadius)
	resolved.g07BossStolenPauseSec = finiteOr(source.g07BossStolenPauseSec, DEFAULT_CONFIG.g07BossStolenPauseSec)
	resolved.g07BossEatSec = finiteOr(source.g07BossEatSec, DEFAULT_CONFIG.g07BossEatSec)
	resolved.g07BellySlamSec = finiteOr(source.g07BellySlamSec, DEFAULT_CONFIG.g07BellySlamSec)
	resolved.g07BellySlamRadius = finiteOr(source.g07BellySlamRadius, DEFAULT_CONFIG.g07BellySlamRadius)
	resolved.g07BellySlamDamageMult = finiteOr(source.g07BellySlamDamageMult, DEFAULT_CONFIG.g07BellySlamDamageMult)
	resolved.g07PlayerHealRatio = finiteOr(source.g07PlayerHealRatio, DEFAULT_CONFIG.g07PlayerHealRatio)
	resolved.g07PlayerAtkBonusPerStack =
		finiteOr(source.g07PlayerAtkBonusPerStack, DEFAULT_CONFIG.g07PlayerAtkBonusPerStack)
	resolved.g07PlayerBuffMaxStacks = finiteOr(source.g07PlayerBuffMaxStacks, DEFAULT_CONFIG.g07PlayerBuffMaxStacks)
	resolved.g07PlayerBuffDurationSec =
		finiteOr(source.g07PlayerBuffDurationSec, DEFAULT_CONFIG.g07PlayerBuffDurationSec)
	resolved.g07TantrumSec = finiteOr(source.g07TantrumSec, DEFAULT_CONFIG.g07TantrumSec)
	resolved.g07TantrumDownSec = finiteOr(source.g07TantrumDownSec, DEFAULT_CONFIG.g07TantrumDownSec)
	resolved.g07ExhaustedSec = finiteOr(source.g07ExhaustedSec, DEFAULT_CONFIG.g07ExhaustedSec)
	resolved.g08DropSec = finiteOr(source.g08DropSec, DEFAULT_CONFIG.g08DropSec)
	resolved.g08RunTimeoutSec = finiteOr(source.g08RunTimeoutSec, DEFAULT_CONFIG.g08RunTimeoutSec)
	resolved.g08WinsRequired = finiteOr(source.g08WinsRequired, DEFAULT_CONFIG.g08WinsRequired)
	resolved.g08TelegraphBaseSec = finiteOr(source.g08TelegraphBaseSec, DEFAULT_CONFIG.g08TelegraphBaseSec)
	resolved.g08WindowBaseSec = finiteOr(source.g08WindowBaseSec, DEFAULT_CONFIG.g08WindowBaseSec)
	resolved.g08EarlyGraceSec = finiteOr(source.g08EarlyGraceSec, DEFAULT_CONFIG.g08EarlyGraceSec)
	resolved.g08EarlyLockoutSec = finiteOr(source.g08EarlyLockoutSec, DEFAULT_CONFIG.g08EarlyLockoutSec)
	resolved.g08PlayerWinBeatSec = finiteOr(source.g08PlayerWinBeatSec, DEFAULT_CONFIG.g08PlayerWinBeatSec)
	resolved.g08BossShockwaveSec = finiteOr(source.g08BossShockwaveSec, DEFAULT_CONFIG.g08BossShockwaveSec)
	resolved.g08RoundShockwaveRadius = finiteOr(source.g08RoundShockwaveRadius, DEFAULT_CONFIG.g08RoundShockwaveRadius)
	resolved.g08RoundShockwaveDamageMult =
		finiteOr(source.g08RoundShockwaveDamageMult, DEFAULT_CONFIG.g08RoundShockwaveDamageMult)
	resolved.g08ChampionPoseSec = finiteOr(source.g08ChampionPoseSec, DEFAULT_CONFIG.g08ChampionPoseSec)
	resolved.g08ChampionShockwaveRadius =
		finiteOr(source.g08ChampionShockwaveRadius, DEFAULT_CONFIG.g08ChampionShockwaveRadius)
	resolved.g08ChampionShockwaveDamageMult =
		finiteOr(source.g08ChampionShockwaveDamageMult, DEFAULT_CONFIG.g08ChampionShockwaveDamageMult)
	resolved.g08CollapseSec = finiteOr(source.g08CollapseSec, DEFAULT_CONFIG.g08CollapseSec)
	resolved.g08CollapseDownSec = finiteOr(source.g08CollapseDownSec, DEFAULT_CONFIG.g08CollapseDownSec)
	resolved.g08ExhaustedSec = finiteOr(source.g08ExhaustedSec, DEFAULT_CONFIG.g08ExhaustedSec)
	return resolved
end

function BossGymComedyRules.parsePool(raw: string?): { ComedyPatternId }
	local parsed: { ComedyPatternId } = {}
	if type(raw) ~= "string" then
		return parsed
	end
	if string.match(raw, "^%s*$") ~= nil then
		return parsed
	end
	local seen: { [string]: boolean } = {}
	local index = 1
	local length = #raw
	while index <= length + 1 do
		local sepStart, sepEnd = string.find(raw, ";", index, true)
		local segment = if sepStart ~= nil then string.sub(raw, index, sepStart - 1) else string.sub(raw, index)
		local token = string.match(segment, "^%s*(.-)%s*$")
		if token == nil or token == "" then
			return {}
		end
		local patternId = COMEDY_PATTERN_IDS[token]
		if patternId == nil or seen[token] == true then
			return {}
		end
		seen[token] = true
		table.insert(parsed, patternId)
		if #parsed > 3 then
			return {}
		end
		if sepStart == nil then
			break
		end
		index = (sepEnd :: number) + 1
	end
	return parsed
end

function BossGymComedyRules.getCandidatePool(monsterId: number): { ComedyPatternId }
	if monsterId == PILOT_B13 or monsterId == PILOT_B15 then
		return { "G02", "G03", "G01", "G04", "G06", "G05", "G07", "G08" }
	end
	return {}
end

function BossGymComedyRules.createSchedulerState(monsterId: number): SchedulerState
	return {
		monsterId = monsterId,
		usedCount = 0,
		usedPatterns = {},
		lastEndedAt = nil,
	}
end

function BossGymComedyRules.resetScheduler(monsterId: number): SchedulerState
	return BossGymComedyRules.createSchedulerState(monsterId)
end

function BossGymComedyRules.canSelectComedy(
	scheduler: SchedulerState,
	ctx: ComedySelectContext,
	config: ComedyConfig?
): boolean
	if type(scheduler) ~= "table" or type(ctx) ~= "table" then
		return false
	end
	local active = resolveActiveConfig(config)
	if ctx.isTutorial == true or not isFloorBossMonsterId(scheduler.monsterId) then
		return false
	end
	local pool = resolveSelectPool(ctx)
	if pool == nil or unusedCandidate(scheduler, pool) == nil then
		return false
	end
	if not isFinite(scheduler.usedCount) or scheduler.usedCount >= active.maxPerEncounter then
		return false
	end
	if ctx.bossPhase ~= "Idle" then
		return false
	end
	if ctx.introFrozen == true or ctx.hasActiveComedy == true or ctx.hasReadySignatureSlot == true then
		return false
	end
	if not isFinite(ctx.hpRatio) or ctx.hpRatio < 0 or ctx.hpRatio <= active.minHpRatio then
		return false
	end
	if
		scheduler.monsterId == PILOT_B15
		and ctx.hpRatio <= BossGymComedyRules.B15_CLIMAX_HP_THRESHOLD
		and ctx.b15ClimaxConsumed ~= true
	then
		return false
	end
	if not isFinite(ctx.elapsedSec) or ctx.elapsedSec < active.minElapsedSec then
		return false
	end
	if ctx.hpRatio > active.hpGateRatio and ctx.elapsedSec < active.fallbackElapsedSec then
		return false
	end
	if scheduler.lastEndedAt ~= nil then
		if not isFinite(scheduler.lastEndedAt) or not isFinite(ctx.now) then
			return false
		end
		if (ctx.now - (scheduler.lastEndedAt :: number)) < active.cooldownSec then
			return false
		end
	end
	return true
end

function BossGymComedyRules.trySelectComedy(
	scheduler: SchedulerState,
	ctx: ComedySelectContext,
	config: ComedyConfig?
): ComedyPatternId?
	if not BossGymComedyRules.canSelectComedy(scheduler, ctx, config) then
		return nil
	end
	local pool = resolveSelectPool(ctx)
	if pool == nil then
		return nil
	end
	return pickComedyPattern(scheduler, pool, ctx)
end

function BossGymComedyRules.markComedyStarted(scheduler: SchedulerState, patternId: ComedyPatternId): SchedulerState
	local nextState = copyScheduler(scheduler)
	nextState.usedCount += 1
	nextState.usedPatterns[patternId] = true
	return nextState
end

function BossGymComedyRules.markComedyEnded(scheduler: SchedulerState, now: number): SchedulerState
	local nextState = copyScheduler(scheduler)
	if isFinite(now) then
		nextState.lastEndedAt = now
	end
	return nextState
end

function BossGymComedyRules.computeStandOffset(bossScale: number?): number
	local scale = finiteOr(bossScale, DEFAULT_BOSS_SCALE)
	return math.clamp(math.round(11 * scale + 3), 8, 24)
end

function BossGymComedyRules.computeMirrorScale(bossScale: number?): number
	local scale = finiteOr(bossScale, DEFAULT_BOSS_SCALE)
	return math.max(1.4, math.round(15 * scale) / 10)
end

function BossGymComedyRules.computeMirrorMaxHp(scaledBossMaxHp: number, config: ComedyConfig?): number
	local active = resolveActiveConfig(config)
	if not isFinite(scaledBossMaxHp) or scaledBossMaxHp <= 0 then
		return BossGymComedyRules.MIN_MIRROR_HP
	end
	return math.max(BossGymComedyRules.MIN_MIRROR_HP, math.floor(scaledBossMaxHp * active.g02MirrorHpRatio + 0.5))
end

function BossGymComedyRules.resolveMirrorPlacement(ctx: MirrorPlacementContext): MirrorPlacement?
	if type(ctx) ~= "table" then
		return nil
	end
	if
		not isFinite(ctx.arenaCenterX)
		or not isFinite(ctx.arenaCenterZ)
		or not isFinite(ctx.arenaRadius)
		or not isFinite(ctx.bossX)
		or not isFinite(ctx.bossZ)
		or ctx.arenaRadius <= 0
	then
		return nil
	end

	local arenaRadius = ctx.arenaRadius
	local mirrorDist = arenaRadius * BossGymComedyRules.MIRROR_DIST_RATIO
	local standOffset = BossGymComedyRules.computeStandOffset(ctx.bossScale)
	local mirrorScale = BossGymComedyRules.computeMirrorScale(ctx.bossScale)
	local baseAngle = finiteOr(ctx.baseAngleRad, 0)
	local doorways = ctx.doorways
	local forbiddenCircles = ctx.forbiddenCircles

	type Candidate = {
		index: number,
		placement: MirrorPlacement,
		bossStandDist: number,
		minClearance: number,
	}

	local valid: { Candidate } = {}
	for i = 0, ANGLE_SAMPLES - 1 do
		local angle = baseAngle + i * (TWO_PI / ANGLE_SAMPLES)
		local mirrorX = ctx.arenaCenterX + math.cos(angle) * mirrorDist
		local mirrorZ = ctx.arenaCenterZ + math.sin(angle) * mirrorDist
		local toCenterX = ctx.arenaCenterX - mirrorX
		local toCenterZ = ctx.arenaCenterZ - mirrorZ
		local toCenterLen = math.sqrt(toCenterX * toCenterX + toCenterZ * toCenterZ)
		if toCenterLen <= 1e-9 then
			continue
		end
		local mirrorFaceX = toCenterX / toCenterLen
		local mirrorFaceZ = toCenterZ / toCenterLen
		local standX = mirrorX + mirrorFaceX * standOffset
		local standZ = mirrorZ + mirrorFaceZ * standOffset
		if
			candidateBlocked(
				mirrorX,
				mirrorZ,
				standX,
				standZ,
				ctx.arenaCenterX,
				ctx.arenaCenterZ,
				arenaRadius,
				mirrorDist,
				doorways,
				forbiddenCircles
			)
		then
			continue
		end
		table.insert(valid, {
			index = i,
			placement = {
				mirrorX = mirrorX,
				mirrorZ = mirrorZ,
				mirrorFaceX = mirrorFaceX,
				mirrorFaceZ = mirrorFaceZ,
				mirrorScale = mirrorScale,
				standX = standX,
				standZ = standZ,
				bossFaceX = -mirrorFaceX,
				bossFaceZ = -mirrorFaceZ,
				standOffsetStuds = standOffset,
			},
			bossStandDist = dist(ctx.bossX, ctx.bossZ, standX, standZ),
			minClearance = minObstacleClearance(
				mirrorX,
				mirrorZ,
				standX,
				standZ,
				ctx.arenaCenterX,
				ctx.arenaCenterZ,
				arenaRadius,
				mirrorDist,
				doorways,
				forbiddenCircles
			),
		})
	end

	if #valid == 0 then
		return nil
	end

	local preferred: { Candidate } = {}
	for _, candidate in valid do
		if candidate.bossStandDist >= PREFERRED_DIST_MIN and candidate.bossStandDist <= PREFERRED_DIST_MAX then
			table.insert(preferred, candidate)
		end
	end

	local chosen: Candidate? = nil
	if #preferred > 0 then
		for _, candidate in preferred do
			local replace = chosen == nil
			if chosen ~= nil then
				local bestDelta = math.abs(chosen.bossStandDist - PREFERRED_DIST_TARGET)
				local candDelta = math.abs(candidate.bossStandDist - PREFERRED_DIST_TARGET)
				replace = candDelta < bestDelta - 1e-9
					or (math.abs(candDelta - bestDelta) <= 1e-9 and candidate.index < chosen.index)
			end
			if replace then
				chosen = candidate
			end
		end
	else
		for _, candidate in valid do
			local replace = chosen == nil
			if chosen ~= nil then
				replace = candidate.minClearance > chosen.minClearance + 1e-9
					or (
						math.abs(candidate.minClearance - chosen.minClearance) <= 1e-9
						and candidate.index < chosen.index
					)
			end
			if replace then
				chosen = candidate
			end
		end
	end

	if chosen == nil then
		return nil
	end
	return chosen.placement
end

function BossGymComedyRules.createMirrorState(
	instanceId: number,
	placement: MirrorPlacement,
	mirrorMaxHp: number,
	tailBroken: boolean,
	startedAt: number,
	_config: ComedyConfig?
): MirrorState
	local maxHp = BossGymComedyRules.MIN_MIRROR_HP
	if isFinite(mirrorMaxHp) and mirrorMaxHp > 0 then
		maxHp = mirrorMaxHp
	end
	local startTime = finiteOr(startedAt, 0)
	local alreadyBroken = tailBroken == true
	return {
		patternId = "G02",
		instanceId = if isFinite(instanceId) then instanceId else 0,
		subPhase = "Spotted",
		startedAt = startTime,
		subPhaseElapsed = 0,
		mirrorX = finiteOr(placement.mirrorX, 0),
		mirrorZ = finiteOr(placement.mirrorZ, 0),
		mirrorFaceX = finiteOr(placement.mirrorFaceX, 0),
		mirrorFaceZ = finiteOr(placement.mirrorFaceZ, -1),
		mirrorScale = finiteOr(placement.mirrorScale, 1.4),
		standX = finiteOr(placement.standX, 0),
		standZ = finiteOr(placement.standZ, 0),
		bossFaceX = finiteOr(placement.bossFaceX, 0),
		bossFaceZ = finiteOr(placement.bossFaceZ, 1),
		mirrorHp = maxHp,
		mirrorMaxHp = maxHp,
		tailAlreadyBrokenAtStart = alreadyBroken,
		showTailHint = not alreadyBroken,
		flexCycleElapsed = 0,
		nextBeatIndex = 1,
		flexBeatCount = 0,
		resolved = false,
		grantMirrorDownReward = false,
		downDurationSec = 0,
	}
end

function BossGymComedyRules.stepMirror(
	state: MirrorState,
	dt: number,
	bossX: number,
	bossZ: number,
	config: ComedyConfig?
): (MirrorState, { G02StepEvent })
	local nextState = copyMirror(state)
	local events: { G02StepEvent } = {}
	if nextState.resolved or BossGymComedyRules.isTerminal(nextState) then
		return nextState, events
	end

	local active = resolveActiveConfig(config)
	local remaining = 0
	if isFinite(dt) and dt > 0 then
		remaining = dt
	end
	local safeBossX = finiteOr(bossX, nextState.standX)
	local safeBossZ = finiteOr(bossZ, nextState.standZ)

	local guard = 0
	while guard < 16 do
		guard += 1
		if nextState.resolved then
			break
		end

		if nextState.subPhase == "Spotted" then
			local need = active.g02SpottedSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "RunningToMirror"
				nextState.subPhaseElapsed = 0
				table.insert(events, "RunStarted")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		elseif nextState.subPhase == "RunningToMirror" then
			local arrived = dist(safeBossX, safeBossZ, nextState.standX, nextState.standZ)
				<= BossGymComedyRules.MIRROR_ARRIVAL_TOLERANCE_STUDS
			if arrived then
				enterFlexing(nextState, events)
			else
				local need = active.g02RunTimeoutSec - nextState.subPhaseElapsed
				if remaining + BEAT_EPS >= need then
					remaining = math.max(0, remaining - math.max(0, need))
					enterFlexing(nextState, events)
				else
					nextState.subPhaseElapsed += remaining
					remaining = 0
					break
				end
			end
		elseif nextState.subPhase == "Flexing" then
			local need = active.g02FlexDurationSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				local step = math.max(0, need)
				nextState.subPhaseElapsed += step
				nextState.flexCycleElapsed += step
				emitFlexBeats(nextState, nextState.flexCycleElapsed, events)
				remaining = math.max(0, remaining - step)
				nextState.subPhase = "Resolved_Expired"
				nextState.resolved = true
				nextState.grantMirrorDownReward = false
				nextState.downDurationSec = 0
				table.insert(events, "MirrorExpired")
			else
				nextState.subPhaseElapsed += remaining
				nextState.flexCycleElapsed += remaining
				emitFlexBeats(nextState, nextState.flexCycleElapsed, events)
				remaining = 0
				break
			end
		elseif nextState.subPhase == "ShockFreeze" then
			local need = active.g02ShockFreezeSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "Resolved_MirrorShattered"
				nextState.subPhaseElapsed = active.g02ShockFreezeSec
				nextState.resolved = true
				nextState.grantMirrorDownReward = true
				nextState.downDurationSec = active.g02ShatterDownSec
				table.insert(events, "MirrorShatterKnockdown")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		else
			break
		end

		if remaining <= BEAT_EPS then
			break
		end
	end

	return nextState, events
end

function BossGymComedyRules.damageMirror(state: MirrorState, damage: number): (MirrorState, boolean)
	local nextState = copyMirror(state)
	if nextState.resolved then
		return nextState, false
	end
	if
		nextState.subPhase ~= "Spotted"
		and nextState.subPhase ~= "RunningToMirror"
		and nextState.subPhase ~= "Flexing"
	then
		return nextState, false
	end
	if not isFinite(damage) or damage <= 0 then
		return nextState, false
	end
	nextState.mirrorHp = math.max(0, nextState.mirrorHp - damage)
	if nextState.mirrorHp <= 0 then
		nextState.mirrorHp = 0
		nextState.subPhase = "ShockFreeze"
		nextState.subPhaseElapsed = 0
		return nextState, true
	end
	return nextState, false
end

function BossGymComedyRules.onBossTailBroken(state: MirrorState): (MirrorState, boolean)
	local nextState = copyMirror(state)
	if nextState.resolved then
		return nextState, false
	end
	nextState.subPhase = "Cancelled_TailBroken"
	nextState.resolved = true
	nextState.grantMirrorDownReward = false
	nextState.showTailHint = false
	nextState.downDurationSec = 0
	return nextState, true
end

function BossGymComedyRules.cancelMirror(state: MirrorState): MirrorState
	local nextState = copyMirror(state)
	if nextState.resolved then
		return nextState
	end
	nextState.subPhase = "Cancelled_Aborted"
	nextState.resolved = true
	nextState.grantMirrorDownReward = false
	nextState.downDurationSec = 0
	return nextState
end

function BossGymComedyRules.getTailBreakMultiplier(
	state: ActiveComedyState?,
	tailBroken: boolean,
	config: ComedyConfig?
): number
	if state == nil then
		return 1.0
	end
	if state.patternId ~= "G02" then
		return 1.0
	end
	local mirrorState = state :: MirrorState
	if mirrorState.subPhase ~= "Flexing" then
		return 1.0
	end
	if tailBroken == true or mirrorState.tailAlreadyBrokenAtStart == true then
		return 1.0
	end
	local active = resolveActiveConfig(config)
	return active.g02TailBreakMult
end

function BossGymComedyRules.isTerminal(state: ActiveComedyState?): boolean
	if state == nil then
		return false
	end
	return state.subPhase == "Resolved_MirrorShattered"
		or state.subPhase == "Resolved_Expired"
		or state.subPhase == "Resolved_Toppled"
		or state.subPhase == "Resolved_Completed"
		or state.subPhase == "Resolved_Interrupted"
		or state.subPhase == "Resolved_Enraged"
		or state.subPhase == "Resolved_Recovered"
		or state.subPhase == "Resolved_WallCrashed"
		or state.subPhase == "Resolved_Finished"
		or state.subPhase == "Resolved_Crushed"
		or state.subPhase == "Resolved_TantrumDown"
		or state.subPhase == "Resolved_Fed"
		or state.subPhase == "Resolved_PlayerWin"
		or state.subPhase == "Resolved_BossWin"
		or state.subPhase == "Cancelled_TailBroken"
		or state.subPhase == "Cancelled_Aborted"
end

local function barbellPointBlockedByDoorways(x: number, z: number, doorways: { ArenaDoorwaySample }?): boolean
	if type(doorways) ~= "table" then
		return false
	end
	for _, doorway in doorways do
		if isFinite(doorway.x) and isFinite(doorway.z) then
			if dist(x, z, doorway.x, doorway.z) < doorwayClearance(doorway) then
				return true
			end
		end
	end
	return false
end

local function barbellPointBlockedByCircles(x: number, z: number, forbiddenCircles: { ForbiddenCircle }?): boolean
	if type(forbiddenCircles) ~= "table" then
		return false
	end
	for _, circle in forbiddenCircles do
		if isFinite(circle.x) and isFinite(circle.z) then
			local radius = 0
			if isFinite(circle.radius) then
				radius = math.max(0, circle.radius)
			end
			if dist(x, z, circle.x, circle.z) < radius + FORBIDDEN_PAD_STUDS then
				return true
			end
		end
	end
	return false
end

local function barbellCandidateBlocked(
	barbellX: number,
	barbellZ: number,
	leftX: number,
	leftZ: number,
	rightX: number,
	rightZ: number,
	standX: number,
	standZ: number,
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?
): boolean
	if arenaRadius <= 0 then
		return true
	end
	if dist(leftX, leftZ, arenaCenterX, arenaCenterZ) > arenaRadius - BARBELL_WALL_CLEARANCE_STUDS then
		return true
	end
	if dist(rightX, rightZ, arenaCenterX, arenaCenterZ) > arenaRadius - BARBELL_WALL_CLEARANCE_STUDS then
		return true
	end
	if not (dist(standX, standZ, arenaCenterX, arenaCenterZ) < arenaRadius - STAND_INSET_STUDS) then
		return true
	end
	local points = {
		{ barbellX, barbellZ },
		{ leftX, leftZ },
		{ rightX, rightZ },
		{ standX, standZ },
	}
	for _, point in points do
		if barbellPointBlockedByDoorways(point[1], point[2], doorways) then
			return true
		end
		if barbellPointBlockedByCircles(point[1], point[2], forbiddenCircles) then
			return true
		end
	end
	return false
end

local function barbellMinClearance(
	barbellX: number,
	barbellZ: number,
	leftX: number,
	leftZ: number,
	rightX: number,
	rightZ: number,
	standX: number,
	standZ: number,
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?
): number
	local minClearance = (arenaRadius - BARBELL_WALL_CLEARANCE_STUDS) - dist(leftX, leftZ, arenaCenterX, arenaCenterZ)
	local rightWall = (arenaRadius - BARBELL_WALL_CLEARANCE_STUDS) - dist(rightX, rightZ, arenaCenterX, arenaCenterZ)
	if rightWall < minClearance then
		minClearance = rightWall
	end
	local standWall = (arenaRadius - STAND_INSET_STUDS) - dist(standX, standZ, arenaCenterX, arenaCenterZ)
	if standWall < minClearance then
		minClearance = standWall
	end
	local points = {
		{ barbellX, barbellZ },
		{ leftX, leftZ },
		{ rightX, rightZ },
		{ standX, standZ },
	}
	if type(doorways) == "table" then
		for _, doorway in doorways do
			if isFinite(doorway.x) and isFinite(doorway.z) then
				local required = doorwayClearance(doorway)
				for _, point in points do
					local gap = dist(point[1], point[2], doorway.x, doorway.z) - required
					if gap < minClearance then
						minClearance = gap
					end
				end
			end
		end
	end
	if type(forbiddenCircles) == "table" then
		for _, circle in forbiddenCircles do
			if isFinite(circle.x) and isFinite(circle.z) then
				local radius = 0
				if isFinite(circle.radius) then
					radius = math.max(0, circle.radius)
				end
				local required = radius + FORBIDDEN_PAD_STUDS
				for _, point in points do
					local gap = dist(point[1], point[2], circle.x, circle.z) - required
					if gap < minClearance then
						minClearance = gap
					end
				end
			end
		end
	end
	return minClearance
end

local function emitSquatBeat(state: SquatState, events: { G03StepEvent })
	if state.repShockwaveFired then
		return
	end
	if state.repElapsed + BEAT_EPS < BossGymComedyRules.SQUAT_BOTTOM_SEC then
		return
	end
	state.repShockwaveFired = true
	if state.repIndex < state.totalReps then
		state.shockwavesEmitted += 1
		table.insert(events, "SquatShockwave")
	else
		state.finisherEmitted = true
		table.insert(events, "SquatFinisherSlam")
	end
end

local function enterSquatting(state: SquatState, events: { G03StepEvent })
	state.subPhase = "Squatting"
	state.subPhaseElapsed = 0
	state.repIndex = 1
	state.platePairs = 1
	state.repElapsed = 0
	state.repShockwaveFired = false
	table.insert(events, "SquatLiftStarted")
	table.insert(events, "SquatRepStarted")
end

function BossGymComedyRules.computeBarbellScale(bossScale: number?, monsterId: number?): number
	if monsterId == PILOT_B13 then
		return 1.24
	end
	if monsterId == PILOT_B15 then
		return 0.78
	end
	local scale = finiteOr(bossScale, DEFAULT_BOSS_SCALE)
	return math.clamp(math.round((1.02 * scale - 0.09) * 100) / 100, 0.65, 1.80)
end

function BossGymComedyRules.computeBarbellRestY(floorY: number, platePairs: number, barbellScale: number): number
	local idx = math.clamp(math.floor(finiteOr(platePairs, 1)), 1, 5)
	local safeScale = if isFinite(barbellScale) and barbellScale > 0 then barbellScale else 1
	return finiteOr(floorY, 0)
		+ BossGymComedyRules.BARBELL_PLATE_RADII[idx] * safeScale
		+ BossGymComedyRules.BARBELL_FLOOR_LIFT_MARGIN
end

function BossGymComedyRules.computeSquatToppleThreshold(baseKnockdownThreshold: number, config: ComedyConfig?): number
	local active = resolveActiveConfig(config)
	if not isFinite(baseKnockdownThreshold) or baseKnockdownThreshold <= 0 then
		return BossGymComedyRules.MIN_TOPPLE_THRESHOLD
	end
	return math.max(BossGymComedyRules.MIN_TOPPLE_THRESHOLD, baseKnockdownThreshold * active.g03ToppleThresholdRatio)
end

function BossGymComedyRules.resolveBarbellPlacement(ctx: BarbellPlacementContext): BarbellPlacement?
	if type(ctx) ~= "table" then
		return nil
	end
	if
		not isFinite(ctx.arenaCenterX)
		or not isFinite(ctx.arenaCenterZ)
		or not isFinite(ctx.arenaRadius)
		or not isFinite(ctx.bossX)
		or not isFinite(ctx.bossZ)
		or ctx.arenaRadius <= 0
	then
		return nil
	end

	local arenaRadius = ctx.arenaRadius
	local barbellDist = arenaRadius * BossGymComedyRules.BARBELL_DIST_RATIO
	local barbellScale = BossGymComedyRules.computeBarbellScale(ctx.bossScale, ctx.monsterId)
	local halfLen = BossGymComedyRules.BARBELL_BASE_HALF_LENGTH_STUDS * barbellScale
	local standOffset = BossGymComedyRules.BARBELL_STAND_OFFSET_STUDS
	local baseAngle = finiteOr(ctx.baseAngleRad, 0)
	local doorways = ctx.doorways
	local forbiddenCircles = ctx.forbiddenCircles

	type Candidate = {
		index: number,
		placement: BarbellPlacement,
		bossStandDist: number,
		minClearance: number,
	}

	local valid: { Candidate } = {}
	for i = 0, ANGLE_SAMPLES - 1 do
		local angle = baseAngle + i * (TWO_PI / ANGLE_SAMPLES)
		local barbellX = ctx.arenaCenterX + math.cos(angle) * barbellDist
		local barbellZ = ctx.arenaCenterZ + math.sin(angle) * barbellDist
		local inwardX = -math.cos(angle)
		local inwardZ = -math.sin(angle)
		local barAxisX = -math.sin(angle)
		local barAxisZ = math.cos(angle)
		local leftX = barbellX - barAxisX * halfLen
		local leftZ = barbellZ - barAxisZ * halfLen
		local rightX = barbellX + barAxisX * halfLen
		local rightZ = barbellZ + barAxisZ * halfLen
		local standX = barbellX + inwardX * standOffset
		local standZ = barbellZ + inwardZ * standOffset
		if
			barbellCandidateBlocked(
				barbellX,
				barbellZ,
				leftX,
				leftZ,
				rightX,
				rightZ,
				standX,
				standZ,
				ctx.arenaCenterX,
				ctx.arenaCenterZ,
				arenaRadius,
				doorways,
				forbiddenCircles
			)
		then
			continue
		end
		table.insert(valid, {
			index = i,
			placement = {
				barbellX = barbellX,
				barbellZ = barbellZ,
				barAxisX = barAxisX,
				barAxisZ = barAxisZ,
				barbellScale = barbellScale,
				standX = standX,
				standZ = standZ,
				bossFaceX = -inwardX,
				bossFaceZ = -inwardZ,
				standOffsetStuds = standOffset,
				halfLengthStuds = halfLen,
			},
			bossStandDist = dist(ctx.bossX, ctx.bossZ, standX, standZ),
			minClearance = barbellMinClearance(
				barbellX,
				barbellZ,
				leftX,
				leftZ,
				rightX,
				rightZ,
				standX,
				standZ,
				ctx.arenaCenterX,
				ctx.arenaCenterZ,
				arenaRadius,
				doorways,
				forbiddenCircles
			),
		})
	end

	if #valid == 0 then
		return nil
	end

	local preferred: { Candidate } = {}
	for _, candidate in valid do
		if
			candidate.bossStandDist >= BARBELL_PREFERRED_DIST_MIN
			and candidate.bossStandDist <= BARBELL_PREFERRED_DIST_MAX
		then
			table.insert(preferred, candidate)
		end
	end

	local chosen: Candidate? = nil
	if #preferred > 0 then
		for _, candidate in preferred do
			local replace = chosen == nil
			if chosen ~= nil then
				local bestDelta = math.abs(chosen.bossStandDist - BARBELL_PREFERRED_DIST_TARGET)
				local candDelta = math.abs(candidate.bossStandDist - BARBELL_PREFERRED_DIST_TARGET)
				replace = candDelta < bestDelta - 1e-9
					or (math.abs(candDelta - bestDelta) <= 1e-9 and candidate.index < chosen.index)
			end
			if replace then
				chosen = candidate
			end
		end
	else
		for _, candidate in valid do
			local replace = chosen == nil
			if chosen ~= nil then
				replace = candidate.minClearance > chosen.minClearance + 1e-9
					or (
						math.abs(candidate.minClearance - chosen.minClearance) <= 1e-9
						and candidate.index < chosen.index
					)
			end
			if replace then
				chosen = candidate
			end
		end
	end

	if chosen == nil then
		return nil
	end
	return chosen.placement
end

function BossGymComedyRules.getSquatWaveProfile(
	repIndex: number,
	totalReps: number?,
	config: ComedyConfig?
): SquatWaveProfile
	local active = resolveActiveConfig(config)
	local safeTotal = math.clamp(math.floor(finiteOr(totalReps, active.g03TotalReps)), 1, 5)
	local safeRep = math.clamp(math.floor(finiteOr(repIndex, 1)), 1, safeTotal)
	local baseMult = active.g03ShockwaveDamageMult
	if safeRep == safeTotal then
		return {
			tier = "Finisher",
			ringSpeed = 38,
			damageMult = baseMult * 1.6,
			telegraphLeadSec = 0.90,
			defenseTag = "JumpOrDodge",
			isFinisher = true,
		}
	end
	if safeRep <= 2 then
		return {
			tier = "Slow",
			ringSpeed = 24,
			damageMult = baseMult,
			telegraphLeadSec = 0.90,
			defenseTag = "JumpOrDodge",
			isFinisher = false,
		}
	end
	return {
		tier = "Fast",
		ringSpeed = 34,
		damageMult = baseMult * 1.18,
		telegraphLeadSec = 0.70,
		defenseTag = "JumpOrDodge",
		isFinisher = false,
	}
end

function BossGymComedyRules.createSquatState(
	instanceId: number,
	placement: BarbellPlacement,
	baseKnockdownThreshold: number,
	startedAt: number,
	config: ComedyConfig?
): SquatState
	local active = resolveActiveConfig(config)
	return {
		patternId = "G03",
		instanceId = if isFinite(instanceId) then instanceId else 0,
		subPhase = "BarbellDrop",
		startedAt = finiteOr(startedAt, 0),
		subPhaseElapsed = 0,
		barbellX = finiteOr(placement.barbellX, 0),
		barbellZ = finiteOr(placement.barbellZ, 0),
		barAxisX = finiteOr(placement.barAxisX, 1),
		barAxisZ = finiteOr(placement.barAxisZ, 0),
		barbellScale = finiteOr(placement.barbellScale, 1),
		standX = finiteOr(placement.standX, 0),
		standZ = finiteOr(placement.standZ, 0),
		bossFaceX = finiteOr(placement.bossFaceX, 0),
		bossFaceZ = finiteOr(placement.bossFaceZ, 1),
		repIndex = 0,
		totalReps = active.g03TotalReps,
		platePairs = 1,
		repElapsed = 0,
		repShockwaveFired = false,
		shockwavesEmitted = 0,
		finisherEmitted = false,
		legBuildup = 0,
		legToppleThreshold = BossGymComedyRules.computeSquatToppleThreshold(baseKnockdownThreshold, active),
		resolved = false,
		grantToppleDownReward = false,
		downDurationSec = 0,
	}
end

function BossGymComedyRules.stepSquat(
	state: SquatState,
	dt: number,
	bossX: number,
	bossZ: number,
	config: ComedyConfig?
): (SquatState, { G03StepEvent })
	local nextState = copySquat(state)
	local events: { G03StepEvent } = {}
	if nextState.resolved or BossGymComedyRules.isTerminal(nextState) then
		return nextState, events
	end

	local active = resolveActiveConfig(config)
	local remaining = 0
	if isFinite(dt) and dt > 0 then
		remaining = dt
	end
	local safeBossX = finiteOr(bossX, nextState.standX)
	local safeBossZ = finiteOr(bossZ, nextState.standZ)
	local clipLength = BossGymComedyRules.SQUAT_CLIP_LENGTH_SEC

	local guard = 0
	while guard < 32 do
		guard += 1
		if nextState.resolved then
			break
		end

		if nextState.subPhase == "BarbellDrop" then
			local need = active.g03DropSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "RunningToBarbell"
				nextState.subPhaseElapsed = 0
				table.insert(events, "SquatRunStarted")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		elseif nextState.subPhase == "RunningToBarbell" then
			local arrived = dist(safeBossX, safeBossZ, nextState.standX, nextState.standZ)
				<= BossGymComedyRules.BARBELL_ARRIVAL_TOLERANCE_STUDS
			if arrived then
				enterSquatting(nextState, events)
			else
				local need = active.g03RunTimeoutSec - nextState.subPhaseElapsed
				if remaining + BEAT_EPS >= need then
					remaining = math.max(0, remaining - math.max(0, need))
					enterSquatting(nextState, events)
				else
					nextState.subPhaseElapsed += remaining
					remaining = 0
					break
				end
			end
		elseif nextState.subPhase == "Squatting" then
			emitSquatBeat(nextState, events)
			local need = clipLength - nextState.repElapsed
			if remaining + BEAT_EPS >= need then
				local step = math.max(0, need)
				nextState.repElapsed += step
				nextState.subPhaseElapsed += step
				emitSquatBeat(nextState, events)
				remaining = math.max(0, remaining - step)
				if nextState.repIndex < nextState.totalReps then
					nextState.repIndex += 1
					nextState.platePairs = math.clamp(nextState.repIndex, 1, 5)
					nextState.repElapsed = 0
					nextState.repShockwaveFired = false
					table.insert(events, "SquatRepStarted")
				else
					nextState.subPhase = "Exhausted"
					nextState.subPhaseElapsed = 0
					table.insert(events, "SquatExhaustedStarted")
				end
			else
				nextState.repElapsed += remaining
				nextState.subPhaseElapsed += remaining
				emitSquatBeat(nextState, events)
				remaining = 0
				break
			end
		elseif nextState.subPhase == "Exhausted" then
			local need = active.g03ExhaustedSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "Resolved_Completed"
				nextState.resolved = true
				nextState.grantToppleDownReward = false
				nextState.downDurationSec = 0
				table.insert(events, "SquatCompleted")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		elseif nextState.subPhase == "ToppleFall" then
			local need = active.g03ToppleFallSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "Resolved_Toppled"
				nextState.subPhaseElapsed = active.g03ToppleFallSec
				nextState.resolved = true
				nextState.grantToppleDownReward = true
				nextState.downDurationSec = active.g03ToppleDownSec
				table.insert(events, "SquatToppleKnockdown")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		else
			break
		end

		if remaining <= BEAT_EPS then
			break
		end
	end

	return nextState, events
end

function BossGymComedyRules.isInSquatVulnerabilityWindow(state: SquatState?): boolean
	if state == nil or state.resolved == true or state.subPhase ~= "Squatting" then
		return false
	end
	return state.repElapsed >= BossGymComedyRules.SQUAT_WINDOW_START_SEC
		and state.repElapsed < BossGymComedyRules.SQUAT_WINDOW_END_SEC
end

function BossGymComedyRules.getSquatKnockdownMultiplier(state: SquatState?, config: ComedyConfig?): number
	if BossGymComedyRules.isInSquatVulnerabilityWindow(state) then
		local active = resolveActiveConfig(config)
		return active.g03LegKnockdownMult
	end
	return 1.0
end

function BossGymComedyRules.applySquatKnockdownBuildup(
	state: SquatState,
	rawKnockdownDamage: number,
	config: ComedyConfig?
): (SquatState, boolean, number)
	local nextState = copySquat(state)
	if nextState.resolved or nextState.subPhase ~= "Squatting" then
		return nextState, false, 0
	end
	if not isFinite(rawKnockdownDamage) or rawKnockdownDamage <= 0 then
		return nextState, false, 0
	end
	local applied = rawKnockdownDamage * BossGymComedyRules.getSquatKnockdownMultiplier(nextState, config)
	nextState.legBuildup = math.min(nextState.legToppleThreshold, nextState.legBuildup + applied)
	if nextState.legBuildup >= nextState.legToppleThreshold then
		nextState.subPhase = "ToppleFall"
		nextState.subPhaseElapsed = 0
		return nextState, true, applied
	end
	return nextState, false, applied
end

function BossGymComedyRules.onSquatBossTailBroken(state: SquatState): (SquatState, boolean)
	local nextState = copySquat(state)
	if nextState.resolved then
		return nextState, false
	end
	nextState.subPhase = "Cancelled_TailBroken"
	nextState.resolved = true
	nextState.grantToppleDownReward = false
	nextState.downDurationSec = 0
	return nextState, true
end

function BossGymComedyRules.cancelSquat(state: SquatState): SquatState
	local nextState = copySquat(state)
	if nextState.resolved then
		return nextState
	end
	nextState.subPhase = "Cancelled_Aborted"
	nextState.resolved = true
	nextState.grantToppleDownReward = false
	nextState.downDurationSec = 0
	return nextState
end

export type MirrorVfxCounts = {
	sparkleHearts: number,
	shatterShards: number,
}

local HIGH_PRIORITY_CALLOUTS: { [string]: boolean } = {
	BossClimaxCombo = true,
	BossPartBreak = true,
	BossTimerExpired = true,
}

local LOW_PRIORITY_COMEDY_CALLOUTS: { [string]: boolean } = {
	BossG02Mirror = true,
	BossG02MirrorNoTail = true,
	BossG03Squat = true,
	BossG03FinalRep = true,
	BossG03Exhausted = true,
	BossG01Protein = true,
	BossG01Drink = true,
	BossG01Rage = true,
	BossG01Exhausted = true,
	BossG04Spawn = true,
	BossG04Slip = true,
	BossG04OffBalance = true,
	BossG04Recovered = true,
	BossG06Spawn = true,
	BossG06SpeedUp = true,
	BossG06Overdrive = true,
	BossG06Finished = true,
	BossG05Spawn = true,
	BossG05BackPlate = true,
	BossG05Finisher = true,
	BossG05Completed = true,
	BossG07Spawn = true,
	BossG07PlayerClaim = true,
	BossG07BellySlam = true,
	BossG07Fed = true,
	BossG08Spawn = true,
	BossG08Window = true,
	BossG08EarlyMiss = true,
	BossG08PlayerRound = true,
	BossG08BossRound = true,
	BossG08BossWin = true,
}

-- Returns false when an incoming low-priority comedy callout
-- (BossG02Mirror / BossG02MirrorNoTail / BossG03Squat / BossG03FinalRep / BossG03Exhausted
-- / BossG01Protein / BossG01Drink / BossG01Rage / BossG01Exhausted
-- / BossG04Spawn / BossG04Slip / BossG04OffBalance / BossG04Recovered
-- / BossG06Spawn / BossG06SpeedUp / BossG06Overdrive / BossG06Finished
-- / BossG05Spawn / BossG05BackPlate / BossG05Finisher / BossG05Completed
-- / BossG07Spawn / BossG07PlayerClaim / BossG07BellySlam / BossG07Fed
-- / BossG08Spawn / BossG08Window / BossG08EarlyMiss / BossG08PlayerRound / BossG08BossRound / BossG08BossWin)
-- would overwrite a higher-priority active callout (BossClimaxCombo, BossPartBreak, BossTimerExpired).
-- BossG02Shatter, BossG03Topple, BossG01Interrupt, BossG04Topple, BossG06WallCrash, BossG05Crush, BossG07Tantrum, and BossG08PlayerWin remain allowed to preempt.
function BossGymComedyRules.shouldPreemptCallout(activeName: string?, incomingName: string): boolean
	if type(incomingName) ~= "string" or incomingName == "" then
		return false
	end
	if activeName == nil or activeName == "" then
		return true
	end
	if LOW_PRIORITY_COMEDY_CALLOUTS[incomingName] == true and HIGH_PRIORITY_CALLOUTS[activeName] == true then
		return false
	end
	return true
end

-- Normal: { sparkleHearts = 6, shatterShards = 12 }; reducedVfx = true: { sparkleHearts = 3, shatterShards = 6 }.
function BossGymComedyRules.resolveMirrorVfxCounts(reducedVfx: boolean?): MirrorVfxCounts
	if reducedVfx == true then
		return {
			sparkleHearts = 3,
			shatterShards = 6,
		}
	end
	return {
		sparkleHearts = 6,
		shatterShards = 12,
	}
end

export type SquatVfxCounts = {
	sweatDrops: number,
	scatterPlates: number,
}

-- Normal: { sweatDrops = 6, scatterPlates = math.clamp(pairs * 2, 2, 10) }
-- reducedVfx = true: { sweatDrops = 3, scatterPlates = math.clamp(pairs, 1, 5) }
-- Non-finite or nil platePairs defaults to 1.
function BossGymComedyRules.resolveSquatVfxCounts(reducedVfx: boolean?, platePairs: number?): SquatVfxCounts
	local pairCount = 1
	if isFinite(platePairs) then
		pairCount = platePairs :: number
	end
	if reducedVfx == true then
		return {
			sweatDrops = 3,
			scatterPlates = math.clamp(pairCount, 1, 5),
		}
	end
	return {
		sweatDrops = 6,
		scatterPlates = math.clamp(pairCount * 2, 2, 10),
	}
end

export type ProteinVfxCounts = {
	spitDroplets: number,
	gulpSplashes: number,
	chaseDustPuffs: number,
}

-- Normal: { spitDroplets = 10, gulpSplashes = 4, chaseDustPuffs = 5 }
-- reducedVfx = true: { spitDroplets = 5, gulpSplashes = 2, chaseDustPuffs = 2 }
function BossGymComedyRules.resolveProteinVfxCounts(reducedVfx: boolean?): ProteinVfxCounts
	if reducedVfx == true then
		return {
			spitDroplets = 5,
			gulpSplashes = 2,
			chaseDustPuffs = 2,
		}
	end
	return {
		spitDroplets = 10,
		gulpSplashes = 4,
		chaseDustPuffs = 5,
	}
end

export type KettlebellVfxCounts = {
	slipSparks: number,
	bounceDebris: number,
	swingSweat: number,
}

-- Normal: { slipSparks = 8, bounceDebris = 10, swingSweat = 4 }
-- reducedVfx = true: { slipSparks = 4, bounceDebris = 5, swingSweat = 2 }
function BossGymComedyRules.resolveKettlebellVfxCounts(reducedVfx: boolean?): KettlebellVfxCounts
	if reducedVfx == true then
		return {
			slipSparks = 4,
			bounceDebris = 5,
			swingSweat = 2,
		}
	end
	return {
		slipSparks = 8,
		bounceDebris = 10,
		swingSweat = 4,
	}
end

export type TreadmillVfxCounts = {
	buttonSparks: number,
	launchSparks: number,
	wallDebris: number,
}

-- Normal: { buttonSparks = 6, launchSparks = 10, wallDebris = 12 }
-- reducedVfx = true: { buttonSparks = 3, launchSparks = 5, wallDebris = 6 }
function BossGymComedyRules.resolveTreadmillVfxCounts(reducedVfx: boolean?): TreadmillVfxCounts
	if reducedVfx == true then
		return {
			buttonSparks = 3,
			launchSparks = 5,
			wallDebris = 6,
		}
	end
	return {
		buttonSparks = 6,
		launchSparks = 10,
		wallDebris = 12,
	}
end

export type PushUpVfxCounts = {
	laneSparks: number,
	plateSparks: number,
	crushDebris: number,
}

-- Normal: { laneSparks = 8, plateSparks = 6, crushDebris = 12 }
-- reducedVfx = true: { laneSparks = 4, plateSparks = 3, crushDebris = 6 }
function BossGymComedyRules.resolvePushUpVfxCounts(reducedVfx: boolean?): PushUpVfxCounts
	if reducedVfx == true then
		return {
			laneSparks = 4,
			plateSparks = 3,
			crushDebris = 6,
		}
	end
	return {
		laneSparks = 8,
		plateSparks = 6,
		crushDebris = 12,
	}
end

export type CheatDayVfxCounts = {
	claimSparks: number,
	bellySlamDebris: number,
	tantrumSparks: number,
}

-- Normal: { claimSparks = 8, bellySlamDebris = 10, tantrumSparks = 12 }
-- reducedVfx = true: { claimSparks = 4, bellySlamDebris = 5, tantrumSparks = 6 }
function BossGymComedyRules.resolveCheatDayVfxCounts(reducedVfx: boolean?): CheatDayVfxCounts
	if reducedVfx == true then
		return {
			claimSparks = 4,
			bellySlamDebris = 5,
			tantrumSparks = 6,
		}
	end
	return {
		claimSparks = 8,
		bellySlamDebris = 10,
		tantrumSparks = 12,
	}
end

export type FlexBattleVfxCounts = {
	counterSparks: number,
	shockwaveDebris: number,
	collapseSparks: number,
}

-- Normal: { counterSparks = 10, shockwaveDebris = 10, collapseSparks = 12 }
-- reducedVfx = true: { counterSparks = 5, shockwaveDebris = 5, collapseSparks = 6 }
function BossGymComedyRules.resolveFlexBattleVfxCounts(reducedVfx: boolean?): FlexBattleVfxCounts
	if reducedVfx == true then
		return {
			counterSparks = 5,
			shockwaveDebris = 5,
			collapseSparks = 6,
		}
	end
	return {
		counterSparks = 10,
		shockwaveDebris = 10,
		collapseSparks = 12,
	}
end

local function wrapDrinkCycle(elapsed: number): number
	local length = BossGymComedyRules.PROTEIN_DRINK_CLIP_LENGTH_SEC
	if length <= 0 then
		return 0
	end
	local wrapped = elapsed % length
	if wrapped < 0 then
		wrapped += length
	end
	if wrapped >= length then
		return 0
	end
	return wrapped
end

local function proteinGulpTimeSec(beatIndex: number): number
	local zeroBased = beatIndex - 1
	local cycle = math.floor(zeroBased / 2)
	local slot = (zeroBased % 2) + 1
	return cycle * BossGymComedyRules.PROTEIN_DRINK_CLIP_LENGTH_SEC + BossGymComedyRules.PROTEIN_GULP_BEATS_SEC[slot]
end

local function emitProteinGulps(
	state: ProteinState,
	drinkElapsed: number,
	durationSec: number,
	events: { G01StepEvent }
)
	while true do
		local nextBeat = proteinGulpTimeSec(state.nextGulpBeatIndex)
		if nextBeat <= drinkElapsed + BEAT_EPS and nextBeat < durationSec then
			table.insert(events, "ProteinGulpBeat")
			state.gulpBeatCount += 1
			state.nextGulpBeatIndex += 1
		else
			break
		end
	end
end

local function applyProteinLiquid(
	state: ProteinState,
	drinkElapsed: number,
	durationSec: number,
	events: { G01StepEvent }
)
	local nextLiquid = BossGymComedyRules.computeProteinLiquidStage(drinkElapsed, durationSec)
	if nextLiquid < state.liquidStage then
		state.liquidStage = nextLiquid
		table.insert(events, "ProteinLiquidDrained")
	end
end

local function enterDrinking(state: ProteinState, events: { G01StepEvent })
	state.subPhase = "Drinking"
	state.subPhaseElapsed = 0
	state.liquidStage = BossGymComedyRules.SHAKER_LIQUID_MAX_STAGE
	state.drinkCycleElapsed = 0
	state.nextGulpBeatIndex = 1
	table.insert(events, "ProteinDrinkStarted")
end

local function shakerCandidateBlocked(
	shakerX: number,
	shakerZ: number,
	standX: number,
	standZ: number,
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?
): boolean
	if arenaRadius <= 0 then
		return true
	end
	if dist(shakerX, shakerZ, arenaCenterX, arenaCenterZ) > arenaRadius - WALL_CLEARANCE_STUDS then
		return true
	end
	if not (dist(standX, standZ, arenaCenterX, arenaCenterZ) < arenaRadius - STAND_INSET_STUDS) then
		return true
	end
	if type(doorways) == "table" then
		for _, doorway in doorways do
			if isFinite(doorway.x) and isFinite(doorway.z) then
				local required = doorwayClearance(doorway)
				if
					dist(shakerX, shakerZ, doorway.x, doorway.z) < required
					or dist(standX, standZ, doorway.x, doorway.z) < required
				then
					return true
				end
			end
		end
	end
	if type(forbiddenCircles) == "table" then
		for _, circle in forbiddenCircles do
			if isFinite(circle.x) and isFinite(circle.z) then
				local radius = 0
				if isFinite(circle.radius) then
					radius = math.max(0, circle.radius)
				end
				local required = radius + FORBIDDEN_PAD_STUDS
				if
					dist(shakerX, shakerZ, circle.x, circle.z) < required
					or dist(standX, standZ, circle.x, circle.z) < required
				then
					return true
				end
			end
		end
	end
	return false
end

local function shakerMinClearance(
	shakerX: number,
	shakerZ: number,
	standX: number,
	standZ: number,
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	shakerDist: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?
): number
	local minClearance = arenaRadius - shakerDist
	local standWall = (arenaRadius - STAND_INSET_STUDS) - dist(standX, standZ, arenaCenterX, arenaCenterZ)
	if standWall < minClearance then
		minClearance = standWall
	end
	if type(doorways) == "table" then
		for _, doorway in doorways do
			if isFinite(doorway.x) and isFinite(doorway.z) then
				local required = doorwayClearance(doorway)
				local shakerGap = dist(shakerX, shakerZ, doorway.x, doorway.z) - required
				local standGap = dist(standX, standZ, doorway.x, doorway.z) - required
				if shakerGap < minClearance then
					minClearance = shakerGap
				end
				if standGap < minClearance then
					minClearance = standGap
				end
			end
		end
	end
	if type(forbiddenCircles) == "table" then
		for _, circle in forbiddenCircles do
			if isFinite(circle.x) and isFinite(circle.z) then
				local radius = 0
				if isFinite(circle.radius) then
					radius = math.max(0, circle.radius)
				end
				local required = radius + FORBIDDEN_PAD_STUDS
				local shakerGap = dist(shakerX, shakerZ, circle.x, circle.z) - required
				local standGap = dist(standX, standZ, circle.x, circle.z) - required
				if shakerGap < minClearance then
					minClearance = shakerGap
				end
				if standGap < minClearance then
					minClearance = standGap
				end
			end
		end
	end
	return minClearance
end

function BossGymComedyRules.computeShakerScale(bossScale: number?, monsterId: number?): number
	if monsterId == PILOT_B13 then
		return 1.29
	end
	if monsterId == PILOT_B15 then
		return 0.92
	end
	local scale = finiteOr(bossScale, DEFAULT_BOSS_SCALE)
	return math.clamp(math.round((0.92 + (scale - 0.85) * 0.37 / 0.45) * 100) / 100, 0.92, 1.29)
end

function BossGymComedyRules.computeShakerRestY(floorY: number, shakerScale: number): number
	local safeScale = if isFinite(shakerScale) and shakerScale > 0 then shakerScale else 1
	return finiteOr(floorY, 0) + BossGymComedyRules.SHAKER_REST_OFFSET_Y * safeScale
end

function BossGymComedyRules.getShakerGripSpec(monsterId: number?): ShakerGripSpec
	if monsterId == PILOT_B15 then
		return {
			posX = 0,
			posY = 0.19,
			posZ = 1.36,
			rotXDeg = -31.10,
			rotYDeg = 62.22,
			rotZDeg = 63.14,
			isOverride = true,
		}
	end
	return {
		posX = 0,
		posY = 0.17,
		posZ = 0.69,
		rotXDeg = -25.85,
		rotYDeg = 57.83,
		rotZDeg = 57.40,
		isOverride = false,
	}
end

function BossGymComedyRules.computeProteinInterruptThreshold(scaledBossMaxHp: number, config: ComedyConfig?): number
	local active = resolveActiveConfig(config)
	if not isFinite(scaledBossMaxHp) or scaledBossMaxHp <= 0 then
		return BossGymComedyRules.MIN_PROTEIN_INTERRUPT_DAMAGE
	end
	local clearSec = active.g01TargetClearSec
	if not isFinite(clearSec) or clearSec <= 0 then
		clearSec = DEFAULT_CONFIG.g01TargetClearSec
	end
	local refPartyDps = scaledBossMaxHp / clearSec
	local raw = math.ceil(refPartyDps * active.g01InterruptDpsSec)
	return math.max(BossGymComedyRules.MIN_PROTEIN_INTERRUPT_DAMAGE, raw)
end

function BossGymComedyRules.computeProteinLiquidStage(elapsedSec: number, durationSec: number): number
	if not isFinite(durationSec) or durationSec <= 0 then
		return 0
	end
	local progress = math.clamp(finiteOr(elapsedSec, 0) / durationSec, 0, 1)
	if progress + BEAT_EPS >= 1 then
		return 0
	end
	return BossGymComedyRules.SHAKER_LIQUID_MAX_STAGE
		- math.floor(progress * BossGymComedyRules.SHAKER_LIQUID_MAX_STAGE)
end

function BossGymComedyRules.resolveShakerPlacement(ctx: ShakerPlacementContext): ShakerPlacement?
	if type(ctx) ~= "table" then
		return nil
	end
	if
		not isFinite(ctx.arenaCenterX)
		or not isFinite(ctx.arenaCenterZ)
		or not isFinite(ctx.arenaRadius)
		or not isFinite(ctx.bossX)
		or not isFinite(ctx.bossZ)
		or ctx.arenaRadius <= 0
	then
		return nil
	end

	local arenaRadius = ctx.arenaRadius
	local shakerDist = arenaRadius * BossGymComedyRules.SHAKER_DIST_RATIO
	local shakerScale = BossGymComedyRules.computeShakerScale(ctx.bossScale, ctx.monsterId)
	local standOffset = BossGymComedyRules.SHAKER_STAND_OFFSET_STUDS
	local baseAngle = finiteOr(ctx.baseAngleRad, 0)
	local doorways = ctx.doorways
	local forbiddenCircles = ctx.forbiddenCircles

	type Candidate = {
		index: number,
		placement: ShakerPlacement,
		bossStandDist: number,
		minClearance: number,
	}

	local valid: { Candidate } = {}
	for i = 0, ANGLE_SAMPLES - 1 do
		local angle = baseAngle + i * (TWO_PI / ANGLE_SAMPLES)
		local shakerX = ctx.arenaCenterX + math.cos(angle) * shakerDist
		local shakerZ = ctx.arenaCenterZ + math.sin(angle) * shakerDist
		local inwardX = -math.cos(angle)
		local inwardZ = -math.sin(angle)
		local standX = shakerX + inwardX * standOffset
		local standZ = shakerZ + inwardZ * standOffset
		if
			shakerCandidateBlocked(
				shakerX,
				shakerZ,
				standX,
				standZ,
				ctx.arenaCenterX,
				ctx.arenaCenterZ,
				arenaRadius,
				doorways,
				forbiddenCircles
			)
		then
			continue
		end
		table.insert(valid, {
			index = i,
			placement = {
				shakerX = shakerX,
				shakerZ = shakerZ,
				shakerScale = shakerScale,
				standX = standX,
				standZ = standZ,
				bossFaceX = -inwardX,
				bossFaceZ = -inwardZ,
				standOffsetStuds = standOffset,
			},
			bossStandDist = dist(ctx.bossX, ctx.bossZ, standX, standZ),
			minClearance = shakerMinClearance(
				shakerX,
				shakerZ,
				standX,
				standZ,
				ctx.arenaCenterX,
				ctx.arenaCenterZ,
				arenaRadius,
				shakerDist,
				doorways,
				forbiddenCircles
			),
		})
	end

	if #valid == 0 then
		return nil
	end

	local preferred: { Candidate } = {}
	for _, candidate in valid do
		if
			candidate.bossStandDist >= SHAKER_PREFERRED_DIST_MIN
			and candidate.bossStandDist <= SHAKER_PREFERRED_DIST_MAX
		then
			table.insert(preferred, candidate)
		end
	end

	local chosen: Candidate? = nil
	if #preferred > 0 then
		for _, candidate in preferred do
			local replace = chosen == nil
			if chosen ~= nil then
				local bestDelta = math.abs(chosen.bossStandDist - SHAKER_PREFERRED_DIST_TARGET)
				local candDelta = math.abs(candidate.bossStandDist - SHAKER_PREFERRED_DIST_TARGET)
				replace = candDelta < bestDelta - 1e-9
					or (math.abs(candDelta - bestDelta) <= 1e-9 and candidate.index < chosen.index)
			end
			if replace then
				chosen = candidate
			end
		end
	else
		for _, candidate in valid do
			local replace = chosen == nil
			if chosen ~= nil then
				replace = candidate.minClearance > chosen.minClearance + 1e-9
					or (
						math.abs(candidate.minClearance - chosen.minClearance) <= 1e-9
						and candidate.index < chosen.index
					)
			end
			if replace then
				chosen = candidate
			end
		end
	end

	if chosen == nil then
		return nil
	end
	return chosen.placement
end

function BossGymComedyRules.createProteinState(
	instanceId: number,
	placement: ShakerPlacement,
	scaledBossMaxHp: number,
	startedAt: number,
	config: ComedyConfig?
): ProteinState
	local active = resolveActiveConfig(config)
	return {
		patternId = "G01",
		instanceId = if isFinite(instanceId) then instanceId else 0,
		subPhase = "Spotted",
		startedAt = finiteOr(startedAt, 0),
		subPhaseElapsed = 0,
		shakerX = finiteOr(placement.shakerX, 0),
		shakerZ = finiteOr(placement.shakerZ, 0),
		shakerScale = finiteOr(placement.shakerScale, 1),
		standX = finiteOr(placement.standX, 0),
		standZ = finiteOr(placement.standZ, 0),
		bossFaceX = finiteOr(placement.bossFaceX, 0),
		bossFaceZ = finiteOr(placement.bossFaceZ, 1),
		liquidStage = BossGymComedyRules.SHAKER_LIQUID_MAX_STAGE,
		drinkCycleElapsed = 0,
		nextGulpBeatIndex = 1,
		gulpBeatCount = 0,
		damageDealt = 0,
		interruptThreshold = BossGymComedyRules.computeProteinInterruptThreshold(scaledBossMaxHp, active),
		tossReleased = false,
		resolved = false,
		grantInterruptDownReward = false,
		downDurationSec = 0,
		grantProteinRageBuff = false,
		rageDurationSec = 0,
		rageExhaustedSec = 0,
	}
end

function BossGymComedyRules.stepProtein(
	state: ProteinState,
	dt: number,
	bossX: number,
	bossZ: number,
	config: ComedyConfig?
): (ProteinState, { G01StepEvent })
	local nextState = copyProtein(state)
	local events: { G01StepEvent } = {}
	if nextState.resolved or BossGymComedyRules.isTerminal(nextState) then
		return nextState, events
	end

	local active = resolveActiveConfig(config)
	local remaining = 0
	if isFinite(dt) and dt > 0 then
		remaining = dt
	end
	local safeBossX = finiteOr(bossX, nextState.standX)
	local safeBossZ = finiteOr(bossZ, nextState.standZ)

	local guard = 0
	while guard < 32 do
		guard += 1
		if nextState.resolved then
			break
		end

		if nextState.subPhase == "Spotted" then
			local need = active.g01SpottedSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "RunningToShaker"
				nextState.subPhaseElapsed = 0
				table.insert(events, "ProteinRunStarted")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		elseif nextState.subPhase == "RunningToShaker" then
			local arrived = dist(safeBossX, safeBossZ, nextState.standX, nextState.standZ)
				<= BossGymComedyRules.SHAKER_ARRIVAL_TOLERANCE_STUDS
			if arrived then
				enterDrinking(nextState, events)
			else
				local need = active.g01RunTimeoutSec - nextState.subPhaseElapsed
				if remaining + BEAT_EPS >= need then
					remaining = math.max(0, remaining - math.max(0, need))
					enterDrinking(nextState, events)
				else
					nextState.subPhaseElapsed += remaining
					remaining = 0
					break
				end
			end
		elseif nextState.subPhase == "Drinking" then
			local need = active.g01DrinkDurationSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				local step = math.max(0, need)
				nextState.subPhaseElapsed += step
				nextState.drinkCycleElapsed = wrapDrinkCycle(nextState.drinkCycleElapsed + step)
				emitProteinGulps(nextState, nextState.subPhaseElapsed, active.g01DrinkDurationSec, events)
				remaining = math.max(0, remaining - step)
				nextState.liquidStage = 0
				nextState.subPhase = "TossAndFlex"
				nextState.subPhaseElapsed = 0
				nextState.tossReleased = false
				table.insert(events, "ProteinDrinkCompleted")
			else
				nextState.subPhaseElapsed += remaining
				nextState.drinkCycleElapsed = wrapDrinkCycle(nextState.drinkCycleElapsed + remaining)
				emitProteinGulps(nextState, nextState.subPhaseElapsed, active.g01DrinkDurationSec, events)
				applyProteinLiquid(nextState, nextState.subPhaseElapsed, active.g01DrinkDurationSec, events)
				remaining = 0
				break
			end
		elseif nextState.subPhase == "SpitTake" then
			local need = active.g01SpitTakeSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "Resolved_Interrupted"
				nextState.subPhaseElapsed = active.g01SpitTakeSec
				nextState.resolved = true
				nextState.grantInterruptDownReward = true
				nextState.downDurationSec = active.g01InterruptDownSec
				nextState.grantProteinRageBuff = false
				table.insert(events, "ProteinInterruptKnockdown")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		elseif nextState.subPhase == "TossAndFlex" then
			if
				nextState.tossReleased ~= true
				and nextState.subPhaseElapsed + remaining + BEAT_EPS >= BossGymComedyRules.PROTEIN_THROW_RELEASE_SEC
			then
				nextState.tossReleased = true
				table.insert(events, "ProteinBottleTossed")
			end
			local need = active.g01TossFlexSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				if nextState.tossReleased ~= true then
					nextState.tossReleased = true
					table.insert(events, "ProteinBottleTossed")
				end
				nextState.subPhase = "Resolved_Enraged"
				nextState.resolved = true
				nextState.grantInterruptDownReward = false
				nextState.downDurationSec = 0
				nextState.grantProteinRageBuff = true
				nextState.rageDurationSec = active.g01RageDurationSec
				nextState.rageExhaustedSec = active.g01RageExhaustedSec
				table.insert(events, "ProteinRageGranted")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		else
			break
		end

		if remaining <= BEAT_EPS then
			break
		end
	end

	return nextState, events
end

function BossGymComedyRules.applyProteinDamage(
	state: ProteinState,
	validDamage: number,
	_config: ComedyConfig?
): (ProteinState, boolean, number)
	local nextState = copyProtein(state)
	if nextState.resolved or nextState.subPhase ~= "Drinking" then
		return nextState, false, 0
	end
	if not isFinite(validDamage) or validDamage <= 0 then
		return nextState, false, 0
	end
	local applied = validDamage
	nextState.damageDealt = math.min(nextState.interruptThreshold, nextState.damageDealt + applied)
	if nextState.damageDealt >= nextState.interruptThreshold then
		nextState.subPhase = "SpitTake"
		nextState.subPhaseElapsed = 0
		return nextState, true, applied
	end
	return nextState, false, applied
end

function BossGymComedyRules.onProteinBossTailBroken(state: ProteinState): (ProteinState, boolean)
	local nextState = copyProtein(state)
	if nextState.resolved then
		return nextState, false
	end
	nextState.subPhase = "Cancelled_TailBroken"
	nextState.resolved = true
	nextState.grantInterruptDownReward = false
	nextState.grantProteinRageBuff = false
	nextState.downDurationSec = 0
	return nextState, true
end

function BossGymComedyRules.cancelProtein(state: ProteinState): ProteinState
	local nextState = copyProtein(state)
	if nextState.resolved then
		return nextState
	end
	nextState.subPhase = "Cancelled_Aborted"
	nextState.resolved = true
	nextState.grantInterruptDownReward = false
	nextState.grantProteinRageBuff = false
	nextState.downDurationSec = 0
	return nextState
end

function BossGymComedyRules.createProteinBuffState(config: ComedyConfig?): ProteinBuffState
	local active = resolveActiveConfig(config)
	return {
		phase = "Rage",
		remainingSec = active.g01RageDurationSec,
		exhaustedSec = active.g01RageExhaustedSec,
		damageMult = active.g01RageDamageMult,
		speedMult = active.g01RageSpeedMult,
	}
end

function BossGymComedyRules.stepProteinBuff(
	buff: ProteinBuffState,
	dt: number
): (ProteinBuffState, { ProteinBuffEvent })
	local nextBuff = copyProteinBuff(buff)
	local events: { ProteinBuffEvent } = {}
	if not isFinite(dt) or dt <= 0 then
		return nextBuff, events
	end
	if nextBuff.phase == "Ended" then
		return nextBuff, events
	end

	local remaining = dt
	if nextBuff.phase == "Rage" then
		if remaining + BEAT_EPS >= nextBuff.remainingSec then
			remaining = math.max(0, remaining - math.max(0, nextBuff.remainingSec))
			nextBuff.phase = "Exhausted"
			nextBuff.remainingSec = nextBuff.exhaustedSec
			table.insert(events, "ProteinExhaustedStarted")
		else
			nextBuff.remainingSec -= remaining
			return nextBuff, events
		end
	end
	if nextBuff.phase == "Exhausted" then
		if remaining + BEAT_EPS >= nextBuff.remainingSec then
			nextBuff.phase = "Ended"
			nextBuff.remainingSec = 0
			table.insert(events, "ProteinBuffEnded")
		else
			nextBuff.remainingSec -= remaining
		end
	end
	return nextBuff, events
end

function BossGymComedyRules.resolveProteinCombatModifiers(
	baseEnrageSpeedMult: number?,
	baseEnrageDamageMult: number?,
	isEnraged: boolean?,
	buff: ProteinBuffState?,
	config: ComedyConfig?
): ProteinCombatModifiers
	local active = resolveActiveConfig(config)
	local enrageSpd = 1.0
	if isEnraged == true and isFinite(baseEnrageSpeedMult) and (baseEnrageSpeedMult :: number) > 0 then
		enrageSpd = baseEnrageSpeedMult :: number
	end
	local enrageDmg = 1.0
	if isEnraged == true and isFinite(baseEnrageDamageMult) and (baseEnrageDamageMult :: number) > 0 then
		enrageDmg = baseEnrageDamageMult :: number
	end
	local isRage = buff ~= nil and buff.phase == "Rage" and isFinite(buff.remainingSec) and buff.remainingSec > 0
	local isExhausted = buff ~= nil
		and buff.phase == "Exhausted"
		and isFinite(buff.remainingSec)
		and buff.remainingSec > 0
	local rageSpd = 1.0
	local rageDmg = 1.0
	if isRage and buff ~= nil then
		rageSpd = buff.speedMult
		rageDmg = buff.damageMult
	end
	local rawSpeed = enrageSpd * rageSpd
	local cappedSpeed = if isRage then math.min(active.g01MaxCombinedSpeedMult, rawSpeed) else enrageSpd
	return {
		damageMult = enrageDmg * rageDmg,
		speedMult = cappedSpeed,
		isRageActive = isRage,
		isExhausted = isExhausted,
	}
end

local function normalize2(x: number, z: number, fallbackX: number, fallbackZ: number): (number, number)
	if not isFinite(x) or not isFinite(z) then
		return fallbackX, fallbackZ
	end
	local len = math.sqrt(x * x + z * z)
	if len <= 1e-9 then
		return fallbackX, fallbackZ
	end
	return x / len, z / len
end

local function clampToRadius(x: number, z: number, centerX: number, centerZ: number, radius: number): (number, number)
	local dx = x - centerX
	local dz = z - centerZ
	local distSq = dx * dx + dz * dz
	if distSq > radius * radius and distSq > 1e-12 then
		local scale = radius / math.sqrt(distSq)
		return centerX + dx * scale, centerZ + dz * scale
	end
	return x, z
end

local function kettlebellCandidateBlocked(
	kettlebellX: number,
	kettlebellZ: number,
	standX: number,
	standZ: number,
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?
): boolean
	if arenaRadius <= 0 then
		return true
	end
	if dist(kettlebellX, kettlebellZ, arenaCenterX, arenaCenterZ) > arenaRadius - WALL_CLEARANCE_STUDS then
		return true
	end
	if not (dist(standX, standZ, arenaCenterX, arenaCenterZ) < arenaRadius - STAND_INSET_STUDS) then
		return true
	end
	if type(doorways) == "table" then
		for _, doorway in doorways do
			if isFinite(doorway.x) and isFinite(doorway.z) then
				local required = doorwayClearance(doorway)
				if
					dist(kettlebellX, kettlebellZ, doorway.x, doorway.z) < required
					or dist(standX, standZ, doorway.x, doorway.z) < required
				then
					return true
				end
			end
		end
	end
	if type(forbiddenCircles) == "table" then
		for _, circle in forbiddenCircles do
			if isFinite(circle.x) and isFinite(circle.z) then
				local radius = 0
				if isFinite(circle.radius) then
					radius = math.max(0, circle.radius)
				end
				local required = radius + FORBIDDEN_PAD_STUDS
				if
					dist(kettlebellX, kettlebellZ, circle.x, circle.z) < required
					or dist(standX, standZ, circle.x, circle.z) < required
				then
					return true
				end
			end
		end
	end
	return false
end

local function kettlebellMinClearance(
	kettlebellX: number,
	kettlebellZ: number,
	standX: number,
	standZ: number,
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	kettlebellDist: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?
): number
	local minClearance = arenaRadius - kettlebellDist
	local standWall = (arenaRadius - STAND_INSET_STUDS) - dist(standX, standZ, arenaCenterX, arenaCenterZ)
	if standWall < minClearance then
		minClearance = standWall
	end
	if type(doorways) == "table" then
		for _, doorway in doorways do
			if isFinite(doorway.x) and isFinite(doorway.z) then
				local required = doorwayClearance(doorway)
				local kettlebellGap = dist(kettlebellX, kettlebellZ, doorway.x, doorway.z) - required
				local standGap = dist(standX, standZ, doorway.x, doorway.z) - required
				if kettlebellGap < minClearance then
					minClearance = kettlebellGap
				end
				if standGap < minClearance then
					minClearance = standGap
				end
			end
		end
	end
	if type(forbiddenCircles) == "table" then
		for _, circle in forbiddenCircles do
			if isFinite(circle.x) and isFinite(circle.z) then
				local radius = 0
				if isFinite(circle.radius) then
					radius = math.max(0, circle.radius)
				end
				local required = radius + FORBIDDEN_PAD_STUDS
				local kettlebellGap = dist(kettlebellX, kettlebellZ, circle.x, circle.z) - required
				local standGap = dist(standX, standZ, circle.x, circle.z) - required
				if kettlebellGap < minClearance then
					minClearance = kettlebellGap
				end
				if standGap < minClearance then
					minClearance = standGap
				end
			end
		end
	end
	return minClearance
end

local function updateKettlebellAim(
	state: KettlebellState,
	bossX: number,
	bossZ: number,
	aimTargetX: number?,
	aimTargetZ: number?
)
	if state.aimLocked then
		return
	end
	if not isFinite(aimTargetX) or not isFinite(aimTargetZ) then
		return
	end
	local dx = (aimTargetX :: number) - bossX
	local dz = (aimTargetZ :: number) - bossZ
	if dist(bossX, bossZ, aimTargetX :: number, aimTargetZ :: number) <= 0.5 then
		return
	end
	local dirX, dirZ = normalize2(dx, dz, state.aimDirX, state.aimDirZ)
	state.aimDirX = dirX
	state.aimDirZ = dirZ
	state.bossFaceX = dirX
	state.bossFaceZ = dirZ
end

local function lockKettlebellAim(
	state: KettlebellState,
	bossX: number,
	bossZ: number,
	config: ComedyConfig?,
	events: { G04StepEvent }?
)
	if state.aimLocked and state.trajectory ~= nil then
		return
	end
	local trajectory = BossGymComedyRules.computeKettlebellTrajectory(
		state.arenaCenterX,
		state.arenaCenterZ,
		state.arenaRadius,
		bossX,
		bossZ,
		state.aimDirX,
		state.aimDirZ,
		state.kettlebellScale,
		state.monsterId,
		config
	)
	state.trajectory = trajectory
	state.aimLocked = true
	state.aimDirX = trajectory.dirX
	state.aimDirZ = trajectory.dirZ
	state.bossFaceX = trajectory.dirX
	state.bossFaceZ = trajectory.dirZ
	if events ~= nil then
		table.insert(events, "KettlebellAimLocked")
	end
end

local function enterKettlebellSwinging(state: KettlebellState, events: { G04StepEvent })
	state.subPhase = "Swinging"
	state.subPhaseElapsed = 0
	state.swingIndex = 1
	state.swingElapsed = 0
	state.swingSpeedMult = BossGymComedyRules.computeKettlebellSwingSpeed(1, state.totalSwings)
	state.aimLocked = false
	table.insert(events, "KettlebellPickupStarted")
	table.insert(events, "KettlebellSwingStarted")
end

local function advanceKettlebellProjectile(state: KettlebellState, dt: number, events: { G04StepEvent })
	if state.trajectory == nil or not isFinite(dt) or dt <= 0 then
		return
	end
	local trajectory = state.trajectory :: KettlebellTrajectory
	local remaining = dt
	if state.projectilePhase == "Flying" then
		local need = trajectory.flightDurationSec - state.projectileElapsed
		if remaining + BEAT_EPS >= need then
			remaining = math.max(0, remaining - math.max(0, need))
			state.projectilePhase = "Bouncing"
			state.projectileElapsed = 0
			table.insert(events, "KettlebellWallBounced")
		else
			state.projectileElapsed += remaining
			return
		end
	end
	if state.projectilePhase == "Bouncing" then
		local need = trajectory.bounceDurationSec - state.projectileElapsed
		if remaining + BEAT_EPS >= need then
			state.projectilePhase = "Landed"
			state.projectileElapsed = trajectory.bounceDurationSec
			table.insert(events, "KettlebellBounceLanded")
		else
			state.projectileElapsed += remaining
		end
	end
end

function BossGymComedyRules.computeKettlebellScale(bossScale: number?, monsterId: number?): number
	if isFinite(bossScale) and (bossScale :: number) > 0 then
		return math.clamp(math.round((bossScale :: number) * 100) / 100, 0.5, 2.5)
	end
	if monsterId == PILOT_B13 then
		return 1.30
	end
	if monsterId == PILOT_B15 then
		return 0.85
	end
	return 1.0
end

function BossGymComedyRules.computeKettlebellRestY(floorY: number, kettlebellScale: number): number
	local safeScale = if isFinite(kettlebellScale) and kettlebellScale > 0 then kettlebellScale else 1
	return finiteOr(floorY, 0) + BossGymComedyRules.KETTLEBELL_REST_OFFSET_Y * safeScale
end

function BossGymComedyRules.getKettlebellReleaseOffset(monsterId: number?): KettlebellReleaseOffset
	if monsterId == PILOT_B13 then
		return { right = 0.96723, height = 3.87972, forward = 7.35286 }
	end
	if monsterId == PILOT_B15 then
		return { right = 0.63055, height = 4.47154, forward = 7.12450 }
	end
	return { right = 0.80, height = 4.18, forward = 7.24 }
end

function BossGymComedyRules.computeKettlebellSwingSpeed(swingIndex: number, totalSwings: number): number
	local total = math.clamp(math.floor(finiteOr(totalSwings, 3)), 2, 5)
	local idx = math.clamp(math.floor(finiteOr(swingIndex, 1)), 1, total)
	return 1.00 + 0.50 * ((idx - 1) / (total - 1))
end

function BossGymComedyRules.computeKettlebellCounterThreshold(scaledBossMaxHp: number, config: ComedyConfig?): number
	local active = resolveActiveConfig(config)
	if not isFinite(scaledBossMaxHp) or scaledBossMaxHp <= 0 then
		return BossGymComedyRules.MIN_KETTLEBELL_COUNTER_DAMAGE
	end
	local clearSec = active.g01TargetClearSec
	if not isFinite(clearSec) or clearSec <= 0 then
		clearSec = DEFAULT_CONFIG.g01TargetClearSec
	end
	local dpsSec = active.g04CounterDpsSec
	if not isFinite(dpsSec) or dpsSec <= 0 then
		dpsSec = DEFAULT_CONFIG.g04CounterDpsSec
	end
	local refPartyDps = scaledBossMaxHp / clearSec
	local raw = math.ceil(refPartyDps * dpsSec)
	return math.max(BossGymComedyRules.MIN_KETTLEBELL_COUNTER_DAMAGE, raw)
end

function BossGymComedyRules.resolveKettlebellPlacement(ctx: KettlebellPlacementContext): KettlebellPlacement?
	if type(ctx) ~= "table" then
		return nil
	end
	if
		not isFinite(ctx.arenaCenterX)
		or not isFinite(ctx.arenaCenterZ)
		or not isFinite(ctx.arenaRadius)
		or not isFinite(ctx.bossX)
		or not isFinite(ctx.bossZ)
		or ctx.arenaRadius <= 0
	then
		return nil
	end

	local arenaRadius = ctx.arenaRadius
	local kettlebellDist = arenaRadius * BossGymComedyRules.KETTLEBELL_DIST_RATIO
	local kettlebellScale = BossGymComedyRules.computeKettlebellScale(ctx.bossScale, ctx.monsterId)
	local standOffset = BossGymComedyRules.KETTLEBELL_STAND_OFFSET_STUDS
	local baseAngle = finiteOr(ctx.baseAngleRad, 0)
	local doorways = ctx.doorways
	local forbiddenCircles = ctx.forbiddenCircles

	type Candidate = {
		index: number,
		placement: KettlebellPlacement,
		bossStandDist: number,
		minClearance: number,
	}

	local valid: { Candidate } = {}
	for i = 0, ANGLE_SAMPLES - 1 do
		local angle = baseAngle + i * (TWO_PI / ANGLE_SAMPLES)
		local kettlebellX = ctx.arenaCenterX + math.cos(angle) * kettlebellDist
		local kettlebellZ = ctx.arenaCenterZ + math.sin(angle) * kettlebellDist
		local inwardX = -math.cos(angle)
		local inwardZ = -math.sin(angle)
		local standX = kettlebellX + inwardX * standOffset
		local standZ = kettlebellZ + inwardZ * standOffset
		if
			kettlebellCandidateBlocked(
				kettlebellX,
				kettlebellZ,
				standX,
				standZ,
				ctx.arenaCenterX,
				ctx.arenaCenterZ,
				arenaRadius,
				doorways,
				forbiddenCircles
			)
		then
			continue
		end
		table.insert(valid, {
			index = i,
			placement = {
				kettlebellX = kettlebellX,
				kettlebellZ = kettlebellZ,
				kettlebellScale = kettlebellScale,
				standX = standX,
				standZ = standZ,
				bossFaceX = -inwardX,
				bossFaceZ = -inwardZ,
				standOffsetStuds = standOffset,
			},
			bossStandDist = dist(ctx.bossX, ctx.bossZ, standX, standZ),
			minClearance = kettlebellMinClearance(
				kettlebellX,
				kettlebellZ,
				standX,
				standZ,
				ctx.arenaCenterX,
				ctx.arenaCenterZ,
				arenaRadius,
				kettlebellDist,
				doorways,
				forbiddenCircles
			),
		})
	end

	if #valid == 0 then
		return nil
	end

	local preferred: { Candidate } = {}
	for _, candidate in valid do
		if
			candidate.bossStandDist >= KETTLEBELL_PREFERRED_DIST_MIN
			and candidate.bossStandDist <= KETTLEBELL_PREFERRED_DIST_MAX
		then
			table.insert(preferred, candidate)
		end
	end

	local chosen: Candidate? = nil
	if #preferred > 0 then
		for _, candidate in preferred do
			local replace = chosen == nil
			if chosen ~= nil then
				local bestDelta = math.abs(chosen.bossStandDist - KETTLEBELL_PREFERRED_DIST_TARGET)
				local candDelta = math.abs(candidate.bossStandDist - KETTLEBELL_PREFERRED_DIST_TARGET)
				replace = candDelta < bestDelta - 1e-9
					or (math.abs(candDelta - bestDelta) <= 1e-9 and candidate.index < chosen.index)
			end
			if replace then
				chosen = candidate
			end
		end
	else
		for _, candidate in valid do
			local replace = chosen == nil
			if chosen ~= nil then
				replace = candidate.minClearance > chosen.minClearance + 1e-9
					or (
						math.abs(candidate.minClearance - chosen.minClearance) <= 1e-9
						and candidate.index < chosen.index
					)
			end
			if replace then
				chosen = candidate
			end
		end
	end

	if chosen == nil then
		return nil
	end
	return chosen.placement
end

function BossGymComedyRules.computeKettlebellTrajectory(
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	bossX: number,
	bossZ: number,
	aimDirX: number,
	aimDirZ: number,
	kettlebellScale: number,
	monsterId: number?,
	config: ComedyConfig?
): KettlebellTrajectory
	local active = resolveActiveConfig(config)
	local centerX = finiteOr(arenaCenterX, 0)
	local centerZ = finiteOr(arenaCenterZ, 0)
	local safeBossX = finiteOr(bossX, centerX)
	local safeBossZ = finiteOr(bossZ, centerZ)
	local fallbackX, fallbackZ = normalize2(centerX - safeBossX, centerZ - safeBossZ, 0, -1)
	local dirX, dirZ = normalize2(aimDirX, aimDirZ, fallbackX, fallbackZ)
	local off = BossGymComedyRules.getKettlebellReleaseOffset(monsterId)
	local safeScale = BossGymComedyRules.computeKettlebellScale(kettlebellScale, monsterId)
	local rightX = -dirZ
	local rightZ = dirX
	local rawStartX = safeBossX + dirX * (off.forward * safeScale) + rightX * (off.right * safeScale)
	local rawStartZ = safeBossZ + dirZ * (off.forward * safeScale) + rightZ * (off.right * safeScale)
	local startHeight = math.max(1.2, off.height * safeScale)
	local wallMargin = math.max(4.0, BossGymComedyRules.KETTLEBELL_BODY_RADIUS_STUDS * safeScale + 2.0)
	local effR = math.max(12.0, finiteOr(arenaRadius, 75) - wallMargin)
	local startX, startZ = clampToRadius(rawStartX, rawStartZ, centerX, centerZ, math.max(0, effR - 4.0))
	local ox = startX - centerX
	local oz = startZ - centerZ
	local b = ox * dirX + oz * dirZ
	local c = ox * ox + oz * oz - effR * effR
	local disc = math.max(0, b * b - c)
	local flightDist = math.max(6.0, -b + math.sqrt(disc))
	local impactX = startX + dirX * flightDist
	local impactZ = startZ + dirZ * flightDist
	local speed = math.max(20.0, active.g04FlightSpeed)
	local flightDurationSec = math.clamp(flightDist / speed, 0.35, 1.40)
	local lineHalfWidth = math.max(3.5, BossGymComedyRules.KETTLEBELL_BODY_RADIUS_STUDS * safeScale + 2.2)
	local nx, nz = normalize2(centerX - impactX, centerZ - impactZ, -dirX, -dirZ)
	local dotDN = dirX * nx + dirZ * nz
	local rx = dirX - 2 * dotDN * nx
	local rz = dirZ - 2 * dotDN * nz
	if rx * nx + rz * nz <= 0.15 then
		rx = nx
		rz = nz
	end
	rx, rz = normalize2(rx, rz, nx, nz)
	local bounceDist = math.clamp(effR * 0.34, 16.0, 28.0)
	local bounceX = impactX + rx * bounceDist
	local bounceZ = impactZ + rz * bounceDist
	bounceX, bounceZ = clampToRadius(bounceX, bounceZ, centerX, centerZ, math.max(0, effR - 2.0))
	return {
		startX = startX,
		startZ = startZ,
		startHeight = startHeight,
		dirX = dirX,
		dirZ = dirZ,
		impactX = impactX,
		impactZ = impactZ,
		flightDist = flightDist,
		flightDurationSec = flightDurationSec,
		lineHalfWidth = lineHalfWidth,
		bounceX = bounceX,
		bounceZ = bounceZ,
		bounceDist = bounceDist,
		bounceDurationSec = math.clamp(active.g04BounceDurationSec, 0.30, 1.50),
		bounceRadius = math.max(8.5, BossGymComedyRules.KETTLEBELL_BODY_RADIUS_STUDS * safeScale * 5.0 + 3.0),
		bounceApexHeight = math.max(7.0, 8.5 * safeScale),
	}
end

function BossGymComedyRules.sampleKettlebellProjectile(state: KettlebellState): KettlebellProjectileSample
	local restY = BossGymComedyRules.KETTLEBELL_REST_OFFSET_Y
		* (if isFinite(state.kettlebellScale) and state.kettlebellScale > 0 then state.kettlebellScale else 1)
	local held: KettlebellProjectileSample = {
		phase = if state.projectilePhase == "Cancelled" then "Cancelled" else "Held",
		x = finiteOr(state.kettlebellX, 0),
		y = restY,
		z = finiteOr(state.kettlebellZ, 0),
		progress = 0,
		activeHazard = false,
	}
	if state.trajectory == nil then
		return held
	end
	local trajectory = state.trajectory :: KettlebellTrajectory
	if state.projectilePhase == "Flying" then
		local duration = math.max(trajectory.flightDurationSec, 1e-9)
		local t = math.clamp(finiteOr(state.projectileElapsed, 0) / duration, 0, 1)
		return {
			phase = "Flying",
			x = trajectory.startX + (trajectory.impactX - trajectory.startX) * t,
			y = trajectory.startHeight + ((restY + 1.2) - trajectory.startHeight) * t + 2.0 * math.sin(math.pi * t),
			z = trajectory.startZ + (trajectory.impactZ - trajectory.startZ) * t,
			progress = t,
			activeHazard = true,
		}
	end
	if state.projectilePhase == "Bouncing" then
		local duration = math.max(trajectory.bounceDurationSec, 1e-9)
		local t = math.clamp(finiteOr(state.projectileElapsed, 0) / duration, 0, 1)
		return {
			phase = "Bouncing",
			x = trajectory.impactX + (trajectory.bounceX - trajectory.impactX) * t,
			y = restY + (trajectory.bounceApexHeight - restY) * 4 * t * (1 - t),
			z = trajectory.impactZ + (trajectory.bounceZ - trajectory.impactZ) * t,
			progress = t,
			activeHazard = false,
		}
	end
	if state.projectilePhase == "Landed" then
		return {
			phase = "Landed",
			x = trajectory.bounceX,
			y = restY,
			z = trajectory.bounceZ,
			progress = 1,
			activeHazard = false,
		}
	end
	return held
end

function BossGymComedyRules.isPointHitByKettlebellSweep(
	prevX: number,
	prevZ: number,
	curX: number,
	curZ: number,
	targetX: number,
	targetZ: number,
	hitRadius: number
): boolean
	if
		not isFinite(prevX)
		or not isFinite(prevZ)
		or not isFinite(curX)
		or not isFinite(curZ)
		or not isFinite(targetX)
		or not isFinite(targetZ)
		or not isFinite(hitRadius)
		or hitRadius <= 0
	then
		return false
	end
	local dx = curX - prevX
	local dz = curZ - prevZ
	local lenSq = dx * dx + dz * dz
	local closestX = prevX
	local closestZ = prevZ
	if lenSq > 1e-12 then
		local t = math.clamp(((targetX - prevX) * dx + (targetZ - prevZ) * dz) / lenSq, 0, 1)
		closestX = prevX + dx * t
		closestZ = prevZ + dz * t
	end
	local ox = targetX - closestX
	local oz = targetZ - closestZ
	return ox * ox + oz * oz <= hitRadius * hitRadius
end

function BossGymComedyRules.createKettlebellState(
	instanceId: number,
	placement: KettlebellPlacement,
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	monsterId: number,
	scaledBossMaxHp: number,
	startedAt: number,
	config: ComedyConfig?
): KettlebellState
	local active = resolveActiveConfig(config)
	local faceX = finiteOr(placement.bossFaceX, 0)
	local faceZ = finiteOr(placement.bossFaceZ, 1)
	local aimX, aimZ = normalize2(faceX, faceZ, 0, 1)
	return {
		patternId = "G04",
		instanceId = if isFinite(instanceId) then instanceId else 0,
		subPhase = "KettlebellDrop",
		startedAt = finiteOr(startedAt, 0),
		subPhaseElapsed = 0,
		kettlebellX = finiteOr(placement.kettlebellX, 0),
		kettlebellZ = finiteOr(placement.kettlebellZ, 0),
		kettlebellScale = finiteOr(placement.kettlebellScale, 1),
		standX = finiteOr(placement.standX, 0),
		standZ = finiteOr(placement.standZ, 0),
		bossFaceX = aimX,
		bossFaceZ = aimZ,
		arenaCenterX = finiteOr(arenaCenterX, 0),
		arenaCenterZ = finiteOr(arenaCenterZ, 0),
		arenaRadius = finiteOr(arenaRadius, 75),
		monsterId = if isFinite(monsterId) then monsterId else 0,
		swingIndex = 0,
		totalSwings = active.g04TotalSwings,
		swingElapsed = 0,
		swingSpeedMult = 1,
		aimLocked = false,
		aimDirX = aimX,
		aimDirZ = aimZ,
		trajectory = nil,
		projectilePhase = "Held",
		projectileElapsed = 0,
		counterDamageDealt = 0,
		counterThreshold = BossGymComedyRules.computeKettlebellCounterThreshold(scaledBossMaxHp, active),
		resolved = false,
		grantToppleDownReward = false,
		downDurationSec = 0,
	}
end

function BossGymComedyRules.stepKettlebell(
	state: KettlebellState,
	dt: number,
	bossX: number,
	bossZ: number,
	aimTargetX: number?,
	aimTargetZ: number?,
	config: ComedyConfig?
): (KettlebellState, { G04StepEvent })
	local nextState = copyKettlebell(state)
	local events: { G04StepEvent } = {}
	if nextState.resolved or BossGymComedyRules.isTerminal(nextState) then
		return nextState, events
	end
	if not isFinite(dt) or dt <= 0 then
		return nextState, events
	end

	local active = resolveActiveConfig(config)
	local remaining = dt
	local safeBossX = finiteOr(bossX, nextState.standX)
	local safeBossZ = finiteOr(bossZ, nextState.standZ)
	local clipLength = BossGymComedyRules.KETTLEBELL_SWING_CLIP_LENGTH_SEC
	local releaseSec = BossGymComedyRules.KETTLEBELL_SWING_RELEASE_SEC

	local guard = 0
	while guard < 64 do
		guard += 1
		if nextState.resolved then
			break
		end

		if nextState.subPhase == "KettlebellDrop" then
			local need = active.g04DropSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "RunningToKettlebell"
				nextState.subPhaseElapsed = 0
				table.insert(events, "KettlebellRunStarted")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		elseif nextState.subPhase == "RunningToKettlebell" then
			local arrived = dist(safeBossX, safeBossZ, nextState.standX, nextState.standZ)
				<= BossGymComedyRules.KETTLEBELL_ARRIVAL_TOLERANCE_STUDS
			if arrived then
				enterKettlebellSwinging(nextState, events)
			else
				local need = active.g04RunTimeoutSec - nextState.subPhaseElapsed
				if remaining + BEAT_EPS >= need then
					remaining = math.max(0, remaining - math.max(0, need))
					enterKettlebellSwinging(nextState, events)
				else
					nextState.subPhaseElapsed += remaining
					remaining = 0
					break
				end
			end
		elseif nextState.subPhase == "Swinging" then
			updateKettlebellAim(nextState, safeBossX, safeBossZ, aimTargetX, aimTargetZ)
			local speed = math.max(nextState.swingSpeedMult, 1e-6)
			if nextState.swingIndex >= nextState.totalSwings then
				if nextState.aimLocked ~= true or nextState.trajectory == nil then
					lockKettlebellAim(nextState, safeBossX, safeBossZ, active, events)
				end
				local needClip = releaseSec - nextState.swingElapsed
				local needReal = math.max(0, needClip) / speed
				if remaining + BEAT_EPS >= needReal then
					remaining = math.max(0, remaining - needReal)
					nextState.swingElapsed = releaseSec
					nextState.subPhaseElapsed += needReal
					lockKettlebellAim(nextState, safeBossX, safeBossZ, active, nil)
					nextState.projectilePhase = "Flying"
					nextState.projectileElapsed = 0
					nextState.subPhase = "SlipRecoil"
					nextState.subPhaseElapsed = 0
					table.insert(events, "KettlebellSlipLaunched")
				else
					nextState.swingElapsed += remaining * speed
					nextState.subPhaseElapsed += remaining
					remaining = 0
					break
				end
			else
				local needClip = clipLength - nextState.swingElapsed
				local needReal = math.max(0, needClip) / speed
				if remaining + BEAT_EPS >= needReal then
					remaining = math.max(0, remaining - needReal)
					nextState.subPhaseElapsed += needReal
					nextState.swingIndex += 1
					nextState.swingElapsed = 0
					nextState.swingSpeedMult =
						BossGymComedyRules.computeKettlebellSwingSpeed(nextState.swingIndex, nextState.totalSwings)
					table.insert(events, "KettlebellSwingStarted")
					if nextState.swingIndex >= nextState.totalSwings and nextState.aimLocked ~= true then
						lockKettlebellAim(nextState, safeBossX, safeBossZ, active, events)
					end
				else
					nextState.swingElapsed += remaining * speed
					nextState.subPhaseElapsed += remaining
					remaining = 0
					break
				end
			end
		elseif nextState.subPhase == "SlipRecoil" then
			local need = active.g04SlipRecoilSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				local step = math.max(0, need)
				advanceKettlebellProjectile(nextState, step, events)
				remaining = math.max(0, remaining - step)
				nextState.subPhase = "OffBalance"
				nextState.subPhaseElapsed = 0
				table.insert(events, "KettlebellOffBalanceStarted")
			else
				advanceKettlebellProjectile(nextState, remaining, events)
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		elseif nextState.subPhase == "OffBalance" then
			local need = active.g04OffBalanceSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				local step = math.max(0, need)
				advanceKettlebellProjectile(nextState, step, events)
				remaining = math.max(0, remaining - step)
				nextState.subPhase = "Resolved_Recovered"
				nextState.resolved = true
				nextState.grantToppleDownReward = false
				nextState.downDurationSec = 0
				table.insert(events, "KettlebellRecovered")
			else
				advanceKettlebellProjectile(nextState, remaining, events)
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		elseif nextState.subPhase == "ToppleFall" then
			local need = active.g04ToppleFallSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "Resolved_Toppled"
				nextState.subPhaseElapsed = active.g04ToppleFallSec
				nextState.resolved = true
				nextState.grantToppleDownReward = true
				nextState.downDurationSec = active.g04ToppleDownSec
				table.insert(events, "KettlebellToppleKnockdown")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		else
			break
		end

		if remaining <= BEAT_EPS then
			break
		end
	end

	return nextState, events
end

function BossGymComedyRules.applyKettlebellCounterDamage(
	state: KettlebellState,
	validDamage: number,
	_config: ComedyConfig?
): (KettlebellState, boolean, number)
	local nextState = copyKettlebell(state)
	if nextState.resolved then
		return nextState, false, 0
	end
	if nextState.subPhase ~= "SlipRecoil" and nextState.subPhase ~= "OffBalance" then
		return nextState, false, 0
	end
	if not isFinite(validDamage) or validDamage <= 0 then
		return nextState, false, 0
	end
	nextState.counterDamageDealt = math.min(nextState.counterThreshold, nextState.counterDamageDealt + validDamage)
	if nextState.counterDamageDealt >= nextState.counterThreshold then
		nextState.subPhase = "ToppleFall"
		nextState.subPhaseElapsed = 0
		if nextState.projectilePhase == "Flying" or nextState.projectilePhase == "Bouncing" then
			nextState.projectilePhase = "Cancelled"
		end
		return nextState, true, validDamage
	end
	return nextState, false, validDamage
end

function BossGymComedyRules.onKettlebellBossTailBroken(state: KettlebellState): (KettlebellState, boolean)
	local nextState = copyKettlebell(state)
	if nextState.resolved then
		return nextState, false
	end
	nextState.subPhase = "Cancelled_TailBroken"
	nextState.resolved = true
	nextState.projectilePhase = "Cancelled"
	nextState.grantToppleDownReward = false
	nextState.downDurationSec = 0
	return nextState, true
end

function BossGymComedyRules.cancelKettlebell(state: KettlebellState): KettlebellState
	local nextState = copyKettlebell(state)
	if nextState.resolved then
		return nextState
	end
	nextState.subPhase = "Cancelled_Aborted"
	nextState.resolved = true
	nextState.projectilePhase = "Cancelled"
	nextState.grantToppleDownReward = false
	nextState.downDurationSec = 0
	return nextState
end

local function rotateYaw(x: number, z: number, yawDeg: number): (number, number)
	local radians = math.rad(finiteOr(yawDeg, 0))
	local cosine = math.cos(radians)
	local sine = math.sin(radians)
	return normalize2(x * cosine + z * sine, -x * sine + z * cosine, x, z)
end

local function treadmillPointBlocked(
	x: number,
	z: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?
): boolean
	if type(doorways) == "table" then
		for _, doorway in doorways do
			if isFinite(doorway.x) and isFinite(doorway.z) then
				if dist(x, z, doorway.x, doorway.z) < doorwayClearance(doorway) then
					return true
				end
			end
		end
	end
	if type(forbiddenCircles) == "table" then
		for _, circle in forbiddenCircles do
			if isFinite(circle.x) and isFinite(circle.z) then
				local radius = 0
				if isFinite(circle.radius) then
					radius = math.max(0, circle.radius)
				end
				if dist(x, z, circle.x, circle.z) < radius + FORBIDDEN_PAD_STUDS then
					return true
				end
			end
		end
	end
	return false
end

local function treadmillCandidateBlocked(
	placement: TreadmillPlacement,
	rearLipDist: number,
	arenaRadius: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?
): boolean
	if rearLipDist >= arenaRadius - TREADMILL_REAR_LANE_CLEARANCE then
		return true
	end
	return treadmillPointBlocked(placement.treadmillX, placement.treadmillZ, doorways, forbiddenCircles)
		or treadmillPointBlocked(placement.bossDeckX, placement.bossDeckZ, doorways, forbiddenCircles)
		or treadmillPointBlocked(placement.consoleX, placement.consoleZ, doorways, forbiddenCircles)
		or treadmillPointBlocked(placement.reboundX, placement.reboundZ, doorways, forbiddenCircles)
end

local function treadmillMinClearance(
	placement: TreadmillPlacement,
	rearLipDist: number,
	arenaRadius: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?
): number
	local minClearance = (arenaRadius - TREADMILL_REAR_LANE_CLEARANCE) - rearLipDist
	local points = {
		{ placement.treadmillX, placement.treadmillZ },
		{ placement.bossDeckX, placement.bossDeckZ },
		{ placement.consoleX, placement.consoleZ },
		{ placement.reboundX, placement.reboundZ },
	}
	if type(doorways) == "table" then
		for _, doorway in doorways do
			if isFinite(doorway.x) and isFinite(doorway.z) then
				local required = doorwayClearance(doorway)
				for _, point in points do
					local gap = dist(point[1], point[2], doorway.x, doorway.z) - required
					if gap < minClearance then
						minClearance = gap
					end
				end
			end
		end
	end
	if type(forbiddenCircles) == "table" then
		for _, circle in forbiddenCircles do
			if isFinite(circle.x) and isFinite(circle.z) then
				local radius = 0
				if isFinite(circle.radius) then
					radius = math.max(0, circle.radius)
				end
				local required = radius + FORBIDDEN_PAD_STUDS
				for _, point in points do
					local gap = dist(point[1], point[2], circle.x, circle.z) - required
					if gap < minClearance then
						minClearance = gap
					end
				end
			end
		end
	end
	return minClearance
end

local function enterRunningOnBelt(state: TreadmillState, events: { G06StepEvent })
	state.subPhase = "RunningOnBelt"
	state.subPhaseElapsed = 0
	state.speedTier = 1
	state.speedValue = BossGymComedyRules.TREADMILL_SPEED_VALUES[1]
	state.buttonCooldownRemaining = 0
	table.insert(events, "TreadmillMounted")
end

function BossGymComedyRules.computeTreadmillScale(bossScale: number?, monsterId: number?): number
	if isFinite(bossScale) and (bossScale :: number) > 0 then
		return math.clamp(math.round(((bossScale :: number) * 2) * 100) / 100, 1.0, 4.0)
	end
	if monsterId == PILOT_B13 then
		return 2.60
	end
	if monsterId == PILOT_B15 then
		return 1.70
	end
	return 2.00
end

function BossGymComedyRules.computeTreadmillBeltTopY(treadmillScale: number): number
	local safeScale = if isFinite(treadmillScale) and treadmillScale > 0 then treadmillScale else 2.0
	return BossGymComedyRules.TREADMILL_BELT_TOP_Y * safeScale
end

function BossGymComedyRules.getTreadmillContactTrims(monsterId: number?): TreadmillContactTrims
	if monsterId == PILOT_B13 then
		return { walk = 0.45, chase = 0.11, sprint = 0.46 }
	end
	if monsterId == PILOT_B15 then
		return { walk = 0.26, chase = 0.10, sprint = 0.25 }
	end
	return { walk = 0.35, chase = 0.10, sprint = 0.35 }
end

function BossGymComedyRules.getTreadmillReboundProfile(monsterId: number?): TreadmillReboundProfile
	if monsterId == PILOT_B13 then
		return { wallInsetStuds = 14.0, lateralOffsetStuds = -3.0, yawOffsetDeg = 101.0 }
	end
	if monsterId == PILOT_B15 then
		return { wallInsetStuds = 12.0, lateralOffsetStuds = 0.0, yawOffsetDeg = 90.0 }
	end
	return { wallInsetStuds = 13.0, lateralOffsetStuds = 0.0, yawOffsetDeg = 95.0 }
end

function BossGymComedyRules.getTreadmillSpeedTierInfo(tier: number): TreadmillSpeedTierInfo
	local clamped = math.clamp(math.floor(finiteOr(tier, 1)), 1, 5)
	if clamped == 1 then
		return {
			tier = 1,
			speedLabel = 10,
			clipName = BossGymComedyRules.TREADMILL_WALK_CLIP_NAME,
			animSpeed = 1.05,
			trimKind = "walk",
		}
	end
	if clamped == 2 then
		return {
			tier = 2,
			speedLabel = 20,
			clipName = BossGymComedyRules.TREADMILL_CHASE_CLIP_NAME,
			animSpeed = 1.15,
			trimKind = "chase",
		}
	end
	if clamped == 3 then
		return {
			tier = 3,
			speedLabel = 40,
			clipName = BossGymComedyRules.TREADMILL_SPRINT_CLIP_NAME,
			animSpeed = 1.35,
			trimKind = "sprint",
		}
	end
	if clamped == 4 then
		return {
			tier = 4,
			speedLabel = 80,
			clipName = BossGymComedyRules.TREADMILL_SPRINT_CLIP_NAME,
			animSpeed = 1.80,
			trimKind = "sprint",
		}
	end
	return {
		tier = 5,
		speedLabel = 999,
		clipName = BossGymComedyRules.TREADMILL_SPRINT_CLIP_NAME,
		animSpeed = 2.20,
		trimKind = "sprint",
	}
end

function BossGymComedyRules.resolveTreadmillPlacement(ctx: TreadmillPlacementContext): TreadmillPlacement?
	if type(ctx) ~= "table" then
		return nil
	end
	if
		not isFinite(ctx.arenaCenterX)
		or not isFinite(ctx.arenaCenterZ)
		or not isFinite(ctx.arenaRadius)
		or not isFinite(ctx.bossX)
		or not isFinite(ctx.bossZ)
		or ctx.arenaRadius <= 0
	then
		return nil
	end

	local arenaRadius = ctx.arenaRadius
	local treadmillDist = arenaRadius * BossGymComedyRules.TREADMILL_DIST_RATIO
	local treadmillScale = BossGymComedyRules.computeTreadmillScale(ctx.bossScale, ctx.monsterId)
	local beltTopY = BossGymComedyRules.computeTreadmillBeltTopY(treadmillScale)
	local reboundProfile = BossGymComedyRules.getTreadmillReboundProfile(ctx.monsterId)
	local baseAngle = finiteOr(ctx.baseAngleRad, 0)
	local doorways = ctx.doorways
	local forbiddenCircles = ctx.forbiddenCircles
	local deckOffset = BossGymComedyRules.TREADMILL_BOSS_DECK_OFFSET_Z * treadmillScale
	local consoleOffset = math.abs(BossGymComedyRules.TREADMILL_CONSOLE_HITBOX_OFFSET_Z) * treadmillScale
	local rearLipDist = treadmillDist + BossGymComedyRules.TREADMILL_REAR_LIP_OFFSET_Z * treadmillScale

	type Candidate = {
		index: number,
		placement: TreadmillPlacement,
		bossDeckDist: number,
		minClearance: number,
	}

	local valid: { Candidate } = {}
	for i = 0, ANGLE_SAMPLES - 1 do
		local angle = baseAngle + i * (TWO_PI / ANGLE_SAMPLES)
		local rearX = math.cos(angle)
		local rearZ = math.sin(angle)
		local faceX = -rearX
		local faceZ = -rearZ
		local rightX = -faceZ
		local rightZ = faceX
		local treadmillX = ctx.arenaCenterX + rearX * treadmillDist
		local treadmillZ = ctx.arenaCenterZ + rearZ * treadmillDist
		local wallImpactRadius =
			math.max(rearLipDist + TREADMILL_WALL_IMPACT_PAD, arenaRadius - TREADMILL_WALL_IMPACT_INSET)
		local reboundMin = rearLipDist + TREADMILL_REBOUND_LIP_PAD
		local reboundMax = arenaRadius - TREADMILL_REBOUND_WALL_INSET
		local reboundRadius = arenaRadius - reboundProfile.wallInsetStuds
		if reboundMin <= reboundMax then
			reboundRadius = math.clamp(reboundRadius, reboundMin, reboundMax)
		end
		local reboundFaceX, reboundFaceZ = rotateYaw(faceX, faceZ, reboundProfile.yawOffsetDeg)
		local placement: TreadmillPlacement = {
			treadmillX = treadmillX,
			treadmillZ = treadmillZ,
			treadmillScale = treadmillScale,
			beltTopY = beltTopY,
			bossDeckX = treadmillX + rearX * deckOffset,
			bossDeckZ = treadmillZ + rearZ * deckOffset,
			consoleX = treadmillX + faceX * consoleOffset,
			consoleZ = treadmillZ + faceZ * consoleOffset,
			faceX = faceX,
			faceZ = faceZ,
			rearX = rearX,
			rearZ = rearZ,
			wallImpactX = ctx.arenaCenterX + rearX * wallImpactRadius,
			wallImpactZ = ctx.arenaCenterZ + rearZ * wallImpactRadius,
			reboundX = ctx.arenaCenterX + rearX * reboundRadius + rightX * reboundProfile.lateralOffsetStuds,
			reboundZ = ctx.arenaCenterZ + rearZ * reboundRadius + rightZ * reboundProfile.lateralOffsetStuds,
			reboundFaceX = reboundFaceX,
			reboundFaceZ = reboundFaceZ,
			reboundYawOffsetDeg = reboundProfile.yawOffsetDeg,
		}
		if treadmillCandidateBlocked(placement, rearLipDist, arenaRadius, doorways, forbiddenCircles) then
			continue
		end
		table.insert(valid, {
			index = i,
			placement = placement,
			bossDeckDist = dist(ctx.bossX, ctx.bossZ, placement.bossDeckX, placement.bossDeckZ),
			minClearance = treadmillMinClearance(placement, rearLipDist, arenaRadius, doorways, forbiddenCircles),
		})
	end

	if #valid == 0 then
		return nil
	end

	local preferred: { Candidate } = {}
	for _, candidate in valid do
		if
			candidate.bossDeckDist >= TREADMILL_PREFERRED_DIST_MIN
			and candidate.bossDeckDist <= TREADMILL_PREFERRED_DIST_MAX
		then
			table.insert(preferred, candidate)
		end
	end

	local chosen: Candidate? = nil
	if #preferred > 0 then
		for _, candidate in preferred do
			local replace = chosen == nil
			if chosen ~= nil then
				local bestDelta = math.abs(chosen.bossDeckDist - TREADMILL_PREFERRED_DIST_TARGET)
				local candDelta = math.abs(candidate.bossDeckDist - TREADMILL_PREFERRED_DIST_TARGET)
				replace = candDelta < bestDelta - 1e-9
					or (math.abs(candDelta - bestDelta) <= 1e-9 and candidate.index < chosen.index)
			end
			if replace then
				chosen = candidate
			end
		end
	else
		for _, candidate in valid do
			local replace = chosen == nil
			if chosen ~= nil then
				replace = candidate.minClearance > chosen.minClearance + 1e-9
					or (
						math.abs(candidate.minClearance - chosen.minClearance) <= 1e-9
						and candidate.index < chosen.index
					)
			end
			if replace then
				chosen = candidate
			end
		end
	end

	if chosen == nil then
		return nil
	end
	return chosen.placement
end

function BossGymComedyRules.sampleTreadmillLaunch(state: TreadmillState): TreadmillFlightSample
	if type(state) ~= "table" then
		return { x = 0, y = 0, z = 0, progress = 0, inFlight = false }
	end
	if state.subPhase == "LaunchingBackward" then
		local duration = math.max(0.1, finiteOr(state.launchDurationSec, DEFAULT_CONFIG.g06LaunchDurationSec))
		local t = math.clamp(finiteOr(state.subPhaseElapsed, 0) / duration, 0, 1)
		local startX = finiteOr(state.launchStartX, state.bossDeckX)
		local startZ = finiteOr(state.launchStartZ, state.bossDeckZ)
		local impactX = finiteOr(state.wallImpactX, startX)
		local impactZ = finiteOr(state.wallImpactZ, startZ)
		local reboundX = finiteOr(state.reboundX, impactX)
		local reboundZ = finiteOr(state.reboundZ, impactZ)
		local x: number
		local z: number
		if t <= TREADMILL_LAUNCH_WALL_SPLIT then
			local u = t / TREADMILL_LAUNCH_WALL_SPLIT
			x = startX + (impactX - startX) * u
			z = startZ + (impactZ - startZ) * u
		else
			local u = (t - TREADMILL_LAUNCH_WALL_SPLIT) / (1 - TREADMILL_LAUNCH_WALL_SPLIT)
			x = impactX + (reboundX - impactX) * u
			z = impactZ + (reboundZ - impactZ) * u
		end
		local beltTopY = finiteOr(state.beltTopY, 0)
		local apex = finiteOr(state.launchApexHeight, DEFAULT_CONFIG.g06LaunchApexHeight)
		local y = beltTopY * (1 - t) + apex * 4 * t * (1 - t)
		return { x = x, y = y, z = z, progress = t, inFlight = true }
	end
	if state.subPhase == "WallCrashFall" or state.subPhase == "Resolved_WallCrashed" then
		return {
			x = finiteOr(state.reboundX, 0),
			y = 0,
			z = finiteOr(state.reboundZ, 0),
			progress = 1,
			inFlight = false,
		}
	end
	return {
		x = finiteOr(state.bossDeckX, 0),
		y = finiteOr(state.beltTopY, 0),
		z = finiteOr(state.bossDeckZ, 0),
		progress = 0,
		inFlight = false,
	}
end

function BossGymComedyRules.createTreadmillState(
	instanceId: number,
	placement: TreadmillPlacement,
	monsterId: number,
	startedAt: number,
	config: ComedyConfig?
): TreadmillState
	local active = resolveActiveConfig(config)
	local faceX, faceZ = normalize2(finiteOr(placement.faceX, 0), finiteOr(placement.faceZ, -1), 0, -1)
	local rearX, rearZ =
		normalize2(finiteOr(placement.rearX, -faceX), finiteOr(placement.rearZ, -faceZ), -faceX, -faceZ)
	local reboundFaceX, reboundFaceZ =
		normalize2(finiteOr(placement.reboundFaceX, faceX), finiteOr(placement.reboundFaceZ, faceZ), faceX, faceZ)
	local bossDeckX = finiteOr(placement.bossDeckX, 0)
	local bossDeckZ = finiteOr(placement.bossDeckZ, 0)
	return {
		patternId = "G06",
		instanceId = if isFinite(instanceId) then instanceId else 0,
		subPhase = "TreadmillDrop",
		startedAt = finiteOr(startedAt, 0),
		subPhaseElapsed = 0,
		treadmillX = finiteOr(placement.treadmillX, 0),
		treadmillZ = finiteOr(placement.treadmillZ, 0),
		treadmillScale = finiteOr(placement.treadmillScale, 2),
		beltTopY = finiteOr(placement.beltTopY, BossGymComedyRules.computeTreadmillBeltTopY(2)),
		bossDeckX = bossDeckX,
		bossDeckZ = bossDeckZ,
		consoleX = finiteOr(placement.consoleX, 0),
		consoleZ = finiteOr(placement.consoleZ, 0),
		faceX = faceX,
		faceZ = faceZ,
		rearX = rearX,
		rearZ = rearZ,
		wallImpactX = finiteOr(placement.wallImpactX, 0),
		wallImpactZ = finiteOr(placement.wallImpactZ, 0),
		reboundX = finiteOr(placement.reboundX, 0),
		reboundZ = finiteOr(placement.reboundZ, 0),
		reboundFaceX = reboundFaceX,
		reboundFaceZ = reboundFaceZ,
		reboundYawOffsetDeg = finiteOr(placement.reboundYawOffsetDeg, 0),
		monsterId = if isFinite(monsterId) then monsterId else 0,
		speedTier = 1,
		speedValue = BossGymComedyRules.TREADMILL_SPEED_VALUES[1],
		buttonHitCount = 0,
		buttonCooldownRemaining = 0,
		launchStartX = bossDeckX,
		launchStartZ = bossDeckZ,
		launchDurationSec = active.g06LaunchDurationSec,
		launchApexHeight = active.g06LaunchApexHeight,
		despawnTreadmillOnLaunch = true,
		resolved = false,
		grantWallCrashDownReward = false,
		downDurationSec = 0,
	}
end

function BossGymComedyRules.stepTreadmill(
	state: TreadmillState,
	dt: number,
	bossX: number,
	bossZ: number,
	config: ComedyConfig?
): (TreadmillState, { G06StepEvent })
	local nextState = copyTreadmill(state)
	local events: { G06StepEvent } = {}
	if nextState.resolved or BossGymComedyRules.isTerminal(nextState) then
		return nextState, events
	end
	if not isFinite(dt) or dt <= 0 then
		return nextState, events
	end

	local active = resolveActiveConfig(config)
	nextState.buttonCooldownRemaining = math.max(0, finiteOr(nextState.buttonCooldownRemaining, 0) - dt)
	local remaining = dt
	local safeBossX = finiteOr(bossX, nextState.bossDeckX)
	local safeBossZ = finiteOr(bossZ, nextState.bossDeckZ)

	local guard = 0
	while guard < 64 do
		guard += 1
		if nextState.resolved then
			break
		end

		if nextState.subPhase == "TreadmillDrop" then
			local need = active.g06DropSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "RunningToTreadmill"
				nextState.subPhaseElapsed = 0
				table.insert(events, "TreadmillRunStarted")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		elseif nextState.subPhase == "RunningToTreadmill" then
			local arrived = dist(safeBossX, safeBossZ, nextState.bossDeckX, nextState.bossDeckZ)
				<= BossGymComedyRules.TREADMILL_ARRIVAL_TOLERANCE_STUDS
			if arrived then
				enterRunningOnBelt(nextState, events)
			else
				local need = active.g06RunTimeoutSec - nextState.subPhaseElapsed
				if remaining + BEAT_EPS >= need then
					remaining = math.max(0, remaining - math.max(0, need))
					enterRunningOnBelt(nextState, events)
				else
					nextState.subPhaseElapsed += remaining
					remaining = 0
					break
				end
			end
		elseif nextState.subPhase == "RunningOnBelt" then
			local need = active.g06RunDurationSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "Resolved_Finished"
				nextState.subPhaseElapsed = active.g06RunDurationSec
				nextState.resolved = true
				nextState.grantWallCrashDownReward = false
				nextState.downDurationSec = 0
				table.insert(events, "TreadmillFinished")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		elseif nextState.subPhase == "OverdriveSpin" then
			local need = active.g06OverdriveWindupSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "LaunchingBackward"
				nextState.subPhaseElapsed = 0
				nextState.launchStartX = nextState.bossDeckX
				nextState.launchStartZ = nextState.bossDeckZ
				table.insert(events, "TreadmillLaunched")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		elseif nextState.subPhase == "LaunchingBackward" then
			local need = nextState.launchDurationSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "WallCrashFall"
				nextState.subPhaseElapsed = 0
				table.insert(events, "TreadmillWallImpact")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		elseif nextState.subPhase == "WallCrashFall" then
			local need = active.g06WallCrashFallSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "Resolved_WallCrashed"
				nextState.subPhaseElapsed = active.g06WallCrashFallSec
				nextState.resolved = true
				nextState.grantWallCrashDownReward = true
				nextState.downDurationSec = active.g06WallCrashDownSec
				table.insert(events, "TreadmillCrashKnockdown")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		else
			break
		end

		if remaining <= BEAT_EPS then
			break
		end
	end

	return nextState, events
end

function BossGymComedyRules.hitTreadmillSpeedButton(
	state: TreadmillState,
	config: ComedyConfig?
): (TreadmillState, boolean, boolean)
	local nextState = copyTreadmill(state)
	if nextState.resolved or nextState.subPhase ~= "RunningOnBelt" then
		return nextState, false, false
	end
	if nextState.speedTier >= 5 or finiteOr(nextState.buttonCooldownRemaining, 0) > 0 then
		return nextState, false, false
	end
	local active = resolveActiveConfig(config)
	nextState.speedTier += 1
	nextState.buttonHitCount += 1
	local tierInfo = BossGymComedyRules.getTreadmillSpeedTierInfo(nextState.speedTier)
	nextState.speedValue = tierInfo.speedLabel
	nextState.buttonCooldownRemaining = active.g06ButtonCooldownSec
	if nextState.speedTier >= 5 then
		nextState.subPhase = "OverdriveSpin"
		nextState.subPhaseElapsed = 0
		return nextState, true, true
	end
	return nextState, true, false
end

function BossGymComedyRules.onTreadmillBossTailBroken(state: TreadmillState): (TreadmillState, boolean)
	local nextState = copyTreadmill(state)
	if nextState.resolved then
		return nextState, false
	end
	nextState.subPhase = "Cancelled_TailBroken"
	nextState.resolved = true
	nextState.grantWallCrashDownReward = false
	nextState.downDurationSec = 0
	return nextState, true
end

function BossGymComedyRules.cancelTreadmill(state: TreadmillState): TreadmillState
	local nextState = copyTreadmill(state)
	if nextState.resolved then
		return nextState
	end
	nextState.subPhase = "Cancelled_Aborted"
	nextState.resolved = true
	nextState.grantWallCrashDownReward = false
	nextState.downDurationSec = 0
	return nextState
end

function BossGymComedyRules.computePushUpMatScale(bossScale: number?, monsterId: number?): number
	if isFinite(bossScale) and (bossScale :: number) > 0 then
		return math.clamp(math.round(((bossScale :: number) * 2) * 100) / 100, 1.0, 4.0)
	end
	if monsterId == PILOT_B13 then
		return 2.60
	end
	if monsterId == PILOT_B15 then
		return 1.70
	end
	return 2.00
end

function BossGymComedyRules.computePushUpMatTopY(matScale: number): number
	local safeScale = if isFinite(matScale) and matScale > 0 then matScale else 2.0
	return BossGymComedyRules.PUSHUP_MAT_TOP_Y * safeScale
end

function BossGymComedyRules.getPushUpDownwardTrim(monsterId: number?): number
	if monsterId == PILOT_B13 then
		return 1.55
	end
	if monsterId == PILOT_B15 then
		return 1.04
	end
	return 1.30
end

function BossGymComedyRules.getPushUpPitchProfile(monsterId: number?): PushUpPitchProfile
	if monsterId == PILOT_B13 then
		return { spineBaseY = -7.80536, spineSpan = 6.2721, dipPitchDeg = 2.8, extendPitchDeg = -1.2 }
	end
	if monsterId == PILOT_B15 then
		return { spineBaseY = -5.1873, spineSpan = 3.882, dipPitchDeg = 2.3, extendPitchDeg = -1.2 }
	end
	return { spineBaseY = -6.5, spineSpan = 5.0, dipPitchDeg = 2.5, extendPitchDeg = -1.2 }
end

function BossGymComedyRules.computePushUpPitchDeg(monsterId: number?, spineLocalY: number): (number, number)
	local profile = BossGymComedyRules.getPushUpPitchProfile(monsterId)
	local span = if profile.spineSpan > 1e-9 then profile.spineSpan else 1
	local u = math.clamp((finiteOr(spineLocalY, profile.spineBaseY) - profile.spineBaseY) / span, 0, 1)
	local pitchDeg = profile.dipPitchDeg * (1 - u) + profile.extendPitchDeg * u
	return pitchDeg, u
end

function BossGymComedyRules.getPushUpBackPlateProfile(monsterId: number?, bossScale: number?): PushUpBackPlateProfile
	local safeBossScale = 1.0
	if isFinite(bossScale) and (bossScale :: number) > 0 then
		safeBossScale = bossScale :: number
	elseif monsterId == PILOT_B13 then
		safeBossScale = 1.30
	elseif monsterId == PILOT_B15 then
		safeBossScale = 0.85
	end
	local backHeightFactor = 3.10
	if monsterId == PILOT_B13 then
		backHeightFactor = 3.32
	elseif monsterId == PILOT_B15 then
		backHeightFactor = 2.91
	end
	return {
		plateScale = 2.22 * safeBossScale,
		stackSpacingStuds = 1.045 * safeBossScale,
		backHeightFactor = backHeightFactor,
		backHeightDropU = 0.30,
		backOffsetZFactor = 0.80,
		backTiltDeg = 16.0,
	}
end

function BossGymComedyRules.getPushUpRepSpeedMult(repIndex: number): number
	local idx = math.clamp(math.floor(finiteOr(repIndex, 1)), 1, #BossGymComedyRules.PUSHUP_REP_SPEED_MULTS)
	return BossGymComedyRules.PUSHUP_REP_SPEED_MULTS[idx]
end

function BossGymComedyRules.getPushUpWavePattern(repIndex: number): PushUpWavePattern
	local idx = math.max(1, math.floor(finiteOr(repIndex, 1)))
	if idx % 2 == 0 then
		return "Cross"
	end
	return "Plus"
end

function BossGymComedyRules.computePushUpBackLoadThreshold(referencePartyDps: number, config: ComedyConfig?): number
	local active = resolveActiveConfig(config)
	return math.max(1, finitePositive(referencePartyDps, 1) * active.g05CrushDpsSec)
end

local function pushUpDoorwayClearance(doorway: ArenaDoorwaySample): number
	local width = DEFAULT_DOORWAY_WIDTH
	if isFinite(doorway.widthStuds) and (doorway.widthStuds :: number) > 0 then
		width = doorway.widthStuds :: number
	end
	return width * 0.5 + PUSHUP_DOORWAY_PAD_STUDS
end

local function pushUpCandidateBlocked(
	matX: number,
	matZ: number,
	matDist: number,
	matScale: number,
	arenaRadius: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?
): boolean
	if matDist + PUSHUP_MAT_HALF_EXTENT * matScale > arenaRadius - PUSHUP_WALL_CLEARANCE_STUDS then
		return true
	end
	if type(doorways) == "table" then
		for _, doorway in doorways do
			if isFinite(doorway.x) and isFinite(doorway.z) then
				if dist(matX, matZ, doorway.x, doorway.z) < pushUpDoorwayClearance(doorway) then
					return true
				end
			end
		end
	end
	if type(forbiddenCircles) == "table" then
		for _, circle in forbiddenCircles do
			if isFinite(circle.x) and isFinite(circle.z) then
				local radius = 0
				if isFinite(circle.radius) then
					radius = math.max(0, circle.radius)
				end
				if dist(matX, matZ, circle.x, circle.z) < radius + PUSHUP_FORBIDDEN_PAD_STUDS then
					return true
				end
			end
		end
	end
	return false
end

local function pushUpMinClearance(
	matX: number,
	matZ: number,
	matDist: number,
	matScale: number,
	arenaRadius: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?
): number
	local minClearance = (arenaRadius - PUSHUP_WALL_CLEARANCE_STUDS) - (matDist + PUSHUP_MAT_HALF_EXTENT * matScale)
	if type(doorways) == "table" then
		for _, doorway in doorways do
			if isFinite(doorway.x) and isFinite(doorway.z) then
				local gap = dist(matX, matZ, doorway.x, doorway.z) - pushUpDoorwayClearance(doorway)
				if gap < minClearance then
					minClearance = gap
				end
			end
		end
	end
	if type(forbiddenCircles) == "table" then
		for _, circle in forbiddenCircles do
			if isFinite(circle.x) and isFinite(circle.z) then
				local radius = 0
				if isFinite(circle.radius) then
					radius = math.max(0, circle.radius)
				end
				local gap = dist(matX, matZ, circle.x, circle.z) - (radius + PUSHUP_FORBIDDEN_PAD_STUDS)
				if gap < minClearance then
					minClearance = gap
				end
			end
		end
	end
	return minClearance
end

function BossGymComedyRules.resolvePushUpPlacement(ctx: PushUpPlacementContext): PushUpPlacement?
	if type(ctx) ~= "table" then
		return nil
	end
	if
		not isFinite(ctx.arenaCenterX)
		or not isFinite(ctx.arenaCenterZ)
		or not isFinite(ctx.arenaRadius)
		or not isFinite(ctx.bossX)
		or not isFinite(ctx.bossZ)
		or ctx.arenaRadius <= 0
	then
		return nil
	end

	local arenaRadius = ctx.arenaRadius
	local matDist = arenaRadius * BossGymComedyRules.PUSHUP_MAT_DIST_RATIO
	local matScale = BossGymComedyRules.computePushUpMatScale(ctx.bossScale, ctx.monsterId)
	local matTopY = BossGymComedyRules.computePushUpMatTopY(matScale)
	local baseAngle = finiteOr(ctx.baseAngleRad, 0)
	local doorways = ctx.doorways
	local forbiddenCircles = ctx.forbiddenCircles

	type Candidate = {
		index: number,
		placement: PushUpPlacement,
		bossMatDist: number,
		minClearance: number,
	}

	local valid: { Candidate } = {}
	for i = 0, ANGLE_SAMPLES - 1 do
		local angle = baseAngle + i * (TWO_PI / ANGLE_SAMPLES)
		local rearX = math.cos(angle)
		local rearZ = math.sin(angle)
		local faceX = -rearX
		local faceZ = -rearZ
		local matX = ctx.arenaCenterX + rearX * matDist
		local matZ = ctx.arenaCenterZ + rearZ * matDist
		if pushUpCandidateBlocked(matX, matZ, matDist, matScale, arenaRadius, doorways, forbiddenCircles) then
			continue
		end
		table.insert(valid, {
			index = i,
			placement = {
				matX = matX,
				matZ = matZ,
				matScale = matScale,
				matTopY = matTopY,
				faceX = faceX,
				faceZ = faceZ,
				rearX = rearX,
				rearZ = rearZ,
			},
			bossMatDist = dist(ctx.bossX, ctx.bossZ, matX, matZ),
			minClearance = pushUpMinClearance(matX, matZ, matDist, matScale, arenaRadius, doorways, forbiddenCircles),
		})
	end

	if #valid == 0 then
		return nil
	end

	local preferred: { Candidate } = {}
	for _, candidate in valid do
		if
			candidate.bossMatDist >= PUSHUP_PREFERRED_DIST_MIN
			and candidate.bossMatDist <= PUSHUP_PREFERRED_DIST_MAX
		then
			table.insert(preferred, candidate)
		end
	end

	local chosen: Candidate? = nil
	if #preferred > 0 then
		for _, candidate in preferred do
			local replace = chosen == nil
			if chosen ~= nil then
				local bestDelta = math.abs(chosen.bossMatDist - PUSHUP_PREFERRED_DIST_TARGET)
				local candDelta = math.abs(candidate.bossMatDist - PUSHUP_PREFERRED_DIST_TARGET)
				replace = candDelta < bestDelta - 1e-9
					or (math.abs(candDelta - bestDelta) <= 1e-9 and candidate.index < chosen.index)
			end
			if replace then
				chosen = candidate
			end
		end
	else
		for _, candidate in valid do
			local replace = chosen == nil
			if chosen ~= nil then
				replace = candidate.minClearance > chosen.minClearance + 1e-9
					or (
						math.abs(candidate.minClearance - chosen.minClearance) <= 1e-9
						and candidate.index < chosen.index
					)
			end
			if replace then
				chosen = candidate
			end
		end
	end

	if chosen == nil then
		return nil
	end
	return chosen.placement
end

function BossGymComedyRules.evaluatePushUpCrossHit(
	matX: number,
	matZ: number,
	faceX: number,
	faceZ: number,
	wavePattern: PushUpWavePattern,
	laneHalfWidth: number,
	laneLength: number,
	targetX: number,
	targetZ: number
): boolean
	if
		not isFinite(matX)
		or not isFinite(matZ)
		or not isFinite(faceX)
		or not isFinite(faceZ)
		or not isFinite(laneHalfWidth)
		or not isFinite(laneLength)
		or not isFinite(targetX)
		or not isFinite(targetZ)
		or laneHalfWidth <= 0
		or laneLength <= 0
	then
		return false
	end
	local fx, fz = normalize2(faceX, faceZ, 0, -1)
	local rightX = -fz
	local rightZ = fx
	local dx = targetX - matX
	local dz = targetZ - matZ
	local lz = dx * fx + dz * fz
	local lx = dx * rightX + dz * rightZ
	if lx * lx + lz * lz > laneLength * laneLength then
		return false
	end
	if wavePattern == "Plus" then
		return math.abs(lx) <= laneHalfWidth or math.abs(lz) <= laneHalfWidth
	end
	if wavePattern == "Cross" then
		local rx = (lx + lz) * INV_SQRT2
		local rz = (-lx + lz) * INV_SQRT2
		return math.abs(rx) <= laneHalfWidth or math.abs(rz) <= laneHalfWidth
	end
	return false
end

local function beginPushUpRep(state: PushUpState, events: { G05StepEvent }, isFirst: boolean)
	state.subPhase = "PushUpMadness"
	state.subPhaseElapsed = 0
	state.repElapsed = 0
	state.repShockwaveFired = false
	state.repSpeedMult = BossGymComedyRules.getPushUpRepSpeedMult(state.repIndex)
	state.repDurationSec = BossGymComedyRules.PUSHUP_CLIP_LENGTH_SEC / math.max(0.05, state.repSpeedMult)
	state.wavePattern = BossGymComedyRules.getPushUpWavePattern(state.repIndex)
	if isFirst then
		table.insert(events, "PushUpStarted")
	end
	table.insert(events, "PushUpRepStarted")
end

local function enterPushUpMadness(state: PushUpState, events: { G05StepEvent })
	state.repIndex = 1
	beginPushUpRep(state, events, true)
end

function BossGymComedyRules.createPushUpState(
	instanceId: number,
	placement: PushUpPlacement,
	monsterId: number,
	referencePartyDps: number,
	startedAt: number,
	config: ComedyConfig?
): PushUpState
	local active = resolveActiveConfig(config)
	local faceX, faceZ = normalize2(finiteOr(placement.faceX, 0), finiteOr(placement.faceZ, -1), 0, -1)
	local rearX, rearZ =
		normalize2(finiteOr(placement.rearX, -faceX), finiteOr(placement.rearZ, -faceZ), -faceX, -faceZ)
	local matScale = finiteOr(placement.matScale, BossGymComedyRules.computePushUpMatScale(nil, monsterId))
	return {
		patternId = "G05",
		instanceId = if isFinite(instanceId) then instanceId else 0,
		subPhase = "MatDrop",
		startedAt = finiteOr(startedAt, 0),
		subPhaseElapsed = 0,
		matX = finiteOr(placement.matX, 0),
		matZ = finiteOr(placement.matZ, 0),
		matScale = matScale,
		matTopY = finiteOr(placement.matTopY, BossGymComedyRules.computePushUpMatTopY(matScale)),
		faceX = faceX,
		faceZ = faceZ,
		rearX = rearX,
		rearZ = rearZ,
		monsterId = if isFinite(monsterId) then monsterId else 0,
		repIndex = 0,
		totalReps = active.g05TotalReps,
		repElapsed = 0,
		repDurationSec = BossGymComedyRules.PUSHUP_CLIP_LENGTH_SEC,
		repSpeedMult = 1.00,
		wavePattern = "Plus",
		repShockwaveFired = false,
		shockwavesEmitted = 0,
		finisherPulseFired = false,
		backLoadDamage = 0,
		backLoadThreshold = BossGymComedyRules.computePushUpBackLoadThreshold(referencePartyDps, active),
		backPlates = 0,
		laneHalfWidth = active.g05LaneHalfWidth,
		laneLength = active.g05LaneLength,
		shockwaveDamageMult = active.g05ShockwaveDamageMult,
		finisherDamageMult = active.g05FinisherDamageMult,
		resolved = false,
		grantCrushDownReward = false,
		downDurationSec = 0,
	}
end

function BossGymComedyRules.stepPushUp(
	state: PushUpState,
	dt: number,
	bossX: number,
	bossZ: number,
	config: ComedyConfig?
): (PushUpState, { G05StepEvent })
	local nextState = copyPushUp(state)
	local events: { G05StepEvent } = {}
	if nextState.resolved or BossGymComedyRules.isTerminal(nextState) then
		return nextState, events
	end
	if not isFinite(dt) or dt <= 0 then
		return nextState, events
	end

	local active = resolveActiveConfig(config)
	local remaining = dt
	local safeBossX = finiteOr(bossX, nextState.matX)
	local safeBossZ = finiteOr(bossZ, nextState.matZ)

	local guard = 0
	while guard < 64 do
		guard += 1
		if nextState.resolved then
			break
		end

		if nextState.subPhase == "MatDrop" then
			local need = active.g05DropSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "RunningToMat"
				nextState.subPhaseElapsed = 0
				table.insert(events, "PushUpRunStarted")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		elseif nextState.subPhase == "RunningToMat" then
			local arrived = dist(safeBossX, safeBossZ, nextState.matX, nextState.matZ)
				<= BossGymComedyRules.PUSHUP_ARRIVAL_TOLERANCE_STUDS
			if arrived then
				enterPushUpMadness(nextState, events)
			else
				local need = active.g05RunTimeoutSec - nextState.subPhaseElapsed
				if remaining + BEAT_EPS >= need then
					remaining = math.max(0, remaining - math.max(0, need))
					enterPushUpMadness(nextState, events)
				else
					nextState.subPhaseElapsed += remaining
					remaining = 0
					break
				end
			end
		elseif nextState.subPhase == "PushUpMadness" then
			local duration =
				math.max(0.05, finiteOr(nextState.repDurationSec, BossGymComedyRules.PUSHUP_CLIP_LENGTH_SEC))
			if not nextState.repShockwaveFired then
				local impactAt = duration * BossGymComedyRules.PUSHUP_IMPACT_NORMALIZED
				local needImpact = impactAt - nextState.repElapsed
				if remaining + BEAT_EPS >= needImpact then
					local step = math.max(0, needImpact)
					nextState.repElapsed += step
					nextState.subPhaseElapsed += step
					remaining = math.max(0, remaining - step)
					nextState.repShockwaveFired = true
					nextState.shockwavesEmitted += 1
					table.insert(events, "PushUpShockwave")
				else
					nextState.repElapsed += remaining
					nextState.subPhaseElapsed += remaining
					remaining = 0
					break
				end
			end
			local needEnd = duration - nextState.repElapsed
			if remaining + BEAT_EPS >= needEnd then
				local step = math.max(0, needEnd)
				nextState.repElapsed += step
				nextState.subPhaseElapsed += step
				remaining = math.max(0, remaining - step)
				if nextState.repIndex < nextState.totalReps then
					nextState.repIndex += 1
					beginPushUpRep(nextState, events, false)
				else
					nextState.subPhase = "FinisherFlex"
					nextState.subPhaseElapsed = 0
					nextState.finisherPulseFired = false
					table.insert(events, "PushUpFinisherFlex")
				end
			else
				nextState.repElapsed += remaining
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		elseif nextState.subPhase == "CrushCollapse" then
			local need = active.g05CrushCollapseSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "Resolved_Crushed"
				nextState.subPhaseElapsed = active.g05CrushCollapseSec
				nextState.resolved = true
				nextState.grantCrushDownReward = true
				nextState.downDurationSec = active.g05CrushDownSec
				table.insert(events, "PushUpCrushKnockdown")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		elseif nextState.subPhase == "FinisherFlex" then
			if not nextState.finisherPulseFired then
				local needPulse = PUSHUP_FINISHER_PULSE_SEC - nextState.subPhaseElapsed
				if remaining + BEAT_EPS >= needPulse then
					local step = math.max(0, needPulse)
					nextState.subPhaseElapsed += step
					remaining = math.max(0, remaining - step)
					nextState.finisherPulseFired = true
					table.insert(events, "PushUpFinisherPulse")
				else
					nextState.subPhaseElapsed += remaining
					remaining = 0
					break
				end
			end
			local needEnd = active.g05FinisherFlexSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= needEnd then
				local step = math.max(0, needEnd)
				nextState.subPhaseElapsed += step
				remaining = math.max(0, remaining - step)
				nextState.subPhase = "Exhausted"
				nextState.subPhaseElapsed = 0
				table.insert(events, "PushUpExhausted")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		elseif nextState.subPhase == "Exhausted" then
			local need = active.g05ExhaustedSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "Resolved_Completed"
				nextState.subPhaseElapsed = active.g05ExhaustedSec
				nextState.resolved = true
				nextState.grantCrushDownReward = false
				nextState.downDurationSec = 0
				table.insert(events, "PushUpCompleted")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		else
			break
		end

		if remaining <= BEAT_EPS then
			break
		end
	end

	return nextState, events
end

function BossGymComedyRules.applyPushUpBackDamage(
	state: PushUpState,
	damage: number,
	_config: ComedyConfig?
): (PushUpState, boolean, boolean)
	local nextState = copyPushUp(state)
	if nextState.resolved or nextState.subPhase ~= "PushUpMadness" then
		return nextState, false, false
	end
	if not isFinite(damage) or damage <= 0 then
		return nextState, false, false
	end
	local nextDamage = math.min(nextState.backLoadThreshold, nextState.backLoadDamage + damage)
	local ratio = nextDamage / math.max(1e-6, nextState.backLoadThreshold)
	local nextPlates = 0
	if ratio >= 1 - 1e-6 then
		nextPlates = 3
	elseif ratio >= (2 / 3) - 1e-6 then
		nextPlates = 2
	elseif ratio >= (1 / 3) - 1e-6 then
		nextPlates = 1
	end
	local plateIncreased = nextPlates > nextState.backPlates
	nextState.backLoadDamage = nextDamage
	nextState.backPlates = nextPlates
	if nextPlates >= BossGymComedyRules.PUSHUP_MAX_BACK_PLATES then
		nextState.subPhase = "CrushCollapse"
		nextState.subPhaseElapsed = 0
		nextState.backPlates = 3
		nextState.backLoadDamage = nextState.backLoadThreshold
		return nextState, plateIncreased, true
	end
	return nextState, plateIncreased, false
end

function BossGymComedyRules.onPushUpBossTailBroken(state: PushUpState): (PushUpState, boolean)
	local nextState = copyPushUp(state)
	if nextState.resolved then
		return nextState, false
	end
	nextState.subPhase = "Cancelled_TailBroken"
	nextState.resolved = true
	nextState.grantCrushDownReward = false
	nextState.downDurationSec = 0
	return nextState, true
end

function BossGymComedyRules.cancelPushUp(state: PushUpState): PushUpState
	local nextState = copyPushUp(state)
	if nextState.resolved then
		return nextState
	end
	nextState.subPhase = "Cancelled_Aborted"
	nextState.resolved = true
	nextState.grantCrushDownReward = false
	nextState.downDurationSec = 0
	return nextState
end

local function copyCheatDayFood(food: CheatDayFoodSlot): CheatDayFoodSlot
	return {
		slotIndex = food.slotIndex,
		kind = food.kind,
		prefabName = food.prefabName,
		x = food.x,
		z = food.z,
		claimedBy = food.claimedBy,
		claimedByUserId = food.claimedByUserId,
	}
end

local function copyCheatDayFoods(foods: { CheatDayFoodSlot }?): { CheatDayFoodSlot }
	local copied: { CheatDayFoodSlot } = {}
	if type(foods) ~= "table" then
		return copied
	end
	for _, food in foods do
		table.insert(copied, copyCheatDayFood(food))
	end
	return copied
end

local function copyCheatDay(state: CheatDayState): CheatDayState
	return {
		patternId = "G07",
		instanceId = state.instanceId,
		subPhase = state.subPhase,
		startedAt = state.startedAt,
		subPhaseElapsed = state.subPhaseElapsed,
		raceElapsed = state.raceElapsed,
		monsterId = state.monsterId,
		foodScale = state.foodScale,
		pickupRadius = state.pickupRadius,
		foods = copyCheatDayFoods(state.foods),
		targetSlotIndex = state.targetSlotIndex,
		activeEatSlotIndex = state.activeEatSlotIndex,
		bossStolenPauseRemaining = state.bossStolenPauseRemaining,
		playerClaimedCount = state.playerClaimedCount,
		bossClaimedCount = state.bossClaimedCount,
		bellySlamCount = state.bellySlamCount,
		bellySlamImpactFired = state.bellySlamImpactFired == true,
		bellySlamOriginX = state.bellySlamOriginX,
		bellySlamOriginZ = state.bellySlamOriginZ,
		bellySlamRadius = state.bellySlamRadius,
		bellySlamDamageMult = state.bellySlamDamageMult,
		resolved = state.resolved == true,
		grantTantrumDownReward = state.grantTantrumDownReward == true,
		downDurationSec = state.downDurationSec,
	}
end

local function copyCheatDayBuff(buff: CheatDayBuffState): CheatDayBuffState
	return {
		stacks = buff.stacks,
		atkBonus = buff.atkBonus,
		atkMult = buff.atkMult,
		expiresAt = buff.expiresAt,
	}
end

local function distSq(ax: number, az: number, bx: number, bz: number): number
	local dx = ax - bx
	local dz = az - bz
	return dx * dx + dz * dz
end

local function cheatDayFoodBySlot(foods: { CheatDayFoodSlot }, slotIndex: number): CheatDayFoodSlot?
	for _, food in foods do
		if food.slotIndex == slotIndex then
			return food
		end
	end
	return nil
end

local function countUnclaimedCheatDayFoods(foods: { CheatDayFoodSlot }): number
	local remaining = 0
	for slotIndex = 1, 3 do
		local food = cheatDayFoodBySlot(foods, slotIndex)
		if food ~= nil and food.claimedBy == "None" then
			remaining += 1
		end
	end
	return remaining
end

local function nearestUnclaimedCheatDaySlot(foods: { CheatDayFoodSlot }, x: number, z: number): number?
	local bestSlot: number? = nil
	local bestDistSq = math.huge
	for slotIndex = 1, 3 do
		local food = cheatDayFoodBySlot(foods, slotIndex)
		if food ~= nil and food.claimedBy == "None" and isFinite(food.x) and isFinite(food.z) then
			local foodDistSq = distSq(x, z, food.x, food.z)
			if
				bestSlot == nil
				or foodDistSq < bestDistSq - 1e-12
				or (math.abs(foodDistSq - bestDistSq) <= 1e-12 and slotIndex < bestSlot)
			then
				bestSlot = slotIndex
				bestDistSq = foodDistSq
			end
		end
	end
	return bestSlot
end

local function nearestUnclaimedCheatDaySlotInRadius(
	foods: { CheatDayFoodSlot },
	x: number,
	z: number,
	radius: number
): number?
	local radiusSq = radius * radius
	local bestSlot: number? = nil
	local bestDistSq = math.huge
	for slotIndex = 1, 3 do
		local food = cheatDayFoodBySlot(foods, slotIndex)
		if food ~= nil and food.claimedBy == "None" and isFinite(food.x) and isFinite(food.z) then
			local foodDistSq = distSq(x, z, food.x, food.z)
			if foodDistSq <= radiusSq then
				if
					bestSlot == nil
					or foodDistSq < bestDistSq - 1e-12
					or (math.abs(foodDistSq - bestDistSq) <= 1e-12 and slotIndex < bestSlot)
				then
					bestSlot = slotIndex
					bestDistSq = foodDistSq
				end
			end
		end
	end
	return bestSlot
end

local function cheatDayDoorwayClearance(doorway: ArenaDoorwaySample): number
	local width = DEFAULT_DOORWAY_WIDTH
	if isFinite(doorway.widthStuds) and (doorway.widthStuds :: number) > 0 then
		width = doorway.widthStuds :: number
	end
	return width * 0.5 + CHEAT_DAY_DOORWAY_PAD_STUDS
end

local function cheatDayDishBlocked(
	x: number,
	z: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?
): boolean
	if type(doorways) == "table" then
		for _, doorway in doorways do
			if isFinite(doorway.x) and isFinite(doorway.z) then
				if dist(x, z, doorway.x, doorway.z) < cheatDayDoorwayClearance(doorway) then
					return true
				end
			end
		end
	end
	if type(forbiddenCircles) == "table" then
		for _, circle in forbiddenCircles do
			if isFinite(circle.x) and isFinite(circle.z) then
				local radius = 0
				if isFinite(circle.radius) then
					radius = math.max(0, circle.radius)
				end
				if dist(x, z, circle.x, circle.z) < radius + CHEAT_DAY_FORBIDDEN_PAD_STUDS then
					return true
				end
			end
		end
	end
	return false
end

local function cheatDayMinClearance(
	foods: { CheatDayFoodSpawn },
	arenaRadius: number,
	foodDist: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?
): number
	local minClearance = arenaRadius - foodDist
	for _, food in foods do
		if type(doorways) == "table" then
			for _, doorway in doorways do
				if isFinite(doorway.x) and isFinite(doorway.z) then
					local gap = dist(food.x, food.z, doorway.x, doorway.z) - cheatDayDoorwayClearance(doorway)
					if gap < minClearance then
						minClearance = gap
					end
				end
			end
		end
		if type(forbiddenCircles) == "table" then
			for _, circle in forbiddenCircles do
				if isFinite(circle.x) and isFinite(circle.z) then
					local radius = 0
					if isFinite(circle.radius) then
						radius = math.max(0, circle.radius)
					end
					local gap = dist(food.x, food.z, circle.x, circle.z) - (radius + CHEAT_DAY_FORBIDDEN_PAD_STUDS)
					if gap < minClearance then
						minClearance = gap
					end
				end
			end
		end
	end
	return minClearance
end

local function cheatDayMinBossDist(foods: { CheatDayFoodSpawn }, bossX: number, bossZ: number): number
	local minDist = math.huge
	for _, food in foods do
		local foodDist = dist(bossX, bossZ, food.x, food.z)
		if foodDist < minDist then
			minDist = foodDist
		end
	end
	return minDist
end

local function makeCheatDayFoods(
	centerX: number,
	centerZ: number,
	foodDist: number,
	angle: number
): { CheatDayFoodSpawn }
	local foods: { CheatDayFoodSpawn } = {}
	for slotIndex = 1, 3 do
		local dishAngle = angle + (slotIndex - 1) * (TWO_PI / 3)
		table.insert(foods, {
			slotIndex = slotIndex,
			kind = CHEAT_DAY_FOOD_KINDS[slotIndex],
			prefabName = CHEAT_DAY_FOOD_PREFABS[slotIndex],
			x = centerX + math.cos(dishAngle) * foodDist,
			z = centerZ + math.sin(dishAngle) * foodDist,
		})
	end
	return foods
end

local function enterCheatDayFoodRace(
	state: CheatDayState,
	bossX: number,
	bossZ: number,
	events: { G07StepEvent },
	kind: G07StepEventKind
)
	state.subPhase = "FoodRace"
	state.subPhaseElapsed = 0
	local targetSlot: number? = nil
	if isFinite(bossX) and isFinite(bossZ) then
		targetSlot = nearestUnclaimedCheatDaySlot(state.foods, bossX, bossZ)
	else
		targetSlot = nearestUnclaimedCheatDaySlot(state.foods, 0, 0)
	end
	state.targetSlotIndex = targetSlot
	table.insert(events, {
		kind = kind,
		targetSlotIndex = targetSlot,
	})
end

local function enterCheatDayExhausted(state: CheatDayState, events: { G07StepEvent })
	state.subPhase = "Exhausted"
	state.subPhaseElapsed = 0
	state.targetSlotIndex = nil
	table.insert(events, { kind = "CheatDayExhausted" })
end

function BossGymComedyRules.getCheatDayTantrumDownwardTrim(monsterId: number?): number
	if monsterId == PILOT_B13 then
		return 8.469599
	end
	if monsterId == PILOT_B15 then
		return 5.913044
	end
	return 7.20
end

function BossGymComedyRules.getCheatDayFoodPrefabName(kind: CheatDayFoodKind): string
	if kind == "Pizza" then
		return "G07CheatPizza"
	end
	if kind == "Chicken" then
		return "G07CheatChicken"
	end
	return "G07CheatBurger"
end

function BossGymComedyRules.resolveCheatDayPlacement(
	ctx: CheatDayPlacementContext,
	config: ComedyConfig?
): CheatDayPlacement?
	if type(ctx) ~= "table" then
		return nil
	end
	if
		not isFinite(ctx.arenaCenterX)
		or not isFinite(ctx.arenaCenterZ)
		or not isFinite(ctx.arenaRadius)
		or not isFinite(ctx.bossX)
		or not isFinite(ctx.bossZ)
		or ctx.arenaRadius < CHEAT_DAY_MIN_ARENA_RADIUS
	then
		return nil
	end

	local arenaRadius = ctx.arenaRadius
	local foodDist = arenaRadius * BossGymComedyRules.CHEAT_DAY_FOOD_DIST_RATIO
	if foodDist + CHEAT_DAY_WALL_PAD_STUDS > arenaRadius then
		if arenaRadius >= CHEAT_DAY_MIN_ARENA_RADIUS then
			foodDist = math.max(CHEAT_DAY_MIN_DIST_STUDS, arenaRadius - CHEAT_DAY_CLAMP_INSET_STUDS)
		else
			return nil
		end
	end

	local active = resolveActiveConfig(config)
	local pickupRadius = finiteOr(active.g07PickupRadius, BossGymComedyRules.CHEAT_DAY_PICKUP_RADIUS)
	local baseAngle = finiteOr(ctx.baseAngleRad, 0)
	local doorways = ctx.doorways
	local forbiddenCircles = ctx.forbiddenCircles

	type Candidate = {
		index: number,
		foods: { CheatDayFoodSpawn },
		minClearance: number,
		minBossDist: number,
	}

	local valid: { Candidate } = {}
	for i = 0, CHEAT_DAY_ANGLE_SAMPLES - 1 do
		local angle = baseAngle + i * (TWO_PI / CHEAT_DAY_ANGLE_SAMPLES)
		local foods = makeCheatDayFoods(ctx.arenaCenterX, ctx.arenaCenterZ, foodDist, angle)
		local blocked = false
		for _, food in foods do
			if cheatDayDishBlocked(food.x, food.z, doorways, forbiddenCircles) then
				blocked = true
				break
			end
		end
		if not blocked then
			table.insert(valid, {
				index = i,
				foods = foods,
				minClearance = cheatDayMinClearance(foods, arenaRadius, foodDist, doorways, forbiddenCircles),
				minBossDist = cheatDayMinBossDist(foods, ctx.bossX, ctx.bossZ),
			})
		end
	end

	if #valid == 0 then
		return nil
	end

	local preferred: { Candidate } = {}
	for _, candidate in valid do
		if candidate.minBossDist >= CHEAT_DAY_BOSS_CLEARANCE_STUDS then
			table.insert(preferred, candidate)
		end
	end
	local pool = if #preferred > 0 then preferred else valid

	local chosen: Candidate? = nil
	for _, candidate in pool do
		local replace = chosen == nil
		if chosen ~= nil then
			if
				candidate.minClearance > chosen.minClearance + 1e-12
				or (math.abs(candidate.minClearance - chosen.minClearance) <= 1e-12 and candidate.index < chosen.index)
			then
				replace = true
			end
		end
		if replace then
			chosen = candidate
		end
	end

	if chosen == nil then
		return nil
	end

	return {
		foodScale = BossGymComedyRules.CHEAT_DAY_FOOD_SCALE,
		pickupRadius = pickupRadius,
		foods = chosen.foods,
	}
end

function BossGymComedyRules.evaluateCheatDayBellySlamHit(
	originX: number,
	originZ: number,
	radius: number,
	targetX: number,
	targetZ: number
): boolean
	if
		not isFinite(originX)
		or not isFinite(originZ)
		or not isFinite(radius)
		or not isFinite(targetX)
		or not isFinite(targetZ)
		or radius <= 0
	then
		return false
	end
	return distSq(targetX, targetZ, originX, originZ) <= radius * radius
end

function BossGymComedyRules.grantCheatDayBuff(
	current: CheatDayBuffState?,
	now: number,
	config: ComedyConfig?
): CheatDayBuffState
	local active = resolveActiveConfig(config)
	local maxStacks =
		math.max(1, math.floor(finiteOr(active.g07PlayerBuffMaxStacks, DEFAULT_CONFIG.g07PlayerBuffMaxStacks)))
	local stacks = 1
	if current ~= nil and isFinite(now) and now < current.expiresAt then
		stacks = math.min(maxStacks, math.max(0, math.floor(finiteOr(current.stacks, 0))) + 1)
	end
	local atkBonus = stacks * active.g07PlayerAtkBonusPerStack
	return {
		stacks = stacks,
		atkBonus = atkBonus,
		atkMult = 1 + atkBonus,
		expiresAt = finiteOr(now, 0) + active.g07PlayerBuffDurationSec,
	}
end

function BossGymComedyRules.getCheatDayBuffAtkMult(buff: CheatDayBuffState?, now: number): number
	if buff ~= nil and isFinite(now) and now < buff.expiresAt then
		return finiteOr(buff.atkMult, 1.0)
	end
	return 1.0
end

function BossGymComedyRules.stepCheatDayBuff(buff: CheatDayBuffState?, now: number): (CheatDayBuffState?, boolean)
	if buff == nil then
		return nil, false
	end
	if isFinite(now) and now >= buff.expiresAt then
		return nil, true
	end
	return copyCheatDayBuff(buff), false
end

function BossGymComedyRules.createCheatDayState(
	instanceId: number,
	placement: CheatDayPlacement,
	monsterId: number,
	startedAt: number,
	config: ComedyConfig?
): CheatDayState
	local active = resolveActiveConfig(config)
	local foods: { CheatDayFoodSlot } = {}
	if type(placement) == "table" and type(placement.foods) == "table" then
		for slotIndex = 1, 3 do
			local spawn: CheatDayFoodSpawn? = nil
			for _, food in placement.foods do
				if food.slotIndex == slotIndex then
					spawn = food
					break
				end
			end
			local kind = CHEAT_DAY_FOOD_KINDS[slotIndex]
			local prefabName = CHEAT_DAY_FOOD_PREFABS[slotIndex]
			local x = 0
			local z = 0
			if spawn ~= nil then
				if spawn.kind == "Burger" or spawn.kind == "Pizza" or spawn.kind == "Chicken" then
					kind = spawn.kind
				end
				if type(spawn.prefabName) == "string" and spawn.prefabName ~= "" then
					prefabName = spawn.prefabName
				end
				x = finiteOr(spawn.x, 0)
				z = finiteOr(spawn.z, 0)
			end
			table.insert(foods, {
				slotIndex = slotIndex,
				kind = kind,
				prefabName = prefabName,
				x = x,
				z = z,
				claimedBy = "None",
				claimedByUserId = nil,
			})
		end
	else
		for slotIndex = 1, 3 do
			table.insert(foods, {
				slotIndex = slotIndex,
				kind = CHEAT_DAY_FOOD_KINDS[slotIndex],
				prefabName = CHEAT_DAY_FOOD_PREFABS[slotIndex],
				x = 0,
				z = 0,
				claimedBy = "None",
				claimedByUserId = nil,
			})
		end
	end

	local foodScale = BossGymComedyRules.CHEAT_DAY_FOOD_SCALE
	local pickupRadius = active.g07PickupRadius
	if type(placement) == "table" then
		foodScale = finiteOr(placement.foodScale, foodScale)
		pickupRadius = finiteOr(placement.pickupRadius, pickupRadius)
	end

	return {
		patternId = "G07",
		instanceId = if isFinite(instanceId) then instanceId else 0,
		subPhase = "FoodDrop",
		startedAt = finiteOr(startedAt, 0),
		subPhaseElapsed = 0,
		raceElapsed = 0,
		monsterId = if isFinite(monsterId) then monsterId else 0,
		foodScale = foodScale,
		pickupRadius = pickupRadius,
		foods = foods,
		targetSlotIndex = nil,
		activeEatSlotIndex = nil,
		bossStolenPauseRemaining = 0,
		playerClaimedCount = 0,
		bossClaimedCount = 0,
		bellySlamCount = 0,
		bellySlamImpactFired = false,
		bellySlamOriginX = 0,
		bellySlamOriginZ = 0,
		bellySlamRadius = active.g07BellySlamRadius,
		bellySlamDamageMult = active.g07BellySlamDamageMult,
		resolved = false,
		grantTantrumDownReward = false,
		downDurationSec = 0,
	}
end

local function collectPlayerCheatDayClaims(
	nextState: CheatDayState,
	players: { CheatDayPlayerSample }?,
	pickupRadiusSq: number,
	active: ComedyConfig,
	events: { G07StepEvent }
): boolean
	local anyClaimed = false
	for slotIndex = 1, 3 do
		local food = cheatDayFoodBySlot(nextState.foods, slotIndex)
		if food ~= nil and food.claimedBy == "None" and isFinite(food.x) and isFinite(food.z) then
			local winnerUserId: number? = nil
			local winnerDistSq = math.huge
			if type(players) == "table" then
				for _, player in players do
					if
						type(player) == "table"
						and player.alive ~= false
						and isFinite(player.userId)
						and isFinite(player.x)
						and isFinite(player.z)
					then
						local playerDistSq = distSq(player.x, player.z, food.x, food.z)
						if playerDistSq <= pickupRadiusSq then
							local replace = winnerUserId == nil
							if winnerUserId ~= nil then
								if
									playerDistSq < winnerDistSq - 1e-12
									or (math.abs(playerDistSq - winnerDistSq) <= 1e-12 and player.userId < winnerUserId)
								then
									replace = true
								end
							end
							if replace then
								winnerUserId = player.userId
								winnerDistSq = playerDistSq
							end
						end
					end
				end
			end
			if winnerUserId ~= nil then
				food.claimedBy = "Player"
				food.claimedByUserId = winnerUserId
				nextState.playerClaimedCount += 1
				anyClaimed = true
				table.insert(events, {
					kind = "CheatDayPlayerClaimed",
					slotIndex = food.slotIndex,
					foodKind = food.kind,
					userId = winnerUserId,
					x = food.x,
					z = food.z,
				})
				if nextState.targetSlotIndex == food.slotIndex then
					nextState.bossStolenPauseRemaining = active.g07BossStolenPauseSec
					nextState.targetSlotIndex = nil
				end
			end
		end
	end
	return anyClaimed
end

function BossGymComedyRules.stepCheatDay(
	state: CheatDayState,
	dt: number,
	bossX: number,
	bossZ: number,
	players: { CheatDayPlayerSample }?,
	config: ComedyConfig?
): (CheatDayState, { G07StepEvent })
	local nextState = copyCheatDay(state)
	local events: { G07StepEvent } = {}
	if nextState.resolved or BossGymComedyRules.isTerminal(nextState) then
		return nextState, events
	end
	if not isFinite(dt) or dt <= 0 then
		return nextState, events
	end

	local active = resolveActiveConfig(config)
	local pickupRadius = finiteOr(nextState.pickupRadius, active.g07PickupRadius)
	local pickupRadiusSq = pickupRadius * pickupRadius

	if nextState.subPhase == "FoodDrop" then
		nextState.subPhaseElapsed += dt
		collectPlayerCheatDayClaims(nextState, players, pickupRadiusSq, active, events)
		if countUnclaimedCheatDayFoods(nextState.foods) == 0 then
			nextState.subPhase = "Tantrum"
			nextState.subPhaseElapsed = 0
			nextState.targetSlotIndex = nil
			table.insert(events, { kind = "CheatDayTantrumStarted" })
			return nextState, events
		end
		if nextState.subPhaseElapsed + BEAT_EPS >= active.g07DropSec then
			enterCheatDayFoodRace(nextState, bossX, bossZ, events, "CheatDayRaceStarted")
		end
		return nextState, events
	end

	if nextState.subPhase == "FoodRace" then
		nextState.subPhaseElapsed += dt
		nextState.raceElapsed += dt
		nextState.bossStolenPauseRemaining = math.max(0, nextState.bossStolenPauseRemaining - dt)

		collectPlayerCheatDayClaims(nextState, players, pickupRadiusSq, active, events)

		local remaining = countUnclaimedCheatDayFoods(nextState.foods)
		if remaining == 0 then
			if nextState.bossClaimedCount == 0 then
				nextState.subPhase = "Tantrum"
				nextState.subPhaseElapsed = 0
				nextState.targetSlotIndex = nil
				table.insert(events, { kind = "CheatDayTantrumStarted" })
			else
				enterCheatDayExhausted(nextState, events)
			end
			return nextState, events
		end

		local targetFood = if nextState.targetSlotIndex ~= nil
			then cheatDayFoodBySlot(nextState.foods, nextState.targetSlotIndex)
			else nil
		if nextState.targetSlotIndex == nil or targetFood == nil or targetFood.claimedBy ~= "None" then
			local nextTarget: number? = nil
			if isFinite(bossX) and isFinite(bossZ) then
				nextTarget = nearestUnclaimedCheatDaySlot(nextState.foods, bossX, bossZ)
			else
				nextTarget = nearestUnclaimedCheatDaySlot(nextState.foods, 0, 0)
			end
			nextState.targetSlotIndex = nextTarget
			if nextTarget ~= nil then
				table.insert(events, {
					kind = "CheatDayBossRetargeted",
					targetSlotIndex = nextTarget,
				})
			end
		end

		if nextState.bossStolenPauseRemaining <= 0 and isFinite(bossX) and isFinite(bossZ) then
			local claimSlot = nearestUnclaimedCheatDaySlotInRadius(nextState.foods, bossX, bossZ, pickupRadius)
			if claimSlot ~= nil then
				local food = cheatDayFoodBySlot(nextState.foods, claimSlot)
				if food ~= nil then
					food.claimedBy = "Boss"
					food.claimedByUserId = nil
					nextState.bossClaimedCount += 1
					nextState.activeEatSlotIndex = food.slotIndex
					nextState.targetSlotIndex = nil
					nextState.subPhase = "BossEat"
					nextState.subPhaseElapsed = 0
					table.insert(events, {
						kind = "CheatDayBossClaimed",
						slotIndex = food.slotIndex,
						foodKind = food.kind,
						x = food.x,
						z = food.z,
					})
					return nextState, events
				end
			end
		end

		if nextState.raceElapsed + BEAT_EPS >= active.g07RaceTimeoutSec then
			enterCheatDayExhausted(nextState, events)
		end
		return nextState, events
	end

	if nextState.subPhase == "BossEat" then
		nextState.subPhaseElapsed += dt
		collectPlayerCheatDayClaims(nextState, players, pickupRadiusSq, active, events)
		if nextState.subPhaseElapsed + BEAT_EPS >= active.g07BossEatSec then
			nextState.subPhase = "BellySlam"
			nextState.subPhaseElapsed = 0
			nextState.bellySlamImpactFired = false
			nextState.bellySlamOriginX = finiteOr(bossX, 0)
			nextState.bellySlamOriginZ = finiteOr(bossZ, 0)
			nextState.activeEatSlotIndex = nil
			table.insert(events, {
				kind = "CheatDayBellySlamStarted",
				x = nextState.bellySlamOriginX,
				z = nextState.bellySlamOriginZ,
				radius = nextState.bellySlamRadius,
			})
		end
		return nextState, events
	end

	if nextState.subPhase == "BellySlam" then
		nextState.subPhaseElapsed += dt
		collectPlayerCheatDayClaims(nextState, players, pickupRadiusSq, active, events)
		local duration = math.max(0.05, active.g07BellySlamSec)
		local norm = nextState.subPhaseElapsed / duration
		if
			not nextState.bellySlamImpactFired
			and norm + BEAT_EPS >= BossGymComedyRules.CHEAT_DAY_BELLY_SLAM_IMPACT_NORMALIZED
		then
			nextState.bellySlamImpactFired = true
			nextState.bellySlamCount += 1
			table.insert(events, {
				kind = "CheatDayBellySlamImpact",
				x = nextState.bellySlamOriginX,
				z = nextState.bellySlamOriginZ,
				radius = nextState.bellySlamRadius,
			})
		end
		if nextState.subPhaseElapsed + BEAT_EPS >= active.g07BellySlamSec then
			local remaining = countUnclaimedCheatDayFoods(nextState.foods)
			if remaining > 0 and nextState.raceElapsed < active.g07RaceTimeoutSec then
				enterCheatDayFoodRace(nextState, bossX, bossZ, events, "CheatDayRaceResumed")
			else
				enterCheatDayExhausted(nextState, events)
			end
		end
		return nextState, events
	end

	if nextState.subPhase == "Tantrum" then
		nextState.subPhaseElapsed += dt
		if nextState.subPhaseElapsed + BEAT_EPS >= active.g07TantrumSec then
			nextState.subPhase = "Resolved_TantrumDown"
			nextState.resolved = true
			nextState.grantTantrumDownReward = true
			nextState.downDurationSec = active.g07TantrumDownSec
			table.insert(events, { kind = "CheatDayTantrumKnockdown" })
		end
		return nextState, events
	end

	if nextState.subPhase == "Exhausted" then
		nextState.subPhaseElapsed += dt
		if nextState.subPhaseElapsed + BEAT_EPS >= active.g07ExhaustedSec then
			nextState.subPhase = "Resolved_Fed"
			nextState.resolved = true
			nextState.grantTantrumDownReward = false
			nextState.downDurationSec = 0
			table.insert(events, { kind = "CheatDayCompleted" })
		end
		return nextState, events
	end

	return nextState, events
end

function BossGymComedyRules.onCheatDayBossTailBroken(state: CheatDayState): (CheatDayState, boolean)
	local nextState = copyCheatDay(state)
	if nextState.resolved then
		return nextState, false
	end
	nextState.subPhase = "Cancelled_TailBroken"
	nextState.resolved = true
	nextState.grantTantrumDownReward = false
	nextState.downDurationSec = 0
	return nextState, true
end

function BossGymComedyRules.cancelCheatDay(state: CheatDayState): CheatDayState
	local nextState = copyCheatDay(state)
	if nextState.resolved then
		return nextState
	end
	nextState.subPhase = "Cancelled_Aborted"
	nextState.resolved = true
	nextState.grantTantrumDownReward = false
	nextState.downDurationSec = 0
	return nextState
end

function BossGymComedyRules.getFlexBattlePodiumScale(monsterId: number?): number
	if monsterId == PILOT_B13 then
		return 1.22
	end
	if monsterId == PILOT_B15 then
		return 1.00
	end
	return 1.00
end

function BossGymComedyRules.getFlexBattleDeckTopY(monsterId: number?): number
	if monsterId == PILOT_B13 then
		return 1.0004
	end
	if monsterId == PILOT_B15 then
		return 0.8200
	end
	return 0.8200
end

function BossGymComedyRules.getFlexBattleTimingRadii(monsterId: number?): FlexBattleTimingRadii
	if monsterId == PILOT_B13 then
		return { outerRadius = 22, innerRadius = 12 }
	end
	if monsterId == PILOT_B15 then
		return { outerRadius = 22, innerRadius = 11 }
	end
	return { outerRadius = 22, innerRadius = 11 }
end

function BossGymComedyRules.getFlexBattleCollapseBaselineLift(monsterId: number?): number
	if monsterId == PILOT_B13 then
		return 0.10
	end
	if monsterId == PILOT_B15 then
		return 0.20
	end
	return 0.15
end

function BossGymComedyRules.getFlexBattleRoundDurations(roundIndex: number, config: ComedyConfig?): (number, number)
	local active = resolveActiveConfig(config)
	local idx = math.max(1, math.floor(finiteOr(roundIndex, 1)))
	local telegraphSec = math.max(
		FLEX_BATTLE_TELEGRAPH_FLOOR_SEC,
		active.g08TelegraphBaseSec - (idx - 1) * FLEX_BATTLE_TELEGRAPH_STEP_SEC
	)
	local windowSec =
		math.max(FLEX_BATTLE_WINDOW_FLOOR_SEC, active.g08WindowBaseSec - (idx - 1) * FLEX_BATTLE_WINDOW_STEP_SEC)
	return telegraphSec, windowSec
end

local function copyFlexBattleLockout(lockout: { [number]: number }?): { [number]: number }
	local copied: { [number]: number } = {}
	if type(lockout) ~= "table" then
		return copied
	end
	for userId, untilElapsed in lockout do
		copied[userId] = untilElapsed
	end
	return copied
end

local function copyFlexBattle(state: FlexBattleState): FlexBattleState
	return {
		patternId = "G08",
		instanceId = state.instanceId,
		subPhase = state.subPhase,
		startedAt = state.startedAt,
		totalElapsed = state.totalElapsed,
		subPhaseElapsed = state.subPhaseElapsed,
		monsterId = state.monsterId,
		podiumX = state.podiumX,
		podiumZ = state.podiumZ,
		facingYawRad = state.facingYawRad,
		podiumScale = state.podiumScale,
		deckTopY = state.deckTopY,
		outerRingRadius = state.outerRingRadius,
		innerRingRadius = state.innerRingRadius,
		roundIndex = state.roundIndex,
		roundTelegraphSec = state.roundTelegraphSec,
		roundWindowSec = state.roundWindowSec,
		playerWins = state.playerWins,
		bossWins = state.bossWins,
		lastRoundWinner = state.lastRoundWinner,
		lastWinnerUserId = state.lastWinnerUserId,
		earlyLockoutUntil = copyFlexBattleLockout(state.earlyLockoutUntil),
		roundShockwaveFired = state.roundShockwaveFired == true,
		shockwaveCount = state.shockwaveCount,
		resolved = state.resolved == true,
		grantCollapseDownReward = state.grantCollapseDownReward == true,
		downDurationSec = state.downDurationSec,
	}
end

local function flexBattleDoorwayClearance(doorway: ArenaDoorwaySample): number
	local width = DEFAULT_DOORWAY_WIDTH
	if isFinite(doorway.widthStuds) and (doorway.widthStuds :: number) > 0 then
		width = doorway.widthStuds :: number
	end
	return width * 0.5 + BossGymComedyRules.FLEX_BATTLE_DOORWAY_PAD_STUDS
end

local function flexBattleMinClearance(
	x: number,
	z: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?
): number
	local minClearance = math.huge
	if type(doorways) == "table" then
		for _, doorway in doorways do
			if isFinite(doorway.x) and isFinite(doorway.z) then
				local gap = dist(x, z, doorway.x, doorway.z) - flexBattleDoorwayClearance(doorway)
				if gap < minClearance then
					minClearance = gap
				end
			end
		end
	end
	if type(forbiddenCircles) == "table" then
		for _, circle in forbiddenCircles do
			if isFinite(circle.x) and isFinite(circle.z) then
				local radius = 0
				if isFinite(circle.radius) then
					radius = math.max(0, circle.radius)
				end
				local gap = dist(x, z, circle.x, circle.z)
					- (radius + BossGymComedyRules.FLEX_BATTLE_FORBIDDEN_PAD_STUDS)
				if gap < minClearance then
					minClearance = gap
				end
			end
		end
	end
	return minClearance
end

local function flexBattleCandidateValid(
	x: number,
	z: number,
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?
): boolean
	local distFromCenter = dist(x, z, arenaCenterX, arenaCenterZ)
	if distFromCenter + BossGymComedyRules.FLEX_BATTLE_WALL_CLEARANCE_STUDS > arenaRadius then
		return false
	end
	if type(doorways) == "table" then
		for _, doorway in doorways do
			if isFinite(doorway.x) and isFinite(doorway.z) then
				if dist(x, z, doorway.x, doorway.z) < flexBattleDoorwayClearance(doorway) then
					return false
				end
			end
		end
	end
	if type(forbiddenCircles) == "table" then
		for _, circle in forbiddenCircles do
			if isFinite(circle.x) and isFinite(circle.z) then
				local radius = 0
				if isFinite(circle.radius) then
					radius = math.max(0, circle.radius)
				end
				if dist(x, z, circle.x, circle.z) < radius + BossGymComedyRules.FLEX_BATTLE_FORBIDDEN_PAD_STUDS then
					return false
				end
			end
		end
	end
	return true
end

local function makeFlexBattlePlacement(
	podiumX: number,
	podiumZ: number,
	arenaCenterX: number,
	arenaCenterZ: number,
	monsterId: number?
): FlexBattlePlacement
	local facingYawRad = 0
	if math.abs(podiumX - arenaCenterX) > 1e-9 or math.abs(podiumZ - arenaCenterZ) > 1e-9 then
		facingYawRad = math.atan2(arenaCenterX - podiumX, arenaCenterZ - podiumZ)
	end
	local radii = BossGymComedyRules.getFlexBattleTimingRadii(monsterId)
	return {
		podiumX = podiumX,
		podiumZ = podiumZ,
		facingYawRad = facingYawRad,
		podiumScale = BossGymComedyRules.getFlexBattlePodiumScale(monsterId),
		deckTopY = BossGymComedyRules.getFlexBattleDeckTopY(monsterId),
		outerRingRadius = radii.outerRadius,
		innerRingRadius = radii.innerRadius,
	}
end

function BossGymComedyRules.resolveFlexBattlePlacement(
	ctx: FlexBattlePlacementContext,
	_config: ComedyConfig?
): FlexBattlePlacement?
	if type(ctx) ~= "table" then
		return nil
	end
	if
		not isFinite(ctx.arenaCenterX)
		or not isFinite(ctx.arenaCenterZ)
		or not isFinite(ctx.arenaRadius)
		or not isFinite(ctx.bossX)
		or not isFinite(ctx.bossZ)
		or ctx.arenaRadius <= 0
	then
		return nil
	end

	local arenaRadius = ctx.arenaRadius
	local doorways = ctx.doorways
	local forbiddenCircles = ctx.forbiddenCircles
	local baseAngle = finiteOr(ctx.baseAngleRad, 0)
	local radialDist = math.min(FLEX_BATTLE_RADIAL_DIST_MAX, arenaRadius * FLEX_BATTLE_RADIAL_DIST_RATIO)

	type Candidate = {
		index: number,
		x: number,
		z: number,
		minClearance: number,
	}

	local valid: { Candidate } = {}
	if
		flexBattleCandidateValid(
			ctx.arenaCenterX,
			ctx.arenaCenterZ,
			ctx.arenaCenterX,
			ctx.arenaCenterZ,
			arenaRadius,
			doorways,
			forbiddenCircles
		)
	then
		table.insert(valid, {
			index = -1,
			x = ctx.arenaCenterX,
			z = ctx.arenaCenterZ,
			minClearance = flexBattleMinClearance(ctx.arenaCenterX, ctx.arenaCenterZ, doorways, forbiddenCircles),
		})
	end
	for i = 0, FLEX_BATTLE_ANGLE_SAMPLES - 1 do
		local angle = baseAngle + i * (TWO_PI / FLEX_BATTLE_ANGLE_SAMPLES)
		local x = ctx.arenaCenterX + math.cos(angle) * radialDist
		local z = ctx.arenaCenterZ + math.sin(angle) * radialDist
		if
			flexBattleCandidateValid(x, z, ctx.arenaCenterX, ctx.arenaCenterZ, arenaRadius, doorways, forbiddenCircles)
		then
			table.insert(valid, {
				index = i,
				x = x,
				z = z,
				minClearance = flexBattleMinClearance(x, z, doorways, forbiddenCircles),
			})
		end
	end

	if #valid == 0 then
		return nil
	end

	local chosen: Candidate? = nil
	for _, candidate in valid do
		local replace = chosen == nil
		if chosen ~= nil then
			if
				candidate.minClearance > chosen.minClearance + 1e-12
				or (math.abs(candidate.minClearance - chosen.minClearance) <= 1e-12 and candidate.index < chosen.index)
			then
				replace = true
			end
		end
		if replace then
			chosen = candidate
		end
	end

	if chosen == nil then
		return nil
	end

	return makeFlexBattlePlacement(chosen.x, chosen.z, ctx.arenaCenterX, ctx.arenaCenterZ, ctx.monsterId)
end

function BossGymComedyRules.evaluateFlexBattleShockwaveHit(
	originX: number,
	originZ: number,
	radius: number,
	targetX: number,
	targetZ: number
): boolean
	if
		not isFinite(originX)
		or not isFinite(originZ)
		or not isFinite(radius)
		or not isFinite(targetX)
		or not isFinite(targetZ)
		or radius <= 0
	then
		return false
	end
	return distSq(targetX, targetZ, originX, originZ) <= radius * radius
end

function BossGymComedyRules.createFlexBattleState(
	instanceId: number,
	placement: FlexBattlePlacement,
	monsterId: number,
	startedAt: number,
	config: ComedyConfig?
): FlexBattleState
	local active = resolveActiveConfig(config)
	local safeMonsterId = if isFinite(monsterId) then monsterId else 0
	local radii = BossGymComedyRules.getFlexBattleTimingRadii(safeMonsterId)
	local podiumX = 0
	local podiumZ = 0
	local facingYawRad = 0
	local podiumScale = BossGymComedyRules.getFlexBattlePodiumScale(safeMonsterId)
	local deckTopY = BossGymComedyRules.getFlexBattleDeckTopY(safeMonsterId)
	local outerRingRadius = radii.outerRadius
	local innerRingRadius = radii.innerRadius
	if type(placement) == "table" then
		podiumX = finiteOr(placement.podiumX, 0)
		podiumZ = finiteOr(placement.podiumZ, 0)
		facingYawRad = finiteOr(placement.facingYawRad, 0)
		podiumScale = finiteOr(placement.podiumScale, podiumScale)
		deckTopY = finiteOr(placement.deckTopY, deckTopY)
		outerRingRadius = finiteOr(placement.outerRingRadius, outerRingRadius)
		innerRingRadius = finiteOr(placement.innerRingRadius, innerRingRadius)
	end
	local telegraphSec, windowSec = BossGymComedyRules.getFlexBattleRoundDurations(1, active)
	return {
		patternId = "G08",
		instanceId = if isFinite(instanceId) then instanceId else 0,
		subPhase = "PodiumDrop",
		startedAt = finiteOr(startedAt, 0),
		totalElapsed = 0,
		subPhaseElapsed = 0,
		monsterId = safeMonsterId,
		podiumX = podiumX,
		podiumZ = podiumZ,
		facingYawRad = facingYawRad,
		podiumScale = podiumScale,
		deckTopY = deckTopY,
		outerRingRadius = outerRingRadius,
		innerRingRadius = innerRingRadius,
		roundIndex = 1,
		roundTelegraphSec = telegraphSec,
		roundWindowSec = windowSec,
		playerWins = 0,
		bossWins = 0,
		lastRoundWinner = "None",
		lastWinnerUserId = nil,
		earlyLockoutUntil = {},
		roundShockwaveFired = false,
		shockwaveCount = 0,
		resolved = false,
		grantCollapseDownReward = false,
		downDurationSec = 0,
	}
end

local function enterFlexBattleRound(
	state: FlexBattleState,
	roundIndex: number,
	config: ComedyConfig,
	events: { G08StepEvent }
)
	local telegraphSec, windowSec = BossGymComedyRules.getFlexBattleRoundDurations(roundIndex, config)
	state.roundIndex = roundIndex
	state.roundTelegraphSec = telegraphSec
	state.roundWindowSec = windowSec
	state.subPhase = "RoundTelegraph"
	state.subPhaseElapsed = 0
	table.insert(events, {
		kind = "FlexBattleRoundStarted",
		roundIndex = roundIndex,
		playerWins = state.playerWins,
		bossWins = state.bossWins,
		telegraphSec = telegraphSec,
		windowSec = windowSec,
	})
end

local function fireFlexBattleShockwave(
	state: FlexBattleState,
	radius: number,
	damageMult: number,
	isChampion: boolean,
	events: { G08StepEvent }
)
	state.roundShockwaveFired = true
	state.shockwaveCount += 1
	table.insert(events, {
		kind = "FlexBattleShockwaveImpact",
		roundIndex = state.roundIndex,
		x = state.podiumX,
		z = state.podiumZ,
		radius = radius,
		damageMult = damageMult,
		isChampion = isChampion,
	})
end

function BossGymComedyRules.stepFlexBattle(
	state: FlexBattleState,
	dt: number,
	bossX: number,
	bossZ: number,
	config: ComedyConfig?
): (FlexBattleState, { G08StepEvent })
	local nextState = copyFlexBattle(state)
	local events: { G08StepEvent } = {}
	if nextState.resolved or BossGymComedyRules.isTerminal(nextState) then
		return nextState, events
	end
	if not isFinite(dt) or dt <= 0 then
		return nextState, events
	end

	local active = resolveActiveConfig(config)
	nextState.totalElapsed += dt
	nextState.subPhaseElapsed += dt

	if nextState.subPhase == "PodiumDrop" then
		if nextState.subPhaseElapsed + BEAT_EPS >= active.g08DropSec then
			nextState.subPhase = "RunToPodium"
			nextState.subPhaseElapsed = 0
			table.insert(events, {
				kind = "FlexBattleRunStarted",
				x = nextState.podiumX,
				z = nextState.podiumZ,
			})
		end
		return nextState, events
	end

	if nextState.subPhase == "RunToPodium" then
		local arrived = false
		if isFinite(bossX) and isFinite(bossZ) then
			arrived = dist(bossX, bossZ, nextState.podiumX, nextState.podiumZ)
				<= BossGymComedyRules.FLEX_BATTLE_ARRIVAL_TOLERANCE_STUDS
		end
		if arrived or nextState.subPhaseElapsed + BEAT_EPS >= active.g08RunTimeoutSec then
			enterFlexBattleRound(nextState, 1, active, events)
		end
		return nextState, events
	end

	if nextState.subPhase == "RoundTelegraph" then
		if nextState.subPhaseElapsed + BEAT_EPS >= nextState.roundTelegraphSec then
			nextState.subPhase = "FlexWindow"
			nextState.subPhaseElapsed = 0
			table.insert(events, {
				kind = "FlexBattleWindowOpened",
				roundIndex = nextState.roundIndex,
				playerWins = nextState.playerWins,
				bossWins = nextState.bossWins,
				windowSec = nextState.roundWindowSec,
			})
		end
		return nextState, events
	end

	if nextState.subPhase == "FlexWindow" then
		if nextState.subPhaseElapsed + BEAT_EPS >= nextState.roundWindowSec then
			nextState.bossWins += 1
			nextState.lastRoundWinner = "Boss"
			nextState.lastWinnerUserId = nil
			nextState.roundShockwaveFired = false
			nextState.subPhase = "RoundResult"
			nextState.subPhaseElapsed = 0
			table.insert(events, {
				kind = "FlexBattleRoundWonByBoss",
				roundIndex = nextState.roundIndex,
				playerWins = nextState.playerWins,
				bossWins = nextState.bossWins,
				x = nextState.podiumX,
				z = nextState.podiumZ,
				radius = active.g08RoundShockwaveRadius,
			})
		end
		return nextState, events
	end

	if nextState.subPhase == "RoundResult" then
		if nextState.lastRoundWinner == "Player" then
			if nextState.subPhaseElapsed + BEAT_EPS >= active.g08PlayerWinBeatSec then
				if nextState.playerWins >= active.g08WinsRequired then
					nextState.subPhase = "PrideCollapse"
					nextState.subPhaseElapsed = 0
					table.insert(events, {
						kind = "FlexBattlePrideCollapseStarted",
						playerWins = nextState.playerWins,
						bossWins = nextState.bossWins,
					})
				else
					enterFlexBattleRound(nextState, nextState.roundIndex + 1, active, events)
				end
			end
			return nextState, events
		end

		if nextState.lastRoundWinner == "Boss" then
			local duration = math.max(0.05, active.g08BossShockwaveSec)
			local norm = nextState.subPhaseElapsed / duration
			if
				not nextState.roundShockwaveFired
				and norm + BEAT_EPS >= BossGymComedyRules.FLEX_BATTLE_SHOCKWAVE_IMPACT_NORMALIZED
			then
				fireFlexBattleShockwave(
					nextState,
					active.g08RoundShockwaveRadius,
					active.g08RoundShockwaveDamageMult,
					false,
					events
				)
			end
			if nextState.subPhaseElapsed + BEAT_EPS >= active.g08BossShockwaveSec then
				if nextState.bossWins >= active.g08WinsRequired then
					nextState.roundShockwaveFired = false
					nextState.subPhase = "ChampionPose"
					nextState.subPhaseElapsed = 0
					table.insert(events, {
						kind = "FlexBattleChampionPoseStarted",
						playerWins = nextState.playerWins,
						bossWins = nextState.bossWins,
						x = nextState.podiumX,
						z = nextState.podiumZ,
						radius = active.g08ChampionShockwaveRadius,
					})
				else
					enterFlexBattleRound(nextState, nextState.roundIndex + 1, active, events)
				end
			end
			return nextState, events
		end
		return nextState, events
	end

	if nextState.subPhase == "PrideCollapse" then
		if nextState.subPhaseElapsed + BEAT_EPS >= active.g08CollapseSec then
			nextState.subPhase = "Resolved_PlayerWin"
			nextState.resolved = true
			nextState.grantCollapseDownReward = true
			nextState.downDurationSec = active.g08CollapseDownSec
			table.insert(events, {
				kind = "FlexBattleCollapseKnockdown",
				playerWins = nextState.playerWins,
				bossWins = nextState.bossWins,
			})
		end
		return nextState, events
	end

	if nextState.subPhase == "ChampionPose" then
		local duration = math.max(0.05, active.g08ChampionPoseSec)
		local norm = nextState.subPhaseElapsed / duration
		if
			not nextState.roundShockwaveFired
			and norm + BEAT_EPS >= BossGymComedyRules.FLEX_BATTLE_SHOCKWAVE_IMPACT_NORMALIZED
		then
			fireFlexBattleShockwave(
				nextState,
				active.g08ChampionShockwaveRadius,
				active.g08ChampionShockwaveDamageMult,
				true,
				events
			)
		end
		if nextState.subPhaseElapsed + BEAT_EPS >= active.g08ChampionPoseSec then
			nextState.subPhase = "Exhausted"
			nextState.subPhaseElapsed = 0
			table.insert(events, {
				kind = "FlexBattleExhausted",
				playerWins = nextState.playerWins,
				bossWins = nextState.bossWins,
			})
		end
		return nextState, events
	end

	if nextState.subPhase == "Exhausted" then
		if nextState.subPhaseElapsed + BEAT_EPS >= active.g08ExhaustedSec then
			nextState.subPhase = "Resolved_BossWin"
			nextState.resolved = true
			nextState.grantCollapseDownReward = false
			nextState.downDurationSec = 0
			table.insert(events, {
				kind = "FlexBattleCompleted",
				playerWins = nextState.playerWins,
				bossWins = nextState.bossWins,
			})
		end
		return nextState, events
	end

	return nextState, events
end

function BossGymComedyRules.onFlexBattleBossHit(
	state: FlexBattleState,
	userId: number,
	config: ComedyConfig?
): (FlexBattleState, FlexBattleHitOutcome, { G08StepEvent })
	local nextState = copyFlexBattle(state)
	local events: { G08StepEvent } = {}
	if not isFinite(userId) or nextState.resolved or BossGymComedyRules.isTerminal(nextState) then
		return nextState, "Ignored", events
	end

	local active = resolveActiveConfig(config)
	if nextState.subPhase == "RoundTelegraph" then
		if nextState.subPhaseElapsed < active.g08EarlyGraceSec then
			return nextState, "Ignored", events
		end
		nextState.earlyLockoutUntil[userId] = nextState.totalElapsed + active.g08EarlyLockoutSec
		table.insert(events, {
			kind = "FlexBattleEarlyMiss",
			roundIndex = nextState.roundIndex,
			userId = userId,
		})
		return nextState, "EarlyLockedOut", events
	end

	if nextState.subPhase == "FlexWindow" then
		local lockoutUntil = nextState.earlyLockoutUntil[userId]
		if lockoutUntil ~= nil and nextState.totalElapsed < lockoutUntil then
			return nextState, "LockedOut", events
		end
		nextState.playerWins += 1
		nextState.lastRoundWinner = "Player"
		nextState.lastWinnerUserId = userId
		nextState.subPhase = "RoundResult"
		nextState.subPhaseElapsed = 0
		nextState.roundShockwaveFired = false
		table.insert(events, {
			kind = "FlexBattleRoundWonByPlayer",
			roundIndex = nextState.roundIndex,
			playerWins = nextState.playerWins,
			bossWins = nextState.bossWins,
			userId = userId,
			x = nextState.podiumX,
			z = nextState.podiumZ,
		})
		return nextState, "PlayerRoundWon", events
	end

	return nextState, "Ignored", events
end

function BossGymComedyRules.onFlexBattleBossTailBroken(state: FlexBattleState): (FlexBattleState, boolean)
	local nextState = copyFlexBattle(state)
	if nextState.resolved then
		return nextState, false
	end
	nextState.subPhase = "Cancelled_TailBroken"
	nextState.resolved = true
	nextState.grantCollapseDownReward = false
	nextState.downDurationSec = 0
	return nextState, true
end

function BossGymComedyRules.cancelFlexBattle(state: FlexBattleState): FlexBattleState
	local nextState = copyFlexBattle(state)
	if nextState.resolved then
		return nextState
	end
	nextState.subPhase = "Cancelled_Aborted"
	nextState.resolved = true
	nextState.grantCollapseDownReward = false
	nextState.downDurationSec = 0
	return nextState
end

BossGymComedyRules.EMOTE_NOTICE_DELAY_SEC = 0.20
BossGymComedyRules.EMOTE_DURATION_SEC = 1.00
BossGymComedyRules.EMOTE_TOTAL_INTRO_SEC = 1.20
BossGymComedyRules.PRESENTATION_SCALE_MULT = 1.50

local PATTERN_EMOTE_PROFILES: { [string]: BossEmoteProfile } = {
	G01 = {
		patternId = "G01",
		initialEmote = "Surprised",
		followUpEmote = "Love",
		noticeDelaySec = 0.20,
		flipAtSec = 0.35,
		durationSec = 1.00,
		sfxCue = "BossEmoteHappy",
		accentR = 244,
		accentG = 114,
		accentB = 182,
	},
	G02 = {
		patternId = "G02",
		initialEmote = "Surprised",
		followUpEmote = "Love",
		noticeDelaySec = 0.20,
		flipAtSec = 0.35,
		durationSec = 1.00,
		sfxCue = "BossEmoteHappy",
		accentR = 251,
		accentG = 113,
		accentB = 133,
	},
	G03 = {
		patternId = "G03",
		initialEmote = "Surprised",
		followUpEmote = "Joy",
		noticeDelaySec = 0.20,
		flipAtSec = 0.35,
		durationSec = 1.00,
		sfxCue = "BossEmoteExcited",
		accentR = 251,
		accentG = 146,
		accentB = 60,
	},
	G04 = {
		patternId = "G04",
		initialEmote = "Surprised",
		followUpEmote = "Joy",
		noticeDelaySec = 0.20,
		flipAtSec = 0.35,
		durationSec = 1.00,
		sfxCue = "BossEmoteExcited",
		accentR = 250,
		accentG = 204,
		accentB = 21,
	},
	G05 = {
		patternId = "G05",
		initialEmote = "Surprised",
		followUpEmote = "FiredUp",
		noticeDelaySec = 0.20,
		flipAtSec = 0.35,
		durationSec = 1.00,
		sfxCue = "BossEmoteFiredUp",
		accentR = 239,
		accentG = 68,
		accentB = 68,
	},
	G06 = {
		patternId = "G06",
		initialEmote = "Surprised",
		followUpEmote = "Joy",
		noticeDelaySec = 0.20,
		flipAtSec = 0.35,
		durationSec = 1.00,
		sfxCue = "BossEmoteExcited",
		accentR = 56,
		accentG = 189,
		accentB = 248,
	},
	G07 = {
		patternId = "G07",
		initialEmote = "Surprised",
		followUpEmote = "Drool",
		noticeDelaySec = 0.20,
		flipAtSec = 0.35,
		durationSec = 1.00,
		sfxCue = "BossEmoteSmug",
		accentR = 251,
		accentG = 191,
		accentB = 36,
	},
	G08 = {
		patternId = "G08",
		initialEmote = "Surprised",
		followUpEmote = "Smug",
		noticeDelaySec = 0.20,
		flipAtSec = 0.35,
		durationSec = 1.00,
		sfxCue = "BossEmoteSmug",
		accentR = 245,
		accentG = 185,
		accentB = 66,
	},
}

function BossGymComedyRules.getPatternEmoteProfile(patternId: ComedyPatternId): BossEmoteProfile
	local profile = PATTERN_EMOTE_PROFILES[patternId] or PATTERN_EMOTE_PROFILES.G03
	return table.clone(profile)
end

function BossGymComedyRules.scalePresentationSize(baseW: number, baseH: number): (number, number)
	local w = if isFinite(baseW) and baseW > 0 then baseW else 0
	local h = if isFinite(baseH) and baseH > 0 then baseH else 0
	local mult = BossGymComedyRules.PRESENTATION_SCALE_MULT
	return w * mult, h * mult
end

return BossGymComedyRules
