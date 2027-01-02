--!strict
-- Thin B1F–B15F runtime: whitebox floors, AshWyvern arena, and DungeonRuntimeDomain.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AnimationDriver = require(ReplicatedStorage.Core.AnimationDriver)
local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local TableData = require(ReplicatedStorage.Core.TableData)
local DungeonTableLoader = require(ReplicatedStorage.Shared.Config.DungeonTableLoader)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local MobMotionCodec = require(ReplicatedStorage.Shared.Util.MobMotionCodec)
local AnimationContractRules = require(ReplicatedStorage.Shared.Rules.AnimationContractRules)
local BossCombatFSM = require(ReplicatedStorage.Shared.Rules.BossCombatFSM)
local BossDropPreviewRules = require(ReplicatedStorage.Shared.Rules.BossDropPreviewRules)
local BossHitboxRules = require(ReplicatedStorage.Shared.Rules.BossHitboxRules)
local BossPoseRules = require(ReplicatedStorage.Shared.Rules.BossPoseRules)
local CombatFeelRules = require(ReplicatedStorage.Shared.Rules.CombatFeelRules)
local DungeonLayoutRules = require(ReplicatedStorage.Shared.Rules.DungeonLayoutRules)
local LegoMaterialUtil = require(ReplicatedStorage.Core.LegoMaterialUtil)
local LegoTerrainRules = require(ReplicatedStorage.Shared.Rules.LegoTerrainRules)
local EnvironmentPlacementRules = require(ReplicatedStorage.Shared.Rules.EnvironmentPlacementRules)
local EnvironmentProfiles = require(ReplicatedStorage.Shared.Config.EnvironmentProfiles)
local DungeonShrineRules = require(ReplicatedStorage.Shared.Rules.DungeonShrineRules)
local EnvironmentRules = require(ReplicatedStorage.Shared.Rules.EnvironmentRules)
local LobbyBroadcastRules = require(ReplicatedStorage.Shared.Rules.LobbyBroadcastRules)
local DataConfig = require(script.Parent.Parent.Core.DataConfig)
local VfxContractRules = require(ReplicatedStorage.Shared.Rules.VfxContractRules)
local PrefabContractRules = require(ReplicatedStorage.Shared.Rules.PrefabContractRules)
local PrefabRegistry = require(script.Parent.Parent.Core.PrefabRegistry)
local DungeonRuntimeDomain = require(script.Parent.Parent.Domain.DungeonRuntimeDomain)
local FieldMobDomain = require(script.Parent.Parent.Domain.FieldMobDomain)
local RequestGate = require(script.Parent.Parent.Domain.RequestGate)
local IdleLoopAdapter = require(script.Parent.IdleLoopAdapter)
local EquipmentRuntimeAdapter = require(script.Parent.EquipmentRuntimeAdapter)
local LobbyWhiteboxAdapter = require(script.Parent.LobbyWhiteboxAdapter)
local CheatRuntimeAdapter = require(script.Parent.CheatRuntimeAdapter)

local DungeonRuntimeAdapter = {}

-- Packed into one table so this ModuleScript stays under Luau's 200 local-register limit.
local C = {
	STEP_SEC = 0.1,
	SYNC_SEC = 0.5,
	BOSS_HIT_RADIUS = 8,
	CLIP_TIMINGS = require(ReplicatedStorage.Shared.Config.BossClipTimingConfig),
	ACTIVE_WINDOW_PATTERNS = {
		BasicAttack = true,
		N01 = true,
		N02 = true,
		N03 = true,
		N04 = true,
		N05 = true,
		N06 = true,
		N08 = true,
	} :: { [string]: boolean },
	ARENA_PERIMETER_SEGMENTS = 36,
	ARENA_WALL_HEIGHT = 13,
	DOOR_SEAL_OPEN_TRANSPARENCY = 0.92,
	BARRIER_PREFAB_NAME = "Prop_BossArenaBarrier",
	PART_ORDER = { "Tail" },
	BREAK_FX_NAME = "BreakFx",
	-- An intact Tail (1.45x) counts as a weak point; plain skinned-body hits use 1.0x.
	WEAK_POINT_MIN_MULT = 1.25,
	TAIL_SWAY_HZ = 2.6,
	TAIL_SWAY_RAD = math.rad(14),
	TAIL_SWEEP_SWAY_MULT = 2.4,
	USE_TEMP_COMBAT_PREFABS = false,
	LOBBY_RETURN = Vector3.new(0, 4, 28),
	-- placeBoss looks along +Z; yaw convention: forward = (-sin yaw, -cos yaw).
	BOSS_SPAWN_YAW = math.pi,
	-- Published Knockdown clips tilt the hips themselves, which would cancel the +90 deg face-down root pitch.
	-- An upright loop keeps the skinned body flat on the floor while its limbs paddle.
	-- Prefer dedicated In-Place flail loop (TASK-260); fall back to lively In-Place CrossJump/Knockdown_Loop instead of walking.
	KNOCKDOWN_BASE_CLIP = "Boss_Common_Knockdown_Flail_Loop",
	KNOCKDOWN_BASE_FALLBACKS = { "Boss_Idle_CrossJump", "Boss_Common_Knockdown_Loop", "Boss_AshWyvern_Knockdown_Loop" },
	KNOCKDOWN_BASE_CLIP_SPEED = 0.7105,
	KNOCKDOWN_LIFT_SETTLE_RATE = 1.5,
	-- Share of the lying half height kept between each bone and the floor while face down.
	KNOCKDOWN_BONE_CLEARANCE = {
		Root = 1.0,
		Chest = 1.0,
		HeadBase = 0.8,
		LeftShoulder = 0.5,
		RightShoulder = 0.5,
		LeftKnee = 0.35,
		RightKnee = 0.35,
		LeftAnkle = 0.25,
		RightAnkle = 0.25,
	} :: { [string]: number },
	TINT_STRENGTH = 0.35,
	BOSS_CLIP_MARKERS = { "Telegraph", "HitStart", "HitEnd", "MoveStart", "MoveEnd", "SFX" },
	BOSS_LOOPED_CLIP_SUFFIXES = {
		"_Idle",
		"_Walk",
		"_Chase",
		"_Loop",
		"_Tired",
		"_Orc",
		"_Warrior",
		"_CrossJump",
		"_SwingDance",
		"_Heavy",
		"_DumbbellCurl",
		"_BicepCurl",
		"_AirSquat",
		"_AirSquatBentArms",
		"_PushUp",
		"_Burpee",
		"_OverheadSquat",
		"_BackSquat",
		"_KettlebellSwing",
	},
	BOSS_PRELOAD_CLIPS = {
		"Boss_AshWyvern_Idle",
		"Boss_AshWyvern_Walk",
		"Boss_Pen_Idle",
		"Boss_Pen_Walk",
		"Boss_Gym_Idle_DumbbellCurl",
		"Boss_Gym_Intro_Flex",
		"Boss_Gym_Defeat_FallBack",
		"Boss_Gym_Comedy_ProteinDrink",
		"Boss_Common_Throw_Dumbbell",
		"Boss_Gym_Exercise_BicepCurl",
		"Boss_Gym_Exercise_AirSquat",
		"Boss_Gym_Exercise_AirSquatBentArms",
		"Boss_Gym_Exercise_PushUp",
		"Boss_Gym_Exercise_Burpee",
		"Boss_Gym_Exercise_OverheadSquat",
		"Boss_Gym_Exercise_BackSquat",
		"Boss_Gym_Exercise_KettlebellSwing",
		"Boss_AshWyvern_Death",
		"Boss_Idle_CrossJump",
		"Boss_Idle_SwingDance",
		"Boss_Common_Exhausted_Tired",
		"Boss_Common_Charge_Windup_Loop",
		"Boss_Common_Chase_Loop",
		"Boss_Common_Brake",
		"Boss_Common_Swipe_Left",
		"Boss_Common_Swipe_Right",
		"Boss_Common_Basic_Jab",
		"Boss_Common_Basic_RightCross",
		"Boss_Common_Basic_LeftHook",
		"Boss_Common_Basic_OneTwo",
		"Boss_Common_Basic_TwoHandSlam",
		"Boss_Common_Basic_OneTwoSlam",
		"Boss_Common_SkillCast",
		"Boss_Common_HeavySlam",
		"Boss_Common_LeapSlam",
		"Boss_Common_HitFlinch",
		"Boss_Common_PartBreak",
		"Boss_Common_Knockdown_Enter",
		"Boss_Common_Knockdown_Loop",
		"Boss_Common_Knockdown_Exit",
		"Boss_Common_Stun_Enter",
		"Boss_Common_Stun_Loop",
		"Boss_Common_Stun_Exit",
		"Boss_102_P002_Charge",
		"Boss_102_P002_TailBrokenStumble",
		"Boss_102_P015_BurstCast",
	},
	BARRIER_ACTIVE_COLOR = Color3.fromRGB(72, 24, 52),
	CYAN = Color3.fromRGB(6, 182, 212),
	DECK_COLOR = Color3.fromRGB(58, 64, 74),
	WALL_COLOR = Color3.fromRGB(42, 46, 54),
	AMBER = Color3.fromRGB(245, 158, 11),
	BODY_COLOR = Color3.fromRGB(72, 64, 58),
	HEAD_COLOR = Color3.fromRGB(92, 78, 68),
	TAIL_COLOR = Color3.fromRGB(90, 70, 62),
	BACK_COLOR = Color3.fromRGB(64, 56, 54),
	LEG_COLOR = Color3.fromRGB(78, 68, 60),
	GOLD = Color3.fromRGB(250, 204, 21),
	VIOLET = Color3.fromRGB(167, 94, 255),
	OBSIDIAN = Color3.fromRGB(22, 18, 28),
	SHACKLE_CYAN = Color3.fromRGB(34, 211, 238),
	MIST_COLOR = Color3.fromRGB(46, 24, 72),
	FIELD_COLOR = Color3.fromRGB(46, 82, 58),
	GUIDE_COLOR = Color3.fromRGB(122, 116, 104),
	STONE_COLOR = Color3.fromRGB(96, 90, 82),
	BORDER_GRASS = Color3.fromRGB(74, 122, 58),
	SPARK_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds",
	SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds",
	-- Telegraph timings further apart than this are re-synced to clients (server lag, mid-cast enrage).
	TELEGRAPH_RETIME_TOLERANCE_SEC = 0.2,
	-- Aim turns larger than about 2 degrees are re-sent while a telegraph is still tracking.
	TELEGRAPH_RESEND_AIM_COS = 0.9994,
	CORPSE_HOLD_SEC = 3.4,
	CORPSE_FADE_SEC = 1.0,
	-- Kept at least 4.4s so the 2.6s KO cutscene and post-KO dizzy linger always have a lying body.
	CORPSE_TOTAL_SEC = 4.4,
	DEATH_SLOWMO_SEC = 0.55,
	DEATH_SLOWMO_SPEED = 0.22,
	SEVERED_TAIL_LIFETIME_SEC = 12,
	SEVERED_TAIL_FADE_SEC = 2,
	PHASES_THAT_CANNOT_TURN = {
		Stunned = true,
		KnockedDown = true,
		PartBreak = true,
		Flinch = true,
		Dead = true,
	} :: { [string]: boolean },
	TINT_COLORS = {
		Crimson = Color3.fromRGB(239, 68, 68),
		Cyan = Color3.fromRGB(6, 182, 212),
		Amber = Color3.fromRGB(245, 158, 11),
	} :: { [string]: Color3 },
}

local Present = {}
Present.admission = require(script.Parent.ResourceAdmission)
Present.fieldReplication = require(ReplicatedStorage.Shared.Util.FieldReplication)
Present.fieldTicks = {} :: { [number]: number }
Present.tutorialRules = require(ReplicatedStorage.Shared.Rules.TutorialRules)
Present.stageRules = require(ReplicatedStorage.Shared.Rules.BossPatternStageRules)
Present.telegraphEvent = nil :: RemoteEvent?
Present.multiStage = require(ReplicatedStorage.Shared.Rules.BossMultiStageRules)
Present.hazardRules = require(ReplicatedStorage.Shared.Rules.BossHazardRules)
Present.gimmickRules = require(ReplicatedStorage.Shared.Rules.BossGimmickRules)
Present.comedyRules = require(ReplicatedStorage.Shared.Rules.BossGymComedyRules)
Present.telegraphVisualRules = require(ReplicatedStorage.Shared.Rules.TelegraphVisualRules)
Present.habitRules = require(ReplicatedStorage.Shared.Rules.BossNeutralHabitRules)
Present.justDodge = require(ReplicatedStorage.Shared.Rules.JustDodgeRules)
Present.bossReviveRules = require(ReplicatedStorage.Shared.Rules.BossReviveRules)
Present.monetizationRules = require(ReplicatedStorage.Shared.Rules.MonetizationRules)
Present.monetizationConfig = require(ReplicatedStorage.Shared.Config.MonetizationConfig)
Present.reviveInvulnUntil = {} :: { [number]: number }
Present.savedMovement = {} :: { [number]: { walkSpeed: number, jumpPower: number } }
Present.reviveSeqByUser = {} :: { [number]: number }
Present.timeoutSeq = 0
Present.timeoutNoticeByUser = {} :: { [number]: { seq: number, hpPct: number, expiresAt: number } }

type BreakFxPart = {
	part: BasePart,
	baseTransparency: number,
}

type BreakFxToggle = {
	instance: Instance,
	baseEnabled: boolean,
}

-- Restraint-seal VFX attached to a breakable part. Hidden (never resized) when the part breaks or the boss dies.
type BreakFxVisual = {
	container: Instance,
	parts: { BreakFxPart },
	toggles: { BreakFxToggle },
	shown: boolean,
}

type BreakVisual = {
	part: BasePart,
	baseTransparency: number,
	baseCanQuery: boolean,
	wasBroken: boolean,
	fx: BreakFxVisual?,
}

type SeveredDebrisVisual = {
	part: BasePart,
	spawnedAt: number,
	baseTransparency: number,
}

type TailMotor = {
	motor: Motor6D,
	restC0: CFrame,
}

type BodyVisual = {
	part: BasePart,
	baseTransparency: number,
	baseColor: Color3,
}

type FloorVisual = {
	model: Model,
	ownerUserId: number,
	layout: DungeonLayoutRules.FloorLayout,
	barrierParts: { BasePart },
	arenaWallParts: { BasePart },
	barrierPrefabParts: { BodyVisual },
	bossModel: Model?,
	bossRoot: BasePart?,
	bodyParts: { BodyVisual },
	coreBodyParts: { BasePart },
	pelvisPart: BasePart?,
	-- Several BaseParts may share one BreakPartId (e.g. Part_LegL / Part_LegR -> "Leg").
	breakParts: { [string]: { BreakVisual } },
	tailMotors: { TailMotor },
	nameGui: BillboardGui?,
	-- Server-authoritative telegraph judgment data. No Parts exist on the server; clients render it.
	activeStage: any,
	-- Members who already hold the active stage; anyone missing receives a SnapshotSync.
	stageViewers: { [number]: boolean },
	-- Phase 2/3 multi-stage cast (Tutorial, B1F..B3F). Legacy floors keep using activeStage.
	activePlan: any,
	planResetSeq: number,
	planCastId: number,
	lastPlayedCastSeq: number,
	lastPlayedStageId: number,
	recoveryIdleLatchedCastSeq: number,
	finishedOneShotKeys: { [string]: boolean },
	lastPlanVariant: string?,
	lastPlanCastId: number,
	planPatternTargetUserId: number?,
	planTargetByStageId: { [number]: number },
	planFeel: { hitstopSec: number?, cameraShakePreset: string? },
	spawnedStageIds: { [number]: boolean },
	firedStageIds: { [number]: boolean },
	endedStageIds: { [number]: boolean },
	activeHitWindowStageIds: { [number]: boolean },
	stageHitUsers: { [string]: boolean },
	firedDedupeHits: { [string]: boolean },
	firstCastUsedByPattern: { [string]: boolean },
	p047GroggyStartAt: number?,
	p047GroggyEndAt: number?,
	exhaustedStartAt: number?,
	exhaustedEndAt: number?,
	exhaustedCueSent: boolean,
	pendingWallCrashAt: number?,
	pendingWallCrashCastId: number?,
	lastWallCrashCastId: number,
	castHitUserCount: number,
	castWallCrashed: boolean,
	lastObservedTargetSide: { [number]: number },
	sameSideStrafeStreak: { [number]: number },
	activePlanMultipliers: DungeonRuntimeDomain.BossCastPlanMultipliers?,
	clipStartedAt: number,
	lastClipName: string?,
	p030GroggyState: any,
	p023SweepDir: number,
	cleanseFlowers: { [number]: { state: any, model: Model, fillFrame: Frame? } },
	egoMirrorModel: Model?,
	egoMirrorFillFrame: Frame?,
	egoMirrorInstanceId: number?,
	g03BarbellModel: Model?,
	g03BarbellInstanceId: number?,
	g03BarbellCastId: number?,
	g03BarbellPlatePairs: number?,
	g03BarbellHeld: boolean?,
	g03PreLaunchStages: { { resetSeq: number, castId: number, stageId: number } }?,
	g01ShakerModel: Model?,
	g01ShakerInstanceId: number?,
	g01ShakerLiquidStage: number?,
	g01ShakerHeld: boolean?,
	g01ShakerScale: number?,
	g04KettlebellModel: Model?,
	g04KettlebellInstanceId: number?,
	g04KettlebellHeld: boolean?,
	g04KettlebellScale: number?,
	g04KettlebellPrevX: number?,
	g04KettlebellPrevZ: number?,
	g04KettlebellHitUsers: { [number]: boolean }?,
	g04KettlebellFlightDamage: number?,
	g06TreadmillModel: Model?,
	g06TreadmillInstanceId: number?,
	g06TreadmillScale: number?,
	g06TreadmillSpeedTier: number?,
	g05PushUpMatModel: Model?,
	g05PushUpInstanceId: number?,
	g05PushUpMatScale: number?,
	g05BackPlateModels: { Model }?,
	g05BackPlateCount: number?,
	g07FoodModels: { [number]: Model }?,
	g07InstanceId: number?,
	g08PodiumModel: Model?,
	g08InstanceId: number?,
	g08PodiumScale: number?,
	comedyElevationY: number?,
	comedyPitchDeg: number?,
	knockdownKeepFallBack: boolean?,
	nextFlowerId: number,
	coverRocks: { any },
	coverRockModels: { Model },
	coverRocksExpireAt: number?,
	pendingCoverRockSpawn: boolean,
	arenaPillars: { any },
	arenaPillarModels: { Model },
	arenaPillarsExpireAt: number?,
	trackingDumbbells: { any },
	dumbbellModels: { [number]: Model },
	nextDumbbellId: number,
	bossWeakenUntil: number,
	bossWeakenMult: number,
	playedBossCues: { [string]: boolean },
	reflectCancelled: boolean,
	damageReductionAuraPart: Part?,
	reflectWindowStartAt: number?,
	reflectWindowEndAt: number?,
	reflectWindowStartClock: number?,
	reflectVfxSent: boolean,
	reflectShieldPart: Part?,
	burstHoldUntil: number?,
	burstStartAt: number?,
	invulnWindowStartAt: number?,
	invulnWindowEndAt: number?,
	invulnVfxSent: boolean,
	cloneModel: Model?,
	cloneExpireAt: number?,
	clonePivotY: number,
	cloneStartX: number,
	cloneStartZ: number,
	cloneDirX: number,
	cloneDirZ: number,
	cloneDashStartAt: number?,
	cloneDashEndAt: number?,
	cloneDashLength: number,
	stonePrisons: { [number]: { state: any, model: Model, fillFrame: Frame? } },
	nextPrisonId: number,
	activeSafeDome: any,
	safeDomeModel: Model?,
	chainTether: any,
	chainBeamParts: { Part },
	chainBaseDamage: number,
	spearBarrier: any,
	spearModel: Model?,
	spearFillFrame: Frame?,
	spearLabel: TextLabel?,
	spearLastHitByUser: { [number]: number },
	p008NextGazeMode: string,
	braziers: { any },
	brazierModels: { Model },
	chillByUser: { [number]: number },
	chillDebuffRemainingByUser: { [number]: number },
	frostPauseUntil: number?,
	frostBaseDamage: number,
	freezeIceBlocks: { { part: Part, expiresAt: number } },
	crossBoomerangs: { any },
	crossBoomerangModels: { [number]: Model },
	crossBoomerangSolo: boolean,
	frostShrinkStartAt: number?,
	frostShrinkModel: Model?,
	lastFrostShrinkTickAt: number,
	frostShrinkBaseDamage: number,
	movingSafeRing: any,
	movingSafeRingModel: Model?,
	p061Clones: {
		{
			model: Model,
			startX: number,
			startZ: number,
			dirX: number,
			dirZ: number,
			pivotY: number,
			dashStartAt: number?,
			dashEndAt: number?,
		}
	},
	lastApproachStepAt: number,
	leapArcStartAt: number?,
	leapArcEndAt: number?,
	leapStartX: number,
	leapStartZ: number,
	leapTargetX: number,
	leapTargetZ: number,
	leapPeakHeight: number,
	dashStartAt: number?,
	dashEndAt: number?,
	dashDurationSec: number?,
	dashStartX: number,
	dashStartZ: number,
	dashEndX: number,
	dashEndZ: number,
	hazardWorld: any,
	-- Client packet and impact data per hazardId, kept while the hazard is alive.
	liveHazards: { [number]: any },
	hazardViewers: { [number]: boolean },
	lastHazardStepAt: number?,
	bossVulnUntil: number,
	tutorialP045Used: boolean,
	prevPlayerPosByUser: { [number]: { x: number, z: number } },
	severedDebris: { SeveredDebrisVisual },
	bossDiedAt: number?,
	deathSlowMoActive: boolean,
	barrierShown: boolean?,
	-- Upright logical boss transform. Pose pitch/roll is layered on top each step so turning never accumulates tilt.
	bossX: number,
	bossRootY: number,
	bossFootOffset: number,
	bossLyingHalfHeight: number,
	bossBoneSolePadding: number,
	bossFootBones: { Bone },
	bossZ: number,
	bossYaw: number,
	-- os.clock() time before which the boss holds its facing after Recovery ends.
	turnLockedUntil: number?,
	-- True while the current KnockedDown came from a Tail break and owes GroggyExpose.
	tailBreakGroggy: boolean?,
	knockdownElapsed: number?,
	knockdownDuration: number?,
	knockdownSampledAt: number?,
	knockdownLying: number?,
	lastPlanStageCastSeq: number,
	lastPlanStageId: number?,
	lastMovedCastSeq: number,
	lastMovedDistInPattern: number,
	whiteboxBoss: boolean,
	riggedBoss: boolean,
	appliedTint: string,
	gateStatusLabel: TextLabel?,
	-- External gate/sign billboards hidden while the boss encounter is active (they bleed through the arena wall).
	gateSignGuis: { BillboardGui },
	-- Logical (10Hz domain tick) boss transform target and the smoothed 60Hz render transform.
	targetX: number,
	targetY: number,
	targetZ: number,
	targetYaw: number,
	targetPitchDeg: number,
	targetRollDeg: number,
	render: BossPoseRules.BossRenderTransform,
	snapRenderPending: boolean,
	lastBossResetSeq: number,
	gymProps: { Model },
	gymPropHideAt: number?,
	gymRoutine: string?,
	shrineState: DungeonShrineRules.ShrineState,
	shrineCrystal: BasePart?,
	shrineLight: PointLight?,
	shrinePrompt: ProximityPrompt?,
	shrineLabel: TextLabel?,
}

export type PlayerMobCleave = {
	attackerX: number,
	attackerZ: number,
	dirX: number,
	dirZ: number,
	range: number,
	halfAngleDeg: number,
	maxTargets: number,
	damage: number,
	eliteDamageMult: number?,
	weaponType: string?,
	isCritical: boolean,
	moveSlot: string,
	hitstopSec: number?,
	cameraShakePreset: string?,
	contactPos: Vector3?,
	fullChargeBuffTriggered: boolean?,
	fullChargeBuffMult: number?,
	isOverdriveFinish: boolean?,
}

export type PlayerBossHit = {
	attackerX: number?,
	attackerZ: number?,
	dirX: number?,
	dirZ: number?,
	range: number?,
	damage: number,
	stunDamage: number,
	knockdownDamage: number,
	partBreakDamage: number,
	partId: string?,
	weaponType: string?,
	isMaxChargeOrSpecial: boolean?,
	attackSerial: number?,
	attackStartedAt: number?,
	isCritical: boolean,
	moveSlot: string,
	hitstopSec: number?,
	cameraShakePreset: string?,
	contactPos: Vector3?,
	fullChargeBuffTriggered: boolean?,
	fullChargeBuffMult: number?,
	isOverdriveFinish: boolean?,
	isBurstWindow: boolean?,
	isWeakTail: boolean?,
	skillBonusTag: string?,
}

export type BossHitTarget = {
	resolvedPartId: string?,
	floor: number,
	pos: Vector3,
	hitPos: Vector3,
	bossRadius: number,
	phase: string?,
	damageState: string?,
	partBroken: boolean?,
	externalDamageMult: number?,
}

type PendingRespawn = {
	floor: number,
	ownerUserId: number,
	destination: string,
}

type DropPresentation = { nameKey: string, gradeId: number }

local started = false
local world: DungeonRuntimeDomain.DungeonWorldState? = nil
local dungeonData: DungeonTableLoader.LoadedDungeonData? = nil
local requestGate: RequestGate.RequestGate<number>? = nil
local actionEvent: RemoteEvent? = nil
local syncEvent: RemoteEvent? = nil
local mobMotionEvent: UnreliableRemoteEvent? = nil
local mobProjectileEvent: RemoteEvent? = nil
local fieldLootEvent: RemoteEvent? = nil
local lobbyDropBroadcastEvent: RemoteEvent? = nil
local broadcastMinGrade = 4
local cagePresentation: { [number]: DropPresentation } = {}
local itemPresentation: { [number]: DropPresentation } = {}
local accessoryNameKeys: { [number]: string } = {}
local broadcastBossDropsToLobby: (
	playerName: string,
	floorNumber: number,
	gear: { EquipmentRuntimeAdapter.GrantedGearDrop },
	cageEggIds: { number },
	items: { FieldMobDomain.ItemDrop }
) -> ()
local bossPreviewByFloor: { [number]: BossDropPreviewRules.BossEntrancePreview } = {}
local landmarkPromptConnections: { RBXScriptConnection } = {}
local returnToLobby: ((player: Player) -> ())? = nil
local openBossPreviewFor: ((player: Player) -> ())? = nil
local floorModels: { [number]: FloorVisual } = {}
local swarms: { [number]: FieldMobDomain.FloorMobSwarmState } = {}
local pendingRespawn: { [number]: PendingRespawn } = {}
local autoReturnTasks: { [number]: thread } = {}
local deathConnections: { [number]: RBXScriptConnection } = {}
local characterConnections: { [number]: RBXScriptConnection } = {}
local actionConnection: RBXScriptConnection? = nil
local addedConnection: RBXScriptConnection? = nil
local removingConnection: RBXScriptConnection? = nil
local heartbeatConnection: RBXScriptConnection? = nil
local promptConnection: RBXScriptConnection? = nil
local entryBlockDisconnect: (() -> ())? = nil
local stepAccumulator = 0
local syncAccumulator = 0
local rng = Random.new()

type BreakLayoutEntry = {
	partId: string,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
}

-- Whitebox hitboxes (boss looks along local -Z). Tail is the only breakable part.
local BREAK_LAYOUT: { BreakLayoutEntry } = {
	{
		partId = "Tail",
		name = "Part_Tail",
		size = Vector3.new(1.15, 0.85, 5.4),
		cframe = CFrame.new(0, 2.4, 3.6),
		color = C.TAIL_COLOR,
	},
}

local function loadCombatAdapter(): any
	return (require :: any)(script.Parent.CombatRuntimeAdapter)
end

local function setActiveFloor(player: Player, floorNumber: number)
	if player.Parent == nil then
		return
	end
	if floorNumber == 0 then
		Present.admission.left(player)
	end
	player:SetAttribute("ActiveDungeonFloor", floorNumber)
end

-- Defense and overheal shield live in CombatRuntimeAdapter. Callers that already ran
-- CheatRuntimeAdapter.resolveTakenDamage must pass alreadyCheatResolved so it is not applied twice.
local function takePlayerDamage(player: Player, damage: number, alreadyCheatResolved: boolean): number
	local apply = loadCombatAdapter().applyIncomingDamageToPlayer
	if type(apply) ~= "function" then
		if type(damage) == "number" and damage == damage and damage > 0 and damage < math.huge then
			return damage
		end
		return 0
	end
	local hpDamage = apply(player, damage, { alreadyCheatResolved = alreadyCheatResolved })
	if type(hpDamage) ~= "number" or hpDamage ~= hpDamage or hpDamage <= 0 or hpDamage >= math.huge then
		return 0
	end
	return hpDamage
end

local function isInvulnerable(userId: number, now: number): boolean
	local ask = loadCombatAdapter().isPlayerInvulnerable
	if type(ask) ~= "function" then
		return false
	end
	return ask(userId, now) == true
end

local function ensureRemote(parent: Instance, name: string): RemoteEvent
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("RemoteEvent") then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = parent
	return remote
end

local function ensureUnreliable(parent: Instance, name: string): UnreliableRemoteEvent
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("UnreliableRemoteEvent") then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local remote = Instance.new("UnreliableRemoteEvent")
	remote.Name = name
	remote.Parent = parent
	return remote
end

local function ensureFieldChannels()
	local folder = ReplicatedStorage:FindFirstChild(RemoteNames.Folder)
	if folder == nil or not folder:IsA("Folder") then
		return
	end
	mobMotionEvent = ensureUnreliable(folder, RemoteNames.MobMotionSync)
	mobProjectileEvent = ensureRemote(folder, RemoteNames.MobProjectileEvent)
	fieldLootEvent = ensureRemote(folder, RemoteNames.FieldLootNotify)
end

local function ensureRemotes(): (RemoteEvent, RemoteEvent)
	local existing = ReplicatedStorage:FindFirstChild(RemoteNames.Folder)
	local folder: Folder
	if existing ~= nil and existing:IsA("Folder") then
		folder = existing
	else
		if existing ~= nil then
			existing:Destroy()
		end
		folder = Instance.new("Folder")
		folder.Name = RemoteNames.Folder
		folder.Parent = ReplicatedStorage
	end
	lobbyDropBroadcastEvent = ensureRemote(folder, RemoteNames.LobbyDropBroadcast)
	Present.telegraphEvent = ensureRemote(folder, RemoteNames.BossTelegraphEvent)
	return ensureRemote(folder, RemoteNames.DungeonAction), ensureRemote(folder, RemoteNames.DungeonStateSync)
end

local function hitBroadcast(): RemoteEvent?
	local folder = ReplicatedStorage:FindFirstChild(RemoteNames.Folder)
	if folder == nil or not folder:IsA("Folder") then
		return nil
	end
	return ensureRemote(folder, RemoteNames.CombatHitBroadcast)
end

local function layoutFor(ownerUserId: number): DungeonLayoutRules.FloorLayout?
	local data = dungeonData
	local current = world
	if data == nil or current == nil then
		return nil
	end
	local runtime = current.floors[ownerUserId]
	if runtime == nil then
		return nil
	end
	if runtime.isTutorial == true then
		return Present.tutorialRules.toFloorLayout(runtime.originY)
	end
	local floorCfg = data.floorsByNumber[runtime.floor]
	if floorCfg == nil then
		return nil
	end
	return DungeonLayoutRules.computeFloorLayout(runtime.floor, runtime.originY, data.dungeonSizeStuds, {
		bossArenaDiameter = floorCfg.bossArenaDiameter,
		portalToBossDist = floorCfg.portalToBossDist,
		arenaShape = floorCfg.arenaShape,
	})
end

local function makePart(
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	parent: Instance,
	canCollide: boolean,
	material: Enum.Material?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = canCollide
	part.CanQuery = false
	part.CanTouch = false
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = if material ~= nil then material else Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function ensureAttachment(parent: BasePart, name: string, position: Vector3): Attachment
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("Attachment") then
		return existing
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.Position = position
	attachment.Parent = parent
	return attachment
end

local function rememberBody(visual: FloorVisual, part: BasePart)
	table.insert(visual.bodyParts, {
		part = part,
		baseTransparency = part.Transparency,
		baseColor = part.Color,
	})
end

local function makeFxPart(
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	transparency: number,
	shape: Enum.PartType?,
	container: Instance
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	if shape ~= nil then
		part.Shape = shape
	end
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Transparency = transparency
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = container
	return part
end

local function weldRigid(anchor: BasePart, follower: BasePart)
	local weld = Instance.new("Weld")
	weld.Name = "FxWeld"
	weld.Part0 = anchor
	weld.Part1 = follower
	weld.C0 = anchor.CFrame:ToObjectSpace(follower.CFrame)
	weld.C1 = CFrame.identity
	weld.Parent = follower
end

local function makeEmitter(
	parent: Instance,
	color: Color3,
	rate: number,
	lifetime: number,
	speed: number,
	sizeStart: number,
	sizeEnd: number,
	lightEmission: number,
	texture: string
): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "FxEmitter"
	emitter.Color = ColorSequence.new(color)
	emitter.Rate = rate
	emitter.Lifetime = NumberRange.new(lifetime * 0.7, lifetime)
	emitter.Speed = NumberRange.new(speed * 0.5, speed)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.LightEmission = lightEmission
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, sizeStart),
		NumberSequenceKeypoint.new(1, sizeEnd),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Texture = texture
	emitter.Parent = parent
	return emitter
end

-- Builds a hollow polygonal neon ring around `hub` in the local XZ plane (normal = +Y) or XY plane (normal = +Z).
local function buildHollowRing(
	hub: BasePart,
	namePrefix: string,
	radius: number,
	thickness: number,
	segments: number,
	color: Color3,
	transparency: number,
	inXYPlane: boolean,
	container: Instance
)
	local step = math.pi * 2 / segments
	local segLength = 2 * radius * math.sin(step * 0.5) * 1.12
	for index = 1, segments do
		local angle = (index - 0.5) * step
		local localCf: CFrame
		if inXYPlane then
			localCf = CFrame.new(math.cos(angle) * radius, math.sin(angle) * radius, 0)
				* CFrame.Angles(0, 0, angle + math.pi * 0.5)
		else
			localCf = CFrame.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
				* CFrame.Angles(0, -angle + math.pi * 0.5, 0)
		end
		local seg = makeFxPart(
			namePrefix .. index,
			Vector3.new(segLength, thickness, thickness),
			hub.CFrame * localCf,
			color,
			Enum.Material.Neon,
			transparency,
			nil,
			container
		)
		weldRigid(hub, seg)
	end
end

-- Compact hollow cyan/violet shackle rings encircling the tail with drifting dark mist.
local function buildTailShackle(anchor: BasePart, container: Instance)
	local size = anchor.Size
	local radius = math.clamp(math.max(size.X, size.Y) * 0.56, 0.42, 1.05)
	local ringSpan = math.min(size.Z * 0.22, 0.35)
	local rings = { { z = -ringSpan, color = C.SHACKLE_CYAN }, { z = ringSpan, color = C.VIOLET } }
	for index, spec in rings do
		local ringHub = makeFxPart(
			"ShackleHub" .. index,
			Vector3.new(0.15, 0.15, 0.15),
			anchor.CFrame * CFrame.new(0, 0, spec.z),
			spec.color,
			Enum.Material.Neon,
			1,
			nil,
			container
		)
		weldRigid(anchor, ringHub)
		buildHollowRing(ringHub, "ShackleArc" .. index .. "_", radius, 0.13, 6, spec.color, 0.15, true, container)
		local lock = makeFxPart(
			"ShackleLock" .. index,
			Vector3.new(0.28, 0.28, 0.28),
			anchor.CFrame * CFrame.new(0, -radius, spec.z),
			C.OBSIDIAN,
			Enum.Material.Metal,
			0,
			nil,
			container
		)
		weldRigid(anchor, lock)
	end
	local hub = makeFxPart(
		"MistHub",
		Vector3.new(0.2, 0.2, 0.2),
		anchor.CFrame,
		C.MIST_COLOR,
		Enum.Material.SmoothPlastic,
		1,
		nil,
		container
	)
	weldRigid(anchor, hub)
	makeEmitter(hub, C.MIST_COLOR, 10, 1.3, 0.6, 0.7, 1.8, 0, C.SMOKE_TEXTURE)
	local light = Instance.new("PointLight")
	light.Name = "ShackleLight"
	light.Color = C.SHACKLE_CYAN
	light.Range = 6
	light.Brightness = 1.2
	light.Parent = hub
end

local function isFxToggle(instance: Instance): boolean
	return instance:IsA("ParticleEmitter") or instance:IsA("Beam") or instance:IsA("Light")
end

-- Records the base transparency / enabled state of every ornamental instance under (and including) a BreakFx root.
local function collectBreakFx(container: Instance): BreakFxVisual
	local fx: BreakFxVisual = {
		container = container,
		parts = {},
		toggles = {},
		shown = true,
	}
	local function record(instance: Instance)
		if instance:IsA("BasePart") then
			instance.CanCollide = false
			instance.CanQuery = false
			instance.CanTouch = false
			instance.Massless = true
			table.insert(fx.parts, { part = instance, baseTransparency = instance.Transparency })
		elseif isFxToggle(instance) then
			table.insert(fx.toggles, { instance = instance, baseEnabled = (instance :: any).Enabled == true })
		end
	end
	record(container)
	for _, descendant in container:GetDescendants() do
		record(descendant)
	end
	return fx
end

local function findSealPrefab(style: string): Instance?
	local vfxName = VfxContractRules.resolveBossSealVfx(style)
	if vfxName == nil then
		return nil
	end
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local vfxFolder = if assets ~= nil then assets:FindFirstChild("VFX") else nil
	return if vfxFolder ~= nil then vfxFolder:FindFirstChild(vfxName) else nil
end

local function mountSealPrefab(source: Instance, anchor: BasePart): Instance
	local clone = source:Clone()
	clone.Name = C.BREAK_FX_NAME
	if clone:IsA("Model") then
		clone:PivotTo(anchor.CFrame)
		local primary = clone.PrimaryPart or clone:FindFirstChildWhichIsA("BasePart", true)
		if primary ~= nil then
			weldRigid(anchor, primary)
		end
		for _, descendant in clone:GetDescendants() do
			if descendant:IsA("BasePart") then
				descendant.Anchored = false
				if descendant ~= primary then
					weldRigid(primary or anchor, descendant)
				end
			end
		end
	elseif clone:IsA("BasePart") then
		clone.CFrame = anchor.CFrame
		clone.Anchored = false
		weldRigid(anchor, clone)
	end
	clone.Parent = anchor
	return clone
end

-- Attaches (or adopts) the restraint-seal VFX for one breakable part. Never resizes the part.
local function attachBreakFx(anchor: BasePart, config: BossCombatFSM.BossPartConfig): BreakFxVisual?
	local style = config.breakFxStyle
	if config.breakThresholdRatio <= 0 or style == nil or style == "" or style == "None" then
		return nil
	end
	local authored = anchor:FindFirstChild(C.BREAK_FX_NAME)
	if authored ~= nil then
		return collectBreakFx(authored)
	end
	local prefab = findSealPrefab(style)
	if prefab ~= nil then
		return collectBreakFx(mountSealPrefab(prefab, anchor))
	end

	local container = Instance.new("Folder")
	container.Name = C.BREAK_FX_NAME
	if style == "TailShackle" then
		buildTailShackle(anchor, container)
	else
		container:Destroy()
		return nil
	end
	container.Parent = anchor
	return collectBreakFx(container)
end

local function rememberBreak(visual: FloorVisual, part: BasePart, partId: string, config: BossCombatFSM.BossPartConfig?)
	part.CanCollide = false
	part.CanQuery = true
	-- Replicated to clients so the 3D overlap scan can read live broken state without extra Remote traffic.
	part:SetAttribute("PartBroken", false)
	local entries = visual.breakParts[partId]
	if entries == nil then
		entries = {}
		visual.breakParts[partId] = entries
	end
	local entry: BreakVisual = {
		part = part,
		baseTransparency = part.Transparency,
		baseCanQuery = part.CanQuery,
		wasBroken = false,
		fx = if config and not part.Name:match("^Tail_") then attachBreakFx(part, config) else nil,
	}
	table.insert(entries :: { BreakVisual }, entry)
end

local function isBreakTagged(visual: FloorVisual, part: BasePart): boolean
	for _, entries in visual.breakParts do
		for _, entry in entries do
			if entry.part == part then
				return true
			end
		end
	end
	return false
end

local function applyPartAttributes(part: BasePart, config: BossCombatFSM.BossPartConfig)
	part:SetAttribute("HitZone", config.hitZone)
	part:SetAttribute("HitZoneMult", config.hitZoneMult)
	part:SetAttribute("BreakPartId", config.breakPartId)
	part:SetAttribute("BreakThresholdRatio", config.breakThresholdRatio)
	part.CanCollide = false
	part.CanQuery = true
end

local function placeBoss(model: Model, root: BasePart, layout: DungeonLayoutRules.FloorLayout, rootY: number?)
	model.PrimaryPart = root
	model.WorldPivot = root.CFrame
	local spawn = layout.bossSpawn
	local y = if rootY ~= nil then rootY else spawn.y
	local origin = Vector3.new(spawn.x, y, spawn.z)
	model:PivotTo(CFrame.lookAt(origin, origin + Vector3.new(0, 0, 8)))
	root.Anchored = true
	root.CanCollide = false
end

-- Syncs target + render transforms to the freshly placed boss so it never glides in from a stale position.
local function snapBossRenderState(visual: FloorVisual)
	visual.targetX = visual.bossX
	visual.targetY = visual.bossRootY
	visual.targetZ = visual.bossZ
	visual.targetYaw = visual.bossYaw
	visual.targetPitchDeg = 0
	visual.targetRollDeg = 0
	visual.render = {
		x = visual.targetX,
		y = visual.targetY,
		z = visual.targetZ,
		yaw = visual.targetYaw,
		pitchDeg = 0,
		rollDeg = 0,
	}
	visual.snapRenderPending = false
end

local function addHumanoid(model: Model)
	-- Avatar Auto-Setup models already carry a Humanoid with default nameplates; always silence them.
	local existing = model:FindFirstChildOfClass("Humanoid")
	local humanoid: Humanoid
	if existing ~= nil then
		humanoid = existing
	else
		humanoid = Instance.new("Humanoid")
		humanoid.Name = "Humanoid"
		humanoid.MaxHealth = 100000
		humanoid.Health = 100000
		humanoid.Parent = model
	end
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.NameDisplayDistance = 0
	humanoid.HealthDisplayDistance = 0
	humanoid.BreakJointsOnDeath = false
end

local function buildWhiteboxBoss(
	visual: FloorVisual,
	monster: DungeonTableLoader.MonsterConfig,
	parts: { BossCombatFSM.BossPartConfig }
): Model
	local model = Instance.new("Model")
	model.Name = string.gsub(monster.prefabName, "/", "_")
	model:SetAttribute("PrefabName", monster.prefabName)

	local root =
		makePart("HumanoidRootPart", Vector3.new(3.2, 2.1, 2.2), CFrame.new(0, 3.2, 0), C.BODY_COLOR, model, false)
	root.Transparency = 1

	local torso = makePart(
		"Torso",
		Vector3.new(4.6, 3.3, 2.6),
		CFrame.new(0, 3.4, -0.45) * CFrame.Angles(math.rad(32), 0, 0),
		C.BODY_COLOR,
		model,
		false
	)
	torso.CanQuery = true
	rememberBody(visual, torso)

	-- Visual-only spine linking the torso to the raised dorsal hump so the whitebox Back does not float.
	local spine =
		makePart("SpineRidge", Vector3.new(1.0, 1.6, 1.6), CFrame.new(0, 6.1, 0.2), C.BODY_COLOR, model, false)
	rememberBody(visual, spine)

	local configsById: { [string]: BossCombatFSM.BossPartConfig } = {}
	for _, config in parts do
		configsById[config.breakPartId] = config
	end
	for _, partId in C.PART_ORDER do
		local config = configsById[partId]
		for _, layout in BREAK_LAYOUT do
			if layout.partId == partId then
				local part = makePart(layout.name, layout.size, layout.cframe, layout.color, model, false)
				if config ~= nil then
					applyPartAttributes(part, config)
				else
					part.CanQuery = true
					part:SetAttribute("BreakPartId", partId)
				end
				rememberBreak(visual, part, partId, config)
			end
		end
	end

	ensureAttachment(root, "VFX_Origin", Vector3.new(0, 1.2, -1.4))
	ensureAttachment(root, "UI_Overhead", Vector3.new(0, 5.4, 0))
	addHumanoid(model)
	visual.nameGui = nil
	visual.bossRoot = root
	visual.bossModel = model
	visual.whiteboxBoss = true
	placeBoss(model, root, visual.layout)
	snapBossRenderState(visual)
	model:SetAttribute("BossCoreRadius", BossPoseRules.computeBossCoreRadius(nil))
	model:SetAttribute("IsBoss", true)
	model:SetAttribute("BossInstanceId", visual.model:GetAttribute("EncounterId"))
	game:GetService("CollectionService"):AddTag(model, "BossArenaModel")
	model.Parent = visual.model
	return model
end

local function attachmentInside(model: Model, attachment: Attachment?): boolean
	return attachment ~= nil and (attachment == model or attachment:IsDescendantOf(model))
end

local function hasValidJoint(model: Model, part: BasePart): boolean
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("Motor6D") and descendant.Enabled then
			local p0 = descendant.Part0
			local p1 = descendant.Part1
			if
				p0 ~= nil
				and p1 ~= nil
				and p0 ~= p1
				and (p0 == part or p1 == part)
				and p0:IsDescendantOf(model)
				and p1:IsDescendantOf(model)
			then
				return true
			end
		elseif descendant:IsA("RigidConstraint") and descendant.Enabled then
			local a0 = descendant.Attachment0
			local a1 = descendant.Attachment1
			if attachmentInside(model, a0) and attachmentInside(model, a1) then
				local parent0 = if a0 ~= nil then a0.Parent else nil
				local parent1 = if a1 ~= nil then a1.Parent else nil
				if parent0 == part or parent1 == part then
					return true
				end
			end
		end
	end
	return false
end

local function hasRigJoints(model: Model): boolean
	if model:FindFirstChildOfClass("HumanoidRigDescription") ~= nil then
		return true
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("Bone") or descendant:IsA("AnimationConstraint") or descendant:IsA("Motor6D") then
			return true
		end
	end
	return false
end

local function firstBoneMeshPart(model: Model): MeshPart?
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("MeshPart") then
			for _, child in descendant:GetDescendants() do
				if child:IsA("Bone") then
					return descendant
				end
			end
		end
	end
	return nil
end

local function resolveBossRoot(model: Model): BasePart?
	local named = model:FindFirstChild("HumanoidRootPart", true)
	if named ~= nil and named:IsA("BasePart") then
		return named
	end
	if model.PrimaryPart ~= nil then
		return model.PrimaryPart
	end
	return firstBoneMeshPart(model)
end

local function ensureAnimationController(model: Model)
	local animCtrl = model:FindFirstChildWhichIsA("AnimationController")
	if animCtrl == nil then
		animCtrl = Instance.new("AnimationController")
		animCtrl.Name = "AnimationController"
		animCtrl.Parent = model
	end
	if animCtrl:FindFirstChildWhichIsA("Animator") == nil then
		local animator = Instance.new("Animator")
		animator.Parent = animCtrl
	end
end

local function collectBreakPartMatches(model: Model, breakPartId: string): { BasePart }
	local matches: { BasePart } = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant:GetAttribute("BreakPartId") == breakPartId then
			table.insert(matches, descendant)
		end
	end
	if #matches == 0 and breakPartId == "Tail" then
		for _, descendant in model:GetDescendants() do
			if descendant:IsA("BasePart") and (descendant.Name == "Tail" or descendant.Name == "Part_Tail") then
				table.insert(matches, descendant)
			end
		end
	end
	return matches
end

local function cleanupBrokenWeldConstraints(model: Model)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("WeldConstraint") and (descendant.Part0 == nil or descendant.Part1 == nil) then
			descendant:Destroy()
		end
	end
end

local function clearWeldJointsFor(model: Model, part: BasePart)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("WeldConstraint") or descendant:IsA("Weld") then
			local joint = descendant :: any
			if joint.Part0 == part or joint.Part1 == part then
				descendant:Destroy()
			end
		end
	end
end

local function bindBreakPartJoint(hostPart: BasePart, part: BasePart)
	local motor = Instance.new("Motor6D")
	motor.Name = "BreakPartJoint"
	motor.Part0 = hostPart
	motor.Part1 = part
	motor.C0 = hostPart.CFrame:ToObjectSpace(part.CFrame)
	motor.C1 = CFrame.identity
	motor.Parent = part
end

local function resolveBreakPartHost(model: Model, root: BasePart, part: BasePart, breakPartId: string): BasePart
	local parent = part.Parent
	local parentName: string? = nil
	if parent ~= nil and parent:IsA("BasePart") and parent ~= part and parent ~= root then
		parentName = parent.Name
		return parent
	end
	local candidates = BossPoseRules.resolveBreakPartHostCandidates(breakPartId, part.Name, parentName)
	for _, candidateName in candidates do
		local found = model:FindFirstChild(candidateName, true)
		if found ~= nil and found:IsA("BasePart") and found ~= part and found ~= root then
			return found
		end
	end
	return root
end

local function xzHalfExtent(part: BasePart): number
	return math.max(part.Size.X, part.Size.Z) * 0.5
end

-- Prefer LowerTorso (player stands at pelvis/waist), blended with UpperTorso * 0.9 so oversized chests still clear.
local function measureTorsoHalfExtent(model: Model): number?
	local lower = model:FindFirstChild("LowerTorso", true)
	if lower == nil or not lower:IsA("BasePart") then
		lower = model:FindFirstChild("Torso", true)
	end
	local upper = model:FindFirstChild("UpperTorso", true)
	local lowerHalf = 0
	local upperHalf = 0
	if lower ~= nil and lower:IsA("BasePart") then
		lowerHalf = xzHalfExtent(lower)
	end
	if upper ~= nil and upper:IsA("BasePart") then
		upperHalf = xzHalfExtent(upper)
	end
	local blended = math.max(lowerHalf, upperHalf * 0.9)
	if blended > 0 then
		return blended
	end
	local rigDesc = model:FindFirstChildOfClass("HumanoidRigDescription")
	local root = model.PrimaryPart
	if rigDesc ~= nil and root ~= nil then
		return BossPoseRules.computeSkinnedBossTorsoHalfExtent(root.Size.X, root.Size.Z)
	end
	return nil
end

local function measureLyingHalfHeight(model: Model, bodyBoxSize: Vector3, footOffset: number): number
	local sum = 0
	local count = 0
	for _, torsoName in { "LowerTorso", "UpperTorso", "Torso" } do
		local torso = model:FindFirstChild(torsoName, true)
		if torso ~= nil and torso:IsA("BasePart") then
			sum += math.min(torso.Size.X, torso.Size.Z) * 0.5 * BossPoseRules.CORE_SURFACE_FILL
			count += 1
		end
	end
	local estimate = if count > 0
		then sum / count
		else math.min(bodyBoxSize.X, bodyBoxSize.Z) * 0.35 * BossPoseRules.CORE_SURFACE_FILL
	return math.clamp(estimate, 0.5, footOffset)
end

local function collectCoreTorsoParts(model: Model): ({ BasePart }, BasePart?)
	local coreParts: { BasePart } = {}
	local pelvis: BasePart? = nil
	for _, torsoName in { "LowerTorso", "UpperTorso", "Torso" } do
		local found = model:FindFirstChild(torsoName, true)
		if found ~= nil and found:IsA("BasePart") then
			table.insert(coreParts, found)
			if pelvis == nil and (torsoName == "LowerTorso" or torsoName == "Torso") then
				pelvis = found
			end
		end
	end
	if pelvis == nil and #coreParts > 0 then
		pelvis = coreParts[1]
	end
	return coreParts, pelvis
end

local function adoptPrefab(
	visual: FloorVisual,
	model: Model,
	monster: DungeonTableLoader.MonsterConfig,
	parts: { BossCombatFSM.BossPartConfig }
): Model
	model.Name = string.gsub(monster.prefabName, "/", "_")
	model:SetAttribute("PrefabName", monster.prefabName)
	local root = resolveBossRoot(model)
	if root == nil then
		warn("[Dungeon] Boss prefab missing HumanoidRootPart; using whitebox")
		model:Destroy()
		return buildWhiteboxBoss(visual, monster, parts)
	end
	root:SetAttribute("BossScale", model:GetAttribute("BossScale"))
	local rigDesc = model:FindFirstChildOfClass("HumanoidRigDescription")
	local animCtrl = model:FindFirstChildWhichIsA("AnimationController")
	-- Tripo/GLB skinned meshes often carry a -90° X PivotOffset; reset before measuring or placing.
	root.PivotOffset = CFrame.identity
	model.PrimaryPart = root
	if model:FindFirstChild("VFX_Origin", true) == nil then
		ensureAttachment(root, "VFX_Origin", Vector3.zero)
	end
	-- Measure the rigged body bounds before attaching BreakFx so feet sit flush on BossArenaPlate at any Scale.
	local bodyBoxCf, bodyBoxSize = model:GetBoundingBox()
	model:SetAttribute("GymBodyHeight", bodyBoxSize.Y)
	local bodyMinY = bodyBoxCf.Position.Y - bodyBoxSize.Y * 0.5
	local bodyMaxY = bodyBoxCf.Position.Y + bodyBoxSize.Y * 0.5
	local footOffset = math.max(0.5, root.Position.Y - bodyMinY)
	visual.bossFootOffset = footOffset
	visual.bossLyingHalfHeight = measureLyingHalfHeight(model, bodyBoxSize, footOffset)
	-- Added after measuring so the enlarged hit volume never shifts foot or body measurements.
	require(script.Parent.GymTailAssets)(model)
	local footBones: { Bone } = {}
	local solePadding = 0
	if rigDesc ~= nil then
		local seenBones: { [Bone]: boolean } = {}
		local function addFootBone(candidate: Instance?)
			if candidate ~= nil and candidate:IsA("Bone") and not seenBones[candidate] then
				seenBones[candidate] = true
				table.insert(footBones, candidate)
			end
		end
		addFootBone((rigDesc :: any).LeftAnkle)
		addFootBone((rigDesc :: any).RightAnkle)
		for _, descendant in model:GetDescendants() do
			if descendant:IsA("Bone") then
				local lower = string.lower(descendant.Name)
				if string.find(lower, "toe", 1, true) ~= nil or string.find(lower, "foot", 1, true) ~= nil then
					addFootBone(descendant)
				end
			end
		end
		local restMinBoneY = math.huge
		for _, bone in footBones do
			local boneY = bone.WorldPosition.Y
			if boneY < restMinBoneY then
				restMinBoneY = boneY
			end
		end
		if restMinBoneY < math.huge then
			solePadding = math.max(0, restMinBoneY - bodyMinY)
		end
	end
	visual.bossFootBones = footBones
	visual.bossBoneSolePadding = solePadding
	visual.bossRootY = visual.layout.originY + 0.06 + footOffset
	visual.coreBodyParts, visual.pelvisPart = collectCoreTorsoParts(model)
	visual.riggedBoss = hasRigJoints(model)
	cleanupBrokenWeldConstraints(model)

	local overhead = model:FindFirstChild("UI_Overhead", true)
	if overhead == nil or not overhead:IsA("Attachment") then
		overhead = ensureAttachment(root, "UI_Overhead", Vector3.new(0, (bodyMaxY - root.Position.Y) + 1.2, 0))
	else
		-- R15 Humanoid AutomaticScaling overwrites Attachment.Position with OriginalPosition (0,0,0) on spawn.
		local originalPos = overhead:FindFirstChild("OriginalPosition")
		if originalPos ~= nil then
			originalPos:Destroy()
		end
		if overhead.WorldPosition.Y < bodyMaxY + 0.4 then
			-- Lift any low/torso-level UI_Overhead above the ears/head regardless of model Scale.
			overhead.Parent = root
			overhead.Position = Vector3.new(0, math.max(5.5, (bodyMaxY - root.Position.Y) + 1.2), 0)
		end
	end
	if root.Transparency < 0.99 then
		root.CanQuery = true
		root.CanCollide = false
		rememberBody(visual, root)
	end
	for _, config in parts do
		local tagged = false
		-- Collect ALL descendants sharing this BreakPartId; Tail also matches a part named Tail / Part_Tail.
		for _, descendant in collectBreakPartMatches(model, config.breakPartId) do
			applyPartAttributes(descendant, config)
			descendant.Massless = true
			if descendant ~= root then
				descendant.Anchored = false
				-- Preserve authored Motor6Ds and RigidConstraints (Boss1 Tail -> mixamorig:Hips Bone).
				if not hasValidJoint(model, descendant) then
					clearWeldJointsFor(model, descendant)
					local hostPart = resolveBreakPartHost(model, root, descendant, config.breakPartId)
					bindBreakPartJoint(hostPart, descendant)
				end
			end
			rememberBreak(visual, descendant, config.breakPartId, config)
			tagged = true
		end
		if not tagged then
			warn("[Dungeon] Boss prefab missing BreakPartId " .. config.breakPartId)
		end
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant ~= root and not isBreakTagged(visual, descendant) then
			if type(descendant:GetAttribute("BreakPartId")) ~= "string" then
				-- Seal VFX parts (inside BreakFx) are not boss body surfaces.
				if descendant:FindFirstAncestor(C.BREAK_FX_NAME) == nil then
					descendant.CanCollide = false
					rememberBody(visual, descendant)
				end
			end
		end
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("Motor6D") and string.find(string.lower(descendant.Name), "tail", 1, true) ~= nil then
			table.insert(visual.tailMotors, { motor = descendant, restC0 = descendant.C0 })
		end
	end
	if rigDesc == nil and animCtrl == nil then
		addHumanoid(model)
	else
		ensureAnimationController(model)
	end
	visual.nameGui = nil
	visual.bossRoot = root
	visual.bossModel = model
	placeBoss(model, root, visual.layout, visual.bossRootY)
	snapBossRenderState(visual)
	AnimationDriver.preloadClipsAsync(C.BOSS_PRELOAD_CLIPS, model)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("MeshPart") then
			-- Back-face culled holes appear at Blender tail-split / Avatar Setup seams otherwise.
			descendant.DoubleSided = true
		end
	end
	model:SetAttribute("BossCoreRadius", BossPoseRules.computeBossCoreRadius(footOffset, measureTorsoHalfExtent(model)))
	model:SetAttribute("BossInstanceId", visual.model:GetAttribute("EncounterId"))
	game:GetService("CollectionService"):AddTag(model, "BossArenaModel")
	model:SetAttribute("IsBoss", true)
	model.Parent = visual.model
	return model
end

local function resolveRuntimeBossMonsterId(
	data: DungeonTableLoader.LoadedDungeonData,
	floorCfg: DungeonTableLoader.FloorConfig,
	isTutorial: boolean?
): number
	return Present.tutorialRules.resolveBossMonsterId(
		isTutorial,
		floorCfg.bossMonsterId,
		data.monstersById[Present.tutorialRules.BOSS_MONSTER_ID] ~= nil
	)
end

local function buildBoss(visual: FloorVisual, floorNumber: number, isTutorial: boolean?)
	local data = dungeonData
	if data == nil then
		return
	end
	local floorCfg = data.floorsByNumber[floorNumber]
	if floorCfg == nil then
		return
	end
	local bossMonsterId = resolveRuntimeBossMonsterId(data, floorCfg, isTutorial)
	local monster = data.monstersById[bossMonsterId]
	if monster == nil then
		return
	end
	local parts = data.bossPartsByMonsterId[bossMonsterId] or {}
	local resolvedPath =
		PrefabContractRules.resolveCombatPrefabPath("Boss", monster.prefabName, C.USE_TEMP_COMBAT_PREFABS)
	local prefab = PrefabRegistry.clone(resolvedPath, "Boss")
	if prefab == nil and (resolvedPath == "Stage14/Boss" or resolvedPath == "Stage15/Boss") then
		prefab = PrefabRegistry.clone("Stage13/Boss", "Boss") or PrefabRegistry.clone("Stage1/Boss", "Boss")
	end
	if prefab ~= nil then
		require(ReplicatedStorage.Core.BossVisual).applyArena(prefab, floorNumber, isTutorial == true, bossMonsterId)
		adoptPrefab(visual, prefab, monster, parts)
	else
		buildWhiteboxBoss(visual, monster, parts)
	end
end

type IslandPalette = {
	floor: Color3,
	path: Color3,
	wall: Color3,
	water: Color3,
	mountain: Color3,
	volcanic: boolean,
	green: boolean,
	biome: string,
	floorMatVariant: string,
	waves: string,
}

function Present.islandPalette(
	layout: DungeonLayoutRules.FloorLayout,
	cfg: DungeonTableLoader.FloorConfig?
): IslandPalette
	local biome = EnvironmentRules.resolveBiomeId(layout.floor)
	local function rgb(hex: string?, fallback: string): Color3
		local color =
			LegoTerrainRules.parseHexColor(hex, LegoTerrainRules.parseHexColor(fallback, { r = 0, g = 0, b = 0 }))
		return Color3.fromRGB(color.r, color.g, color.b)
	end
	local waves = "rbxassetid://112673744194176"
	for _, row in TableData.rows("ConstDataSheet") do
		if row.Key == "CartoonWaterTextureId" and LegoTerrainRules.isValidAssetUri(row.Value) then
			waves = row.Value
		end
	end
	local variant = cfg and cfg.floorMatVariant
	return {
		floor = rgb(cfg and cfg.floorColorHex, "#49BA4E"),
		path = rgb(cfg and cfg.pathAccentColorHex, "#C79B68"),
		wall = rgb(cfg and cfg.wallColorHex, "#A9B4C2"),
		water = rgb(cfg and cfg.waterColorHex, "#38C6F4"),
		mountain = rgb(cfg and cfg.mountainColorHex, "#3EA654"),
		volcanic = biome == "VolcanicDepths",
		green = biome == "ForestCavern" or biome == "MossyMire",
		biome = biome,
		floorMatVariant = if variant and string.find(variant, "%S") then variant else "WH_ForestGrass",
		waves = waves,
	}
end

function Present.applySurface(part: BasePart, palette: IslandPalette, role: LegoTerrainRules.SurfaceRole)
	LegoMaterialUtil.applyBiomeSurface(part, LegoTerrainRules.resolveSurfaceMaterial(palette.floorMatVariant, role))
end

function Present.tileFace(part: BasePart, _face: Enum.NormalId, id: string, _water: boolean)
	LegoMaterialUtil.applyCartoonWater(part, id)
end

function Present.brick(
	parent: Model,
	name: string,
	cf: CFrame,
	size: Vector3,
	color: Color3,
	palette: IslandPalette
): Part
	local part = makePart(name, size, cf, color, parent, true)
	part.CanQuery = true
	Present.applySurface(part, palette, "Wall")
	return part
end

local function buildBarrier(visual: FloorVisual, palette: IslandPalette, scenery: Model)
	local layout = visual.layout
	local center = layout.bossArenaCenter
	local gateName = LegoTerrainRules.resolveBossGatePrefabName(palette.biome)
	local profile = if not scenery:GetAttribute("EnvironmentTutorial") and Present.environmentSource(gateName)
		then EnvironmentProfiles.get(gateName)
		else nil
	local pier = if profile and profile.boxes[1] then math.abs(profile.boxes[1].x) else nil
	local segments =
		DungeonLayoutRules.computeArenaPerimeter(layout, C.ARENA_PERIMETER_SEGMENTS, C.ARENA_WALL_HEIGHT, pier)
	-- Authored barrier prefab is the sealed-door visual. Rock segments stay solid at every doorway gap.
	local prefab = PrefabRegistry.clone(C.BARRIER_PREFAB_NAME, "Landmark", { anchored = true })
	if prefab ~= nil then
		prefab:PivotTo(CFrame.new(center.x, layout.originY, center.z))
		for _, descendant in prefab:GetDescendants() do
			if descendant:IsA("BasePart") then
				descendant.CanCollide = false
				table.insert(visual.barrierPrefabParts, {
					part = descendant,
					baseTransparency = descendant.Transparency,
					baseColor = descendant.Color,
				})
				descendant.Transparency = 1
			end
		end
		prefab.Parent = visual.model
	end
	local hasPrefab = prefab ~= nil
	local wallIndex = 0
	for _, segment in segments do
		-- Split doorway halves share the face normal even when their centers are offset.
		local outward = Vector3.new(math.cos(segment.angleRad), 0, math.sin(segment.angleRad))
		local pos = Vector3.new(segment.center.x, segment.center.y, segment.center.z)
		local placed = CFrame.lookAt(pos, pos - outward)
		if segment.kind == "Wall" then
			wallIndex += 1
			local wall = Present.brick(
				scenery,
				segment.name,
				placed,
				Vector3.new(segment.sizeX, segment.sizeY, segment.sizeZ),
				palette.wall,
				palette
			)
			table.insert(visual.arenaWallParts, wall)
			if wallIndex % 2 == 0 then
				Present.brick(
					scenery,
					"ArenaBattlement",
					placed * CFrame.new(0, segment.sizeY / 2 + 1, 0),
					Vector3.new(segment.sizeX * 0.65, 2, segment.sizeZ + 0.6),
					palette.wall:Lerp(Color3.new(1, 1, 1), 0.18),
					palette
				)
			end
			local extension = makePart(
				"ArenaSafety",
				Vector3.new(segment.sizeX, 24, segment.sizeZ),
				placed * CFrame.new(0, segment.sizeY / 2 + 12, 0),
				palette.wall,
				visual.model,
				true
			)
			extension.Transparency = 1
			extension.CastShadow = false
		else
			local seal = makePart(
				segment.name,
				Vector3.new(segment.sizeX, 24, segment.sizeZ),
				placed * CFrame.new(0, (24 - segment.sizeY) / 2, 0),
				C.CYAN,
				visual.model,
				false
			)
			seal.Transparency = if hasPrefab then 1 else C.DOOR_SEAL_OPEN_TRANSPARENCY
			seal.CanQuery = false
			table.insert(visual.barrierParts, seal)
		end
	end
	visual.barrierShown = false
end

local function applyBarrier(visual: FloorVisual, active: boolean)
	if visual.barrierShown == active then
		return
	end
	visual.barrierShown = active
	for _, entry in visual.barrierPrefabParts do
		entry.part.Transparency = if active then entry.baseTransparency else 1
	end
	local hasPrefab = #visual.barrierPrefabParts > 0
	for _, part in visual.barrierParts do
		part.CanCollide = active
		if hasPrefab then
			part.Transparency = 1
		elseif active then
			-- Muted arcane wall so red/amber telegraphs and the boss silhouette stay readable.
			part.Transparency = 0.72
			part.Material = Enum.Material.ForceField
			part.Color = C.BARRIER_ACTIVE_COLOR
		else
			part.Transparency = C.DOOR_SEAL_OPEN_TRANSPARENCY
			part.Material = Enum.Material.SmoothPlastic
			part.Color = C.CYAN
		end
	end
end

local function firstBasePart(root: Instance): BasePart?
	if root:IsA("BasePart") then
		return root
	end
	if root:IsA("Model") and root.PrimaryPart ~= nil then
		return root.PrimaryPart
	end
	local found = root:FindFirstChildWhichIsA("BasePart", true)
	if found ~= nil and found:IsA("BasePart") then
		return found
	end
	return nil
end

-- Dungeon object overhead names are hidden.
-- local function attachStudBillboard(
-- 	host: BasePart,
-- 	name: string,
-- 	studsW: number,
-- 	studsH: number,
-- 	key: string,
-- 	worldAnchor: Vector3?
-- ): TextLabel
-- 	local attachment = Instance.new("Attachment")
-- 	attachment.Name = name .. "Anchor"
-- 	attachment.Position = if worldAnchor
-- 		then host.CFrame:PointToObjectSpace(worldAnchor)
-- 		else Vector3.new(0, host.Size.Y * 0.5 + 1.2, 0)
-- 	attachment.Parent = host
--
-- 	local gui = Instance.new("BillboardGui")
-- 	gui.Name = name
-- 	gui.Size = UDim2.fromScale(studsW, studsH)
-- 	gui.MaxDistance = 140
-- 	gui.LightInfluence = 0
-- 	gui.AlwaysOnTop = false
-- 	gui.Parent = attachment
--
-- 	local label = Instance.new("TextLabel")
-- 	label.Name = "Label"
-- 	label.BackgroundTransparency = 1
-- 	label.Size = UDim2.fromScale(1, 1)
-- 	label.Font = Enum.Font.GothamBlack
-- 	label.TextScaled = true
-- 	label.TextColor3 = Color3.fromRGB(248, 250, 252)
-- 	label.TextStrokeTransparency = 0.35
-- 	label.Text = Localization.getText(key)
-- 	label.AutoLocalize = false
-- 	label:SetAttribute("LocKey", key)
-- 	label.Parent = gui
--
-- 	local constraint = Instance.new("UITextSizeConstraint")
-- 	constraint.MaxTextSize = 36
-- 	constraint.MinTextSize = 20
-- 	constraint.Parent = label
-- 	return label
-- end
--
-- local function trackGateSignGui(visual: FloorVisual, label: TextLabel)
-- 	local gui = label.Parent
-- 	if gui ~= nil and gui:IsA("BillboardGui") then
-- 		table.insert(visual.gateSignGuis, gui)
-- 	end
-- end

local function attachZonePrompt(
	host: BasePart,
	name: string,
	actionKey: string,
	objectKey: string,
	onTrigger: (Player) -> ()
)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = name
	prompt.ActionText = Localization.getText(actionKey)
	prompt.ObjectText = Localization.getText(objectKey)
	prompt:SetAttribute("LocActionKey", actionKey)
	prompt:SetAttribute("LocObjectKey", objectKey)
	prompt.MaxActivationDistance = 16
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Parent = host
	table.insert(
		landmarkPromptConnections,
		prompt.Triggered:Connect(function(player: Player)
			if player.Parent ~= nil then
				onTrigger(player)
			end
		end)
	)
end

local function makeDisc(
	name: string,
	center: Vector3,
	radius: number,
	color: Color3,
	parent: Instance,
	thickness: number?,
	canCollide: boolean?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Cylinder
	part.Anchored = true
	part.CanCollide = if canCollide ~= nil then canCollide else true
	part.CanQuery = false
	part.CanTouch = false
	local diameter = math.max(1, radius * 2)
	local h = if thickness ~= nil and thickness > 0 then thickness else 0.08
	part.Size = Vector3.new(h, diameter, diameter)
	part.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	part.Color = color
	part.Material = Enum.Material.Slate
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function buildWhiteboxArch(name: string, pivot: CFrame, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = name
	local collidePillars = name == "Prop_DungeonWarpGate"
	local left = makePart(
		"PillarL",
		Vector3.new(2.6, 14, 2.6),
		pivot * CFrame.new(-6.2, 7, 0),
		C.STONE_COLOR,
		model,
		collidePillars
	)
	makePart("PillarR", Vector3.new(2.6, 14, 2.6), pivot * CFrame.new(6.2, 7, 0), C.STONE_COLOR, model, collidePillars)
	makePart("Lintel", Vector3.new(16.4, 2.2, 2.8), pivot * CFrame.new(0, 14.4, 0), C.STONE_COLOR, model, false)
	model.PrimaryPart = left
	model.Parent = parent
	return model
end

local function landmarkModel(prefabName: string, pivot: CFrame, parent: Instance): Model
	local model = PrefabRegistry.clone(prefabName, "Landmark")
	if model == nil then
		return buildWhiteboxArch(prefabName, pivot, parent)
	end
	model.Name = prefabName
	model:PivotTo(pivot)
	model.Parent = parent
	return model
end

-- The clone is the weak key. Retain only the final transform and surviving
-- profile indices for collider attachment, never a reference back to scenery.
Present.sceneryProfiles = setmetatable({}, { __mode = "k" })

function Present.recordScenery(clone: Model, name: string, scale: number)
	local cf = clone:GetPivot()
	local _, yaw = cf:ToOrientation()
	local pose = { x = cf.X, y = cf.Y, z = cf.Z, yaw = yaw, scale = scale }
	local skip = {} :: { [number]: boolean }
	if EnvironmentProfiles.get(name) then
		Present.sceneryProfiles[clone] = {
			name = name,
			pose = pose,
			-- The measured models have two full-length rail boxes. Paved joints
			-- keep both intact. A landing has no model and never enters this table.
			skip = skip,
		}
	end
	local collider = Present.sceneryCollider
	if collider == nil then
		collider = require(script.Parent.SceneryCollider)
		Present.sceneryCollider = collider
	end
	collider.attach(clone, name, pose, skip)
end

function Present.limitLight(clone: Model, range: number, brightness: number)
	for _, light in clone:GetDescendants() do
		if light:IsA("PointLight") or light:IsA("SpotLight") or light:IsA("SurfaceLight") then
			light.Range = math.min(light.Range, range)
			light.Brightness = math.min(light.Brightness, brightness)
		end
	end
end

function Present.placeGate(sourceName: string, propName: string, pivot: CFrame, parent: Model): Model
	local source = Present.environmentSource(sourceName)
	if not source then
		return landmarkModel(propName, pivot, parent)
	end
	local gate = source:Clone()
	gate.Name = propName
	gate:PivotTo(pivot)
	Present.recordScenery(gate, sourceName, 1)
	gate.Parent = parent
	return gate
end

function Present.buildBossGates(visual: FloorVisual, tutorial: boolean, scenery: Model, biomeId: string?)
	local gatePrefabName = if tutorial
		then "Env_BossColosseumGate"
		else LegoTerrainRules.resolveBossGatePrefabName(biomeId)
	for _, doorway in visual.layout.bossDoorways do
		local center = Vector3.new(doorway.center.x, visual.layout.originY, doorway.center.z)
		local outward = Vector3.new(math.cos(doorway.angleRad), 0, math.sin(doorway.angleRad))
		-- The decorated facade of the Zone 2–5 imports faces local +Z.
		local facade = if gatePrefabName == "Env_BossColosseumGate" then outward else -outward
		local gate =
			Present.placeGate(gatePrefabName, "Prop_BossEntranceGate", CFrame.lookAt(center, center + facade), scenery)
		if not tutorial then
			Present.limitLight(gate, 20, 0.85)
			-- Side piers can extend beyond the curved arena and the narrow
			-- abutment. Support only the two solid feet down to the waterline.
			local profile = EnvironmentProfiles.get(gatePrefabName)
			if doorway.id ~= "South" and profile and Present.sceneryProfiles[gate] then
				for _, foot in profile.boxes do
					local foundation = makePart(
						"GateFooting",
						Vector3.new(foot.w + 0.5, 2.6, foot.d + 0.5),
						gate:GetPivot() * CFrame.new(foot.x, -1.305, foot.z),
						Color3.fromRGB(78, 80, 89),
						scenery,
						false,
						Enum.Material.Slate
					)
					foundation.CastShadow = false
				end
			end
		end
		if doorway.id ~= "South" then
			gate.Name = "Prop_BossEntranceGate_" .. doorway.id
		end
		-- elseif not tutorial then
		-- 	local host = firstBasePart(gate)
		-- 	if host then
		-- 		local bounds, size = gate:GetBoundingBox()
		-- 		local aboveCrest = Vector3.new(center.X, bounds.Position.Y + size.Y / 2 + 3.5, center.Z)
		-- 		visual.gateStatusLabel = attachStudBillboard(
		-- 			host,
		-- 			"BossGateStatus",
		-- 			14,
		-- 			3,
		-- 			LocalizationKeys.Boss_Gate_StatusReady,
		-- 			aboveCrest
		-- 		)
		-- 		trackGateSignGui(visual, visual.gateStatusLabel)
		-- 	end
		-- end
	end
end

local function buildZoneLandmarks(visual: FloorVisual, palette: IslandPalette)
	local layout = visual.layout
	local deckY = layout.originY
	local parent = visual.model

	local elite = layout.leftElitePos
	Present.placeEnvironment(parent, "Env_EliteTotem_Dumbbell", CFrame.new(elite.x, deckY, elite.z), palette)

	local gatePos = DungeonLayoutRules.computeWarpGatePos(layout)
	local warpPivot = CFrame.new(gatePos.x, gatePos.y, gatePos.z)
	Present.placeGate("Env_DungeonWarpGate", "Prop_DungeonWarpGate", warpPivot, parent)
	-- local warpHost = firstBasePart(warpGate)
	-- if warpHost ~= nil then
	-- 	attachStudBillboard(warpHost, "WarpArrivalSign", 12, 2.8, LocalizationKeys.Dungeon_Zone_WarpArrival)
	-- end

	local zone = layout.fieldHuntZone
	local corners = {
		Vector3.new(zone.minX, zone.minZ),
		Vector3.new(zone.maxX, zone.minZ),
		Vector3.new(zone.minX, zone.maxZ),
		Vector3.new(zone.maxX, zone.maxZ),
	}
	for index, corner in corners do
		makePart(
			string.format("HuntPillar_%02d", index),
			Vector3.new(2.2, 5, 2.2),
			CFrame.new(corner.X, deckY + 2.6, corner.Y),
			C.STONE_COLOR,
			parent,
			false
		)
	end

	local signPos = layout.bossInfoSignPos
	local signFrame = CFrame.new(signPos.x, deckY + 4, signPos.z)
	local wood = Color3.fromRGB(79, 46, 32)
	local sign =
		makePart("BossInfoSign", Vector3.new(6.4, 3.5, 0.55), signFrame, wood, parent, false, Enum.Material.Wood)
	local function trim(size: Vector3, x: number, y: number, z: number, color: Color3)
		local piece = makePart("SignDetail", size, signFrame * CFrame.new(x, y, z), color, sign, false)
		piece.CastShadow = false
	end
	-- The dumbbell faces the approach (+Z). Keep all decoration non-queryable.
	local ivory = Color3.fromRGB(255, 225, 151)
	for _, side in { -1, 1 } do
		trim(Vector3.new(0.55, 6.25, 0.55), 2.55 * side, -1.05, -0.38, wood)
		trim(Vector3.new(6.6, 0.18, 0.7), 0, 1.7 * side, 0, C.AMBER)
		trim(Vector3.new(0.55, 1.85, 0.15), 1.38 * side, 0, 0.35, ivory)
		trim(Vector3.new(0.34, 1.1, 0.15), 1.91 * side, 0, 0.35, C.AMBER)
	end
	trim(Vector3.new(2.25, 0.38, 0.15), 0, 0, 0.35, ivory)
	-- trackGateSignGui(
	-- 	visual,
	-- 	attachStudBillboard(sign, "BossInfoSignLabel", 10, 2.4, LocalizationKeys.Prompt_InspectBossGate)
	-- )
	attachZonePrompt(
		sign,
		"Prompt_InspectBossGate",
		LocalizationKeys.Prompt_InspectBossGate,
		LocalizationKeys.Dungeon_Zone_BossEntrance,
		function(player: Player)
			if openBossPreviewFor ~= nil then
				openBossPreviewFor(player)
			end
		end
	)

	Present.buildBuffShrine(visual)
end

function Present.environmentSource(name: string): Model?
	local prefabs = game:GetService("ServerStorage"):FindFirstChild("Prefabs")
	local folder = prefabs and prefabs:FindFirstChild("Environment")
	local source = folder and folder:FindFirstChild(name)
	return if source and source:IsA("Model") then source else nil
end

function Present.placeEnvironment(
	model: Model,
	name: string,
	pivot: CFrame,
	palette: IslandPalette,
	scale: number?
): Model?
	local source = Present.environmentSource(name)
	if not source then
		return nil
	end
	local clone = source:Clone()
	if scale then
		clone:ScaleTo(clone:GetScale() * scale)
	end
	clone:PivotTo(pivot)
	for _, mesh in clone:GetDescendants() do
		if mesh:IsA("MeshPart") then
			local kind = mesh:GetAttribute("MountainPartKind")
			if name == "Env_GymBannerPost" and mesh.Name == "GymBanner_01_Cloth" then
				local color = LegoTerrainRules.resolveBannerClothColor(palette.biome)
				mesh.Color = Color3.fromRGB(color.r, color.g, color.b)
			elseif kind == "Hill" then
				mesh.Color = palette.mountain
			elseif kind == "Canopy" or kind == "Moss" then
				mesh.Color = if palette.volcanic
					then Color3.fromRGB(54, 54, 36)
					else palette.mountain:Lerp(Color3.new(), 0.22)
			elseif kind == "Rock" or kind == "Boulder" then
				mesh.Color = palette.wall:Lerp(palette.mountain, if kind == "Rock" then 0.22 else 0.4)
			elseif kind == "Snow" and palette.volcanic then
				mesh.Color = Color3.fromRGB(217, 91, 38)
				mesh.Material = Enum.Material.Neon
			end
		end
	end
	Present.recordScenery(clone, name, scale or 1)
	clone.Parent = model
	return clone
end

function Present.buildCoast(
	model: Model,
	originY: number,
	walls: { LegoTerrainRules.LegoWallBlock },
	palette: IslandPalette,
	ring: string
)
	local surface = LegoTerrainRules.dungeonSurface(originY, "Water")
	local water = Instance.new("Model")
	water.Name = "WaterPlane"
	local spans = LegoTerrainRules.waterTileSpans()
	for _, x in spans do
		for _, z in spans do
			local tile = makePart(
				"WaterTile",
				Vector3.new(x.size, surface.thickness, z.size),
				CFrame.new(x.center, surface.centerY, z.center),
				palette.water,
				water,
				false
			)
			tile.CastShadow = false
			if palette.volcanic then
				-- Neon lava keeps its own material; a SmoothPlastic variant cannot apply to it.
				tile.Material = Enum.Material.Neon
				tile.Transparency = 0.35
			elseif model:GetAttribute("EnvironmentTutorial") then
				Present.tileFace(tile, Enum.NormalId.Top, palette.waves, true)
			else
				-- Do not bake the bright caustic grid into the opaque base as
				-- well as both animated layers. Keep a quiet surface at low FX.
				tile.Material = Enum.Material.SmoothPlastic
				tile.Color = palette.water:Lerp(Color3.fromRGB(20, 81, 110), 0.38)
				tile.Reflectance = 0.035
			end
		end
	end
	water.Parent = model
	Present.placeEnvironment(model, ring, CFrame.new(0, originY, 0), palette)

	local segment = 0
	for _, wall in walls do
		local cf = CFrame.new(wall.centerX, wall.centerY, wall.centerZ) * CFrame.Angles(0, wall.yawRad, 0)
		local size = Vector3.new(wall.sizeX, wall.sizeY, wall.sizeZ)
		if wall.isSafetyBarrier then
			local safety = makePart(wall.name, size, cf, palette.wall, model, true)
			safety.CanQuery = true
			safety.Transparency = 1
			safety.CastShadow = false
			continue
		end
		Present.brick(model, wall.name, cf, size, palette.wall, palette)
		local top = wall.centerY + wall.sizeY / 2
		local height = originY + 3.2 - top
		local count = math.ceil(wall.sizeX / 18)
		local width = wall.sizeX / count
		for i = 1, count do
			segment += 1
			local offset = (i - (count + 1) / 2) * width
			local cap = cf * CFrame.new(offset, (wall.sizeY + height) / 2, 0)
			local color = if palette.green and segment % 5 == 0
				then Color3.fromRGB(92, 134, 102)
				else palette.wall:Lerp(Color3.new(1, 1, 1), 0.15)
			Present.brick(model, "LegoWallCourse", cap, Vector3.new(width, height, wall.sizeZ - 0.2), color, palette)
			-- Keep the middle of each foundation clear for a lantern base at +3.2.
			if segment % 2 == 0 and width >= 5 then
				local side = if offset > 0 then 1 else -1
				Present.brick(
					model,
					"LegoWallMerlon",
					cap * CFrame.new(side * width * 0.32, height / 2 + 0.6, 0),
					Vector3.new(width * 0.32, 1.2, wall.sizeZ),
					palette.wall,
					palette
				)
			end
		end
	end
	for _, spot in LegoTerrainRules.computeWallLanternPositions(walls) do
		Present.placeEnvironment(
			model,
			"Env_LegoLanternPost",
			CFrame.new(spot.x, spot.y, spot.z) * CFrame.Angles(0, spot.yawRad, 0),
			palette
		)
	end
end

function Present.placeGymRacks(model: Model, layout: DungeonLayoutRules.FloorLayout, palette: IslandPalette)
	for _, spot in LegoTerrainRules.computeArenaGymRackPlacements(layout) do
		Present.placeEnvironment(
			model,
			"Env_GymRack_Props",
			CFrame.new(spot.x, spot.y, spot.z) * CFrame.Angles(0, spot.yawRad, 0),
			palette
		)
	end
end

function Present.placeArenaLandmarks(
	model: Model,
	layout: DungeonLayoutRules.FloorLayout,
	palette: IslandPalette,
	map: LegoTerrainRules.DungeonWalkableMap?
)
	for _, spot in LegoTerrainRules.computeArenaLandmarkPlacements(layout, map) do
		local name = if spot.kind == "GymBanner" then "Env_GymBannerPost" else "Env_BrazierPillar"
		local clone = Present.placeEnvironment(
			model,
			name,
			CFrame.new(spot.x, spot.y, spot.z) * CFrame.Angles(0, spot.yawRad, 0),
			palette
		)
		if map and clone and spot.kind == "BrazierPillar" then
			Present.limitLight(clone, 11, 0.7)
		end
	end
end

function Present.buildLegoIsland(
	model: Model,
	layout: DungeonLayoutRules.FloorLayout,
	palette: IslandPalette,
	variant: string?,
	bridgeStyle: string?
)
	local originY = layout.originY
	local map = LegoTerrainRules.computeDungeonWalkableMap(layout, variant)
	Present.buildCoast(model, originY, map.waterWalls, palette, "LowPoly_MountainRing_500")
	local deck = LegoTerrainRules.bridgeSurface(palette.biome, bridgeStyle)
	local crown = LegoTerrainRules.crownPosition(layout.floor, map)
	if crown then
		Present.placeEnvironment(
			model,
			"Env_B15_PomeranianCrownMonument",
			CFrame.new(crown.x, crown.y, crown.z),
			palette
		)
	end
	for _, block in map.rects do
		local island = block.kind == "CenterLane" or block.kind == "LeftLane" or block.kind == "RightLane"
		local surface = LegoTerrainRules.dungeonSurface(originY, if island then "Island" else "AccentPath")
		local spanX = math.max(1, block.maxX - block.minX)
		local spanZ = math.max(1, block.maxZ - block.minZ)
		local plate = makePart(
			block.id,
			Vector3.new(spanX, surface.thickness, spanZ),
			CFrame.new((block.minX + block.maxX) * 0.5, surface.centerY, (block.minZ + block.maxZ) * 0.5),
			if island then palette.floor else palette.path,
			model,
			true,
			Enum.Material.SmoothPlastic
		)
		plate.CanQuery = true
		plate.CanCollide = true
		if block.kind == "Bridge" then
			LegoMaterialUtil.applyBiomeSurface(plate, deck)
			plate.Color = palette.path:Lerp(palette.wall, 0.22)
		else
			Present.applySurface(plate, palette, if island then "Ground" else "Path")
		end
	end

	-- One opaque detail layer on the plates. Tutorial never calls this.
	-- GroundDetails is a direct child, so destroying scenery removes it. No loop or connection.
	local BiomePathRules = require(ReplicatedStorage.Shared.Rules.BiomePathRules)
	local GroundPatchRenderer = require(script.Parent.GroundPatchRenderer)
	local patches = BiomePathRules.plan(layout, map)
	GroundPatchRenderer.render(model, patches, palette.floorMatVariant, {
		Path = palette.path,
		Rim = palette.floor:Lerp(palette.path, 0.45),
		Patch = palette.floor:Lerp(palette.path, 0.22),
	})

	local accent = LegoTerrainRules.dungeonSurface(originY, "Accent")
	for _, spot in EnvironmentPlacementRules.plan(layout, map, patches) do
		local p = spot.pose
		Present.placeEnvironment(
			model,
			spot.name,
			CFrame.new(p.x, p.y, p.z) * CFrame.Angles(0, p.yaw, 0),
			palette,
			p.scale
		)
	end
	Present.placeGymRacks(model, layout, palette)
	Present.placeArenaLandmarks(model, layout, palette, map)

	-- One top decal across all slabs. Parent to scenery for floor teardown.
	local rune = LegoTerrainRules.arenaRune(palette.biome, originY, map.bossArenaRadius)
	if rune then
		local carrier = makePart(
			"ArenaRune",
			Vector3.new(rune.size, 0.1, rune.size),
			CFrame.new(map.bossArenaCenterX, rune.topY - 0.05, map.bossArenaCenterZ) * CFrame.Angles(0, math.pi, 0),
			Color3.new(1, 1, 1),
			model,
			false
		)
		carrier.Transparency = 1
		carrier.CastShadow = false
		local decal = Instance.new("Decal")
		decal.Face = Enum.NormalId.Top
		decal.Texture = rune.texture
		decal.Transparency = rune.transparency
		decal.Parent = carrier
	end
	local arenaLook = EnvironmentRules.resolveArenaFloorPalette(layout.floor)
	local function applyArenaLook(arena: BasePart)
		if not arenaLook.isOverride then
			return
		end
		local tint, runeTint = arenaLook.floorColor, arenaLook.accentColor
		arena.Color = Color3.fromRGB(tint.r, tint.g, tint.b)
		LegoMaterialUtil.applyBiomeSurface(arena, { baseMaterial = arenaLook.material, materialVariant = nil })
		local carrier = model:FindFirstChild("ArenaRune")
		local decal = if carrier ~= nil then carrier:FindFirstChildOfClass("Decal") else nil
		if decal ~= nil then
			decal.Color3 = Color3.fromRGB(runeTint.r, runeTint.g, runeTint.b)
		end
	end

	local shape = layout.bossArenaShape or "Circle"
	if shape == "Circle" then
		local arena = makeDisc(
			"BossArenaPlate",
			Vector3.new(map.bossArenaCenterX, accent.centerY, map.bossArenaCenterZ),
			map.bossArenaRadius,
			palette.path,
			model,
			accent.thickness,
			true
		)
		arena.CanQuery = true
		arena.CanCollide = true
		arena.Material = Enum.Material.SmoothPlastic
		Present.applySurface(arena, palette, "Arena")
		applyArenaLook(arena)
	else
		local r = map.bossArenaRadius
		local octagon = shape == "Octagon"
		local depth = if octagon then 2 * r * (math.sqrt(2) - 1) else 2 * r
		for i = 1, (if octagon then 4 else 1) do
			-- Separate overlapping slab tops just enough to prevent z-fighting.
			local pivot = CFrame.new(map.bossArenaCenterX, accent.centerY - (i - 1) * 0.008, map.bossArenaCenterZ)
				* CFrame.Angles(0, (i - 1) * math.pi * 0.25, 0)
			local arena = makePart(
				"BossArenaPlate",
				Vector3.new(r * 2, accent.thickness, depth),
				pivot,
				palette.path,
				model,
				true,
				Enum.Material.SmoothPlastic
			)
			arena.CanQuery = true
			arena.CanCollide = true
			Present.applySurface(arena, palette, "Arena")
			applyArenaLook(arena)
		end
	end
end

function Present.buildTutorialLegoMap(model: Model, layout: DungeonLayoutRules.FloorLayout, palette: IslandPalette)
	Present.placeGymRacks(model, layout, palette)
	Present.placeArenaLandmarks(model, layout, palette)
	local originY = layout.originY
	Present.buildCoast(
		model,
		originY,
		LegoTerrainRules.computeTutorialWalls(layout),
		palette,
		"LowPoly_MountainRing_200"
	)
	local island = LegoTerrainRules.dungeonSurface(originY, "Island")
	local grass = makePart(
		"TutorialGrass",
		Vector3.new(layout.sizeStuds, island.thickness, layout.sizeStuds),
		CFrame.new(0, island.centerY, 0),
		palette.floor,
		model,
		true,
		Enum.Material.SmoothPlastic
	)
	grass.CanCollide = true
	grass.CanQuery = true

	Present.applySurface(grass, palette, "Ground")
	local accent = LegoTerrainRules.dungeonSurface(originY, "Accent")
	local approach = LegoTerrainRules.dungeonSurface(originY, "AccentPath")
	local arena = makeDisc(
		"BossArenaPlate",
		Vector3.new(layout.bossArenaCenter.x, accent.centerY, layout.bossArenaCenter.z),
		layout.bossArenaRadius,
		palette.wall,
		model,
		accent.thickness,
		true
	)
	arena.CanCollide = true
	arena.CanQuery = true
	arena.Material = Enum.Material.SmoothPlastic
	Present.applySurface(arena, palette, "Arena")

	local startZ = layout.bossGatePos.z - 2
	local endZ = layout.dungeonEntrance.z - 7
	local path = makePart(
		"SouthApproach",
		Vector3.new(16, approach.thickness, endZ - startZ),
		CFrame.new(0, approach.centerY, (startZ + endZ) / 2),
		palette.path,
		model,
		true,
		Enum.Material.SmoothPlastic
	)
	path.CanQuery = true
	Present.applySurface(path, palette, "Path")
	local pad = makePart(
		"TutorialSpawnPad",
		Vector3.new(14, approach.thickness, 14),
		CFrame.new(layout.dungeonEntrance.x, approach.centerY, layout.dungeonEntrance.z),
		palette.path,
		model,
		true,
		Enum.Material.SmoothPlastic
	)
	pad.CanQuery = true
	Present.applySurface(pad, palette, "Path")
	for _, side in { -1, 1 } do
		for _, z in { -85, 84 } do
			local tree = if side == 1 then "Env_PineTree_A" else "Env_PineTree_B"
			local rock = if z > 0 then "Env_BoulderCluster_A" else "Env_BoulderCluster_B"
			Present.placeEnvironment(model, tree, CFrame.new(side * 86, island.topY, z), palette)
			Present.placeEnvironment(model, rock, CFrame.new(side * 75, island.topY, z), palette)
		end
	end
end

local function buildFloor(ownerUserId: number): FloorVisual?
	local current = world
	local runtime = if current ~= nil then current.floors[ownerUserId] else nil
	local layout = layoutFor(ownerUserId)
	if runtime == nil or layout == nil then
		return nil
	end
	local folder = Workspace:FindFirstChild("WildHunterDungeons")
	if folder == nil then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = string.format("Instance_%d", ownerUserId)
	model:SetAttribute("EncounterId", game:GetService("HttpService"):GenerateGUID(false))
	model:SetAttribute("Floor", runtime.floor)
	model:SetAttribute("OwnerUserId", ownerUserId)
	model:SetAttribute("HasLegoMap", true)
	local tutorial = runtime.isTutorial == true
	local loaded = dungeonData
	local cfg = if loaded and not tutorial then loaded.floorsByNumber[runtime.floor] else nil
	local palette = Present.islandPalette(layout, cfg)
	local scenery = Instance.new("Model")
	scenery.Name = "LegoEnvironment"
	scenery:SetAttribute("EnvironmentOriginY", layout.originY)
	scenery:SetAttribute("EnvironmentBiome", if tutorial then "Tutorial" else palette.biome)
	scenery:SetAttribute("EnvironmentTutorial", tutorial)
	scenery:AddTag("WildHunterEnvironment")
	if tutorial then
		Present.buildTutorialLegoMap(scenery, layout, palette)
	else
		Present.buildLegoIsland(scenery, layout, palette, cfg and cfg.layoutVariant, cfg and cfg.bridgeStyle)
	end

	scenery.Parent = model
	local visual: FloorVisual = {
		model = model,
		ownerUserId = ownerUserId,
		layout = layout,
		barrierParts = {},
		arenaWallParts = {},
		barrierPrefabParts = {},
		bossModel = nil,
		bossRoot = nil,
		bodyParts = {},
		coreBodyParts = {},
		pelvisPart = nil,
		breakParts = {},
		tailMotors = {},
		nameGui = nil,
		activeStage = nil,
		stageViewers = {},
		activePlan = nil,
		planResetSeq = 0,
		planCastId = 0,
		lastPlayedCastSeq = -1,
		lastPlayedStageId = -1,
		recoveryIdleLatchedCastSeq = -1,
		finishedOneShotKeys = {},
		lastPlanVariant = nil,
		lastPlanCastId = 0,
		planPatternTargetUserId = nil,
		planTargetByStageId = {},
		planFeel = {},
		spawnedStageIds = {},
		firedStageIds = {},
		endedStageIds = {},
		activeHitWindowStageIds = {},
		stageHitUsers = {},
		firedDedupeHits = {},
		firstCastUsedByPattern = {},
		p047GroggyStartAt = nil,
		p047GroggyEndAt = nil,
		exhaustedStartAt = nil,
		exhaustedEndAt = nil,
		exhaustedCueSent = false,
		pendingWallCrashAt = nil,
		pendingWallCrashCastId = nil,
		lastWallCrashCastId = 0,
		castHitUserCount = 0,
		castWallCrashed = false,
		lastObservedTargetSide = {},
		sameSideStrafeStreak = {},
		activePlanMultipliers = nil,
		clipStartedAt = 0,
		lastClipName = nil,
		p030GroggyState = nil,
		p023SweepDir = 1,
		cleanseFlowers = {},
		egoMirrorModel = nil,
		egoMirrorFillFrame = nil,
		egoMirrorInstanceId = nil,
		g03BarbellModel = nil,
		g03BarbellInstanceId = nil,
		g03BarbellCastId = nil,
		g03BarbellPlatePairs = nil,
		g03BarbellHeld = nil,
		g03PreLaunchStages = nil,
		g01ShakerModel = nil,
		g01ShakerInstanceId = nil,
		g01ShakerLiquidStage = nil,
		g01ShakerHeld = nil,
		g01ShakerScale = nil,
		g04KettlebellModel = nil,
		g04KettlebellInstanceId = nil,
		g04KettlebellHeld = nil,
		g04KettlebellScale = nil,
		g04KettlebellPrevX = nil,
		g04KettlebellPrevZ = nil,
		g04KettlebellHitUsers = nil,
		g04KettlebellFlightDamage = nil,
		g06TreadmillModel = nil,
		g06TreadmillInstanceId = nil,
		g06TreadmillScale = nil,
		g06TreadmillSpeedTier = nil,
		g05PushUpMatModel = nil,
		g05PushUpInstanceId = nil,
		g05PushUpMatScale = nil,
		g05BackPlateModels = nil,
		g05BackPlateCount = nil,
		g07FoodModels = nil,
		g07InstanceId = nil,
		g08PodiumModel = nil,
		g08InstanceId = nil,
		g08PodiumScale = nil,
		comedyElevationY = 0,
		comedyPitchDeg = 0,
		nextFlowerId = 0,
		coverRocks = {},
		coverRockModels = {},
		coverRocksExpireAt = nil,
		pendingCoverRockSpawn = false,
		arenaPillars = {},
		arenaPillarModels = {},
		arenaPillarsExpireAt = nil,
		trackingDumbbells = {},
		dumbbellModels = {},
		nextDumbbellId = 0,
		bossWeakenUntil = 0,
		bossWeakenMult = 1.0,
		playedBossCues = {},
		reflectCancelled = false,
		damageReductionAuraPart = nil,
		reflectWindowStartAt = nil,
		reflectWindowEndAt = nil,
		reflectWindowStartClock = nil,
		reflectVfxSent = false,
		reflectShieldPart = nil,
		invulnWindowStartAt = nil,
		invulnWindowEndAt = nil,
		invulnVfxSent = false,
		cloneModel = nil,
		cloneExpireAt = nil,
		clonePivotY = layout.bossSpawn.y,
		cloneStartX = layout.bossSpawn.x,
		cloneStartZ = layout.bossSpawn.z,
		cloneDirX = 0,
		cloneDirZ = 1,
		cloneDashStartAt = nil,
		cloneDashEndAt = nil,
		cloneDashLength = 58,
		stonePrisons = {},
		nextPrisonId = 0,
		activeSafeDome = nil,
		safeDomeModel = nil,
		chainTether = nil,
		chainBeamParts = {},
		chainBaseDamage = 0,
		spearBarrier = nil,
		spearModel = nil,
		spearFillFrame = nil,
		spearLabel = nil,
		spearLastHitByUser = {},
		p008NextGazeMode = "LookAway",
		braziers = {},
		brazierModels = {},
		chillByUser = {},
		chillDebuffRemainingByUser = {},
		frostPauseUntil = nil,
		frostBaseDamage = 0,
		freezeIceBlocks = {},
		crossBoomerangs = {},
		crossBoomerangModels = {},
		crossBoomerangSolo = true,
		frostShrinkStartAt = nil,
		frostShrinkModel = nil,
		lastFrostShrinkTickAt = 0,
		frostShrinkBaseDamage = 0,
		movingSafeRing = nil,
		movingSafeRingModel = nil,
		p061Clones = {},
		lastApproachStepAt = 0,
		leapArcStartAt = nil,
		leapArcEndAt = nil,
		leapStartX = 0,
		leapStartZ = 0,
		leapTargetX = 0,
		leapTargetZ = 0,
		leapPeakHeight = 0,
		dashStartAt = nil,
		dashEndAt = nil,
		dashDurationSec = nil,
		dashStartX = 0,
		dashStartZ = 0,
		dashEndX = 0,
		dashEndZ = 0,
		hazardWorld = Present.hazardRules.createWorld(0),
		liveHazards = {},
		hazardViewers = {},
		lastHazardStepAt = nil,
		bossVulnUntil = 0,
		tutorialP045Used = false,
		prevPlayerPosByUser = {},
		severedDebris = {},
		bossDiedAt = nil,
		deathSlowMoActive = false,
		barrierShown = nil,
		bossX = layout.bossSpawn.x,
		bossRootY = layout.bossSpawn.y,
		bossFootOffset = 0,
		bossLyingHalfHeight = 0,
		bossBoneSolePadding = 0,
		bossFootBones = {},
		bossZ = layout.bossSpawn.z,
		bossYaw = C.BOSS_SPAWN_YAW,
		lastPlanStageCastSeq = -1,
		lastPlanStageId = nil,
		lastMovedCastSeq = -1,
		lastMovedDistInPattern = 0,
		whiteboxBoss = false,
		riggedBoss = false,
		appliedTint = "None",
		gateStatusLabel = nil,
		gateSignGuis = {},
		targetX = layout.bossSpawn.x,
		targetY = layout.bossSpawn.y,
		targetZ = layout.bossSpawn.z,
		targetYaw = C.BOSS_SPAWN_YAW,
		targetPitchDeg = 0,
		targetRollDeg = 0,
		render = {
			x = layout.bossSpawn.x,
			y = layout.bossSpawn.y,
			z = layout.bossSpawn.z,
			yaw = C.BOSS_SPAWN_YAW,
			pitchDeg = 0,
			rollDeg = 0,
		},
		snapRenderPending = false,
		lastBossResetSeq = 0,
		gymProps = {},
		gymPropHideAt = nil,
		gymRoutine = nil,
		shrineState = DungeonShrineRules.createInitial(),
		shrineCrystal = nil,
		shrineLight = nil,
		shrinePrompt = nil,
		shrineLabel = nil,
	}
	buildBarrier(visual, palette, scenery)
	Present.buildBossGates(visual, tutorial, scenery, palette.biome)
	buildBoss(visual, runtime.floor, tutorial)
	if not tutorial then
		buildZoneLandmarks(visual, palette)
	end
	model.Parent = folder
	floorModels[ownerUserId] = visual
	return visual
end

local function ensureFloor(ownerUserId: number): FloorVisual?
	local existing = floorModels[ownerUserId]
	if existing ~= nil and existing.model.Parent ~= nil then
		return existing
	end
	if existing ~= nil then
		Present.cancelStage(existing)
		Present.resetPhase2(existing)
	end
	if existing ~= nil and existing.bossModel ~= nil then
		AnimationDriver.cleanup(existing.bossModel)
	end
	return buildFloor(ownerUserId)
end

function Present.releaseInstance(ownerUserId: number)
	local existing = floorModels[ownerUserId]
	if existing ~= nil then
		Present.cancelStage(existing)
		Present.resetPhase2(existing)
		Present.clearSeveredDebris(existing)
		for _, prop in existing.gymProps do
			prop:Destroy()
		end
		table.clear(existing.gymProps)
		existing.gymPropHideAt = nil
		if existing.bossModel ~= nil then
			AnimationDriver.cleanup(existing.bossModel)
		end
		if existing.model.Parent ~= nil then
			existing.model:Destroy()
		end
		floorModels[ownerUserId] = nil
	end
	swarms[ownerUserId] = nil
	Present.fieldTicks[ownerUserId] = nil
end

local function countPresent(flags: { [number]: boolean }): number
	local total = 0
	for _, present in flags do
		if present then
			total += 1
		end
	end
	return total
end

local function sortedFloors(): { DungeonTableLoader.FloorConfig }
	local data = dungeonData
	if data == nil then
		return {}
	end
	return data.floorList
end

local function bossHudFor(ownerUserId: number, now: number): { [string]: any }?
	local current = world
	local data = dungeonData
	if current == nil or data == nil then
		return nil
	end
	local runtime = current.floors[ownerUserId]
	local floorCfg = if runtime ~= nil then data.floorsByNumber[runtime.floor] else nil
	if runtime == nil or floorCfg == nil then
		return nil
	end
	local bossMonsterId = resolveRuntimeBossMonsterId(data, floorCfg, runtime.isTutorial)
	local monster = data.monstersById[bossMonsterId]
	local parts = {}
	for _, partId in C.PART_ORDER do
		local part = runtime.boss.parts[partId]
		-- Non-breakable hitboxes (Leg, threshold 0) never appear in the break-badge strip.
		if part ~= nil and part.threshold > 0 then
			table.insert(parts, {
				partId = partId,
				accumulated = part.accumulated,
				threshold = part.threshold,
				broken = part.broken,
			})
		end
	end
	local remaining = 0
	if runtime.bossRespawnAt ~= nil then
		remaining = math.max(0, runtime.bossRespawnAt - now)
	end
	return {
		monsterId = bossMonsterId,
		nameKey = if monster ~= nil then monster.nameKey else LocalizationKeys.Monster_AshWyvern_Name,
		phase = runtime.boss.phase,
		isEnraged = runtime.boss.isEnraged == true,
		hp = runtime.boss.hp,
		maxHp = runtime.boss.maxHp,
		stunAccum = runtime.boss.stunAccum,
		stunThreshold = runtime.boss.stunThreshold,
		knockdownAccum = runtime.boss.knockdownAccum,
		knockdownThreshold = runtime.boss.knockdownThreshold,
		barrierActive = runtime.session.barrierActive,
		respawnRemainingSec = remaining,
		parts = parts,
		resetSeq = runtime.bossResetSeq,
		mainTargetUserId = runtime.bossMainTargetUserId,
		mainTargetName = if runtime.bossMainTargetUserId ~= nil
			then Present.ownerDisplayName(runtime.bossMainTargetUserId)
			else nil,
		damageState = BossCombatFSM.resolveDamageState(runtime.boss),
		encounterId = if floorModels[ownerUserId]
			then floorModels[ownerUserId].model:GetAttribute("EncounterId")
			else nil,
		introEpoch = if runtime.bossIntroFreezeUntil
			then Workspace:GetServerTimeNow()
				+ runtime.bossIntroFreezeUntil
				- now
				- Present.gymCutsceneRules().INTRO_FREEZE_SEC
			else nil,
		timerActive = runtime.isTutorial ~= true and runtime.bossTimerExpiresAt ~= nil and not runtime.bossCleared,
		timerRemainingSec = if runtime.isTutorial ~= true and runtime.bossTimerExpiresAt ~= nil
			then math.max(0, (runtime.bossTimerExpiresAt :: number) - now)
			else nil,
		timerLimitSec = DungeonRuntimeDomain.getReviveConfig(data).timeLimitSec,
		timerWarnThresholdSec = DungeonRuntimeDomain.getReviveConfig(data).timeWarnThresholdSec,
		timerExpiredSeq = runtime.bossTimerExpiredSeq or 0,
		comedy = if runtime.activeComedy ~= nil
			then (if runtime.activeComedy.patternId == "G02"
				then {
					patternId = "G02",
					subPhase = runtime.activeComedy.subPhase,
					instanceId = runtime.activeComedy.instanceId,
					mirrorHp = (runtime.activeComedy :: any).mirrorHp,
					mirrorMaxHp = (runtime.activeComedy :: any).mirrorMaxHp,
					showTailHint = (runtime.activeComedy :: any).showTailHint,
				}
				elseif runtime.activeComedy.patternId == "G03" then {
					patternId = "G03",
					subPhase = runtime.activeComedy.subPhase,
					instanceId = runtime.activeComedy.instanceId,
					repIndex = (runtime.activeComedy :: any).repIndex,
					totalReps = (runtime.activeComedy :: any).totalReps,
					platePairs = (runtime.activeComedy :: any).platePairs,
					legBuildup = (runtime.activeComedy :: any).legBuildup,
					legToppleThreshold = (runtime.activeComedy :: any).legToppleThreshold,
				}
				elseif runtime.activeComedy.patternId == "G01" then {
					patternId = "G01",
					subPhase = runtime.activeComedy.subPhase,
					instanceId = runtime.activeComedy.instanceId,
					liquidStage = (runtime.activeComedy :: any).liquidStage,
					damageDealt = (runtime.activeComedy :: any).damageDealt,
					interruptThreshold = (runtime.activeComedy :: any).interruptThreshold,
				}
				elseif runtime.activeComedy.patternId == "G04" then {
					patternId = "G04",
					subPhase = runtime.activeComedy.subPhase,
					instanceId = runtime.activeComedy.instanceId,
					swingIndex = (runtime.activeComedy :: any).swingIndex,
					totalSwings = (runtime.activeComedy :: any).totalSwings,
					projectilePhase = (runtime.activeComedy :: any).projectilePhase,
					counterDamageDealt = (runtime.activeComedy :: any).counterDamageDealt,
					counterThreshold = (runtime.activeComedy :: any).counterThreshold,
				}
				elseif runtime.activeComedy.patternId == "G06" then {
					patternId = "G06",
					subPhase = runtime.activeComedy.subPhase,
					instanceId = runtime.activeComedy.instanceId,
					speedTier = (runtime.activeComedy :: any).speedTier,
					speedValue = (runtime.activeComedy :: any).speedValue,
					buttonHitCount = (runtime.activeComedy :: any).buttonHitCount,
				}
				elseif runtime.activeComedy.patternId == "G05" then {
					patternId = "G05",
					subPhase = runtime.activeComedy.subPhase,
					instanceId = runtime.activeComedy.instanceId,
					repIndex = (runtime.activeComedy :: any).repIndex,
					totalReps = (runtime.activeComedy :: any).totalReps,
					wavePattern = (runtime.activeComedy :: any).wavePattern,
					backPlates = (runtime.activeComedy :: any).backPlates,
					backLoadDamage = (runtime.activeComedy :: any).backLoadDamage,
					backLoadThreshold = (runtime.activeComedy :: any).backLoadThreshold,
				}
				elseif runtime.activeComedy.patternId == "G07" then {
					patternId = "G07",
					subPhase = runtime.activeComedy.subPhase,
					instanceId = runtime.activeComedy.instanceId,
					playerClaimedCount = (runtime.activeComedy :: any).playerClaimedCount or 0,
					bossClaimedCount = (runtime.activeComedy :: any).bossClaimedCount or 0,
					remainingCount = math.max(
						0,
						3
							- (
								((runtime.activeComedy :: any).playerClaimedCount or 0)
								+ ((runtime.activeComedy :: any).bossClaimedCount or 0)
							)
					),
					targetSlotIndex = (runtime.activeComedy :: any).targetSlotIndex,
				}
				else {
					patternId = "G08",
					subPhase = runtime.activeComedy.subPhase,
					instanceId = runtime.activeComedy.instanceId,
					roundIndex = (runtime.activeComedy :: any).roundIndex or 1,
					playerWins = (runtime.activeComedy :: any).playerWins or 0,
					bossWins = (runtime.activeComedy :: any).bossWins or 0,
					outerRingRadius = (runtime.activeComedy :: any).outerRingRadius or 22,
					innerRingRadius = (runtime.activeComedy :: any).innerRingRadius or 11,
				})
			else nil,
		proteinBuff = if runtime.proteinBuff ~= nil
			then {
				phase = runtime.proteinBuff.phase,
				remainingSec = runtime.proteinBuff.remainingSec,
				damageMult = runtime.proteinBuff.damageMult,
				speedMult = runtime.proteinBuff.speedMult,
			}
			else nil,
	}
end

function Present.recordTimeoutNotice(userId: number, hp: number, maxHp: number)
	Present.timeoutSeq += 1
	Present.timeoutNoticeByUser[userId] = {
		seq = Present.timeoutSeq,
		hpPct = Present.gimmickRules.computeTimeoutHpPct(hp, maxHp),
		expiresAt = os.clock() + Present.gimmickRules.TIMEOUT_NOTICE_SEC,
	}
end

function Present.readTimeoutNotice(userId: number): { seq: number, hpPct: number }?
	local notice = Present.timeoutNoticeByUser[userId]
	if notice == nil then
		return nil
	end
	if os.clock() >= notice.expiresAt then
		Present.timeoutNoticeByUser[userId] = nil
		return nil
	end
	return { seq = notice.seq, hpPct = notice.hpPct }
end

function Present.ownerDisplayName(ownerUserId: number): string
	local owner = Players:GetPlayerByUserId(ownerUserId)
	if owner == nil then
		return "Hunter"
	end
	if owner.DisplayName ~= "" then
		return owner.DisplayName
	end
	if owner.Name ~= "" then
		return owner.Name
	end
	return "Hunter"
end

local function buildPayload(userId: number, openSelector: boolean, openBossPreview: boolean?): { [string]: any }
	local current = world
	local data = dungeonData
	local _, entryBlockReason: string? = IdleLoopAdapter.canEnterDungeon(userId)
	if entryBlockReason == nil and IdleLoopAdapter.hasEquipInventoryOverflow(userId) then
		entryBlockReason = "EquipInventoryOverflow"
	end
	local highestClearedFloor = IdleLoopAdapter.getHighestClearedFloor(userId)
	local floors = {}
	if current ~= nil and data ~= nil then
		local memberOwnerId = current.memberOwner[userId]
		local memberRuntime = if memberOwnerId ~= nil then current.floors[memberOwnerId] else nil
		for _, floorCfg in sortedFloors() do
			local monster = data.monstersById[floorCfg.bossMonsterId]
			local ownRuntime = current.floors[userId]
			local showing = if ownRuntime ~= nil and ownRuntime.floor == floorCfg.floor
				then ownRuntime
				elseif memberRuntime ~= nil and memberRuntime.floor == floorCfg.floor then memberRuntime
				else nil
			local openParties: { { [string]: any } } = {}
			for ownerId, runtime in current.floors do
				if
					runtime.floor == floorCfg.floor
					and runtime.entryMode == "Party"
					and ownerId ~= userId
					and runtime.bossCleared ~= true
				then
					local count = countPresent(runtime.session.dungeonPlayers)
					if count > 0 and count < runtime.session.maxPlayers then
						table.insert(openParties, {
							ownerUserId = ownerId,
							ownerName = Present.ownerDisplayName(ownerId),
							playerCount = count,
							maxPlayers = runtime.session.maxPlayers,
							inBossBattle = runtime.session.barrierActive == true,
						})
					end
				end
			end
			table.sort(openParties, function(a: { [string]: any }, b: { [string]: any }): boolean
				return (a.ownerUserId :: number) < (b.ownerUserId :: number)
			end)
			local firstParty = openParties[1]
			local joinOwner: number? = if firstParty ~= nil then firstParty.ownerUserId :: number else nil
			local joinRuntime: DungeonRuntimeDomain.FloorRuntimeState? = if joinOwner ~= nil
				then current.floors[joinOwner]
				else nil
			if showing == nil then
				showing = joinRuntime
			end
			local playerCount = if showing ~= nil then countPresent(showing.session.dungeonPlayers) else 0
			local maxPlayers = if floorCfg.entryMode == "Solo" then 1 else floorCfg.maxPlayers
			if showing ~= nil then
				maxPlayers = if showing.entryMode == "Solo" then 1 else showing.session.maxPlayers
			end
			local canJoin = joinRuntime ~= nil and memberOwnerId ~= joinOwner and joinRuntime.bossCleared ~= true
			table.insert(floors, {
				floor = floorCfg.floor,
				nameKey = floorCfg.nameKey,
				unlockHunterLv = floorCfg.unlockHunterLv,
				recommendedHunterLv = floorCfg.recommendedHunterLv,
				floorMaxItemLv = floorCfg.floorMaxItemLv,
				unlockEquipSlot = floorCfg.unlockEquipSlot,
				entryMode = floorCfg.entryMode,
				playerCount = playerCount,
				maxPlayers = maxPlayers,
				bossNameKey = if monster ~= nil then monster.nameKey else "",
				bossAlive = showing ~= nil and showing.boss.phase ~= "Dead",
				canJoin = canJoin,
				joinOwnerUserId = if canJoin then joinOwner else nil,
				openParties = openParties,
			})
		end
	end
	local activeFloor = if current ~= nil then current.playerFloor[userId] else nil
	local inBossZone = false
	local boss = nil
	local instanceEntryMode: string? = nil
	local isInstanceOwner = false
	local canOpenToParty = false
	local clearReturnRemainingSec = 0
	local localRevive: { [string]: any }? = nil
	if current ~= nil and activeFloor ~= nil then
		local ownerId = current.memberOwner[userId]
		local runtime = if ownerId ~= nil then current.floors[ownerId] else nil
		if runtime ~= nil then
			inBossZone = runtime.session.bossZonePlayers[userId] == true
			instanceEntryMode = runtime.entryMode
			isInstanceOwner = ownerId == userId
			local activeFloorCfg = if data ~= nil then data.floorsByNumber[runtime.floor] else nil
			canOpenToParty = isInstanceOwner
				and runtime.entryMode == "Solo"
				and activeFloorCfg ~= nil
				and activeFloorCfg.entryMode == "Party"
				and runtime.bossCleared ~= true
			if runtime.bossCleared == true and runtime.clearReturnAt ~= nil then
				clearReturnRemainingSec = math.max(0, runtime.clearReturnAt - os.clock())
			end
			if inBossZone or runtime.session.bossEncounterActive then
				boss = bossHudFor(ownerId :: number, os.clock())
			end
			if data ~= nil and runtime.isTutorial ~= true and inBossZone then
				local reviveCfg = DungeonRuntimeDomain.getReviveConfig(data)
				local downedEntry = if runtime.downedPlayers ~= nil then runtime.downedPlayers[userId] else nil
				local usedCount = if runtime.revivesUsedByUserId ~= nil
					then runtime.revivesUsedByUserId[userId] or 0
					else 0
				local profile = IdleLoopAdapter.getProfile(userId)
				local expiresAt = if profile ~= nil then profile.monthlyBoostExpiresAt else 0
				local hasMonthly = Present.monetizationRules.isMonthlyBoostActive(expiresAt, os.time())
				local eval =
					Present.bossReviveRules.evaluateRevive(downedEntry, usedCount, hasMonthly, os.clock(), reviveCfg)
				localRevive = {
					isDowned = downedEntry ~= nil,
					usedCount = eval.usedCount,
					freeMaxCount = reviveCfg.freeMaxCount,
					remainingFreeCount = eval.remainingFreeCount,
					isUnlimited = eval.isUnlimited,
					canReviveInDungeon = eval.canReviveInDungeon,
					reason = eval.reason,
					cooldownRemainingSec = eval.cooldownRemainingSec,
					autoOutsideRemainingSec = eval.autoOutsideRemainingSec,
					cooldownSec = reviveCfg.cooldownSec,
					monthlyPriceRobux = Present.monetizationConfig.MonthlyBoost.priceRobux,
					reviveSeq = Present.reviveSeqByUser[userId] or 0,
				}
			end
		end
	end
	return {
		hunterLevel = IdleLoopAdapter.getHunterLevel(userId),
		highestClearedFloor = highestClearedFloor,
		entryBlockReason = entryBlockReason,
		activeFloor = activeFloor,
		inBossZone = inBossZone,
		instanceEntryMode = instanceEntryMode,
		isInstanceOwner = isInstanceOwner,
		canOpenToParty = canOpenToParty,
		clearReturnRemainingSec = clearReturnRemainingSec,
		openSelector = openSelector,
		openBossPreview = openBossPreview == true,
		bossPreview = if activeFloor ~= nil then bossPreviewByFloor[activeFloor] else nil,
		floors = floors,
		boss = boss,
		-- Sent outside `boss`, which is dropped once the timeout ejects players from the arena.
		bossTimeout = Present.readTimeoutNotice(userId),
		localRevive = localRevive,
	}
end

local function pushSync(player: Player, openSelector: boolean, openBossPreview: boolean?)
	local remote = syncEvent
	if remote == nil or player.Parent ~= Players then
		return
	end
	local payload = buildPayload(player.UserId, openSelector, openBossPreview)
	local nextInBossZone = payload.inBossZone == true
	if player:GetAttribute("InBossZone") ~= nextInBossZone then
		player:SetAttribute("InBossZone", nextInBossZone)
	end
	remote:FireClient(player, payload)
end

openBossPreviewFor = function(player: Player)
	pushSync(player, false, true)
end

local function pushFloor(ownerUserId: number)
	local current = world
	if current == nil then
		return
	end
	for userId, ownerId in current.memberOwner do
		if ownerId == ownerUserId then
			local player = Players:GetPlayerByUserId(userId)
			if player ~= nil then
				pushSync(player, false)
			end
		end
	end
end

function Present.syncRoster()
	for _, player in Players:GetPlayers() do
		pushSync(player, false)
	end
end

local function placeCharacter(player: Player, x: number, y: number, z: number)
	local character = player.Character
	if character == nil then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return
	end
	character:PivotTo(CFrame.new(x, y, z))
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
end

local function clampCharacterToArenaEdge(player: Player, x: number, fallbackY: number, floorY: number, z: number)
	local character = player.Character
	if character == nil then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return
	end
	local currentPos = root.Position
	local keepY = if currentPos.Y >= floorY - 4 and currentPos.Y <= floorY + 60 then currentPos.Y else fallbackY
	local delta = Vector3.new(x - currentPos.X, keepY - currentPos.Y, z - currentPos.Z)
	character:PivotTo(character:GetPivot() + delta)
	local vel = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(0, math.min(vel.Y, 0), 0)
	root.AssemblyAngularVelocity = Vector3.zero
end

local function placeLobbyReturn(player: Player)
	local cf = IdleLoopAdapter.getLobbyReturnCFrame(player.UserId)
	if cf ~= nil then
		local character = player.Character
		if character == nil then
			return
		end
		local root = character:FindFirstChild("HumanoidRootPart")
		if root == nil or not root:IsA("BasePart") then
			return
		end
		character:PivotTo(cf)
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		return
	end
	placeCharacter(player, C.LOBBY_RETURN.X, C.LOBBY_RETURN.Y, C.LOBBY_RETURN.Z)
end

-- Arrival and death respawn look north, down the path toward the field and the boss gate.
local function placeFacingNorth(player: Player, x: number, y: number, z: number)
	local character = player.Character
	if character == nil then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return
	end
	local origin = Vector3.new(x, y, z)
	character:PivotTo(CFrame.lookAt(origin, origin + Vector3.new(0, 0, -1)))
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
end

local function playerRoot(player: Player): BasePart?
	local character = player.Character
	if character == nil then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root ~= nil and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function isAlive(player: Player): boolean
	if player:GetAttribute("BossDowned") == true then
		return false
	end
	local character = player.Character
	if character == nil then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

function Present.isBossReviveInvuln(userId: number, now: number): boolean
	local untilAt = Present.reviveInvulnUntil[userId]
	return untilAt ~= nil and now < untilAt
end

function Present.applyDownedState(player: Player)
	local userId = player.UserId
	player:SetAttribute("BossDowned", true)
	player:SetAttribute("BossReviveInvulnUntilServer", 0)
	Present.reviveInvulnUntil[userId] = nil
	local character = player.Character
	if character ~= nil then
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid ~= nil then
			if Present.savedMovement[userId] == nil then
				Present.savedMovement[userId] = {
					walkSpeed = if humanoid.WalkSpeed > 0 then humanoid.WalkSpeed else 16,
					jumpPower = if humanoid.JumpPower > 0 then humanoid.JumpPower else 50,
				}
			end
			pcall(function()
				humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
			end)
			humanoid.Health = 1
			humanoid.WalkSpeed = 0
			humanoid.JumpPower = 0
			humanoid.PlatformStand = true
		end
		local root = character:FindFirstChild("HumanoidRootPart")
		if root ~= nil and root:IsA("BasePart") then
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end
	end
	local combat = loadCombatAdapter()
	if type(combat.resetPlayerCombatResources) == "function" then
		combat.resetPlayerCombatResources(player)
	end
end

function Present.restoreFromDowned(player: Player, healFull: boolean)
	local userId = player.UserId
	local wasDowned = player:GetAttribute("BossDowned") == true
	player:SetAttribute("BossDowned", false)
	local saved = Present.savedMovement[userId]
	Present.savedMovement[userId] = nil
	local character = player.Character
	if character ~= nil then
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid ~= nil then
			pcall(function()
				humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, true)
			end)
			if wasDowned then
				humanoid.PlatformStand = false
				humanoid.WalkSpeed = if saved ~= nil then saved.walkSpeed else 16
				humanoid.JumpPower = if saved ~= nil then saved.jumpPower else 50
			end
			if healFull and humanoid.Health > 0 then
				humanoid.Health = humanoid.MaxHealth
			end
		end
	end
end

function DungeonRuntimeAdapter.applyBossDamageToPlayer(player: Player, humanoid: Humanoid, hpDamage: number)
	if player.Parent ~= Players or humanoid.Health <= 0 or hpDamage <= 0 then
		return
	end
	local userId = player.UserId
	local now = os.clock()
	if player:GetAttribute("BossDowned") == true or Present.isBossReviveInvuln(userId, now) then
		return
	end
	local data = dungeonData
	local current = world
	if data ~= nil and current ~= nil then
		local ownerId = current.memberOwner[userId]
		local runtime = if ownerId ~= nil then current.floors[ownerId] else nil
		if
			runtime ~= nil
			and runtime.isTutorial ~= true
			and not runtime.bossCleared
			and runtime.session.bossZonePlayers[userId] == true
			and humanoid.Health - hpDamage <= 0
		then
			local ok, nextWorld = DungeonRuntimeDomain.markPlayerDownedInBoss(current, data, userId, now)
			if ok and type(nextWorld) == "table" then
				world = nextWorld :: DungeonRuntimeDomain.DungeonWorldState
				Present.applyDownedState(player)
				pushFloor(ownerId :: number)
				return
			end
		end
	end
	humanoid:TakeDamage(hpDamage)
end

function Present.tryReviveInDungeon(player: Player)
	local data = dungeonData
	local current = world
	if data == nil or current == nil then
		return
	end
	local userId = player.UserId
	local ownerId = current.memberOwner[userId]
	if ownerId == nil then
		return
	end
	local profile = IdleLoopAdapter.getProfile(userId)
	local expiresAt = if profile ~= nil then profile.monthlyBoostExpiresAt else 0
	local hasMonthly = Present.monetizationRules.isMonthlyBoostActive(expiresAt, os.time())
	local now = os.clock()
	local ok, nextWorld = DungeonRuntimeDomain.revivePlayerInDungeon(current, data, userId, hasMonthly, now)
	if not ok or type(nextWorld) ~= "table" then
		pushSync(player, false)
		return
	end
	world = nextWorld :: DungeonRuntimeDomain.DungeonWorldState
	local reviveCfg = DungeonRuntimeDomain.getReviveConfig(data)
	Present.reviveInvulnUntil[userId] = now + reviveCfg.invulnSec
	player:SetAttribute("BossReviveInvulnUntilServer", Workspace:GetServerTimeNow() + reviveCfg.invulnSec)
	Present.reviveSeqByUser[userId] = (Present.reviveSeqByUser[userId] or 0) + 1
	Present.restoreFromDowned(player, true)

	local combat = loadCombatAdapter()
	if type(combat.resetPlayerCombatResources) == "function" then
		combat.resetPlayerCombatResources(player)
	end

	local visual = floorModels[ownerId]
	if visual ~= nil then
		local layout = visual.layout
		local bossPos = { x = visual.bossX, z = visual.bossZ }
		local safePos = Present.bossReviveRules.computeSafeRevivePosition(
			bossPos,
			{ x = layout.bossArenaCenter.x, z = layout.bossArenaCenter.z },
			layout.bossArenaRadius,
			{ x = layout.bossEntrance.x, z = layout.bossEntrance.z }
		)
		local character = player.Character
		local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
		if character ~= nil and root ~= nil and root:IsA("BasePart") then
			local spawnY = layout.bossEntrance.y
			local origin = Vector3.new(safePos.x, spawnY, safePos.z)
			local lookAt = Vector3.new(bossPos.x, spawnY, bossPos.z)
			if (lookAt - origin).Magnitude < 1 then
				lookAt = origin + Vector3.new(0, 0, -1)
			end
			character:PivotTo(CFrame.lookAt(origin, lookAt))
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end
	end
	pushFloor(ownerId)
end

function Present.tryReviveOutside(player: Player)
	local data = dungeonData
	local current = world
	if data == nil or current == nil then
		return
	end
	local userId = player.UserId
	local ownerId = current.memberOwner[userId]
	if ownerId == nil then
		return
	end
	local ok, nextWorld = DungeonRuntimeDomain.revivePlayerOutside(current, data, userId, os.clock())
	if not ok or type(nextWorld) ~= "table" then
		pushSync(player, false)
		return
	end
	world = nextWorld :: DungeonRuntimeDomain.DungeonWorldState
	Present.reviveInvulnUntil[userId] = nil
	player:SetAttribute("BossReviveInvulnUntilServer", 0)
	Present.restoreFromDowned(player, true)
	local visual = floorModels[ownerId]
	if visual ~= nil then
		local entrance = visual.layout.bossEntrance
		placeFacingNorth(player, entrance.x, entrance.y, entrance.z)
		local steppedRuntime = world.floors[ownerId]
		if steppedRuntime ~= nil and steppedRuntime.bossResetSeq ~= visual.lastBossResetSeq then
			Present.resetBossVisual(visual)
		end
		if type(Present.refreshFloorVisual) == "function" then
			Present.refreshFloorVisual(visual)
		end
	end
	pushFloor(ownerId)
end

function Present.clearShrineBuff(player: Player)
	player:SetAttribute("ShrineAtkMult", 1)
	player:SetAttribute("ShrineMoveSpeedBonus", 0)
	player:SetAttribute("ShrineBuffActive", false)
end

function Present.applyShrineBuff(player: Player, atkMult: number, moveSpeedBonus: number)
	player:SetAttribute("ShrineAtkMult", atkMult)
	player:SetAttribute("ShrineMoveSpeedBonus", moveSpeedBonus)
	player:SetAttribute("ShrineBuffActive", true)
end

function Present.clearInstanceShrineBuffs(ownerUserId: number)
	local current = world
	if current == nil then
		return
	end
	for memberId, memberOwnerId in current.memberOwner do
		if memberOwnerId == ownerUserId then
			local member = Players:GetPlayerByUserId(memberId)
			if member ~= nil then
				Present.clearShrineBuff(member)
			end
		end
	end
end

function Present.onShrineTriggered(visual: FloorVisual, player: Player)
	local current = world
	local data = dungeonData
	if current == nil or data == nil then
		return
	end
	if current.memberOwner[player.UserId] ~= visual.ownerUserId or not isAlive(player) then
		return
	end
	local runtime = current.floors[visual.ownerUserId]
	if runtime == nil or runtime.bossCleared == true then
		return
	end
	local result = DungeonShrineRules.activate(
		visual.shrineState,
		player.UserId,
		os.clock(),
		data.buffShrineAtkBonus,
		data.buffShrineMoveSpeedBonus
	)
	local buff = result.buff
	if not result.accepted or buff == nil then
		return
	end
	visual.shrineState = result.nextState
	local prompt = visual.shrinePrompt
	if prompt ~= nil then
		prompt.Enabled = false
	end
	local crystal = visual.shrineCrystal
	if crystal ~= nil then
		crystal.Material = Enum.Material.SmoothPlastic
		crystal.Color = C.STONE_COLOR
	end
	local shrineLight = visual.shrineLight
	if shrineLight ~= nil then
		shrineLight.Enabled = false
	end
	local label = visual.shrineLabel
	if label ~= nil then
		label.Text = Localization.getText(LocalizationKeys.Dungeon_Shrine_Used)
		label:SetAttribute("LocKey", LocalizationKeys.Dungeon_Shrine_Used)
	end
	for memberId, ownerId in current.memberOwner do
		if ownerId == visual.ownerUserId then
			local member = Players:GetPlayerByUserId(memberId)
			if member ~= nil then
				Present.applyShrineBuff(member, buff.atkMult, buff.moveSpeedBonus)
			end
		end
	end
end

function Present.buildBuffShrine(visual: FloorVisual)
	local layout = visual.layout
	local pos = layout.rightShrinePos
	local current = world
	local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
	local floorCfg = if runtime ~= nil and dungeonData ~= nil then dungeonData.floorsByNumber[runtime.floor] else nil
	local listed = false
	if floorCfg ~= nil then
		for _, feature in floorCfg.sideFeatures do
			if feature.kind == "BuffShrine" then
				listed = true
				break
			end
		end
	end
	if pos == nil or not (listed or pos ~= nil) then
		return
	end

	local deckY = layout.originY
	local protein = Present.environmentSource("Env_BuffShrine_Protein")
	local shrineModel = if protein then protein:Clone() else PrefabRegistry.clone("Prop_DungeonBuffShrine", "Landmark")
	local crystal: BasePart? = nil
	local shrineLight: PointLight? = nil
	if shrineModel ~= nil then
		shrineModel.Name = "BuffShrine"
		shrineModel:PivotTo(CFrame.new(pos.x, deckY, pos.z))
		if protein then
			Present.recordScenery(shrineModel, "Env_BuffShrine_Protein", 1)
		end
		shrineModel.Parent = visual.model
		local named = shrineModel:FindFirstChild(if protein then "ProteinShrine_07_CyanEnergyGlow" else "Crystal", true)
		if named ~= nil and named:IsA("BasePart") then
			crystal = named
		else
			crystal = firstBasePart(shrineModel)
		end
		local foundLight = (protein and crystal and crystal:FindFirstChildWhichIsA("PointLight", true))
			or shrineModel:FindFirstChildWhichIsA("PointLight", true)
		if foundLight ~= nil and foundLight:IsA("PointLight") then
			shrineLight = foundLight
		end
		if crystal == nil then
			shrineModel:Destroy()
			shrineModel = nil
		end
	end
	if shrineModel == nil then
		shrineModel = Instance.new("Model")
		shrineModel.Name = "BuffShrine"
		local pedestal = makePart(
			"Pedestal",
			Vector3.new(4, 2.2, 4),
			CFrame.new(pos.x, deckY + 1.1, pos.z),
			C.STONE_COLOR,
			shrineModel,
			true,
			Enum.Material.Slate
		)
		local orb = makePart(
			"Crystal",
			Vector3.new(2.2, 2.4, 2.2),
			CFrame.new(pos.x, deckY + 3.5, pos.z),
			C.GOLD,
			shrineModel,
			false,
			Enum.Material.Neon
		)
		orb.Shape = Enum.PartType.Ball
		shrineModel.PrimaryPart = pedestal
		shrineModel.Parent = visual.model
		crystal = orb
		shrineLight = Instance.new("PointLight")
		shrineLight.Name = "ShrineLight"
		shrineLight.Color = C.GOLD
		shrineLight.Brightness = 2
		shrineLight.Range = 18
		shrineLight.Parent = orb
	end
	if crystal == nil then
		return
	end
	if shrineLight == nil then
		shrineLight = Instance.new("PointLight")
		shrineLight.Name = "ShrineLight"
		shrineLight.Color = C.GOLD
		shrineLight.Brightness = 2
		shrineLight.Range = 18
		shrineLight.Parent = crystal
	end

	-- local bounds, size = shrineModel:GetBoundingBox()
	-- local aboveShrine = bounds.Position + Vector3.new(0, size.Y / 2 + 2, 0)
	-- local label = attachStudBillboard(crystal, "ShrineName", 10, 2.4, LocalizationKeys.Dungeon_Shrine_Name, aboveShrine)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ActivateShrine"
	prompt.ActionText = Localization.getText(LocalizationKeys.Prompt_ActivateShrine)
	prompt.ObjectText = Localization.getText(LocalizationKeys.Dungeon_Shrine_Name)
	prompt:SetAttribute("LocActionKey", LocalizationKeys.Prompt_ActivateShrine)
	prompt:SetAttribute("LocObjectKey", LocalizationKeys.Dungeon_Shrine_Name)
	prompt.MaxActivationDistance = 14
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Parent = crystal
	table.insert(
		landmarkPromptConnections,
		prompt.Triggered:Connect(function(player: Player)
			if player.Parent ~= nil then
				Present.onShrineTriggered(visual, player)
			end
		end)
	)
	visual.shrineCrystal = crystal
	visual.shrineLight = shrineLight
	visual.shrinePrompt = prompt
	-- visual.shrineLabel = label
	visual.shrineLabel = nil
end

-- Sends the active stage to floor members: one recipient, or everyone in this instance.
function Present.sendPacket(visual: FloorVisual, packet: { [string]: any }, recipient: number?)
	local remote = Present.telegraphEvent
	local current = world
	if remote == nil or current == nil then
		return
	end
	-- resetSeq restarts with every rebuilt instance, so clients scope it by this id.
	packet.instanceId = visual.model:GetAttribute("EncounterId")
	for userId, ownerId in current.memberOwner do
		if ownerId == visual.ownerUserId and (recipient == nil or userId == recipient) then
			local player = Players:GetPlayerByUserId(userId)
			if player ~= nil then
				remote:FireClient(player, packet)
				visual.stageViewers[userId] = true
			end
		end
	end
end

function Present.sendStage(visual: FloorVisual, kind: string, stage: any, recipient: number?, extra: { [string]: any }?)
	local packet: { [string]: any }
	if kind == "Cancel" or kind == "End" then
		packet = {
			kind = kind,
			resetSeq = stage.resetSeq,
			castId = stage.castId,
			stageId = stage.stageId,
			seq = stage.seq + 1,
		}
	else
		packet = Present.stageRules.buildPacket(kind :: any, stage, Workspace:GetServerTimeNow())
		if extra ~= nil then
			for key, value in extra do
				packet[key] = value
			end
		end
		if
			packet.finalWidth == nil
			and type(stage.geometry) == "table"
			and type(stage.geometry.width) == "number"
			and stage.geometry.width > 0
		then
			packet.finalWidth = stage.geometry.width
		end
	end
	Present.sendPacket(visual, packet, recipient)
end

function Present.closeStage(visual: FloorVisual, kind: string)
	local stage = visual.activeStage
	if stage == nil then
		return
	end
	visual.activeStage = nil
	Present.sendStage(visual, kind, stage, nil)
	table.clear(visual.stageViewers)
end

function Present.cancelStage(visual: FloorVisual)
	Present.closeStage(visual, "Cancel")
	Present.cancelPlan(visual)
end

-- Drops bookkeeping for hazards the world no longer holds, optionally telling clients to erase them.
function Present.pruneHazards(visual: FloorVisual, sendCancel: boolean)
	local alive: { [number]: boolean } = {}
	for _, hazard in visual.hazardWorld.hazards do
		alive[hazard.hazardId] = true
	end
	for hazardId, entry in visual.liveHazards do
		if not alive[hazardId] then
			if sendCancel then
				Present.sendPacket(visual, {
					kind = "Cancel",
					resetSeq = entry.packet.resetSeq,
					castId = entry.packet.castId,
					stageId = entry.packet.stageId,
					seq = 1,
				}, nil)
			end
			visual.liveHazards[hazardId] = nil
		end
	end
end

function Present.clearCleanseFlowers(visual: FloorVisual)
	for id, entry in visual.cleanseFlowers do
		if entry.model.Parent ~= nil then
			entry.model:Destroy()
		end
		visual.cleanseFlowers[id] = nil
	end
end

function Present.clearPhase4BProps(visual: FloorVisual)
	for _, model in visual.coverRockModels do
		if model.Parent ~= nil then
			model:Destroy()
		end
	end
	table.clear(visual.coverRockModels)
	table.clear(visual.coverRocks)
	visual.coverRocksExpireAt = nil
	for _, model in visual.arenaPillarModels do
		if model.Parent ~= nil then
			model:Destroy()
		end
	end
	table.clear(visual.arenaPillarModels)
	table.clear(visual.arenaPillars)
	visual.arenaPillarsExpireAt = nil
	for id, model in visual.dumbbellModels do
		if model.Parent ~= nil then
			model:Destroy()
		end
		visual.dumbbellModels[id] = nil
	end
	table.clear(visual.trackingDumbbells)
end

function Present.clearStonePrisons(visual: FloorVisual)
	for id, entry in visual.stonePrisons do
		if entry.model.Parent ~= nil then
			entry.model:Destroy()
		end
		visual.stonePrisons[id] = nil
	end
end

function Present.damageStonePrison(visual: FloorVisual, prisonId: number, damage: number, now: number)
	local entry = visual.stonePrisons[prisonId]
	if entry == nil then
		return
	end
	local outcome = Present.gimmickRules.damagePrisonWall(entry.state, damage, now)
	entry.state = outcome.nextPrison
	if entry.fillFrame ~= nil and entry.state.maxHp > 0 then
		local ratio = math.clamp(entry.state.hp / entry.state.maxHp, 0, 1)
		entry.fillFrame.Size = UDim2.fromScale(ratio, 1)
	end
	if outcome.escapedNow then
		if entry.model.Parent ~= nil then
			entry.model:Destroy()
		end
		visual.stonePrisons[prisonId] = nil
		if outcome.cancelDetonation and visual.activePlan ~= nil then
			local firstBp = visual.activePlan.stages[1]
			if firstBp ~= nil and firstBp.stage.patternCode == "P054" then
				Present.cancelPlan(visual)
			end
		end
		if outcome.bossHeadBowDurationSec > 0 then
			local current = world
			local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
			if runtime ~= nil and runtime.boss.phase ~= "Dead" then
				Present.emitBossSfx(visual, runtime, "BossPrisonShatter", 0)
				visual.p047GroggyStartAt = now
				visual.p047GroggyEndAt = now + outcome.bossHeadBowDurationSec
				runtime.boss.damageStateOverride = "GroggyExpose"
				Present.sendPacket(visual, {
					kind = "GroggyBreak",
					resetSeq = runtime.bossResetSeq,
					castId = runtime.bossCastSeq,
					stageId = 0,
					seq = 1,
					originX = visual.bossX,
					originZ = visual.bossZ,
					floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil),
				}, nil)
			end
		end
	end
end

function Present.spawnStonePrison(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	castId: number,
	spawn: any
)
	visual.nextPrisonId += 1
	local prisonId = visual.nextPrisonId
	local state = Present.gimmickRules.createStonePrison(
		prisonId,
		spawn.targetUserId,
		spawn.x,
		spawn.z,
		spawn.weakDirX,
		spawn.weakDirZ,
		spawn.wallHp,
		spawn.detonateAt
	)
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local model = Instance.new("Model")
	model.Name = "StonePrison_" .. tostring(prisonId)
	local weakAngle = math.atan2(state.weakWallZ - state.z, state.weakWallX - state.x)
	local segments = 8
	local weakPart: Part? = nil
	for idx = 0, segments - 1 do
		local angle = weakAngle + (idx / segments) * math.pi * 2
		local px = state.x + math.cos(angle) * state.radius
		local pz = state.z + math.sin(angle) * state.radius
		local isWeak = idx == 0
		-- Tangential width X=8.2 seals all 8 edges around r=9.0 (side=7.46) with 0 gap; height Y=14 blocks jump-out.
		local wall = makePart(
			if isWeak then "WeakWall" else "StoneWall_" .. tostring(idx),
			Vector3.new(8.2, 14.0, 2.8),
			CFrame.lookAt(Vector3.new(px, floorY + 7.0, pz), Vector3.new(state.x, floorY + 7.0, state.z)),
			if isWeak then Color3.fromRGB(56, 189, 248) else Color3.fromRGB(71, 85, 105),
			model,
			true
		)
		wall.Material = if isWeak then Enum.Material.Neon else Enum.Material.Rock
		if isWeak then
			weakPart = wall
			model.PrimaryPart = wall
		end
	end
	local fillFrame: Frame? = nil
	if weakPart ~= nil then
		local gui = Instance.new("BillboardGui")
		gui.Name = "PrisonWeakWallHud"
		gui.Size = UDim2.fromScale(7.5, 1.4)
		gui.StudsOffset = Vector3.new(0, 5.4, 0)
		gui.AlwaysOnTop = true
		gui.MaxDistance = 180
		gui.Parent = weakPart
		local barBg = Instance.new("Frame")
		barBg.Position = UDim2.fromScale(0.1, 0.25)
		barBg.Size = UDim2.fromScale(0.8, 0.5)
		barBg.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
		barBg.BorderSizePixel = 0
		barBg.Parent = gui
		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(1, 1)
		fill.BackgroundColor3 = Color3.fromRGB(56, 189, 248)
		fill.BorderSizePixel = 0
		fill.Parent = barBg
		fillFrame = fill
	end
	model:SetAttribute("GimmickKind", "StonePrison")
	game:GetService("CollectionService"):AddTag(model, "BossGimmickTarget")
	model.Parent = visual.model
	visual.stonePrisons[prisonId] = {
		state = state,
		model = model,
		fillFrame = fillFrame,
	}
	Present.sendPacket(visual, {
		kind = "PrisonSpawn",
		resetSeq = runtime.bossResetSeq,
		castId = castId,
		stageId = 0,
		seq = 1,
		originX = state.x,
		originZ = state.z,
		floorY = floorY,
	}, nil)
	Present.emitBossSfx(visual, runtime, "BossPrisonTrap", 0, state.x, state.z)
end

function Present.stepStonePrisons(
	visual: FloorVisual,
	now: number,
	bodies: { [number]: { player: Player, root: BasePart, humanoid: Humanoid } }
)
	for id, entry in visual.stonePrisons do
		if entry.state.broken or now > entry.state.detonateAt + 0.35 then
			if entry.model.Parent ~= nil then
				entry.model:Destroy()
			end
			visual.stonePrisons[id] = nil
		elseif now <= entry.state.detonateAt then
			-- Server-authoritative containment: keep the trapped player inside the unbroken stone ring.
			local body = bodies[entry.state.trappedUserId]
			if body ~= nil and body.humanoid.Health > 0 then
				local pos = body.root.Position
				local dx = pos.X - entry.state.x
				local dz = pos.Z - entry.state.z
				local maxInside = math.max(2.0, entry.state.radius - 2.2)
				local distSq = dx * dx + dz * dz
				if distSq > maxInside * maxInside then
					local distVal = math.sqrt(distSq)
					local clampR = math.max(1.5, entry.state.radius - 2.6)
					local nx = entry.state.x + (dx / distVal) * clampR
					local nz = entry.state.z + (dz / distVal) * clampR
					body.root.CFrame = CFrame.new(nx, pos.Y, nz) * body.root.CFrame.Rotation
				end
			end
		end
	end
end

local bossConstCache: { [string]: number }? = nil

local function readBossConstNumber(key: string, fallback: number): number
	if bossConstCache == nil then
		local cache: { [string]: number } = {}
		for _, row in TableData.rows("ConstDataSheet") do
			local k = row.Key
			local v = tonumber(row.Value)
			if type(k) == "string" and v ~= nil and v == v then
				cache[k] = v
			end
		end
		bossConstCache = cache
	end
	local cached = (bossConstCache :: { [string]: number })[key]
	if cached ~= nil then
		return cached
	end
	return fallback
end

local function destroyNamedChild(parent: Instance?, name: string)
	if parent == nil then
		return
	end
	local child = parent:FindFirstChild(name)
	if child ~= nil then
		child:Destroy()
	end
end

function Present.clearDamageReductionAura(visual: FloorVisual)
	if visual.damageReductionAuraPart ~= nil then
		if visual.damageReductionAuraPart.Parent ~= nil then
			visual.damageReductionAuraPart:Destroy()
		end
		visual.damageReductionAuraPart = nil
	end
	if visual.bossModel ~= nil then
		destroyNamedChild(visual.bossModel, "BossDamageReductionAura")
		destroyNamedChild(visual.bossModel, "BossDamageReductionHighlight")
		visual.bossModel:SetAttribute("BossDamageReduction", 0)
	end
	destroyNamedChild(visual.model, "BossDamageReductionAura")
end

function Present.ensureDamageReductionAura(visual: FloorVisual, ratio: number)
	if visual.damageReductionAuraPart ~= nil then
		if visual.damageReductionAuraPart.Parent ~= nil then
			visual.damageReductionAuraPart:Destroy()
		end
		visual.damageReductionAuraPart = nil
	end
	destroyNamedChild(visual.model, "BossDamageReductionAura")
	if visual.bossModel == nil then
		return
	end
	visual.bossModel:SetAttribute("BossDamageReduction", ratio)
	destroyNamedChild(visual.bossModel, "BossDamageReductionAura")
	local highlight = visual.bossModel:FindFirstChild("BossDamageReductionHighlight")
	if highlight == nil or not highlight:IsA("Highlight") then
		if highlight ~= nil then
			highlight:Destroy()
		end
		highlight = Instance.new("Highlight")
		highlight.Name = "BossDamageReductionHighlight"
		highlight.Parent = visual.bossModel
	end
	local typed = highlight :: Highlight
	typed.Adornee = visual.bossModel
	typed.DepthMode = Enum.HighlightDepthMode.Occluded
	local spec = Present.telegraphVisualRules.resolveBossHighlightSpec("DamageReduction")
	typed.FillTransparency = spec.fillTransparency
	typed.OutlineTransparency = spec.outlineTransparency
	if ratio >= 0.8 then
		typed.FillColor = Color3.fromRGB(250, 204, 21)
		typed.OutlineColor = Color3.fromRGB(254, 240, 138)
	else
		typed.FillColor = Color3.fromRGB(56, 189, 248)
		typed.OutlineColor = Color3.fromRGB(186, 230, 253)
	end
end

function Present.clearReflectShield(visual: FloorVisual)
	if visual.reflectShieldPart ~= nil then
		if visual.reflectShieldPart.Parent ~= nil then
			visual.reflectShieldPart:Destroy()
		end
		visual.reflectShieldPart = nil
	end
	if visual.bossModel ~= nil then
		destroyNamedChild(visual.bossModel, "BossReflectShield")
		destroyNamedChild(visual.bossModel, "BossReflectHighlight")
		visual.bossModel:SetAttribute("BossReflectActive", false)
	end
	destroyNamedChild(visual.model, "BossReflectShield")
end

function Present.emitBossSfx(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	cueKey: string,
	stageId: number,
	originX: number?,
	originZ: number?
)
	if not Present.gimmickRules.shouldPlayBossCue(visual.playedBossCues, runtime.bossCastSeq, stageId, cueKey) then
		return
	end
	Present.sendPacket(visual, {
		kind = "BossSfx",
		resetSeq = runtime.bossResetSeq,
		castId = runtime.bossCastSeq,
		stageId = stageId,
		seq = 1,
		cueKey = cueKey,
		originX = if originX ~= nil then originX else visual.bossX,
		originZ = if originZ ~= nil then originZ else visual.bossZ,
		floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil),
	}, nil)
end

function Present.clearP046Reflect(visual: FloorVisual, runtime: DungeonRuntimeDomain.FloorRuntimeState?)
	if runtime ~= nil then
		if runtime.boss.reflectActive == true then
			local clock = os.clock()
			if clock ~= clock or math.abs(clock) == math.huge or clock < 0 then
				clock = 0
			end
			local prevUntil = runtime.reflectCooldownUntil
			if
				type(prevUntil) ~= "number"
				or prevUntil ~= prevUntil
				or math.abs(prevUntil) == math.huge
				or prevUntil < 0
			then
				prevUntil = 0
			end
			runtime.reflectCooldownUntil =
				math.max(prevUntil, clock + Present.gimmickRules.P046_POST_REFLECT_COOLDOWN_SEC)
		end
		runtime.boss.reflectActive = false
		runtime.boss.reflectStartedAt = nil
		if runtime.boss.damageStateOverride == "Reflect" then
			runtime.boss.damageStateOverride = nil
		end
	end
	visual.reflectWindowStartAt = nil
	visual.reflectWindowEndAt = nil
	visual.reflectWindowStartClock = nil
	visual.reflectVfxSent = false
	Present.clearReflectShield(visual)
end

-- Translucent icosahedron barrier. Lives beside the boss model so it never skews the boss bounds.
function Present.buildReflectShield(visual: FloorVisual, bossModel: Model)
	destroyNamedChild(visual.model, "BossReflectShield")
	local cyan = Color3.fromRGB(34, 211, 238)
	local purple = Color3.fromRGB(168, 85, 247)
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local measured = bossModel:GetAttribute("GymBodyHeight")
	local height = math.clamp(if type(measured) == "number" then measured else bossModel:GetExtentsSize().Y, 10, 36)
	local radius = height * 0.72
	local center = CFrame.new(visual.bossX, floorY + height * 0.5, visual.bossZ)

	local shell = makePart("BossReflectShield", Vector3.one * radius * 2, center, purple, visual.model, false)
	shell.Shape = Enum.PartType.Ball
	shell.Material = Enum.Material.ForceField
	shell.Transparency = 0.35
	shell.CastShadow = false
	shell:SetAttribute("ReflectEndAt", visual.reflectWindowEndAt)
	shell:SetAttribute("ReflectRadius", radius)
	visual.reflectShieldPart = shell

	local function piece(name: string, size: Vector3, cf: CFrame, color: Color3, transparency: number): Part
		local part = makePart(name, size, center * cf, color, shell, false, Enum.Material.Neon)
		part.Transparency = transparency
		part.CastShadow = false
		part:SetAttribute("BaseTransparency", transparency)
		part:SetAttribute("BaseOffset", cf)
		return part
	end
	local function edge(name: string, a: Vector3, b: Vector3, width: number, color: Color3, transparency: number)
		local mid = (a + b) / 2
		piece(name, Vector3.new(width, width, (b - a).Magnitude), CFrame.lookAt(mid, b), color, transparency)
	end

	local phi = (1 + math.sqrt(5)) / 2
	local verts: { Vector3 } = {}
	for _, s1 in { -1, 1 } do
		for _, s2 in { -1, 1 } do
			table.insert(verts, Vector3.new(0, s1, s2 * phi).Unit * radius)
			table.insert(verts, Vector3.new(s1, s2 * phi, 0).Unit * radius)
			table.insert(verts, Vector3.new(s2 * phi, 0, s1).Unit * radius)
		end
	end
	local edgeLen = radius * 1.0515
	for i, a in verts do
		for j = i + 1, #verts do
			local b = verts[j]
			if (b - a).Magnitude < edgeLen * 1.1 then
				edge("ShieldEdge", a, b, 0.4, if (i + j) % 2 == 0 then cyan else purple, 0.3)
			end
		end
		local out = a.Unit
		local spikeLen = radius * 0.28
		local tip = a + out * spikeLen * 0.5
		piece(
			"ShieldSpike",
			Vector3.new(0.9, 0.9, spikeLen),
			CFrame.lookAt(tip, tip + out) * CFrame.Angles(0, 0, math.pi / 4),
			purple,
			0.2
		)
	end
	-- Hexagonal band around the waist.
	for i = 0, 5 do
		local a0, a1 = i * math.pi / 3, (i + 1) * math.pi / 3
		local r = radius * 1.08
		edge(
			"ShieldRing",
			Vector3.new(math.cos(a0) * r, 0, math.sin(a0) * r),
			Vector3.new(math.cos(a1) * r, 0, math.sin(a1) * r),
			0.6,
			cyan,
			0.15
		)
	end
	-- Zigzag cracks, revealed shortly before the barrier breaks.
	for i = 0, 5 do
		local face = CFrame.Angles(0, i * math.pi / 3 + 0.5, 0)
		local prev = face * Vector3.new(0, radius * 0.6, -radius * 0.82)
		for k = 1, 4 do
			local y = radius * (0.6 - k * 0.3)
			local x = (if k % 2 == 0 then 0.14 else -0.14) * radius
			local z = -math.sqrt(math.max(1, radius * radius - x * x - y * y)) * 1.03
			local point = face * Vector3.new(x, y, z)
			edge("ShieldCrack", prev, point, 0.45, Color3.fromRGB(255, 255, 255), 1)
			prev = point
		end
	end
	game:GetService("CollectionService"):AddTag(shell, "BossReflectShield")
end

function Present.ensureReflectShield(visual: FloorVisual, cracking: boolean?)
	if visual.bossModel == nil then
		return
	end
	if visual.reflectShieldPart == nil or visual.reflectShieldPart.Parent == nil then
		Present.buildReflectShield(visual, visual.bossModel)
	end
	local shell = visual.reflectShieldPart
	if shell ~= nil and cracking == true and shell:GetAttribute("ReflectCracking") ~= true then
		shell:SetAttribute("ReflectCracking", true)
		for _, child in shell:GetChildren() do
			if child:IsA("BasePart") and child.Name == "ShieldCrack" then
				child.Transparency = 0
			end
		end
	end
	visual.bossModel:SetAttribute("BossReflectActive", true)
	destroyNamedChild(visual.bossModel, "BossReflectShield")
	local highlight = visual.bossModel:FindFirstChild("BossReflectHighlight")
	if highlight == nil or not highlight:IsA("Highlight") then
		if highlight ~= nil then
			highlight:Destroy()
		end
		highlight = Instance.new("Highlight")
		highlight.Name = "BossReflectHighlight"
		highlight.Parent = visual.bossModel
	end
	local typed = highlight :: Highlight
	typed.Adornee = visual.bossModel
	typed.DepthMode = Enum.HighlightDepthMode.Occluded
	local spec = Present.telegraphVisualRules.resolveBossHighlightSpec("StatusTint")
	typed.FillColor = Color3.fromRGB(168, 85, 247)
	typed.FillTransparency = spec.fillTransparency
	typed.OutlineColor = Color3.fromRGB(34, 211, 238)
	typed.OutlineTransparency = spec.outlineTransparency
end

function Present.clearBossClone(visual: FloorVisual)
	if visual.cloneModel ~= nil then
		if visual.cloneModel.Parent ~= nil then
			visual.cloneModel:Destroy()
		end
		visual.cloneModel = nil
	end
	visual.cloneExpireAt = nil
	visual.cloneDashStartAt = nil
	visual.cloneDashEndAt = nil
end

function Present.buildBossCloneModel(
	visual: FloorVisual,
	modelName: string,
	x: number,
	z: number,
	dirX: number,
	dirZ: number,
	fillColor: Color3,
	outlineColor: Color3,
	dashOpts: { startAt: number?, endAt: number?, length: number?, trailWidthScale: number? }?
): (Model, number)
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local model: Model? = nil
	local pivotY = floorY + 5.0
	local sourceBoss = visual.bossModel
	local cloneSpec = Present.telegraphVisualRules.resolveBossHighlightSpec("Afterimage")
	if sourceBoss ~= nil and sourceBoss.Parent ~= nil then
		local prevArchivable = sourceBoss.Archivable
		sourceBoss.Archivable = true
		local cloned = sourceBoss:Clone()
		sourceBoss.Archivable = prevArchivable
		if cloned ~= nil and cloned:IsA("Model") then
			cloned.Name = modelName
			for _, desc in cloned:GetDescendants() do
				if
					desc:IsA("BillboardGui")
					or desc:IsA("ProximityPrompt")
					or desc:IsA("Animator")
					or desc:IsA("Humanoid")
					or desc:IsA("LuaSourceContainer")
					or desc:IsA("Sound")
					or desc:IsA("Highlight")
				then
					desc:Destroy()
				elseif desc:IsA("BasePart") then
					desc.CanCollide = false
					desc.CanTouch = false
					desc.CanQuery = false
					desc.CastShadow = false
					desc.Massless = true
					if desc.Transparency < 0.95 then
						desc.Transparency = math.clamp(math.max(desc.Transparency, 0.25), 0, 0.88)
					end
				end
			end
			local cloneRoot = resolveBossRoot(cloned) or cloned.PrimaryPart
			if cloneRoot ~= nil then
				cloned.PrimaryPart = cloneRoot
				cloneRoot.Anchored = true
			end
			for _, desc in cloned:GetDescendants() do
				if desc:IsA("BasePart") and desc ~= cloneRoot then
					-- Keep RigidConstraint/Motor6D-bound parts (e.g. Tail) unanchored so Bone/rig animations carry them.
					local jointed = desc:FindFirstChildOfClass("RigidConstraint") ~= nil
						or desc:FindFirstChildOfClass("Motor6D") ~= nil
					desc.Anchored = not jointed
				end
			end
			ensureAnimationController(cloned)
			local highlight = Instance.new("Highlight")
			highlight.Name = "CloneSilhouetteHighlight"
			highlight.FillColor = fillColor
			highlight.FillTransparency = cloneSpec.fillTransparency
			highlight.OutlineColor = outlineColor
			highlight.OutlineTransparency = cloneSpec.outlineTransparency
			highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			highlight.Adornee = cloned
			highlight.Parent = cloned
			pivotY = visual.bossRootY
			local lookCf = CFrame.lookAt(Vector3.new(x, pivotY, z), Vector3.new(x + dirX, pivotY, z + dirZ))
			cloned:PivotTo(lookCf)
			model = cloned
		end
	end
	if model == nil then
		local fallback = Instance.new("Model")
		fallback.Name = modelName
		local lookCf = CFrame.lookAt(Vector3.new(x, pivotY, z), Vector3.new(x + dirX, pivotY, z + dirZ))
		local torso = makePart("CloneTorso", Vector3.new(6.5, 9.0, 5.2), lookCf, fillColor, fallback, false)
		torso.Material = Enum.Material.Neon
		torso.Transparency = cloneSpec.fillTransparency
		fallback.PrimaryPart = torso
		local highlight = Instance.new("Highlight")
		highlight.Name = "CloneSilhouetteHighlight"
		highlight.FillColor = fillColor
		highlight.FillTransparency = cloneSpec.fillTransparency
		highlight.OutlineColor = outlineColor
		highlight.OutlineTransparency = cloneSpec.outlineTransparency
		highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		highlight.Adornee = fallback
		highlight.Parent = fallback
		model = fallback
	end
	local aura = makePart(
		"CloneBaseAura",
		Vector3.new(0.45, 13.0, 13.0),
		CFrame.new(x, floorY + 0.25, z) * CFrame.Angles(0, 0, math.rad(90)),
		outlineColor,
		model :: Model,
		false
	)
	aura.Shape = Enum.PartType.Cylinder
	aura.Material = Enum.Material.Neon
	aura.Transparency = 0.35
	local cloneModel = model :: Model
	local trailHost = cloneModel.PrimaryPart
	local trailScale = if dashOpts ~= nil
			and type(dashOpts.trailWidthScale) == "number"
			and dashOpts.trailWidthScale > 0
		then dashOpts.trailWidthScale
		else 1
	if trailHost ~= nil then
		local topAtt = Instance.new("Attachment")
		topAtt.Name = "CloneTrailTop"
		topAtt.Position = Vector3.new(0, 3.5 * trailScale, 0)
		topAtt.Parent = trailHost
		local botAtt = Instance.new("Attachment")
		botAtt.Name = "CloneTrailBot"
		botAtt.Position = Vector3.new(0, -2.5 * trailScale, 0)
		botAtt.Parent = trailHost
		local trail = Instance.new("Trail")
		trail.Name = "CloneDashTrail"
		trail.Attachment0 = topAtt
		trail.Attachment1 = botAtt
		trail.Enabled = false
		trail.Lifetime = 0.28
		trail.MinLength = 0.2
		trail.LightEmission = 1
		trail.FaceCamera = true
		trail.WidthScale = NumberSequence.new(trailScale)
		trail.Color = ColorSequence.new(fillColor, outlineColor)
		trail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15),
			NumberSequenceKeypoint.new(1, 1),
		})
		trail.Parent = trailHost
	end
	local dashLength = if dashOpts ~= nil and type(dashOpts.length) == "number" then dashOpts.length else 44
	cloneModel:SetAttribute("CloneStartX", x)
	cloneModel:SetAttribute("CloneStartZ", z)
	cloneModel:SetAttribute("CloneDirX", dirX)
	cloneModel:SetAttribute("CloneDirZ", dirZ)
	cloneModel:SetAttribute("ClonePivotY", pivotY)
	cloneModel:SetAttribute("CloneDashLength", dashLength)
	cloneModel:SetAttribute("CloneSpawnAt", Workspace:GetServerTimeNow())
	if dashOpts ~= nil and dashOpts.startAt ~= nil then
		cloneModel:SetAttribute("CloneDashStartAt", dashOpts.startAt)
	end
	if dashOpts ~= nil and dashOpts.endAt ~= nil then
		cloneModel:SetAttribute("CloneDashEndAt", dashOpts.endAt)
	end
	game:GetService("CollectionService"):AddTag(cloneModel, "BossAnimatedClone")
	cloneModel.Parent = visual.model
	return cloneModel, pivotY
end

function Present.spawnBossClone(
	visual: FloorVisual,
	x: number,
	z: number,
	dirX: number,
	dirZ: number,
	expireAt: number,
	dashStartAt: number?,
	dashEndAt: number?,
	dashLength: number?
)
	Present.clearBossClone(visual)
	local length = dashLength or 58
	local model, pivotY = Present.buildBossCloneModel(
		visual,
		"BossShadowClone",
		x,
		z,
		dirX,
		dirZ,
		Color3.fromRGB(244, 63, 94),
		Color3.fromRGB(254, 205, 211),
		{
			startAt = dashStartAt,
			endAt = dashEndAt,
			length = length,
		}
	)
	visual.cloneModel = model
	visual.clonePivotY = pivotY
	visual.cloneStartX = x
	visual.cloneStartZ = z
	visual.cloneDirX = dirX
	visual.cloneDirZ = dirZ
	visual.cloneDashStartAt = dashStartAt
	visual.cloneDashEndAt = dashEndAt
	visual.cloneDashLength = length
	visual.cloneExpireAt = expireAt
end

function Present.clearSafeDome(visual: FloorVisual)
	if visual.safeDomeModel ~= nil then
		if visual.safeDomeModel.Parent ~= nil then
			visual.safeDomeModel:Destroy()
		end
		visual.safeDomeModel = nil
	end
	visual.activeSafeDome = nil
end

function Present.spawnSafeDome(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	castId: number,
	dome: any
)
	Present.clearSafeDome(visual)
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local model = Instance.new("Model")
	model.Name = "BossSafeDome"
	local dia = dome.radius * 2
	local shell = makePart(
		"DomeShell",
		Vector3.new(dia, dia, dia),
		CFrame.new(dome.x, floorY + 1.0, dome.z),
		Color3.fromRGB(34, 211, 238),
		model,
		false
	)
	shell.Shape = Enum.PartType.Ball
	shell.Material = Enum.Material.ForceField
	shell.Transparency = 0.35
	local pad = makePart(
		"DomeFloorPad",
		Vector3.new(0.4, dia, dia),
		CFrame.new(dome.x, floorY + 0.25, dome.z) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(103, 232, 249),
		model,
		false
	)
	pad.Shape = Enum.PartType.Cylinder
	pad.Material = Enum.Material.Neon
	pad.Transparency = 0.45
	model.PrimaryPart = pad

	model.Parent = visual.model
	visual.safeDomeModel = model
	visual.activeSafeDome = dome
	Present.emitBossSfx(visual, runtime, "BossDomeOpen", 0, dome.x, dome.z)
	Present.sendPacket(visual, {
		kind = "SafeDomeSpawn",
		resetSeq = runtime.bossResetSeq,
		castId = castId,
		stageId = 0,
		seq = 1,
		originX = dome.x,
		originZ = dome.z,
		floorY = floorY,
	}, nil)
end

function Present.clearChainTether(visual: FloorVisual)
	for _, beam in visual.chainBeamParts do
		if beam.Parent ~= nil then
			beam:Destroy()
		end
	end
	table.clear(visual.chainBeamParts)
	visual.chainTether = nil
end

function Present.spawnChainTether(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	castId: number,
	spawn: any,
	baseDamage: number
)
	Present.clearChainTether(visual)
	local tether = Present.gimmickRules.createChainTether(castId, spawn.userIds, spawn.expiresAt)
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local trackedIds = if type(tether.userIds) == "table" and #tether.userIds > 0
		then tether.userIds
		else { tether.userIdA }
	for _, uid in trackedIds do
		if uid ~= 0 then
			local beam = makePart(
				"BossChainTetherBeam",
				Vector3.new(0.85, 0.85, 4.0),
				CFrame.new(visual.bossX, floorY + 3.0, visual.bossZ),
				Color3.fromRGB(249, 115, 22),
				visual.model,
				false
			)
			beam.Material = Enum.Material.Neon
			beam:SetAttribute("ChainMode", "BossTether")
			beam:SetAttribute("ChainUserA", uid)
			beam:SetAttribute("ChainUserB", 0)
			beam:SetAttribute("ChainFloorY", floorY + 3.0)
			beam:SetAttribute("ChainBossX", visual.bossX)
			beam:SetAttribute("ChainBossZ", visual.bossZ)
			game:GetService("CollectionService"):AddTag(beam, "BossChainTether")
			table.insert(visual.chainBeamParts, beam)
		end
	end
	visual.chainTether = tether
	visual.chainBaseDamage = baseDamage
	Present.sendPacket(visual, {
		kind = "ChainSpawn",
		resetSeq = runtime.bossResetSeq,
		castId = castId,
		stageId = 0,
		seq = 1,
		mode = "BossTether",
		originX = visual.bossX,
		originZ = visual.bossZ,
		floorY = floorY,
	}, nil)
	Present.emitBossSfx(visual, runtime, "BossChainLink", 0)
end

function Present.clearSpearBarrier(visual: FloorVisual)
	if visual.spearModel ~= nil then
		if visual.spearModel.Parent ~= nil then
			visual.spearModel:Destroy()
		end
		visual.spearModel = nil
	end
	visual.spearBarrier = nil
	visual.spearFillFrame = nil
	visual.spearLabel = nil
	table.clear(visual.spearLastHitByUser)
end

function Present.hitSpearBarrier(visual: FloorVisual, hitWeight: number, now: number, userId: number?): boolean
	if visual.spearBarrier == nil then
		return false
	end
	if userId ~= nil then
		local lastAt = visual.spearLastHitByUser[userId]
		if lastAt ~= nil and (now - lastAt) < 0.20 then
			return false
		end
		visual.spearLastHitByUser[userId] = now
	end
	local outcome = Present.gimmickRules.recordSpearHit(visual.spearBarrier, hitWeight, now)
	visual.spearBarrier = outcome.nextBarrier
	if visual.spearFillFrame ~= nil and outcome.nextBarrier.hitsRequired > 0 then
		local remain = math.max(0, outcome.nextBarrier.hitsRequired - outcome.nextBarrier.hitsLanded)
		visual.spearFillFrame.Size = UDim2.fromScale(math.clamp(remain / outcome.nextBarrier.hitsRequired, 0, 1), 1)
	end
	if visual.spearLabel ~= nil then
		visual.spearLabel.Text = string.format(
			"%s (%d/%d)",
			Localization.getText(LocalizationKeys.Boss_Gimmick_WhiteSpear),
			outcome.nextBarrier.hitsLanded,
			outcome.nextBarrier.hitsRequired
		)
	end
	if outcome.brokenNow then
		Present.clearSpearBarrier(visual)
		if outcome.cancelBlast and visual.activePlan ~= nil then
			local firstBp = visual.activePlan.stages[1]
			if firstBp ~= nil and firstBp.stage.patternCode == "P034" then
				Present.cancelPlan(visual)
			end
		end
		if outcome.stunDurationSec > 0 then
			local current = world
			local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
			if runtime ~= nil and runtime.boss.phase ~= "Dead" then
				visual.p047GroggyStartAt = now
				visual.p047GroggyEndAt = now + outcome.stunDurationSec
				runtime.boss.damageStateOverride = "GroggyExpose"
				runtime.boss.phase = "Idle"
				runtime.boss.phaseElapsed = 0
				runtime.boss.activePattern = nil
				Present.sendPacket(visual, {
					kind = "GroggyBreak",
					resetSeq = runtime.bossResetSeq,
					castId = runtime.bossCastSeq,
					stageId = 0,
					seq = 1,
					originX = visual.bossX,
					originZ = visual.bossZ,
					floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil),
				}, nil)
			end
		end
	end
	return true
end

function Present.spawnSpearBarrier(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	castId: number,
	spawn: any
)
	Present.clearSpearBarrier(visual)
	local playerCount = math.max(1, math.floor((spawn.hitsRequired or 6) / Present.gimmickRules.P034_HITS_PER_PLAYER))
	local barrier = Present.gimmickRules.createSpearBarrier(castId, playerCount, spawn.expiresAt)
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local center = visual.layout.bossArenaCenter
	local dx = center.x - visual.bossX
	local dz = center.z - visual.bossZ
	local len = math.sqrt(dx * dx + dz * dz)
	local sx = if len > 1e-3 then visual.bossX + (dx / len) * 14 else visual.bossX + 14
	local sz = if len > 1e-3 then visual.bossZ + (dz / len) * 14 else visual.bossZ
	local model = Instance.new("Model")
	model.Name = "WhiteSpearBarrier"
	local shaft = makePart(
		"SpearShaft",
		Vector3.new(2.2, 16.0, 2.2),
		CFrame.new(sx, floorY + 8.0, sz),
		Color3.fromRGB(248, 250, 252),
		model,
		false
	)
	shaft.Material = Enum.Material.Neon
	local ring = makePart(
		"SpearBaseRing",
		Vector3.new(0.6, 12.0, 12.0),
		CFrame.new(sx, floorY + 0.35, sz) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(224, 242, 254),
		model,
		false
	)
	ring.Shape = Enum.PartType.Cylinder
	ring.Material = Enum.Material.Neon
	ring.Transparency = 0.35
	model.PrimaryPart = shaft

	local gui = Instance.new("BillboardGui")
	gui.Name = "WhiteSpearHud"
	gui.Size = UDim2.fromScale(9.5, 1.4)
	gui.StudsOffset = Vector3.new(0, 9.5, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 220
	gui.Parent = shaft
	local barBg = Instance.new("Frame")
	barBg.Position = UDim2.fromScale(0.1, 0.25)
	barBg.Size = UDim2.fromScale(0.8, 0.5)
	barBg.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
	barBg.BorderSizePixel = 0
	barBg.Parent = gui
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(248, 250, 252)
	fill.BorderSizePixel = 0
	fill.Parent = barBg

	model:SetAttribute("GimmickKind", "WhiteSpear")
	game:GetService("CollectionService"):AddTag(model, "BossGimmickTarget")
	model.Parent = visual.model
	visual.spearBarrier = barrier
	visual.spearModel = model
	visual.spearFillFrame = fill
	visual.spearLabel = nil
	Present.sendPacket(visual, {
		kind = "SpearSpawn",
		resetSeq = runtime.bossResetSeq,
		castId = castId,
		stageId = 0,
		seq = 1,
		originX = sx,
		originZ = sz,
		floorY = floorY,
	}, nil)
end

function Present.stepPhase4D(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	now: number,
	bodies: { [number]: { player: Player, root: BasePart, humanoid: Humanoid } }
)
	-- Clone dash motion & animation run at 60 FPS on clients via BossAnimatedClone attributes.
	if visual.cloneExpireAt ~= nil and now >= visual.cloneExpireAt then
		Present.clearBossClone(visual)
	end
	if visual.activeSafeDome ~= nil and now >= visual.activeSafeDome.expiresAt then
		Present.clearSafeDome(visual)
	end
	if visual.spearBarrier ~= nil and (visual.spearBarrier.broken or now > visual.spearBarrier.expiresAt + 0.3) then
		Present.clearSpearBarrier(visual)
	elseif visual.spearBarrier ~= nil then
		local aliveCount = 0
		for _, body in bodies do
			if body.humanoid.Health > 0 then
				aliveCount += 1
			end
		end
		visual.spearBarrier.hitsRequired =
			Present.gimmickRules.resolveSpearHitsRequired(aliveCount, visual.spearBarrier.hitsRequired)
	end
	if visual.chainTether ~= nil then
		local playersById: { [number]: { x: number, z: number, alive: boolean? } } = {}
		for userId, body in bodies do
			playersById[userId] = {
				x = body.root.Position.X,
				z = body.root.Position.Z,
				alive = body.humanoid.Health > 0,
			}
		end
		local res =
			Present.gimmickRules.stepChainTether(visual.chainTether, visual.bossX, visual.bossZ, playersById, now)
		visual.chainTether = res.nextTether
		if not res.nextTether.resolved then
			for _, beam in visual.chainBeamParts do
				if beam.Parent ~= nil then
					beam:SetAttribute("ChainBossX", visual.bossX)
					beam:SetAttribute("ChainBossZ", visual.bossZ)
				end
			end
		end
		for _, userId in res.tickPenaltyUserIds do
			local body = bodies[userId]
			if body ~= nil then
				Present.applyPhase2Hit(visual, runtime, body.player, body.root, body.humanoid, {
					damage = 0,
					damageMode = "MaxHpRatio",
					damageRatio = Present.gimmickRules.P028_TICK_MAX_HP_RATIO,
					impactType = "Flinch",
					knockbackDist = 0,
					downDurationSec = 0,
					bypassIFrame = true,
					noInterrupt = true,
					damageOnly = true,
					originX = visual.bossX,
					originZ = visual.bossZ,
					dirX = 0,
					dirZ = 1,
					hitstopSec = 0,
					cameraShakePreset = "None",
				}, "Gimmick")
			end
		end
		if res.dissolvedNow then
			if res.nextTether.brokenCleanly then
				Present.emitBossSfx(visual, runtime, "BossChainSnap", 0)
			end
			Present.clearChainTether(visual)
		end
	end
end

function Present.clearFrostAttributesForUsers(chillByUser: { [number]: number })
	for userId in chillByUser do
		local player = Players:GetPlayerByUserId(userId)
		if player ~= nil then
			if player:GetAttribute("BossFrostChill") ~= nil then
				player:SetAttribute("BossFrostChill", nil)
			end
			if player:GetAttribute("BossFrostState") ~= nil then
				player:SetAttribute("BossFrostState", nil)
			end
			if player:GetAttribute("BossChillDebuff") ~= nil then
				player:SetAttribute("BossChillDebuff", nil)
			end
		end
	end
end

function Present.clearBraziers(visual: FloorVisual)
	for _, model in visual.brazierModels do
		if model.Parent ~= nil then
			model:Destroy()
		end
	end
	table.clear(visual.brazierModels)
	table.clear(visual.braziers)
	Present.clearFrostAttributesForUsers(visual.chillByUser)
	Present.clearFrostAttributesForUsers(visual.chillDebuffRemainingByUser)
	table.clear(visual.chillByUser)
	table.clear(visual.chillDebuffRemainingByUser)
	visual.frostPauseUntil = nil
	for _, entry in visual.freezeIceBlocks do
		if entry.part.Parent ~= nil then
			entry.part:Destroy()
		end
	end
	table.clear(visual.freezeIceBlocks)
end

function Present.spawnBraziers(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	castId: number,
	braziers: { any },
	baseDamage: number
)
	for _, model in visual.brazierModels do
		if model.Parent ~= nil then
			model:Destroy()
		end
	end
	table.clear(visual.brazierModels)
	table.clear(visual.braziers)
	visual.frostBaseDamage = baseDamage
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	for _, b in braziers do
		table.insert(visual.braziers, b)
		local model = Instance.new("Model")
		model.Name = "BossWarmthBrazier"
		local pedestal = makePart(
			"BrazierPedestal",
			Vector3.new(3.2, 4.2, 3.2),
			CFrame.new(b.x, floorY + 2.1, b.z),
			Color3.fromRGB(71, 85, 105),
			model,
			false
		)
		pedestal.Material = Enum.Material.Metal
		local flame = makePart(
			"BrazierFlame",
			Vector3.new(3.4, 3.4, 3.4),
			CFrame.new(b.x, floorY + 5.2, b.z),
			Color3.fromRGB(251, 146, 60),
			model,
			false
		)
		flame.Shape = Enum.PartType.Ball
		flame.Material = Enum.Material.Neon
		local dia = (b.radius or 12.0) * 2
		local ring = makePart(
			"WarmthRing",
			Vector3.new(0.35, dia, dia),
			CFrame.new(b.x, floorY + 0.22, b.z) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(253, 186, 116),
			model,
			false
		)
		ring.Shape = Enum.PartType.Cylinder
		ring.Material = Enum.Material.Neon
		ring.Transparency = 0.65
		model.PrimaryPart = pedestal

		model.Parent = visual.model
		table.insert(visual.brazierModels, model)
	end
	Present.sendPacket(visual, {
		kind = "BrazierSpawn",
		resetSeq = runtime.bossResetSeq,
		castId = castId,
		stageId = 0,
		seq = 1,
		originX = visual.bossX,
		originZ = visual.bossZ,
		floorY = floorY,
	}, nil)
end

function Present.clearCrossBoomerangs(visual: FloorVisual)
	for _, model in visual.crossBoomerangModels do
		if model.Parent ~= nil then
			model:Destroy()
		end
	end
	table.clear(visual.crossBoomerangModels)
	table.clear(visual.crossBoomerangs)
end

function Present.spawnCrossBoomerangs(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	castId: number,
	booms: { any },
	soloMode: boolean
)
	Present.clearCrossBoomerangs(visual)
	visual.crossBoomerangSolo = soloMode
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local now = Workspace:GetServerTimeNow()
	for _, boom in booms do
		table.insert(visual.crossBoomerangs, boom)
		local model = Instance.new("Model")
		model.Name = "BossCrossBoomerang"
		local y = floorY + 3.2
		local bar = makePart(
			"BoomBar",
			Vector3.new(6.0, 1.2, 1.4),
			CFrame.new(boom.x, y, boom.z),
			Color3.fromRGB(56, 189, 248),
			model,
			false
		)
		bar.Material = Enum.Material.Neon
		local blade = makePart(
			"BoomCross",
			Vector3.new(1.4, 1.2, 6.0),
			CFrame.new(boom.x, y, boom.z),
			Color3.fromRGB(224, 242, 254),
			model,
			false
		)
		blade.Material = Enum.Material.Neon
		model.PrimaryPart = bar
		model:SetAttribute("MotionX", boom.x)
		model:SetAttribute("MotionY", y)
		model:SetAttribute("MotionZ", boom.z)
		model:SetAttribute("MotionVelX", 0)
		model:SetAttribute("MotionVelZ", 0)
		model:SetAttribute("MotionUpdatedAt", now)
		model:SetAttribute("MotionSpinSpeed", 9.0)
		game:GetService("CollectionService"):AddTag(model, "BossSmoothMover")
		model.Parent = visual.model
		visual.crossBoomerangModels[boom.boomId] = model
	end
	Present.sendPacket(visual, {
		kind = "BoomerangSpawn",
		resetSeq = runtime.bossResetSeq,
		castId = castId,
		stageId = 0,
		seq = 1,
		originX = visual.bossX,
		originZ = visual.bossZ,
		floorY = floorY,
	}, nil)
end

function Present.clearFrostShrink(visual: FloorVisual)
	if visual.frostShrinkModel ~= nil then
		if visual.frostShrinkModel.Parent ~= nil then
			visual.frostShrinkModel:Destroy()
		end
		visual.frostShrinkModel = nil
	end
	visual.frostShrinkStartAt = nil
	visual.lastFrostShrinkTickAt = 0
end

function Present.ensureFrostShrinkRing(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	castId: number,
	startAt: number,
	baseDamage: number
)
	visual.frostShrinkBaseDamage = baseDamage
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local center = visual.layout.bossArenaCenter
	if visual.frostShrinkStartAt == nil then
		visual.frostShrinkStartAt = startAt
		visual.lastFrostShrinkTickAt = startAt
	end
	if visual.frostShrinkModel == nil or visual.frostShrinkModel.Parent == nil then
		-- 60 FPS client-side shrink visuals driven by BossFrostShrinkRing attributes; zero 10 Hz server part churn.
		local anchor = Instance.new("Model")
		anchor.Name = "BossFrostShrinkAnchor"
		anchor:SetAttribute("FrostCenterX", center.x)
		anchor:SetAttribute("FrostCenterZ", center.z)
		anchor:SetAttribute("FrostArenaRadius", visual.layout.bossArenaRadius)
		anchor:SetAttribute("FrostStartAt", visual.frostShrinkStartAt)
		anchor:SetAttribute("FrostFloorY", floorY)
		anchor:SetAttribute("FrostSegCount", 24)
		game:GetService("CollectionService"):AddTag(anchor, "BossFrostShrinkRing")
		anchor.Parent = visual.model
		visual.frostShrinkModel = anchor
	end
	Present.sendPacket(visual, {
		kind = "FrostShrinkStart",
		resetSeq = runtime.bossResetSeq,
		castId = castId,
		stageId = 0,
		seq = 1,
		originX = center.x,
		originZ = center.z,
		floorY = floorY,
	}, nil)
end

function Present.clearMovingSafeRing(visual: FloorVisual)
	if visual.movingSafeRingModel ~= nil then
		if visual.movingSafeRingModel.Parent ~= nil then
			visual.movingSafeRingModel:Destroy()
		end
		visual.movingSafeRingModel = nil
	end
	for _, entry in visual.p061Clones do
		if entry.model.Parent ~= nil then
			entry.model:Destroy()
		end
	end
	table.clear(visual.p061Clones)
	visual.movingSafeRing = nil
end

function Present.spawnMovingSafeRing(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	castId: number,
	ring: any,
	cloneCount: number,
	now: number,
	planStages: { any }?
)
	Present.clearMovingSafeRing(visual)
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local rx, rz = Present.gimmickRules.sampleMovingSafeRing(ring, now)
	local dia = (ring.ringRadius or 13.0) * 2
	local model = Instance.new("Model")
	model.Name = "BossMovingSafeRing"
	local pad = makePart(
		"MovingSafePad",
		Vector3.new(0.45, dia, dia),
		CFrame.new(rx, floorY + 0.30, rz) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(34, 211, 238),
		model,
		false
	)
	pad.Shape = Enum.PartType.Cylinder
	pad.Material = Enum.Material.Neon
	pad.Transparency = 0.40
	local beacon = makePart(
		"MovingSafeBeacon",
		Vector3.new(2.2, 10.0, 2.2),
		CFrame.new(rx, floorY + 5.0, rz),
		Color3.fromRGB(165, 243, 252),
		model,
		false
	)
	beacon.Material = Enum.Material.ForceField
	beacon.Transparency = 0.30
	model.PrimaryPart = pad

	model:SetAttribute("RingCenterX", ring.centerX)
	model:SetAttribute("RingCenterZ", ring.centerZ)
	model:SetAttribute("RingOrbitR", ring.orbitRadius)
	model:SetAttribute("RingStartAngle", ring.startAngleRad)
	model:SetAttribute("RingAngularSpeed", ring.angularSpeedRad)
	model:SetAttribute("RingStartTime", ring.startServerTime)
	model:SetAttribute("RingFloorY", floorY)
	game:GetService("CollectionService"):AddTag(model, "BossMovingRing")
	model.Parent = visual.model
	visual.movingSafeRingModel = model
	visual.movingSafeRing = ring

	local center = visual.layout.bossArenaCenter
	local count = math.max(1, math.floor(cloneCount))
	local spawnRadius = 22
	for i = 1, count do
		local angle = (i - 1) * (math.pi * 2 / count)
		local cx = center.x + math.cos(angle) * spawnRadius
		local cz = center.z + math.sin(angle) * spawnRadius
		local dx = center.x - cx
		local dz = center.z - cz
		local dLen = math.max(1e-3, math.sqrt(dx * dx + dz * dz))
		local ndx, ndz = dx / dLen, dz / dLen
		local stageBp = if type(planStages) == "table" then planStages[i] else nil
		local preDashStart = if stageBp ~= nil then stageBp.stage.hitStartServerTime - 0.10 else nil
		local preDashEnd = if preDashStart ~= nil then preDashStart + 0.55 else nil
		local cloneModel, pivotY = Present.buildBossCloneModel(
			visual,
			"BossP061Clone_" .. tostring(i),
			cx,
			cz,
			ndx,
			ndz,
			Color3.fromRGB(192, 132, 252),
			Color3.fromRGB(244, 114, 182),
			{
				startAt = preDashStart,
				endAt = preDashEnd,
				length = 44,
				trailWidthScale = 1.5,
			}
		)
		table.insert(visual.p061Clones, {
			model = cloneModel,
			startX = cx,
			startZ = cz,
			dirX = ndx,
			dirZ = ndz,
			pivotY = pivotY,
			dashStartAt = preDashStart,
			dashEndAt = preDashEnd,
		})
	end

	Present.sendPacket(visual, {
		kind = "MovingSafeRingSpawn",
		resetSeq = runtime.bossResetSeq,
		castId = castId,
		stageId = 0,
		seq = 1,
		originX = rx,
		originZ = rz,
		floorY = floorY,
	}, nil)
end

function Present.clearPhase5All(visual: FloorVisual)
	Present.clearBraziers(visual)
	Present.clearCrossBoomerangs(visual)
	Present.clearFrostShrink(visual)
	Present.clearMovingSafeRing(visual)
end

function Present.stepPhase5(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	now: number,
	dt: number,
	bodies: { [number]: { player: Player, root: BasePart, humanoid: Humanoid } }
)
	if runtime.boss.phase == "Dead" then
		return
	end
	local playerList: { { userId: number, x: number, z: number, alive: boolean? } } = {}
	for userId, body in bodies do
		table.insert(playerList, {
			userId = userId,
			x = body.root.Position.X,
			z = body.root.Position.Z,
			alive = body.humanoid.Health > 0,
		})
	end

	-- Prune expired freeze ice blocks
	for i = #visual.freezeIceBlocks, 1, -1 do
		local entry = visual.freezeIceBlocks[i]
		if now >= entry.expiresAt then
			if entry.part.Parent ~= nil then
				entry.part:Destroy()
			end
			table.remove(visual.freezeIceBlocks, i)
		end
	end

	-- P022: Warmth Braziers & Frostbite accumulation + real-time HUD sync
	if #visual.braziers > 0 then
		local prevChill = visual.chillByUser
		if #playerList > 0 then
			local frost = Present.gimmickRules.stepFrostbite(
				visual.chillByUser,
				visual.braziers,
				playerList,
				dt,
				now,
				visual.frostPauseUntil
			)
			visual.chillByUser = frost.nextChillByUser
			local pausedNow = visual.frostPauseUntil ~= nil and now < visual.frostPauseUntil
			local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
			for userId, body in bodies do
				local chillVal = math.clamp(math.floor((visual.chillByUser[userId] or 0) + 0.5), 0, 100)
				local inWarmth = false
				for _, b in visual.braziers do
					if b.lit == true then
						local bdx = body.root.Position.X - b.x
						local bdz = body.root.Position.Z - b.z
						if math.sqrt(bdx * bdx + bdz * bdz) <= (b.radius or 12.0) then
							inWarmth = true
							break
						end
					end
				end
				local frostState = if inWarmth then "Warming" elseif pausedNow then "Paused" else "Chilling"
				if body.player:GetAttribute("BossFrostChill") ~= chillVal then
					body.player:SetAttribute("BossFrostChill", chillVal)
				end
				if body.player:GetAttribute("BossFrostState") ~= frostState then
					body.player:SetAttribute("BossFrostState", frostState)
				end
			end
			for _, userId in frost.frozenUserIds do
				local body = bodies[userId]
				if body ~= nil then
					Present.sendPacket(visual, {
						kind = "PlayerFrozen",
						resetSeq = runtime.bossResetSeq,
						castId = runtime.bossCastSeq,
						stageId = 0,
						seq = 1,
						originX = body.root.Position.X,
						originZ = body.root.Position.Z,
						floorY = floorY,
					}, userId)
					visual.chillDebuffRemainingByUser[userId] = Present.gimmickRules.P022_CHILL_DEBUFF_DURATION_SEC
					body.player:SetAttribute("BossChillDebuff", true)
					Present.applyPhase2Hit(visual, runtime, body.player, body.root, body.humanoid, {
						damage = math.max(10, visual.frostBaseDamage * 0.85),
						impactType = "Knockdown",
						knockbackDist = 8,
						downDurationSec = 1.2,
						originX = visual.bossX,
						originZ = visual.bossZ,
						dirX = 0,
						dirZ = 1,
						hitstopSec = 0.05,
						cameraShakePreset = "Medium",
					}, "Gimmick")
				end
			end
		end
		-- Step 10s Chill debuff (30% move & attack speed; decays 3x faster inside a lit Warmth Brazier).
		for userId, remain in pairs(visual.chillDebuffRemainingByUser) do
			local body = bodies[userId]
			if body == nil or body.humanoid.Health <= 0 then
				visual.chillDebuffRemainingByUser[userId] = nil
				local p = Players:GetPlayerByUserId(userId)
				if p ~= nil and p:GetAttribute("BossChillDebuff") ~= nil then
					p:SetAttribute("BossChillDebuff", nil)
				end
			else
				local inWarmth = false
				for _, b in visual.braziers do
					if b.lit == true then
						local bdx = body.root.Position.X - b.x
						local bdz = body.root.Position.Z - b.z
						if math.sqrt(bdx * bdx + bdz * bdz) <= (b.radius or 12.0) then
							inWarmth = true
							break
						end
					end
				end
				local decayMult = if inWarmth then Present.gimmickRules.P022_CHILL_WARM_DECAY_MULT else 1.0
				local nextRemain = remain - dt * decayMult
				if nextRemain <= 0 then
					visual.chillDebuffRemainingByUser[userId] = nil
					if body.player:GetAttribute("BossChillDebuff") ~= nil then
						body.player:SetAttribute("BossChillDebuff", nil)
					end
				else
					visual.chillDebuffRemainingByUser[userId] = nextRemain
					if body.player:GetAttribute("BossChillDebuff") ~= true then
						body.player:SetAttribute("BossChillDebuff", true)
					end
				end
			end
		end
		-- Clear frost attributes for players who died or left combat
		for userId in prevChill do
			if bodies[userId] == nil then
				local p = Players:GetPlayerByUserId(userId)
				if p ~= nil then
					if p:GetAttribute("BossFrostChill") ~= nil then
						p:SetAttribute("BossFrostChill", nil)
					end
					if p:GetAttribute("BossFrostState") ~= nil then
						p:SetAttribute("BossFrostState", nil)
					end
				end
			end
		end
	end

	-- P031: Cross-Collision Homing Boomerangs (60 FPS visuals on client via BossSmoothMover)
	if #visual.crossBoomerangs > 0 then
		local prevBoomPos: { [number]: { x: number, z: number } } = {}
		for _, prev in visual.crossBoomerangs do
			prevBoomPos[prev.boomId] = { x = prev.x, z = prev.z }
		end
		local res = Present.gimmickRules.stepCrossBoomerangs(
			visual.crossBoomerangs,
			visual.bossX,
			visual.bossZ,
			visual.crossBoomerangSolo,
			playerList,
			dt,
			now
		)
		visual.crossBoomerangs = res.nextBoomerangs
		local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
		local invDt = if dt > 1e-4 then 1 / dt else 0
		local aliveAny = false
		for _, boom in visual.crossBoomerangs do
			local model = visual.crossBoomerangModels[boom.boomId]
			if boom.destroyed == true then
				if model ~= nil then
					if model.Parent ~= nil then
						model:Destroy()
					end
					visual.crossBoomerangModels[boom.boomId] = nil
				end
			else
				aliveAny = true
				if model ~= nil then
					local prev = prevBoomPos[boom.boomId]
					local vx = if prev ~= nil then (boom.x - prev.x) * invDt else 0
					local vz = if prev ~= nil then (boom.z - prev.z) * invDt else 0
					model:SetAttribute("MotionX", boom.x)
					model:SetAttribute("MotionZ", boom.z)
					model:SetAttribute("MotionVelX", vx)
					model:SetAttribute("MotionVelZ", vz)
					model:SetAttribute("MotionUpdatedAt", now)
				end
			end
		end
		if res.shatteredByCrossOrBoss then
			visual.frostPauseUntil = now + res.frostPauseSec
			local b13WeakenSec =
				readBossConstNumber("BossB13WeakenDurationSec", Present.gimmickRules.P031_WEAKEN_DURATION_SEC)
			if b13WeakenSec > 0 then
				visual.bossWeakenUntil = math.max(visual.bossWeakenUntil, now + b13WeakenSec)
				visual.bossWeakenMult = Present.gimmickRules.P031_WEAKEN_DAMAGE_MULT
			end
			Present.emitBossSfx(visual, runtime, "BossBoomerangClash", 0)
			Present.sendPacket(visual, {
				kind = "FrostPaused",
				resetSeq = runtime.bossResetSeq,
				castId = runtime.bossCastSeq,
				stageId = 0,
				seq = 1,
				originX = visual.bossX,
				originZ = visual.bossZ,
				floorY = floorY,
			}, nil)
		end
		for _, hit in res.hitEvents do
			local body = bodies[hit.userId]
			if body ~= nil then
				Present.applyPhase2Hit(visual, runtime, body.player, body.root, body.humanoid, {
					damage = hit.damage,
					impactType = "Knockback",
					knockbackDist = 12,
					downDurationSec = 0,
					originX = visual.bossX,
					originZ = visual.bossZ,
					dirX = 0,
					dirZ = 1,
					hitstopSec = 0.05,
					cameraShakePreset = "Medium",
				}, "Unblockable")
			end
		end
		if not aliveAny then
			Present.clearCrossBoomerangs(visual)
		end
	end

	-- P025: Arctic Fury Outer Arena Shrink (60 FPS visuals on client; server owns 0.60s outer damage ticks)
	if visual.frostShrinkStartAt ~= nil and now >= visual.frostShrinkStartAt then
		local center = visual.layout.bossArenaCenter
		local arenaRadius = visual.layout.bossArenaRadius
		local safeRadius = Present.gimmickRules.computeShrinkSafeRadius(arenaRadius, visual.frostShrinkStartAt, now)
		local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
		if now - visual.lastFrostShrinkTickAt >= 0.60 then
			visual.lastFrostShrinkTickAt = now
			for userId, body in bodies do
				if body.humanoid.Health > 0 then
					local dx = body.root.Position.X - center.x
					local dz = body.root.Position.Z - center.z
					if math.sqrt(dx * dx + dz * dz) > safeRadius then
						Present.sendPacket(visual, {
							kind = "FrostShrinkTick",
							resetSeq = runtime.bossResetSeq,
							castId = runtime.bossCastSeq,
							stageId = 0,
							seq = 1,
							originX = body.root.Position.X,
							originZ = body.root.Position.Z,
							floorY = floorY,
						}, userId)
						Present.applyPhase2Hit(visual, runtime, body.player, body.root, body.humanoid, {
							damage = math.max(10, visual.frostShrinkBaseDamage * 0.45),
							damageMode = "MaxHpRatio",
							damageRatio = Present.gimmickRules.P025_OUTER_TICK_MAX_HP_RATIO,
							impactType = "Flinch",
							knockbackDist = 0,
							downDurationSec = 0,
							bypassIFrame = false,
							noInterrupt = true,
							damageOnly = true,
							originX = body.root.Position.X + dx,
							originZ = body.root.Position.Z + dz,
							dirX = -dx,
							dirZ = -dz,
							hitstopSec = 0,
							cameraShakePreset = "None",
						}, "Unblockable")
					end
				end
			end
		end
	end

	-- P061: Moving Safe Ring orbit & Clone dash motion run smoothly at 60 FPS on clients.
	if visual.movingSafeRing ~= nil and now >= visual.movingSafeRing.expiresAt then
		Present.clearMovingSafeRing(visual)
	end
end

function Present.spawnCoverRocks(
	visual: FloorVisual,
	rocks: { any },
	_centerX: number,
	_centerZ: number,
	expiresAt: number
)
	for _, model in visual.coverRockModels do
		if model.Parent ~= nil then
			model:Destroy()
		end
	end
	table.clear(visual.coverRockModels)
	visual.coverRocks = rocks
	visual.coverRocksExpireAt = expiresAt
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	for _, rock in rocks do
		local model = Instance.new("Model")
		model.Name = "CoverRock_" .. tostring(rock.rockId)
		local r = rock.radius
		local body = makePart(
			"RockBody",
			Vector3.new(r * 2, 11, r * 2),
			CFrame.new(rock.x, floorY + 5.5, rock.z),
			Color3.fromRGB(100, 116, 139),
			model,
			true
		)
		body.Material = Enum.Material.Rock
		model.PrimaryPart = body

		model.Parent = visual.model
		table.insert(visual.coverRockModels, model)
	end
end

function Present.spawnArenaPillars(visual: FloorVisual, pillars: { any }, expiresAt: number)
	for _, model in visual.arenaPillarModels do
		if model.Parent ~= nil then
			model:Destroy()
		end
	end
	table.clear(visual.arenaPillarModels)
	visual.arenaPillars = pillars
	visual.arenaPillarsExpireAt = expiresAt
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	for _, pillar in pillars do
		local model = Instance.new("Model")
		model.Name = "ArenaPillar_" .. tostring(pillar.pillarId)
		local r = pillar.radius
		local col = makePart(
			"PillarColumn",
			Vector3.new(13, r * 2, r * 2),
			CFrame.new(pillar.x, floorY + 6.5, pillar.z) * CFrame.Angles(0, 0, math.pi * 0.5),
			Color3.fromRGB(180, 140, 92),
			model,
			true
		)
		col.Shape = Enum.PartType.Cylinder
		col.Material = Enum.Material.Slate
		local ring = makePart(
			"TargetBand",
			Vector3.new(0.8, r * 2 + 0.6, r * 2 + 0.6),
			CFrame.new(pillar.x, floorY + 4.5, pillar.z) * CFrame.Angles(0, 0, math.pi * 0.5),
			Color3.fromRGB(250, 204, 21),
			model,
			false
		)
		ring.Shape = Enum.PartType.Cylinder
		ring.Material = Enum.Material.Neon
		model.PrimaryPart = col
		model.Parent = visual.model
		table.insert(visual.arenaPillarModels, model)
	end
end

function Present.spawnTrackingDumbbells(visual: FloorVisual, spawns: { any }, now: number)
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	for _, spawn in spawns do
		visual.nextDumbbellId += 1
		local orbId = visual.nextDumbbellId
		local state = Present.gimmickRules.createTrackingDumbbell(
			orbId,
			spawn.targetUserId,
			spawn.x,
			spawn.z,
			spawn.damage,
			now,
			spawn.armedAt
		)
		table.insert(visual.trackingDumbbells, state)
		local model = Instance.new("Model")
		model.Name = "TrackingDumbbell_" .. tostring(orbId)
		local y = floorY + 3.4
		local bar = makePart(
			"Handle",
			Vector3.new(5.2, 1.1, 1.1),
			CFrame.new(spawn.x, y, spawn.z),
			Color3.fromRGB(239, 68, 68),
			model,
			false
		)
		bar.Material = Enum.Material.Neon
		local leftPlate = makePart(
			"LeftPlate",
			Vector3.new(1.4, 3.6, 3.6),
			CFrame.new(spawn.x - 2.6, y, spawn.z),
			Color3.fromRGB(250, 204, 21),
			model,
			false
		)
		leftPlate.Shape = Enum.PartType.Cylinder
		leftPlate.Material = Enum.Material.Neon
		local rightPlate = makePart(
			"RightPlate",
			Vector3.new(1.4, 3.6, 3.6),
			CFrame.new(spawn.x + 2.6, y, spawn.z),
			Color3.fromRGB(250, 204, 21),
			model,
			false
		)
		rightPlate.Shape = Enum.PartType.Cylinder
		rightPlate.Material = Enum.Material.Neon
		model.PrimaryPart = bar
		model:SetAttribute("MotionX", spawn.x)
		model:SetAttribute("MotionY", y)
		model:SetAttribute("MotionZ", spawn.z)
		model:SetAttribute("MotionVelX", 0)
		model:SetAttribute("MotionVelZ", 0)
		model:SetAttribute("MotionUpdatedAt", now)
		model:SetAttribute("MotionSpinSpeed", 18.0)
		if type(spawn.armedAt) == "number" then
			model:SetAttribute("DumbbellArmedAt", spawn.armedAt)
		end
		game:GetService("CollectionService"):AddTag(model, "BossSmoothMover")
		model.Parent = visual.model
		visual.dumbbellModels[orbId] = model
	end
end

-- P058 pillar crash: knock the boss down with GroggyExpose for the whole window.
function Present.triggerPillarCrashKnockdown(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	downSec: number
): boolean
	local boss = runtime.boss
	if downSec <= 0 or boss.phase == "Dead" or boss.hp <= 0 then
		return false
	end
	local remaining = if boss.phase == "KnockedDown" or boss.phase == "Stunned"
		then math.max(0, boss.statusDuration - boss.phaseElapsed)
		else 0
	Present.cancelStage(visual)
	visual.p047GroggyStartAt = nil
	visual.p047GroggyEndAt = nil
	visual.exhaustedStartAt = nil
	visual.exhaustedEndAt = nil
	visual.exhaustedCueSent = false
	visual.pendingWallCrashAt = nil
	visual.pendingWallCrashCastId = nil
	visual.leapArcStartAt = nil
	visual.leapArcEndAt = nil
	local nextBoss = table.clone(runtime.boss)
	nextBoss.phase = "KnockedDown"
	nextBoss.phaseElapsed = 0
	nextBoss.statusDuration = math.max(downSec, remaining)
	nextBoss.activePattern = nil
	nextBoss.facingLocked = false
	nextBoss.movedDistInPattern = 0
	nextBoss.damageStateOverride = "GroggyExpose"
	runtime.boss = nextBoss
	-- Shares the Tail-break guard that keeps GroggyExpose through plan cleanup.
	visual.tailBreakGroggy = true
	return true
end

function Present.stepPhase4B(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	now: number,
	dt: number,
	bodies: { [number]: { player: Player, root: BasePart, humanoid: Humanoid } }
)
	if visual.coverRocksExpireAt ~= nil and now >= visual.coverRocksExpireAt then
		for _, model in visual.coverRockModels do
			if model.Parent ~= nil then
				model:Destroy()
			end
		end
		table.clear(visual.coverRockModels)
		table.clear(visual.coverRocks)
		visual.coverRocksExpireAt = nil
	end
	if visual.arenaPillarsExpireAt ~= nil and now >= visual.arenaPillarsExpireAt then
		for _, model in visual.arenaPillarModels do
			if model.Parent ~= nil then
				model:Destroy()
			end
		end
		table.clear(visual.arenaPillarModels)
		table.clear(visual.arenaPillars)
		visual.arenaPillarsExpireAt = nil
	end
	if #visual.trackingDumbbells == 0 then
		return
	end
	local playerRows = {}
	for userId, body in bodies do
		table.insert(playerRows, {
			userId = userId,
			x = body.root.Position.X,
			z = body.root.Position.Z,
			alive = body.humanoid.Health > 0,
		})
	end
	local prevOrbPos: { [number]: { x: number, z: number } } = {}
	for _, prev in visual.trackingDumbbells do
		prevOrbPos[prev.orbId] = { x = prev.x, z = prev.z }
	end
	local stepResult =
		Present.gimmickRules.stepTrackingDumbbells(visual.trackingDumbbells, visual.arenaPillars, playerRows, dt, now)
	visual.trackingDumbbells = stepResult.nextDumbbells
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local invDt = if dt > 1e-4 then 1 / dt else 0
	local aliveIds: { [number]: boolean } = {}
	for _, orb in stepResult.nextDumbbells do
		aliveIds[orb.orbId] = true
		local model = visual.dumbbellModels[orb.orbId]
		if model ~= nil then
			local prev = prevOrbPos[orb.orbId]
			local vx = if prev ~= nil then (orb.x - prev.x) * invDt else 0
			local vz = if prev ~= nil then (orb.z - prev.z) * invDt else 0
			model:SetAttribute("MotionX", orb.x)
			model:SetAttribute("MotionZ", orb.z)
			model:SetAttribute("MotionVelX", vx)
			model:SetAttribute("MotionVelZ", vz)
			model:SetAttribute("MotionUpdatedAt", now)
		end
	end
	for orbId, model in visual.dumbbellModels do
		if not aliveIds[orbId] then
			if model.Parent ~= nil then
				model:Destroy()
			end
			visual.dumbbellModels[orbId] = nil
		end
	end
	for _, hit in stepResult.hitEvents do
		local body = bodies[hit.userId]
		if body ~= nil then
			Present.applyPhase2Hit(visual, runtime, body.player, body.root, body.humanoid, {
				damage = hit.damage,
				damageMode = "MaxHpRatio",
				damageRatio = Present.gimmickRules.P058_DUMBBELL_MAX_HP_RATIO,
				impactType = "Knockback",
				knockbackDist = 12,
				downDurationSec = 0,
				originX = visual.bossX,
				originZ = visual.bossZ,
				dirX = 0,
				dirZ = 1,
				hitstopSec = 0.05,
				cameraShakePreset = "Medium",
			}, "Unblockable")
		end
	end
	if #stepResult.pillarCollisions > 0 and stepResult.weakenDurationSec > 0 then
		local b7WeakenSec =
			readBossConstNumber("BossB7WeakenDurationSec", Present.gimmickRules.P058_WEAKEN_DURATION_SEC)
		visual.bossWeakenUntil = math.max(visual.bossWeakenUntil, now + b7WeakenSec)
		visual.bossWeakenMult = stepResult.weakenDamageMult
		local knockedDown = Present.triggerPillarCrashKnockdown(visual, runtime, stepResult.bossKnockdownSec)
		Present.emitBossSfx(visual, runtime, "BossWeakenBreak", 0)
		for _, col in stepResult.pillarCollisions do
			Present.emitBossSfx(visual, runtime, "BossPillarCrash", 0, col.x, col.z)
			Present.sendPacket(visual, {
				kind = "PillarSmash",
				resetSeq = runtime.bossResetSeq,
				castId = runtime.bossCastSeq,
				stageId = 0,
				seq = 1,
				knockedDown = knockedDown,
				bossX = visual.bossX,
				bossZ = visual.bossZ,
				originX = col.x,
				originZ = col.z,
				floorY = floorY,
			}, nil)
		end
	end
end

function Present.damageCleanseFlower(visual: FloorVisual, flowerId: number, damage: number, now: number)
	local entry = visual.cleanseFlowers[flowerId]
	if entry == nil then
		return
	end
	local current = world
	local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
	local resetSeq = if runtime ~= nil then runtime.bossResetSeq else visual.hazardWorld.resetSeq
	local castId = if runtime ~= nil then runtime.bossCastSeq else visual.planCastId
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local outcome = Present.gimmickRules.damageCleanseFlower(entry.state, damage, now, resetSeq, castId, floorY)
	entry.state = outcome.nextFlower
	if entry.fillFrame ~= nil and entry.state.maxHp > 0 then
		local ratio = math.clamp(entry.state.hp / entry.state.maxHp, 0, 1)
		entry.fillFrame.Size = UDim2.fromScale(ratio, 1)
	end
	if outcome.destroyedNow then
		if entry.model.Parent ~= nil then
			entry.model:Destroy()
		end
		visual.cleanseFlowers[flowerId] = nil
		local spec = outcome.cleanseHazardSpec
		if spec ~= nil then
			local reserved, nextWorld, ids = Present.hazardRules.reserveGroup(visual.hazardWorld, { spec })
			local hazardId = ids[1]
			if reserved and hazardId ~= nil then
				visual.hazardWorld = nextWorld
				local packet = {
					kind = "Spawn",
					resetSeq = resetSeq,
					castId = castId,
					stageId = 1000 + hazardId,
					patternCode = "P051",
					defenseTag = "Gimmick",
					hitMode = "Periodic",
					geometry = spec.geometry,
					originX = spec.originX,
					originZ = spec.originZ,
					dirX = 0,
					dirZ = 1,
					floorY = spec.floorY,
					startServerTime = spec.startTime,
					lockAtServerTime = spec.startTime,
					hitStartServerTime = spec.hitStartTime,
					hitEndServerTime = spec.expiresAt,
					locked = true,
					seq = 0,
					serverNow = now,
					isHazard = true,
					isResidual = true,
					isCleanseSafe = true,
				}
				visual.liveHazards[hazardId] = { packet = packet, impact = { damage = 0 } }
				Present.sendPacket(visual, packet, nil)
			end
		end
	end
end

function Present.spawnCleanseFlower(visual: FloorVisual, x: number, z: number, maxHp: number, expiresAt: number)
	visual.nextFlowerId += 1
	local flowerId = visual.nextFlowerId
	local state = Present.gimmickRules.createCleanseFlower(flowerId, x, z, maxHp, expiresAt)
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local model = Instance.new("Model")
	model.Name = "CleanseFlower_" .. tostring(flowerId)
	local stem = makePart(
		"Stem",
		Vector3.new(1.4, 3.0, 1.4),
		CFrame.new(x, floorY + 1.5, z),
		Color3.fromRGB(34, 197, 94),
		model,
		false
	)
	stem.Material = Enum.Material.SmoothPlastic
	local bloom = makePart(
		"Bloom",
		Vector3.new(3.6, 2.2, 3.6),
		CFrame.new(x, floorY + 3.4, z),
		Color3.fromRGB(34, 211, 238),
		model,
		false
	)
	bloom.Shape = Enum.PartType.Ball
	bloom.Material = Enum.Material.Neon
	model.PrimaryPart = stem

	local gui = Instance.new("BillboardGui")
	gui.Name = "FlowerHud"
	gui.Size = UDim2.fromScale(7.5, 1.4)
	gui.StudsOffset = Vector3.new(0, 3.6, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 180
	gui.Parent = bloom
	local barBg = Instance.new("Frame")
	barBg.Position = UDim2.fromScale(0.1, 0.25)
	barBg.Size = UDim2.fromScale(0.8, 0.5)
	barBg.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
	barBg.BorderSizePixel = 0
	barBg.Parent = gui
	local fillFrame = Instance.new("Frame")
	fillFrame.Size = UDim2.fromScale(1, 1)
	fillFrame.BackgroundColor3 = Color3.fromRGB(6, 182, 212)
	fillFrame.BorderSizePixel = 0
	fillFrame.Parent = barBg

	model:SetAttribute("GimmickKind", "CleanseFlower")
	game:GetService("CollectionService"):AddTag(model, "BossGimmickTarget")
	model.Parent = visual.model
	visual.cleanseFlowers[flowerId] = {
		state = state,
		model = model,
		fillFrame = fillFrame,
	}
end

function Present.stepCleanseFlowers(visual: FloorVisual, now: number)
	for id, entry in visual.cleanseFlowers do
		if entry.state.destroyed or now > entry.state.expiresAt then
			if entry.model.Parent ~= nil then
				entry.model:Destroy()
			end
			visual.cleanseFlowers[id] = nil
		end
	end
end

function Present.clearEgoMirror(visual: FloorVisual)
	if visual.egoMirrorModel ~= nil then
		if visual.egoMirrorModel.Parent ~= nil then
			visual.egoMirrorModel:Destroy()
		end
		visual.egoMirrorModel = nil
	end
	visual.egoMirrorFillFrame = nil
	visual.egoMirrorInstanceId = nil
end

function Present.spawnEgoMirror(visual: FloorVisual, mirror: any)
	Present.clearEgoMirror(visual)
	if type(mirror) ~= "table" then
		return
	end
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local scale = if type(mirror.mirrorScale) == "number" and mirror.mirrorScale > 0 then mirror.mirrorScale else 1.4
	local model: Model? = nil
	local serverPrefabs = game:GetService("ServerStorage"):FindFirstChild("Prefabs")
	local gymProps = if serverPrefabs ~= nil then serverPrefabs:FindFirstChild("GymProps") else nil
	local template = if gymProps ~= nil then gymProps:FindFirstChild("EgoMirror") else nil
	if template ~= nil and template:IsA("Model") then
		local cloned = template:Clone()
		pcall(function()
			cloned:ScaleTo(scale)
		end)
		model = cloned
	end
	if model == nil then
		local fallback = Instance.new("Model")
		fallback.Name = "EgoMirror"
		local hitbox = makePart(
			"Hitbox",
			Vector3.new(8 * scale, 14.5 * scale, 2.2 * scale),
			CFrame.new(0, 7.25 * scale, 0),
			Color3.fromRGB(56, 189, 248),
			fallback,
			false
		)
		hitbox.Transparency = 1
		hitbox.CanQuery = true
		hitbox.PivotOffset = CFrame.new(0, -7.25 * scale, 0)
		local glass = makePart(
			"Glass",
			Vector3.new(7.2 * scale, 13.4 * scale, 0.35 * scale),
			CFrame.new(0, 7.25 * scale, -0.35 * scale),
			Color3.fromRGB(125, 211, 252),
			fallback,
			false
		)
		glass.Material = Enum.Material.SmoothPlastic
		local frame = makePart(
			"Frame",
			Vector3.new(8 * scale, 14.4 * scale, 0.6 * scale),
			CFrame.new(0, 7.25 * scale, 0.1 * scale),
			Color3.fromRGB(234, 179, 8),
			fallback,
			false
		)
		frame.Material = Enum.Material.Metal
		local overhead = Instance.new("Attachment")
		overhead.Name = "UI_Overhead"
		overhead.Position = Vector3.new(0, 8.75 * scale, 0)
		overhead.Parent = hitbox
		fallback.PrimaryPart = hitbox
		model = fallback
	end
	local mirrorModel = model :: Model
	local primary = mirrorModel.PrimaryPart or mirrorModel:FindFirstChild("Hitbox")
	if primary ~= nil and primary:IsA("BasePart") then
		mirrorModel.PrimaryPart = primary
	end
	for _, desc in mirrorModel:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Anchored = true
			desc.CanCollide = false
			desc.CanTouch = false
			desc.CastShadow = false
			desc.CanQuery = desc == mirrorModel.PrimaryPart
		end
	end
	local origin = Vector3.new(mirror.mirrorX, floorY, mirror.mirrorZ)
	local lookTarget =
		Vector3.new(mirror.mirrorX + mirror.mirrorFaceX * 10, floorY, mirror.mirrorZ + mirror.mirrorFaceZ * 10)
	mirrorModel:PivotTo(CFrame.lookAt(origin, lookTarget))

	local hpAnchor: Instance? = if mirrorModel.PrimaryPart ~= nil
		then mirrorModel.PrimaryPart:FindFirstChild("UI_Overhead") or mirrorModel.PrimaryPart
		else nil
	local fillFrame: Frame? = nil
	if hpAnchor ~= nil then
		local gui = Instance.new("BillboardGui")
		gui.Name = "EgoMirrorHud"
		gui.Size = UDim2.fromScale(8.5, 1.5)
		if not hpAnchor:IsA("Attachment") then
			gui.StudsOffset = Vector3.new(0, 16 * scale, 0)
		end
		gui.AlwaysOnTop = true
		gui.MaxDistance = 200
		gui.Parent = hpAnchor
		local barBg = Instance.new("Frame")
		barBg.Position = UDim2.fromScale(0.08, 0.25)
		barBg.Size = UDim2.fromScale(0.84, 0.5)
		barBg.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
		barBg.BorderSizePixel = 0
		barBg.Parent = gui
		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(1, 1)
		fill.BackgroundColor3 = Color3.fromRGB(56, 189, 248)
		fill.BorderSizePixel = 0
		fill.Parent = barBg
		fillFrame = fill
	end

	mirrorModel:SetAttribute("GimmickKind", "EgoMirror")
	mirrorModel:SetAttribute("ComedyInstanceId", mirror.instanceId)
	game:GetService("CollectionService"):AddTag(mirrorModel, "BossGimmickTarget")
	mirrorModel.Parent = visual.model
	visual.egoMirrorModel = mirrorModel
	visual.egoMirrorFillFrame = fillFrame
	visual.egoMirrorInstanceId = mirror.instanceId
end

function Present.cancelG03Shockwaves(visual: FloorVisual)
	local preLaunch = visual.g03PreLaunchStages
	if preLaunch ~= nil then
		for _, entry in preLaunch do
			Present.sendPacket(visual, {
				kind = "End",
				resetSeq = entry.resetSeq,
				castId = entry.castId,
				stageId = entry.stageId,
				seq = 1,
			}, nil)
		end
		visual.g03PreLaunchStages = nil
	end
	local castId = visual.g03BarbellCastId
	if castId == nil then
		return
	end
	visual.hazardWorld = Present.hazardRules.cancelUnfired(visual.hazardWorld, castId)
	Present.pruneHazards(visual, true)
end

function Present.clearG03Barbell(visual: FloorVisual, cancelWaves: boolean?)
	if cancelWaves ~= false then
		Present.cancelG03Shockwaves(visual)
	end
	if visual.g03BarbellModel ~= nil then
		if visual.g03BarbellModel.Parent ~= nil then
			visual.g03BarbellModel:Destroy()
		end
		visual.g03BarbellModel = nil
	end
	visual.g03BarbellInstanceId = nil
	visual.g03BarbellCastId = nil
	visual.g03BarbellPlatePairs = nil
	visual.g03BarbellHeld = nil
end

function Present.setG03PlatePairs(model: Model, platePairs: number)
	local visibleCount = math.clamp(math.floor(platePairs), 1, 5)
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			local idxAttr = desc:GetAttribute("PlatePairIndex")
			local pairIdx: number? = if type(idxAttr) == "number" then idxAttr else nil
			if pairIdx == nil then
				local cur: Instance? = desc.Parent
				while cur ~= nil and cur ~= model do
					local matched = string.match(cur.Name, "^PlatePair_(%d+)$")
					if matched ~= nil then
						pairIdx = tonumber(matched)
						break
					end
					cur = cur.Parent
				end
			end
			if pairIdx ~= nil then
				local baseAttr = desc:GetAttribute("G03BaseTransparency")
				local baseTrans = if type(baseAttr) == "number" then baseAttr else desc.Transparency
				if baseAttr == nil then
					desc:SetAttribute("G03BaseTransparency", baseTrans)
				end
				desc.Transparency = if pairIdx <= visibleCount then baseTrans else 1
			end
		end
	end
end

local function g03BarbellFloorCFrame(x: number, restY: number, z: number, axisX: number, axisZ: number): CFrame
	local axis = Vector3.new(axisX, 0, axisZ)
	if axis.Magnitude <= 1e-4 then
		axis = Vector3.xAxis
	else
		axis = axis.Unit
	end
	local up = Vector3.yAxis
	local back = axis:Cross(up)
	if back.Magnitude <= 1e-4 then
		back = Vector3.zAxis
	else
		back = back.Unit
	end
	return CFrame.fromMatrix(Vector3.new(x, restY, z), axis, up, back)
end

function Present.spawnG03Barbell(visual: FloorVisual, squat: any)
	Present.clearG03Barbell(visual, true)
	if type(squat) ~= "table" then
		return
	end
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local scale = if type(squat.barbellScale) == "number" and squat.barbellScale > 0 then squat.barbellScale else 1.0
	local platePairs = if type(squat.platePairs) == "number" then math.clamp(math.floor(squat.platePairs), 1, 5) else 1
	local model: Model? = nil
	local serverPrefabs = game:GetService("ServerStorage"):FindFirstChild("Prefabs")
	local gymProps = if serverPrefabs ~= nil then serverPrefabs:FindFirstChild("GymProps") else nil
	local template = if gymProps ~= nil then gymProps:FindFirstChild("G03OverloadBarbell") else nil
	if template ~= nil and template:IsA("Model") then
		local cloned = template:Clone()
		pcall(function()
			cloned:ScaleTo(scale)
		end)
		model = cloned
	end
	if model == nil then
		local fallback = Instance.new("Model")
		fallback.Name = "G03OverloadBarbell"
		local shaft = makePart(
			"BarShaft",
			Vector3.new(26.0 * scale, 0.45 * scale, 0.45 * scale),
			CFrame.identity,
			Color3.fromRGB(203, 213, 225),
			fallback,
			false
		)
		shaft.Material = Enum.Material.Metal
		local grip = Instance.new("Attachment")
		grip.Name = "BarbellGripCenter"
		grip.Parent = shaft
		local radii = Present.comedyRules.BARBELL_PLATE_RADII
		local xOffsets = { 8.68, 9.47, 10.26, 11.05, 11.93 }
		local colors = {
			Color3.fromRGB(71, 85, 105),
			Color3.fromRGB(59, 130, 246),
			Color3.fromRGB(234, 179, 8),
			Color3.fromRGB(239, 68, 68),
			Color3.fromRGB(245, 158, 11),
		}
		for i = 1, 5 do
			local pairFolder = Instance.new("Folder")
			pairFolder.Name = "PlatePair_" .. tostring(i)
			pairFolder.Parent = fallback
			local r = radii[i] * scale
			local ox = xOffsets[i] * scale
			for _, side in { { name = "Left", sign = -1 }, { name = "Right", sign = 1 } } do
				local plate = makePart(
					"Plate_" .. side.name,
					Vector3.new(0.45 * scale, r * 2, r * 2),
					CFrame.new(side.sign * ox, 0, 0),
					colors[i],
					pairFolder,
					false
				)
				plate.Shape = Enum.PartType.Cylinder
				plate:SetAttribute("PlatePairIndex", i)
				plate:SetAttribute("PlateSide", side.name)
			end
		end
		fallback.PrimaryPart = shaft
		model = fallback
	end
	local barbellModel = model :: Model
	local primary = barbellModel.PrimaryPart or barbellModel:FindFirstChild("BarShaft")
	if primary ~= nil and primary:IsA("BasePart") then
		barbellModel.PrimaryPart = primary
	end
	for _, desc in barbellModel:GetDescendants() do
		if desc:IsA("LuaSourceContainer") then
			desc:Destroy()
		elseif desc:IsA("BasePart") then
			desc.Anchored = true
			desc.CanCollide = false
			desc.CanTouch = false
			desc.CanQuery = false
			desc.CastShadow = false
		end
	end
	barbellModel:SetAttribute("GymBarbellBaseLen", 26.10)
	barbellModel:SetAttribute("GymPropVisible", false)
	barbellModel:SetAttribute("ComedyInstanceId", squat.instanceId)
	Present.setG03PlatePairs(barbellModel, platePairs)
	local restY = Present.comedyRules.computeBarbellRestY(floorY, platePairs, scale)
	barbellModel:PivotTo(
		g03BarbellFloorCFrame(squat.barbellX, restY, squat.barbellZ, squat.barAxisX or 1, squat.barAxisZ or 0)
	)
	barbellModel.Parent = visual.model
	visual.g03BarbellModel = barbellModel
	visual.g03BarbellInstanceId = squat.instanceId
	visual.g03BarbellCastId = 900000 + (if type(squat.instanceId) == "number" then squat.instanceId else 0)
	visual.g03BarbellPlatePairs = platePairs
	visual.g03BarbellHeld = false
end

function Present.mountG03BarbellToBoss(visual: FloorVisual, squat: any)
	if visual.g03BarbellModel == nil then
		Present.spawnG03Barbell(visual, squat)
	end
	local model = visual.g03BarbellModel
	local boss = visual.bossModel
	if model == nil or boss == nil then
		return
	end
	model:SetAttribute("GymHandSide", "BothBarbell")
	model:SetAttribute("GymPropVisible", true)
	model.Parent = boss
	visual.g03BarbellHeld = true
	if visual.bossRoot ~= nil then
		model:PivotTo(visual.bossRoot.CFrame * CFrame.new(0, 6, 0))
	end
end

function Present.dropG03BarbellToFloor(visual: FloorVisual, platePairs: number, barbellScale: number)
	local model = visual.g03BarbellModel
	if model == nil then
		return
	end
	model:SetAttribute("GymHandSide", nil)
	model:SetAttribute("GymPropVisible", false)
	model.Parent = visual.model
	visual.g03BarbellHeld = false
	Present.setG03PlatePairs(model, platePairs)
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local restY = Present.comedyRules.computeBarbellRestY(floorY, platePairs, barbellScale)
	local fwdX = -math.sin(visual.bossYaw)
	local fwdZ = -math.cos(visual.bossYaw)
	local rightX = math.cos(visual.bossYaw)
	local rightZ = -math.sin(visual.bossYaw)
	model:PivotTo(g03BarbellFloorCFrame(visual.bossX + fwdX * 6, restY, visual.bossZ + fwdZ * 6, rightX, rightZ))
end

function Present.clearG01Shaker(visual: FloorVisual)
	if visual.g01ShakerModel ~= nil then
		if visual.g01ShakerModel.Parent ~= nil then
			visual.g01ShakerModel:Destroy()
		end
		visual.g01ShakerModel = nil
	end
	visual.g01ShakerInstanceId = nil
	visual.g01ShakerLiquidStage = nil
	visual.g01ShakerHeld = nil
	visual.g01ShakerScale = nil
end

function Present.setG01LiquidStage(model: Model, liquidStage: number)
	local targetStage = math.clamp(math.floor(liquidStage), 0, Present.comedyRules.SHAKER_LIQUID_MAX_STAGE)
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			local role = desc:GetAttribute("ShakerRole")
			local stageAttr = desc:GetAttribute("LiquidStage")
			if role == "Liquid" or type(stageAttr) == "number" then
				local idx = if type(stageAttr) == "number" then math.floor(stageAttr) else 0
				local baseAttr = desc:GetAttribute("G01BaseTransparency")
				local baseTrans = if type(baseAttr) == "number" then baseAttr else desc.Transparency
				if baseAttr == nil then
					desc:SetAttribute("G01BaseTransparency", baseTrans)
				end
				desc.Transparency = if idx >= 1 and idx <= targetStage then baseTrans else 1
			end
		end
	end
end

function Present.spawnG01Shaker(visual: FloorVisual, protein: any, monsterId: number?)
	Present.clearG01Shaker(visual)
	if type(protein) ~= "table" then
		return
	end
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local scale = if type(protein.shakerScale) == "number" and protein.shakerScale > 0 then protein.shakerScale else 1.0
	local liquidStage = if type(protein.liquidStage) == "number"
		then protein.liquidStage
		else Present.comedyRules.SHAKER_LIQUID_MAX_STAGE
	local prefabs = game:GetService("ServerStorage"):FindFirstChild("Prefabs")
	local gymProps = if prefabs ~= nil then prefabs:FindFirstChild("GymProps") else nil
	local template = if gymProps ~= nil then gymProps:FindFirstChild("G01ProteinShaker") else nil
	local model: Model? = nil
	if template ~= nil and template:IsA("Model") then
		local ok, cloned = pcall(function()
			return template:Clone()
		end)
		if ok and cloned ~= nil then
			model = cloned
			pcall(function()
				(cloned :: Model):ScaleTo(scale)
			end)
		end
	end
	if model == nil then
		local fallback = Instance.new("Model")
		fallback.Name = "G01ProteinShaker"
		local body = makePart(
			"ShakerBody",
			Vector3.new(2.6 * scale, 4.4 * scale, 2.6 * scale),
			CFrame.identity,
			Color3.fromRGB(230, 236, 245),
			fallback,
			false
		)
		body.Transparency = 0.55
		body:SetAttribute("ShakerRole", "Body")
		local grip = Instance.new("Attachment")
		grip.Name = "GymPropGrip"
		grip.Parent = body
		local spout = Instance.new("Attachment")
		spout.Name = "VFX_Spout"
		spout.Position = Vector3.new(0, 3.36 * scale, 0.69 * scale)
		spout.Parent = body
		local lid = makePart(
			"Lid",
			Vector3.new(2.8 * scale, 0.9 * scale, 2.8 * scale),
			CFrame.new(0, 2.55 * scale, 0),
			Color3.fromRGB(244, 63, 142),
			fallback,
			false
		)
		lid:SetAttribute("ShakerRole", "Lid")
		local stageYs = { -1.44, -0.48, 0.48, 1.44 }
		for i = 1, 4 do
			local liq = makePart(
				"Liquid_" .. tostring(i),
				Vector3.new(2.15 * scale, 0.92 * scale, 2.15 * scale),
				CFrame.new(0, stageYs[i] * scale, 0),
				Color3.fromRGB(251, 113, 168),
				fallback,
				false
			)
			liq:SetAttribute("ShakerRole", "Liquid")
			liq:SetAttribute("LiquidStage", i)
		end
		fallback.PrimaryPart = body
		model = fallback
	end
	local shakerModel = model :: Model
	local primary = shakerModel.PrimaryPart or shakerModel:FindFirstChild("ShakerBody")
	if primary ~= nil and primary:IsA("BasePart") then
		shakerModel.PrimaryPart = primary
		primary.PivotOffset = CFrame.identity
		local gripSpec = Present.comedyRules.getShakerGripSpec(monsterId)
		local grip = primary:FindFirstChild("GymPropGrip")
		if grip == nil or not grip:IsA("Attachment") then
			local created = Instance.new("Attachment")
			created.Name = "GymPropGrip"
			created.Parent = primary
			grip = created
		end
		if grip ~= nil and grip:IsA("Attachment") and gripSpec.isOverride then
			-- ScaleTo already scaled the prefab default grip; apply B15 override scaled once.
			grip.CFrame = CFrame.new(gripSpec.posX * scale, gripSpec.posY * scale, gripSpec.posZ * scale)
				* CFrame.fromEulerAnglesXYZ(
					math.rad(gripSpec.rotXDeg),
					math.rad(gripSpec.rotYDeg),
					math.rad(gripSpec.rotZDeg)
				)
		end
	end
	for _, desc in shakerModel:GetDescendants() do
		if desc:IsA("LuaSourceContainer") then
			desc:Destroy()
		elseif desc:IsA("BasePart") then
			desc.Anchored = true
			desc.CanCollide = false
			desc.CanTouch = false
			desc.CanQuery = false
			desc.CastShadow = false
		end
	end
	shakerModel:SetAttribute("GymPropVisible", false)
	shakerModel:SetAttribute("ComedyInstanceId", protein.instanceId)
	Present.setG01LiquidStage(shakerModel, liquidStage)
	local restY = Present.comedyRules.computeShakerRestY(floorY, scale)
	shakerModel:PivotTo(CFrame.new(protein.shakerX, restY, protein.shakerZ))
	shakerModel.Parent = visual.model
	visual.g01ShakerModel = shakerModel
	visual.g01ShakerInstanceId = protein.instanceId
	visual.g01ShakerLiquidStage = liquidStage
	visual.g01ShakerHeld = false
	visual.g01ShakerScale = scale
end

function Present.mountG01ShakerToBoss(visual: FloorVisual, protein: any, monsterId: number?)
	if visual.g01ShakerModel == nil then
		Present.spawnG01Shaker(visual, protein, monsterId)
	end
	local model = visual.g01ShakerModel
	local boss = visual.bossModel
	if model == nil or boss == nil then
		return
	end
	model:SetAttribute("GymHandSide", "Right")
	model:SetAttribute("GymPropVisible", true)
	model.Parent = boss
	visual.g01ShakerHeld = true
	if visual.bossRoot ~= nil then
		model:PivotTo(visual.bossRoot.CFrame * CFrame.new(2, 4, -2))
	end
end

function Present.clearG04Kettlebell(visual: FloorVisual)
	if visual.g04KettlebellModel ~= nil then
		if visual.g04KettlebellModel.Parent ~= nil then
			visual.g04KettlebellModel:Destroy()
		end
		visual.g04KettlebellModel = nil
	end
	visual.g04KettlebellInstanceId = nil
	visual.g04KettlebellHeld = nil
	visual.g04KettlebellScale = nil
	visual.g04KettlebellPrevX = nil
	visual.g04KettlebellPrevZ = nil
	visual.g04KettlebellHitUsers = nil
	visual.g04KettlebellFlightDamage = nil
end

function Present.spawnG04Kettlebell(visual: FloorVisual, kb: any)
	Present.clearG04Kettlebell(visual)
	local scale = if type(kb.kettlebellScale) == "number" and kb.kettlebellScale > 0 then kb.kettlebellScale else 1.0
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local prefabs = game:GetService("ServerStorage"):FindFirstChild("Prefabs")
	local gymProps = if prefabs ~= nil then prefabs:FindFirstChild("GymProps") else nil
	local template = if gymProps ~= nil then gymProps:FindFirstChild("G04DisasterKettlebell") else nil
	local kbModel: Model
	if template ~= nil and template:IsA("Model") then
		kbModel = template:Clone()
		kbModel.Name = "G04DisasterKettlebell"
		pcall(function()
			kbModel:ScaleTo(scale)
		end)
		for _, desc in kbModel:GetDescendants() do
			if desc:IsA("BasePart") then
				desc.Anchored = true
				desc.CanCollide = false
				desc.CanTouch = false
				desc.CanQuery = false
				desc.CastShadow = false
			end
		end
	else
		local fallback = Instance.new("Model")
		fallback.Name = "G04DisasterKettlebell"
		local body = Instance.new("Part")
		body.Name = "KettlebellBody"
		body.Shape = Enum.PartType.Ball
		body.Size = Vector3.new(2.8, 2.8, 2.8) * scale
		body.Color = Color3.fromRGB(48, 52, 62)
		body.Material = Enum.Material.Metal
		body.Anchored = true
		body.CanCollide = false
		body.CanTouch = false
		body.CanQuery = false
		body.CastShadow = false
		body.Parent = fallback
		local grip = Instance.new("Attachment")
		grip.Name = "KettlebellGrip"
		grip.Position = Vector3.new(0, 1.76 * scale, 0)
		grip.Parent = body
		fallback.PrimaryPart = body
		kbModel = fallback
	end
	kbModel:SetAttribute("GymPropVisible", true)
	kbModel:SetAttribute("GymHandSide", nil)
	local restY = Present.comedyRules.computeKettlebellRestY(floorY, scale)
	kbModel:PivotTo(CFrame.new(kb.kettlebellX, restY, kb.kettlebellZ))
	kbModel.Parent = visual.model
	visual.g04KettlebellModel = kbModel
	visual.g04KettlebellInstanceId = kb.instanceId
	visual.g04KettlebellHeld = false
	visual.g04KettlebellScale = scale
end

function Present.mountG04KettlebellToBoss(visual: FloorVisual, kb: any)
	if visual.g04KettlebellModel == nil then
		Present.spawnG04Kettlebell(visual, kb)
	end
	local model = visual.g04KettlebellModel
	local boss = visual.bossModel
	if model == nil or boss == nil then
		return
	end
	model:SetAttribute("GymHandSide", "BothKettlebell")
	model:SetAttribute("GymPropVisible", true)
	model.Parent = boss
	visual.g04KettlebellHeld = true
	if visual.bossRoot ~= nil then
		model:PivotTo(visual.bossRoot.CFrame * CFrame.new(0, 3, -3))
	end
end

function Present.launchG04Kettlebell(visual: FloorVisual, kb: any, flightDamage: number)
	-- Hand off flight/bounce visual rendering to 60 FPS client RenderStepped (BossGymComedyVfx)
	-- so high-speed travel never stutters at server replication cadence; server keeps 100% hit authority.
	if visual.g04KettlebellModel ~= nil then
		if visual.g04KettlebellModel.Parent ~= nil then
			visual.g04KettlebellModel:Destroy()
		end
		visual.g04KettlebellModel = nil
	end
	visual.g04KettlebellHeld = false
	visual.g04KettlebellHitUsers = {}
	visual.g04KettlebellFlightDamage = if type(flightDamage) == "number" and flightDamage > 0 then flightDamage else 10
	local sample = Present.comedyRules.sampleKettlebellProjectile(kb)
	visual.g04KettlebellPrevX = sample.x
	visual.g04KettlebellPrevZ = sample.z
end

function Present.sweepG04FlightHit(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	prevX: number,
	prevZ: number,
	curX: number,
	curZ: number,
	traj: any
)
	if type(traj) ~= "table" then
		return
	end
	local hitUsers = visual.g04KettlebellHitUsers
	if hitUsers == nil then
		hitUsers = {}
		visual.g04KettlebellHitUsers = hitUsers
	end
	local hitRadius = if type(traj.lineHalfWidth) == "number" and traj.lineHalfWidth > 0
		then traj.lineHalfWidth
		else 3.8
	local dmg = visual.g04KettlebellFlightDamage or 10
	Present.forEachCombatant(runtime, function(userId, player, root, humanoid)
		if hitUsers[userId] then
			return
		end
		local pos = root.Position
		if Present.comedyRules.isPointHitByKettlebellSweep(prevX, prevZ, curX, curZ, pos.X, pos.Z, hitRadius) then
			hitUsers[userId] = true
			Present.applyPhase2Hit(visual, runtime, player, root, humanoid, {
				damage = dmg,
				damageMode = "Fixed",
				bypassIFrame = false,
				impactType = "Knockback",
				knockbackDist = 14,
				downDurationSec = 0,
				originX = prevX,
				originZ = prevZ,
				dirX = traj.dirX or 0,
				dirZ = traj.dirZ or 1,
				hitstopSec = 0.07,
				cameraShakePreset = "Heavy",
			}, "Dodge")
		end
	end)
end

function Present.applyG04BounceLandingHit(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	traj: any,
	bounceDamage: number
)
	if type(traj) ~= "table" then
		return
	end
	local hitUsers = visual.g04KettlebellHitUsers
	if hitUsers == nil then
		hitUsers = {}
		visual.g04KettlebellHitUsers = hitUsers
	end
	local radius = if type(traj.bounceRadius) == "number" and traj.bounceRadius > 0 then traj.bounceRadius else 9.0
	local dmg = if type(bounceDamage) == "number" and bounceDamage > 0 then bounceDamage else 10
	local bx = traj.bounceX
	local bz = traj.bounceZ
	Present.forEachCombatant(runtime, function(userId, player, root, humanoid)
		if hitUsers[userId] then
			return
		end
		local pos = root.Position
		local dx = pos.X - bx
		local dz = pos.Z - bz
		if dx * dx + dz * dz <= radius * radius then
			hitUsers[userId] = true
			Present.applyPhase2Hit(visual, runtime, player, root, humanoid, {
				damage = dmg,
				damageMode = "Fixed",
				bypassIFrame = false,
				impactType = "Knockback",
				knockbackDist = 10,
				downDurationSec = 0,
				originX = bx,
				originZ = bz,
				dirX = 0,
				dirZ = 1,
				hitstopSec = 0.05,
				cameraShakePreset = "Medium",
			}, "JumpOrDodge")
		end
	end)
end

function Present.stepG04KettlebellProjectile(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	kb: any
)
	if kb.projectilePhase == "Held" or kb.projectilePhase == "Cancelled" then
		return
	end
	local sample = Present.comedyRules.sampleKettlebellProjectile(kb)
	if sample.activeHazard and kb.trajectory ~= nil then
		local prevX = visual.g04KettlebellPrevX or sample.x
		local prevZ = visual.g04KettlebellPrevZ or sample.z
		Present.sweepG04FlightHit(visual, runtime, prevX, prevZ, sample.x, sample.z, kb.trajectory)
	end
	visual.g04KettlebellPrevX = sample.x
	visual.g04KettlebellPrevZ = sample.z
end

function Present.spawnG03RepTelegraph(visual: FloorVisual, runtime: any, event: any)
	local serverNow = Workspace:GetServerTimeNow()
	local surfaceY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local arenaRadius = visual.layout.bossArenaRadius
	local maxReach = Present.multiStage.computeMaxArenaReach(
		visual.layout.bossArenaShape,
		arenaRadius,
		visual.bossX,
		visual.bossZ,
		visual.layout.bossArenaCenter.x,
		visual.layout.bossArenaCenter.z
	)
	local repIdx = if type(event.repIndex) == "number" then math.max(1, math.floor(event.repIndex)) else 1
	local totalReps = if type(event.totalReps) == "number" then math.max(1, math.floor(event.totalReps)) else 5
	local isFinisher = repIdx >= totalReps
	local profile = Present.comedyRules.getSquatWaveProfile(repIdx, totalReps, nil)
	local leadSec = Present.comedyRules.SQUAT_BOTTOM_SEC
	local castId = visual.g03BarbellCastId or (900000 + (event.comedyInstanceId or 0))
	visual.g03BarbellCastId = castId
	local stageId = 100 + repIdx
	local packet = {
		kind = "Spawn",
		resetSeq = runtime.bossResetSeq,
		castId = castId,
		stageId = stageId,
		patternCode = if isFinisher then "G03_Finisher" else "G03_SquatWave",
		defenseTag = "Jump",
		hitMode = "Swept",
		geometry = {
			shape = "ExpandingJumpRing",
			radius = maxReach,
			ringThickness = 4.5,
			waveHeight = 4.0,
		},
		originX = visual.bossX,
		originZ = visual.bossZ,
		dirX = 0,
		dirZ = 1,
		floorY = surfaceY,
		startServerTime = serverNow,
		lockAtServerTime = serverNow,
		hitStartServerTime = serverNow + leadSec,
		hitEndServerTime = serverNow + leadSec + 0.20,
		locked = true,
		seq = 0,
		serverNow = serverNow,
		isHazard = false,
		isResidual = false,
		ringStartR = 4.5,
		ringSpeed = profile.ringSpeed,
		ringMaxR = maxReach,
	}
	local list = visual.g03PreLaunchStages
	if list == nil then
		list = {}
		visual.g03PreLaunchStages = list
	end
	table.insert(list, {
		resetSeq = runtime.bossResetSeq,
		castId = castId,
		stageId = stageId,
	})
	Present.sendPacket(visual, packet, nil)
end

function Present.spawnG03Shockwave(visual: FloorVisual, runtime: any, event: any, _stepNow: number)
	local serverNow = Workspace:GetServerTimeNow()
	local surfaceY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local arenaRadius = visual.layout.bossArenaRadius
	local maxReach = Present.multiStage.computeMaxArenaReach(
		visual.layout.bossArenaShape,
		arenaRadius,
		visual.bossX,
		visual.bossZ,
		visual.layout.bossArenaCenter.x,
		visual.layout.bossArenaCenter.z
	)
	local ringStartR = 4.5
	local ringSpeed = if type(event.ringSpeed) == "number" and event.ringSpeed > 0 then event.ringSpeed else 24
	local travelSec = math.max(0.8, (maxReach - ringStartR) / ringSpeed)
	local castId = visual.g03BarbellCastId or (900000 + (event.comedyInstanceId or 0))
	visual.g03BarbellCastId = castId
	local isFinisher = event.isFinisher == true
	local repIdx = event.repIndex or 1
	local spec: any = {
		hazardId = 0,
		resetSeq = runtime.bossResetSeq,
		castId = castId,
		groupId = "G03_" .. tostring(event.comedyInstanceId or 0),
		dedupeGroup = "G03Wave_" .. tostring(event.comedyInstanceId or 0) .. "_" .. tostring(repIdx),
		hitMode = "Swept",
		defenseTag = "Jump",
		geometry = {
			shape = "ExpandingJumpRing",
			radius = maxReach,
			ringThickness = 4.5,
			waveHeight = 4.0,
		},
		originX = visual.bossX,
		originZ = visual.bossZ,
		dirX = 0,
		dirZ = 1,
		floorY = surfaceY,
		damage = if type(event.damage) == "number" and event.damage > 0 then event.damage else 10,
		startTime = serverNow,
		hitStartTime = serverNow,
		expiresAt = serverNow + travelSec,
		ringStartR = ringStartR,
		ringSpeed = ringSpeed,
		ringMaxR = maxReach,
		persistOnCancel = false,
	}
	local reserved, nextWorld, ids = Present.hazardRules.reserveGroup(visual.hazardWorld, { spec })
	local hazardId = ids[1]
	if not reserved or hazardId == nil then
		return
	end
	visual.hazardWorld = nextWorld
	local packet = {
		kind = "Spawn",
		resetSeq = runtime.bossResetSeq,
		castId = castId,
		stageId = 1000 + hazardId,
		patternCode = if isFinisher then "G03_Finisher" else "G03_SquatWave",
		defenseTag = "Jump",
		hitMode = "Swept",
		geometry = spec.geometry,
		originX = spec.originX,
		originZ = spec.originZ,
		dirX = 0,
		dirZ = 1,
		floorY = surfaceY,
		startServerTime = serverNow,
		lockAtServerTime = serverNow,
		hitStartServerTime = serverNow,
		hitEndServerTime = spec.expiresAt,
		locked = true,
		seq = 0,
		serverNow = serverNow,
		isHazard = true,
		isResidual = false,
		ringStartR = ringStartR,
		ringSpeed = ringSpeed,
		ringMaxR = maxReach,
	}
	visual.liveHazards[hazardId] = {
		packet = packet,
		impact = {
			damage = spec.damage,
			damageMode = "Fixed",
			bypassIFrame = false,
			impactType = if isFinisher then "Knockback" else "Flinch",
			knockbackDist = if isFinisher then 14 else 6,
			downDurationSec = 0,
			originX = spec.originX,
			originZ = spec.originZ,
			dirX = 0,
			dirZ = 1,
			hitstopSec = if isFinisher then 0.08 else 0.04,
			cameraShakePreset = if isFinisher then "Heavy" else "Light",
		},
	}
	Present.sendPacket(visual, packet, nil)
end

function Present.hitEgoMirror(visual: FloorVisual, player: Player, damage: number, now: number)
	local current = world
	local data = dungeonData
	if current == nil or data == nil then
		return
	end
	local outcome = DungeonRuntimeDomain.applyComedyMirrorHit(current, data, player.UserId, damage, now)
	if not outcome.accepted then
		return
	end
	world = outcome.nextWorld
	local updatedRuntime = world.floors[visual.ownerUserId]
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	if visual.egoMirrorFillFrame ~= nil then
		local ratio = math.clamp(outcome.mirrorHp / math.max(1, outcome.mirrorMaxHp), 0, 1)
		visual.egoMirrorFillFrame.Size = UDim2.fromScale(ratio, 1)
	end
	if updatedRuntime ~= nil then
		Present.sendPacket(visual, {
			kind = "GimmickHitFx",
			resetSeq = updatedRuntime.bossResetSeq,
			castId = updatedRuntime.bossCastSeq,
			stageId = 0,
			seq = outcome.instanceId,
			originX = outcome.mirrorX,
			originZ = outcome.mirrorZ,
			floorY = floorY,
		}, nil)
	end
	if outcome.shatteredNow then
		Present.clearEgoMirror(visual)
		if updatedRuntime ~= nil then
			Present.sendPacket(visual, {
				kind = "G02MirrorShatter",
				resetSeq = updatedRuntime.bossResetSeq,
				castId = updatedRuntime.bossCastSeq,
				stageId = 0,
				seq = outcome.instanceId,
				originX = outcome.mirrorX,
				originZ = outcome.mirrorZ,
				floorY = floorY,
				mirrorScale = outcome.mirrorScale,
			}, nil)
		end
		pushFloor(visual.ownerUserId)
	end
end

function Present.clearG06Treadmill(visual: FloorVisual)
	if visual.g06TreadmillModel ~= nil then
		if visual.g06TreadmillModel.Parent ~= nil then
			visual.g06TreadmillModel:Destroy()
		end
		visual.g06TreadmillModel = nil
	end
	visual.g06TreadmillInstanceId = nil
	visual.g06TreadmillScale = nil
	visual.g06TreadmillSpeedTier = nil
	visual.comedyElevationY = 0
end

function Present.clearG05BackPlates(visual: FloorVisual)
	local plates = visual.g05BackPlateModels
	if plates ~= nil then
		for _, plate in plates do
			if plate.Parent ~= nil then
				plate:Destroy()
			end
		end
	end
	visual.g05BackPlateModels = nil
	visual.g05BackPlateCount = nil
end

function Present.clearG05PushUpMat(visual: FloorVisual)
	Present.clearG05BackPlates(visual)
	if visual.g05PushUpMatModel ~= nil then
		if visual.g05PushUpMatModel.Parent ~= nil then
			visual.g05PushUpMatModel:Destroy()
		end
		visual.g05PushUpMatModel = nil
	end
	visual.g05PushUpInstanceId = nil
	visual.g05PushUpMatScale = nil
	visual.comedyElevationY = 0
	visual.comedyPitchDeg = 0
end

function Present.clearG07Foods(visual: FloorVisual)
	if visual.g07FoodModels ~= nil then
		for _, model in visual.g07FoodModels do
			if model.Parent ~= nil then
				model:Destroy()
			end
		end
		visual.g07FoodModels = nil
	end
	visual.g07InstanceId = nil
	visual.comedyElevationY = 0
	visual.comedyPitchDeg = 0
end

function Present.removeG07FoodSlot(visual: FloorVisual, slotIndex: number?)
	if slotIndex == nil or visual.g07FoodModels == nil then
		return
	end
	local model = visual.g07FoodModels[slotIndex]
	if model ~= nil then
		if model.Parent ~= nil then
			model:Destroy()
		end
		visual.g07FoodModels[slotIndex] = nil
	end
end

function Present.spawnG07Foods(visual: FloorVisual, cd: any)
	Present.clearG07Foods(visual)
	local scale = if type(cd.foodScale) == "number" and cd.foodScale > 0
		then cd.foodScale
		else Present.comedyRules.CHEAT_DAY_FOOD_SCALE
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local prefabs = game:GetService("ServerStorage"):FindFirstChild("Prefabs")
	local gymProps = if prefabs ~= nil then prefabs:FindFirstChild("GymProps") else nil
	local models: { [number]: Model } = {}
	local foods = cd.foods or {}
	for _, food in foods do
		if food.claimedBy == "None" then
			local prefabName = food.prefabName or Present.comedyRules.getCheatDayFoodPrefabName(food.kind)
			local template = if gymProps ~= nil then gymProps:FindFirstChild(prefabName) else nil
			local foodModel: Model
			if template ~= nil and template:IsA("Model") then
				foodModel = template:Clone()
				pcall(function()
					foodModel:ScaleTo(scale)
				end)
			else
				local fallback = Instance.new("Model")
				fallback.Name = prefabName
				local root = makePart(
					"FoodRoot",
					Vector3.new(4.9 * scale, 2.8 * scale, 4.9 * scale),
					CFrame.new(0, 1.4 * scale, 0),
					Color3.fromRGB(245, 158, 11),
					Enum.Material.SmoothPlastic,
					fallback
				)
				root.PivotOffset = CFrame.new(0, -1.4 * scale, 0)
				fallback.PrimaryPart = root
				foodModel = fallback
			end
			for _, desc in foodModel:GetDescendants() do
				if desc:IsA("BasePart") then
					desc.Anchored = true
					desc.CanCollide = false
					desc.CanTouch = false
					desc.CanQuery = false
					desc.CastShadow = false
				end
			end
			foodModel.Name = prefabName
			foodModel:SetAttribute("ComedyInstanceId", cd.instanceId)
			foodModel:SetAttribute("FoodSlotIndex", food.slotIndex)
			foodModel:PivotTo(CFrame.new(food.x, floorY, food.z))
			foodModel.Parent = visual.model
			models[food.slotIndex] = foodModel
		end
	end
	visual.g07FoodModels = models
	visual.g07InstanceId = cd.instanceId
end

function Present.healPlayerByRatio(userId: number?, healRatio: number?)
	if userId == nil or type(healRatio) ~= "number" or healRatio <= 0 then
		return
	end
	local player = Players:GetPlayerByUserId(userId)
	if player == nil or player.Character == nil then
		return
	end
	local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 or humanoid.MaxHealth <= 0 then
		return
	end
	humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + humanoid.MaxHealth * healRatio)
end

function Present.applyG07BellySlamHits(visual: FloorVisual, runtime: DungeonRuntimeDomain.FloorRuntimeState, event: any)
	local originX = event.bellySlamOriginX or visual.bossX
	local originZ = event.bellySlamOriginZ or visual.bossZ
	local radius = if type(event.bellySlamRadius) == "number" and event.bellySlamRadius > 0
		then event.bellySlamRadius
		else 24.0
	local dmg = if type(event.bellySlamDamage) == "number" and event.bellySlamDamage > 0
		then event.bellySlamDamage
		else 14
	Present.forEachCombatant(runtime, function(_userId, player, root, humanoid)
		local pos = root.Position
		if Present.comedyRules.evaluateCheatDayBellySlamHit(originX, originZ, radius, pos.X, pos.Z) then
			Present.applyPhase2Hit(visual, runtime, player, root, humanoid, {
				damage = dmg,
				damageMode = "Fixed",
				bypassIFrame = false,
				impactType = "Knockback",
				knockbackDist = 16,
				downDurationSec = 0,
				originX = originX,
				originZ = originZ,
				dirX = 0,
				dirZ = 1,
				hitstopSec = 0.06,
				cameraShakePreset = "Heavy",
			}, "JumpOrDodge")
		end
	end)
end

function Present.clearG08Podium(visual: FloorVisual)
	if visual.g08PodiumModel ~= nil then
		if visual.g08PodiumModel.Parent ~= nil then
			visual.g08PodiumModel:Destroy()
		end
		visual.g08PodiumModel = nil
	end
	visual.g08InstanceId = nil
	visual.g08PodiumScale = nil
	visual.comedyElevationY = 0
	visual.comedyPitchDeg = 0
end

function Present.spawnG08Podium(visual: FloorVisual, flex: any)
	Present.clearG08Podium(visual)
	local scale = if type(flex.podiumScale) == "number" and flex.podiumScale > 0 then flex.podiumScale else 1.0
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local prefabs = game:GetService("ServerStorage"):FindFirstChild("Prefabs")
	local gymProps = if prefabs ~= nil then prefabs:FindFirstChild("GymProps") else nil
	local prefabName = Present.comedyRules.FLEX_BATTLE_PODIUM_PREFAB_NAME or "G08FlexPodium"
	local template = if gymProps ~= nil then gymProps:FindFirstChild(prefabName) else nil
	local podiumModel: Model
	if template ~= nil and template:IsA("Model") then
		podiumModel = template:Clone()
		pcall(function()
			podiumModel:ScaleTo(scale)
		end)
	else
		local fallback = Instance.new("Model")
		fallback.Name = prefabName
		local root = makePart(
			"PodiumRoot",
			Vector3.new(15.0 * scale, 0.82 * scale, 15.0 * scale),
			CFrame.new(0, 0.41 * scale, 0),
			Color3.fromRGB(30, 36, 48),
			Enum.Material.SmoothPlastic,
			fallback
		)
		root.PivotOffset = CFrame.new(0, -0.41 * scale, 0)
		fallback.PrimaryPart = root
		podiumModel = fallback
	end
	for _, desc in podiumModel:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Anchored = true
			desc.CanCollide = false
			desc.CanTouch = false
			desc.CanQuery = false
			desc.CastShadow = false
		end
	end
	podiumModel.Name = prefabName
	podiumModel:SetAttribute("ComedyInstanceId", flex.instanceId)
	local yaw = if type(flex.facingYawRad) == "number" then flex.facingYawRad else 0
	podiumModel:PivotTo(CFrame.new(flex.podiumX, floorY, flex.podiumZ) * CFrame.Angles(0, yaw, 0))
	podiumModel.Parent = visual.model
	visual.g08PodiumModel = podiumModel
	visual.g08InstanceId = flex.instanceId
	visual.g08PodiumScale = scale
end

function Present.applyG08ShockwaveHits(visual: FloorVisual, runtime: DungeonRuntimeDomain.FloorRuntimeState, event: any)
	local originX = event.podiumX or visual.bossX
	local originZ = event.podiumZ or visual.bossZ
	local radius = if type(event.shockwaveRadius) == "number" and event.shockwaveRadius > 0
		then event.shockwaveRadius
		else 22.0
	local dmg = if type(event.shockwaveDamage) == "number" and event.shockwaveDamage > 0
		then event.shockwaveDamage
		else 14
	local isChampion = event.isChampion == true
	Present.forEachCombatant(runtime, function(_userId, player, root, humanoid)
		local pos = root.Position
		if Present.comedyRules.evaluateFlexBattleShockwaveHit(originX, originZ, radius, pos.X, pos.Z) then
			Present.applyPhase2Hit(visual, runtime, player, root, humanoid, {
				damage = dmg,
				damageMode = "Fixed",
				bypassIFrame = false,
				impactType = "Knockback",
				knockbackDist = if isChampion then 20 else 14,
				downDurationSec = 0,
				originX = originX,
				originZ = originZ,
				dirX = 0,
				dirZ = 1,
				hitstopSec = if isChampion then 0.08 else 0.05,
				cameraShakePreset = if isChampion then "Heavy" else "Medium",
			}, "JumpOrDodge")
		end
	end)
end

function Present.spawnG05PushUpMat(visual: FloorVisual, pu: any)
	Present.clearG05PushUpMat(visual)
	local scale = if type(pu.matScale) == "number" and pu.matScale > 0 then pu.matScale else 2.0
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local prefabs = game:GetService("ServerStorage"):FindFirstChild("Prefabs")
	local gymProps = if prefabs ~= nil then prefabs:FindFirstChild("GymProps") else nil
	local template = if gymProps ~= nil then gymProps:FindFirstChild("G05PushUpMat") else nil
	local matModel: Model
	if template ~= nil and template:IsA("Model") then
		matModel = template:Clone()
		pcall(function()
			matModel:ScaleTo(scale)
		end)
	else
		local fallback = Instance.new("Model")
		fallback.Name = "G05PushUpMat"
		local root = makePart(
			"MatRoot",
			Vector3.new(11.8 * scale, 0.43 * scale, 16.8 * scale),
			CFrame.new(0, 0.215 * scale, 0),
			Color3.fromRGB(36, 42, 52),
			Enum.Material.Rubber,
			fallback
		)
		root.PivotOffset = CFrame.new(0, -0.215 * scale, 0)
		fallback.PrimaryPart = root
		matModel = fallback
	end
	for _, desc in matModel:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Anchored = true
			desc.CanCollide = false
			desc.CanTouch = false
			desc.CanQuery = false
			desc.CastShadow = false
		end
	end
	matModel.Name = "G05PushUpMat"
	matModel:SetAttribute("ComedyInstanceId", pu.instanceId)
	local origin = Vector3.new(pu.matX, floorY, pu.matZ)
	local lookTarget = Vector3.new(pu.matX + (pu.faceX or 0) * 10, floorY, pu.matZ + (pu.faceZ or -1) * 10)
	matModel:PivotTo(CFrame.lookAt(origin, lookTarget))
	matModel.Parent = visual.model
	visual.g05PushUpMatModel = matModel
	visual.g05PushUpInstanceId = pu.instanceId
	visual.g05PushUpMatScale = scale
end

function Present.syncG05BackPlates(visual: FloorVisual, pu: any, bossMonsterId: number?, bossScale: number)
	local targetCount = math.clamp(math.floor(pu.backPlates or 0), 0, Present.comedyRules.PUSHUP_MAX_BACK_PLATES)
	if targetCount <= 0 then
		Present.clearG05BackPlates(visual)
		return
	end
	local profile = Present.comedyRules.getPushUpBackPlateProfile(bossMonsterId, bossScale)
	local plates = visual.g05BackPlateModels
	if plates == nil then
		plates = {}
		visual.g05BackPlateModels = plates
	end
	local prefabs = game:GetService("ServerStorage"):FindFirstChild("Prefabs")
	local gymProps = if prefabs ~= nil then prefabs:FindFirstChild("GymProps") else nil
	local plateTemplate = if gymProps ~= nil then gymProps:FindFirstChild("G03WeightPlate") else nil
	while #plates < targetCount do
		local plateModel: Model
		if plateTemplate ~= nil and plateTemplate:IsA("Model") then
			plateModel = plateTemplate:Clone()
			pcall(function()
				plateModel:ScaleTo(profile.plateScale)
			end)
		else
			local fallback = Instance.new("Model")
			fallback.Name = "G05BackPlate"
			local disc = makePart(
				"PlateDisc",
				Vector3.new(0.8 * profile.plateScale, 3.6 * profile.plateScale, 3.6 * profile.plateScale),
				CFrame.new(),
				Color3.fromRGB(220, 38, 38),
				Enum.Material.Metal,
				fallback
			)
			disc.Shape = Enum.PartType.Cylinder
			fallback.PrimaryPart = disc
			plateModel = fallback
		end
		for _, desc in plateModel:GetDescendants() do
			if desc:IsA("BasePart") then
				desc.Anchored = true
				desc.CanCollide = false
				desc.CanTouch = false
				desc.CanQuery = false
				desc.CastShadow = false
			end
		end
		plateModel.Name = "G05BackPlate_" .. tostring(#plates + 1)
		plateModel.Parent = visual.model
		table.insert(plates, plateModel)
	end
	while #plates > targetCount do
		local removed = table.remove(plates)
		if removed ~= nil and removed.Parent ~= nil then
			removed:Destroy()
		end
	end
	visual.g05BackPlateCount = targetCount

	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local matOrigin = Vector3.new(pu.matX, floorY, pu.matZ)
	local matLook = Vector3.new(pu.matX + (pu.faceX or 0) * 10, floorY, pu.matZ + (pu.faceZ or -1) * 10)
	local matCf = CFrame.lookAt(matOrigin, matLook)
	local safeScale = if type(bossScale) == "number" and bossScale > 0 then bossScale else 1.0
	local spineY = (pu.matTopY or 0.86) + 5.0 * safeScale
	local spineZ = 0
	local u = 0.5
	local bossModel = visual.bossModel
	if bossModel ~= nil then
		local spineBone = bossModel:FindFirstChild("mixamorig:Spine2", true)
		if spineBone ~= nil and spineBone:IsA("Bone") then
			local worldPos = spineBone.TransformedWorldCFrame.Position
			local inMat = matCf:PointToObjectSpace(worldPos)
			spineY = inMat.Y
			spineZ = inMat.Z
			local rootPart = bossModel.PrimaryPart
			if rootPart ~= nil then
				local inBody = rootPart.CFrame:PointToObjectSpace(worldPos)
				local _, clampedU = Present.comedyRules.computePushUpPitchDeg(bossMonsterId, inBody.Y)
				u = clampedU
			end
		end
	end
	local baseLocalPos = Vector3.new(
		0,
		spineY + safeScale * (profile.backHeightFactor - profile.backHeightDropU * u),
		spineZ + profile.backOffsetZFactor * safeScale
	)
	local tiltRad = math.rad(profile.backTiltDeg * u)
	local rotZ90 = CFrame.Angles(0, 0, math.rad(90))
	for j, plateModel in plates do
		local stackOffset = CFrame.new(0, (j - 1) * profile.stackSpacingStuds, 0)
		local localCf = CFrame.new(baseLocalPos) * CFrame.Angles(tiltRad, 0, 0) * stackOffset * rotZ90
		plateModel:PivotTo(matCf * localCf)
	end
end

function Present.applyG05ShockwaveHits(visual: FloorVisual, runtime: DungeonRuntimeDomain.FloorRuntimeState, event: any)
	local matX = event.matX or visual.bossX
	local matZ = event.matZ or visual.bossZ
	local faceX = event.faceX or 0
	local faceZ = event.faceZ or -1
	local wavePattern: any = event.wavePattern or "Plus"
	local laneHalfWidth = if type(event.laneHalfWidth) == "number" and event.laneHalfWidth > 0
		then event.laneHalfWidth
		else 5.5
	local laneLength = if type(event.laneLength) == "number" and event.laneLength > 0 then event.laneLength else 68.0
	local dmg = if type(event.shockwaveDamage) == "number" and event.shockwaveDamage > 0
		then event.shockwaveDamage
		else 10
	Present.forEachCombatant(runtime, function(_userId, player, root, humanoid)
		local pos = root.Position
		if
			Present.comedyRules.evaluatePushUpCrossHit(
				matX,
				matZ,
				faceX,
				faceZ,
				wavePattern,
				laneHalfWidth,
				laneLength,
				pos.X,
				pos.Z
			)
		then
			Present.applyPhase2Hit(visual, runtime, player, root, humanoid, {
				damage = dmg,
				damageMode = "Fixed",
				bypassIFrame = false,
				impactType = "Knockback",
				knockbackDist = 9,
				downDurationSec = 0,
				originX = matX,
				originZ = matZ,
				dirX = faceX,
				dirZ = faceZ,
				hitstopSec = 0.04,
				cameraShakePreset = "Medium",
			}, "JumpOrDodge")
		end
	end)
end

function Present.applyG05FinisherPulseHits(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	event: any
)
	local matX = event.matX or visual.bossX
	local matZ = event.matZ or visual.bossZ
	local radius = 28.0
	local dmg = if type(event.finisherDamage) == "number" and event.finisherDamage > 0 then event.finisherDamage else 12
	Present.forEachCombatant(runtime, function(_userId, player, root, humanoid)
		local pos = root.Position
		local dx = pos.X - matX
		local dz = pos.Z - matZ
		if dx * dx + dz * dz <= radius * radius then
			Present.applyPhase2Hit(visual, runtime, player, root, humanoid, {
				damage = dmg,
				damageMode = "Fixed",
				bypassIFrame = false,
				impactType = "Knockback",
				knockbackDist = 14,
				downDurationSec = 0,
				originX = matX,
				originZ = matZ,
				dirX = 0,
				dirZ = 1,
				hitstopSec = 0.06,
				cameraShakePreset = "Heavy",
			}, "JumpOrDodge")
		end
	end)
end

function Present.spawnG06Treadmill(visual: FloorVisual, tm: any)
	Present.clearG06Treadmill(visual)
	local scale = if type(tm.treadmillScale) == "number" and tm.treadmillScale > 0 then tm.treadmillScale else 2.0
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local prefabs = game:GetService("ServerStorage"):FindFirstChild("Prefabs")
	local gymProps = if prefabs ~= nil then prefabs:FindFirstChild("GymProps") else nil
	local template = if gymProps ~= nil then gymProps:FindFirstChild("G06OverdriveTreadmill") else nil
	local tmModel: Model
	if template ~= nil and template:IsA("Model") then
		tmModel = template:Clone()
		pcall(function()
			tmModel:ScaleTo(scale)
		end)
	else
		local fallback = Instance.new("Model")
		fallback.Name = "G06OverdriveTreadmill"
		local hitbox = makePart(
			"Hitbox",
			Vector3.new(12 * scale, 8.2 * scale, 4 * scale),
			CFrame.new(0, 4.3 * scale, -5.8 * scale),
			Color3.fromRGB(34, 197, 94),
			Enum.Material.SmoothPlastic,
			fallback
		)
		hitbox.Transparency = 1
		hitbox.CanCollide = false
		hitbox.CanTouch = false
		hitbox.CanQuery = true
		hitbox.CastShadow = false
		hitbox.PivotOffset = CFrame.new(0, -4.3 * scale, 5.8 * scale)
		local deck = makePart(
			"Deck",
			Vector3.new(10 * scale, 1.28 * scale, 14 * scale),
			CFrame.new(0, 0.64 * scale, 0),
			Color3.fromRGB(45, 52, 64),
			Enum.Material.Metal,
			fallback
		)
		deck.CanCollide = false
		deck.CanTouch = false
		deck.CanQuery = false
		deck.CastShadow = false
		fallback.PrimaryPart = hitbox
		tmModel = fallback
	end
	local primary = tmModel.PrimaryPart or tmModel:FindFirstChild("Hitbox")
	if primary ~= nil and primary:IsA("BasePart") then
		tmModel.PrimaryPart = primary
	end
	for _, desc in tmModel:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Anchored = true
			desc.CanCollide = false
			desc.CanTouch = false
			desc.CastShadow = false
			desc.CanQuery = desc == tmModel.PrimaryPart
		end
	end
	tmModel.Name = "G06OverdriveTreadmill"
	tmModel:SetAttribute("GimmickKind", "TreadmillSpeedButton")
	tmModel:SetAttribute("ComedyInstanceId", tm.instanceId)
	tmModel:SetAttribute("TreadmillSpeedTier", tm.speedTier or 1)
	tmModel:SetAttribute("TreadmillSpeedValue", tm.speedValue or 10)
	local origin = Vector3.new(tm.treadmillX, floorY, tm.treadmillZ)
	local lookTarget = Vector3.new(tm.treadmillX + (tm.faceX or 0) * 10, floorY, tm.treadmillZ + (tm.faceZ or -1) * 10)
	tmModel:PivotTo(CFrame.lookAt(origin, lookTarget))
	game:GetService("CollectionService"):AddTag(tmModel, "BossGimmickTarget")
	tmModel.Parent = visual.model
	visual.g06TreadmillModel = tmModel
	visual.g06TreadmillInstanceId = tm.instanceId
	visual.g06TreadmillScale = scale
	visual.g06TreadmillSpeedTier = tm.speedTier or 1
end

function Present.hitG06Treadmill(visual: FloorVisual, player: Player, now: number)
	local current = world
	local data = dungeonData
	if current == nil or data == nil then
		return
	end
	local outcome = DungeonRuntimeDomain.applyComedyTreadmillHit(current, data, player.UserId, now)
	if not outcome.accepted then
		return
	end
	world = outcome.nextWorld
	local updatedRuntime = world.floors[visual.ownerUserId]
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	visual.g06TreadmillSpeedTier = outcome.speedTier
	if visual.g06TreadmillModel ~= nil then
		visual.g06TreadmillModel:SetAttribute("TreadmillSpeedTier", outcome.speedTier)
		visual.g06TreadmillModel:SetAttribute("TreadmillSpeedValue", outcome.speedValue)
	end
	if updatedRuntime ~= nil then
		Present.sendPacket(visual, {
			kind = "GimmickHitFx",
			resetSeq = updatedRuntime.bossResetSeq,
			castId = updatedRuntime.bossCastSeq,
			stageId = 0,
			seq = outcome.instanceId,
			originX = outcome.consoleX,
			originZ = outcome.consoleZ,
			floorY = floorY,
		}, nil)
		Present.sendPacket(visual, {
			kind = "G06TreadmillSpeedUp",
			resetSeq = updatedRuntime.bossResetSeq,
			castId = updatedRuntime.bossCastSeq,
			stageId = 0,
			seq = outcome.instanceId,
			originX = outcome.consoleX,
			originZ = outcome.consoleZ,
			treadmillX = outcome.treadmillX,
			treadmillZ = outcome.treadmillZ,
			floorY = floorY,
			treadmillScale = outcome.treadmillScale,
			speedTier = outcome.speedTier,
			speedValue = outcome.speedValue,
			reachedOverdrive999 = outcome.reachedOverdrive999,
		}, nil)
	end
	pushFloor(visual.ownerUserId)
end

function Present.applyMeleeGimmickHits(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	player: Player,
	attackerX: number,
	attackerZ: number,
	lookDirX: number,
	lookDirZ: number,
	range: number,
	damage: number,
	weaponType: string?,
	moveKey: string?
)
	if damage <= 0 then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
	local flowerReach = math.max(10, range + 3)
	local hitFlowers: { { id: number, x: number, z: number } } = {}
	for id, entry in visual.cleanseFlowers do
		if
			Present.gimmickRules.isTargetInAttackArc(
				attackerX,
				attackerZ,
				lookDirX,
				lookDirZ,
				entry.state.x,
				entry.state.z,
				flowerReach
			)
		then
			table.insert(hitFlowers, { id = id, x = entry.state.x, z = entry.state.z })
		end
	end
	for _, hit in hitFlowers do
		Present.damageCleanseFlower(visual, hit.id, damage, now)
		Present.sendPacket(visual, {
			kind = "GimmickHitFx",
			resetSeq = runtime.bossResetSeq,
			castId = runtime.bossCastSeq,
			stageId = 0,
			seq = 1,
			originX = hit.x,
			originZ = hit.z,
			floorY = floorY,
		}, nil)
	end

	local prisonReach = math.max(11, range + 4)
	local hitPrisons: { { id: number, x: number, z: number } } = {}
	for id, entry in visual.stonePrisons do
		if
			Present.gimmickRules.isTargetInAttackArc(
				attackerX,
				attackerZ,
				lookDirX,
				lookDirZ,
				entry.state.weakWallX,
				entry.state.weakWallZ,
				prisonReach
			)
		then
			table.insert(hitPrisons, { id = id, x = entry.state.weakWallX, z = entry.state.weakWallZ })
		end
	end
	for _, hit in hitPrisons do
		local wallScore = Present.gimmickRules.computePrisonWallHitScore(moveKey)
		Present.damageStonePrison(visual, hit.id, wallScore, now)
		Present.sendPacket(visual, {
			kind = "GimmickHitFx",
			resetSeq = runtime.bossResetSeq,
			castId = runtime.bossCastSeq,
			stageId = 0,
			seq = 1,
			originX = hit.x,
			originZ = hit.z,
			floorY = floorY,
		}, nil)
	end

	if visual.spearBarrier ~= nil and visual.spearModel ~= nil and visual.spearModel.PrimaryPart ~= nil then
		local sp = visual.spearModel.PrimaryPart.Position
		local spearReach = math.max(12, range + 4)
		if
			Present.gimmickRules.isTargetInAttackArc(attackerX, attackerZ, lookDirX, lookDirZ, sp.X, sp.Z, spearReach)
		then
			local weight = Present.gimmickRules.resolveSpearHitWeight(weaponType, moveKey)
			if Present.hitSpearBarrier(visual, weight, now, player.UserId) then
				Present.emitBossSfx(visual, runtime, "BossSpearHit", 0)
				Present.sendPacket(visual, {
					kind = "GimmickHitFx",
					resetSeq = runtime.bossResetSeq,
					castId = runtime.bossCastSeq,
					stageId = 0,
					seq = 1,
					originX = sp.X,
					originZ = sp.Z,
					floorY = floorY,
				}, nil)
			end
		end
	end

	if
		visual.egoMirrorModel ~= nil
		and visual.egoMirrorModel.PrimaryPart ~= nil
		and runtime.activeComedy ~= nil
		and runtime.activeComedy.patternId == "G02"
	then
		local hitbox = visual.egoMirrorModel.PrimaryPart
		local mp = hitbox.Position
		-- Measure close contact from the scaled, rotated footprint, including the ends of B13's wide pane.
		local offset = hitbox.CFrame:PointToObjectSpace(Vector3.new(attackerX, mp.Y, attackerZ))
		local gapX = math.max(math.abs(offset.X) - hitbox.Size.X * 0.5, 0)
		local gapZ = math.max(math.abs(offset.Z) - hitbox.Size.Z * 0.5, 0)
		local closeRadius = Present.gimmickRules.MELEE_GIMMICK_CLOSE_RADIUS
		local mirrorReach = math.max(14, range + 5)
		if
			gapX * gapX + gapZ * gapZ <= closeRadius * closeRadius
			or Present.gimmickRules.isTargetInAttackArc(
				attackerX,
				attackerZ,
				lookDirX,
				lookDirZ,
				mp.X,
				mp.Z,
				mirrorReach
			)
		then
			Present.hitEgoMirror(visual, player, damage, now)
		end
	end

	if
		visual.g06TreadmillModel ~= nil
		and visual.g06TreadmillModel.PrimaryPart ~= nil
		and runtime.activeComedy ~= nil
		and runtime.activeComedy.patternId == "G06"
		and runtime.activeComedy.subPhase == "RunningOnBelt"
	then
		local hitbox = visual.g06TreadmillModel.PrimaryPart
		local cp = hitbox.Position
		local offset = hitbox.CFrame:PointToObjectSpace(Vector3.new(attackerX, cp.Y, attackerZ))
		local gapX = math.max(math.abs(offset.X) - hitbox.Size.X * 0.5, 0)
		local gapZ = math.max(math.abs(offset.Z) - hitbox.Size.Z * 0.5, 0)
		local closeRadius = Present.gimmickRules.MELEE_GIMMICK_CLOSE_RADIUS
		local consoleReach = math.max(14, range + 5)
		if
			gapX * gapX + gapZ * gapZ <= closeRadius * closeRadius
			or Present.gimmickRules.isTargetInAttackArc(
				attackerX,
				attackerZ,
				lookDirX,
				lookDirZ,
				cp.X,
				cp.Z,
				consoleReach
			)
		then
			Present.hitG06Treadmill(visual, player, now)
		end
	end
end

-- Interrupts a multi-stage cast. Residual zones (persistOnCancel) stay on the ground.
-- True while a Tail-break knockdown is running, so plan cleanup leaves its GroggyExpose window intact.
function Present.holdsTailBreakGroggy(visual: FloorVisual, boss: BossCombatFSM.BossState): boolean
	return visual.tailBreakGroggy == true and boss.phase == "KnockedDown"
end

function Present.cancelPlan(visual: FloorVisual)
	local plan = visual.activePlan
	if plan == nil then
		return
	end
	visual.activePlan = nil
	visual.activePlanMultipliers = nil
	visual.lastPlanVariant = nil
	visual.lastPlanCastId = 0
	visual.planPatternTargetUserId = nil
	visual.p030GroggyState = nil
	table.clear(visual.planTargetByStageId)
	table.clear(visual.activeHitWindowStageIds)
	table.clear(visual.stageHitUsers)
	table.clear(visual.firedDedupeHits)
	visual.castHitUserCount = 0
	visual.castWallCrashed = false
	visual.p047GroggyStartAt = nil
	visual.p047GroggyEndAt = nil
	visual.exhaustedStartAt = nil
	visual.exhaustedEndAt = nil
	visual.exhaustedCueSent = false
	visual.pendingWallCrashAt = nil
	visual.pendingWallCrashCastId = nil
	visual.castHitUserCount = 0
	visual.castWallCrashed = false
	visual.dashStartAt = nil
	visual.dashEndAt = nil
	visual.dashDurationSec = nil
	visual.lastPlayedStageId = -1
	table.clear(visual.finishedOneShotKeys)
	visual.pendingCoverRockSpawn = false
	visual.reflectCancelled = true
	local current = world
	local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
	Present.clearP046Reflect(visual, runtime)
	visual.invulnWindowStartAt = nil
	visual.invulnWindowEndAt = nil
	visual.invulnVfxSent = false
	Present.clearBossClone(visual)
	Present.clearSafeDome(visual)
	Present.clearChainTether(visual)
	Present.clearSpearBarrier(visual)
	Present.clearCrossBoomerangs(visual)
	Present.clearMovingSafeRing(visual)
	if runtime ~= nil and Present.holdsTailBreakGroggy(visual, runtime.boss) then
		runtime.boss.damageStateOverride = "GroggyExpose"
		runtime.boss.reflectStartedAt = nil
	elseif
		runtime ~= nil
		and (
			runtime.boss.damageStateOverride == "GroggyExpose"
			or runtime.boss.damageStateOverride == "Reflect"
			or runtime.boss.damageStateOverride == "Invulnerable"
		)
	then
		runtime.boss.damageStateOverride = nil
		runtime.boss.reflectStartedAt = nil
	end
	for _, bp in plan.stages do
		if visual.spawnedStageIds[bp.stageId] and not visual.endedStageIds[bp.stageId] and bp.hideTelegraph ~= true then
			Present.sendStage(visual, "Cancel", bp.stage, nil)
		end
	end
	visual.hazardWorld = Present.hazardRules.cancelUnfired(visual.hazardWorld, visual.planCastId)
	Present.pruneHazards(visual, true)
end

-- Encounter reset, respawn, or boss death: nothing from the previous fight survives.
function Present.resetPhase2(visual: FloorVisual)
	visual.burstHoldUntil = nil
	visual.burstStartAt = nil
	visual.tailBreakGroggy = nil
	visual.turnLockedUntil = nil
	visual.knockdownElapsed = nil
	visual.knockdownLying = nil
	visual.knockdownKeepFallBack = nil
	Present.cancelPlan(visual)
	Present.clearEgoMirror(visual)
	Present.clearG03Barbell(visual, true)
	Present.clearG01Shaker(visual)
	Present.clearG04Kettlebell(visual)
	Present.clearG06Treadmill(visual)
	Present.clearG05PushUpMat(visual)
	Present.clearG07Foods(visual)
	Present.clearG08Podium(visual)
	Present.clearCleanseFlowers(visual)
	Present.clearPhase4BProps(visual)
	Present.clearStonePrisons(visual)
	local current = world
	local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
	local resetSeq = if runtime ~= nil then runtime.bossResetSeq else visual.hazardWorld.resetSeq
	visual.hazardWorld = Present.hazardRules.resetForEncounter(visual.hazardWorld, resetSeq)
	Present.pruneHazards(visual, true)
	visual.bossVulnUntil = 0
	visual.bossWeakenUntil = 0
	visual.bossWeakenMult = 1.0
	table.clear(visual.playedBossCues)
	visual.reflectCancelled = false
	visual.tutorialP045Used = false
	table.clear(visual.firstCastUsedByPattern)
	visual.p047GroggyStartAt = nil
	visual.p047GroggyEndAt = nil
	visual.exhaustedStartAt = nil
	visual.exhaustedEndAt = nil
	visual.exhaustedCueSent = false
	visual.pendingWallCrashAt = nil
	visual.pendingWallCrashCastId = nil
	visual.lastWallCrashCastId = 0
	visual.castHitUserCount = 0
	visual.castWallCrashed = false
	table.clear(visual.lastObservedTargetSide)
	table.clear(visual.sameSideStrafeStreak)
	visual.activePlanMultipliers = nil
	visual.dashStartAt = nil
	visual.dashEndAt = nil
	visual.dashDurationSec = nil
	visual.lastPlayedStageId = -1
	table.clear(visual.finishedOneShotKeys)
	visual.p030GroggyState = nil
	Present.clearP046Reflect(visual, runtime)
	visual.invulnWindowStartAt = nil
	visual.invulnWindowEndAt = nil
	visual.invulnVfxSent = false
	Present.clearBossClone(visual)
	Present.clearSafeDome(visual)
	Present.clearChainTether(visual)
	Present.clearSpearBarrier(visual)
	Present.clearPhase5All(visual)
	Present.clearDamageReductionAura(visual)
	visual.pendingCoverRockSpawn = false
	if
		runtime ~= nil
		and (
			runtime.boss.damageStateOverride == "GroggyExpose"
			or runtime.boss.damageStateOverride == "Reflect"
			or runtime.boss.damageStateOverride == "Invulnerable"
		)
	then
		runtime.boss.damageStateOverride = nil
		runtime.boss.reflectStartedAt = nil
	end
	table.clear(visual.prevPlayerPosByUser)
end

-- The next tick re-sends any live stage to this player (join, respawn, or explicit sync).
function Present.forgetStageViewer(userId: number)
	for _, visual in floorModels do
		visual.stageViewers[userId] = nil
		visual.hazardViewers[userId] = nil
	end
end

function Present.clearSeveredDebris(visual: FloorVisual)
	for _, debris in visual.severedDebris do
		if debris.part.Parent ~= nil then
			debris.part:Destroy()
		end
	end
	table.clear(visual.severedDebris)
end

function Present.corpseHoldActive(visual: FloorVisual, now: number): boolean
	return visual.bossDiedAt ~= nil and (now - visual.bossDiedAt) < C.CORPSE_TOTAL_SEC
end

function Present.resolveBossSurfaceTransparency(
	visual: FloorVisual,
	baseTransparency: number,
	alive: boolean,
	hideMesh: boolean,
	now: number
): number
	if hideMesh then
		return 1
	end
	if alive then
		return baseTransparency
	end
	if Present.corpseHoldActive(visual, now) and visual.bossDiedAt ~= nil then
		return CombatFeelRules.computeCorpseFadeTransparency(
			now - visual.bossDiedAt,
			C.CORPSE_HOLD_SEC,
			C.CORPSE_FADE_SEC,
			baseTransparency
		)
	end
	return 1
end

function Present.presentBoss(visual: FloorVisual, alive: boolean)
	local now = os.clock()
	if visual.bossModel ~= nil then
		visual.bossModel:SetAttribute("Alive", alive)
	end
	for _, entry in visual.bodyParts do
		entry.part.Transparency =
			Present.resolveBossSurfaceTransparency(visual, entry.baseTransparency, alive, false, now)
	end
	if visual.nameGui ~= nil then
		visual.nameGui.Enabled = alive
	end
	if not alive then
		Present.cancelStage(visual)
		Present.resetPhase2(visual)
	end
end

function Present.setBreakFxShown(fx: BreakFxVisual, shown: boolean)
	if fx.shown == shown then
		return
	end
	fx.shown = shown
	for _, entry in fx.parts do
		entry.part.Transparency = if shown then entry.baseTransparency else 1
	end
	for _, toggle in fx.toggles do
		(toggle.instance :: any).Enabled = shown and toggle.baseEnabled
	end
end

function Present.stripSeveredClone(clone: BasePart)
	for _, descendant in clone:GetDescendants() do
		if
			descendant:IsA("JointInstance")
			or descendant:IsA("Constraint")
			or descendant:IsA("WeldConstraint")
			or descendant:IsA("Script")
			or descendant:IsA("LocalScript")
			or descendant:IsA("BillboardGui")
			or descendant.Name == C.BREAK_FX_NAME
		then
			descendant:Destroy()
		end
	end
	local breakFx = clone:FindFirstChild(C.BREAK_FX_NAME)
	if breakFx ~= nil then
		breakFx:Destroy()
	end
	clone:SetAttribute("BreakPartId", nil)
	clone:SetAttribute("HitZone", nil)
	clone:SetAttribute("HitZoneMult", nil)
	clone:SetAttribute("PartBroken", nil)
end

function Present.spawnSeveredTail(visual: FloorVisual, entry: BreakVisual, previous: BasePart?): BasePart?
	local clone = entry.part:Clone()
	if not clone:IsA("BasePart") then
		clone:Destroy()
		return previous
	end
	clone.Name = "SeveredTail"
	Present.stripSeveredClone(clone)
	clone.Anchored = false
	clone.CanCollide = true
	clone.CanQuery = false
	clone.CanTouch = false
	clone.Massless = false
	if clone:IsA("MeshPart") then
		clone.DoubleSided = true
	end
	clone.CFrame = entry.part.CFrame
	clone.Transparency = entry.baseTransparency
	clone.Parent = visual.model
	local vx, vy, vz = BossPoseRules.computeSeveredTailImpulse(
		visual.bossYaw,
		entry.part.Position.X,
		entry.part.Position.Z,
		visual.bossX,
		visual.bossZ
	)
	if previous then
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = previous
		weld.Part1 = clone
		weld.Parent = clone
	else
		clone.AssemblyLinearVelocity = Vector3.new(vx, vy, vz)
		clone.AssemblyAngularVelocity = Vector3.new(2.5, 4.0, -2.0)
	end
	table.insert(visual.severedDebris, {
		part = clone,
		spawnedAt = os.clock(),
		baseTransparency = entry.baseTransparency,
	})
	return previous or clone
end

function Present.updateSeveredDebris(visual: FloorVisual, now: number)
	local index = 1
	while index <= #visual.severedDebris do
		local debris = visual.severedDebris[index]
		local elapsed = now - debris.spawnedAt
		if debris.part.Parent == nil or elapsed >= C.SEVERED_TAIL_LIFETIME_SEC then
			if debris.part.Parent ~= nil then
				debris.part:Destroy()
			end
			table.remove(visual.severedDebris, index)
		else
			if elapsed >= C.SEVERED_TAIL_LIFETIME_SEC - C.SEVERED_TAIL_FADE_SEC then
				local fadeElapsed = elapsed - (C.SEVERED_TAIL_LIFETIME_SEC - C.SEVERED_TAIL_FADE_SEC)
				debris.part.Transparency = CombatFeelRules.computeCorpseFadeTransparency(
					fadeElapsed,
					0,
					C.SEVERED_TAIL_FADE_SEC,
					debris.baseTransparency
				)
			end
			index += 1
		end
	end
end

function Present.restoreBossPresentation(visual: FloorVisual)
	visual.bossDiedAt = nil
	visual.deathSlowMoActive = false
	if visual.bossModel ~= nil then
		AnimationDriver.setSpeed(visual.bossModel, 1.0)
	end
	Present.clearSeveredDebris(visual)
	for _, entries in visual.breakParts do
		for _, entry in entries do
			entry.wasBroken = false
			entry.part.CanQuery = entry.baseCanQuery
			entry.part.Transparency = entry.baseTransparency
			if entry.fx ~= nil then
				Present.setBreakFxShown(entry.fx, true)
			end
		end
	end
end

function Present.beginBossDeathPresentation(visual: FloorVisual, now: number)
	visual.bossDiedAt = now
	visual.deathSlowMoActive = true
	Present.cancelStage(visual)
	Present.resetPhase2(visual)
	if visual.bossModel ~= nil then
		visual.bossModel:SetAttribute("Alive", false)
	end
	if visual.nameGui ~= nil then
		visual.nameGui.Enabled = false
	end
	for _, entries in visual.breakParts do
		for _, entry in entries do
			entry.part.CanQuery = false
		end
	end
end

function Present.applyDeathAnimSpeed(visual: FloorVisual, now: number)
	local model = visual.bossModel
	if model == nil or visual.bossDiedAt == nil then
		return
	end
	-- The authored Boss_Gym_Defeat_FallBack already flips the rig onto its back on the floor;
	-- play at 1.35x so it lands smoothly inside the KO cutscene, then freeze on the final spread-eagle frame.
	if model:GetAttribute("BossAnimClip") == "Boss_Gym_Defeat_FallBack" then
		visual.deathSlowMoActive = false
		local elapsed = now - visual.bossDiedAt
		local animator = model:FindFirstChildWhichIsA("Animator", true)
		local froze = false
		if animator ~= nil then
			for _, track in animator:GetPlayingAnimationTracks() do
				local animation = track.Animation
				if animation ~= nil and animation.Name == "Boss_Gym_Defeat_FallBack" then
					track.Looped = false
					local reachedEnd = track.Length > 0 and track.TimePosition >= track.Length - 0.18
					local coldLoadFallback = track.Length <= 0 and elapsed >= 1.25
					if reachedEnd or coldLoadFallback then
						track:AdjustSpeed(0)
						froze = true
					else
						track:AdjustSpeed(1.35)
					end
				end
			end
		end
		if not froze then
			AnimationDriver.setSpeed(model, 1.35)
		end
		return
	end
	local elapsed = now - visual.bossDiedAt
	if visual.deathSlowMoActive and elapsed >= C.DEATH_SLOWMO_SEC then
		visual.deathSlowMoActive = false
		AnimationDriver.setSpeed(model, 1.0)
	elseif visual.deathSlowMoActive then
		AnimationDriver.setSpeed(model, C.DEATH_SLOWMO_SPEED)
	end
end

-- Breaking a part only hides its restraint-seal VFX; part Size is never touched so R15 rigs stay intact.
-- A broken Tail is the exception: its mesh hides and a physical debris clone is launched once.
function Present.reconcileBreaks(visual: FloorVisual, boss: DungeonRuntimeDomain.FloorRuntimeState, alive: boolean)
	local now = os.clock()
	for partId, entries in visual.breakParts do
		local runtime = boss.boss.parts[partId]
		local broken = runtime ~= nil and runtime.broken == true
		local hideMesh = BossPoseRules.shouldHideBrokenPartMesh(partId, broken)
		local bundle: BasePart? = nil
		for _, entry in entries do
			if
				alive
				and partId == "Tail"
				and broken
				and not entry.wasBroken
				and entry.part:GetAttribute("TailCollider") ~= true
			then
				bundle = Present.spawnSeveredTail(visual, entry, bundle)
			end
			entry.wasBroken = broken
			entry.part.Transparency =
				Present.resolveBossSurfaceTransparency(visual, entry.baseTransparency, alive, hideMesh, now)
			entry.part.CanQuery = if not alive then false elseif hideMesh then false else entry.baseCanQuery
			if entry.part:GetAttribute("PartBroken") ~= broken then
				entry.part:SetAttribute("PartBroken", broken)
			end
			if entry.fx ~= nil then
				Present.setBreakFxShown(entry.fx, alive and not broken)
			end
		end
	end
end

-- Per-frame decoration: procedural R15 tail sway (zero-op for whitebox bosses).
function Present.animateBossDecor(visual: FloorVisual, now: number)
	local current = world
	local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
	if runtime == nil or runtime.boss.phase == "Dead" then
		return
	end
	if #visual.tailMotors == 0 then
		return
	end
	local boss = runtime.boss
	local tailPart = boss.parts.Tail
	if tailPart ~= nil and tailPart.broken == true then
		return
	end
	local amplitude = 1
	if boss.phase == "Active" and boss.activePattern ~= nil and boss.activePattern.patternCode == "TailSweep" then
		amplitude = C.TAIL_SWEEP_SWAY_MULT
	end
	local swing = math.sin(now * C.TAIL_SWAY_HZ) * C.TAIL_SWAY_RAD * amplitude
	for _, tail in visual.tailMotors do
		if tail.motor.Parent ~= nil then
			tail.motor.C0 = tail.restC0 * CFrame.Angles(0, swing, 0)
		end
	end
end

function Present.horizontalDistance(a: Vector3, b: Vector3): number
	local dx = a.X - b.X
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

function Present.targetPosition(userId: number?): Vector3?
	if userId == nil or IdleLoopAdapter.isCarryingCage(userId) then
		return nil
	end
	local player = Players:GetPlayerByUserId(userId)
	if player == nil then
		return nil
	end
	local root = playerRoot(player)
	if root == nil then
		return nil
	end
	return root.Position
end

function Present.findPattern(
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	event: DungeonRuntimeDomain.FloorStepEvent
): BossCombatFSM.BossPatternConfig?
	local data = dungeonData
	if data == nil then
		return nil
	end
	local floorCfg = data.floorsByNumber[runtime.floor]
	if floorCfg == nil then
		return nil
	end
	local bossMonsterId = resolveRuntimeBossMonsterId(data, floorCfg, runtime.isTutorial)
	local patterns = data.bossPatternsByMonsterId[bossMonsterId]
	return DungeonRuntimeDomain.resolveStartedPattern(runtime, event, patterns or {})
end

function Present.brokenPartFlags(boss: BossCombatFSM.BossState): { [string]: boolean }
	local flags: { [string]: boolean } = {}
	for partId, part in boss.parts do
		if part.broken then
			flags[partId] = true
		end
	end
	return flags
end

local function readTelegraphSurfaceY(floorY: number): number
	return EnvironmentRules.resolveTelegraphSurfaceY(floorY, nil)
end

-- Resolved Enrage + G01 ProteinRage combat multipliers (speed capped at 1.45x when overlapping Enrage).
function Present.resolveBossCombatModifiers(
	boss: BossCombatFSM.BossState,
	runtime: DungeonRuntimeDomain.FloorRuntimeState?
): {
	damageMult: number,
	speedMult: number,
	isRageActive: boolean,
	isExhausted: boolean,
}
	local data = dungeonData
	local comedyCfg = if data ~= nil then data.bossComedyConfig else nil
	local buff = if runtime ~= nil then runtime.proteinBuff else nil
	return Present.comedyRules.resolveProteinCombatModifiers(
		boss.enrageSpeedMult,
		boss.enrageDamageMult,
		boss.isEnraged,
		buff,
		comedyCfg
	)
end

-- Speed of the FSM pattern clock; telegraph server times divide by it.
function Present.bossSpeedMult(boss: BossCombatFSM.BossState, runtime: DungeonRuntimeDomain.FloorRuntimeState?): number
	if boss.activePattern ~= nil and boss.activePattern.preserveTimingFloors == true then
		return 1
	end
	local mods = Present.resolveBossCombatModifiers(boss, runtime)
	local mult = mods.speedMult
	if mult ~= mult or mult <= 0 or mult >= math.huge then
		return 1
	end
	return mult
end

function Present.resolveEffectiveArenaRadius(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	floorCfg: DungeonTableLoader.DungeonFloorConfig?,
	now: number
): number
	local baseRadius = if runtime.isTutorial == true
		then Present.tutorialRules.BOSS_ARENA_RADIUS
		elseif floorCfg ~= nil then floorCfg.bossArenaDiameter * 0.5
		else visual.layout.bossArenaRadius
	if visual.frostShrinkStartAt ~= nil and now >= visual.frostShrinkStartAt then
		return Present.gimmickRules.computeShrinkSafeRadius(baseRadius, visual.frostShrinkStartAt, now)
	end
	return baseRadius
end

function Present.collectActiveGroundHazards(visual: FloorVisual): { { x: number, z: number, radius: number } }
	local hazards: { { x: number, z: number, radius: number } } = {}
	if visual.hazardWorld == nil or type(visual.hazardWorld.hazards) ~= "table" then
		return hazards
	end
	for _, hazard in visual.hazardWorld.hazards do
		if
			hazard.isSafeArea ~= true
			and type(hazard.geometry) == "table"
			and type(hazard.geometry.radius) == "number"
			and hazard.geometry.radius > 0
			and (hazard.hitMode == "Periodic" or hazard.groupId == Present.gimmickRules.POISON_GROUP_ID)
		then
			table.insert(hazards, {
				x = hazard.originX,
				z = hazard.originZ,
				radius = hazard.geometry.radius,
			})
		end
	end
	return hazards
end

local ARENA_CENTER_LEAP_DURATION_SEC = 0.45
local ARENA_CENTER_LEAP_PEAK_HEIGHT = 14.0
local ARENA_CENTER_LEAP_MIN_DIST = 2.0

local function shiftOptionalTime(value: any, delaySec: number): any
	if type(value) == "number" then
		return value + delaySec
	end
	return value
end

local function planUsesArenaCenter(plan: any): boolean
	if type(plan) ~= "table" or type(plan.stages) ~= "table" then
		return false
	end
	for _, bp in plan.stages do
		if type(bp) == "table" and type(bp.stage) == "table" and bp.stage.originRef == "ArenaCenter" then
			return true
		end
	end
	return false
end

local function shiftCastPlanTimes(plan: any, delaySec: number)
	if type(plan) ~= "table" or delaySec <= 0 then
		return
	end
	if type(plan.stages) == "table" then
		for _, bp in plan.stages do
			local stage = bp.stage
			if type(stage) == "table" then
				stage.startServerTime += delaySec
				stage.lockAtServerTime += delaySec
				stage.hitStartServerTime += delaySec
				stage.hitEndServerTime += delaySec
			end
			local spec = bp.spawnsHazardSpec
			if spec ~= nil then
				spec.startTime += delaySec
				spec.hitStartTime += delaySec
				spec.expiresAt += delaySec
			end
		end
	end
	plan.recoveryEndServerTime = shiftOptionalTime(plan.recoveryEndServerTime, delaySec)
	plan.postLandingGroggyStartServerTime = shiftOptionalTime(plan.postLandingGroggyStartServerTime, delaySec)
	plan.reflectWindowStartServerTime = shiftOptionalTime(plan.reflectWindowStartServerTime, delaySec)
	plan.reflectWindowEndServerTime = shiftOptionalTime(plan.reflectWindowEndServerTime, delaySec)
	plan.exhaustedStartServerTime = shiftOptionalTime(plan.exhaustedStartServerTime, delaySec)
	if type(plan.dumbbellSpawns) == "table" then
		for _, spawn in plan.dumbbellSpawns do
			spawn.armedAt = shiftOptionalTime(spawn.armedAt, delaySec)
		end
	end
	plan.invulnWindowStartServerTime = shiftOptionalTime(plan.invulnWindowStartServerTime, delaySec)
	plan.invulnWindowEndServerTime = shiftOptionalTime(plan.invulnWindowEndServerTime, delaySec)
	plan.frostShrinkStartServerTime = shiftOptionalTime(plan.frostShrinkStartServerTime, delaySec)
	plan.leapArcStartServerTime = shiftOptionalTime(plan.leapArcStartServerTime, delaySec)
	plan.leapArcEndServerTime = shiftOptionalTime(plan.leapArcEndServerTime, delaySec)
	if type(plan.prisonSpawn) == "table" then
		plan.prisonSpawn.detonateAt = shiftOptionalTime(plan.prisonSpawn.detonateAt, delaySec)
	end
	if type(plan.chainTetherSpawn) == "table" then
		plan.chainTetherSpawn.expiresAt = shiftOptionalTime(plan.chainTetherSpawn.expiresAt, delaySec)
	end
	if type(plan.spearBarrierSpawn) == "table" then
		plan.spearBarrierSpawn.expiresAt = shiftOptionalTime(plan.spearBarrierSpawn.expiresAt, delaySec)
	end
	if type(plan.gazeCheck) == "table" then
		plan.gazeCheck.checkAtServerTime = shiftOptionalTime(plan.gazeCheck.checkAtServerTime, delaySec)
	end
	if type(plan.safeDomeSpawn) == "table" then
		plan.safeDomeSpawn.expiresAt = shiftOptionalTime(plan.safeDomeSpawn.expiresAt, delaySec)
	end
	if type(plan.movingSafeRing) == "table" then
		plan.movingSafeRing.startServerTime = shiftOptionalTime(plan.movingSafeRing.startServerTime, delaySec)
		plan.movingSafeRing.expiresAt = shiftOptionalTime(plan.movingSafeRing.expiresAt, delaySec)
	end
	if type(plan.crossBoomerangSpawns) == "table" then
		for _, boom in plan.crossBoomerangSpawns do
			if type(boom) == "table" then
				boom.expiresAt = shiftOptionalTime(boom.expiresAt, delaySec)
			end
		end
	end
end

-- Aim from the boss toward its target; keeps the fallback aim when the target is gone.
function Present.stageAim(
	visual: FloorVisual,
	targetUserId: number?,
	fallbackX: number,
	fallbackZ: number
): (number, number)
	local aim = Present.targetPosition(targetUserId)
	if aim ~= nil then
		local dx = aim.X - visual.bossX
		local dz = aim.Z - visual.bossZ
		if dx * dx + dz * dz > 1e-6 then
			return dx, dz
		end
	end
	return fallbackX, fallbackZ
end

function Present.spawnStage(visual: FloorVisual, event: DungeonRuntimeDomain.FloorStepEvent)
	local current = world
	local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
	local patternCode = event.patternCode
	if runtime == nil or patternCode == nil then
		return
	end
	local pattern = Present.findPattern(runtime, event)
	if pattern == nil then
		return
	end
	Present.cancelStage(visual)
	if Present.multiStage.isStructuredPattern(patternCode) then
		Present.startPlan(visual, event, runtime, pattern)
		return
	end
	local boss = runtime.boss
	local speedMult = Present.bossSpeedMult(boss, runtime)
	local effective = BossCombatFSM.resolvePatternEffectiveStats(pattern, Present.brokenPartFlags(boss))
	local dirX, dirZ = Present.stageAim(visual, event.targetUserId, 0, 1)
	local stage, reason = Present.stageRules.buildLegacyStageFromPattern(pattern, {
		resetSeq = runtime.bossResetSeq,
		castId = if event.castId ~= nil then event.castId else runtime.bossCastSeq,
		originX = visual.bossX,
		originZ = visual.bossZ,
		dirX = dirX,
		dirZ = dirZ,
		floorY = readTelegraphSurfaceY(visual.layout.originY),
		-- The domain already advanced the pattern clock on the tick that started it; backdate to match.
		startServerTime = Workspace:GetServerTimeNow() - boss.phaseElapsed / speedMult,
		speedMult = speedMult,
		effectiveRange = effective.hitboxRange,
	})
	if stage == nil then
		warn("[Dungeon] No telegraph stage for pattern " .. patternCode .. ": " .. tostring(reason))
		return
	end
	visual.activeStage = stage
	Present.sendStage(visual, "Spawn", stage, nil)
end

-- Tracks the target until the lock time; forceLock is used on BossTrackStop and HitStart.
function Present.updateStageAim(visual: FloorVisual, forceLock: boolean)
	local stage = visual.activeStage
	if stage == nil or stage.locked then
		return
	end
	local now = Workspace:GetServerTimeNow()
	if forceLock then
		now = math.max(now, stage.lockAtServerTime)
	end
	local current = world
	local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
	local targetUserId = if runtime ~= nil then runtime.bossTargetUserId else nil
	local dirX, dirZ = Present.stageAim(visual, targetUserId, stage.dirX, stage.dirZ)
	local nextStage, didLock =
		Present.stageRules.updateAimBeforeLock(stage, now, visual.bossX, visual.bossZ, dirX, dirZ)
	if didLock then
		visual.activeStage = nextStage
		Present.sendStage(visual, "Lock", nextStage, nil)
		return
	end
	-- Show the live aim while tracking. Unsent drift accumulates against the last sent stage.
	local turned = nextStage.dirX * stage.dirX + nextStage.dirZ * stage.dirZ < C.TELEGRAPH_RESEND_AIM_COS
	local moved = math.abs(nextStage.originX - stage.originX) + math.abs(nextStage.originZ - stage.originZ) > 0.5
	if turned or moved then
		nextStage.seq += 1
		visual.activeStage = nextStage
		Present.sendStage(visual, "SnapshotSync", nextStage, nil)
	end
end

-- A mid-cast part break shrinks the reach of the patterns it weakens.
function Present.reshapeStage(visual: FloorVisual, range: number?)
	local stage = visual.activeStage
	if stage == nil or range == nil or range ~= range or range <= 0 or range >= math.huge then
		return
	end
	local shape = stage.geometry.shape
	local field = if shape == "Line" or shape == "Rect" then "length" else "radius"
	local reach = stage.geometry[field]
	if type(reach) ~= "number" or math.abs(reach - range) < 1e-3 then
		return
	end
	local nextStage = table.clone(stage)
	nextStage.geometry = table.clone(stage.geometry)
	nextStage.geometry[field] = range
	nextStage.seq += 1
	visual.activeStage = nextStage
	Present.sendStage(visual, "SnapshotSync", nextStage, nil)
end

-- Server lag or a mid-cast enrage moves the FSM hit time; keep the client countdown honest.
function Present.retimeStage(
	visual: FloorVisual,
	boss: BossCombatFSM.BossState,
	pattern: BossCombatFSM.BossPatternConfig,
	runtime: DungeonRuntimeDomain.FloorRuntimeState?
)
	local stage = visual.activeStage
	if stage == nil or boss.phaseElapsed >= pattern.hitStartSec then
		return
	end
	local speedMult = Present.bossSpeedMult(boss, runtime)
	local now = Workspace:GetServerTimeNow()
	local hitStart = now + (pattern.hitStartSec - boss.phaseElapsed) / speedMult
	if math.abs(hitStart - stage.hitStartServerTime) <= C.TELEGRAPH_RETIME_TOLERANCE_SEC then
		return
	end
	local nextStage = table.clone(stage)
	nextStage.hitStartServerTime = hitStart
	nextStage.hitEndServerTime = hitStart + (pattern.hitEndSec - pattern.hitStartSec) / speedMult
	if not nextStage.locked then
		local trackStopSec = pattern.trackStopSec or pattern.telegraphSec
		nextStage.lockAtServerTime = now + (trackStopSec - boss.phaseElapsed) / speedMult
	end
	nextStage.seq += 1
	visual.activeStage = nextStage
	Present.sendStage(visual, "SnapshotSync", nextStage, nil)
end

function Present.startPlan(
	visual: FloorVisual,
	event: DungeonRuntimeDomain.FloorStepEvent,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	pattern: BossCombatFSM.BossPatternConfig
)
	local data = dungeonData
	local floorCfg = if data ~= nil then data.floorsByNumber[visual.layout.floor] else nil
	if data == nil or floorCfg == nil then
		return
	end
	local boss = runtime.boss
	local monster = data.monstersById[resolveRuntimeBossMonsterId(data, floorCfg, runtime.isTutorial)]
	local combatMods = Present.resolveBossCombatModifiers(boss, runtime)
	local baseDamage = (if monster ~= nil then monster.baseDamage else 0) * combatMods.damageMult
	local speedMult = Present.bossSpeedMult(boss, runtime)
	local patternTargetId = event.patternTargetUserId or event.targetUserId or runtime.bossTargetUserId
	local dirX, dirZ = Present.stageAim(visual, patternTargetId, 0, 1)
	local tutorialFirstCast = runtime.isTutorial == true
		and pattern.patternCode == "P045"
		and not visual.tutorialP045Used
	if tutorialFirstCast then
		visual.tutorialP045Used = true
	end
	local isFirstCast = visual.firstCastUsedByPattern[pattern.patternCode] ~= true
	visual.firstCastUsedByPattern[pattern.patternCode] = true
	local targetPositions: { { userId: number, x: number, z: number } } = {}
	Present.forEachCombatant(runtime, function(userId, _, root)
		table.insert(targetPositions, {
			userId = userId,
			x = root.Position.X,
			z = root.Position.Z,
		})
	end)
	table.sort(targetPositions, function(a, b)
		return a.userId < b.userId
	end)
	local planTargets = targetPositions
	if pattern.patternCode == "P042" and #targetPositions >= 2 then
		-- Prefer non-MainTarget sub-targets for outer poison drop-off, capped to 2 players.
		local subTargets: { { userId: number, x: number, z: number } } = {}
		for _, entry in targetPositions do
			if entry.userId ~= runtime.bossMainTargetUserId then
				table.insert(subTargets, entry)
			end
		end
		if #subTargets == 0 then
			subTargets = targetPositions
		end
		planTargets = {}
		for index = 1, math.min(2, #subTargets) do
			table.insert(planTargets, subTargets[index])
		end
	end
	local poisonZones: { { x: number, z: number, radius: number } } = {}
	if pattern.patternCode == "P051" then
		for _, hazard in visual.hazardWorld.hazards do
			if hazard.groupId == Present.gimmickRules.POISON_GROUP_ID and hazard.isSafeArea ~= true then
				table.insert(poisonZones, {
					x = hazard.originX,
					z = hazard.originZ,
					radius = hazard.geometry.radius or 12,
				})
			end
		end
	end
	local sweepDir = visual.p023SweepDir
	if pattern.patternCode == "P023" then
		visual.p023SweepDir = -visual.p023SweepDir
	end
	local groggyThreshold = if pattern.patternCode == "P030"
		then math.max(100, (if monster ~= nil then monster.baseHp else 4500) * 0.08)
		else nil
	local center = visual.layout.bossArenaCenter
	local castId = if event.castId ~= nil then event.castId else runtime.bossCastSeq
	local now = Workspace:GetServerTimeNow()
	local activePrisons: { any } = {}
	for _, entry in visual.stonePrisons do
		if not entry.state.broken and now <= entry.state.detonateAt then
			table.insert(activePrisons, entry.state)
		end
	end
	if pattern.patternCode == "P044" and #activePrisons > 0 and #targetPositions > 0 then
		local snipeCandidates = {}
		for _, pos in targetPositions do
			local dx = pos.x - visual.bossX
			local dz = pos.z - visual.bossZ
			table.insert(snipeCandidates, {
				userId = pos.userId,
				distance = math.sqrt(dx * dx + dz * dz),
				alive = true,
			})
		end
		local eligible = Present.gimmickRules.filterEligibleSnipeTargets(snipeCandidates, activePrisons, now)
		if #eligible > 0 then
			table.sort(eligible, function(a, b)
				if a.distance == b.distance then
					return a.userId < b.userId
				end
				return a.distance > b.distance
			end)
			patternTargetId = eligible[1].userId
		end
	end
	local prisonWallMaxHp = math.max(80, (if monster ~= nil then monster.baseHp else 4500) * 0.03)
	local gazeMode = visual.p008NextGazeMode
	if pattern.patternCode == "P008" then
		visual.p008NextGazeMode = if gazeMode == "LookAway" then "LookAt" else "LookAway"
	end
	local effectiveArenaRadius = Present.resolveEffectiveArenaRadius(visual, runtime, floorCfg, now)
	local planMults = DungeonRuntimeDomain.resolveBossCastPlanMultipliers(monster)
	local plan, reason = Present.multiStage.buildCastPlan(pattern.patternCode, {
		resetSeq = runtime.bossResetSeq,
		castId = castId,
		originX = visual.bossX,
		originZ = visual.bossZ,
		dirX = dirX,
		dirZ = dirZ,
		floorY = readTelegraphSurfaceY(visual.layout.originY),
		-- The domain already advanced the pattern clock on the tick that started it; backdate to match.
		startServerTime = now - boss.phaseElapsed / speedMult,
		baseDamage = baseDamage,
		speedMult = speedMult,
		arenaShape = floorCfg.arenaShape,
		arenaRadius = effectiveArenaRadius,
		arenaCenterX = center.x,
		arenaCenterZ = center.z,
		isTutorialFirstCast = tutorialFirstCast,
		isFirstCast = isFirstCast,
		targetPositions = planTargets,
		waveCount = event.p047WaveCount,
		sweepDir = sweepDir,
		groggyThreshold = groggyThreshold,
		poisonZones = poisonZones,
		hpRatio = if boss.maxHp > 0 then boss.hp / boss.maxHp else 1,
		pillarWeakened = now < visual.bossWeakenUntil,
		activePrisons = activePrisons,
		prisonWallMaxHp = prisonWallMaxHp,
		gazeMode = gazeMode :: any,
		leapSlamRadius = pattern.hitboxRange,
		mainTargetUserId = runtime.bossMainTargetUserId,
		isEnraged = boss.isEnraged,
		brokenParts = Present.brokenPartFlags(boss),
		p065Variant = event.p065Variant,
		basicAttackVariant = event.basicAttackVariant,
		monsterId = resolveRuntimeBossMonsterId(data, floorCfg, runtime.isTutorial),
		neutralSpeedMult = planMults.neutralSpeedMult,
		patternCastSpeedMult = planMults.patternCastSpeedMult,
		chargeWidthMult = planMults.chargeWidthMult,
		chargeSpeedMult = planMults.chargeSpeedMult,
		recoveryMult = planMults.recoveryMult,
		comboSteps = event.comboSteps,
		comboRecoverySec = event.comboRecoverySec,
	})
	if plan == nil then
		warn("[Dungeon] No cast plan for pattern " .. pattern.patternCode .. ": " .. tostring(reason))
		return
	end
	if pattern.patternCode == "N06" or plan.comboCode ~= nil then
		for _, bp in plan.stages do
			if bp.stage.patternCode == "N06" and bp.stage.geometry.shape == "Line" then
				local chargeStage = bp.stage
				local widthCheck = DungeonRuntimeDomain.resolveSafeN06ChargeWidth(
					chargeStage.geometry.width or DungeonRuntimeDomain.N06_BASE_WIDTH,
					effectiveArenaRadius,
					center.x,
					center.z,
					chargeStage.originX,
					chargeStage.originZ,
					chargeStage.dirX,
					chargeStage.dirZ,
					chargeStage.geometry.length,
					Present.collectActiveGroundHazards(visual)
				)
				if not widthCheck.viable then
					return
				end
				chargeStage.geometry = table.clone(chargeStage.geometry)
				chargeStage.geometry.width = widthCheck.finalWidth
			end
		end
	end
	visual.activeStage = nil
	visual.activePlan = plan
	visual.activePlanMultipliers = planMults
	visual.planResetSeq = runtime.bossResetSeq
	visual.planCastId = castId
	visual.lastPlanVariant = plan.resolvedVariant
	visual.lastPlanCastId = castId
	visual.planPatternTargetUserId = patternTargetId
	visual.planFeel = { hitstopSec = pattern.hitstopSec, cameraShakePreset = pattern.cameraShakePreset }
	visual.p030GroggyState = if plan.groggyBreakThreshold ~= nil
		then Present.gimmickRules.createGroggyBreakState(castId, plan.groggyBreakThreshold, plan.groggyBreakDurationSec)
		else nil
	table.clear(visual.planTargetByStageId)
	table.clear(visual.spawnedStageIds)
	table.clear(visual.firedStageIds)
	table.clear(visual.endedStageIds)
	table.clear(visual.activeHitWindowStageIds)
	table.clear(visual.stageHitUsers)
	table.clear(visual.firedDedupeHits)
	visual.castHitUserCount = 0
	visual.castWallCrashed = false
	if #planTargets > 0 then
		for index, bp in plan.stages do
			if bp.stage.originRef == "TargetPos" then
				local slot = ((index - 1) % #planTargets) + 1
				visual.planTargetByStageId[bp.stageId] = planTargets[slot].userId
			end
		end
	end
	local arenaCenterLeap = false
	if planUsesArenaCenter(plan) then
		local dx = visual.bossX - center.x
		local dz = visual.bossZ - center.z
		if math.sqrt(dx * dx + dz * dz) > ARENA_CENTER_LEAP_MIN_DIST then
			shiftCastPlanTimes(plan, ARENA_CENTER_LEAP_DURATION_SEC)
			arenaCenterLeap = true
		end
	end
	if type(plan.flowerSpawns) == "table" then
		local flowerHp = math.max(50, (if monster ~= nil then monster.baseHp else 4500) * 0.02)
		for _, pos in plan.flowerSpawns do
			Present.spawnCleanseFlower(visual, pos.x, pos.z, flowerHp, now + 14.0)
		end
	end
	if type(plan.leapArcStartServerTime) == "number" and type(plan.leapArcEndServerTime) == "number" then
		visual.leapArcStartAt = plan.leapArcStartServerTime
		visual.leapArcEndAt = plan.leapArcEndServerTime
		visual.leapStartX = visual.bossX
		visual.leapStartZ = visual.bossZ
		local firstStage = if plan.comboCode ~= nil then plan.stages[#plan.stages] else plan.stages[1]
		visual.leapTargetX = if firstStage ~= nil then firstStage.stage.originX else visual.bossX
		visual.leapTargetZ = if firstStage ~= nil then firstStage.stage.originZ else visual.bossZ
		visual.leapPeakHeight = plan.leapPeakHeight or 14
		if firstStage ~= nil and firstStage.stage.originRef == "TargetPos" then
			local leapTargetId = visual.planPatternTargetUserId or runtime.bossMainTargetUserId
			if leapTargetId ~= nil then
				visual.planTargetByStageId[firstStage.stageId] = leapTargetId
			end
		end
	else
		visual.leapArcStartAt = nil
		visual.leapArcEndAt = nil
	end
	if arenaCenterLeap then
		visual.leapStartX = visual.bossX
		visual.leapStartZ = visual.bossZ
		visual.leapTargetX = center.x
		visual.leapTargetZ = center.z
		visual.leapArcStartAt = now
		visual.leapArcEndAt = now + ARENA_CENTER_LEAP_DURATION_SEC
		visual.leapPeakHeight = ARENA_CENTER_LEAP_PEAK_HEIGHT
		visual.bossX = center.x
		visual.bossZ = center.z
		local activePattern = runtime.boss.activePattern
		if activePattern ~= nil then
			activePattern.recoveryEndSec += ARENA_CENTER_LEAP_DURATION_SEC * speedMult
		end
	end
	visual.burstHoldUntil = nil
	visual.burstStartAt = nil
	local syncResult = DungeonRuntimeDomain.syncActivePatternWithCastPlan(runtime.boss, plan, now, planMults)
	if syncResult.synced and plan.damageStateOverride ~= nil and plan.stages[#plan.stages] ~= nil then
		visual.burstHoldUntil = plan.recoveryEndServerTime
		visual.burstStartAt = plan.postLandingGroggyStartServerTime or plan.exhaustedStartServerTime
	end
	if type(plan.coverRocks) == "table" and #plan.coverRocks > 0 then
		local lastStage = plan.stages[#plan.stages]
		local rockExpire = if lastStage ~= nil then lastStage.stage.hitEndServerTime + 1.2 else now + 7.0
		visual.pendingCoverRockSpawn = false
		Present.spawnCoverRocks(visual, plan.coverRocks, center.x, center.z, rockExpire)
		Present.emitBossSfx(visual, runtime, "BossPillarCrash", 0, center.x, center.z)
		Present.sendPacket(visual, {
			kind = "CoverWarning",
			resetSeq = runtime.bossResetSeq,
			castId = castId,
			stageId = 0,
			seq = 1,
			originX = center.x,
			originZ = center.z,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
		}, nil)
	end
	if type(plan.arenaPillars) == "table" and #plan.arenaPillars > 0 then
		Present.spawnArenaPillars(visual, plan.arenaPillars, now + 19.0)
	end
	if type(plan.dumbbellSpawns) == "table" and #plan.dumbbellSpawns > 0 then
		Present.spawnTrackingDumbbells(visual, plan.dumbbellSpawns, now)
	end
	visual.reflectCancelled = false
	visual.reflectWindowStartAt = plan.reflectWindowStartServerTime
	visual.reflectWindowEndAt = plan.reflectWindowEndServerTime
	visual.reflectWindowStartClock = nil
	visual.reflectVfxSent = false
	local roarId = resolveRuntimeBossMonsterId(data, floorCfg, runtime.isTutorial)
	Present.emitBossSfx(visual, runtime, "BossRoar_" .. tostring(roarId), 0)
	visual.invulnWindowStartAt = plan.invulnWindowStartServerTime
	visual.invulnWindowEndAt = plan.invulnWindowEndServerTime
	visual.invulnVfxSent = false
	if type(plan.cloneOrigin) == "table" then
		local firstBp = plan.stages[1]
		local lastBp = plan.stages[#plan.stages]
		local cloneExpire = if lastBp ~= nil then lastBp.stage.hitEndServerTime + 0.65 else now + 2.6
		local dashStart = if firstBp ~= nil then firstBp.stage.hitStartServerTime - 0.12 else nil
		local dashEnd = if firstBp ~= nil then firstBp.stage.hitEndServerTime + 0.20 else nil
		local dashLen = if firstBp ~= nil and firstBp.stage.geometry.length ~= nil
			then firstBp.stage.geometry.length
			else 58
		local cloneDirX = if firstBp ~= nil then firstBp.stage.dirX else dirX
		local cloneDirZ = if firstBp ~= nil then firstBp.stage.dirZ else dirZ
		Present.spawnBossClone(
			visual,
			plan.cloneOrigin.x,
			plan.cloneOrigin.z,
			cloneDirX,
			cloneDirZ,
			cloneExpire,
			dashStart,
			dashEnd,
			dashLen
		)
		Present.sendPacket(visual, {
			kind = "CloneStrike",
			resetSeq = runtime.bossResetSeq,
			castId = castId,
			stageId = 0,
			seq = 1,
			originX = plan.cloneOrigin.x,
			originZ = plan.cloneOrigin.z,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
		}, nil)
	end
	if type(plan.prisonSpawn) == "table" then
		Present.spawnStonePrison(visual, runtime, castId, plan.prisonSpawn)
	end
	if type(plan.safeDomeSpawn) == "table" then
		Present.spawnSafeDome(visual, runtime, castId, plan.safeDomeSpawn)
	end
	if type(plan.chainTetherSpawn) == "table" then
		Present.spawnChainTether(visual, runtime, castId, plan.chainTetherSpawn, baseDamage)
	end
	if type(plan.spearBarrierSpawn) == "table" then
		Present.spawnSpearBarrier(visual, runtime, castId, plan.spearBarrierSpawn)
	end
	if type(plan.gazeCheck) == "table" then
		Present.sendPacket(visual, {
			kind = "GazeWarn",
			resetSeq = runtime.bossResetSeq,
			castId = castId,
			stageId = 0,
			seq = 1,
			mode = plan.gazeCheck.mode,
			originX = visual.bossX,
			originZ = visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
		}, nil)
	end
	if type(plan.brazierSpawns) == "table" and #plan.brazierSpawns > 0 then
		Present.spawnBraziers(visual, runtime, castId, plan.brazierSpawns, baseDamage)
	end
	if type(plan.crossBoomerangSpawns) == "table" and #plan.crossBoomerangSpawns > 0 then
		local soloMode = #plan.crossBoomerangSpawns <= 1
		Present.spawnCrossBoomerangs(visual, runtime, castId, plan.crossBoomerangSpawns, soloMode)
	end
	if type(plan.frostShrinkStartServerTime) == "number" then
		Present.ensureFrostShrinkRing(visual, runtime, castId, plan.frostShrinkStartServerTime, baseDamage)
	end
	if type(plan.movingSafeRing) == "table" then
		Present.spawnMovingSafeRing(
			visual,
			runtime,
			castId,
			plan.movingSafeRing,
			plan.p061CloneCount or 3,
			now,
			plan.stages
		)
	end
	if pattern.patternCode == "P035" then
		Present.sendPacket(visual, {
			kind = "ClimaxStart",
			resetSeq = runtime.bossResetSeq,
			castId = castId,
			stageId = 0,
			seq = 1,
			originX = visual.bossX,
			originZ = visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
		}, nil)
	end
	visual.p047GroggyStartAt = plan.postLandingGroggyStartServerTime
	visual.p047GroggyEndAt = if plan.postLandingGroggyStartServerTime ~= nil
		then plan.postLandingGroggyStartServerTime + (plan.postLandingGroggyDurationSec or 3.0)
		else nil
	visual.exhaustedStartAt = plan.exhaustedStartServerTime
	visual.exhaustedEndAt = if plan.exhaustedStartServerTime ~= nil
		then plan.exhaustedStartServerTime + (plan.exhaustedDurationSec or 2.0)
		else nil
	visual.exhaustedCueSent = false
	visual.pendingWallCrashAt = nil
	visual.pendingWallCrashCastId = nil
	for _, bp in plan.stages do
		if now >= bp.stage.startServerTime then
			visual.spawnedStageIds[bp.stageId] = true
			if bp.hideTelegraph ~= true then
				Present.sendStage(visual, "Spawn", bp.stage, nil, Present.planStageExtra(visual, bp))
			end
		end
	end
end

function Present.planStageExtra(visual: FloorVisual, bp: any): { [string]: any }?
	local extra: { [string]: any }? = nil
	if bp.sequenceIndex ~= nil then
		extra = extra or {}
		extra.sequenceIndex = bp.sequenceIndex
	end
	if visual.activePlan ~= nil and visual.activePlan.comboCode ~= nil then
		extra = extra or {}
		extra.comboCode = visual.activePlan.comboCode
	end
	if bp.comboContinuationCue ~= nil then
		extra = extra or {}
		extra.comboContinuationCue = bp.comboContinuationCue
	end
	if bp.stage.patternCode == "P002" and visual.planPatternTargetUserId ~= nil then
		extra = extra or {}
		extra.eyeLockTargetUserId = visual.planPatternTargetUserId
	end
	if bp.stage.patternCode == "P008" and visual.activePlan ~= nil and type(visual.activePlan.gazeCheck) == "table" then
		extra = extra or {}
		extra.gazeMode = visual.activePlan.gazeCheck.mode
	end
	if bp.stage.originRef == "TargetPos" then
		local boundUserId = visual.planTargetByStageId[bp.stageId]
		if boundUserId ~= nil then
			extra = extra or {}
			extra.followTargetUserId = boundUserId
		end
	elseif
		bp.stage.originRef == "BossStart"
		and bp.stage.patternCode ~= "P044"
		and bp.stage.patternCode ~= "P054"
		and bp.stage.patternCode ~= "P032"
		and bp.stage.patternCode ~= "P046"
		and not (bp.stage.patternCode == "P062" and bp.stageId == 2)
		and not (bp.stage.patternCode == "BasicAttack" and bp.stage.geometry.shape == "Circle")
	then
		extra = extra or {}
		extra.followBoss = true
		if visual.planPatternTargetUserId ~= nil then
			extra.followTargetUserId = visual.planPatternTargetUserId
		end
	end
	if bp.stage.geometry ~= nil and type(bp.stage.geometry.width) == "number" and bp.stage.geometry.width > 0 then
		extra = extra or {}
		extra.finalWidth = bp.stage.geometry.width
	end
	return extra
end

-- Living, non-carrying encounter participants with their bodies.
function Present.forEachCombatant(
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	visit: (userId: number, player: Player, root: BasePart, humanoid: Humanoid) -> ()
)
	for userId, present in runtime.session.encounterParticipants do
		if present and not IdleLoopAdapter.isCarryingCage(userId) then
			local player = Players:GetPlayerByUserId(userId)
			local root = if player ~= nil then playerRoot(player) else nil
			local humanoid = if player ~= nil and player.Character ~= nil
				then player.Character:FindFirstChildOfClass("Humanoid")
				else nil
			if player ~= nil and root ~= nil and humanoid ~= nil and humanoid.Health > 0 then
				visit(userId, player, root, humanoid)
			end
		end
	end
end

function Present.applyPhase2Hit(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	player: Player,
	root: BasePart,
	humanoid: Humanoid,
	impact: any,
	defenseTag: string
)
	local damageMode = impact.damageMode or "Fixed"
	local damage = impact.damage or 0
	local isTrueDamage = false
	local bypassIFrame = impact.bypassIFrame == true
	if damageMode == "LethalCurrentHp" then
		damage = math.max(1, humanoid.Health)
		isTrueDamage = true
		bypassIFrame = true
	elseif damageMode == "MaxHpRatio" then
		local ratio = if type(impact.damageRatio) == "number" and impact.damageRatio > 0 then impact.damageRatio else 0
		if impact.exactMaxHpRatio == true or damage <= 0 then
			damage = humanoid.MaxHealth * ratio
		else
			damage = math.max(damage, humanoid.MaxHealth * ratio)
		end
		isTrueDamage = true
	else
		if runtime.isTutorial == true then
			damage *= Present.tutorialRules.BOSS_DAMAGE_MULT
		end
	end
	if damage <= 0 then
		return
	end
	local dx = root.Position.X - impact.originX
	local dz = root.Position.Z - impact.originZ
	if dx * dx + dz * dz < 1e-6 then
		dx = impact.dirX
		dz = impact.dirZ
	end
	local outcome = loadCombatAdapter().applyBossImpactToPlayer(player, {
		rawDamage = CheatRuntimeAdapter.resolveTakenDamage(player.UserId, damage),
		impactType = impact.impactType,
		impactDirX = dx,
		impactDirZ = dz,
		knockbackDist = impact.knockbackDist,
		launchHeight = impact.launchHeight or 0,
		downDurationSec = impact.downDurationSec,
		stunDurationSec = impact.stunDurationSec,
		bypassIFrame = bypassIFrame,
		noInterrupt = impact.noInterrupt == true,
		damageOnly = impact.damageOnly == true,
		playHitVfx = impact.playHitVfx == true,
		hitstopSec = impact.hitstopSec,
		cameraShakePreset = impact.cameraShakePreset,
		defenseTag = defenseTag,
	})
	if type(outcome) ~= "table" then
		return
	end
	if outcome.triggerBlockableVuln == true then
		visual.bossVulnUntil =
			Present.justDodge.refreshBossVulnWindow(visual.bossVulnUntil, Workspace:GetServerTimeNow(), true)
	end
	if type(outcome.appliedDamage) == "number" and outcome.appliedDamage > 0 then
		visual.castHitUserCount = DungeonRuntimeDomain.recordCastPlayerHit(runtime, runtime.bossCastSeq, player.UserId)
		if isTrueDamage then
			DungeonRuntimeAdapter.applyBossDamageToPlayer(player, humanoid, outcome.appliedDamage)
		else
			local hpDamage = takePlayerDamage(player, outcome.appliedDamage, true)
			if hpDamage > 0 then
				DungeonRuntimeAdapter.applyBossDamageToPlayer(player, humanoid, hpDamage)
			end
		end
	end
	if visual.chainTether ~= nil and type(impact.knockbackDist) == "number" and impact.knockbackDist > 0 then
		visual.chainTether =
			Present.gimmickRules.grantChainKnockbackGrace(visual.chainTether, Workspace:GetServerTimeNow())
	end
end

-- Puts a stage's swept or periodic hazard into the world and announces it.
function Present.launchHazard(visual: FloorVisual, bp: any, now: number)
	local stage = bp.stage
	local spec = table.clone(bp.spawnsHazardSpec)
	spec.originX = stage.originX
	spec.originZ = stage.originZ
	spec.dirX = stage.dirX
	spec.dirZ = stage.dirZ
	-- Start the hazard clock on this tick so the server ring and the client ring share one origin time.
	local late = now - spec.hitStartTime
	if late > 0 then
		spec.startTime += late
		spec.hitStartTime += late
		spec.expiresAt += late
	end
	local periodic = spec.hitMode == "Periodic"
	if periodic and stage.hitMode == "Instant" then
		-- Instant slams that leave a residual pool (e.g. P045) wait one interval before the first pool tick.
		spec.lastTickAt = spec.hitStartTime
	end
	local reserved, nextWorld, ids = Present.hazardRules.reserveGroup(visual.hazardWorld, { spec })
	local hazardId = ids[1]
	if not reserved or hazardId == nil then
		return
	end
	visual.hazardWorld = nextWorld
	-- P042 poison pools persist for the entire boss encounter without evicting earlier pools;
	-- floor reset / boss death clears all hazards via resetFloor.
	local packet = {
		kind = "Spawn",
		resetSeq = stage.resetSeq,
		castId = stage.castId,
		stageId = 1000 + hazardId,
		patternCode = stage.patternCode,
		defenseTag = spec.defenseTag,
		hitMode = spec.hitMode,
		geometry = spec.geometry,
		originX = spec.originX,
		originZ = spec.originZ,
		dirX = spec.dirX,
		dirZ = spec.dirZ,
		floorY = spec.floorY,
		startServerTime = spec.startTime,
		lockAtServerTime = spec.startTime,
		hitStartServerTime = spec.hitStartTime,
		hitEndServerTime = spec.expiresAt,
		locked = true,
		seq = 0,
		serverNow = now,
		isHazard = true,
		isResidual = periodic,
		ringStartR = spec.ringStartR,
		ringSpeed = spec.ringSpeed,
		ringMaxR = spec.ringMaxR,
		angularSpeedRadPerSec = spec.angularSpeedRadPerSec,
		sweepDir = spec.sweepDir,
		innerSafeRadius = spec.innerSafeRadius,
	}
	visual.liveHazards[hazardId] = {
		packet = packet,
		impact = {
			damage = spec.damage,
			damageMode = bp.damageMode,
			damageRatio = bp.damageRatio,
			noInterrupt = if periodic then true else bp.noInterrupt,
			damageOnly = periodic,
			launchHeight = bp.launchHeight,
			stunDurationSec = bp.stunDurationSec,
			-- Residual ticks are damage-only (no interrupt, no knockback, no shake); initial slam keeps its CC.
			impactType = if periodic then "Flinch" else bp.impactType,
			knockbackDist = if periodic then 0 else bp.knockbackDist,
			downDurationSec = if periodic then 0 else bp.downDurationSec,
			originX = spec.originX,
			originZ = spec.originZ,
			dirX = spec.dirX,
			dirZ = spec.dirZ,
			hitstopSec = if periodic then 0 else visual.planFeel.hitstopSec,
			cameraShakePreset = if periodic then "None" else visual.planFeel.cameraShakePreset,
		},
	}
	Present.sendPacket(visual, packet, nil)
end

function Present.beginBossDash(
	visual: FloorVisual,
	startX: number,
	startZ: number,
	endX: number,
	endZ: number,
	durationSec: number?
)
	local dx = endX - startX
	local dz = endZ - startZ
	if dx * dx + dz * dz < 0.25 then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local lerpDur = if type(durationSec) == "number"
			and durationSec == durationSec
			and durationSec > 0
		then durationSec
		else BossPoseRules.BOSS_DASH_LERP_SEC
	local attrDur = if type(durationSec) == "number"
			and durationSec == durationSec
			and durationSec > 0
		then durationSec
		else BossPoseRules.BOSS_DASH_ATTR_SEC
	visual.dashStartAt = now
	visual.dashEndAt = now + attrDur
	visual.dashDurationSec = lerpDur
	visual.dashStartX = startX
	visual.dashStartZ = startZ
	visual.dashEndX = endX
	visual.dashEndZ = endZ
	if visual.bossModel ~= nil then
		visual.bossModel:SetAttribute("BossDashStartAt", now)
		visual.bossModel:SetAttribute("BossDashEndAt", now + attrDur)
	end
end

function Present.triggerChargeWallCrashStun(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	_now: number
): boolean
	local stunnedBoss, applied, nextCrashCastId =
		DungeonRuntimeDomain.applySingleWallCrash(runtime.boss, runtime.bossCastSeq, visual.lastWallCrashCastId)
	if not applied then
		return false
	end
	visual.lastWallCrashCastId = nextCrashCastId
	visual.castWallCrashed = true
	runtime.castWallCrashed = true
	DungeonRuntimeDomain.resolveCastActiveWindowEnd(
		runtime,
		runtime.bossCastSeq,
		0,
		0,
		BossCombatFSM.WALL_CRASH_STUN_SEC
	)
	Present.cancelPlan(visual)
	runtime.boss = stunnedBoss
	runtime.activeComboCode = nil
	runtime.activeComboSteps = nil
	runtime.activeComboRecoverySec = nil
	visual.exhaustedStartAt = nil
	visual.exhaustedEndAt = nil
	visual.exhaustedCueSent = false
	visual.pendingWallCrashAt = nil
	visual.pendingWallCrashCastId = nil
	visual.castHitUserCount = 0
	visual.castWallCrashed = false
	visual.dashStartAt = nil
	visual.dashEndAt = nil
	visual.dashDurationSec = nil
	if visual.bossModel ~= nil then
		visual.bossModel:SetAttribute("BossDashStartAt", nil)
		visual.bossModel:SetAttribute("BossDashEndAt", nil)
	end
	Present.sendPacket(visual, {
		kind = "ChargeWallCrash",
		resetSeq = runtime.bossResetSeq,
		castId = runtime.bossCastSeq,
		stageId = 0,
		seq = 1,
		originX = visual.bossX,
		originZ = visual.bossZ,
		floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil),
	}, nil)
	return true
end

function Present.fireStage(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	bp: any,
	now: number,
	isWindowSweep: boolean?
)
	-- N06 dashes once on HitStart along its lock-frozen centerline using the resolved CastPlan travel duration.
	if isWindowSweep ~= true and bp.stage.patternCode == "N06" and visual.activePlan ~= nil then
		local plan = visual.activePlan
		local endX = if type(bp.lockedEndX) == "number" then bp.lockedEndX else plan.lockedChargeEndX
		local endZ = if type(bp.lockedEndZ) == "number" then bp.lockedEndZ else plan.lockedChargeEndZ
		local hitsWall = if bp.chargeHitsWall ~= nil then bp.chargeHitsWall == true else plan.chargeHitsWall == true
		if type(endX) == "number" and type(endZ) == "number" then
			local dashStartX = bp.stage.originX
			local dashStartZ = bp.stage.originZ
			local dashDuration = math.max(0.05, bp.stage.hitEndServerTime - bp.stage.hitStartServerTime)
			visual.bossYaw = math.atan2(-bp.stage.dirX, -bp.stage.dirZ)
			visual.bossX = endX
			visual.bossZ = endZ
			Present.beginBossDash(visual, dashStartX, dashStartZ, visual.bossX, visual.bossZ, dashDuration)
			if hitsWall then
				visual.pendingWallCrashAt = now + dashDuration
				visual.pendingWallCrashCastId = runtime.bossCastSeq
			end
		end
	end
	-- N08 dashes once on HitStart from its lock-time backstep origin to its lock-frozen endpoint.
	if isWindowSweep ~= true and bp.stage.patternCode == "N08" and visual.activePlan ~= nil then
		local plan = visual.activePlan
		local endX = if type(bp.lockedEndX) == "number" then bp.lockedEndX else plan.lockedChargeEndX
		local endZ = if type(bp.lockedEndZ) == "number" then bp.lockedEndZ else plan.lockedChargeEndZ
		if type(endX) == "number" and type(endZ) == "number" then
			local dashStartX = bp.stage.originX
			local dashStartZ = bp.stage.originZ
			visual.bossYaw = math.atan2(-bp.stage.dirX, -bp.stage.dirZ)
			visual.bossX = endX
			visual.bossZ = endZ
			Present.beginBossDash(visual, dashStartX, dashStartZ, visual.bossX, visual.bossZ)
		end
	end
	-- P066_LeapSlam and N07 land directly on the locked target circle.
	if bp.stage.patternCode == "P066_LeapSlam" or bp.stage.patternCode == "N07" then
		visual.bossX = visual.leapTargetX
		visual.bossZ = visual.leapTargetZ
		visual.leapArcStartAt = nil
		visual.leapArcEndAt = nil
	end
	-- P002_Magma lunges strictly to its Lock-frozen endpoint and spawns small magma pools along the trail.
	if bp.stage.patternCode == "P002_Magma" and visual.activePlan ~= nil then
		local plan = visual.activePlan
		local dashStartX = visual.bossX
		local dashStartZ = visual.bossZ
		local hitWall = plan.chargeHitsWall == true
		if type(plan.lockedChargeEndX) == "number" and type(plan.lockedChargeEndZ) == "number" then
			visual.bossX = plan.lockedChargeEndX
			visual.bossZ = plan.lockedChargeEndZ
			Present.beginBossDash(visual, dashStartX, dashStartZ, visual.bossX, visual.bossZ)
		end
		if hitWall then
			visual.pendingWallCrashAt = now + BossPoseRules.BOSS_DASH_LERP_SEC
			visual.pendingWallCrashCastId = runtime.bossCastSeq
		end
		local floorCfg = if dungeonData ~= nil then dungeonData.floorsByNumber[runtime.floor] else nil
		local bossMonsterId = if floorCfg ~= nil then floorCfg.bossMonsterId else 0
		local effectiveRadius = Present.resolveEffectiveArenaRadius(visual, runtime, floorCfg, now)
		local persistence = DungeonRuntimeDomain.resolveB10EnrageMagmaTrailPersistence(
			bossMonsterId,
			runtime.boss.isEnraged == true,
			12.0,
			effectiveRadius,
			visual.layout.bossArenaCenter.x,
			visual.layout.bossArenaCenter.z,
			bp.stage.originX,
			bp.stage.originZ,
			bp.stage.dirX,
			bp.stage.dirZ,
			bp.stage.geometry.length,
			Present.collectActiveGroundHazards(visual)
		)
		for _, pool in Present.multiStage.buildMagmaTrailHazards(plan) do
			if persistence.enhanced and persistence.bonusSec > 0 and pool.spawnsHazardSpec ~= nil then
				pool.spawnsHazardSpec.expiresAt += persistence.bonusSec
			end
			Present.launchHazard(visual, pool, now)
		end
	end
	-- P044_Hyper performs rapid arena-clamped dashes along each stage direction.
	if bp.stage.patternCode == "P044_Hyper" then
		local stage = bp.stage
		local layout = visual.layout
		local dashStartX = visual.bossX
		local dashStartZ = visual.bossZ
		local hitWall = false
		visual.bossX, visual.bossZ, hitWall = BossPoseRules.computeArenaClampedLungeWithWallHit(
			visual.bossX,
			visual.bossZ,
			stage.dirX,
			stage.dirZ,
			math.min(stage.geometry.length or 42, 42),
			layout.bossArenaCenter.x,
			layout.bossArenaCenter.z,
			layout.bossArenaRadius
		)
		Present.beginBossDash(visual, dashStartX, dashStartZ, visual.bossX, visual.bossZ)
		if hitWall then
			visual.pendingWallCrashAt = now + BossPoseRules.BOSS_DASH_LERP_SEC
			visual.pendingWallCrashCastId = runtime.bossCastSeq
		end
	end
	-- P002 fox charge actually lunges the boss along the locked telegraph line.
	if bp.stage.patternCode == "P002" then
		local stage = bp.stage
		local chargeDist = stage.geometry.length or 68
		local targetUserId = visual.planPatternTargetUserId or runtime.bossTargetUserId
		if targetUserId ~= nil then
			local pos = Present.targetPosition(targetUserId)
			if pos ~= nil then
				local toX = pos.X - stage.originX
				local toZ = pos.Z - stage.originZ
				local proj = toX * stage.dirX + toZ * stage.dirZ
				if proj > 4 then
					chargeDist = math.min(chargeDist, proj + 6)
				end
			end
		end
		local layout = visual.layout
		local dashStartX = visual.bossX
		local dashStartZ = visual.bossZ
		local hitWall = false
		visual.bossX, visual.bossZ, hitWall = BossPoseRules.computeArenaClampedLungeWithWallHit(
			stage.originX,
			stage.originZ,
			stage.dirX,
			stage.dirZ,
			chargeDist,
			layout.bossArenaCenter.x,
			layout.bossArenaCenter.z,
			layout.bossArenaRadius
		)
		Present.beginBossDash(visual, dashStartX, dashStartZ, visual.bossX, visual.bossZ)
		if hitWall then
			visual.pendingWallCrashAt = now + BossPoseRules.BOSS_DASH_LERP_SEC
			visual.pendingWallCrashCastId = runtime.bossCastSeq
		end
	end
	-- P023 Stage 1 short charge repositions the boss to the clamped non-wall-pinned landing center
	-- via a brief leap arc instead of a hard coordinate teleport.
	if bp.stage.patternCode == "P023" and bp.stageId == 1 and visual.activePlan ~= nil then
		local stage2 = visual.activePlan.stages[2]
		if stage2 ~= nil then
			local jumpStartX = visual.bossX
			local jumpStartZ = visual.bossZ
			local targetX = stage2.stage.originX
			local targetZ = stage2.stage.originZ
			local dx = targetX - jumpStartX
			local dz = targetZ - jumpStartZ
			visual.bossX = targetX
			visual.bossZ = targetZ
			if dx * dx + dz * dz > 1.0 then
				visual.leapStartX = jumpStartX
				visual.leapStartZ = jumpStartZ
				visual.leapTargetX = targetX
				visual.leapTargetZ = targetZ
				visual.leapArcStartAt = now
				visual.leapArcEndAt = now + 0.42
				visual.leapPeakHeight = 9.0
			end
		end
	end
	if bp.spawnsHazardSpec ~= nil then
		Present.launchHazard(visual, bp, now)
		if bp.stage.hitMode ~= "Instant" then
			return
		end
	end
	local stage = bp.stage
	if stage.patternCode == "P061" then
		local clone = visual.p061Clones[bp.stageId]
		if clone ~= nil then
			if clone.dashStartAt == nil or now < clone.dashStartAt then
				clone.dashStartAt = now
				clone.dashEndAt = now + 0.55
				clone.model:SetAttribute("CloneDashStartAt", now)
				clone.model:SetAttribute("CloneDashEndAt", now + 0.55)
			end
			Present.sendPacket(visual, {
				kind = "CloneSlashFx",
				resetSeq = runtime.bossResetSeq,
				castId = stage.castId,
				stageId = bp.stageId,
				seq = 1,
				originX = clone.startX + clone.dirX * 22,
				originZ = clone.startZ + clone.dirZ * 22,
				floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil),
			}, nil)
		end
	end
	local impact = {
		damage = bp.damage,
		damageMode = bp.damageMode,
		damageRatio = bp.damageRatio,
		impactType = bp.impactType,
		knockbackDist = bp.knockbackDist,
		launchHeight = bp.launchHeight,
		downDurationSec = bp.downDurationSec,
		stunDurationSec = bp.stunDurationSec,
		noInterrupt = bp.noInterrupt,
		damageOnly = bp.damageOnly == true,
		playHitVfx = bp.playHitVfx == true,
		originX = stage.originX,
		originZ = stage.originZ,
		dirX = stage.dirX,
		dirZ = stage.dirZ,
		hitstopSec = if bp.hitstopSec ~= nil
			then bp.hitstopSec
			elseif bp.damageOnly == true then 0
			else visual.planFeel.hitstopSec,
		cameraShakePreset = if bp.cameraShakePreset ~= nil
			then bp.cameraShakePreset
			elseif bp.damageOnly == true then "None"
			else visual.planFeel.cameraShakePreset,
	}
	Present.forEachCombatant(runtime, function(userId, player, root, humanoid)
		local stageUserKey = tostring(bp.stageId) .. ":" .. tostring(userId)
		local usesWindowDedupe = C.ACTIVE_WINDOW_PATTERNS[stage.patternCode] == true
		if usesWindowDedupe and visual.stageHitUsers[stageUserKey] then
			return
		end
		local inside = Present.stageRules.isPointInGeometry(
			stage.originX,
			stage.originZ,
			stage.dirX,
			stage.dirZ,
			root.Position.X,
			root.Position.Z,
			stage.geometry
		)
		if not inside and runtime.floor == 2 then
			inside =
				Present.stageRules.isFoxContactHit(stage, visual.bossX, visual.bossZ, root.Position.X, root.Position.Z)
		end
		if not inside and stage.patternCode == "BasicAttack" then
			-- Point-blank body overlap protection so standing right against the boss chest/feet never slips behind the cone vertex.
			local pdx = root.Position.X - visual.bossX
			local pdz = root.Position.Z - visual.bossZ
			if pdx * pdx + pdz * pdz <= 7.5 * 7.5 then
				inside = true
			end
		end
		if inside then
			-- P056 fury wave: players tucked behind a registered CoverRock shadow take 0 damage.
			if
				visual.activePlan ~= nil
				and visual.activePlan.requiresCoverCheck == true
				and Present.gimmickRules.isCoveredByRock(
					stage.originX,
					stage.originZ,
					root.Position.X,
					root.Position.Z,
					visual.coverRocks
				)
			then
				return
			end
			-- P014 / P038: players standing inside the active cyan SafeDome take 0 damage.
			if
				(stage.patternCode == "P014" or stage.patternCode == "P038")
				and Present.gimmickRules.isInsideSafeDome(visual.activeSafeDome, root.Position.X, root.Position.Z)
			then
				return
			end
			-- P061: players following the Moving Safe Ring take 0 damage from clone slashes.
			if
				stage.patternCode == "P061"
				and Present.gimmickRules.isInsideMovingSafeRing(
					visual.movingSafeRing,
					root.Position.X,
					root.Position.Z,
					Workspace:GetServerTimeNow()
				)
			then
				return
			end
			-- P008: Red ("LookAway") / Blue ("LookAt") gaze check protects players facing the required direction.
			if
				stage.patternCode == "P008"
				and visual.activePlan ~= nil
				and type(visual.activePlan.gazeCheck) == "table"
			then
				local look = root.CFrame.LookVector
				if
					Present.gimmickRules.evaluateGazeCheck(
						visual.activePlan.gazeCheck.mode,
						look.X,
						look.Z,
						root.Position.X,
						root.Position.Z,
						visual.bossX,
						visual.bossZ
					)
				then
					return
				end
				if visual.activePlan.gazeCheck.mode == "LookAway" then
					player:SetAttribute(
						"BossBlindUntil",
						Workspace:GetServerTimeNow() + Present.gimmickRules.P008_BLIND_DURATION_SEC
					)
				end
			end
			-- Overlapping personal circles in the same burst (e.g. P015_Burst_1) hit each player at most once.
			if type(bp.dedupeGroup) == "string" and bp.dedupeGroup ~= "" then
				local dedupeKey = bp.dedupeGroup .. ":" .. tostring(userId)
				if visual.firedDedupeHits[dedupeKey] then
					return
				end
				visual.firedDedupeHits[dedupeKey] = true
			end
			if usesWindowDedupe then
				visual.stageHitUsers[stageUserKey] = true
			end
			Present.applyPhase2Hit(visual, runtime, player, root, humanoid, impact, stage.defenseTag)
		end
	end)
end

-- Applies lock-time trajectory/endpoint sync for patterns that freeze their travel corridor at Lock.
function Present.syncLockedStageTrajectory(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	bp: any,
	nextStage: any,
	targetUserId: number?
)
	if nextStage.patternCode == "P002_Magma" and visual.activePlan ~= nil then
		-- Freeze the endpoint and magma trail on the same line the locked telegraph shows.
		local plan = visual.activePlan
		local layout = visual.layout
		local charge = Present.multiStage.resolveMagmaChargeAtLock(
			bp,
			layout.bossArenaCenter.x,
			layout.bossArenaCenter.z,
			layout.bossArenaRadius
		)
		nextStage.geometry.length = charge.length
		plan.lockedChargeEndX = charge.endX
		plan.lockedChargeEndZ = charge.endZ
		plan.chargeHitsWall = charge.hitsWall
		plan.magmaTrailDrops = charge.drops
	elseif nextStage.patternCode == "N08" and visual.activePlan ~= nil then
		-- Lock target once after the wall-clamped backstep and align hitbox, telegraph, and dash endpoint.
		local plan = visual.activePlan
		local layout = visual.layout
		local brokenParts = Present.brokenPartFlags(runtime.boss)
		local targetPos = if targetUserId ~= nil then Present.targetPosition(targetUserId) else nil
		local targetX = if targetPos ~= nil then targetPos.X else 0 / 0
		local targetZ = if targetPos ~= nil then targetPos.Z else 0 / 0
		local resolved = Present.multiStage.resolveN08PounceAtLock(
			visual.bossX,
			visual.bossZ,
			targetX,
			targetZ,
			nextStage.dirX,
			nextStage.dirZ,
			brokenParts.Tail == true,
			layout.bossArenaCenter.x,
			layout.bossArenaCenter.z,
			layout.bossArenaRadius
		)
		nextStage.originX = resolved.originX
		nextStage.originZ = resolved.originZ
		nextStage.dirX = resolved.dirX
		nextStage.dirZ = resolved.dirZ
		nextStage.geometry = table.clone(nextStage.geometry)
		nextStage.geometry.length = resolved.hitboxLength
		bp.lockedEndX = resolved.endX
		bp.lockedEndZ = resolved.endZ
		bp.chargeHitsWall = resolved.hitWall
		plan.lockedChargeEndX = resolved.endX
		plan.lockedChargeEndZ = resolved.endZ
		plan.chargeHitsWall = resolved.hitWall
		visual.bossYaw = math.atan2(-resolved.dirX, -resolved.dirZ)
	elseif nextStage.patternCode == "N06" and visual.activePlan ~= nil then
		-- Freeze N06 charge endpoint, clamped width, and travel duration along the locked centerline.
		local plan = visual.activePlan
		local layout = visual.layout
		local lockNow = Workspace:GetServerTimeNow()
		local floorCfg = if dungeonData ~= nil then dungeonData.floorsByNumber[visual.layout.floor] else nil
		local effectiveArenaRadius = Present.resolveEffectiveArenaRadius(visual, runtime, floorCfg, lockNow)
		local desiredDist = math.min(DungeonRuntimeDomain.N06_BASE_DIST, math.max(12, effectiveArenaRadius - 10))
		local endX, endZ, hitWall = BossPoseRules.computeArenaClampedLungeWithWallHit(
			nextStage.originX,
			nextStage.originZ,
			nextStage.dirX,
			nextStage.dirZ,
			desiredDist,
			layout.bossArenaCenter.x,
			layout.bossArenaCenter.z,
			effectiveArenaRadius,
			8,
			desiredDist
		)
		local dx = endX - nextStage.originX
		local dz = endZ - nextStage.originZ
		local actualLen = math.max(8, math.sqrt(dx * dx + dz * dz))
		local widthCheck = DungeonRuntimeDomain.resolveSafeN06ChargeWidth(
			nextStage.geometry.width or DungeonRuntimeDomain.N06_BASE_WIDTH,
			effectiveArenaRadius,
			layout.bossArenaCenter.x,
			layout.bossArenaCenter.z,
			nextStage.originX,
			nextStage.originZ,
			nextStage.dirX,
			nextStage.dirZ,
			actualLen,
			Present.collectActiveGroundHazards(visual)
		)
		nextStage.geometry = table.clone(nextStage.geometry)
		nextStage.geometry.length = actualLen
		if widthCheck.viable then
			nextStage.geometry.width = widthCheck.finalWidth
		else
			nextStage.geometry.width = DungeonRuntimeDomain.MIN_N06_CLAMPED_WIDTH
		end
		bp.lockedEndX = endX
		bp.lockedEndZ = endZ
		bp.chargeHitsWall = hitWall
		plan.lockedChargeEndX = endX
		plan.lockedChargeEndZ = endZ
		plan.chargeHitsWall = hitWall
		local chargeSpeedMult = if visual.activePlanMultipliers ~= nil
			then visual.activePlanMultipliers.chargeSpeedMult
			else 1
		local travelDuration = actualLen / (DungeonRuntimeDomain.N06_BASE_CHARGE_SPEED * chargeSpeedMult)
		local oldHitEnd = nextStage.hitEndServerTime
		nextStage.hitEndServerTime = nextStage.hitStartServerTime + travelDuration
		local delta = nextStage.hitEndServerTime - oldHitEnd
		if delta ~= 0 then
			local foundCurrent = false
			for _, otherBp in plan.stages do
				if foundCurrent then
					otherBp.stage.startServerTime += delta
					otherBp.stage.lockAtServerTime += delta
					otherBp.stage.hitStartServerTime += delta
					otherBp.stage.hitEndServerTime += delta
					if otherBp.backstepStartServerTime ~= nil then
						otherBp.backstepStartServerTime += delta
					end
					if otherBp.backstepEndServerTime ~= nil then
						otherBp.backstepEndServerTime += delta
					end
				elseif otherBp.stageId == bp.stageId then
					foundCurrent = true
				end
			end
			plan.recoveryEndServerTime += delta
			if plan.exhaustedStartServerTime ~= nil then
				plan.exhaustedStartServerTime += delta
				visual.exhaustedStartAt = plan.exhaustedStartServerTime
				visual.exhaustedEndAt = plan.exhaustedStartServerTime + (plan.exhaustedDurationSec or 2.0)
			end
			DungeonRuntimeDomain.syncActivePatternWithCastPlan(
				runtime.boss,
				plan,
				lockNow,
				visual.activePlanMultipliers
			)
		end
		visual.bossYaw = math.atan2(-nextStage.dirX, -nextStage.dirZ)
	end
end

-- Follows the target until the lock time, sending a Lock or a drift SnapshotSync.
function Present.aimPlanStage(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	bp: any,
	now: number,
	forceLock: boolean
)
	local stage = bp.stage
	if stage.locked then
		return
	end
	local aimAt = if forceLock then math.max(now, stage.lockAtServerTime) else now
	local originX = visual.bossX
	local originZ = visual.bossZ
	local targetUserId = visual.planPatternTargetUserId or runtime.bossTargetUserId
	if stage.patternCode == "P044" or stage.patternCode == "P054" or stage.originRef == "ArenaCenter" then
		originX = stage.originX
		originZ = stage.originZ
	elseif stage.originRef == "TargetPos" then
		local boundUserId = visual.planTargetByStageId[bp.stageId]
		local pos = if boundUserId ~= nil then Present.targetPosition(boundUserId) else nil
		if pos ~= nil then
			originX = pos.X
			originZ = pos.Z
		else
			originX = stage.originX
			originZ = stage.originZ
		end
	end
	local dirX, dirZ = Present.stageAim(visual, targetUserId, stage.dirX, stage.dirZ)
	if
		stage.patternCode == "P032"
		or stage.patternCode == "P051"
		or (stage.patternCode == "P062" and bp.stageId == 2)
	then
		dirX = stage.dirX
		dirZ = stage.dirZ
	elseif stage.patternCode == "P044" and targetUserId ~= nil then
		local pos = Present.targetPosition(targetUserId)
		if pos ~= nil then
			local dx = pos.X - originX
			local dz = pos.Z - originZ
			local len = math.sqrt(dx * dx + dz * dz)
			if len > 1e-4 then
				dirX = dx / len
				dirZ = dz / len
			end
		end
		if visual.cloneModel ~= nil and visual.cloneModel.PrimaryPart ~= nil then
			visual.cloneDirX = dirX
			visual.cloneDirZ = dirZ
			visual.cloneModel:SetAttribute("CloneDirX", dirX)
			visual.cloneModel:SetAttribute("CloneDirZ", dirZ)
		end
	end
	if stage.patternCode == "BasicAttack" and stage.geometry.shape == "Circle" then
		local dirLen = math.sqrt(dirX * dirX + dirZ * dirZ)
		if dirLen > 1e-6 then
			originX += (dirX / dirLen) * 6
			originZ += (dirZ / dirLen) * 6
		end
	end
	local nextStage, didLock = Present.stageRules.updateAimBeforeLock(stage, aimAt, originX, originZ, dirX, dirZ)
	local extra = Present.planStageExtra(visual, bp)
	if didLock then
		bp.stage = nextStage
		Present.syncLockedStageTrajectory(visual, runtime, bp, nextStage, targetUserId)
		if nextStage.patternCode == "P066_LeapSlam" or nextStage.patternCode == "N07" then
			local layout = visual.layout
			local distToTarget = math.sqrt(
				(nextStage.originX - visual.bossX) * (nextStage.originX - visual.bossX)
					+ (nextStage.originZ - visual.bossZ) * (nextStage.originZ - visual.bossZ)
			)
			local clampedX, clampedZ = BossPoseRules.computeArenaClampedLunge(
				visual.bossX,
				visual.bossZ,
				nextStage.originX - visual.bossX,
				nextStage.originZ - visual.bossZ,
				distToTarget,
				layout.bossArenaCenter.x,
				layout.bossArenaCenter.z,
				layout.bossArenaRadius
			)
			visual.leapStartX = visual.bossX
			visual.leapStartZ = visual.bossZ
			visual.leapTargetX = clampedX
			visual.leapTargetZ = clampedZ
		end
		if bp.hideTelegraph ~= true then
			Present.sendStage(visual, "Lock", nextStage, nil, extra)
		end
		return
	end
	local turned = nextStage.dirX * stage.dirX + nextStage.dirZ * stage.dirZ < C.TELEGRAPH_RESEND_AIM_COS
	local moved = math.abs(nextStage.originX - stage.originX) + math.abs(nextStage.originZ - stage.originZ) > 0.5
	if turned or moved then
		nextStage.seq += 1
		bp.stage = nextStage
		if bp.hideTelegraph ~= true then
			Present.sendStage(visual, "SnapshotSync", nextStage, nil, extra)
		end
	end
end

function Present.stepPlan(visual: FloorVisual, runtime: DungeonRuntimeDomain.FloorRuntimeState, now: number)
	-- v3.2 Phase 1: B7 Bull (90%) and B13 Polar Bear (50%) passive damage reduction removed.
	runtime.boss.damageReductionRatio = 0
	Present.clearDamageReductionAura(visual)
	-- A flinch or stagger inside a Large burst window keeps both the window and its GroggyExpose.
	if visual.burstHoldUntil ~= nil then
		local holdUntil = visual.burstHoldUntil
		local phase = runtime.boss.phase
		local startAt = visual.burstStartAt or holdUntil
		local reflectCut = now < startAt and runtime.boss.activePattern == nil and visual.reflectWindowEndAt ~= nil
		if now >= holdUntil or phase == "Dead" or reflectCut then
			visual.burstHoldUntil = nil
			visual.burstStartAt = nil
		elseif now >= startAt and runtime.boss.activePattern == nil then
			runtime.nextPatternAllowedAt = math.max(runtime.nextPatternAllowedAt or 0, os.clock() + (holdUntil - now))
			if phase == "Approach" then
				runtime.boss = BossCombatFSM.stopApproach(runtime.boss)
			end
			if phase == "Stunned" or phase == "KnockedDown" or phase == "PartBreak" then
				runtime.boss.damageStateOverride = "GroggyExpose"
			end
			if visual.exhaustedStartAt ~= nil then
				visual.exhaustedStartAt = nil
				visual.exhaustedEndAt = nil
				visual.exhaustedCueSent = false
			end
			visual.p047GroggyStartAt = startAt
			visual.p047GroggyEndAt = holdUntil
		end
	end
	-- Manage P047 post-landing GroggyExpose window (opens strictly after final jump wave landing).
	if visual.p047GroggyStartAt ~= nil and visual.p047GroggyEndAt ~= nil then
		if
			now >= visual.p047GroggyStartAt
			and now < visual.p047GroggyEndAt
			and runtime.boss.phase ~= "Dead"
			and runtime.boss.phase ~= "Stunned"
			and runtime.boss.phase ~= "KnockedDown"
		then
			runtime.boss.damageStateOverride = "GroggyExpose"
		elseif now >= visual.p047GroggyEndAt then
			if
				runtime.boss.damageStateOverride == "GroggyExpose"
				and not Present.holdsTailBreakGroggy(visual, runtime.boss)
			then
				runtime.boss.damageStateOverride = nil
			end
			visual.p047GroggyStartAt = nil
			visual.p047GroggyEndAt = nil
		end
	end
	-- Trigger scheduled charge wall-crash stun at the exact moment the dash slams into the arena wall.
	if visual.pendingWallCrashAt ~= nil then
		local validCast = visual.pendingWallCrashCastId == runtime.bossCastSeq
		if
			not validCast
			or runtime.boss.phase == "Dead"
			or runtime.boss.phase == "Stunned"
			or runtime.boss.phase == "KnockedDown"
		then
			visual.pendingWallCrashAt = nil
			visual.pendingWallCrashCastId = nil
		elseif now >= visual.pendingWallCrashAt then
			visual.pendingWallCrashAt = nil
			visual.pendingWallCrashCastId = nil
			Present.triggerChargeWallCrashStun(visual, runtime, now)
		end
	end
	-- Manage post-charge / post-signature Exhausted punish window (e.g. N06, P002, P002_Magma, P044, P044_Hyper).
	if visual.exhaustedStartAt ~= nil and visual.exhaustedEndAt ~= nil then
		local exhaustedBlocked = runtime.boss.phase == "Dead"
			or runtime.boss.phase == "Stunned"
			or runtime.boss.phase == "KnockedDown"
			or runtime.boss.phase == "PartBreak"
		if now >= visual.exhaustedStartAt and now < visual.exhaustedEndAt and not exhaustedBlocked then
			runtime.boss.damageStateOverride = "GroggyExpose"
			if not visual.exhaustedCueSent then
				visual.exhaustedCueSent = true
				Present.emitBossSfx(visual, runtime, "BossExhaustedPant", 0)
			end
		elseif now >= visual.exhaustedEndAt or exhaustedBlocked then
			if
				runtime.boss.damageStateOverride == "GroggyExpose"
				and runtime.boss.phase ~= "Stunned"
				and not Present.holdsTailBreakGroggy(visual, runtime.boss)
			then
				runtime.boss.damageStateOverride = nil
			end
			visual.exhaustedStartAt = nil
			visual.exhaustedEndAt = nil
			visual.exhaustedCueSent = false
		end
	end
	-- Manage P046 single-sequence Reflect (3.0s, facing locked, cracks 0.7s early) then 4.5s GroggyExpose.
	if visual.reflectCancelled == true then
		Present.clearP046Reflect(visual, runtime)
	elseif visual.reflectWindowStartAt ~= nil and visual.reflectWindowEndAt ~= nil then
		local interrupted = runtime.boss.phase == "Dead"
			or runtime.boss.phase == "Stunned"
			or runtime.boss.phase == "KnockedDown"
			or runtime.boss.phase == "PartBreak"
		if now >= visual.reflectWindowStartAt and now < visual.reflectWindowEndAt and not interrupted then
			if visual.reflectWindowStartClock == nil then
				visual.reflectWindowStartClock = os.clock() - math.max(0, now - visual.reflectWindowStartAt)
			end
			runtime.boss.reflectActive = true
			runtime.boss.reflectStartedAt = visual.reflectWindowStartClock
			runtime.boss.damageStateOverride = "Reflect"
			local cracking = Present.gimmickRules.isP046CrackWarning(visual.reflectWindowEndAt, now)
			Present.ensureReflectShield(visual, cracking)
			if not visual.reflectVfxSent then
				visual.reflectVfxSent = true
				Present.emitBossSfx(visual, runtime, "BossReflectActivate", 0)
				Present.sendPacket(visual, {
					kind = "ReflectWindow",
					resetSeq = runtime.bossResetSeq,
					castId = runtime.bossCastSeq,
					stageId = 0,
					seq = 1,
					originX = visual.bossX,
					originZ = visual.bossZ,
					floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil),
				}, nil)
			end
			if cracking then
				Present.emitBossSfx(visual, runtime, "BossReflectBreak", 0)
			end
		else
			if runtime.boss.reflectActive == true or now >= visual.reflectWindowEndAt or interrupted then
				if now >= visual.reflectWindowEndAt and not interrupted then
					Present.emitBossSfx(visual, runtime, "BossReflectBreak", 0)
					Present.emitBossSfx(visual, runtime, "BossExhaustedPant", 0)
					Present.sendPacket(visual, {
						kind = "ReflectBroken",
						resetSeq = runtime.bossResetSeq,
						castId = runtime.bossCastSeq,
						stageId = 0,
						seq = 1,
						originX = visual.bossX,
						originZ = visual.bossZ,
						floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil),
					}, nil)
				end
				Present.clearP046Reflect(visual, runtime)
			end
		end
	end
	-- Manage P059 airborne Invulnerable window (0.80s leap only).
	if visual.invulnWindowStartAt ~= nil and visual.invulnWindowEndAt ~= nil then
		if
			now >= visual.invulnWindowStartAt
			and now < visual.invulnWindowEndAt
			and runtime.boss.phase ~= "Dead"
			and runtime.boss.phase ~= "Stunned"
			and runtime.boss.phase ~= "KnockedDown"
		then
			runtime.boss.damageStateOverride = "Invulnerable"
			if not visual.invulnVfxSent then
				visual.invulnVfxSent = true
				Present.sendPacket(visual, {
					kind = "InvulnWindow",
					resetSeq = runtime.bossResetSeq,
					castId = runtime.bossCastSeq,
					stageId = 0,
					seq = 1,
					originX = visual.bossX,
					originZ = visual.bossZ,
					floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil),
				}, nil)
			end
		elseif now >= visual.invulnWindowEndAt then
			if runtime.boss.damageStateOverride == "Invulnerable" then
				runtime.boss.damageStateOverride = nil
			end
			visual.invulnWindowStartAt = nil
			visual.invulnWindowEndAt = nil
		end
	end
	local plan = visual.activePlan
	if plan == nil then
		return
	end
	local boss = runtime.boss
	-- A natural return to Idle lets remaining stages finish; stagger, death, and reset cut them.
	if runtime.bossResetSeq ~= visual.planResetSeq or C.PHASES_THAT_CANNOT_TURN[boss.phase] then
		Present.cancelPlan(visual)
		return
	end
	if visual.pendingCoverRockSpawn and (visual.leapArcEndAt == nil or now >= visual.leapArcEndAt) then
		visual.pendingCoverRockSpawn = false
		if type(plan.coverRocks) == "table" and #plan.coverRocks > 0 then
			local center = visual.layout.bossArenaCenter
			local rockExpire = visual.coverRocksExpireAt or (now + 7.0)
			Present.spawnCoverRocks(visual, plan.coverRocks, center.x, center.z, rockExpire)
			Present.sendPacket(visual, {
				kind = "CoverWarning",
				resetSeq = runtime.bossResetSeq,
				castId = visual.planCastId,
				stageId = 0,
				seq = 1,
				originX = center.x,
				originZ = center.z,
				floorY = readTelegraphSurfaceY(visual.layout.originY),
			}, nil)
		end
	end
	local filtered, removed = Present.multiStage.filterStagesForBrokenParts(plan, Present.brokenPartFlags(boss), now)
	if #removed > 0 then
		for _, bp in plan.stages do
			if table.find(removed, bp.stageId) ~= nil and visual.spawnedStageIds[bp.stageId] then
				Present.sendStage(visual, "Cancel", bp.stage, nil)
			end
		end
		visual.activePlan = filtered
		plan = filtered
		if plan.comboCode ~= nil and #plan.stages == 0 then
			DungeonRuntimeDomain.cancelActiveCombo(runtime, "TailBrokenMissingStep")
			Present.cancelPlan(visual)
			return
		end
	end
	local pending = false
	for _, bp in plan.stages do
		local id = bp.stageId
		if
			plan.comboCode ~= nil
			and not visual.spawnedStageIds[id]
			and visual.planPatternTargetUserId ~= nil
			and Present.targetPosition(visual.planPatternTargetUserId) == nil
		then
			-- Target left mid-combo before this step started: cancel remaining steps without snapping onto another player.
			DungeonRuntimeDomain.cancelActiveCombo(runtime, "TargetLost")
			Present.cancelPlan(visual)
			return
		end
		if
			bp.backstepStartServerTime ~= nil
			and bp.backstepApplied ~= true
			and not visual.spawnedStageIds[id]
			and now >= bp.backstepStartServerTime
		then
			bp.backstepApplied = true
			local targetUserId = visual.planPatternTargetUserId or runtime.bossTargetUserId
			local aimDirX, aimDirZ = Present.stageAim(visual, targetUserId, bp.stage.dirX, bp.stage.dirZ)
			local layout = visual.layout
			local startX, startZ = visual.bossX, visual.bossZ
			local backDist = bp.backstepDist or 16
			local backX, backZ = BossPoseRules.computeArenaClampedLungeWithWallHit(
				startX,
				startZ,
				-aimDirX,
				-aimDirZ,
				backDist,
				layout.bossArenaCenter.x,
				layout.bossArenaCenter.z,
				layout.bossArenaRadius,
				8
			)
			visual.bossYaw = math.atan2(-aimDirX, -aimDirZ)
			visual.bossX = backX
			visual.bossZ = backZ
			Present.beginBossDash(visual, startX, startZ, backX, backZ, 0.55)
		end
		if not visual.spawnedStageIds[id] and now >= bp.stage.startServerTime then
			local originX = visual.bossX
			local originZ = visual.bossZ
			if bp.stage.originRef == "TargetPos" then
				local boundUserId = visual.planTargetByStageId[id]
				local pos = if boundUserId ~= nil then Present.targetPosition(boundUserId) else nil
				if pos ~= nil then
					originX = pos.X
					originZ = pos.Z
				else
					originX = bp.stage.originX
					originZ = bp.stage.originZ
				end
			elseif bp.stage.originRef == "ArenaCenter" then
				originX = bp.stage.originX
				originZ = bp.stage.originZ
			end
			local targetUserId = visual.planPatternTargetUserId or runtime.bossTargetUserId
			local dirX, dirZ = bp.stage.dirX, bp.stage.dirZ
			if
				bp.stage.patternCode ~= "P032"
				and bp.stage.patternCode ~= "P046"
				and bp.stage.patternCode ~= "P051"
				and not (bp.stage.patternCode == "P062" and bp.stageId == 2)
			then
				dirX, dirZ = Present.stageAim(visual, targetUserId, bp.stage.dirX, bp.stage.dirZ)
			end
			if bp.stage.patternCode == "BasicAttack" and bp.stage.geometry.shape == "Circle" then
				local dirLen = math.sqrt(dirX * dirX + dirZ * dirZ)
				if dirLen > 1e-6 then
					originX += (dirX / dirLen) * 6
					originZ += (dirZ / dirLen) * 6
				end
			end
			local nextStage, didLock =
				Present.stageRules.updateAimBeforeLock(bp.stage, now, originX, originZ, dirX, dirZ)
			bp.stage = nextStage
			if didLock then
				Present.syncLockedStageTrajectory(visual, runtime, bp, nextStage, targetUserId)
			end
			visual.spawnedStageIds[id] = true
			if bp.hideTelegraph ~= true then
				Present.sendStage(visual, "Spawn", bp.stage, nil, Present.planStageExtra(visual, bp))
			end
		elseif visual.spawnedStageIds[id] and not visual.firedStageIds[id] then
			Present.aimPlanStage(visual, runtime, bp, now, false)
		end
		local isAnimDrivenBasic = bp.stage.patternCode == "BasicAttack"
			and bp.spawnsHazardSpec == nil
			and bp.stage.hitMode == "Instant"
		local isActiveWindowMelee = C.ACTIVE_WINDOW_PATTERNS[bp.stage.patternCode] == true
			and bp.spawnsHazardSpec == nil
			and bp.stage.hitMode == "Instant"
		local bossAnimPlaying = visual.bossModel ~= nil and AnimationDriver.isPlayingNonLooped(visual.bossModel)
		local hitFallbackGraceSec = if isAnimDrivenBasic
			then (if bp.hideTelegraph == true then 0.55 else 0.45)
			elseif isActiveWindowMelee then 0.14
			else 0
		if
			visual.spawnedStageIds[id]
			and not visual.firedStageIds[id]
			and now >= bp.stage.hitStartServerTime + hitFallbackGraceSec
		then
			Present.aimPlanStage(visual, runtime, bp, now, true)
			if isAnimDrivenBasic and bp.hideTelegraph == true and bp.stage.originRef == "BossStart" then
				bp.stage.originX = visual.bossX
				bp.stage.originZ = visual.bossZ
				bp.stage.dirX = -math.sin(visual.bossYaw)
				bp.stage.dirZ = -math.cos(visual.bossYaw)
			end
			visual.firedStageIds[id] = true
			if isActiveWindowMelee then
				visual.activeHitWindowStageIds[id] = true
			end
			Present.fireStage(visual, runtime, bp, now)
		elseif isActiveWindowMelee and visual.activeHitWindowStageIds[id] then
			-- Keep sweeping while the animation HitStart..HitEnd window is open (deduped per player per stage).
			if isAnimDrivenBasic and bp.hideTelegraph == true and bp.stage.originRef == "BossStart" then
				bp.stage.originX = visual.bossX
				bp.stage.originZ = visual.bossZ
				bp.stage.dirX = -math.sin(visual.bossYaw)
				bp.stage.dirZ = -math.cos(visual.bossYaw)
			end
			Present.fireStage(visual, runtime, bp, now, true)
		end
		local keepWindowOpenForAnim = isAnimDrivenBasic
			and visual.activeHitWindowStageIds[id] == true
			and bossAnimPlaying
			and now < bp.stage.hitEndServerTime + 2.5
		if
			visual.firedStageIds[id]
			and not visual.endedStageIds[id]
			and not keepWindowOpenForAnim
			and now >= bp.stage.hitEndServerTime + hitFallbackGraceSec
		then
			visual.activeHitWindowStageIds[id] = nil
			visual.endedStageIds[id] = true
			if bp.hideTelegraph ~= true then
				Present.sendStage(visual, "End", bp.stage, nil)
			end
		end
		if not visual.endedStageIds[id] then
			pending = true
		end
	end
	if not pending then
		local finishedPlan = visual.activePlan
		local finishedCastId = visual.planCastId
		local exposure: BossCombatFSM.ExposureResolution? = nil
		if finishedPlan ~= nil then
			local lastBp = finishedPlan.stages[#finishedPlan.stages]
			local baseRecovery = if lastBp ~= nil
				then math.max(0, finishedPlan.recoveryEndServerTime - lastBp.stage.hitEndServerTime)
				else 0
			exposure = DungeonRuntimeDomain.resolveCastActiveWindowEnd(
				runtime,
				finishedCastId,
				baseRecovery,
				nil,
				BossCombatFSM.WALL_CRASH_STUN_SEC
			)
			Present.observeExchangeBoundary(visual, runtime, finishedPlan, now, exposure)
		end
		visual.activePlan = nil
		if visual.reflectWindowStartAt ~= nil or runtime.boss.reflectActive == true then
			Present.clearP046Reflect(visual, runtime)
		end
	end
end

-- Records server-observed target habits strictly at exchange boundaries (never mid-attack).
function Present.observeExchangeBoundary(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	finishedPlan: any,
	now: number,
	exposure: BossCombatFSM.ExposureResolution?
)
	local current = world
	if current == nil then
		return
	end
	local targetUserId = visual.planPatternTargetUserId or runtime.bossTargetUserId
	if targetUserId == nil then
		return
	end
	local targetPos = Present.targetPosition(targetUserId)
	if targetPos == nil then
		return
	end
	local dx = targetPos.X - visual.bossX
	local dz = targetPos.Z - visual.bossZ
	local dist = math.sqrt(dx * dx + dz * dz)
	local fwdX = -math.sin(visual.bossYaw)
	local fwdZ = -math.cos(visual.bossYaw)
	local dot = if dist > 1e-4 then (dx * fwdX + dz * fwdZ) / dist else 1
	local cross = if dist > 1e-4 then (fwdX * dz - fwdZ * dx) / dist else 0
	local nextWorld = current
	if dist >= 26 then
		nextWorld = DungeonRuntimeDomain.recordObservedTargetBehavior(
			nextWorld,
			visual.ownerUserId,
			targetUserId,
			"FarKite",
			now
		)
	elseif dist <= 12 then
		local closeTag: any = if dot < -0.35 then "RearLinger" else "CloseSpam"
		nextWorld = DungeonRuntimeDomain.recordObservedTargetBehavior(
			nextWorld,
			visual.ownerUserId,
			targetUserId,
			closeTag,
			now
		)
	end
	if math.abs(cross) >= 0.45 then
		local side = if cross > 0 then 1 else -1
		if visual.lastObservedTargetSide[targetUserId] == side then
			local streak = (visual.sameSideStrafeStreak[targetUserId] or 0) + 1
			visual.sameSideStrafeStreak[targetUserId] = streak
			if streak >= 2 then
				nextWorld = DungeonRuntimeDomain.recordObservedTargetBehavior(
					nextWorld,
					visual.ownerUserId,
					targetUserId,
					"SameSideStrafe",
					now
				)
			end
		else
			visual.lastObservedTargetSide[targetUserId] = side
			visual.sameSideStrafeStreak[targetUserId] = 1
		end
	end
	local code = if type(finishedPlan) == "table" then finishedPlan.patternCode else nil
	if
		exposure ~= nil
		and exposure.outcome == "AllMissed"
		and (code == "N06" or code == "N18" or code == "P002" or code == "P002_Magma")
	then
		nextWorld = DungeonRuntimeDomain.recordObservedTargetBehavior(
			nextWorld,
			visual.ownerUserId,
			targetUserId,
			"ChargeSideDodge",
			now
		)
	end
	world = nextWorld
end

-- Re-sends live Phase 2 stages and hazards to members who joined or respawned.
function Present.syncHazardViewers(visual: FloorVisual)
	local current = world
	if current == nil then
		return
	end
	for userId, ownerId in current.memberOwner do
		if ownerId == visual.ownerUserId and visual.hazardViewers[userId] ~= true then
			visual.hazardViewers[userId] = true
			local plan = visual.activePlan
			if plan ~= nil then
				for _, bp in plan.stages do
					if
						visual.spawnedStageIds[bp.stageId]
						and not visual.endedStageIds[bp.stageId]
						and bp.hideTelegraph ~= true
					then
						Present.sendStage(visual, "SnapshotSync", bp.stage, userId, Present.planStageExtra(visual, bp))
					end
				end
			end
			for _, entry in visual.liveHazards do
				Present.sendPacket(visual, entry.packet, userId)
			end
		end
	end
end

function Present.stepPhase2(visual: FloorVisual)
	local current = world
	local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
	if runtime == nil then
		return
	end
	Present.syncHazardViewers(visual)
	local now = Workspace:GetServerTimeNow()
	local dt = math.clamp(now - (visual.lastHazardStepAt or now), 0, 0.5)
	visual.lastHazardStepAt = now

	-- Hazards step before the plan, so a ring launched this tick starts expanding on the next one.
	local samples = {}
	local bodies: { [number]: { player: Player, root: BasePart, humanoid: Humanoid } } = {}
	local positions: { [number]: { x: number, z: number } } = {}
	Present.forEachCombatant(runtime, function(userId, player, root, humanoid)
		local position = root.Position
		local previous = visual.prevPlayerPosByUser[userId]
		table.insert(samples, {
			userId = userId,
			prevX = if previous ~= nil then previous.x else position.X,
			prevZ = if previous ~= nil then previous.z else position.Z,
			x = position.X,
			z = position.Z,
			footY = position.Y - humanoid.HipHeight - root.Size.Y * 0.5,
		})
		positions[userId] = { x = position.X, z = position.Z }
		bodies[userId] = { player = player, root = root, humanoid = humanoid }
	end)
	visual.prevPlayerPosByUser = positions

	local nextWorld, hits = Present.hazardRules.step(visual.hazardWorld, now, dt, samples)
	visual.hazardWorld = nextWorld
	for _, hit in hits do
		local entry = visual.liveHazards[hit.hazardId]
		local body = bodies[hit.userId]
		if entry ~= nil and body ~= nil then
			Present.applyPhase2Hit(visual, runtime, body.player, body.root, body.humanoid, entry.impact, hit.defenseTag)
		end
	end
	Present.pruneHazards(visual, false)
	Present.stepCleanseFlowers(visual, now)
	Present.stepStonePrisons(visual, now, bodies)
	Present.stepPhase4B(visual, runtime, now, dt, bodies)
	Present.stepPhase4D(visual, runtime, now, bodies)
	Present.stepPhase5(visual, runtime, now, dt, bodies)
	Present.stepPlan(visual, runtime, now)
end

-- Runs once per domain tick, after that tick's events.
function Present.stepStage(visual: FloorVisual)
	Present.stepPhase2(visual)
	local stage = visual.activeStage
	if stage == nil then
		return
	end
	local current = world
	local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
	local pattern = if runtime ~= nil then runtime.boss.activePattern else nil
	-- Stun, knockdown, part break, flinch, death, and reset all drop the pattern or bump resetSeq.
	if current == nil or runtime == nil or pattern == nil or runtime.bossResetSeq ~= stage.resetSeq then
		Present.cancelStage(visual)
		return
	end
	local boss = runtime.boss
	local effective = BossCombatFSM.resolvePatternEffectiveStats(pattern, Present.brokenPartFlags(boss))
	Present.reshapeStage(visual, effective.hitboxRange)
	Present.updateStageAim(visual, false)
	Present.retimeStage(visual, boss, pattern, runtime)
	for userId, ownerId in current.memberOwner do
		if ownerId == visual.ownerUserId and visual.stageViewers[userId] ~= true then
			Present.sendStage(visual, "SnapshotSync", visual.activeStage, userId)
		end
	end
end

function Present.damageStage(visual: FloorVisual, event: DungeonRuntimeDomain.FloorStepEvent, now: number)
	Present.updateStageAim(visual, true)
	-- Honor the weakened reach resolved by the domain at HitStart (a part may have broken mid-telegraph).
	Present.reshapeStage(visual, event.effectiveHitboxRange)
	local damage = if event.damage ~= nil then event.damage else 0
	local stage = visual.activeStage
	local current = world
	if stage == nil or current == nil or damage <= 0 then
		return
	end
	local runtime = current.floors[visual.ownerUserId]
	if runtime == nil then
		return
	end
	if runtime.isTutorial == true then
		damage = damage * Present.tutorialRules.BOSS_DAMAGE_MULT
	end
	local combat = loadCombatAdapter()
	local routeImpact = combat.applyBossImpactToPlayer
	for userId, present in runtime.session.encounterParticipants do
		if present and not IdleLoopAdapter.isCarryingCage(userId) then
			local player = Players:GetPlayerByUserId(userId)
			local root = if player ~= nil then playerRoot(player) else nil
			local humanoid = if player ~= nil and player.Character ~= nil
				then player.Character:FindFirstChildOfClass("Humanoid")
				else nil
			if root ~= nil and humanoid ~= nil and humanoid.Health > 0 then
				local inside = Present.stageRules.isPointInGeometry(
					stage.originX,
					stage.originZ,
					stage.dirX,
					stage.dirZ,
					root.Position.X,
					root.Position.Z,
					stage.geometry
				)
				if inside then
					local effectiveDamage = CheatRuntimeAdapter.resolveTakenDamage(userId, damage)
					if type(routeImpact) == "function" and player ~= nil then
						local dx = root.Position.X - stage.originX
						local dz = root.Position.Z - stage.originZ
						if dx * dx + dz * dz < 1e-6 then
							dx = stage.dirX
							dz = stage.dirZ
						end
						local outcome = routeImpact(player, {
							rawDamage = effectiveDamage,
							impactType = event.impactType,
							impactDirX = dx,
							impactDirZ = dz,
							knockbackDist = event.knockbackDist,
							launchHeight = event.launchHeight,
							downDurationSec = event.downDurationSec,
							hitstopSec = event.hitstopSec,
							cameraShakePreset = event.cameraShakePreset,
						})
						if
							type(outcome) == "table"
							and type(outcome.appliedDamage) == "number"
							and outcome.appliedDamage > 0
						then
							local hpDamage = takePlayerDamage(player, outcome.appliedDamage, true)
							if hpDamage > 0 then
								DungeonRuntimeAdapter.applyBossDamageToPlayer(player, humanoid, hpDamage)
							end
						end
					elseif not isInvulnerable(userId, now) and player ~= nil and effectiveDamage > 0 then
						local hpDamage = takePlayerDamage(player, effectiveDamage, true)
						if hpDamage > 0 then
							DungeonRuntimeAdapter.applyBossDamageToPlayer(player, humanoid, hpDamage)
						end
					end
				end
			end
		end
	end
end

function Present.rearmBossZone(ownerUserId: number, now: number)
	local current = world
	local data = dungeonData
	if current == nil or data == nil then
		return
	end
	local runtime = current.floors[ownerUserId]
	if runtime == nil then
		return
	end
	local ids = {}
	for userId, present in runtime.session.bossZonePlayers do
		if present then
			table.insert(ids, userId)
		end
	end
	for _, userId in ids do
		local player = Players:GetPlayerByUserId(userId)
		if player ~= nil and isAlive(player) and world ~= nil then
			local ok, nextWorld = DungeonRuntimeDomain.enterBossZone(world, data, userId, now)
			if ok then
				world = nextWorld :: DungeonRuntimeDomain.DungeonWorldState
			end
		end
	end
end

function Present.applyStepEvent(visual: FloorVisual, event: DungeonRuntimeDomain.FloorStepEvent, now: number)
	if event.kind == "PatternStarted" then
		Present.spawnStage(visual, event)
	elseif event.kind == "PatternCancelled" then
		Present.cancelStage(visual)
	elseif
		visual.activePlan ~= nil
		and (event.kind == "BossTrackStop" or event.kind == "BossHitStart" or event.kind == "BossHitEnd")
	then
		-- The cast plan owns Phase 2 timing; the FSM events must not judge a second hit.
		return
	elseif event.kind == "BossTrackStop" then
		Present.updateStageAim(visual, true)
	elseif event.kind == "BossHitStart" then
		Present.damageStage(visual, event, now)
	elseif event.kind == "BossHitEnd" then
		Present.closeStage(visual, "End")
	elseif event.kind == "ComedyMirrorSpawned" then
		local current = world
		local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
		if runtime ~= nil and runtime.activeComedy ~= nil and runtime.activeComedy.patternId == "G02" then
			local mirror = runtime.activeComedy :: any
			Present.spawnEgoMirror(visual, mirror)
			Present.sendPacket(visual, {
				kind = "G02MirrorSpawn",
				patternId = "G02",
				emoteNoticeDelaySec = Present.comedyRules.EMOTE_NOTICE_DELAY_SEC,
				emoteDurationSec = Present.comedyRules.EMOTE_DURATION_SEC,
				bossX = visual.bossX,
				bossZ = visual.bossZ,
				resetSeq = runtime.bossResetSeq,
				castId = runtime.bossCastSeq,
				stageId = 0,
				seq = mirror.instanceId,
				originX = mirror.mirrorX,
				originZ = mirror.mirrorZ,
				floorY = readTelegraphSurfaceY(visual.layout.originY),
				mirrorScale = mirror.mirrorScale,
				showTailHint = mirror.showTailHint,
			}, nil)
		end
	elseif event.kind == "ComedyMirrorFlexStarted" then
		local current = world
		local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
		if runtime ~= nil and runtime.activeComedy ~= nil and runtime.activeComedy.patternId == "G02" then
			local mirror = runtime.activeComedy :: any
			Present.sendPacket(visual, {
				kind = "G02MirrorFlexStart",
				resetSeq = runtime.bossResetSeq,
				castId = runtime.bossCastSeq,
				stageId = 0,
				seq = mirror.instanceId,
				originX = mirror.mirrorX,
				originZ = mirror.mirrorZ,
				floorY = readTelegraphSurfaceY(visual.layout.originY),
				showTailHint = mirror.showTailHint,
			}, nil)
		end
	elseif event.kind == "ComedyMirrorFlexBeat" then
		Present.sendPacket(visual, {
			kind = "G02MirrorFlexBeat",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.mirrorX or visual.bossX,
			originZ = event.mirrorZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			beatCount = event.flexBeatCount or 1,
		}, nil)
	elseif event.kind == "ComedyMirrorShatterDown" then
		Present.clearEgoMirror(visual)
	elseif event.kind == "ComedyMirrorEnded" then
		Present.clearEgoMirror(visual)
		Present.sendPacket(visual, {
			kind = "G02MirrorEnd",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.mirrorX or visual.bossX,
			originZ = event.mirrorZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			reason = event.comedyReason or "Ended",
		}, nil)
	elseif event.kind == "ComedySquatSpawned" then
		local current = world
		local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
		if runtime ~= nil and runtime.activeComedy ~= nil and runtime.activeComedy.patternId == "G03" then
			local squat = runtime.activeComedy :: any
			Present.spawnG03Barbell(visual, squat)
			Present.sendPacket(visual, {
				kind = "G03SquatSpawn",
				patternId = "G03",
				emoteNoticeDelaySec = Present.comedyRules.EMOTE_NOTICE_DELAY_SEC,
				emoteDurationSec = Present.comedyRules.EMOTE_DURATION_SEC,
				bossX = visual.bossX,
				bossZ = visual.bossZ,
				resetSeq = runtime.bossResetSeq,
				castId = runtime.bossCastSeq,
				stageId = 0,
				seq = squat.instanceId,
				originX = squat.barbellX,
				originZ = squat.barbellZ,
				floorY = readTelegraphSurfaceY(visual.layout.originY),
				barbellScale = squat.barbellScale,
				totalReps = squat.totalReps,
				platePairs = squat.platePairs,
			}, nil)
		end
	elseif event.kind == "ComedySquatLiftStarted" then
		local current = world
		local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
		if runtime ~= nil and runtime.activeComedy ~= nil and runtime.activeComedy.patternId == "G03" then
			local squat = runtime.activeComedy :: any
			Present.mountG03BarbellToBoss(visual, squat)
			Present.sendPacket(visual, {
				kind = "G03SquatLift",
				resetSeq = runtime.bossResetSeq,
				castId = runtime.bossCastSeq,
				stageId = 0,
				seq = squat.instanceId,
				originX = visual.bossX,
				originZ = visual.bossZ,
				floorY = readTelegraphSurfaceY(visual.layout.originY),
				barbellScale = squat.barbellScale,
				totalReps = squat.totalReps,
			}, nil)
		end
	elseif event.kind == "ComedySquatRepStarted" then
		local platePairs = event.platePairs or 1
		if visual.g03BarbellModel ~= nil then
			Present.setG03PlatePairs(visual.g03BarbellModel, platePairs)
		end
		visual.g03BarbellPlatePairs = platePairs
		local current = world
		local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
		if runtime ~= nil then
			Present.spawnG03RepTelegraph(visual, runtime, event)
		end
		Present.sendPacket(visual, {
			kind = "G03SquatRep",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			repIndex = event.repIndex or 1,
			totalReps = event.totalReps or 5,
			platePairs = platePairs,
			barbellScale = event.barbellScale or 1.0,
		}, nil)
	elseif event.kind == "ComedySquatShockwave" or event.kind == "ComedySquatFinisherSlam" then
		local current = world
		local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
		if runtime ~= nil then
			Present.spawnG03Shockwave(visual, runtime, event, now)
		end
		Present.sendPacket(visual, {
			kind = "G03SquatShockwave",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			repIndex = event.repIndex or 1,
			totalReps = event.totalReps or 5,
			platePairs = event.platePairs or 1,
			waveTier = event.waveTier or "Slow",
			isFinisher = event.isFinisher == true,
		}, nil)
	elseif event.kind == "ComedySquatExhausted" then
		Present.dropG03BarbellToFloor(visual, event.platePairs or 5, event.barbellScale or 1.0)
		Present.sendPacket(visual, {
			kind = "G03SquatExhausted",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			platePairs = event.platePairs or 5,
			exhaustedSec = event.exhaustedSec or 2.5,
		}, nil)
	elseif event.kind == "ComedySquatToppleDown" then
		Present.clearG03Barbell(visual, true)
	elseif event.kind == "ComedySquatEnded" then
		Present.clearG03Barbell(visual, true)
		Present.sendPacket(visual, {
			kind = "G03SquatEnd",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			reason = event.comedyReason or "Ended",
			platePairs = event.platePairs or visual.g03BarbellPlatePairs or 1,
		}, nil)
	elseif event.kind == "ComedyProteinSpawned" then
		local current = world
		local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
		if runtime ~= nil and runtime.activeComedy ~= nil and runtime.activeComedy.patternId == "G01" then
			local protein = runtime.activeComedy :: any
			local data = dungeonData
			local floorCfg = if data ~= nil then data.floorsByNumber[runtime.floor] else nil
			local bossMonsterId = if data ~= nil and floorCfg ~= nil
				then resolveRuntimeBossMonsterId(data, floorCfg, runtime.isTutorial)
				else nil
			Present.spawnG01Shaker(visual, protein, bossMonsterId)
			Present.sendPacket(visual, {
				kind = "G01ProteinSpawn",
				patternId = "G01",
				emoteNoticeDelaySec = Present.comedyRules.EMOTE_NOTICE_DELAY_SEC,
				emoteDurationSec = Present.comedyRules.EMOTE_DURATION_SEC,
				bossX = visual.bossX,
				bossZ = visual.bossZ,
				resetSeq = runtime.bossResetSeq,
				castId = runtime.bossCastSeq,
				stageId = 0,
				seq = protein.instanceId,
				originX = protein.shakerX,
				originZ = protein.shakerZ,
				floorY = readTelegraphSurfaceY(visual.layout.originY),
				shakerScale = protein.shakerScale,
				interruptThreshold = protein.interruptThreshold,
			}, nil)
		end
	elseif event.kind == "ComedyProteinRunStarted" then
		Present.sendPacket(visual, {
			kind = "G01ProteinRun",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			targetX = event.shakerX or visual.bossX,
			targetZ = event.shakerZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
		}, nil)
	elseif event.kind == "ComedyProteinDrinkStarted" then
		local current = world
		local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
		if runtime ~= nil and runtime.activeComedy ~= nil and runtime.activeComedy.patternId == "G01" then
			local protein = runtime.activeComedy :: any
			local data = dungeonData
			local floorCfg = if data ~= nil then data.floorsByNumber[runtime.floor] else nil
			local bossMonsterId = if data ~= nil and floorCfg ~= nil
				then resolveRuntimeBossMonsterId(data, floorCfg, runtime.isTutorial)
				else nil
			Present.mountG01ShakerToBoss(visual, protein, bossMonsterId)
			Present.sendPacket(visual, {
				kind = "G01ProteinDrink",
				resetSeq = runtime.bossResetSeq,
				castId = runtime.bossCastSeq,
				stageId = 0,
				seq = protein.instanceId,
				originX = visual.bossX,
				originZ = visual.bossZ,
				floorY = readTelegraphSurfaceY(visual.layout.originY),
				shakerScale = protein.shakerScale,
				liquidStage = protein.liquidStage,
				drinkDurationSec = event.drinkDurationSec or 5.0,
				interruptThreshold = protein.interruptThreshold,
			}, nil)
		end
	elseif event.kind == "ComedyProteinGulpBeat" then
		Present.sendPacket(visual, {
			kind = "G01ProteinGulp",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			liquidStage = event.liquidStage or visual.g01ShakerLiquidStage or 4,
		}, nil)
	elseif event.kind == "ComedyProteinLiquidDrained" then
		local stage = event.liquidStage or 0
		if visual.g01ShakerModel ~= nil then
			Present.setG01LiquidStage(visual.g01ShakerModel, stage)
		end
		visual.g01ShakerLiquidStage = stage
	elseif event.kind == "ComedyProteinDrinkCompleted" then
		if visual.g01ShakerModel ~= nil then
			Present.setG01LiquidStage(visual.g01ShakerModel, 0)
		end
		visual.g01ShakerLiquidStage = 0
	elseif event.kind == "ComedyProteinBottleTossed" then
		local scale = event.shakerScale or visual.g01ShakerScale or 1.0
		Present.clearG01Shaker(visual)
		Present.sendPacket(visual, {
			kind = "G01ProteinBottleToss",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			shakerScale = scale,
		}, nil)
	elseif event.kind == "ComedyProteinInterruptDown" then
		Present.clearG01Shaker(visual)
	elseif event.kind == "ComedyProteinRageStarted" then
		Present.clearG01Shaker(visual)
		Present.sendPacket(visual, {
			kind = "G01ProteinRage",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			rageDurationSec = event.rageDurationSec or 8.0,
			rageDamageMult = event.rageDamageMult or 1.4,
			rageSpeedMult = event.rageSpeedMult or 1.3,
		}, nil)
	elseif event.kind == "ComedyProteinExhaustedStarted" then
		Present.sendPacket(visual, {
			kind = "G01ProteinExhausted",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			exhaustedSec = event.exhaustedSec or 2.0,
		}, nil)
	elseif event.kind == "ComedyProteinBuffEnded" then
		Present.sendPacket(visual, {
			kind = "G01ProteinBuffEnd",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
		}, nil)
	elseif event.kind == "ComedyProteinEnded" then
		Present.clearG01Shaker(visual)
		Present.sendPacket(visual, {
			kind = "G01ProteinEnd",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			reason = event.comedyReason or "Ended",
			liquidStage = event.liquidStage or visual.g01ShakerLiquidStage or 0,
		}, nil)
	elseif event.kind == "ComedyKettlebellSpawned" then
		local current = world
		local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
		if runtime ~= nil and runtime.activeComedy ~= nil and runtime.activeComedy.patternId == "G04" then
			local kb = runtime.activeComedy :: any
			Present.spawnG04Kettlebell(visual, kb)
			Present.sendPacket(visual, {
				kind = "G04KettlebellSpawn",
				patternId = "G04",
				emoteNoticeDelaySec = Present.comedyRules.EMOTE_NOTICE_DELAY_SEC,
				emoteDurationSec = Present.comedyRules.EMOTE_DURATION_SEC,
				bossX = visual.bossX,
				bossZ = visual.bossZ,
				resetSeq = runtime.bossResetSeq,
				castId = runtime.bossCastSeq,
				stageId = 0,
				seq = kb.instanceId,
				originX = kb.kettlebellX,
				originZ = kb.kettlebellZ,
				floorY = readTelegraphSurfaceY(visual.layout.originY),
				kettlebellScale = kb.kettlebellScale,
				totalSwings = kb.totalSwings,
				counterThreshold = kb.counterThreshold,
			}, nil)
		end
	elseif event.kind == "ComedyKettlebellRunStarted" then
		Present.sendPacket(visual, {
			kind = "G04KettlebellRun",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			targetX = event.kettlebellX or visual.bossX,
			targetZ = event.kettlebellZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
		}, nil)
	elseif event.kind == "ComedyKettlebellPickupStarted" then
		local current = world
		local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
		if runtime ~= nil and runtime.activeComedy ~= nil and runtime.activeComedy.patternId == "G04" then
			Present.mountG04KettlebellToBoss(visual, runtime.activeComedy :: any)
		end
	elseif event.kind == "ComedyKettlebellSwingStarted" then
		Present.sendPacket(visual, {
			kind = "G04KettlebellSwing",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			swingIndex = event.swingIndex or 1,
			totalSwings = event.totalSwings or 3,
			swingSpeedMult = event.swingSpeedMult or 1.0,
			kettlebellScale = event.kettlebellScale or visual.g04KettlebellScale or 1.0,
		}, nil)
	elseif event.kind == "ComedyKettlebellAimLocked" then
		local traj = event.trajectory
		if traj ~= nil then
			Present.sendPacket(visual, {
				kind = "G04KettlebellAimLock",
				resetSeq = event.resetSeq or 0,
				castId = event.castId or 0,
				stageId = 0,
				seq = event.comedyInstanceId or 0,
				originX = traj.startX,
				originZ = traj.startZ,
				impactX = traj.impactX,
				impactZ = traj.impactZ,
				bounceX = traj.bounceX,
				bounceZ = traj.bounceZ,
				lineHalfWidth = traj.lineHalfWidth,
				bounceRadius = traj.bounceRadius,
				flightDurationSec = traj.flightDurationSec,
				bounceDurationSec = traj.bounceDurationSec,
				floorY = readTelegraphSurfaceY(visual.layout.originY),
			}, nil)
		end
	elseif event.kind == "ComedyKettlebellSlipLaunched" then
		local current = world
		local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
		if runtime ~= nil and runtime.activeComedy ~= nil and runtime.activeComedy.patternId == "G04" then
			Present.launchG04Kettlebell(visual, runtime.activeComedy :: any, event.flightDamage or 10)
		end
		local traj = event.trajectory
		if traj ~= nil then
			Present.sendPacket(visual, {
				kind = "G04KettlebellLaunch",
				resetSeq = event.resetSeq or 0,
				castId = event.castId or 0,
				stageId = 0,
				seq = event.comedyInstanceId or 0,
				originX = traj.startX,
				originZ = traj.startZ,
				startHeight = traj.startHeight,
				dirX = traj.dirX,
				dirZ = traj.dirZ,
				impactX = traj.impactX,
				impactZ = traj.impactZ,
				bounceX = traj.bounceX,
				bounceZ = traj.bounceZ,
				lineHalfWidth = traj.lineHalfWidth,
				bounceRadius = traj.bounceRadius,
				bounceApexHeight = traj.bounceApexHeight,
				flightDurationSec = traj.flightDurationSec,
				bounceDurationSec = traj.bounceDurationSec,
				floorY = readTelegraphSurfaceY(visual.layout.originY),
				kettlebellScale = event.kettlebellScale or visual.g04KettlebellScale or 1.0,
			}, nil)
		end
	elseif event.kind == "ComedyKettlebellWallBounced" then
		local current = world
		local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
		local traj = event.trajectory
		if runtime ~= nil and traj ~= nil then
			local prevX = visual.g04KettlebellPrevX or traj.startX
			local prevZ = visual.g04KettlebellPrevZ or traj.startZ
			Present.sweepG04FlightHit(visual, runtime, prevX, prevZ, traj.impactX, traj.impactZ, traj)
			visual.g04KettlebellPrevX = traj.impactX
			visual.g04KettlebellPrevZ = traj.impactZ
			Present.sendPacket(visual, {
				kind = "G04KettlebellWallBounce",
				resetSeq = event.resetSeq or 0,
				castId = event.castId or 0,
				stageId = 0,
				seq = event.comedyInstanceId or 0,
				originX = traj.impactX,
				originZ = traj.impactZ,
				targetX = traj.bounceX,
				targetZ = traj.bounceZ,
				bounceRadius = traj.bounceRadius,
				bounceDurationSec = traj.bounceDurationSec,
				floorY = readTelegraphSurfaceY(visual.layout.originY),
			}, nil)
		end
	elseif event.kind == "ComedyKettlebellBounceLanded" then
		local current = world
		local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
		local traj = event.trajectory
		if runtime ~= nil and traj ~= nil then
			Present.applyG04BounceLandingHit(visual, runtime, traj, event.bounceDamage or 10)
			Present.sendPacket(visual, {
				kind = "G04KettlebellBounceLand",
				resetSeq = event.resetSeq or 0,
				castId = event.castId or 0,
				stageId = 0,
				seq = event.comedyInstanceId or 0,
				originX = traj.bounceX,
				originZ = traj.bounceZ,
				bounceRadius = traj.bounceRadius,
				floorY = readTelegraphSurfaceY(visual.layout.originY),
			}, nil)
		end
	elseif event.kind == "ComedyKettlebellOffBalanceStarted" then
		Present.sendPacket(visual, {
			kind = "G04KettlebellOffBalance",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			offBalanceSec = event.offBalanceSec or 3.8,
			counterThreshold = event.counterThreshold or 80,
		}, nil)
	elseif event.kind == "ComedyKettlebellToppleDown" then
		Present.clearG04Kettlebell(visual)
	elseif event.kind == "ComedyKettlebellEnded" then
		Present.clearG04Kettlebell(visual)
		Present.sendPacket(visual, {
			kind = "G04KettlebellEnd",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			reason = event.comedyReason or "Ended",
		}, nil)
	elseif event.kind == "ComedyTreadmillSpawned" then
		local current = world
		local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
		if runtime ~= nil and runtime.activeComedy ~= nil and runtime.activeComedy.patternId == "G06" then
			Present.spawnG06Treadmill(visual, runtime.activeComedy)
		end
		Present.sendPacket(visual, {
			kind = "G06TreadmillSpawn",
			patternId = "G06",
			emoteNoticeDelaySec = Present.comedyRules.EMOTE_NOTICE_DELAY_SEC,
			emoteDurationSec = Present.comedyRules.EMOTE_DURATION_SEC,
			bossX = visual.bossX,
			bossZ = visual.bossZ,
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.treadmillX or visual.bossX,
			originZ = event.treadmillZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			treadmillScale = event.treadmillScale or 2.0,
			speedTier = event.speedTier or 1,
			speedValue = event.speedValue or 10,
		}, nil)
	elseif event.kind == "ComedyTreadmillRunStarted" then
		Present.sendPacket(visual, {
			kind = "G06TreadmillRun",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			targetX = event.bossDeckX or visual.bossX,
			targetZ = event.bossDeckZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
		}, nil)
	elseif event.kind == "ComedyTreadmillMounted" then
		Present.sendPacket(visual, {
			kind = "G06TreadmillMount",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.treadmillX or visual.bossX,
			originZ = event.treadmillZ or visual.bossZ,
			consoleX = event.consoleX or visual.bossX,
			consoleZ = event.consoleZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			treadmillScale = event.treadmillScale or 2.0,
			speedTier = event.speedTier or 1,
			speedValue = event.speedValue or 10,
		}, nil)
	elseif event.kind == "ComedyTreadmillLaunched" then
		-- Per TASK-292: clear the treadmill on launch before WallCrashFall/GroggyExpose.
		Present.clearG06Treadmill(visual)
		Present.sendPacket(visual, {
			kind = "G06TreadmillLaunch",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.bossDeckX or visual.bossX,
			originZ = event.bossDeckZ or visual.bossZ,
			targetX = event.wallImpactX or visual.bossX,
			targetZ = event.wallImpactZ or visual.bossZ,
			reboundX = event.reboundX or visual.bossX,
			reboundZ = event.reboundZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			treadmillScale = event.treadmillScale or 2.0,
			launchDurationSec = event.launchDurationSec or 0.70,
			launchApexHeight = event.launchApexHeight or 10.0,
		}, nil)
	elseif event.kind == "ComedyTreadmillWallImpact" then
		Present.sendPacket(visual, {
			kind = "G06TreadmillWallCrash",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.wallImpactX or visual.bossX,
			originZ = event.wallImpactZ or visual.bossZ,
			reboundX = event.reboundX or visual.bossX,
			reboundZ = event.reboundZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			treadmillScale = event.treadmillScale or 2.0,
		}, nil)
	elseif event.kind == "ComedyTreadmillCrashDown" then
		Present.clearG06Treadmill(visual)
		Present.sendPacket(visual, {
			kind = "G06TreadmillKnockdown",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.reboundX or visual.bossX,
			originZ = event.reboundZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			downDurationSec = event.downDurationSec or 5.0,
		}, nil)
	elseif event.kind == "ComedyTreadmillEnded" then
		Present.clearG06Treadmill(visual)
		Present.sendPacket(visual, {
			kind = "G06TreadmillEnd",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			reason = event.comedyReason or "Ended",
		}, nil)
	elseif event.kind == "ComedyPushUpSpawned" then
		local current = world
		local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
		if runtime ~= nil and runtime.activeComedy ~= nil and runtime.activeComedy.patternId == "G05" then
			Present.spawnG05PushUpMat(visual, runtime.activeComedy)
		end
		Present.sendPacket(visual, {
			kind = "G05PushUpSpawn",
			patternId = "G05",
			emoteNoticeDelaySec = Present.comedyRules.EMOTE_NOTICE_DELAY_SEC,
			emoteDurationSec = Present.comedyRules.EMOTE_DURATION_SEC,
			bossX = visual.bossX,
			bossZ = visual.bossZ,
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.matX or visual.bossX,
			originZ = event.matZ or visual.bossZ,
			faceX = event.faceX or 0,
			faceZ = event.faceZ or -1,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			matScale = event.matScale or 2.0,
			totalReps = event.totalReps or 5,
		}, nil)
	elseif event.kind == "ComedyPushUpRunStarted" then
		Present.sendPacket(visual, {
			kind = "G05PushUpRun",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			targetX = event.matX or visual.bossX,
			targetZ = event.matZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
		}, nil)
	elseif event.kind == "ComedyPushUpRepStarted" then
		Present.sendPacket(visual, {
			kind = "G05PushUpRep",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.matX or visual.bossX,
			originZ = event.matZ or visual.bossZ,
			faceX = event.faceX or 0,
			faceZ = event.faceZ or -1,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			matScale = event.matScale or 2.0,
			repIndex = event.repIndex or 1,
			totalReps = event.totalReps or 5,
			wavePattern = event.wavePattern or "Plus",
			repDurationSec = event.repDurationSec or 1.53,
			laneHalfWidth = event.laneHalfWidth or 5.5,
			laneLength = event.laneLength or 68.0,
			backPlates = event.backPlates or 0,
		}, nil)
	elseif event.kind == "ComedyPushUpShockwave" then
		local current = world
		local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
		if runtime ~= nil then
			Present.applyG05ShockwaveHits(visual, runtime, event)
		end
		Present.sendPacket(visual, {
			kind = "G05PushUpShockwave",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.matX or visual.bossX,
			originZ = event.matZ or visual.bossZ,
			faceX = event.faceX or 0,
			faceZ = event.faceZ or -1,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			matScale = event.matScale or 2.0,
			repIndex = event.repIndex or 1,
			totalReps = event.totalReps or 5,
			wavePattern = event.wavePattern or "Plus",
			laneHalfWidth = event.laneHalfWidth or 5.5,
			laneLength = event.laneLength or 68.0,
		}, nil)
	elseif event.kind == "ComedyPushUpCrushKnockdown" then
		Present.clearG05BackPlates(visual)
		Present.sendPacket(visual, {
			kind = "G05PushUpCrush",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.matX or visual.bossX,
			originZ = event.matZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			matScale = event.matScale or 2.0,
			downDurationSec = event.downDurationSec or 5.0,
		}, nil)
	elseif event.kind == "ComedyPushUpFinisherFlex" then
		Present.clearG05BackPlates(visual)
		Present.sendPacket(visual, {
			kind = "G05PushUpFinisher",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.matX or visual.bossX,
			originZ = event.matZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			matScale = event.matScale or 2.0,
			isPulse = false,
		}, nil)
	elseif event.kind == "ComedyPushUpFinisherPulse" then
		local current = world
		local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
		if runtime ~= nil then
			Present.applyG05FinisherPulseHits(visual, runtime, event)
		end
		Present.sendPacket(visual, {
			kind = "G05PushUpFinisher",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.matX or visual.bossX,
			originZ = event.matZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			matScale = event.matScale or 2.0,
			isPulse = true,
		}, nil)
	elseif event.kind == "ComedyPushUpEnded" then
		Present.clearG05PushUpMat(visual)
		Present.sendPacket(visual, {
			kind = "G05PushUpEnd",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			reason = event.comedyReason or "Ended",
		}, nil)
	elseif event.kind == "ComedyCheatDaySpawned" then
		local current = world
		local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
		if runtime ~= nil and runtime.activeComedy ~= nil and runtime.activeComedy.patternId == "G07" then
			Present.spawnG07Foods(visual, runtime.activeComedy)
		end
		local foodList = {}
		if event.cheatDayFoods ~= nil then
			for _, food in event.cheatDayFoods do
				table.insert(foodList, {
					slotIndex = food.slotIndex,
					foodKind = food.kind,
					x = food.x,
					z = food.z,
				})
			end
		end
		Present.sendPacket(visual, {
			kind = "G07CheatDaySpawn",
			patternId = "G07",
			emoteNoticeDelaySec = Present.comedyRules.EMOTE_NOTICE_DELAY_SEC,
			emoteDurationSec = Present.comedyRules.EMOTE_DURATION_SEC,
			bossX = visual.bossX,
			bossZ = visual.bossZ,
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			foodScale = event.foodScale or Present.comedyRules.CHEAT_DAY_FOOD_SCALE,
			pickupRadius = event.pickupRadius or Present.comedyRules.CHEAT_DAY_PICKUP_RADIUS,
			foods = foodList,
		}, nil)
	elseif event.kind == "ComedyCheatDayPlayerClaimed" then
		Present.removeG07FoodSlot(visual, event.foodSlotIndex)
		Present.healPlayerByRatio(event.targetUserId, event.healRatio)
		Present.sendPacket(visual, {
			kind = "G07CheatDayClaim",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.foodX or visual.bossX,
			originZ = event.foodZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			slotIndex = event.foodSlotIndex or 1,
			foodKind = event.foodKind or "Burger",
			claimedBy = "Player",
			userId = event.targetUserId,
			playerClaimedCount = event.playerClaimedCount or 1,
			bossClaimedCount = event.bossClaimedCount or 0,
			stacks = event.cheatDayBuffStacks or 1,
			healRatio = event.healRatio or 0.25,
		}, nil)
	elseif event.kind == "ComedyCheatDayBossClaimed" then
		Present.removeG07FoodSlot(visual, event.foodSlotIndex)
		Present.sendPacket(visual, {
			kind = "G07CheatDayClaim",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.foodX or visual.bossX,
			originZ = event.foodZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			slotIndex = event.foodSlotIndex or 1,
			foodKind = event.foodKind or "Burger",
			claimedBy = "Boss",
			playerClaimedCount = event.playerClaimedCount or 0,
			bossClaimedCount = event.bossClaimedCount or 1,
		}, nil)
	elseif event.kind == "ComedyCheatDayBellySlamStarted" then
		Present.sendPacket(visual, {
			kind = "G07CheatDayBellySlam",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.bellySlamOriginX or visual.bossX,
			originZ = event.bellySlamOriginZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			radius = event.bellySlamRadius or 24.0,
			isImpact = false,
		}, nil)
	elseif event.kind == "ComedyCheatDayBellySlamImpact" then
		local current = world
		local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
		if runtime ~= nil then
			Present.applyG07BellySlamHits(visual, runtime, event)
		end
		Present.sendPacket(visual, {
			kind = "G07CheatDayBellySlam",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.bellySlamOriginX or visual.bossX,
			originZ = event.bellySlamOriginZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			radius = event.bellySlamRadius or 24.0,
			isImpact = true,
		}, nil)
	elseif event.kind == "ComedyCheatDayTantrumStarted" then
		Present.clearG07Foods(visual)
		Present.sendPacket(visual, {
			kind = "G07CheatDayTantrum",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			isKnockdown = false,
			downDurationSec = 0,
		}, nil)
	elseif event.kind == "ComedyCheatDayTantrumKnockdown" then
		visual.comedyElevationY = 0
		visual.comedyPitchDeg = 0
		Present.sendPacket(visual, {
			kind = "G07CheatDayTantrum",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			isKnockdown = true,
			downDurationSec = event.downDurationSec or 5.0,
		}, nil)
	elseif event.kind == "ComedyCheatDayEnded" then
		Present.clearG07Foods(visual)
		Present.sendPacket(visual, {
			kind = "G07CheatDayEnd",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			reason = event.comedyReason or "Ended",
		}, nil)
	elseif event.kind == "ComedyFlexBattleSpawned" then
		local current = world
		local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
		if runtime ~= nil and runtime.activeComedy ~= nil and runtime.activeComedy.patternId == "G08" then
			Present.spawnG08Podium(visual, runtime.activeComedy)
		end
		Present.sendPacket(visual, {
			kind = "G08FlexBattleSpawn",
			patternId = "G08",
			emoteNoticeDelaySec = Present.comedyRules.EMOTE_NOTICE_DELAY_SEC,
			emoteDurationSec = Present.comedyRules.EMOTE_DURATION_SEC,
			bossX = visual.bossX,
			bossZ = visual.bossZ,
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.podiumX or visual.bossX,
			originZ = event.podiumZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			facingYawRad = event.facingYawRad or 0,
			podiumScale = event.podiumScale or 1.0,
			deckTopY = event.deckTopY or 0.82,
			outerRingRadius = event.outerRingRadius or 22,
			innerRingRadius = event.innerRingRadius or 11,
		}, nil)
	elseif event.kind == "ComedyFlexBattleRoundStarted" then
		Present.sendPacket(visual, {
			kind = "G08FlexBattleRound",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.podiumX or visual.bossX,
			originZ = event.podiumZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			roundIndex = event.roundIndex or 1,
			playerWins = event.playerWins or 0,
			bossWins = event.bossWins or 0,
			phase = "Telegraph",
			telegraphSec = event.telegraphSec or 1.15,
			windowSec = event.windowSec or 0.65,
			outerRingRadius = event.outerRingRadius or 22,
			innerRingRadius = event.innerRingRadius or 11,
		}, nil)
	elseif event.kind == "ComedyFlexBattleWindowOpened" then
		Present.sendPacket(visual, {
			kind = "G08FlexBattleRound",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.podiumX or visual.bossX,
			originZ = event.podiumZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			roundIndex = event.roundIndex or 1,
			playerWins = event.playerWins or 0,
			bossWins = event.bossWins or 0,
			phase = "Window",
			telegraphSec = 0,
			windowSec = event.windowSec or 0.65,
			outerRingRadius = event.outerRingRadius or 22,
			innerRingRadius = event.innerRingRadius or 11,
		}, nil)
	elseif event.kind == "ComedyFlexBattleRoundWonByBoss" then
		Present.sendPacket(visual, {
			kind = "G08FlexBattleHit",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.podiumX or visual.bossX,
			originZ = event.podiumZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			roundIndex = event.roundIndex or 1,
			playerWins = event.playerWins or 0,
			bossWins = event.bossWins or 0,
			outcome = "BossRoundWon",
			userId = nil,
		}, nil)
		Present.sendPacket(visual, {
			kind = "G08FlexBattleShockwave",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.podiumX or visual.bossX,
			originZ = event.podiumZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			roundIndex = event.roundIndex or 1,
			radius = event.shockwaveRadius or 22,
			isChampion = false,
			isImpact = false,
		}, nil)
	elseif event.kind == "ComedyFlexBattleChampionPoseStarted" then
		Present.sendPacket(visual, {
			kind = "G08FlexBattleShockwave",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.podiumX or visual.bossX,
			originZ = event.podiumZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			roundIndex = event.roundIndex or 3,
			radius = event.shockwaveRadius or 26,
			isChampion = true,
			isImpact = false,
		}, nil)
	elseif event.kind == "ComedyFlexBattleShockwaveImpact" then
		local current = world
		local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
		if runtime ~= nil then
			Present.applyG08ShockwaveHits(visual, runtime, event)
		end
		Present.sendPacket(visual, {
			kind = "G08FlexBattleShockwave",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.podiumX or visual.bossX,
			originZ = event.podiumZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			roundIndex = event.roundIndex or 1,
			radius = event.shockwaveRadius or 22,
			isChampion = event.isChampion == true,
			isImpact = true,
		}, nil)
	elseif event.kind == "ComedyFlexBattlePrideCollapseStarted" then
		Present.sendPacket(visual, {
			kind = "G08FlexBattleCollapse",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.podiumX or visual.bossX,
			originZ = event.podiumZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			playerWins = event.playerWins or 2,
			bossWins = event.bossWins or 0,
			isKnockdown = false,
			downDurationSec = 0,
		}, nil)
	elseif event.kind == "ComedyFlexBattleCollapseKnockdown" then
		visual.comedyElevationY = 0
		visual.comedyPitchDeg = 0
		visual.knockdownKeepFallBack = true
		Present.sendPacket(visual, {
			kind = "G08FlexBattleCollapse",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = event.podiumX or visual.bossX,
			originZ = event.podiumZ or visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			playerWins = event.playerWins or 2,
			bossWins = event.bossWins or 0,
			isKnockdown = true,
			downDurationSec = event.downDurationSec or 5.5,
		}, nil)
	elseif event.kind == "ComedyFlexBattleEnded" then
		Present.clearG08Podium(visual)
		Present.sendPacket(visual, {
			kind = "G08FlexBattleEnd",
			resetSeq = event.resetSeq or 0,
			castId = event.castId or 0,
			stageId = 0,
			seq = event.comedyInstanceId or 0,
			originX = visual.bossX,
			originZ = visual.bossZ,
			floorY = readTelegraphSurfaceY(visual.layout.originY),
			reason = event.comedyReason or "Ended",
			playerWins = event.playerWins or 0,
			bossWins = event.bossWins or 0,
		}, nil)
	elseif event.kind == "BossRespawned" or event.kind == "BossReset" then
		visual.bossX = visual.layout.bossSpawn.x
		visual.bossZ = visual.layout.bossSpawn.z
		visual.bossYaw = C.BOSS_SPAWN_YAW
		visual.lastMovedCastSeq = -1
		visual.lastMovedDistInPattern = 0
		visual.snapRenderPending = true
		Present.resetPhase2(visual)
		Present.restoreBossPresentation(visual)
		Present.presentBoss(visual, true)
		Present.rearmBossZone(visual.ownerUserId, now)
		local current = world
		local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
		if runtime ~= nil then
			Present.sendPacket(visual, {
				kind = "Reset",
				resetSeq = runtime.bossResetSeq,
				castId = runtime.bossCastSeq,
				stageId = 0,
				seq = 0,
			}, nil)
		end
	end
end

local function shortestAngle(from: number, to: number): number
	return ((to - from + math.pi) % (math.pi * 2)) - math.pi
end

local function applyBossTint(visual: FloorVisual, tint: string)
	if visual.appliedTint == tint then
		return
	end
	visual.appliedTint = tint
	if not visual.whiteboxBoss then
		return
	end
	local tintColor = C.TINT_COLORS[tint]
	local spec = Present.telegraphVisualRules.resolveBossHighlightSpec("StatusTint")
	local strength = math.min(C.TINT_STRENGTH, 1 - spec.fillTransparency)
	for _, entry in visual.bodyParts do
		entry.part.Color = if tintColor ~= nil then entry.baseColor:Lerp(tintColor, strength) else entry.baseColor
	end
	local model = visual.bossModel
	if model == nil then
		return
	end
	destroyNamedChild(model, "BossStatusTintHighlight")
	if tintColor ~= nil then
		local highlight = Instance.new("Highlight")
		highlight.Name = "BossStatusTintHighlight"
		highlight.FillColor = tintColor
		highlight.FillTransparency = spec.fillTransparency
		highlight.OutlineColor = tintColor
		highlight.OutlineTransparency = spec.outlineTransparency
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Adornee = model
		highlight.Parent = model
	end
end

local function onBossMarker(visual: FloorVisual?, model: Model, event: AnimationContractRules.MarkerEvent)
	local previous = model:GetAttribute("BossMarkerSeq")
	local seq = if type(previous) == "number" then previous + 1 else 1
	model:SetAttribute("BossLastMarker", event.kind)
	model:SetAttribute("BossMarkerParam", event.param)
	model:SetAttribute("BossMarkerSeq", seq)
	if visual == nil then
		return
	end
	local plan = visual.activePlan
	local current = world
	local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
	if plan == nil or runtime == nil or runtime.bossResetSeq ~= visual.planResetSeq then
		return
	end
	local now = Workspace:GetServerTimeNow()
	if event.kind == "HitStart" then
		for _, bp in plan.stages do
			local id = bp.stageId
			local isBasic = bp.stage.patternCode == "BasicAttack"
			local isWindowMelee = C.ACTIVE_WINDOW_PATTERNS[bp.stage.patternCode] == true
			local withinMarkerWindow = isBasic
				or (now >= bp.stage.startServerTime and now >= bp.stage.hitStartServerTime - 0.35)
			if
				isWindowMelee
				and withinMarkerWindow
				and bp.spawnsHazardSpec == nil
				and bp.stage.hitMode == "Instant"
				and not visual.firedStageIds[id]
			then
				visual.spawnedStageIds[id] = true
				Present.aimPlanStage(visual, runtime, bp, now, true)
				if isBasic and bp.hideTelegraph == true and bp.stage.originRef == "BossStart" then
					-- Sync hidden melee hitboxes to the boss's exact position and live facing at the animation HitStart marker.
					bp.stage.originX = visual.bossX
					bp.stage.originZ = visual.bossZ
					bp.stage.dirX = -math.sin(visual.bossYaw)
					bp.stage.dirZ = -math.cos(visual.bossYaw)
				end
				visual.firedStageIds[id] = true
				visual.activeHitWindowStageIds[id] = true
				Present.fireStage(visual, runtime, bp, now)
				break
			end
		end
	elseif event.kind == "HitEnd" then
		for _, bp in plan.stages do
			local id = bp.stageId
			if visual.activeHitWindowStageIds[id] then
				visual.activeHitWindowStageIds[id] = nil
				if not visual.endedStageIds[id] then
					visual.endedStageIds[id] = true
					if bp.hideTelegraph ~= true then
						Present.sendStage(visual, "End", bp.stage, nil)
					end
				end
				break
			end
		end
	end
end

local function isLoopedBossClip(clipName: string): boolean
	for _, suffix in C.BOSS_LOOPED_CLIP_SUFFIXES do
		if string.sub(clipName, -#suffix) == suffix then
			return true
		end
	end
	return false
end

-- Plays the pose clip (optional idle fallback for standing combat phases).
-- Returns (animated, resolvedClipName, fallbackReason) for clip diagnostics and authored-clip gating.
local function playBossClip(
	visual: FloorVisual?,
	model: Model,
	clipName: string,
	targetDurationSec: number?,
	fallbacks: { string }?,
	speed: number?,
	allowIdleFallback: boolean?,
	fadeTimeSec: number?,
	restart: boolean?,
	forceLooped: boolean?
): (boolean, string, string)
	local function play(name: string): boolean
		local ok = AnimationDriver.playClip(model, name, {
			looped = forceLooped == true or name == model:GetAttribute("PreCombatClip") or isLoopedBossClip(name),
			priority = Enum.AnimationPriority.Action,
			fadeTime = fadeTimeSec,
			speed = speed,
			targetDurationSec = targetDurationSec,
			restart = restart,
			markers = C.BOSS_CLIP_MARKERS,
			onMarker = function(event: AnimationContractRules.MarkerEvent)
				onBossMarker(visual, model, event)
			end,
		})
		if ok and speed ~= nil then
			AnimationDriver.setSpeed(model, speed)
		end
		return ok
	end
	if play(clipName) or AnimationDriver.hasClipState(model, clipName) then
		if speed ~= nil then
			AnimationDriver.setSpeed(model, speed)
		end
		return true, clipName, "Exact"
	end
	if fallbacks ~= nil then
		for _, name in fallbacks do
			if name ~= clipName and (play(name) or AnimationDriver.hasClipState(model, name)) then
				if speed ~= nil then
					AnimationDriver.setSpeed(model, speed)
				end
				return true, name, "FallbackList"
			end
		end
	end
	local prefix = model.Name .. "_"
	if string.sub(clipName, 1, #prefix) == prefix then
		local suffix = string.sub(clipName, #model.Name + 1)
		local ashClip = "Boss_AshWyvern" .. suffix
		if ashClip ~= clipName and play(ashClip) then
			return true, ashClip, "AshWyvernPrefix"
		end
	end
	if allowIdleFallback ~= false then
		if clipName ~= "Boss_AshWyvern_Idle" and play("Boss_AshWyvern_Idle") then
			return true, "Boss_AshWyvern_Idle", "IdleFallback"
		end
		if clipName ~= "Boss_Pen_Idle" and play("Boss_Pen_Idle") then
			return true, "Boss_Pen_Idle", "IdleFallback"
		end
	end
	AnimationDriver.stop(model)
	return false, "", "None"
end

-- Measures animated ground contact offsets relative to HumanoidRootPart (invariant to root Y):
-- 1) liveBottomOffset across all body parts (for kneeling stuns),
-- 2) coreBottomOffset across torso parts only (so dangling arms/hands/legs never prop up a lying boss),
-- 3) isTorsoCollapsed when the pelvis has tilted off vertical.
local function measureAnimatedGroundSample(visual: FloorVisual): (number?, number?, boolean)
	local root = visual.bossRoot
	if root == nil or #visual.bodyParts == 0 or visual.bossFootOffset <= 0 then
		return nil, nil, false
	end
	local rootY = root.Position.Y
	local maxSpan = visual.bossFootOffset * 2.5

	local minAllY = math.huge
	for _, entry in visual.bodyParts do
		local part = entry.part
		if part.Parent ~= nil then
			local cf = part.CFrame
			if math.abs(cf.Position.Y - rootY) <= maxSpan then
				local half = part.Size * 0.5
				local extentY = BossPoseRules.computeEllipsoidHalfY(
					cf.RightVector.Y,
					cf.UpVector.Y,
					cf.LookVector.Y,
					half.X,
					half.Y,
					half.Z,
					1
				)
				local partMinY = cf.Position.Y - extentY
				if partMinY < minAllY then
					minAllY = partMinY
				end
			end
		end
	end

	local minCoreY = math.huge
	for _, part in visual.coreBodyParts do
		if part.Parent ~= nil then
			local cf = part.CFrame
			if math.abs(cf.Position.Y - rootY) <= maxSpan then
				local half = part.Size * 0.5
				local extentY = BossPoseRules.computeEllipsoidHalfY(
					cf.RightVector.Y,
					cf.UpVector.Y,
					cf.LookVector.Y,
					half.X,
					half.Y,
					half.Z,
					BossPoseRules.CORE_SURFACE_FILL
				)
				local partMinY = cf.Position.Y - extentY
				if partMinY < minCoreY then
					minCoreY = partMinY
				end
			end
		end
	end

	local pelvis = visual.pelvisPart
	local isCollapsed = if pelvis ~= nil and pelvis.Parent ~= nil
		then BossPoseRules.isTorsoCollapsed(pelvis.CFrame.UpVector.Y)
		else false

	if #visual.coreBodyParts == 0 and visual.bossModel ~= nil then
		local rigDesc = visual.bossModel:FindFirstChildOfClass("HumanoidRigDescription")
		if rigDesc ~= nil then
			local minLiveY = math.huge
			local minCoreYBone = math.huge
			local fullBodyBoneNames = {
				"Root",
				"Chest",
				"HeadBase",
				"LeftShoulder",
				"RightShoulder",
				"LeftElbow",
				"RightElbow",
				"LeftHand",
				"RightHand",
				"LeftKnee",
				"RightKnee",
				"LeftAnkle",
				"RightAnkle",
			}
			local hips: Bone? = nil
			for _, boneName in fullBodyBoneNames do
				local ok, bone = pcall(function()
					return (rigDesc :: any)[boneName]
				end)
				if ok and typeof(bone) == "Instance" and bone:IsA("Bone") then
					if boneName == "Root" then
						hips = bone
					end
					local boneY = bone.TransformedWorldCFrame.Position.Y
					if boneY == boneY and boneY > -math.huge and boneY < minLiveY then
						minLiveY = boneY
					end
					if
						(boneName == "Root" or boneName == "Chest")
						and boneY == boneY
						and boneY > -math.huge
						and boneY < minCoreYBone
					then
						minCoreYBone = boneY
					end
				end
			end
			for _, bone in visual.bossFootBones do
				if bone.Parent ~= nil then
					local boneY = bone.TransformedWorldCFrame.Position.Y
					if boneY == boneY and boneY > -math.huge and boneY < minLiveY then
						minLiveY = boneY
					end
				end
			end
			if hips ~= nil then
				isCollapsed = BossPoseRules.isTorsoCollapsed(hips.TransformedWorldCFrame.UpVector.Y)
			end
			local liveBottomOffset = if minLiveY < math.huge
				then (rootY - minLiveY) + visual.bossBoneSolePadding
				else nil
			local coreBottomOffset = if minCoreYBone < math.huge then rootY - minCoreYBone else nil
			return liveBottomOffset, coreBottomOffset, isCollapsed
		end
	end

	local liveBottomOffset = if minAllY < math.huge then rootY - minAllY else nil
	local coreBottomOffset = if minCoreY < math.huge then rootY - minCoreY else nil
	return liveBottomOffset, coreBottomOffset, isCollapsed
end

-- Checks whether the active animation itself tilts the Root/Hips bone relative to HumanoidRootPart
-- (invariant to root pitch/roll applied by renderBossTransform so knockdown pose gating never oscillates).
local function isAnimationTorsoCollapsed(visual: FloorVisual): boolean
	local root = visual.bossRoot
	local model = visual.bossModel
	if root == nil or root.Parent == nil or model == nil then
		return false
	end
	local rigDesc = model:FindFirstChildOfClass("HumanoidRigDescription")
	if rigDesc == nil then
		return false
	end
	local ok, hips = pcall(function()
		return (rigDesc :: any).Root
	end)
	if not ok or typeof(hips) ~= "Instance" or not hips:IsA("Bone") then
		return false
	end
	local localUp = root.CFrame:VectorToObjectSpace(hips.TransformedWorldCFrame.UpVector)
	return BossPoseRules.isTorsoCollapsed(localUp.Y)
end

-- Root height above the floor that keeps every sampled bone clear in the target face-down pose.
-- Bones are read in root space, so the result does not depend on how far the fall has progressed.
function Present.measureKnockdownLying(visual: FloorVisual, pitchDeg: number, rollDeg: number, dt: number): number
	local base = visual.bossLyingHalfHeight
	local needed = base
	local root = visual.bossRoot
	local model = visual.bossModel
	local rigDesc = if model ~= nil then model:FindFirstChildOfClass("HumanoidRigDescription") else nil
	if root ~= nil and rigDesc ~= nil then
		local tilt = CFrame.Angles(-math.rad(pitchDeg), 0, math.rad(rollDeg))
		for boneName, share in C.KNOCKDOWN_BONE_CLEARANCE do
			local ok, bone = pcall(function()
				return (rigDesc :: any)[boneName]
			end)
			if ok and typeof(bone) == "Instance" and bone:IsA("Bone") then
				local localPos = root.CFrame:PointToObjectSpace(bone.TransformedWorldCFrame.Position)
				local clearance = base * share - tilt:VectorToWorldSpace(localPos).Y
				if clearance == clearance and clearance < math.huge and clearance > needed then
					needed = clearance
				end
			end
		end
	end
	-- Rise at once to avoid clipping, settle slowly so paddling limbs do not bob the whole body.
	local previous = visual.knockdownLying
	if previous ~= nil and needed < previous then
		needed = math.max(needed, previous - C.KNOCKDOWN_LIFT_SETTLE_RATE * math.max(0, dt))
	end
	visual.knockdownLying = needed
	return needed
end

-- Depth of the lowest animated bone under the root during a Dead fall-back.
-- nil when the skinned rig has no readable bones, so the caller does not plunge on frame 0.
function Present.measureBossDeadLowestBoneDepth(visual: FloorVisual): number?
	local model = visual.bossModel
	local root = visual.bossRoot
	if model == nil or root == nil then
		return nil
	end
	local rigDesc = model:FindFirstChildOfClass("HumanoidRigDescription")
	if rigDesc == nil then
		return nil
	end
	local rootY = root.Position.Y
	if rootY ~= rootY or rootY <= -math.huge or rootY >= math.huge then
		return nil
	end
	local minBoneY = math.huge
	local function consider(bone: any)
		if typeof(bone) == "Instance" and bone:IsA("Bone") then
			local boneY = bone.TransformedWorldCFrame.Position.Y
			if boneY == boneY and boneY > -math.huge and boneY < minBoneY then
				minBoneY = boneY
			end
		end
	end
	for _, boneName in { "Root", "Chest", "HeadBase", "LeftShoulder", "RightShoulder", "LeftAnkle", "RightAnkle" } do
		local ok, bone = pcall(function()
			return (rigDesc :: any)[boneName]
		end)
		if ok then
			consider(bone)
		end
	end
	for _, bone in visual.bossFootBones do
		if bone.Parent ~= nil then
			consider(bone)
		end
	end
	if minBoneY >= math.huge then
		return nil
	end
	return rootY - minBoneY
end

-- Writes visual.render onto the boss Instances. Rigged bosses only move the anchored HumanoidRootPart so PivotTo
-- never stomps animated limb poses.
local function applyBossRenderTransform(visual: FloorVisual)
	local model = visual.bossModel
	if model == nil or visual.bossRoot == nil then
		return
	end
	local render = visual.render
	local targetCf = CFrame.new(render.x, render.y, render.z)
		* CFrame.Angles(0, render.yaw, 0)
		* CFrame.Angles(-math.rad(render.pitchDeg), 0, math.rad(render.rollDeg))
	if visual.riggedBoss then
		local currentCf = visual.bossRoot.CFrame
		local posDelta = (currentCf.Position - targetCf.Position).Magnitude
		local lookDelta = (currentCf.LookVector - targetCf.LookVector).Magnitude
		local upDelta = (currentCf.UpVector - targetCf.UpVector).Magnitude
		if posDelta > 0.001 or lookDelta > 0.0005 or upDelta > 0.0005 then
			visual.bossRoot.CFrame = targetCf
		end
	else
		model:PivotTo(targetCf)
	end
end

function Present.gymCutsceneRules(): any
	local cached = (Present :: any).gymRulesCached
	if cached == nil then
		cached = require(ReplicatedStorage.Shared.Rules.BossCutsceneRules);
		(Present :: any).gymRulesCached = cached
	end
	return cached
end

function Present.prepareGymProp(prop: Model, anchored: boolean)
	if prop.PrimaryPart == nil then
		local primary = prop:FindFirstChildWhichIsA("BasePart", true)
		if primary ~= nil then
			prop.PrimaryPart = primary
		end
	end
	for _, descendant in prop:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			descendant.Massless = true
			descendant.Anchored = anchored
		end
	end
end

function Present.buildWhiteboxDumbbell(): Model
	local model = Instance.new("Model")
	model.Name = "Prop_GymDumbbell"
	local iron = Color3.fromRGB(36, 38, 44)
	local gold = Color3.fromRGB(244, 180, 42)
	local handle =
		makePart("Handle", Vector3.new(2.6, 0.36, 0.36), CFrame.new(), iron, model, false, Enum.Material.Metal)
	handle.Shape = Enum.PartType.Cylinder
	makePart("HeadL", Vector3.new(0.85, 1.35, 1.35), CFrame.new(-1.3, 0, 0), gold, model, false, Enum.Material.Metal)
	makePart("HeadR", Vector3.new(0.85, 1.35, 1.35), CFrame.new(1.3, 0, 0), gold, model, false, Enum.Material.Metal)
	model.PrimaryPart = handle
	Present.prepareGymProp(model, true)
	return model
end

function Present.acquireGymProp(): Model
	local prefabName = "Prop_GymDumbbell"
	local cloned = PrefabRegistry.clone(prefabName)
	if cloned ~= nil then
		cloned.Name = prefabName
		Present.prepareGymProp(cloned, true)
		return cloned
	end
	return Present.buildWhiteboxDumbbell()
end

function Present.resolveRigAnchor(rigDesc: Instance, propNames: { string }): Attachment?
	for _, propName in propNames do
		local ok, value = pcall(function()
			return (rigDesc :: any)[propName]
		end)
		if ok and typeof(value) == "Instance" and (value:IsA("Bone") or value:IsA("Attachment")) then
			return value :: Attachment
		end
	end
	return nil
end

function Present.findHandBone(model: Model, side: string): Bone?
	local token = if side == "Right" then "righthand" else "lefthand"
	local alt = if side == "Right" then "hand_r" else "hand_l"
	local function isPrimary(lower: string): boolean
		if string.sub(lower, -#token) ~= token then
			return false
		end
		if #lower == #token then
			return true
		end
		local mark = string.sub(lower, -#token - 1, -#token - 1)
		return mark == ":" or mark == "_" or mark == "."
	end
	local primary: Bone? = nil
	local loose: Bone? = nil
	local altBone: Bone? = nil
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("Bone") then
			local lower = string.lower(descendant.Name)
			if primary == nil and isPrimary(lower) then
				primary = descendant
			elseif loose == nil and string.find(lower, token, 1, true) ~= nil then
				loose = descendant
			elseif altBone == nil and string.find(lower, alt, 1, true) ~= nil then
				altBone = descendant
			end
		end
	end
	return primary or loose or altBone
end

function Present.findHandPartMount(model: Model, side: string): Attachment?
	local names = if side == "Right" then { "RightHand", "Right Arm" } else { "LeftHand", "Left Arm" }
	local part: BasePart? = nil
	for _, name in names do
		local found = model:FindFirstChild(name, true)
		if found ~= nil and found:IsA("BasePart") then
			part = found
			break
		end
	end
	if part == nil then
		return nil
	end
	local existing = part:FindFirstChild("GymHandMount")
	if existing ~= nil and existing:IsA("Attachment") then
		return existing
	end
	local gripName = if side == "Right" then "RightGripAttachment" else "LeftGripAttachment"
	local grip = part:FindFirstChild(gripName)
	local mount = Instance.new("Attachment")
	mount.Name = "GymHandMount"
	mount.CFrame = if grip ~= nil and grip:IsA("Attachment") then grip.CFrame else CFrame.new(0, -0.35, 0)
	mount.Parent = part
	return mount
end

function Present.findGymHandAnchors(model: Model): { Attachment }
	local anchors: { Attachment } = {}
	local rigDesc = model:FindFirstChildOfClass("HumanoidRigDescription")
	for _, side in { "Right", "Left" } do
		local rigNames = if side == "Right"
			then { "RightHand", "RightWrist", "RightElbow" }
			else { "LeftHand", "LeftWrist", "LeftElbow" }
		local anchor: Attachment? = nil
		if rigDesc ~= nil then
			anchor = Present.resolveRigAnchor(rigDesc, rigNames)
		end
		if anchor == nil then
			local bone = Present.findHandBone(model, side)
			if bone ~= nil then
				anchor = bone :: Attachment
			end
		end
		if anchor == nil then
			anchor = Present.findHandPartMount(model, side)
		end
		if anchor ~= nil then
			table.insert(anchors, anchor)
		end
	end
	return anchors
end

function Present.gymPropHandle(prop: Model): BasePart?
	local primary = prop.PrimaryPart
	if primary ~= nil then
		return primary
	end
	local named = prop:FindFirstChild("Handle", true)
	if named ~= nil and named:IsA("BasePart") then
		prop.PrimaryPart = named
		return named
	end
	local anyPart = prop:FindFirstChildWhichIsA("BasePart", true)
	if anyPart ~= nil then
		prop.PrimaryPart = anyPart
		return anyPart
	end
	return nil
end

function Present.prepareDumbbellHandle(prop: Model): BasePart?
	local handle = Present.gymPropHandle(prop)
	if handle == nil then
		return nil
	end
	for _, descendant in prop:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			descendant.Massless = true
			if descendant ~= handle then
				local existing = descendant:FindFirstChild("GymPartWeld")
				if existing == nil or not existing:IsA("WeldConstraint") then
					local weld = Instance.new("WeldConstraint")
					weld.Name = "GymPartWeld"
					weld.Part0 = handle
					weld.Part1 = descendant
					weld.Parent = descendant
				end
			end
		end
	end
	local staleWeld = handle:FindFirstChild("GymPropWeld")
	if staleWeld ~= nil then
		staleWeld:Destroy()
	end
	local staleRigid = handle:FindFirstChild("GymPropRigid")
	if staleRigid ~= nil then
		staleRigid:Destroy()
	end
	return handle
end

function Present.releaseDumbbellParts(prop: Model)
	Present.prepareGymProp(prop, true)
	for _, descendant in prop:GetDescendants() do
		if descendant:IsA("WeldConstraint") or descendant:IsA("RigidConstraint") then
			local pullsOutside = false
			if descendant:IsA("WeldConstraint") then
				local part0 = descendant.Part0
				local part1 = descendant.Part1
				pullsOutside = (part0 ~= nil and not part0:IsDescendantOf(prop))
					or (part1 ~= nil and not part1:IsDescendantOf(prop))
			else
				local attachment0 = descendant.Attachment0
				local attachment1 = descendant.Attachment1
				pullsOutside = (attachment0 ~= nil and not attachment0:IsDescendantOf(prop))
					or (attachment1 ~= nil and not attachment1:IsDescendantOf(prop))
			end
			if pullsOutside or descendant.Name == "GymPropWeld" or descendant.Name == "GymPropRigid" then
				descendant:Destroy()
			end
		end
	end
end

function Present.ensureGymPropGrip(handle: BasePart): Attachment
	local grip = handle:FindFirstChild("GymPropGrip")
	if grip ~= nil and grip:IsA("Attachment") then
		return grip
	end
	if grip ~= nil then
		grip:Destroy()
	end
	local created = Instance.new("Attachment")
	created.Name = "GymPropGrip"
	created.CFrame = CFrame.identity
	created.Parent = handle
	return created
end

function Present.scaleGymDumbbell(prop: Model, visual: FloorVisual)
	if prop:GetAttribute("GymScaled") == true then
		return
	end
	Present.gymPropHandle(prop)
	local targetWidth = 7.26 * (if visual.bossModel then visual.bossModel:GetAttribute("BossScale") or 1 else 1)
	local currentWidth = 2.4
	local ok, extents = pcall(function()
		return prop:GetExtentsSize()
	end)
	if ok and typeof(extents) == "Vector3" then
		local span = math.max(extents.X, extents.Y, extents.Z)
		if span > 0.2 then
			currentWidth = span
		end
	end
	local factor = targetWidth / currentWidth
	prop:ScaleTo(prop:GetScale() * factor)
	prop:SetAttribute("GymScaled", true)
end

function Present.tagAnchoredDumbbell(prop: Model, side: string)
	Present.gymPropHandle(prop)
	Present.releaseDumbbellParts(prop)
	prop.Name = if side == "Left" then "Prop_GymDumbbell_Left" else "Prop_GymDumbbell_Right"
	prop:SetAttribute("GymHandSide", if side == "Left" then "Left" else "Right")
	prop:SetAttribute("GymPropVisible", true)
end

function Present.mountDumbbellToAnchor(prop: Model, boss: Model, anchor: Attachment, side: string)
	Present.tagAnchoredDumbbell(prop, side)
	prop.Parent = boss
	local worldCf = if anchor:IsA("Bone") then anchor.TransformedWorldCFrame else anchor.WorldCFrame
	prop:PivotTo(worldCf * CFrame.new(0, -0.35, 0))
end

function Present.mountDumbbellToRoot(prop: Model, boss: Model, root: BasePart, side: string)
	Present.tagAnchoredDumbbell(prop, side)
	prop.Parent = boss
	local mirror = if side == "Left" then -2.2 else 2.2
	prop:PivotTo(root.CFrame * CFrame.new(mirror, 0.5, -1.6))
end

function Present.clearGymProps(visual: FloorVisual)
	for _, prop in visual.gymProps do
		prop:Destroy()
	end
	table.clear(visual.gymProps)
	visual.gymRoutine = nil
end

function Present.setBossGymPropVisible(visual: FloorVisual, visible: boolean)
	if not visible then
		for _, prop in visual.gymProps do
			prop:SetAttribute("GymPropVisible", false)
			prop.Parent = nil
		end
		return
	end
	Present.placeBossGymProp(visual)
end

function Present.acquireNamedGymProp(propType: string): Model
	local prefabs = game:GetService("ServerStorage"):FindFirstChild("Prefabs")
	local gymProps = if prefabs ~= nil then prefabs:FindFirstChild("GymProps") else nil
	local template = if gymProps ~= nil then gymProps:FindFirstChild(propType) else nil
	if template ~= nil and template:IsA("Model") then
		local copy = template:Clone()
		for _, descendant in copy:GetDescendants() do
			if descendant:IsA("LuaSourceContainer") then
				descendant:Destroy()
			elseif descendant:IsA("BasePart") then
				descendant.Anchored = true
				descendant.CanCollide = false
				descendant.CanQuery = false
				descendant.CanTouch = false
			end
		end
		return copy
	end
	return Present.acquireGymProp()
end

function Present.placeBossGymProp(visual: FloorVisual)
	local boss = visual.bossModel
	if boss == nil or #visual.gymProps == 0 then
		return
	end
	local routine = visual.gymRoutine
	if routine == "Barbell" or routine == "Kettlebell" then
		local prop = visual.gymProps[1]
		if prop ~= nil then
			if prop:GetAttribute("GymScaled") ~= true then
				local _, size = boss:GetBoundingBox()
				local rawScale = size.Y / 12
				local bossScale = if routine == "Barbell"
					then math.clamp(rawScale * 1.0, 0.75, 2.4)
					else math.clamp(rawScale * 0.58, 0.50, 1.30)
				pcall(function()
					prop:ScaleTo(prop:GetScale() * bossScale)
				end)
				prop:SetAttribute("GymScaled", true)
			end
			Present.releaseDumbbellParts(prop)
			prop.Name = "Prop_Gym" .. routine
			prop:SetAttribute("GymHandSide", if routine == "Barbell" then "BothBarbell" else "BothKettlebell")
			prop:SetAttribute("GymPropVisible", true)
			prop.Parent = boss
			if visual.bossRoot ~= nil then
				prop:PivotTo(visual.bossRoot.CFrame * CFrame.new(0, 0.5, -2.0))
			end
		end
		return
	end
	local anchors = Present.findGymHandAnchors(boss)
	for index, prop in visual.gymProps do
		local side = if index == 2 then "Left" else "Right"
		Present.scaleGymDumbbell(prop, visual)
		local anchor = anchors[index]
		if anchor ~= nil then
			Present.mountDumbbellToAnchor(prop, boss, anchor, side)
		elseif visual.bossRoot ~= nil then
			Present.mountDumbbellToRoot(prop, boss, visual.bossRoot, side)
		end
	end
end

function Present.showBossGymProp(visual: FloorVisual, routine: string)
	if visual.gymRoutine ~= routine then
		Present.clearGymProps(visual)
	end
	if #visual.gymProps == 0 then
		visual.gymRoutine = routine
		if routine == "Barbell" or routine == "Kettlebell" then
			table.insert(visual.gymProps, Present.acquireNamedGymProp(routine))
		else
			for _ = 1, 2 do
				table.insert(visual.gymProps, Present.acquireGymProp())
			end
		end
	end
	for _, prop in visual.gymProps do
		if prop.Parent == nil then
			Present.placeBossGymProp(visual)
			return
		end
	end
end

Present.gymRandom = Random.new()
Present.lastGymClip = {} :: { [string]: string }
function Present.gymVariant(visual: FloorVisual, situation: string, seq: number, fallback: string): string
	local model = visual.bossModel
	if not model then
		return fallback
	end
	if model:GetAttribute(situation .. "Seq") ~= seq then
		local row = Present.gymCutsceneRules().select(
			TableData.rows("BossCutsceneDataSheet"),
			TableData.rows("BossAnimationDataSheet"),
			situation,
			Present.gymRandom:NextNumber(),
			model:GetAttribute(situation .. "Clip") or Present.lastGymClip[situation]
		)
		if row then
			Present.lastGymClip[situation] = row.AnimClip
		end
		model:SetAttribute(situation .. "Seq", seq)
		model:SetAttribute(situation .. "Clip", if row then row.AnimClip else fallback)
		model:SetAttribute(situation .. "Sfx", if row then row.SfxCue else nil)
		model:SetAttribute(situation .. "Prop", if row then row.PropType else "DualDumbbell")
	end
	if situation ~= "BossDefeat" then
		if model:GetAttribute(situation .. "Prop") == "DualDumbbell" then
			Present.showBossGymProp(visual, "DumbbellCurl")
		else
			Present.setBossGymPropVisible(visual, false)
		end
	end
	return model:GetAttribute(situation .. "Clip")
end

function Present.resolveGymBossClip(
	visual: FloorVisual,
	runtime: DungeonRuntimeDomain.FloorRuntimeState,
	poseClip: string
): (string, { string }?)
	local rules = Present.gymCutsceneRules()
	local boss = runtime.boss
	local preCombat = boss.hp > 0 and boss.phase == "Idle" and runtime.session.bossEncounterActive ~= true
	local now = os.clock()
	local freezeUntil = runtime.bossIntroFreezeUntil
	local hasBossZonePlayer = countPresent(runtime.session.bossZonePlayers) > 0
	local exercise = rules.resolveBossIntroExercise(runtime.floor)
	local model = visual.bossModel
	if model ~= nil then
		model:SetAttribute("BossIntroFraming", exercise.framingMode)
		model:SetAttribute("BossIntroProp", exercise.propType)
		model:SetAttribute("BossIntroExercise", exercise.exerciseId)
	end
	local function applyExerciseProp()
		if exercise.propType == "DualDumbbell" then
			Present.showBossGymProp(visual, "DumbbellCurl")
		elseif exercise.propType == "Barbell" or exercise.propType == "Kettlebell" then
			Present.showBossGymProp(visual, exercise.propType)
		else
			Present.setBossGymPropVisible(visual, false)
		end
	end
	if
		boss.hp > 0
		and boss.phase == "Idle"
		and type(freezeUntil) == "number"
		and (freezeUntil :: number) == freezeUntil
		and now < (freezeUntil :: number)
	then
		-- Keep the floor's workout prop mounted throughout the boss encounter intro cutscene.
		visual.gymPropHideAt = freezeUntil :: number
		applyExerciseProp()
		return exercise.clipName, { rules.resolveCutsceneClipName("Intro"), "Boss_AshWyvern_Idle" }
	end
	visual.gymPropHideAt = nil
	if preCombat and not hasBossZonePlayer then
		applyExerciseProp()
		return exercise.clipName, { "Boss_AshWyvern_Idle" }
	end
	if hasBossZonePlayer or runtime.session.bossEncounterActive == true or boss.phase == "Dead" then
		Present.setBossGymPropVisible(visual, false)
	end
	if boss.phase == "Dead" then
		-- Never fall back to standing Idle once the boss is dead.
		return Present.gymVariant(visual, "BossDefeat", runtime.bossResetSeq, rules.resolveCutsceneClipName("Defeat")),
			{ poseClip, "Boss_AshWyvern_Death" }
	end
	return poseClip, nil
end

-- Steps the boss' upright logical transform (turn + MHW lunge, 10Hz domain tick), layers the phase pose on top and
-- stores the result in visual.target*. The smoothed 60Hz render happens in renderBossTransform.
local function updateBossTargets(visual: FloorVisual, dt: number)
	local current = world
	local model = visual.bossModel
	if current == nil or model == nil or visual.bossRoot == nil then
		return
	end
	local runtime = current.floors[visual.ownerUserId]
	if runtime == nil then
		return
	end
	local boss = runtime.boss
	local floorCfg = if dungeonData ~= nil then dungeonData.floorsByNumber[runtime.floor] else nil
	local bossMonsterId: number? = if runtime.isTutorial == true
		then Present.tutorialRules.BOSS_MONSTER_ID
		elseif floorCfg ~= nil then floorCfg.bossMonsterId
		else nil
	local turnLocked = visual.turnLockedUntil ~= nil and os.clock() < visual.turnLockedUntil
	if not turnLocked then
		visual.turnLockedUntil = nil
	end

	local activeComedy = runtime.activeComedy
	-- Turn toward the target unless the pattern locked facing, recovery inertia holds, comedy owns facing, or the boss is incapacitated.
	if
		activeComedy == nil
		and not boss.facingLocked
		and not turnLocked
		and C.PHASES_THAT_CANNOT_TURN[boss.phase] ~= true
		and runtime.session.bossEncounterActive
		and runtime.bossTargetUserId ~= nil
	then
		local aim = Present.targetPosition(runtime.bossTargetUserId)
		if aim ~= nil then
			local dx = aim.X - visual.bossX
			local dz = aim.Z - visual.bossZ
			if dx * dx + dz * dz >= 0.25 * 0.25 then
				local desiredYaw = math.atan2(-dx, -dz)
				local turnMult = if boss.phase == "Telegraph"
						and boss.activePattern ~= nil
						and boss.activePattern.patternCategory == "Charge"
					then 2.6
					else 1.0
				local alpha = math.clamp(dt * BossCombatFSM.resolveTurnRate(bossMonsterId) * turnMult, 0, 1)
				visual.bossYaw += shortestAngle(visual.bossYaw, desiredYaw) * alpha
			end
		end
	end

	-- Approach chase locomotion toward MainTarget (per-boss approach speed 24..34 studs/s + Wolf lateral flank).
	-- Stop distance (12) sits slightly inside APPROACH_EXIT_DIST (13) so Walk never flickers to Idle right before exit.
	-- Pivot toward the target before stepping forward so bosses never slide backwards while turning.
	local approachMoved = false
	local approachSpeedRatio = 1
	local comedyMoved = false
	local comedyForceLooped = false
	if activeComedy ~= nil and boss.phase == "Idle" and runtime.session.bossEncounterActive and dt > 0 then
		if activeComedy.patternId == "G02" then
			local mirror = activeComedy :: any
			if mirror.subPhase == "Spotted" then
				local dx = mirror.mirrorX - visual.bossX
				local dz = mirror.mirrorZ - visual.bossZ
				if dx * dx + dz * dz > 1e-4 then
					local desiredYaw = math.atan2(-dx, -dz)
					local alpha = math.clamp(dt * BossCombatFSM.resolveTurnRate(bossMonsterId) * 2.2, 0, 1)
					visual.bossYaw += shortestAngle(visual.bossYaw, desiredYaw) * alpha
				end
			elseif mirror.subPhase == "RunningToMirror" then
				local dx = mirror.standX - visual.bossX
				local dz = mirror.standZ - visual.bossZ
				local distToStand = math.sqrt(dx * dx + dz * dz)
				if distToStand > 0.5 then
					local nx = dx / distToStand
					local nz = dz / distToStand
					local desiredYaw = math.atan2(-nx, -nz)
					local alpha = math.clamp(dt * BossCombatFSM.resolveTurnRate(bossMonsterId) * 2.5, 0, 1)
					visual.bossYaw += shortestAngle(visual.bossYaw, desiredYaw) * alpha
					local approachCfg = Present.habitRules.getApproachConfig(bossMonsterId or 113)
					local runSpeed = math.max(28, approachCfg.approachSpeed * 1.15)
					local step = math.min(runSpeed * dt, distToStand)
					if step > 1e-4 then
						local layout = visual.layout
						visual.bossX, visual.bossZ = BossPoseRules.computeArenaClampedLunge(
							visual.bossX,
							visual.bossZ,
							nx,
							nz,
							step,
							layout.bossArenaCenter.x,
							layout.bossArenaCenter.z,
							layout.bossArenaRadius
						)
						comedyMoved = true
					end
				end
			elseif mirror.subPhase == "Flexing" or mirror.subPhase == "ShockFreeze" then
				local desiredYaw = math.atan2(-mirror.bossFaceX, -mirror.bossFaceZ)
				local alpha = math.clamp(dt * BossCombatFSM.resolveTurnRate(bossMonsterId) * 3.0, 0, 1)
				visual.bossYaw += shortestAngle(visual.bossYaw, desiredYaw) * alpha
			end
		elseif activeComedy.patternId == "G03" then
			local squat = activeComedy :: any
			if squat.subPhase == "BarbellDrop" then
				local dx = squat.barbellX - visual.bossX
				local dz = squat.barbellZ - visual.bossZ
				if dx * dx + dz * dz > 1e-4 then
					local desiredYaw = math.atan2(-dx, -dz)
					local alpha = math.clamp(dt * BossCombatFSM.resolveTurnRate(bossMonsterId) * 2.2, 0, 1)
					visual.bossYaw += shortestAngle(visual.bossYaw, desiredYaw) * alpha
				end
			elseif squat.subPhase == "RunningToBarbell" then
				local dx = squat.standX - visual.bossX
				local dz = squat.standZ - visual.bossZ
				local distToStand = math.sqrt(dx * dx + dz * dz)
				if distToStand > 0.5 then
					local nx = dx / distToStand
					local nz = dz / distToStand
					local desiredYaw = math.atan2(-nx, -nz)
					local alpha = math.clamp(dt * BossCombatFSM.resolveTurnRate(bossMonsterId) * 2.5, 0, 1)
					visual.bossYaw += shortestAngle(visual.bossYaw, desiredYaw) * alpha
					local approachCfg = Present.habitRules.getApproachConfig(bossMonsterId or 113)
					local runSpeed = math.max(28, approachCfg.approachSpeed * 1.15)
					local step = math.min(runSpeed * dt, distToStand)
					if step > 1e-4 then
						local layout = visual.layout
						visual.bossX, visual.bossZ = BossPoseRules.computeArenaClampedLunge(
							visual.bossX,
							visual.bossZ,
							nx,
							nz,
							step,
							layout.bossArenaCenter.x,
							layout.bossArenaCenter.z,
							layout.bossArenaRadius
						)
						comedyMoved = true
					end
				end
			elseif squat.subPhase == "Squatting" or squat.subPhase == "ToppleFall" or squat.subPhase == "Exhausted" then
				local desiredYaw = math.atan2(-squat.bossFaceX, -squat.bossFaceZ)
				local alpha = math.clamp(dt * BossCombatFSM.resolveTurnRate(bossMonsterId) * 3.0, 0, 1)
				visual.bossYaw += shortestAngle(visual.bossYaw, desiredYaw) * alpha
			end
		elseif activeComedy.patternId == "G01" then
			local protein = activeComedy :: any
			if protein.subPhase == "Spotted" then
				local dx = protein.shakerX - visual.bossX
				local dz = protein.shakerZ - visual.bossZ
				if dx * dx + dz * dz > 1e-4 then
					local desiredYaw = math.atan2(-dx, -dz)
					local alpha = math.clamp(dt * BossCombatFSM.resolveTurnRate(bossMonsterId) * 2.4, 0, 1)
					visual.bossYaw += shortestAngle(visual.bossYaw, desiredYaw) * alpha
				end
				-- Subtle double bounce on the dropped shaker during the ~1s discovery telegraph.
				if visual.g01ShakerModel ~= nil and visual.g01ShakerHeld ~= true then
					local scale = visual.g01ShakerScale or protein.shakerScale or 1.0
					local floorY = EnvironmentRules.resolveTelegraphSurfaceY(visual.layout.originY, nil)
					local restY = Present.comedyRules.computeShakerRestY(floorY, scale)
					local t = protein.subPhaseElapsed or 0
					local bounceY = 0
					if t >= 0 and t < 0.42 then
						bounceY = math.sin((t / 0.42) * math.pi) * (2.6 * scale)
					elseif t >= 0.46 and t < 0.86 then
						bounceY = math.sin(((t - 0.46) / 0.40) * math.pi) * (1.7 * scale)
					end
					visual.g01ShakerModel:PivotTo(CFrame.new(protein.shakerX, restY + bounceY, protein.shakerZ))
				end
			elseif protein.subPhase == "RunningToShaker" then
				local dx = protein.standX - visual.bossX
				local dz = protein.standZ - visual.bossZ
				local distToStand = math.sqrt(dx * dx + dz * dz)
				if distToStand > 0.5 then
					local nx = dx / distToStand
					local nz = dz / distToStand
					local desiredYaw = math.atan2(-nx, -nz)
					local alpha = math.clamp(dt * BossCombatFSM.resolveTurnRate(bossMonsterId) * 2.6, 0, 1)
					visual.bossYaw += shortestAngle(visual.bossYaw, desiredYaw) * alpha
					local approachCfg = Present.habitRules.getApproachConfig(bossMonsterId or 113)
					local runSpeed = math.max(30, approachCfg.approachSpeed * 1.25)
					local step = math.min(runSpeed * dt, distToStand)
					if step > 1e-4 then
						local layout = visual.layout
						visual.bossX, visual.bossZ = BossPoseRules.computeArenaClampedLunge(
							visual.bossX,
							visual.bossZ,
							nx,
							nz,
							step,
							layout.bossArenaCenter.x,
							layout.bossArenaCenter.z,
							layout.bossArenaRadius
						)
						comedyMoved = true
					end
				end
			elseif
				protein.subPhase == "Drinking"
				or protein.subPhase == "SpitTake"
				or protein.subPhase == "TossAndFlex"
			then
				local desiredYaw = math.atan2(-protein.bossFaceX, -protein.bossFaceZ)
				local alpha = math.clamp(dt * BossCombatFSM.resolveTurnRate(bossMonsterId) * 3.0, 0, 1)
				visual.bossYaw += shortestAngle(visual.bossYaw, desiredYaw) * alpha
			end
		elseif activeComedy.patternId == "G04" then
			local kb = activeComedy :: any
			if kb.subPhase == "KettlebellDrop" then
				local dx = kb.kettlebellX - visual.bossX
				local dz = kb.kettlebellZ - visual.bossZ
				if dx * dx + dz * dz > 1e-4 then
					local desiredYaw = math.atan2(-dx, -dz)
					local alpha = math.clamp(dt * BossCombatFSM.resolveTurnRate(bossMonsterId) * 2.4, 0, 1)
					visual.bossYaw += shortestAngle(visual.bossYaw, desiredYaw) * alpha
				end
			elseif kb.subPhase == "RunningToKettlebell" then
				local dx = kb.standX - visual.bossX
				local dz = kb.standZ - visual.bossZ
				local distToStand = math.sqrt(dx * dx + dz * dz)
				if distToStand > 0.5 then
					local nx = dx / distToStand
					local nz = dz / distToStand
					local desiredYaw = math.atan2(-nx, -nz)
					local alpha = math.clamp(dt * BossCombatFSM.resolveTurnRate(bossMonsterId) * 2.6, 0, 1)
					visual.bossYaw += shortestAngle(visual.bossYaw, desiredYaw) * alpha
					local approachCfg = Present.habitRules.getApproachConfig(bossMonsterId or 113)
					local runSpeed = math.max(28, approachCfg.approachSpeed * 1.20)
					local step = math.min(runSpeed * dt, distToStand)
					if step > 1e-4 then
						local layout = visual.layout
						visual.bossX, visual.bossZ = BossPoseRules.computeArenaClampedLunge(
							visual.bossX,
							visual.bossZ,
							nx,
							nz,
							step,
							layout.bossArenaCenter.x,
							layout.bossArenaCenter.z,
							layout.bossArenaRadius
						)
						comedyMoved = true
					end
				end
			elseif
				kb.subPhase == "Swinging"
				or kb.subPhase == "SlipRecoil"
				or kb.subPhase == "OffBalance"
				or kb.subPhase == "ToppleFall"
			then
				local desiredYaw = math.atan2(-kb.bossFaceX, -kb.bossFaceZ)
				local alpha = math.clamp(dt * BossCombatFSM.resolveTurnRate(bossMonsterId) * 3.0, 0, 1)
				visual.bossYaw += shortestAngle(visual.bossYaw, desiredYaw) * alpha
			end
			Present.stepG04KettlebellProjectile(visual, runtime, kb)
		elseif activeComedy.patternId == "G06" then
			local tm = activeComedy :: any
			if tm.subPhase == "TreadmillDrop" then
				visual.comedyElevationY = 0
				local dx = tm.treadmillX - visual.bossX
				local dz = tm.treadmillZ - visual.bossZ
				if dx * dx + dz * dz > 1e-4 then
					local desiredYaw = math.atan2(-dx, -dz)
					local alpha = math.clamp(dt * BossCombatFSM.resolveTurnRate(bossMonsterId) * 2.4, 0, 1)
					visual.bossYaw += shortestAngle(visual.bossYaw, desiredYaw) * alpha
				end
			elseif tm.subPhase == "RunningToTreadmill" then
				visual.comedyElevationY = 0
				local dx = tm.bossDeckX - visual.bossX
				local dz = tm.bossDeckZ - visual.bossZ
				local distToDeck = math.sqrt(dx * dx + dz * dz)
				if distToDeck > 0.5 then
					local nx = dx / distToDeck
					local nz = dz / distToDeck
					local desiredYaw = math.atan2(-nx, -nz)
					local alpha = math.clamp(dt * BossCombatFSM.resolveTurnRate(bossMonsterId) * 2.6, 0, 1)
					visual.bossYaw += shortestAngle(visual.bossYaw, desiredYaw) * alpha
					local approachCfg = Present.habitRules.getApproachConfig(bossMonsterId or 113)
					local runSpeed = math.max(28, approachCfg.approachSpeed * 1.20)
					local step = math.min(runSpeed * dt, distToDeck)
					if step > 1e-4 then
						local layout = visual.layout
						visual.bossX, visual.bossZ = BossPoseRules.computeArenaClampedLunge(
							visual.bossX,
							visual.bossZ,
							nx,
							nz,
							step,
							layout.bossArenaCenter.x,
							layout.bossArenaCenter.z,
							layout.bossArenaRadius
						)
						comedyMoved = true
					end
				end
			elseif tm.subPhase == "RunningOnBelt" or tm.subPhase == "OverdriveSpin" then
				visual.bossX = tm.bossDeckX
				visual.bossZ = tm.bossDeckZ
				visual.bossYaw = math.atan2(-tm.faceX, -tm.faceZ)
				local tierInfo = Present.comedyRules.getTreadmillSpeedTierInfo(tm.speedTier or 1)
				local trims = Present.comedyRules.getTreadmillContactTrims(bossMonsterId)
				local trim = if tierInfo.trimKind == "walk"
					then trims.walk
					elseif tierInfo.trimKind == "chase" then trims.chase
					else trims.sprint
				visual.comedyElevationY = math.max(0, (tm.beltTopY or 0) - trim)
			elseif tm.subPhase == "LaunchingBackward" then
				local flightSample = Present.comedyRules.sampleTreadmillLaunch(tm)
				visual.bossX = flightSample.x
				visual.bossZ = flightSample.z
				visual.comedyElevationY = flightSample.y
				visual.bossYaw = math.atan2(-tm.faceX, -tm.faceZ)
			elseif tm.subPhase == "WallCrashFall" then
				visual.bossX = tm.reboundX
				visual.bossZ = tm.reboundZ
				visual.comedyElevationY = 0
				visual.bossYaw = math.atan2(-tm.reboundFaceX, -tm.reboundFaceZ)
			else
				visual.comedyElevationY = 0
			end
		elseif activeComedy.patternId == "G05" then
			local pu = activeComedy :: any
			if pu.subPhase == "MatDrop" then
				visual.comedyElevationY = 0
				local dx = pu.matX - visual.bossX
				local dz = pu.matZ - visual.bossZ
				if dx * dx + dz * dz > 1e-4 then
					local desiredYaw = math.atan2(-dx, -dz)
					local alpha = math.clamp(dt * BossCombatFSM.resolveTurnRate(bossMonsterId) * 2.4, 0, 1)
					visual.bossYaw += shortestAngle(visual.bossYaw, desiredYaw) * alpha
				end
			elseif pu.subPhase == "RunningToMat" then
				visual.comedyElevationY = 0
				local dx = pu.matX - visual.bossX
				local dz = pu.matZ - visual.bossZ
				local distToMat = math.sqrt(dx * dx + dz * dz)
				if distToMat > 0.5 then
					local nx = dx / distToMat
					local nz = dz / distToMat
					local desiredYaw = math.atan2(-nx, -nz)
					local alpha = math.clamp(dt * BossCombatFSM.resolveTurnRate(bossMonsterId) * 2.6, 0, 1)
					visual.bossYaw += shortestAngle(visual.bossYaw, desiredYaw) * alpha
					local approachCfg = Present.habitRules.getApproachConfig(bossMonsterId or 113)
					local runSpeed = math.max(28, approachCfg.approachSpeed * 1.20)
					local step = math.min(runSpeed * dt, distToMat)
					if step > 1e-4 then
						local layout = visual.layout
						visual.bossX, visual.bossZ = BossPoseRules.computeArenaClampedLunge(
							visual.bossX,
							visual.bossZ,
							nx,
							nz,
							step,
							layout.bossArenaCenter.x,
							layout.bossArenaCenter.z,
							layout.bossArenaRadius
						)
						comedyMoved = true
					end
				end
			elseif pu.subPhase == "PushUpMadness" then
				visual.bossX = pu.matX
				visual.bossZ = pu.matZ
				visual.bossYaw = math.atan2(-pu.faceX, -pu.faceZ)
				local trim = Present.comedyRules.getPushUpDownwardTrim(bossMonsterId)
				visual.comedyElevationY = (pu.matTopY or 0) - trim
				local bScale = if type(pu.matScale) == "number" and pu.matScale > 0 then pu.matScale * 0.5 else 1.0
				Present.syncG05BackPlates(visual, pu, bossMonsterId, bScale)
			elseif pu.subPhase == "CrushCollapse" or pu.subPhase == "FinisherFlex" or pu.subPhase == "Exhausted" then
				visual.bossX = pu.matX
				visual.bossZ = pu.matZ
				visual.bossYaw = math.atan2(-pu.faceX, -pu.faceZ)
				visual.comedyElevationY = 0
				Present.clearG05BackPlates(visual)
			else
				visual.comedyElevationY = 0
				visual.comedyPitchDeg = 0
			end
		elseif activeComedy.patternId == "G07" then
			local cd = activeComedy :: any
			visual.comedyPitchDeg = 0
			if cd.subPhase == "FoodDrop" then
				visual.comedyElevationY = 0
				local firstFood = if cd.foods ~= nil then cd.foods[1] else nil
				if firstFood ~= nil then
					local dx = firstFood.x - visual.bossX
					local dz = firstFood.z - visual.bossZ
					if dx * dx + dz * dz > 1e-4 then
						local desiredYaw = math.atan2(-dx, -dz)
						local alpha = math.clamp(dt * BossCombatFSM.resolveTurnRate(bossMonsterId) * 2.4, 0, 1)
						visual.bossYaw += shortestAngle(visual.bossYaw, desiredYaw) * alpha
					end
				end
			elseif cd.subPhase == "FoodRace" then
				visual.comedyElevationY = 0
				local targetFood = nil
				if cd.foods ~= nil and cd.targetSlotIndex ~= nil then
					targetFood = cd.foods[cd.targetSlotIndex]
				end
				if targetFood ~= nil and (cd.bossStolenPauseRemaining or 0) <= 0 then
					local dx = targetFood.x - visual.bossX
					local dz = targetFood.z - visual.bossZ
					local distToFood = math.sqrt(dx * dx + dz * dz)
					if distToFood > 0.5 then
						local nx = dx / distToFood
						local nz = dz / distToFood
						local desiredYaw = math.atan2(-nx, -nz)
						local alpha = math.clamp(dt * BossCombatFSM.resolveTurnRate(bossMonsterId) * 2.8, 0, 1)
						visual.bossYaw += shortestAngle(visual.bossYaw, desiredYaw) * alpha
						local runSpeed = Present.comedyRules.CHEAT_DAY_BOSS_RUN_SPEED or 14.0
						local step = math.min(runSpeed * dt, distToFood)
						if step > 1e-4 then
							local layout = visual.layout
							visual.bossX, visual.bossZ = BossPoseRules.computeArenaClampedLunge(
								visual.bossX,
								visual.bossZ,
								nx,
								nz,
								step,
								layout.bossArenaCenter.x,
								layout.bossArenaCenter.z,
								layout.bossArenaRadius
							)
							comedyMoved = true
						end
					end
				end
			elseif cd.subPhase == "Tantrum" then
				-- Handled by the shared skinned face-down grounding path (resolveSkinnedKnockdownPose +
				-- measureKnockdownLying) below so pitch (+90 face-down) and rootOffsetY are never double-applied.
				visual.comedyPitchDeg = 0
				visual.comedyElevationY = 0
			else
				visual.comedyElevationY = 0
				visual.comedyPitchDeg = 0
			end
		elseif activeComedy.patternId == "G08" then
			local flex = activeComedy :: any
			visual.comedyPitchDeg = 0
			if flex.subPhase == "PodiumDrop" then
				visual.comedyElevationY = 0
				local dx = (flex.podiumX or visual.bossX) - visual.bossX
				local dz = (flex.podiumZ or visual.bossZ) - visual.bossZ
				if dx * dx + dz * dz > 1e-4 then
					local desiredYaw = math.atan2(-dx, -dz)
					local alpha = math.clamp(dt * BossCombatFSM.resolveTurnRate(bossMonsterId) * 2.4, 0, 1)
					visual.bossYaw += shortestAngle(visual.bossYaw, desiredYaw) * alpha
				end
			elseif flex.subPhase == "RunToPodium" then
				visual.comedyElevationY = 0
				local dx = (flex.podiumX or visual.bossX) - visual.bossX
				local dz = (flex.podiumZ or visual.bossZ) - visual.bossZ
				local distToPodium = math.sqrt(dx * dx + dz * dz)
				if distToPodium > 0.5 then
					local nx = dx / distToPodium
					local nz = dz / distToPodium
					local desiredYaw = math.atan2(-nx, -nz)
					local alpha = math.clamp(dt * BossCombatFSM.resolveTurnRate(bossMonsterId) * 2.8, 0, 1)
					visual.bossYaw += shortestAngle(visual.bossYaw, desiredYaw) * alpha
					local step = math.min(16.0 * dt, distToPodium)
					if step > 1e-4 then
						local layout = visual.layout
						visual.bossX, visual.bossZ = BossPoseRules.computeArenaClampedLunge(
							visual.bossX,
							visual.bossZ,
							nx,
							nz,
							step,
							layout.bossArenaCenter.x,
							layout.bossArenaCenter.z,
							layout.bossArenaRadius
						)
						comedyMoved = true
					end
				end
			elseif flex.subPhase == "PrideCollapse" then
				local deckY = if type(flex.deckTopY) == "number" then flex.deckTopY else 0.82
				local lift = Present.comedyRules.getFlexBattleCollapseBaselineLift(bossMonsterId)
				visual.comedyElevationY = deckY + lift
			else
				local deckY = if type(flex.deckTopY) == "number" then flex.deckTopY else 0.82
				visual.comedyElevationY = deckY
				local desiredYaw = if type(flex.facingYawRad) == "number" then flex.facingYawRad else visual.bossYaw
				local alpha = math.clamp(dt * BossCombatFSM.resolveTurnRate(bossMonsterId) * 3.0, 0, 1)
				visual.bossYaw += shortestAngle(visual.bossYaw, desiredYaw) * alpha
			end
		else
			visual.comedyElevationY = 0
			visual.comedyPitchDeg = 0
		end
	else
		visual.comedyElevationY = 0
		visual.comedyPitchDeg = 0
	end
	if
		activeComedy == nil
		and boss.phase == "Approach"
		and runtime.session.bossEncounterActive
		and runtime.bossMainTargetUserId ~= nil
		and dt > 0
	then
		local aim = Present.targetPosition(runtime.bossMainTargetUserId)
		if aim ~= nil then
			local dx = aim.X - visual.bossX
			local dz = aim.Z - visual.bossZ
			local dist = math.sqrt(dx * dx + dz * dz)
			if dist > 12 then
				local data = dungeonData
				local fCfg = if data ~= nil then data.floorsByNumber[runtime.floor] else nil
				local approachBossId = if data ~= nil and fCfg ~= nil
					then resolveRuntimeBossMonsterId(data, fCfg, runtime.isTutorial)
					else 101
				local approachCfg = Present.habitRules.getApproachConfig(approachBossId)
				local moveDirX, moveDirZ = Present.habitRules.computeApproachDirection(
					approachBossId,
					visual.bossX,
					visual.bossZ,
					aim.X,
					aim.Z
				)
				-- Align facing toward the actual approach direction (prevents LateralFlank sideways crab-sliding).
				local desiredMoveYaw = math.atan2(-moveDirX, -moveDirZ)
				local yawErr = shortestAngle(visual.bossYaw, desiredMoveYaw)
				if not boss.facingLocked and not turnLocked then
					local turnAlpha = math.clamp(dt * BossCombatFSM.resolveTurnRate(approachBossId) * 1.15, 0, 1)
					visual.bossYaw += yawErr * turnAlpha
					yawErr = shortestAngle(visual.bossYaw, desiredMoveYaw)
				end
				local moveScale = BossPoseRules.computeApproachMoveScale(yawErr, turnLocked)
				local step = math.min(approachCfg.approachSpeed * moveScale * dt, dist - 12)
				if step > 1e-4 then
					local layout = visual.layout
					local prevX = visual.bossX
					local prevZ = visual.bossZ
					visual.bossX, visual.bossZ = BossPoseRules.computeArenaClampedLunge(
						visual.bossX,
						visual.bossZ,
						moveDirX,
						moveDirZ,
						step,
						layout.bossArenaCenter.x,
						layout.bossArenaCenter.z,
						layout.bossArenaRadius
					)
					local movedX = visual.bossX - prevX
					local movedZ = visual.bossZ - prevZ
					local movedDist = math.sqrt(movedX * movedX + movedZ * movedZ)
					local minStep = math.min(0.05, math.max(1e-4, dt))
					if movedDist > minStep then
						approachMoved = true
						approachSpeedRatio =
							math.clamp(movedDist / math.max(0.01, approachCfg.approachSpeed * dt), 0.35, 1.15)
						local nowStep = os.clock()
						local stepInterval = if boss.isEnraged then 0.42 else 0.52
						if nowStep - visual.lastApproachStepAt >= stepInterval then
							visual.lastApproachStepAt = nowStep
							Present.sendPacket(visual, {
								kind = "ApproachStep",
								resetSeq = runtime.bossResetSeq,
								castId = 0,
								stageId = 0,
								seq = 0,
								originX = visual.bossX,
								originZ = visual.bossZ,
								floorY = readTelegraphSurfaceY(layout.originY),
							}, nil)
						end
					end
				end
			end
		end
	end

	-- Directional lunge or backstep along the locked facing, clamped inside the arena.
	-- CRITICAL: Never interpret a pattern-end/cast-change reset (movedDistInPattern -> 0) as a reverse lunge.
	local moved = boss.movedDistInPattern
	local delta, nextMovedCastSeq, nextMovedDist = BossPoseRules.computePatternMoveDeltaStep(
		boss.activePattern ~= nil,
		boss.phase,
		runtime.bossCastSeq,
		visual.lastMovedCastSeq,
		moved,
		visual.lastMovedDistInPattern
	)
	visual.lastMovedCastSeq = nextMovedCastSeq
	visual.lastMovedDistInPattern = nextMovedDist
	if delta ~= 0 and boss.phase ~= "Dead" then
		local layout = visual.layout
		local dashStartX = visual.bossX
		local dashStartZ = visual.bossZ
		local dirSign = if delta > 0 then 1 else -1
		local stepDist = math.abs(delta)
		local isChargePattern = boss.activePattern ~= nil and boss.activePattern.patternCategory == "Charge"
		local moveDirX = -math.sin(visual.bossYaw) * dirSign
		local moveDirZ = -math.cos(visual.bossYaw) * dirSign
		-- Align Charge lunges strictly with the locked ground telegraph corridor so boss never charges off-axis.
		if isChargePattern and visual.activePlan ~= nil and type(visual.activePlan.stages) == "table" then
			local firstBp = visual.activePlan.stages[1]
			if firstBp ~= nil and firstBp.stage ~= nil then
				local sx = firstBp.stage.dirX
				local sz = firstBp.stage.dirZ
				local slen = math.sqrt(sx * sx + sz * sz)
				if slen > 1e-4 then
					local nx = sx / slen
					local nz = sz / slen
					visual.bossYaw = math.atan2(-nx, -nz)
					moveDirX = nx * dirSign
					moveDirZ = nz * dirSign
				end
			end
		end
		local isWallCrashCharge = delta > 0
			and boss.activePattern ~= nil
			and BossPoseRules.isWallCrashChargePattern(boss.activePattern.patternCode)
		local hitWall = false
		visual.bossX, visual.bossZ, hitWall = BossPoseRules.computeArenaClampedLungeWithWallHit(
			visual.bossX,
			visual.bossZ,
			moveDirX,
			moveDirZ,
			stepDist,
			layout.bossArenaCenter.x,
			layout.bossArenaCenter.z,
			layout.bossArenaRadius,
			nil,
			if isWallCrashCharge then moved else nil
		)
		local dashNow = Workspace:GetServerTimeNow()
		if visual.dashStartAt ~= nil and visual.dashEndAt ~= nil and dashNow <= visual.dashEndAt then
			visual.dashEndX = visual.bossX
			visual.dashEndZ = visual.bossZ
		elseif stepDist >= 4 then
			Present.beginBossDash(visual, dashStartX, dashStartZ, visual.bossX, visual.bossZ)
		end
		if isWallCrashCharge and hitWall then
			if Present.triggerChargeWallCrashStun(visual, runtime, dashNow) then
				boss = runtime.boss
				visual.lastMovedDistInPattern = 0
			end
		end
	end

	-- Route combat phases, B2F Fox signature overrides, alternating P065 swipes, LeapSlam,
	-- Chase/Brake, and Knockdown/Stun Enter->Loop->Exit transitions to the authored clip catalog.
	local isApproachWalk = boss.phase == "Approach" and approachMoved
	local patternClip = if boss.activePattern ~= nil then boss.activePattern.animClipName else nil
	local pose = BossPoseRules.resolveBossPose(boss.phase, boss.isEnraged, model.Name, patternClip)
	local gymClip, gymFallbacks = Present.resolveGymBossClip(visual, runtime, pose.animClipName)
	local clipSpeed: number? = nil
	local allowIdleFallback = boss.phase == "Idle"
		or boss.phase == "Approach"
		or boss.phase == "Telegraph"
		or boss.phase == "Active"
		or boss.phase == "Recovery"
	local isCombatPhase = boss.phase ~= "Dead"
		and (runtime.session.bossEncounterActive == true or boss.phase ~= "Idle")
		and gymClip == pose.animClipName
	local routedFoxCharge = false
	local nowServer = Workspace:GetServerTimeNow()
	local isExhaustedNow = visual.exhaustedStartAt ~= nil
		and visual.exhaustedEndAt ~= nil
		and nowServer >= (visual.exhaustedStartAt :: number)
		and nowServer < (visual.exhaustedEndAt :: number)
	local activeStageIndex: number? = nil
	local activeStageBlueprint: any = nil
	if visual.activePlan ~= nil and type(visual.activePlan.stages) == "table" and #visual.activePlan.stages > 0 then
		local stageIds: { number } = {}
		local bpByStageId: { [number]: any } = {}
		for _, bp in visual.activePlan.stages do
			table.insert(stageIds, bp.stageId)
			bpByStageId[bp.stageId] = bp
		end
		local resolvedStageId, allEnded = BossPoseRules.resolveClipStageId(stageIds, visual.endedStageIds)
		activeStageIndex = resolvedStageId
		if resolvedStageId ~= nil then
			visual.lastPlanStageCastSeq = runtime.bossCastSeq
			visual.lastPlanStageId = resolvedStageId
		end
		if not allEnded and resolvedStageId ~= nil then
			activeStageBlueprint = bpByStageId[resolvedStageId]
		end
	elseif visual.lastPlanStageCastSeq == runtime.bossCastSeq and visual.lastPlanStageId ~= nil then
		-- Keep the final stageId pinned even after activePlan clears at stage End so N04 never reverts to stage 1 (ghost 3rd swipe).
		activeStageIndex = visual.lastPlanStageId
	end
	if isCombatPhase then
		local brokenNow = Present.brokenPartFlags(boss)
		local activeVariant = if visual.activePlan ~= nil
			then visual.activePlan.resolvedVariant
			elseif visual.lastPlanCastId == runtime.bossCastSeq then visual.lastPlanVariant
			else nil
		local clipPatternCode = if boss.activePattern ~= nil then boss.activePattern.patternCode else nil
		local routedClip, routedFallbacks = BossPoseRules.resolveBossCombatClip({
			monsterId = bossMonsterId,
			phase = boss.phase,
			patternCode = clipPatternCode,
			comboStage = if visual.activePlan ~= nil and visual.activePlan.comboCode ~= nil
				then activeStageBlueprint
				else nil,
			serverTime = nowServer,
			patternCategory = if boss.activePattern ~= nil then boss.activePattern.patternCategory else nil,
			resolvedVariant = activeVariant,
			tailBroken = brokenNow.Tail == true,
			phaseElapsed = boss.phaseElapsed,
			statusDuration = boss.statusDuration,
			approachMoved = approachMoved,
			stageIndex = activeStageIndex,
			isExhausted = isExhaustedNow,
			defaultClip = gymClip,
		})
		gymClip = routedClip
		if routedFallbacks ~= nil then
			gymFallbacks = routedFallbacks
		end
		routedFoxCharge = string.sub(gymClip, 1, 14) == "Boss_102_P002_"
	end
	local isSkinnedBoss = model:FindFirstChildOfClass("HumanoidRigDescription") ~= nil
	if boss.phase ~= "KnockedDown" then
		visual.knockdownKeepFallBack = nil
	end
	local keepFallBackKnockdown = isSkinnedBoss and boss.phase == "KnockedDown" and visual.knockdownKeepFallBack == true
	if keepFallBackKnockdown then
		gymClip = Present.comedyRules.FLEX_BATTLE_COLLAPSE_CLIP_NAME or "Boss_Gym_Defeat_FallBack"
		gymFallbacks = { "Boss_Common_Knockdown_Loop", "Boss_AshWyvern_Knockdown_Loop" }
		clipSpeed = 1.0
		comedyForceLooped = false
	elseif isSkinnedBoss and boss.phase == "KnockedDown" then
		gymClip = C.KNOCKDOWN_BASE_CLIP
		gymFallbacks = C.KNOCKDOWN_BASE_FALLBACKS
		clipSpeed = C.KNOCKDOWN_BASE_CLIP_SPEED
	end
	local isChargeLunge = not routedFoxCharge
		and delta > 0
		and boss.phase ~= "Dead"
		and boss.activePattern ~= nil
		and boss.activePattern.patternCategory == "Charge"
	local useWalkFallback = isApproachWalk or isChargeLunge
	if useWalkFallback then
		if boss.phase == "Approach" then
			clipSpeed = BossPoseRules.resolveBossApproachSpeed(bossMonsterId, boss.isEnraged) * approachSpeedRatio
		else
			if gymFallbacks == nil then
				gymFallbacks = { "Boss_Common_Chase_Loop", "Boss_AshWyvern_Walk", "Boss_Pen_Walk" }
			end
			clipSpeed = if boss.isEnraged then 1.85 else 1.60
		end
	elseif gymClip == "Boss_Common_Exhausted_Tired" then
		-- Faster panting cadence so groggy breathing heaves clearly from top-down camera.
		clipSpeed = 1.35
	end
	if activeComedy ~= nil and boss.phase == "Idle" then
		if activeComedy.patternId == "G02" then
			if activeComedy.subPhase == "RunningToMirror" and comedyMoved then
				gymClip = "Boss_Common_Chase_Loop"
				gymFallbacks = { "Boss_AshWyvern_Walk", "Boss_Pen_Walk" }
				clipSpeed = BossPoseRules.resolveBossApproachSpeed(bossMonsterId, boss.isEnraged) * 1.15
				comedyForceLooped = true
			elseif activeComedy.subPhase == "Flexing" then
				gymClip = Present.comedyRules.FLEX_CLIP_NAME
				gymFallbacks = { "Boss_Common_SkillCast", "Boss_AshWyvern_Idle" }
				clipSpeed = 1.0
				comedyForceLooped = true
			elseif activeComedy.subPhase == "ShockFreeze" then
				gymClip = Present.comedyRules.FLEX_CLIP_NAME
				gymFallbacks = { "Boss_Common_SkillCast", "Boss_AshWyvern_Idle" }
				clipSpeed = 0.0
				comedyForceLooped = true
			end
		elseif activeComedy.patternId == "G03" then
			if activeComedy.subPhase == "RunningToBarbell" and comedyMoved then
				gymClip = "Boss_Common_Chase_Loop"
				gymFallbacks = { "Boss_AshWyvern_Walk", "Boss_Pen_Walk" }
				clipSpeed = BossPoseRules.resolveBossApproachSpeed(bossMonsterId, boss.isEnraged) * 1.15
				comedyForceLooped = true
			elseif activeComedy.subPhase == "Squatting" then
				gymClip = Present.comedyRules.SQUAT_CLIP_NAME
				gymFallbacks = { "Boss_Common_SkillCast", "Boss_AshWyvern_Idle" }
				clipSpeed = 1.0
				comedyForceLooped = true
			elseif activeComedy.subPhase == "ToppleFall" then
				gymClip = Present.comedyRules.FALLBACK_CLIP_NAME
				gymFallbacks = { "Boss_Common_Knockdown_Enter", "Boss_AshWyvern_Knockdown_Loop" }
				clipSpeed = 1.0
				comedyForceLooped = false
			elseif activeComedy.subPhase == "Exhausted" then
				gymClip = "Boss_Common_Exhausted_Tired"
				gymFallbacks = { "Boss_AshWyvern_Idle" }
				clipSpeed = 1.35
				comedyForceLooped = true
			end
		elseif activeComedy.patternId == "G01" then
			local protein = activeComedy :: any
			if protein.subPhase == "RunningToShaker" and comedyMoved then
				gymClip = "Boss_Common_Chase_Loop"
				gymFallbacks = { "Boss_AshWyvern_Walk", "Boss_Pen_Walk" }
				clipSpeed = BossPoseRules.resolveBossApproachSpeed(bossMonsterId, boss.isEnraged) * 1.25
				comedyForceLooped = true
			elseif protein.subPhase == "Drinking" then
				gymClip = Present.comedyRules.PROTEIN_DRINK_CLIP_NAME
				gymFallbacks = { "Boss_Gym_Idle_DumbbellCurl", "Boss_AshWyvern_Idle" }
				clipSpeed = 1.0
				comedyForceLooped = true
			elseif protein.subPhase == "SpitTake" then
				gymClip = "Boss_Common_HitFlinch"
				gymFallbacks = { "Boss_Common_PartBreak", "Boss_AshWyvern_Idle" }
				clipSpeed = 0.85
				comedyForceLooped = false
			elseif protein.subPhase == "TossAndFlex" then
				if protein.tossReleased == true then
					gymClip = Present.comedyRules.FLEX_CLIP_NAME
					gymFallbacks = { "Boss_Common_SkillCast", "Boss_AshWyvern_Idle" }
					clipSpeed = 1.25
					comedyForceLooped = true
				else
					gymClip = Present.comedyRules.PROTEIN_THROW_CLIP_NAME
					gymFallbacks = { "Boss_Common_SkillCast", "Boss_AshWyvern_Idle" }
					clipSpeed = 1.0
					comedyForceLooped = false
				end
			end
		elseif activeComedy.patternId == "G04" then
			local kb = activeComedy :: any
			if kb.subPhase == "RunningToKettlebell" and comedyMoved then
				gymClip = "Boss_Common_Chase_Loop"
				gymFallbacks = { "Boss_AshWyvern_Walk", "Boss_Pen_Walk" }
				clipSpeed = BossPoseRules.resolveBossApproachSpeed(bossMonsterId, boss.isEnraged) * 1.20
				comedyForceLooped = true
			elseif kb.subPhase == "Swinging" then
				gymClip = Present.comedyRules.KETTLEBELL_SWING_CLIP_NAME
				gymFallbacks = { "Boss_Common_SkillCast", "Boss_AshWyvern_Idle" }
				clipSpeed = if type(kb.swingSpeedMult) == "number" and kb.swingSpeedMult > 0
					then kb.swingSpeedMult
					else 1.0
				comedyForceLooped = true
			elseif kb.subPhase == "SlipRecoil" then
				gymClip = Present.comedyRules.KETTLEBELL_STUMBLE_ENTRY_CLIP_NAME
				gymFallbacks = { "Boss_Common_HitFlinch", "Boss_AshWyvern_Idle" }
				clipSpeed = 1.0
				comedyForceLooped = false
			elseif kb.subPhase == "OffBalance" then
				gymClip = Present.comedyRules.KETTLEBELL_STUMBLE_LOOP_CLIP_NAME
				gymFallbacks = { "Boss_Common_Exhausted_Tired", "Boss_AshWyvern_Idle" }
				clipSpeed = 1.15
				comedyForceLooped = true
			elseif kb.subPhase == "ToppleFall" then
				gymClip = Present.comedyRules.FALLBACK_CLIP_NAME
				gymFallbacks = { "Boss_Common_Knockdown_Enter", "Boss_AshWyvern_Knockdown_Loop" }
				clipSpeed = 1.0
				comedyForceLooped = false
			end
		elseif activeComedy.patternId == "G06" then
			local tm = activeComedy :: any
			if tm.subPhase == "RunningToTreadmill" and comedyMoved then
				gymClip = "Boss_Common_Chase_Loop"
				gymFallbacks = { "Boss_AshWyvern_Walk", "Boss_Pen_Walk" }
				clipSpeed = BossPoseRules.resolveBossApproachSpeed(bossMonsterId, boss.isEnraged) * 1.20
				comedyForceLooped = true
			elseif tm.subPhase == "RunningOnBelt" or tm.subPhase == "OverdriveSpin" then
				local tierInfo = Present.comedyRules.getTreadmillSpeedTierInfo(tm.speedTier or 1)
				gymClip = tierInfo.clipName
				gymFallbacks = { "Boss_Common_Chase_Loop", "Boss_AshWyvern_Walk" }
				clipSpeed = tierInfo.animSpeed
				comedyForceLooped = true
			elseif tm.subPhase == "LaunchingBackward" then
				gymClip = Present.comedyRules.TREADMILL_FLAIL_CLIP_NAME
				gymFallbacks = { "Boss_Common_Knockdown_Loop", "Boss_AshWyvern_Knockdown_Loop" }
				clipSpeed = 1.30
				comedyForceLooped = true
			elseif tm.subPhase == "WallCrashFall" then
				gymClip = Present.comedyRules.FALLBACK_CLIP_NAME
				gymFallbacks = { "Boss_Common_Knockdown_Enter", "Boss_AshWyvern_Knockdown_Loop" }
				clipSpeed = 1.0
				comedyForceLooped = false
			end
		elseif activeComedy.patternId == "G05" then
			local pu = activeComedy :: any
			if pu.subPhase == "RunningToMat" and comedyMoved then
				gymClip = "Boss_Common_Chase_Loop"
				gymFallbacks = { "Boss_AshWyvern_Walk", "Boss_Pen_Walk" }
				clipSpeed = BossPoseRules.resolveBossApproachSpeed(bossMonsterId, boss.isEnraged) * 1.20
				comedyForceLooped = true
			elseif pu.subPhase == "PushUpMadness" then
				gymClip = Present.comedyRules.PUSHUP_CLIP_NAME
				gymFallbacks = { "Boss_Gym_Exercise_OverheadSquat", "Boss_AshWyvern_Idle" }
				clipSpeed = pu.repSpeedMult or 1.0
				comedyForceLooped = true
			elseif pu.subPhase == "CrushCollapse" then
				-- Per TASK-297: blend directly to Boss_Common_Knockdown_Loop to preserve prone crush silhouette.
				gymClip = Present.comedyRules.PUSHUP_CRUSH_CLIP_NAME
				gymFallbacks = { "Boss_AshWyvern_Knockdown_Loop" }
				clipSpeed = 1.0
				comedyForceLooped = true
			elseif pu.subPhase == "FinisherFlex" then
				gymClip = "Boss_Gym_Intro_Flex"
				gymFallbacks = { "Boss_AshWyvern_Idle" }
				clipSpeed = 1.15
				comedyForceLooped = false
			elseif pu.subPhase == "Exhausted" then
				gymClip = "Boss_Common_Exhausted_Tired"
				gymFallbacks = { "Boss_AshWyvern_Idle" }
				clipSpeed = 1.15
				comedyForceLooped = true
			end
		elseif activeComedy.patternId == "G07" then
			local cd = activeComedy :: any
			if cd.subPhase == "FoodRace" and comedyMoved then
				gymClip = "Boss_Common_Chase_Loop"
				gymFallbacks = { "Boss_Common_Walk_Loop", "Boss_AshWyvern_Walk" }
				clipSpeed = 1.0
				comedyForceLooped = true
			elseif cd.subPhase == "BossEat" then
				gymClip = Present.comedyRules.CHEAT_DAY_BOSS_EAT_CLIP_NAME
				gymFallbacks = { "Boss_AshWyvern_Idle" }
				clipSpeed = Present.comedyRules.CHEAT_DAY_BOSS_EAT_SPEED_MULT
				comedyForceLooped = false
			elseif cd.subPhase == "BellySlam" then
				gymClip = Present.comedyRules.CHEAT_DAY_BELLY_SLAM_CLIP_NAME
				gymFallbacks = { "Boss_Common_StompWave", "Boss_AshWyvern_AshRoarSlam_01" }
				clipSpeed = Present.comedyRules.CHEAT_DAY_BELLY_SLAM_SPEED_MULT
				comedyForceLooped = false
			elseif cd.subPhase == "Tantrum" then
				gymClip = Present.comedyRules.CHEAT_DAY_TANTRUM_CLIP_NAME
				gymFallbacks = { "Boss_Common_Knockdown_Loop", "Boss_AshWyvern_Knockdown_Loop" }
				clipSpeed = 1.0
				comedyForceLooped = true
			elseif cd.subPhase == "Exhausted" then
				gymClip = "Boss_Common_Exhausted_Tired"
				gymFallbacks = { "Boss_AshWyvern_Idle" }
				clipSpeed = 1.15
				comedyForceLooped = true
			end
		elseif activeComedy.patternId == "G08" then
			local flex = activeComedy :: any
			if flex.subPhase == "RunToPodium" and comedyMoved then
				gymClip = "Boss_Common_Chase_Loop"
				gymFallbacks = { "Boss_Common_Walk_Loop", "Boss_AshWyvern_Walk" }
				clipSpeed = 1.0
				comedyForceLooped = true
			elseif flex.subPhase == "RoundTelegraph" or flex.subPhase == "FlexWindow" then
				gymClip = Present.comedyRules.FLEX_BATTLE_POSE_CLIP_NAME or "Boss_Gym_Intro_Flex"
				gymFallbacks = { "Boss_AshWyvern_Idle" }
				clipSpeed = 1.0
				comedyForceLooped = true
			elseif flex.subPhase == "RoundResult" then
				if flex.lastRoundWinner == "Player" then
					gymClip = Present.comedyRules.FLEX_BATTLE_FLINCH_CLIP_NAME or "Boss_Common_HitFlinch"
					gymFallbacks = { "Boss_AshWyvern_HitFlinch" }
					clipSpeed = Present.comedyRules.FLEX_BATTLE_FLINCH_SPEED_MULT or 0.58181818
					comedyForceLooped = false
				else
					gymClip = Present.comedyRules.FLEX_BATTLE_SHOCKWAVE_CLIP_NAME or "Boss_Common_StompWave"
					gymFallbacks = { "Boss_AshWyvern_AshRoarSlam_01" }
					clipSpeed = Present.comedyRules.FLEX_BATTLE_SHOCKWAVE_SPEED_MULT or 1.77777778
					comedyForceLooped = false
				end
			elseif flex.subPhase == "ChampionPose" then
				gymClip = Present.comedyRules.FLEX_BATTLE_SHOCKWAVE_CLIP_NAME or "Boss_Common_StompWave"
				gymFallbacks = { "Boss_AshWyvern_AshRoarSlam_01" }
				clipSpeed = Present.comedyRules.FLEX_BATTLE_SHOCKWAVE_SPEED_MULT or 1.77777778
				comedyForceLooped = false
			elseif flex.subPhase == "PrideCollapse" then
				-- TASK-305: Defeat_FallBack is published with Looped=true; override Looped=false so it collapses once.
				gymClip = Present.comedyRules.FLEX_BATTLE_COLLAPSE_CLIP_NAME or "Boss_Gym_Defeat_FallBack"
				gymFallbacks = { "Boss_Common_Knockdown_Loop", "Boss_AshWyvern_Knockdown_Loop" }
				clipSpeed = 1.0
				comedyForceLooped = false
			elseif flex.subPhase == "Exhausted" then
				gymClip = "Boss_Common_Exhausted_Tired"
				gymFallbacks = { "Boss_AshWyvern_Idle" }
				clipSpeed = 1.15
				comedyForceLooped = true
			end
		end
	elseif
		activeComedy == nil
		and boss.phase == "Idle"
		and runtime.proteinBuff ~= nil
		and runtime.proteinBuff.phase == "Exhausted"
	then
		gymClip = "Boss_Common_Exhausted_Tired"
		gymFallbacks = { "Boss_AshWyvern_Idle" }
		clipSpeed = 1.25
		comedyForceLooped = true
	end
	local proteinCombatMods = Present.resolveBossCombatModifiers(boss, runtime)
	model:SetAttribute("BossPhase", boss.phase)
	model:SetAttribute("IsEnraged", boss.isEnraged == true)
	model:SetAttribute("ProteinRage", proteinCombatMods.isRageActive)
	model:SetAttribute("ProteinExhausted", proteinCombatMods.isExhausted)
	model:SetAttribute("BossAnimClip", gymClip)
	model:SetAttribute("BossStatusTint", pose.statusTint)
	applyBossTint(visual, pose.statusTint)

	-- Option C: decouple attack clip playback from recoveryEndSec (no slow-motion stretching across punish windows).
	-- Universal anti-ghost guard across B1F-B15F:
	--   * Multi-stage repeated actions (P047 3-wave stomp, P015 bursts, P044_Hyper dashes, N04 2-hit) restart cleanly on stage advance.
	--   * Multi-hit single clips (N01, N02) use one steady speed aligned to the final combo strike.
	--   * Every non-looped one-shot clip (clipName:stageKey) can play at most once per cast/stage and latches into rest pose on finish.
	local targetDuration: number? = nil
	local isAttackPhase = boss.phase == "Telegraph" or boss.phase == "Active" or boss.phase == "Recovery"
	local activeCode = if boss.activePattern ~= nil then boss.activePattern.patternCode else nil
	local perStageRestart = BossPoseRules.shouldRestartClipPerStage(activeCode)
	local stageKey = if perStageRestart then (activeStageIndex or 0) else 0
	local isNewCast = isAttackPhase and runtime.bossCastSeq ~= visual.lastPlayedCastSeq
	local isNewRepeatedStage = isAttackPhase
		and perStageRestart
		and activeStageIndex ~= nil
		and activeStageIndex ~= visual.lastPlayedStageId
	local shouldRestart = isNewCast or isNewRepeatedStage
	if isNewCast then
		visual.lastPlayedCastSeq = runtime.bossCastSeq
		visual.lastPlayedStageId = activeStageIndex or -1
		visual.recoveryIdleLatchedCastSeq = -1
		table.clear(visual.finishedOneShotKeys)
		visual.clipStartedAt = nowServer
		visual.lastClipName = gymClip
	elseif isNewRepeatedStage then
		visual.lastPlayedStageId = activeStageIndex :: number
		visual.clipStartedAt = nowServer
		visual.lastClipName = gymClip
	elseif gymClip ~= visual.lastClipName then
		visual.clipStartedAt = nowServer
		visual.lastClipName = gymClip
	end
	if not useWalkFallback and boss.activePattern ~= nil and isAttackPhase then
		local enrageMult = if proteinCombatMods.isRageActive
			then math.max(1, proteinCombatMods.speedMult)
			elseif boss.isEnraged and boss.activePattern.preserveTimingFloors ~= true then math.max(
				1,
				boss.enrageSpeedMult
			)
			else 1
		local oneShotKey = gymClip .. ":" .. tostring(stageKey)
		local finishedOneShot = not shouldRestart
			and not isExhaustedNow
			and not isLoopedBossClip(gymClip)
			and AnimationDriver.hasClipState(model, gymClip)
			and not AnimationDriver.isPlayingNonLooped(model)
		if finishedOneShot then
			visual.finishedOneShotKeys[oneShotKey] = true
			if boss.phase == "Recovery" then
				visual.recoveryIdleLatchedCastSeq = runtime.bossCastSeq
			end
		end
		if
			not isExhaustedNow
			and (
				visual.finishedOneShotKeys[oneShotKey] == true
				or (boss.phase == "Recovery" and visual.recoveryIdleLatchedCastSeq == runtime.bossCastSeq)
			)
		then
			local restClip, restFallbacks =
				BossPoseRules.resolveBossRecoveryRestClip(bossMonsterId, boss.activePattern.patternCode)
			gymClip = restClip
			gymFallbacks = restFallbacks
			clipSpeed = if restClip == "Boss_Common_Exhausted_Tired" then 1.35 else 1
			shouldRestart = false
		elseif boss.activePattern.patternCode == "BasicAttack" then
			clipSpeed = enrageMult
		else
			local clipTiming = C.CLIP_TIMINGS.get(gymClip)
			if
				clipTiming ~= nil
				and not clipTiming.looped
				and clipTiming.hitWindows ~= nil
				and #clipTiming.hitWindows >= 2
			then
				local lastWin = clipTiming.hitWindows[#clipTiming.hitWindows]
				local planLastHitRel: number? = nil
				if
					visual.activePlan ~= nil
					and type(visual.activePlan.stages) == "table"
					and #visual.activePlan.stages > 0
				then
					local lastBp = visual.activePlan.stages[#visual.activePlan.stages]
					-- Align a multi-hit clip to its own step, never to a later kick or charge.
					if activeStageBlueprint ~= nil and activeStageBlueprint.comboStepIndex ~= nil then
						for _, candidate in visual.activePlan.stages do
							if candidate.comboStepIndex == activeStageBlueprint.comboStepIndex then
								lastBp = candidate
							end
						end
					end
					if lastBp ~= nil and lastBp.stage ~= nil then
						local rel = lastBp.stage.hitStartServerTime - visual.clipStartedAt
						if rel > 0.1 then
							planLastHitRel = rel
						end
					end
				end
				clipSpeed = BossPoseRules.computeMultiHitComboSpeed(lastWin.hitStart, planLastHitRel, enrageMult)
			elseif clipTiming ~= nil and not clipTiming.looped and clipTiming.hitStartSec ~= nil then
				local targetHitStartInClip: number? = nil
				local targetHitEndInClip: number? = nil
				if activeStageBlueprint ~= nil and activeStageBlueprint.stage ~= nil then
					local st = activeStageBlueprint.stage
					local relStart = st.hitStartServerTime - visual.clipStartedAt
					local relEnd = st.hitEndServerTime - visual.clipStartedAt
					if relStart > 0.05 then
						targetHitStartInClip = relStart
						targetHitEndInClip = math.max(relStart + 0.16, relEnd)
					end
				elseif boss.activePattern.hitStartSec > 0.05 then
					targetHitStartInClip = boss.activePattern.hitStartSec
					targetHitEndInClip = math.max(boss.activePattern.hitStartSec + 0.16, boss.activePattern.hitEndSec)
				end
				clipSpeed = BossPoseRules.computeBossAttackPlaybackSpeed({
					clipLengthSec = clipTiming.lengthSec,
					clipHitStartSec = clipTiming.hitStartSec,
					clipHitEndSec = clipTiming.hitEndSec,
					targetHitStartSec = targetHitStartInClip,
					targetHitEndSec = targetHitEndInClip,
					elapsedInClipSec = math.max(0, nowServer - visual.clipStartedAt),
					enrageSpeedMult = enrageMult,
				})
			else
				clipSpeed = enrageMult
			end
		end
	elseif boss.phase == "PartBreak" or boss.phase == "Flinch" then
		targetDuration = boss.statusDuration
	end
	local animated: boolean
	local resolvedClip: string
	local fallbackReason: string
	if
		boss.phase == "Idle"
		and activeComedy == nil
		and AnimationDriver.isPlayingNonLooped(model)
		and AnimationDriver.getActiveClip(model) ~= Present.comedyRules.FALLBACK_CLIP_NAME
	then
		-- Let finishing non-looped attack clips complete their final follow-through frames before blending to Idle.
		animated = true
		resolvedClip = AnimationDriver.getActiveClip(model) or gymClip
		fallbackReason = "Exact"
	else
		local clipFadeTime: number? = if boss.phase == "Telegraph"
				or boss.phase == "Active"
				or boss.phase == "Recovery"
				or boss.phase == "Approach"
				or boss.phase == "Idle"
			then 0.14
			else 0.08
		animated, resolvedClip, fallbackReason = playBossClip(
			visual,
			model,
			gymClip,
			targetDuration,
			gymFallbacks,
			clipSpeed,
			allowIdleFallback,
			clipFadeTime,
			shouldRestart,
			comedyForceLooped
		)
	end
	if keepFallBackKnockdown then
		local animator = model:FindFirstChildWhichIsA("Animator", true)
		if animator ~= nil then
			for _, track in animator:GetPlayingAnimationTracks() do
				local animation = track.Animation
				if animation ~= nil and animation.Name == "Boss_Gym_Defeat_FallBack" then
					track.Looped = false
					if track.Length > 0 and track.TimePosition >= track.Length - 0.12 then
						track:AdjustSpeed(0)
					end
				end
			end
		end
	end
	model:SetAttribute("BossRequestedClip", gymClip)
	model:SetAttribute("BossResolvedClip", resolvedClip)
	model:SetAttribute("BossClipFallbackReason", fallbackReason)
	local hasAuthoredPhaseClip = animated and fallbackReason ~= "IdleFallback" and fallbackReason ~= "None"
	local useTilt = AnimationContractRules.shouldUseWhiteboxTilt(animated)
	visual.knockdownElapsed = nil
	local rootOffsetY: number
	local pitchDeg: number
	local rollDeg: number
	if useTilt then
		if boss.phase == "Dead" then
			local diedElapsed = if visual.bossDiedAt ~= nil then math.max(0, os.clock() - visual.bossDiedAt) else 0
			pitchDeg, rootOffsetY = BossPoseRules.resolveSkinnedDeadFallBackPose(
				diedElapsed,
				visual.bossFootOffset,
				visual.bossLyingHalfHeight
			)
			rollDeg = 0
		else
			rootOffsetY = pose.rootOffsetY
			pitchDeg = pose.pitchDeg
			rollDeg = pose.rollDeg
		end
	else
		pitchDeg = 0
		rollDeg = 0
		local usedFaceDown = false
		local isG07Tantrum = activeComedy ~= nil
			and activeComedy.patternId == "G07"
			and activeComedy.subPhase == "Tantrum"
		if keepFallBackKnockdown then
			-- G08 PrideCollapse already laid the boss supine via Boss_Gym_Defeat_FallBack;
			-- keep pitchDeg = 0 (no 180-deg flip into face-down knockdown) and hold in place on the floor.
			local lowestDepth = Present.measureBossDeadLowestBoneDepth(visual)
			local surfaceThickness = math.max(visual.bossBoneSolePadding, visual.bossLyingHalfHeight * 0.65, 1.2)
			rootOffsetY = math.max(
				0,
				BossPoseRules.resolveDeadFallBackGroundOffsetY(visual.bossFootOffset, lowestDepth, surfaceThickness)
			)
			pitchDeg = 0
			rollDeg = BossPoseRules.computeKnockdownWiggleRollDeg(boss.phaseElapsed, boss.statusDuration) * 0.35
			visual.knockdownElapsed = boss.phaseElapsed
			visual.knockdownDuration = boss.statusDuration
			visual.knockdownSampledAt = os.clock()
			usedFaceDown = true
		elseif isSkinnedBoss and (boss.phase == "KnockedDown" or isG07Tantrum) then
			local kdElapsed = if isG07Tantrum then ((activeComedy :: any).subPhaseElapsed or 0) else boss.phaseElapsed
			local kdDuration = if isG07Tantrum then 1.60 else boss.statusDuration
			local hasAuthoredKnockdown = hasAuthoredPhaseClip and isAnimationTorsoCollapsed(visual)
			local _, posePitch, poseRoll = BossPoseRules.resolveSkinnedKnockdownPose(
				"KnockedDown",
				visual.bossFootOffset,
				visual.bossLyingHalfHeight,
				hasAuthoredKnockdown,
				kdElapsed,
				kdDuration
			)
			local useFaceDown, kdPitch, kdRoll, kdOffsetY = BossPoseRules.resolveSkinnedKnockdownPose(
				"KnockedDown",
				visual.bossFootOffset,
				Present.measureKnockdownLying(visual, posePitch, poseRoll, dt),
				hasAuthoredKnockdown,
				kdElapsed,
				kdDuration
			)
			if useFaceDown then
				usedFaceDown = true
				rootOffsetY = kdOffsetY
				pitchDeg = kdPitch
				rollDeg = kdRoll
				visual.knockdownElapsed = kdElapsed
				visual.knockdownDuration = kdDuration
				visual.knockdownSampledAt = os.clock()
			end
		end
		if not usedFaceDown then
			if boss.phase == "Dead" and isSkinnedBoss then
				-- Authored Boss_Gym_Defeat_FallBack already rotates -90 deg backward and lowers Hips onto the floor.
				-- Keep pitchDeg = 0 (no double 180-deg flip!) and ONLY lift UP if any bone + back surface dips below floor.
				local lowestDepth = Present.measureBossDeadLowestBoneDepth(visual)
				local surfaceThickness = math.max(visual.bossBoneSolePadding, visual.bossLyingHalfHeight * 0.65, 1.2)
				rootOffsetY = math.max(
					0,
					BossPoseRules.resolveDeadFallBackGroundOffsetY(visual.bossFootOffset, lowestDepth, surfaceThickness)
				)
			elseif isSkinnedBoss then
				local liveBottomOffset, coreBottomOffset = measureAnimatedGroundSample(visual)
				local isAerialJump = boss.activePattern ~= nil
					and boss.activePattern.patternCategory == "LeapSlam"
					and boss.phase == "Active"
				rootOffsetY = BossPoseRules.resolveAntiSinkGroundOffsetY({
					phase = boss.phase,
					standingFootOffset = visual.bossFootOffset,
					lowestBodyBoneDepth = liveBottomOffset,
					lowestCoreBoneDepth = coreBottomOffset,
					surfaceThickness = math.max(visual.bossBoneSolePadding, 0.45),
					isAerialJump = isAerialJump,
					hasAuthoredPhaseClip = hasAuthoredPhaseClip,
					lyingHalfHeight = visual.bossLyingHalfHeight,
				})
			elseif boss.phase == "KnockedDown" or boss.phase == "Stunned" or boss.phase == "Dead" then
				local liveBottomOffset, coreBottomOffset, isTorsoCollapsed = measureAnimatedGroundSample(visual)
				rootOffsetY = BossPoseRules.resolveAnimatedGroundOffsetY(
					boss.phase,
					visual.bossFootOffset,
					visual.bossLyingHalfHeight,
					liveBottomOffset,
					coreBottomOffset,
					isTorsoCollapsed
				)
			else
				rootOffsetY = BossPoseRules.resolveAnimatedGroundOffsetY(
					boss.phase,
					visual.bossFootOffset,
					visual.bossLyingHalfHeight,
					nil,
					nil,
					false
				)
			end
		end
	end

	if visual.knockdownElapsed == nil then
		visual.knockdownLying = nil
	end

	local floorSurfaceY = readTelegraphSurfaceY(visual.layout.originY)
	local baseBossRootY = floorSurfaceY + 0.02 + visual.bossFootOffset
	visual.targetX = visual.bossX
	visual.targetY = baseBossRootY + rootOffsetY + (visual.comedyElevationY or 0)
	visual.targetZ = visual.bossZ
	visual.targetYaw = visual.bossYaw
	visual.targetPitchDeg = pitchDeg + (visual.comedyPitchDeg or 0)
	visual.targetRollDeg = rollDeg

	if visual.snapRenderPending then
		-- Respawn/reset: jump straight to the new target so the boss never glides back from its death spot.
		visual.snapRenderPending = false
		visual.render = {
			x = visual.targetX,
			y = visual.targetY,
			z = visual.targetZ,
			yaw = visual.targetYaw,
			pitchDeg = visual.targetPitchDeg,
			rollDeg = visual.targetRollDeg,
		}
		applyBossRenderTransform(visual)
	end
end

-- Runs every Heartbeat (60Hz): eases the render transform toward the 10Hz domain target.
local function renderBossTransform(visual: FloorVisual, dt: number)
	if visual.bossModel == nil or visual.bossRoot == nil then
		return
	end
	local targetX = visual.targetX
	local targetY = visual.targetY
	local targetZ = visual.targetZ
	if
		visual.leapArcStartAt ~= nil
		and visual.leapArcEndAt ~= nil
		and Workspace:GetServerTimeNow() >= visual.leapArcStartAt
	then
		local now = Workspace:GetServerTimeNow()
		if now >= visual.leapArcStartAt and now <= visual.leapArcEndAt + 0.05 then
			local dur = math.max(0.1, visual.leapArcEndAt - visual.leapArcStartAt)
			local u = math.clamp((now - visual.leapArcStartAt) / dur, 0, 1)
			targetX = visual.leapStartX + (visual.leapTargetX - visual.leapStartX) * u
			targetZ = visual.leapStartZ + (visual.leapTargetZ - visual.leapStartZ) * u
			targetY = visual.targetY + (4 * u * (1 - u) * visual.leapPeakHeight)
		elseif now > visual.leapArcEndAt + 0.05 then
			visual.leapArcStartAt = nil
			visual.leapArcEndAt = nil
		end
	elseif visual.dashStartAt ~= nil and visual.dashEndAt ~= nil then
		local now = Workspace:GetServerTimeNow()
		if now >= visual.dashStartAt and now <= visual.dashEndAt then
			local eased = BossPoseRules.computeBossDashEaseOutQuad(
				now,
				visual.dashStartAt,
				visual.dashDurationSec or BossPoseRules.BOSS_DASH_LERP_SEC
			)
			targetX, targetZ = BossPoseRules.lerpBossDash(
				visual.dashStartX,
				visual.dashStartZ,
				visual.dashEndX,
				visual.dashEndZ,
				eased
			)
		elseif now > visual.dashEndAt then
			visual.dashStartAt = nil
			visual.dashEndAt = nil
			visual.dashDurationSec = nil
		end
	end
	local targetRollDeg = visual.targetRollDeg
	if visual.knockdownElapsed ~= nil and visual.knockdownSampledAt ~= nil then
		-- Extrapolate the 10Hz phase clock so the knockdown wiggle stays smooth at render rate.
		local sinceSample = math.clamp(os.clock() - visual.knockdownSampledAt, 0, C.STEP_SEC * 2)
		local _, _, wiggleRoll = BossPoseRules.resolveSkinnedKnockdownPose(
			"KnockedDown",
			visual.bossFootOffset,
			visual.knockdownLying,
			nil,
			visual.knockdownElapsed + sinceSample,
			visual.knockdownDuration
		)
		targetRollDeg = wiggleRoll
	end
	local target: BossPoseRules.BossRenderTransform = {
		x = targetX,
		y = targetY,
		z = targetZ,
		yaw = visual.targetYaw,
		pitchDeg = visual.targetPitchDeg,
		rollDeg = targetRollDeg,
	}
	local current = visual.render
	local nextRender = BossPoseRules.stepSmoothedBossTransform(current, target, dt)
	if visual.dashStartAt ~= nil and visual.dashEndAt ~= nil then
		local dashNow = Workspace:GetServerTimeNow()
		if dashNow >= visual.dashStartAt and dashNow <= visual.dashEndAt then
			nextRender.x = targetX
			nextRender.z = targetZ
		end
	end
	if
		nextRender.x == current.x
		and nextRender.y == current.y
		and nextRender.z == current.z
		and nextRender.yaw == current.yaw
		and nextRender.pitchDeg == current.pitchDeg
		and nextRender.rollDeg == current.rollDeg
	then
		return
	end
	visual.render = nextRender
	applyBossRenderTransform(visual)
end

function Present.resetBossVisual(visual: FloorVisual)
	local current = world
	local runtime = if current ~= nil then current.floors[visual.ownerUserId] else nil
	if runtime == nil then
		return
	end
	visual.lastBossResetSeq = runtime.bossResetSeq
	visual.bossX = visual.layout.bossSpawn.x
	visual.bossZ = visual.layout.bossSpawn.z
	visual.bossYaw = C.BOSS_SPAWN_YAW
	visual.lastMovedCastSeq = -1
	visual.lastMovedDistInPattern = 0
	visual.leapArcStartAt = nil
	visual.leapArcEndAt = nil
	visual.snapRenderPending = true
	Present.cancelStage(visual)
	Present.resetPhase2(visual)
	Present.restoreBossPresentation(visual)
	Present.sendPacket(visual, {
		kind = "Reset",
		resetSeq = runtime.bossResetSeq,
		castId = runtime.bossCastSeq,
		stageId = 0,
		seq = 0,
	}, nil)
	applyBossTint(visual, "None")
	Present.presentBoss(visual, true)
	if visual.bossModel ~= nil then
		AnimationDriver.stop(visual.bossModel)
		AnimationDriver.setSpeed(visual.bossModel, 1.0)
		playBossClip(visual, visual.bossModel, "Boss_AshWyvern_Idle")
	end
	updateBossTargets(visual, 0)
	renderBossTransform(visual, 0)
end

local function refreshFloorVisual(visual: FloorVisual)
	local current = world
	if current == nil then
		return
	end
	local runtime = current.floors[visual.ownerUserId]
	if runtime == nil then
		return
	end
	if runtime.bossResetSeq ~= visual.lastBossResetSeq then
		Present.resetBossVisual(visual)
	end
	local alive = runtime.boss.phase ~= "Dead"
	applyBarrier(visual, runtime.session.barrierActive)
	Present.presentBoss(visual, alive)
	Present.reconcileBreaks(visual, runtime, alive)
	local signsVisible = not runtime.session.bossEncounterActive
	for _, gui in visual.gateSignGuis do
		if gui.Enabled ~= signsVisible then
			gui.Enabled = signsVisible
		end
	end
	local gateLabel = visual.gateStatusLabel
	if gateLabel ~= nil then
		local key = LocalizationKeys.Boss_Gate_StatusReady
		local args: { [string]: number }? = nil
		local now = os.clock()
		if runtime.boss.phase == "Dead" or runtime.bossRespawnAt ~= nil then
			key = LocalizationKeys.Boss_Phase_Respawning
			local remaining = 0
			if runtime.bossRespawnAt ~= nil then
				remaining = math.max(0, runtime.bossRespawnAt - now)
			end
			args = { sec = math.max(0, math.ceil(remaining - 1e-4)) }
		elseif runtime.session.bossEncounterActive then
			key = LocalizationKeys.Boss_Gate_StatusBattle
		end
		local text = Localization.getText(key, nil, args)
		if gateLabel.Text ~= text then
			gateLabel.Text = text
			gateLabel:SetAttribute("LocKey", key)
		end
	end
end
Present.refreshFloorVisual = refreshFloorVisual

local function occupiedFloors(): { number }
	local list: { number } = {}
	local current = world
	if current == nil then
		return list
	end
	for ownerId, runtime in current.floors do
		if countPresent(runtime.session.dungeonPlayers) > 0 then
			table.insert(list, ownerId)
		end
	end
	table.sort(list)
	return list
end

function Present.nudgeDoorwayEntrant(player: Player, layout: DungeonLayoutRules.FloorLayout)
	local root = playerRoot(player)
	local character = player.Character
	if root == nil or character == nil then
		return
	end
	local center = layout.bossArenaCenter
	local dx = root.Position.X - center.x
	local dz = root.Position.Z - center.z
	local dist = math.sqrt(dx * dx + dz * dz)
	if dist <= layout.bossArenaRadius - 3.5 or dist < 1e-3 then
		return
	end
	local y = root.Position.Y
	local eye = Vector3.new(root.Position.X - (dx / dist) * 3.5, y, root.Position.Z - (dz / dist) * 3.5)
	local spawn = layout.bossSpawn
	local look = Vector3.new(spawn.x, y, spawn.z)
	if (look - eye).Magnitude < 0.05 then
		look = Vector3.new(center.x, y, center.z)
	end
	if (look - eye).Magnitude < 0.05 then
		character:PivotTo(CFrame.new(eye))
	else
		character:PivotTo(CFrame.lookAt(eye, look))
	end
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
end

local function resolveZones()
	local current = world
	local data = dungeonData
	if current == nil or data == nil then
		return
	end
	local snapshots = {}
	for userId, ownerId in current.memberOwner do
		local player = Players:GetPlayerByUserId(userId)
		local root = if player ~= nil then playerRoot(player) else nil
		if player ~= nil and root ~= nil and isAlive(player) then
			table.insert(snapshots, {
				userId = userId,
				player = player,
				floor = ownerId,
				x = root.Position.X,
				z = root.Position.Z,
			})
		end
	end
	for _, snap in snapshots do
		if world == nil or data == nil then
			return
		end
		local runtime = world.floors[snap.floor]
		local layout = layoutFor(snap.floor)
		if runtime ~= nil and layout ~= nil then
			local center = layout.bossArenaCenter
			local dx = snap.x - center.x
			local dz = snap.z - center.z
			local outsideWall =
				not DungeonLayoutRules.containsArenaOffset(layout.bossArenaShape, dx, dz, layout.bossArenaRadius)
			local inside = DungeonLayoutRules.isInsideBossArena(snap.x, snap.z, layout)
			local inZone = runtime.session.bossZonePlayers[snap.userId] == true
			local now = os.clock()
			if inside and not inZone then
				local ok, nextWorld = DungeonRuntimeDomain.enterBossZone(world, data, snap.userId, now)
				if ok then
					world = nextWorld :: DungeonRuntimeDomain.DungeonWorldState
					Present.nudgeDoorwayEntrant(snap.player, layout)
					pushFloor(snap.floor)
					local visual = floorModels[snap.floor]
					if visual ~= nil then
						local steppedRuntime = world.floors[snap.floor]
						if steppedRuntime ~= nil and steppedRuntime.bossResetSeq ~= visual.lastBossResetSeq then
							Present.resetBossVisual(visual)
						end
						refreshFloorVisual(visual)
					end
				elseif nextWorld == "BarrierLocked" then
					local outside = DungeonLayoutRules.nearestDoorOutsidePos(snap.x, snap.z, layout)
					placeCharacter(snap.player, outside.x, outside.y, outside.z)
				end
			elseif inZone and outsideWall then
				if runtime.session.barrierActive then
					local edge = DungeonLayoutRules.clampInsideBossArena(snap.x, snap.z, layout)
					clampCharacterToArenaEdge(snap.player, edge.x, layout.bossSpawn.y, layout.originY, edge.z)
				else
					local ok, nextWorld = DungeonRuntimeDomain.leaveBossZone(world, data, snap.userId, now)
					if ok then
						world = nextWorld :: DungeonRuntimeDomain.DungeonWorldState
						pushFloor(snap.floor)
						local visual = floorModels[snap.floor]
						if visual ~= nil then
							local steppedRuntime = world.floors[snap.floor]
							if steppedRuntime ~= nil and steppedRuntime.bossResetSeq ~= visual.lastBossResetSeq then
								Present.resetBossVisual(visual)
							end
							refreshFloorVisual(visual)
						end
					end
				end
			end
		end
	end
end

local function ensureSwarm(ownerUserId: number): FieldMobDomain.FloorMobSwarmState?
	local data = dungeonData
	local current = world
	if data == nil or current == nil then
		return nil
	end
	local runtime = current.floors[ownerUserId]
	if runtime == nil or runtime.isTutorial == true then
		return nil
	end
	local sourceCfg = data.floorsByNumber[runtime.floor]
	if sourceCfg == nil then
		return nil
	end
	local floorCfg = table.clone(sourceCfg)
	floorCfg.originY = runtime.originY
	local swarm = swarms[ownerUserId]
	if swarm == nil then
		local testCount = data.tempSwarmTestCount
		if type(testCount) == "number" and testCount > 0 then
			local count = math.clamp(math.floor(testCount), 1, 150)
			local fast = math.floor(count * 0.45)
			local heavy = math.floor(count * 0.30)
			local ranged = count - fast - heavy
			local pool: { DungeonTableLoader.MobSpawnEntry } = {}
			if fast > 0 then
				table.insert(pool, { monsterId = 1, count = fast })
			end
			if heavy > 0 then
				table.insert(pool, { monsterId = 2, count = heavy })
			end
			if ranged > 0 then
				table.insert(pool, { monsterId = 3, count = ranged })
			end
			swarm = FieldMobDomain.createCustomSwarm(floorCfg, data, pool)
		else
			swarm = FieldMobDomain.createFloorSwarm(floorCfg, data)
		end
		swarms[ownerUserId] = swarm
	end
	local effectiveCount = runtime.session.fieldMobScaling.effectivePlayerCount
	local mult = floorCfg.hpMults[effectiveCount] or 1
	if swarm.hpMultiplier ~= mult then
		swarm = FieldMobDomain.syncPartyHpMultiplier(swarm, mult)
		swarms[ownerUserId] = swarm
	end
	return swarm
end

local function broadcastMobMotion(ownerUserId: number, tick: number?)
	local event = mobMotionEvent
	local swarm = swarms[ownerUserId]
	local current = world
	if event == nil or swarm == nil or current == nil then
		return
	end
	local runtime = current.floors[ownerUserId]
	if runtime == nil then
		return
	end
	local entries = FieldMobDomain.toMotionEntries(swarm, os.clock(), 0.6)
	if #entries == 0 then
		return
	end
	local stamp = Workspace:GetServerTimeNow()
	local full: { buffer }? = nil
	for userId, ownerId in current.memberOwner do
		if ownerId ~= ownerUserId then
			continue
		end
		local player = Players:GetPlayerByUserId(userId)
		if not player then
			continue
		end
		local root = playerRoot(player)
		local chunks
		if not root or not tick or tick % 6 == 0 then
			full = full or MobMotionCodec.encodeChunked(runtime.floor, stamp, entries)
			chunks = full
		else
			local pos = root.Position
			local visible = {}
			for _, entry in entries do
				if Present.fieldReplication.due(tick, pos.X, pos.Z, entry.x, entry.z, entry.state) then
					table.insert(visible, entry)
				end
			end
			chunks = MobMotionCodec.encodeChunked(runtime.floor, stamp, visible)
		end
		for _, chunk in chunks do
			event:FireClient(player, chunk)
		end
	end
end

local function stepFieldSwarm(ownerUserId: number, dt: number)
	local data = dungeonData
	local current = world
	if data == nil or current == nil then
		return
	end
	local runtime = current.floors[ownerUserId]
	if runtime == nil then
		return
	end
	local sourceCfg = data.floorsByNumber[runtime.floor]
	if sourceCfg == nil then
		return
	end
	local floorCfg = table.clone(sourceCfg)
	floorCfg.originY = runtime.originY
	local swarm = ensureSwarm(ownerUserId)
	if swarm == nil then
		return
	end
	local fieldPlayers: { FieldMobDomain.FieldPlayerInput } = {}
	for userId, ownerId in current.memberOwner do
		if ownerId == ownerUserId then
			local player = Players:GetPlayerByUserId(userId)
			local x = 0
			local z = 0
			local alive = false
			if player ~= nil then
				alive = isAlive(player) and not IdleLoopAdapter.isCarryingCage(userId)
				local root = playerRoot(player)
				if root ~= nil then
					x = root.Position.X
					z = root.Position.Z
				end
			end
			table.insert(fieldPlayers, {
				userId = userId,
				x = x,
				z = z,
				alive = alive,
			})
		end
	end
	local now = os.clock()
	local shotTime = Workspace:GetServerTimeNow()
	local nextSwarm, mobAttacks, projectileEvents = FieldMobDomain.stepSwarm(
		swarm,
		floorCfg,
		data,
		fieldPlayers,
		now,
		dt,
		function()
			return rng:NextNumber()
		end
	)
	swarms[ownerUserId] = nextSwarm
	local projectileRemote = mobProjectileEvent
	if projectileRemote ~= nil and #projectileEvents > 0 then
		local payload = Present.fieldReplication.encode(runtime.floor, shotTime, projectileEvents)
		if payload then
			for userId, ownerId in current.memberOwner do
				if ownerId == ownerUserId then
					local player = Players:GetPlayerByUserId(userId)
					if player ~= nil then
						projectileRemote:FireClient(player, payload)
					end
				end
			end
		end
	end
	for _, attack in mobAttacks do
		if not IdleLoopAdapter.isCarryingCage(attack.targetUserId) and not isInvulnerable(attack.targetUserId, now) then
			local player = Players:GetPlayerByUserId(attack.targetUserId)
			local character = if player ~= nil then player.Character else nil
			local humanoid = if character ~= nil then character:FindFirstChildOfClass("Humanoid") else nil
			if humanoid ~= nil and humanoid.Health > 0 and player ~= nil then
				local takenDamage = CheatRuntimeAdapter.resolveTakenDamage(attack.targetUserId, attack.damage)
				if takenDamage > 0 then
					local hpDamage = takePlayerDamage(player, takenDamage, true)
					if hpDamage > 0 then
						humanoid:TakeDamage(hpDamage)
						local monster = data.monstersById[attack.monsterId]
						loadCombatAdapter().notifyPlayerFieldHit(
							player,
							hpDamage,
							if monster then monster.mobWeaponId else nil
						)
					end
				end
			end
		end
	end
	local tickIndex = (Present.fieldTicks[ownerUserId] or 0) + 1
	Present.fieldTicks[ownerUserId] = tickIndex
	broadcastMobMotion(ownerUserId, tickIndex)
end

local function cancelAutoReturn(userId: number)
	local pending = autoReturnTasks[userId]
	if pending ~= nil then
		autoReturnTasks[userId] = nil
		task.cancel(pending)
	end
end

local function stepFloor(ownerUserId: number, dt: number)
	local data = dungeonData
	local current = world
	if data == nil or current == nil or current.floors[ownerUserId] == nil then
		return
	end
	local visual = ensureFloor(ownerUserId)
	local bossPos = if visual ~= nil and visual.bossRoot ~= nil then visual.bossRoot.Position else Vector3.new(0, 0, 0)
	local candidates: { DungeonRuntimeDomain.PlayerCandidateInput } = {}
	local runtime = current.floors[ownerUserId]
	for userId, present in runtime.session.bossZonePlayers do
		if present then
			local player = Players:GetPlayerByUserId(userId)
			local distance = 999
			local alive = false
			if player ~= nil then
				alive = isAlive(player) and not IdleLoopAdapter.isCarryingCage(userId)
				local root = playerRoot(player)
				if root ~= nil then
					distance = Present.horizontalDistance(root.Position, bossPos)
				end
			end
			table.insert(candidates, {
				userId = userId,
				distance = distance,
				alive = alive,
			})
		end
	end
	local comedyContext: DungeonRuntimeDomain.ComedyStepContext? = nil
	if visual ~= nil and runtime.isTutorial ~= true then
		local layout = visual.layout
		local floorCfgForComedy = data.floorsByNumber[runtime.floor]
		local doorways: { { x: number, z: number, widthStuds: number? } } = {}
		for _, door in layout.bossDoorways do
			table.insert(doorways, {
				x = door.center.x,
				z = door.center.z,
				widthStuds = door.widthStuds,
			})
		end
		local forbidden: { { x: number, z: number, radius: number } } = {}
		for _, brazier in visual.braziers do
			if type(brazier) == "table" and type(brazier.x) == "number" and type(brazier.z) == "number" then
				table.insert(forbidden, {
					x = brazier.x,
					z = brazier.z,
					radius = Present.gimmickRules.P022_WARMTH_RADIUS,
				})
			end
		end
		for _, pillar in visual.arenaPillars do
			if type(pillar) == "table" and type(pillar.x) == "number" and type(pillar.z) == "number" then
				table.insert(forbidden, {
					x = pillar.x,
					z = pillar.z,
					radius = pillar.radius or Present.gimmickRules.P058_PILLAR_RADIUS,
				})
			end
		end
		for _, hazard in visual.hazardWorld.hazards do
			if hazard.isSafeArea ~= true and hazard.geometry.shape ~= "ExpandingJumpRing" then
				local hazardRadius = hazard.geometry.radius or hazard.geometry.outerRadius or 12
				table.insert(forbidden, {
					x = hazard.originX,
					z = hazard.originZ,
					radius = math.min(24, hazardRadius),
				})
			end
		end
		local aimUserId = runtime.bossMainTargetUserId or runtime.bossTargetUserId
		local aimPos = if aimUserId ~= nil then Present.targetPosition(aimUserId) else nil
		if aimPos == nil and #candidates > 0 then
			aimPos = Present.targetPosition(candidates[1].userId)
		end
		local playerSamples: { { userId: number, x: number, z: number, alive: boolean? } } = {}
		for _, cand in candidates do
			local pos = Present.targetPosition(cand.userId)
			if pos ~= nil then
				table.insert(playerSamples, {
					userId = cand.userId,
					x = pos.X,
					z = pos.Z,
					alive = cand.alive ~= false,
				})
			end
		end
		comedyContext = {
			bossX = visual.bossX,
			bossZ = visual.bossZ,
			arenaCenterX = layout.bossArenaCenter.x,
			arenaCenterZ = layout.bossArenaCenter.z,
			arenaRadius = layout.bossArenaRadius,
			bossScale = if floorCfgForComedy ~= nil then floorCfgForComedy.bossScale else nil,
			doorways = doorways,
			forbiddenCircles = forbidden,
			aimTargetX = if aimPos ~= nil then aimPos.X else nil,
			aimTargetZ = if aimPos ~= nil then aimPos.Z else nil,
			players = playerSamples,
			safeArenaRadius = Present.resolveEffectiveArenaRadius(
				visual,
				runtime,
				floorCfgForComedy,
				Workspace:GetServerTimeNow()
			),
			activeGroundHazards = Present.collectActiveGroundHazards(visual),
		}
	end
	local now = os.clock()
	local nextWorld, events = DungeonRuntimeDomain.stepFloor(current, data, ownerUserId, now, dt, candidates, function()
		return rng:NextNumber()
	end, comedyContext)
	world = nextWorld
	for _, event in events do
		if event.kind == "ClearReturnExpired" then
			local dissolved, ejected = DungeonRuntimeDomain.dissolveInstance(world, ownerUserId)
			world = dissolved
			for _, userId in ejected do
				cancelAutoReturn(userId)
				pendingRespawn[userId] = nil
				local player = Players:GetPlayerByUserId(userId)
				if player ~= nil then
					Present.reviveInvulnUntil[userId] = nil
					player:SetAttribute("BossReviveInvulnUntilServer", 0)
					Present.restoreFromDowned(player, true)
					Present.clearShrineBuff(player)
					placeLobbyReturn(player)
					setActiveFloor(player, 0)
				end
			end
			Present.releaseInstance(ownerUserId)
			Present.syncRoster()
			return
		elseif event.kind == "PlayerAutoRevivedOutside" and event.targetUserId ~= nil then
			local autoPlayer = Players:GetPlayerByUserId(event.targetUserId)
			if autoPlayer ~= nil then
				Present.reviveInvulnUntil[autoPlayer.UserId] = nil
				autoPlayer:SetAttribute("BossReviveInvulnUntilServer", 0)
				Present.restoreFromDowned(autoPlayer, true)
				if visual ~= nil then
					local entrance = visual.layout.bossEntrance
					placeFacingNorth(autoPlayer, entrance.x, entrance.y, entrance.z)
				end
			end
		elseif event.kind == "BossTimerExpired" and event.ejectedUserIds ~= nil then
			for _, ejectedId in event.ejectedUserIds do
				local ejectedPlayer = Players:GetPlayerByUserId(ejectedId)
				if ejectedPlayer ~= nil then
					-- `runtime` is the pre-step snapshot, so it still holds the HP from before the reset.
					Present.recordTimeoutNotice(ejectedId, runtime.boss.hp, runtime.boss.maxHp)
					Present.reviveInvulnUntil[ejectedId] = nil
					ejectedPlayer:SetAttribute("BossReviveInvulnUntilServer", 0)
					Present.restoreFromDowned(ejectedPlayer, true)
					if visual ~= nil then
						local entrance = visual.layout.bossEntrance
						placeFacingNorth(ejectedPlayer, entrance.x, entrance.y, entrance.z)
					end
				end
			end
		end
	end
	if visual ~= nil then
		local steppedRuntime = world.floors[ownerUserId]
		if steppedRuntime ~= nil and steppedRuntime.bossResetSeq ~= visual.lastBossResetSeq then
			Present.resetBossVisual(visual)
		elseif steppedRuntime ~= nil and runtime.boss.phase == "Recovery" and steppedRuntime.boss.phase == "Idle" then
			local prevPattern = runtime.boss.activePattern
			visual.turnLockedUntil = now
				+ BossCombatFSM.computePostRecoveryTurnDelay(
					if prevPattern ~= nil then prevPattern.patternCategory else nil,
					Present.brokenPartFlags(steppedRuntime.boss).Tail == true
				)
		end
		if steppedRuntime ~= nil and steppedRuntime.boss.phase ~= "KnockedDown" then
			visual.tailBreakGroggy = nil
		end
		for _, event in events do
			Present.applyStepEvent(visual, event, now)
		end
		Present.stepStage(visual)
		updateBossTargets(visual, dt)
		Present.applyDeathAnimSpeed(visual, now)
		refreshFloorVisual(visual)
	end
	if #events > 0 then
		pushFloor(ownerUserId)
	end
	stepFieldSwarm(ownerUserId, dt)
end

local function onDied(player: Player)
	Present.admission.cancel(player)
	Present.reviveInvulnUntil[player.UserId] = nil
	Present.savedMovement[player.UserId] = nil
	player:SetAttribute("BossDowned", false)
	player:SetAttribute("BossReviveInvulnUntilServer", 0)
	local data = dungeonData
	local current = world
	if data == nil or current == nil then
		return
	end
	local floorNumber = current.playerFloor[player.UserId]
	local ownerId = current.memberOwner[player.UserId]
	if floorNumber == nil or ownerId == nil then
		return
	end
	local runtime = current.floors[ownerId]
	local tutorialDeath = runtime ~= nil and runtime.isTutorial == true
	local nextWorld, destination = DungeonRuntimeDomain.onPlayerDeath(current, data, player.UserId, os.clock())
	world = nextWorld
	if tutorialDeath then
		pendingRespawn[player.UserId] = {
			floor = 1,
			ownerUserId = ownerId,
			destination = "TutorialStart",
		}
	elseif destination ~= nil then
		pendingRespawn[player.UserId] = {
			floor = floorNumber,
			ownerUserId = ownerId,
			destination = destination,
		}
	end
	local visual = floorModels[ownerId]
	if visual ~= nil then
		local steppedRuntime = world.floors[ownerId]
		if steppedRuntime ~= nil and steppedRuntime.bossResetSeq ~= visual.lastBossResetSeq then
			Present.resetBossVisual(visual)
		end
		refreshFloorVisual(visual)
	end
	pushFloor(ownerId)
end

local function hookDied(player: Player, character: Model)
	local previous = deathConnections[player.UserId]
	if previous ~= nil then
		previous:Disconnect()
		deathConnections[player.UserId] = nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil then
		return
	end
	deathConnections[player.UserId] = humanoid.Died:Connect(function()
		onDied(player)
	end)
end

local function onCharacterAdded(player: Player, character: Model)
	task.defer(function()
		if player.Parent ~= Players or player.Character ~= character or character.Parent == nil then
			return
		end
		hookDied(player, character)
		Present.forgetStageViewer(player.UserId)
		local pending = pendingRespawn[player.UserId]
		local current = world
		if pending == nil or current == nil or current.playerFloor[player.UserId] ~= pending.floor then
			pendingRespawn[player.UserId] = nil
			return
		end
		local ok, root = pcall(function()
			return character:WaitForChild("HumanoidRootPart", 8)
		end)
		if
			not ok
			or root == nil
			or not root:IsA("BasePart")
			or player.Parent ~= Players
			or player.Character ~= character
			or pendingRespawn[player.UserId] ~= pending
		then
			return
		end
		local visual = floorModels[pending.ownerUserId]
		local layout = if visual ~= nil then visual.layout else nil
		if layout == nil or world == nil or world.playerFloor[player.UserId] ~= pending.floor then
			pendingRespawn[player.UserId] = nil
			return
		end
		local point = if pending.destination == "BossEntrance" then layout.bossEntrance else layout.dungeonEntrance
		local origin = Vector3.new(point.x, point.y, point.z)
		character:PivotTo(CFrame.lookAt(origin, origin + Vector3.new(0, 0, -1)))
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		if pending.destination == "TutorialStart" then
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			if humanoid ~= nil then
				humanoid.Health = humanoid.MaxHealth
			end
		end
		pendingRespawn[player.UserId] = nil
	end)
end

local function watchPlayer(player: Player)
	if characterConnections[player.UserId] ~= nil then
		return
	end
	Present.clearShrineBuff(player)
	setActiveFloor(player, 0)
	characterConnections[player.UserId] = player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	if player.Character ~= nil then
		onCharacterAdded(player, player.Character)
	end
end

local function forgetPlayer(player: Player)
	Present.admission.forget(player)
	local userId = player.UserId
	Present.reviveInvulnUntil[userId] = nil
	Present.savedMovement[userId] = nil
	Present.reviveSeqByUser[userId] = nil
	Present.timeoutNoticeByUser[userId] = nil
	Present.clearShrineBuff(player)
	cancelAutoReturn(userId)
	local data = dungeonData
	local current = world
	if data ~= nil and current ~= nil and current.playerFloor[userId] ~= nil then
		local ownerId = current.memberOwner[userId]
		world = DungeonRuntimeDomain.leaveFloor(current, data, userId, os.clock())
		if ownerId ~= nil and world.floors[ownerId] == nil then
			Present.releaseInstance(ownerId)
		end
		Present.syncRoster()
	end
	pendingRespawn[userId] = nil
	local deathConn = deathConnections[userId]
	if deathConn ~= nil then
		deathConn:Disconnect()
		deathConnections[userId] = nil
	end
	local characterConn = characterConnections[userId]
	if characterConn ~= nil then
		characterConn:Disconnect()
		characterConnections[userId] = nil
	end
	setActiveFloor(player, 0)
	if requestGate ~= nil then
		requestGate:forget(userId)
	end
end

-- Recompute a prospective world on domain copies before and after preloading.
function Present.planAdmission(
	player: Player,
	floorNumber: number,
	owner: number?,
	mode: DungeonTableLoader.DungeonEntryMode?
): (DungeonRuntimeDomain.DungeonWorldState?, { number })
	local current = world
	local data = dungeonData
	local uid = player.UserId
	local ejected: { number } = {}
	if
		not current
		or not data
		or not data.floorsByNumber[floorNumber]
		or player.Parent ~= Players
		or player:GetAttribute("BossDowned") == true
		or IdleLoopAdapter.needsTutorial(uid)
		or not IdleLoopAdapter.canEnterDungeon(uid)
		or IdleLoopAdapter.hasEquipInventoryOverflow(uid)
	then
		return nil, ejected
	end
	local previous = current.memberOwner[uid]
	local now = os.clock()
	local level = IdleLoopAdapter.getHunterLevel(uid)
	local cleared = IdleLoopAdapter.getHighestClearedFloor(uid)
	if owner then
		local target = current.floors[owner]
		if not target or target.floor ~= floorNumber or target.isTutorial or previous == owner then
			return nil, ejected
		end
		if previous then
			current = DungeonRuntimeDomain.leaveFloor(current, data, uid, now)
		end
		local ok, nextWorld = DungeonRuntimeDomain.joinInstance(current, data, uid, owner, level, now, cleared)
		if ok and type(nextWorld) == "table" then
			return nextWorld, ejected
		end
	else
		local slot = IdleLoopAdapter.getSlotIndex(uid)
		if not slot then
			return nil, ejected
		end
		local owned = current.floors[uid]
		if owned and owned.floor == floorNumber and previous == uid then
			return nil, ejected
		end
		if owned and owned.floor ~= floorNumber then
			current, ejected = DungeonRuntimeDomain.dissolveInstance(current, uid)
		end
		if previous and previous ~= uid then
			current = DungeonRuntimeDomain.leaveFloor(current, data, uid, now)
		end
		local ok, nextWorld =
			DungeonRuntimeDomain.createInstance(current, data, uid, slot, floorNumber, level, now, mode, cleared)
		if ok and type(nextWorld) == "table" then
			return nextWorld, ejected
		end
	end
	return nil, ejected
end

local function tryEnter(
	player: Player,
	floorNumber: number,
	joinOwnerUserId: number?,
	entryMode: DungeonTableLoader.DungeonEntryMode?
)
	local uid = player.UserId
	local data = dungeonData
	if not data or not world or not Present.planAdmission(player, floorNumber, joinOwnerUserId, entryMode) then
		pushSync(player, false)
		return
	end
	local owner = joinOwnerUserId or uid
	local target = floorModels[owner]
	local originalOwner = world.memberOwner[uid]
	local character = player.Character
	Present.admission.stage(player, data, floorNumber, function()
		local current = world
		if
			not current
			or current.memberOwner[uid] ~= originalOwner
			or floorModels[owner] ~= target
			or not character
			or player.Character ~= character
		then
			return false
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 or not character:FindFirstChild("HumanoidRootPart") then
			return false
		end
		local nextWorld, ejected = Present.planAdmission(player, floorNumber, joinOwnerUserId, entryMode)
		if not nextWorld then
			pushSync(player, false)
			return false
		end
		cancelAutoReturn(uid)
		Present.forgetStageViewer(uid)
		local owned = current.floors[uid]
		world = nextWorld
		if not joinOwnerUserId and owned and owned.floor ~= floorNumber then
			Present.releaseInstance(uid)
			for _, id in ejected do
				local other = Players:GetPlayerByUserId(id)
				if other and id ~= uid then
					Present.clearShrineBuff(other)
					setActiveFloor(other, 0)
					placeLobbyReturn(other)
				end
			end
		end
		if originalOwner and not nextWorld.floors[originalOwner] then
			Present.releaseInstance(originalOwner)
		end
		pendingRespawn[uid] = nil
		Present.clearShrineBuff(player)
		local visual = ensureFloor(owner)
		if not visual then
			world = DungeonRuntimeDomain.leaveFloor(nextWorld, data, uid, os.clock())
			setActiveFloor(player, 0)
			placeLobbyReturn(player)
			Present.syncRoster()
			return false
		end
		local entrance = visual.layout.dungeonEntrance
		placeFacingNorth(player, entrance.x, entrance.y, entrance.z)
		ensureSwarm(owner)
		broadcastMobMotion(owner)
		setActiveFloor(player, floorNumber)
		Present.syncRoster()
		return true
	end)
end

local function tryLeave(player: Player)
	Present.admission.cancel(player)
	local userId = player.UserId
	cancelAutoReturn(userId)
	local data = dungeonData
	local current = world
	if data == nil or current == nil then
		return
	end
	local ownerId = current.memberOwner[userId]
	if ownerId == nil then
		return
	end
	Present.reviveInvulnUntil[userId] = nil
	player:SetAttribute("BossReviveInvulnUntilServer", 0)
	Present.restoreFromDowned(player, true)
	Present.clearShrineBuff(player)
	world = DungeonRuntimeDomain.leaveFloor(current, data, userId, os.clock())
	pendingRespawn[userId] = nil
	if world.floors[ownerId] == nil then
		Present.releaseInstance(ownerId)
	else
		local visual = floorModels[ownerId]
		if visual ~= nil then
			local steppedRuntime = world.floors[ownerId]
			if steppedRuntime ~= nil and steppedRuntime.bossResetSeq ~= visual.lastBossResetSeq then
				Present.resetBossVisual(visual)
			end
			refreshFloorVisual(visual)
		end
	end
	placeLobbyReturn(player)
	setActiveFloor(player, 0)
	Present.syncRoster()
end

returnToLobby = tryLeave

local function readFloor(value: unknown): number?
	if type(value) ~= "number" or value ~= value or value <= 0 or value >= math.huge or value ~= math.floor(value) then
		return nil
	end
	return value
end

local function readUserId(value: unknown): number?
	if
		type(value) ~= "number"
		or value ~= value
		or value == 0
		or value <= -math.huge
		or value >= math.huge
		or value ~= math.floor(value)
	then
		return nil
	end
	return value
end

local function onDungeonAction(player: Player, action: unknown, payload: unknown)
	if player.Parent == nil or type(action) ~= "string" or requestGate == nil then
		return
	end
	if requestGate:check(player.UserId, action) ~= true then
		return
	end
	local body = if type(payload) == "table" then payload :: { [string]: any } else {}
	if action == "EnterFloor" or action == "CreateFloor" then
		local floorNumber = readFloor(body.floor)
		if floorNumber ~= nil then
			local entryMode: DungeonTableLoader.DungeonEntryMode? = nil
			if body.entryMode == "Solo" then
				entryMode = "Solo"
			elseif body.entryMode == "Party" then
				entryMode = "Party"
			end
			tryEnter(player, floorNumber, nil, entryMode)
		end
	elseif action == "OpenToParty" then
		local data = dungeonData
		local current = world
		if data ~= nil and current ~= nil then
			local ok, nextWorld = DungeonRuntimeDomain.openInstanceToParty(current, data, player.UserId)
			if ok and type(nextWorld) == "table" then
				world = nextWorld :: DungeonRuntimeDomain.DungeonWorldState
				Present.syncRoster()
			end
		end
	elseif action == "JoinFloor" then
		local floorNumber = readFloor(body.floor)
		local ownerUserId = readUserId(body.ownerUserId)
		if floorNumber ~= nil and ownerUserId ~= nil then
			tryEnter(player, floorNumber, ownerUserId)
		end
	elseif action == "LeaveFloor" then
		tryLeave(player)
	elseif action == "ReviveInDungeon" then
		Present.tryReviveInDungeon(player)
	elseif action == "ReviveOutside" then
		Present.tryReviveOutside(player)
	elseif action == "RequestSync" then
		Present.forgetStageViewer(player.UserId)
		pushSync(player, false)
	end
end

local function attachPortal(boot: LobbyWhiteboxAdapter.LobbyBoot)
	local portal = boot.folder:FindFirstChild("Lobby_DungeonPortal", true)
	local pit = if portal ~= nil then portal:FindFirstChild("PortalPit", true) else nil
	if pit == nil or not pit:IsA("BasePart") then
		warn("[Dungeon] Lobby_DungeonPortal.PortalPit missing")
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "EnterDungeonPrompt"
	prompt.ActionText = Localization.getText(LocalizationKeys.Prompt_EnterDungeon)
	prompt.ObjectText = Localization.getText(LocalizationKeys.Lobby_DungeonPortal_Name)
	prompt:SetAttribute("LocActionKey", LocalizationKeys.Prompt_EnterDungeon)
	prompt:SetAttribute("LocObjectKey", LocalizationKeys.Lobby_DungeonPortal_Name)
	prompt.MaxActivationDistance = 26
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Parent = pit
	promptConnection = prompt.Triggered:Connect(function(player: Player)
		if player.Parent ~= nil then
			pushSync(player, true)
		end
	end)
end

-- Closest BasePart tagged with `partId` to `from` (several parts can share one BreakPartId, e.g. both legs).
local function nearestBreakPart(visual: FloorVisual, partId: string, from: Vector3?): BasePart?
	local entries = visual.breakParts[partId]
	if entries == nil then
		return nil
	end
	local best: BasePart? = nil
	local bestDistSq = math.huge
	for _, entry in entries do
		if entry.part.Parent ~= nil then
			if from == nil then
				return entry.part
			end
			local delta = entry.part.Position - from
			local distSq = delta:Dot(delta)
			if best == nil or distSq < bestDistSq then
				best = entry.part
				bestDistSq = distSq
			end
		end
	end
	return best
end

local function broadcastHit(
	player: Player,
	cmd: PlayerBossHit,
	outcome: DungeonRuntimeDomain.BossHitOutcome,
	visual: FloorVisual?,
	isWeakPoint: boolean
)
	local remote = hitBroadcast()
	if remote == nil then
		return
	end
	local root = playerRoot(player)
	local pos = Vector3.zero
	local hasExactContact = cmd.contactPos ~= nil
	if cmd.contactPos ~= nil then
		pos = cmd.contactPos
	elseif visual ~= nil and visual.bossRoot ~= nil then
		pos = visual.bossRoot.Position
	end
	if not hasExactContact and cmd.partId ~= nil and visual ~= nil then
		local struck = nearestBreakPart(visual, cmd.partId, if root ~= nil then root.Position else nil)
		if struck ~= nil then
			pos = struck.Position
		end
	end
	local flat = Vector3.new(0, 0, -1)
	if root ~= nil then
		flat = Vector3.new(pos.X - root.Position.X, 0, pos.Z - root.Position.Z)
		if flat.Magnitude < 1e-3 then
			flat = Vector3.new(0, 0, -1)
		else
			flat = flat.Unit
		end
	end
	remote:FireAllClients({
		attackerUserId = player.UserId,
		x = pos.X,
		y = if hasExactContact then pos.Y + 0.4 else pos.Y + 2.4,
		z = pos.Z,
		fx = flat.X,
		fz = flat.Z,
		damage = outcome.appliedHpDamage,
		isCritical = cmd.isCritical,
		evaded = false,
		moveSlot = cmd.moveSlot,
		hitstopSec = cmd.hitstopSec,
		cameraShakePreset = cmd.cameraShakePreset,
		partId = cmd.partId,
		isWeakPoint = isWeakPoint,
		isBurstWindow = cmd.isBurstWindow == true,
		isWeakTail = cmd.isWeakTail == true and isWeakPoint,
		isMaxChargeOrSpecial = cmd.isMaxChargeOrSpecial == true,
		skillBonusTag = cmd.skillBonusTag,
		brokenPartId = outcome.brokenPartId,
		fullChargeBuffTriggered = cmd.fullChargeBuffTriggered == true,
		fullChargeBuffMult = cmd.fullChargeBuffMult,
		isOverdriveFinish = cmd.isOverdriveFinish == true,
		triggeredPartBreakStagger = outcome.triggeredPartBreakStagger,
		triggeredFlinch = outcome.triggeredFlinch,
		bossKilled = outcome.bossKilled == true,
	})
end

local function bossWorldPosition(floorNumber: number): (number, number, number)
	local visual = floorModels[floorNumber]
	if visual ~= nil and visual.bossRoot ~= nil then
		local pos = visual.bossRoot.Position
		return pos.X, pos.Y, pos.Z
	end
	local layout = layoutFor(floorNumber)
	if layout ~= nil then
		return layout.bossSpawn.x, layout.bossSpawn.y, layout.bossSpawn.z
	end
	return 0, 0, 0
end

function DungeonRuntimeAdapter.getPlayerFloor(userId: number): number?
	local current = world
	if current == nil then
		return nil
	end
	return current.playerFloor[userId]
end

function DungeonRuntimeAdapter.applyPlayerMobCleave(player: Player, cmd: PlayerMobCleave): (number, number)
	if IdleLoopAdapter.isCarryingCage(player.UserId) then
		return 0, 0
	end
	local data = dungeonData
	local current = world
	if data == nil or current == nil then
		return 0, 0
	end
	local ownerId = current.memberOwner[player.UserId]
	local floorNumber = current.playerFloor[player.UserId]
	if ownerId == nil or floorNumber == nil then
		return 0, 0
	end
	local sourceCfg = data.floorsByNumber[floorNumber]
	local runtime = current.floors[ownerId]
	if sourceCfg == nil or runtime == nil then
		return 0, 0
	end
	local floorCfg = table.clone(sourceCfg)
	floorCfg.originY = runtime.originY
	local flowerVisual = floorModels[ownerId]
	if flowerVisual ~= nil then
		Present.applyMeleeGimmickHits(
			flowerVisual,
			runtime,
			player,
			cmd.attackerX,
			cmd.attackerZ,
			cmd.dirX,
			cmd.dirZ,
			cmd.range,
			cmd.damage,
			cmd.weaponType,
			cmd.moveSlot
		)
	end
	local swarm = ensureSwarm(ownerId)
	if swarm == nil then
		return 0, 0
	end
	local outcome = FieldMobDomain.applyPlayerCleave(
		swarm,
		floorCfg,
		data,
		{
			userId = player.UserId,
			attackerX = cmd.attackerX,
			attackerZ = cmd.attackerZ,
			dirX = cmd.dirX,
			dirZ = cmd.dirZ,
			range = cmd.range,
			halfAngleDeg = cmd.halfAngleDeg,
			damage = cmd.damage,
			eliteDamageMult = cmd.eliteDamageMult,
			maxTargets = cmd.maxTargets,
		},
		os.clock(),
		function()
			return rng:NextNumber()
		end
	)
	swarms[ownerId] = outcome.nextSwarm
	if #outcome.hits == 0 then
		return 0, 0
	end

	local remote = hitBroadcast()
	local anchor: FieldMobDomain.MobHitEntry? = nil
	for _, hit in outcome.hits do
		if anchor == nil and hit.killed then
			anchor = hit
		end
		if remote ~= nil then
			remote:FireAllClients({
				attackerUserId = player.UserId,
				x = hit.x,
				y = hit.y + 2.2,
				z = hit.z,
				fx = cmd.dirX,
				fz = cmd.dirZ,
				damage = hit.appliedDamage,
				isCritical = cmd.isCritical,
				evaded = false,
				moveSlot = cmd.moveSlot,
				hitstopSec = cmd.hitstopSec,
				cameraShakePreset = cmd.cameraShakePreset,
				isFieldMob = true,
				fullChargeBuffTriggered = cmd.fullChargeBuffTriggered == true,
				fullChargeBuffMult = cmd.fullChargeBuffMult,
				isOverdriveFinish = cmd.isOverdriveFinish == true,
			})
		end
	end

	if outcome.killedCount > 0 then
		local monetization = require(ReplicatedStorage.Shared.Rules.MonetizationRules)
		local playerProfile = IdleLoopAdapter.getProfile(player.UserId)
		local unixNow = os.time()
		local expMult = if playerProfile ~= nil
			then monetization.getTotalExpMultiplier(
				playerProfile.expPassTier,
				playerProfile.monthlyBoostExpiresAt,
				unixNow
			)
			else 1
		local eliteDropMult = if playerProfile ~= nil
			then monetization.getEliteBossDropMultiplier(playerProfile.monthlyBoostExpiresAt, unixNow)
			else 1
		local boostedExp = outcome.totalHunterExp * expMult
		EquipmentRuntimeAdapter.grantHunterExp(player.UserId, boostedExp)
		if outcome.totalGoldDrop > 0 then
			IdleLoopAdapter.grantGold(player.UserId, outcome.totalGoldDrop)
		end
		local eliteKills = 0
		for _, hit in outcome.hits do
			if hit.killed and hit.isElite == true then
				eliteKills += 1
			end
		end
		local finalMatDrops = outcome.droppedItems
		if #outcome.droppedItems > 0 then
			if eliteKills > 0 and eliteDropMult > 1 then
				local doubled: { FieldMobDomain.ItemDrop } = {}
				for _, item in outcome.droppedItems do
					table.insert(doubled, {
						itemId = item.itemId,
						count = item.count * eliteDropMult,
					})
				end
				finalMatDrops = doubled
			end
			EquipmentRuntimeAdapter.grantMaterials(player.UserId, finalMatDrops)
		end
		local placedEggIds: { number } = {}
		local penFullEggIds: { number } = {}
		for _, eggId in outcome.droppedEggIds do
			if IdleLoopAdapter.grantDroppedEgg(player.UserId, eggId) then
				table.insert(placedEggIds, eggId)
			else
				table.insert(penFullEggIds, eggId)
			end
		end
		-- Only left-lane Mid-Bosses (Elites) and floor Bosses drop gear/items; normal field mobs grant EXP + Gold only.
		local droppedGear: { EquipmentRuntimeAdapter.GrantedGearDrop } = {}
		local equipInventoryFull = false
		if eliteKills > 0 then
			local perElite = data.eliteEquipDropCount
			local eliteRolls = eliteKills
			if type(perElite) == "number" and perElite == perElite and perElite > 0 and perElite < math.huge then
				eliteRolls = math.floor(eliteKills * perElite)
			end
			local eliteGear, eliteFull =
				EquipmentRuntimeAdapter.grantEliteDrops(player.UserId, floorNumber, eliteRolls * eliteDropMult)
			for _, drop in eliteGear do
				table.insert(droppedGear, drop)
			end
			if eliteFull then
				equipInventoryFull = true
			end
		end
		if #droppedGear > 0 then
			local playerName = if player.DisplayName ~= "" then player.DisplayName else player.Name
			broadcastBossDropsToLobby(playerName, floorNumber, droppedGear, {}, {})
		end
		local loot = fieldLootEvent
		if loot ~= nil and anchor ~= nil then
			local payload: { [string]: any } = {
				x = anchor.x,
				y = anchor.y,
				z = anchor.z,
				hunterExp = boostedExp,
				placedEggIds = placedEggIds,
				penFullEggIds = penFullEggIds,
				items = finalMatDrops,
				droppedGear = droppedGear,
				equipInventoryFull = equipInventoryFull,
			}
			if outcome.totalGoldDrop > 0 then
				payload.gold = outcome.totalGoldDrop
			end
			loot:FireClient(player, payload)
		end
	end

	broadcastMobMotion(ownerId)
	local totalHpLost = outcome.totalHpLost
	if type(totalHpLost) ~= "number" or totalHpLost ~= totalHpLost or totalHpLost < 0 or totalHpLost >= math.huge then
		totalHpLost = 0
	end
	return outcome.killedCount, totalHpLost
end

function DungeonRuntimeAdapter.getBossHitTarget(
	userId: number,
	partId: string?,
	attackerPos: Vector3?,
	aim: Vector3?
): BossHitTarget?
	if IdleLoopAdapter.isCarryingCage(userId) then
		return nil
	end
	local current = world
	if current == nil then
		return nil
	end
	local ownerId = current.memberOwner[userId]
	if ownerId == nil then
		return nil
	end
	local runtime = current.floors[ownerId]
	local visual = floorModels[ownerId]
	if runtime == nil or visual == nil or visual.bossRoot == nil or runtime.boss.phase == "Dead" then
		return nil
	end
	local hitPos = visual.bossRoot.Position
	if partId ~= nil then
		-- Validate against whichever tagged part (e.g. LegL vs LegR) is actually closest to the attacker.
		local struck = nearestBreakPart(visual, partId, attackerPos)
		if partId == "Tail" then
			local tail = runtime.boss.parts.Tail
			local function vec(p: Vector3): BossHitboxRules.Vec3
				return { x = p.X, y = p.Y, z = p.Z }
			end
			if
				struck == nil
				or tail == nil
				or tail.broken
				or attackerPos == nil
				or aim == nil
				or not BossHitboxRules.canStrikeTail(
					vec(attackerPos),
					vec(hitPos),
					vec(visual.bossRoot.CFrame.LookVector),
					vec(struck.Position),
					vec(aim),
					runtime.boss.phase == "KnockedDown"
				)
			then
				-- Revalidate ordinary body reach before consuming a hit or granting any rewards.
				partId = nil
				struck = nil
			end
		end
		if struck ~= nil then
			hitPos = struck.Position
		end
	end
	-- Same boss-side multiplier applyPlayerBossHit will apply, so callers can cap their own bonus.
	local damageState = BossCombatFSM.resolveDamageState(runtime.boss)
	local isGroggy = damageState == "GroggyExpose"
	local nowServer = Workspace:GetServerTimeNow()
	local combined = Present.justDodge.resolveBossDamageMult(visual.bossVulnUntil, nowServer, isGroggy)
	if isGroggy then
		combined = combined / Present.justDodge.GROGGY_DAMAGE_MULT * Present.gimmickRules.GROGGY_EXPOSE_DAMAGE_MULT
	end
	local runtimePart = if partId ~= nil then runtime.boss.parts[partId] else nil
	return {
		floor = runtime.floor,
		resolvedPartId = partId,
		pos = visual.bossRoot.Position,
		hitPos = hitPos,
		phase = runtime.boss.phase,
		damageState = damageState,
		partBroken = runtimePart == nil or runtimePart.broken == true,
		externalDamageMult = Present.gimmickRules.resolveCombinedVulnerabilityMult(
			combined,
			Present.gimmickRules.resolveBossWeakenMult(visual.bossWeakenUntil, nowServer, visual.bossWeakenMult)
		),
		bossRadius = C.BOSS_HIT_RADIUS
			* (if visual.bossModel then visual.bossModel:GetAttribute("BossScale") or 1 else 1),
	}
end

function broadcastBossDropsToLobby(
	playerName: string,
	floorNumber: number,
	gear: { EquipmentRuntimeAdapter.GrantedGearDrop },
	cageEggIds: { number },
	items: { FieldMobDomain.ItemDrop }
)
	local remote = lobbyDropBroadcastEvent
	if remote == nil then
		return
	end
	local candidates: { LobbyBroadcastRules.DropBroadcastCandidate } = {}
	local function addCandidate(kind: LobbyBroadcastRules.DropKind, nameKey: string?, gradeId: number)
		if nameKey ~= nil then
			table.insert(candidates, {
				playerName = playerName,
				dropKind = kind,
				itemNameKey = nameKey,
				gradeId = gradeId,
				floorNumber = floorNumber,
			})
		end
	end

	for _, drop in gear do
		local nameKey = drop.nameKey
		if (nameKey == nil or nameKey == "") and drop.category == "Accessory" then
			nameKey = accessoryNameKeys[drop.templateId]
		end
		addCandidate(drop.category, nameKey, drop.gradeId)
	end
	for _, eggId in cageEggIds do
		local entry = cagePresentation[eggId]
		if entry ~= nil then
			addCandidate("CaptureCage", entry.nameKey, entry.gradeId)
		end
	end
	for _, item in items do
		local entry = itemPresentation[item.itemId]
		if entry ~= nil then
			addCandidate("Item", entry.nameKey, entry.gradeId)
		end
	end
	local entries = LobbyBroadcastRules.buildBroadcasts(candidates, broadcastMinGrade)
	if #entries == 0 then
		return
	end
	local connected = Players:GetPlayers()
	for _, entry in entries do
		for _, lobbyPlayer in connected do
			local current = world
			if lobbyPlayer.Parent == Players and (current == nil or current.playerFloor[lobbyPlayer.UserId] == nil) then
				remote:FireClient(lobbyPlayer, entry)
			end
		end
	end
end

function DungeonRuntimeAdapter.applyPlayerBossHit(
	player: Player,
	cmd: PlayerBossHit
): (boolean, number, {
	grantHitRewards: boolean,
	damageState: string,
	reflectedDamage: number,
}?)
	if IdleLoopAdapter.isCarryingCage(player.UserId) then
		return false, 0, nil
	end
	local data = dungeonData
	local current = world
	if data == nil or current == nil then
		return false, 0, nil
	end
	local ownerId = current.memberOwner[player.UserId]
	local floorNumber = current.playerFloor[player.UserId]
	if ownerId == nil or floorNumber == nil then
		return false, 0, nil
	end
	-- Weak point = the struck part's active multiplier (post-break if already broken) is at least 1.25x.
	local isWeakPoint = false
	local floorCfgForHit = data.floorsByNumber[floorNumber]
	local runtimeForHit = current.floors[ownerId]
	if cmd.partId ~= nil and floorCfgForHit ~= nil and runtimeForHit ~= nil then
		local hitBossId = resolveRuntimeBossMonsterId(data, floorCfgForHit, runtimeForHit.isTutorial)
		local partList = data.bossPartsByMonsterId[hitBossId]
		local runtimePart = runtimeForHit.boss.parts[cmd.partId]
		local alreadyBroken = runtimePart ~= nil and runtimePart.broken == true
		for _, partConfig in partList or {} do
			if partConfig.breakPartId == cmd.partId then
				local mult = partConfig.hitZoneMult
				if alreadyBroken and partConfig.brokenHitZoneMult ~= nil then
					mult = partConfig.brokenHitZoneMult
				end
				isWeakPoint = mult >= C.WEAK_POINT_MIN_MULT
				break
			end
		end
	end
	local damage = cmd.damage
	local vulnVisual = floorModels[ownerId]
	if vulnVisual ~= nil and runtimeForHit ~= nil then
		local nowServer = Workspace:GetServerTimeNow()
		local isGroggy = BossCombatFSM.resolveDamageState(runtimeForHit.boss) == "GroggyExpose"
		local combined = Present.justDodge.resolveBossDamageMult(vulnVisual.bossVulnUntil, nowServer, isGroggy)
		-- The FSM applies the groggy bonus itself, so only the extra share is multiplied here.
		damage *= combined / (if isGroggy then Present.justDodge.GROGGY_DAMAGE_MULT else 1.0)
		local weakenMult =
			Present.gimmickRules.resolveBossWeakenMult(vulnVisual.bossWeakenUntil, nowServer, vulnVisual.bossWeakenMult)
		damage *= Present.gimmickRules.resolveWeakenShare(
			combined,
			weakenMult,
			isGroggy,
			Present.justDodge.GROGGY_DAMAGE_MULT
		)
	end
	local outcome = DungeonRuntimeDomain.applyBossHit(current, data, {
		userId = player.UserId,
		damage = damage,
		stunDamage = cmd.stunDamage,
		knockdownDamage = cmd.knockdownDamage,
		partBreakDamage = cmd.partBreakDamage,
		partId = cmd.partId,
		weaponType = cmd.weaponType,
		isMaxChargeOrSpecial = cmd.isMaxChargeOrSpecial,
		attackSerial = cmd.attackSerial,
		attackStartedAt = cmd.attackStartedAt,
	}, os.clock())
	if not outcome.accepted then
		return false, 0, nil
	end
	local previousHp = if runtimeForHit ~= nil then runtimeForHit.boss.hp else 0
	world = outcome.nextWorld
	local clearedFloor = outcome.nextWorld.floors[ownerId]
	if outcome.bossKilled == true and clearedFloor ~= nil and clearedFloor.bossCleared == true then
		Present.clearInstanceShrineBuffs(ownerId)
	end
	local visual = floorModels[ownerId]
	local shown = cmd
	if not outcome.grantHitRewards then
		-- The buff this swing would have granted is withheld, so do not announce it.
		shown = table.clone(cmd)
		shown.fullChargeBuffTriggered = false
		shown.isOverdriveFinish = false
	end
	broadcastHit(player, shown, outcome, visual, isWeakPoint)
	if visual ~= nil then
		if outcome.reflectedDamage > 0 and clearedFloor ~= nil then
			Present.emitBossSfx(visual, clearedFloor, "BossReflectClang", 0)
			Present.sendPacket(visual, {
				kind = "ReflectHit",
				resetSeq = clearedFloor.bossResetSeq,
				castId = clearedFloor.bossCastSeq,
				stageId = 0,
				seq = 1,
				originX = visual.bossX,
				originZ = visual.bossZ,
				floorY = readTelegraphSurfaceY(visual.layout.originY),
			}, player.UserId)
		end
		if clearedFloor ~= nil then
			local pRoot = playerRoot(player)
			local ax = if cmd.attackerX ~= nil then cmd.attackerX elseif pRoot ~= nil then pRoot.Position.X else nil
			local az = if cmd.attackerZ ~= nil then cmd.attackerZ elseif pRoot ~= nil then pRoot.Position.Z else nil
			local dx = if cmd.dirX ~= nil then cmd.dirX elseif pRoot ~= nil then pRoot.CFrame.LookVector.X else 0
			local dz = if cmd.dirZ ~= nil then cmd.dirZ elseif pRoot ~= nil then pRoot.CFrame.LookVector.Z else 1
			if ax ~= nil and az ~= nil then
				Present.applyMeleeGimmickHits(
					visual,
					clearedFloor,
					player,
					ax,
					az,
					dx,
					dz,
					cmd.range or 10,
					damage,
					cmd.weaponType,
					cmd.moveSlot
				)
			end
		end
		if outcome.comedySquatToppled == true and clearedFloor ~= nil then
			local toppleScale = if clearedFloor.activeComedy ~= nil
					and clearedFloor.activeComedy.patternId == "G03"
				then (clearedFloor.activeComedy :: any).barbellScale
				else 1.0
			Present.clearG03Barbell(visual, true)
			Present.sendPacket(visual, {
				kind = "G03SquatTopple",
				resetSeq = clearedFloor.bossResetSeq,
				castId = clearedFloor.bossCastSeq,
				stageId = 0,
				seq = outcome.comedySquatInstanceId or 0,
				originX = visual.bossX,
				originZ = visual.bossZ,
				floorY = readTelegraphSurfaceY(visual.layout.originY),
				platePairs = outcome.comedySquatPlatePairs or 1,
				barbellScale = toppleScale,
			}, nil)
		end
		if outcome.comedyProteinInterrupted == true and clearedFloor ~= nil then
			local shakerScale = visual.g01ShakerScale
				or (
					if clearedFloor.activeComedy ~= nil and clearedFloor.activeComedy.patternId == "G01"
						then (clearedFloor.activeComedy :: any).shakerScale
						else 1.0
				)
			Present.clearG01Shaker(visual)
			Present.sendPacket(visual, {
				kind = "G01ProteinSpitTake",
				resetSeq = clearedFloor.bossResetSeq,
				castId = clearedFloor.bossCastSeq,
				stageId = 0,
				seq = outcome.comedyProteinInstanceId or 0,
				originX = visual.bossX,
				originZ = visual.bossZ,
				floorY = readTelegraphSurfaceY(visual.layout.originY),
				shakerScale = shakerScale,
				liquidStage = outcome.comedyProteinLiquidStage or 1,
			}, nil)
		end
		if outcome.comedyKettlebellToppled == true and clearedFloor ~= nil then
			local kbScale = visual.g04KettlebellScale
				or (
					if clearedFloor.activeComedy ~= nil and clearedFloor.activeComedy.patternId == "G04"
						then (clearedFloor.activeComedy :: any).kettlebellScale
						else 1.0
				)
			Present.clearG04Kettlebell(visual)
			Present.sendPacket(visual, {
				kind = "G04KettlebellTopple",
				resetSeq = clearedFloor.bossResetSeq,
				castId = clearedFloor.bossCastSeq,
				stageId = 0,
				seq = outcome.comedyKettlebellInstanceId or 0,
				originX = visual.bossX,
				originZ = visual.bossZ,
				floorY = readTelegraphSurfaceY(visual.layout.originY),
				kettlebellScale = kbScale,
			}, nil)
		end
		if
			(outcome.comedyPushUpPlateIncreased == true or outcome.comedyPushUpCrushed == true)
			and clearedFloor ~= nil
		then
			local matScale = visual.g05PushUpMatScale
				or (
					if clearedFloor.activeComedy ~= nil and clearedFloor.activeComedy.patternId == "G05"
						then (clearedFloor.activeComedy :: any).matScale
						else 2.0
				)
			if outcome.comedyPushUpCrushed == true then
				Present.clearG05BackPlates(visual)
			end
			Present.sendPacket(visual, {
				kind = "G05PushUpBackPlate",
				resetSeq = clearedFloor.bossResetSeq,
				castId = clearedFloor.bossCastSeq,
				stageId = 0,
				seq = outcome.comedyPushUpInstanceId or 0,
				originX = visual.bossX,
				originZ = visual.bossZ,
				floorY = readTelegraphSurfaceY(visual.layout.originY),
				matScale = matScale,
				backPlates = outcome.comedyPushUpBackPlates or 1,
				crushed = outcome.comedyPushUpCrushed == true,
			}, nil)
		end
		if outcome.comedyFlexBattleHit ~= nil and clearedFloor ~= nil then
			local flexHit = outcome.comedyFlexBattleHit
			Present.sendPacket(visual, {
				kind = "G08FlexBattleHit",
				resetSeq = clearedFloor.bossResetSeq,
				castId = clearedFloor.bossCastSeq,
				stageId = 0,
				seq = flexHit.instanceId,
				originX = flexHit.podiumX,
				originZ = flexHit.podiumZ,
				floorY = readTelegraphSurfaceY(visual.layout.originY),
				roundIndex = flexHit.roundIndex,
				playerWins = flexHit.playerWins,
				bossWins = flexHit.bossWins,
				outcome = flexHit.outcome,
				userId = flexHit.userId,
			}, nil)
		end
		if outcome.comedyCancelledReason ~= nil and clearedFloor ~= nil then
			if outcome.comedyCancelledPattern == "G03" then
				Present.clearG03Barbell(visual, true)
				Present.sendPacket(visual, {
					kind = "G03SquatEnd",
					resetSeq = clearedFloor.bossResetSeq,
					castId = clearedFloor.bossCastSeq,
					stageId = 0,
					seq = outcome.comedyCancelledInstanceId or 0,
					originX = visual.bossX,
					originZ = visual.bossZ,
					floorY = readTelegraphSurfaceY(visual.layout.originY),
					reason = outcome.comedyCancelledReason,
					platePairs = outcome.comedyCancelledPlatePairs or 1,
				}, nil)
			elseif outcome.comedyCancelledPattern == "G01" then
				Present.clearG01Shaker(visual)
				Present.sendPacket(visual, {
					kind = "G01ProteinEnd",
					resetSeq = clearedFloor.bossResetSeq,
					castId = clearedFloor.bossCastSeq,
					stageId = 0,
					seq = outcome.comedyCancelledInstanceId or 0,
					originX = visual.bossX,
					originZ = visual.bossZ,
					floorY = readTelegraphSurfaceY(visual.layout.originY),
					reason = outcome.comedyCancelledReason,
					liquidStage = outcome.comedyCancelledLiquidStage or 0,
				}, nil)
			elseif outcome.comedyCancelledPattern == "G04" then
				Present.clearG04Kettlebell(visual)
				Present.sendPacket(visual, {
					kind = "G04KettlebellEnd",
					resetSeq = clearedFloor.bossResetSeq,
					castId = clearedFloor.bossCastSeq,
					stageId = 0,
					seq = outcome.comedyCancelledInstanceId or 0,
					originX = visual.bossX,
					originZ = visual.bossZ,
					floorY = readTelegraphSurfaceY(visual.layout.originY),
					reason = outcome.comedyCancelledReason,
				}, nil)
			elseif outcome.comedyCancelledPattern == "G06" then
				Present.clearG06Treadmill(visual)
				Present.sendPacket(visual, {
					kind = "G06TreadmillEnd",
					resetSeq = clearedFloor.bossResetSeq,
					castId = clearedFloor.bossCastSeq,
					stageId = 0,
					seq = outcome.comedyCancelledInstanceId or 0,
					originX = visual.bossX,
					originZ = visual.bossZ,
					floorY = readTelegraphSurfaceY(visual.layout.originY),
					reason = outcome.comedyCancelledReason,
				}, nil)
			elseif outcome.comedyCancelledPattern == "G05" then
				Present.clearG05PushUpMat(visual)
				Present.sendPacket(visual, {
					kind = "G05PushUpEnd",
					resetSeq = clearedFloor.bossResetSeq,
					castId = clearedFloor.bossCastSeq,
					stageId = 0,
					seq = outcome.comedyCancelledInstanceId or 0,
					originX = visual.bossX,
					originZ = visual.bossZ,
					floorY = readTelegraphSurfaceY(visual.layout.originY),
					reason = outcome.comedyCancelledReason,
				}, nil)
			elseif outcome.comedyCancelledPattern == "G07" then
				Present.clearG07Foods(visual)
				Present.sendPacket(visual, {
					kind = "G07CheatDayEnd",
					resetSeq = clearedFloor.bossResetSeq,
					castId = clearedFloor.bossCastSeq,
					stageId = 0,
					seq = outcome.comedyCancelledInstanceId or 0,
					originX = visual.bossX,
					originZ = visual.bossZ,
					floorY = readTelegraphSurfaceY(visual.layout.originY),
					reason = outcome.comedyCancelledReason,
				}, nil)
			elseif outcome.comedyCancelledPattern == "G08" then
				Present.clearG08Podium(visual)
				Present.sendPacket(visual, {
					kind = "G08FlexBattleEnd",
					resetSeq = clearedFloor.bossResetSeq,
					castId = clearedFloor.bossCastSeq,
					stageId = 0,
					seq = outcome.comedyCancelledInstanceId or 0,
					originX = visual.bossX,
					originZ = visual.bossZ,
					floorY = readTelegraphSurfaceY(visual.layout.originY),
					reason = outcome.comedyCancelledReason,
					playerWins = 0,
					bossWins = 0,
				}, nil)
			else
				Present.clearEgoMirror(visual)
				Present.sendPacket(visual, {
					kind = "G02MirrorEnd",
					resetSeq = clearedFloor.bossResetSeq,
					castId = clearedFloor.bossCastSeq,
					stageId = 0,
					seq = outcome.comedyCancelledInstanceId or 0,
					originX = visual.bossX,
					originZ = visual.bossZ,
					floorY = readTelegraphSurfaceY(visual.layout.originY),
					reason = outcome.comedyCancelledReason,
				}, nil)
			end
		end
		if outcome.bossKilled == true then
			Present.beginBossDeathPresentation(visual, os.clock())
		elseif
			outcome.triggeredKnockdown == true
			or outcome.triggeredStun == true
			or outcome.triggeredPartBreakStagger == true
			or outcome.triggeredFlinch == true
		then
			if outcome.triggeredPartBreakStagger == true and outcome.triggeredKnockdown == true then
				visual.tailBreakGroggy = true
			elseif clearedFloor ~= nil and clearedFloor.boss.phase ~= "KnockedDown" then
				visual.tailBreakGroggy = nil
			end
			Present.cancelStage(visual)
			if clearedFloor ~= nil and Present.holdsTailBreakGroggy(visual, clearedFloor.boss) then
				clearedFloor.boss.damageStateOverride = "GroggyExpose"
			end
		elseif visual.p030GroggyState ~= nil and visual.activePlan ~= nil and outcome.appliedHpDamage > 0 then
			local groggyOut =
				Present.gimmickRules.recordGroggyDamage(visual.p030GroggyState, outcome.appliedHpDamage, cmd.stunDamage)
			visual.p030GroggyState = groggyOut.nextState
			if groggyOut.triggeredBreak and clearedFloor ~= nil then
				Present.cancelPlan(visual)
				local nowServer = Workspace:GetServerTimeNow()
				visual.p047GroggyStartAt = nowServer
				visual.p047GroggyEndAt = nowServer + groggyOut.groggyDurationSec
				clearedFloor.boss.damageStateOverride = "GroggyExpose"
				clearedFloor.boss.phase = "Idle"
				clearedFloor.boss.phaseElapsed = 0
				clearedFloor.boss.activePattern = nil
				Present.sendPacket(visual, {
					kind = "GroggyBreak",
					resetSeq = clearedFloor.bossResetSeq,
					castId = clearedFloor.bossCastSeq,
					stageId = 0,
					seq = 1,
					originX = visual.bossX,
					originZ = visual.bossZ,
					floorY = readTelegraphSurfaceY(visual.layout.originY),
				}, nil)
			end
		end
		refreshFloorVisual(visual)
	end
	local anchorX, anchorY, anchorZ = bossWorldPosition(ownerId)
	if outcome.bonusDrop ~= nil then
		-- Every encounter participant is rewarded for the break, not only the player who landed it.
		local recipients = outcome.breakRecipientUserIds
		if #recipients == 0 then
			recipients = { player.UserId }
		end
		local grantDrops = {
			{
				itemId = outcome.bonusDrop.itemId,
				count = outcome.bonusDrop.count,
			},
		}
		for _, userId in recipients do
			EquipmentRuntimeAdapter.grantMaterials(userId, grantDrops)
			local loot = fieldLootEvent
			local recipient = Players:GetPlayerByUserId(userId)
			if loot ~= nil and recipient ~= nil then
				loot:FireClient(recipient, {
					x = anchorX,
					y = anchorY,
					z = anchorZ,
					items = { outcome.bonusDrop },
				})
			end
		end
	end
	if outcome.bossKilled then
		local floorCfg = data.floorsByNumber[floorNumber]
		local bossMonsterId = if floorCfg ~= nil
			then resolveRuntimeBossMonsterId(
				data,
				floorCfg,
				if runtimeForHit ~= nil then runtimeForHit.isTutorial else nil
			)
			else nil
		local bossMonster = if bossMonsterId ~= nil then data.monstersById[bossMonsterId] else nil
		local recipients = outcome.participantUserIds
		if #recipients == 0 then
			recipients = { player.UserId }
		end
		local monetization = require(ReplicatedStorage.Shared.Rules.MonetizationRules)
		local unixNow = os.time()
		for _, userId in recipients do
			local recipient = Players:GetPlayerByUserId(userId)
			if recipient ~= nil and recipient:GetAttribute("BossDowned") == true then
				Present.restoreFromDowned(recipient, true)
			end
			local recipientProfile = IdleLoopAdapter.getProfile(userId)
			local expMult = if recipientProfile ~= nil
				then monetization.getTotalExpMultiplier(
					recipientProfile.expPassTier,
					recipientProfile.monthlyBoostExpiresAt,
					unixNow
				)
				else 1
			local dropMult = if recipientProfile ~= nil
				then monetization.getEliteBossDropMultiplier(recipientProfile.monthlyBoostExpiresAt, unixNow)
				else 1
			local tutorialKill = runtimeForHit ~= nil and runtimeForHit.isTutorial == true
			local newlyUnlockedSlot: string? = nil
			if tutorialKill then
				IdleLoopAdapter.markTutorialCompleted(userId)
			else
				local _, unlockedSlot = IdleLoopAdapter.recordBossClear(userId, floorNumber, data.floorsByNumber)
				newlyUnlockedSlot = unlockedSlot
			end
			if outcome.goldReward > 0 then
				local goldOk = IdleLoopAdapter.grantGold(userId, outcome.goldReward)
				if not goldOk then
					warn("[Dungeon] IdleLoopAdapter.grantGold failed for userId=" .. tostring(userId))
				end
			end
			local boostedBossExp = outcome.hunterExpReward * expMult
			local expOk = EquipmentRuntimeAdapter.grantHunterExp(userId, boostedBossExp, newlyUnlockedSlot)
			if boostedBossExp > 0 and not expOk then
				warn("[Dungeon] EquipmentRuntimeAdapter.grantHunterExp failed for userId=" .. tostring(userId))
			end
			local placedEggIds: { number } = {}
			local penFullEggIds: { number } = {}
			local carriedEggId: number? = nil
			local items: { FieldMobDomain.ItemDrop } = {}
			local materialsGranted = false
			local accessory: DataConfig.ProfileAccessory? = nil
			local droppedGear: { EquipmentRuntimeAdapter.GrantedGearDrop } = {}
			local equipInventoryFull = false
			local eggIds: { number } = {}
			if bossMonster ~= nil then
				local rolled = FieldMobDomain.rollMonsterDrops(bossMonster, function()
					return rng:NextNumber()
				end)
				items = rolled.droppedItems
				if dropMult > 1 and #items > 0 then
					local doubledItems: { FieldMobDomain.ItemDrop } = {}
					for _, item in items do
						table.insert(doubledItems, {
							itemId = item.itemId,
							count = item.count * dropMult,
						})
					end
					items = doubledItems
				end
				if #items > 0 then
					materialsGranted = EquipmentRuntimeAdapter.grantMaterials(userId, items)
					if not materialsGranted then
						warn("[Dungeon] EquipmentRuntimeAdapter.grantMaterials failed for userId=" .. tostring(userId))
					end
				end
				-- Capture Cage drop count stays strictly fixed at 1 (never doubled by Monthly Boost).
				if #rolled.droppedEggIds > 0 then
					eggIds = { rolled.droppedEggIds[1] }
				end
			end
			if tutorialKill then
				eggIds = { Present.tutorialRules.GUARANTEED_CAGE_EGG_ID }
			end
			for _, eggId in eggIds do
				if
					carriedEggId == nil
					and recipient ~= nil
					and recipient.Parent == Players
					and IdleLoopAdapter.startCarryCage(userId, eggId, floorNumber)
				then
					carriedEggId = eggId
				elseif IdleLoopAdapter.grantDroppedEgg(userId, eggId) then
					table.insert(placedEggIds, eggId)
				else
					table.insert(penFullEggIds, eggId)
				end
			end
			if tutorialKill and carriedEggId ~= nil then
				local delaySec = 2.5
				for _, row in TableData.rows("ConstDataSheet") do
					if row.Key == "CageCarryAutoReturnDelaySec" then
						local parsed = tonumber(row.Value)
						if parsed ~= nil and parsed == parsed and parsed >= 0 and parsed < math.huge then
							delaySec = parsed
						end
					end
				end
				cancelAutoReturn(userId)
				local token = task.delay(delaySec, function()
					if autoReturnTasks[userId] ~= token then
						return
					end
					autoReturnTasks[userId] = nil
					local target = Players:GetPlayerByUserId(userId)
					local currentWorld = world
					if target == nil or target.Parent == nil or currentWorld == nil then
						return
					end
					if currentWorld.playerFloor[userId] == nil or not IdleLoopAdapter.isCarryingCage(userId) then
						return
					end
					if returnToLobby ~= nil then
						returnToLobby(target)
					end
				end)
				autoReturnTasks[userId] = token
			end
			if floorCfg ~= nil then
				droppedGear, equipInventoryFull =
					EquipmentRuntimeAdapter.grantBossDrops(userId, floorNumber, floorCfg.bossMonsterId, dropMult)
				for _, drop in droppedGear do
					if accessory == nil and drop.category == "Accessory" and drop.accessory ~= nil then
						accessory = drop.accessory
					end
				end
			end
			local loot = fieldLootEvent
			if recipient ~= nil and recipient.Parent == Players then
				local cageIds = table.clone(placedEggIds)
				if carriedEggId ~= nil then
					table.insert(cageIds, 1, carriedEggId)
				end
				broadcastBossDropsToLobby(
					if recipient.DisplayName ~= "" then recipient.DisplayName else recipient.Name,
					floorNumber,
					droppedGear,
					cageIds,
					if materialsGranted then items else {}
				)
				if loot ~= nil then
					local lootY = if visual ~= nil then visual.layout.originY + 3.2 else anchorY
					local payload: { [string]: any } = {
						isBossKill = true,
						x = anchorX,
						y = lootY,
						z = anchorZ,
						gold = if outcome.goldReward > 0 then outcome.goldReward else nil,
						hunterExp = boostedBossExp,
						newlyUnlockedSlot = newlyUnlockedSlot,
						placedEggIds = placedEggIds,
						penFullEggIds = penFullEggIds,
						carriedEggId = carriedEggId,
						items = if materialsGranted then items else {},
						accessory = accessory,
						droppedGear = droppedGear,
						equipInventoryFull = equipInventoryFull,
					}
					loot:FireClient(recipient, payload)
				end
			end
		end
	end
	pushFloor(ownerId)
	local nextFloor = world.floors[ownerId]
	local nextHp = if nextFloor ~= nil then nextFloor.boss.hp else previousHp
	local hpLost = 0
	if
		type(previousHp) == "number"
		and previousHp == previousHp
		and previousHp < math.huge
		and type(nextHp) == "number"
		and nextHp == nextHp
		and nextHp < math.huge
	then
		hpLost = math.max(0, previousHp - nextHp)
	end
	return true,
		hpLost,
		{
			grantHitRewards = outcome.grantHitRewards,
			damageState = outcome.damageState,
			reflectedDamage = outcome.reflectedDamage,
		}
end

local function readConstOptional(rows: { TableData.Row }, key: string, fallback: number): number
	for _, row in rows do
		if row.Key == key then
			return tonumber(row.Value) or fallback
		end
	end
	return fallback
end

local function readConstBoolean(rows: { TableData.Row }, key: string, fallback: boolean): boolean
	for _, row in rows do
		if row.Key == key then
			local value = string.lower(tostring(row.Value))
			if value == "true" or value == "1" then
				return true
			end
			if value == "false" or value == "0" then
				return false
			end
			return fallback
		end
	end
	return fallback
end

local function readDropPresentation(sheet: string): { [number]: DropPresentation }
	local lookup: { [number]: DropPresentation } = {}
	for _, row in TableData.rows(sheet) do
		local id = tonumber(row.Id)
		local gradeId = tonumber(row.GradeId)
		if id ~= nil and gradeId ~= nil and type(row.NameKey) == "string" then
			lookup[id] = { nameKey = row.NameKey, gradeId = gradeId }
		end
	end
	return lookup
end

local function presentationLabels(source: { [number]: DropPresentation }): { [number]: BossDropPreviewRules.DropLabel }
	local labels: { [number]: BossDropPreviewRules.DropLabel } = {}
	for id, entry in source do
		labels[id] = {
			nameKey = entry.nameKey,
			gradeId = entry.gradeId,
		}
	end
	return labels
end

local function loadAccessoryRows(): { BossDropPreviewRules.AccessoryRowInput }
	local rows: { BossDropPreviewRules.AccessoryRowInput } = {}
	for _, row in TableData.rows("AccessoryDataSheet") do
		local id = tonumber(row.Id)
		local sourceBossId = tonumber(row.SourceBossId)
		local dropWeight = tonumber(row.DropWeight)
		if id ~= nil and sourceBossId ~= nil and type(row.Slot) == "string" and type(row.NameKey) == "string" then
			table.insert(rows, {
				id = id,
				slot = row.Slot,
				nameKey = row.NameKey,
				sourceBossId = sourceBossId,
				dropWeight = if dropWeight ~= nil then dropWeight else 0,
			})
		end
	end
	return rows
end

local function buildBossPreviews()
	local data = dungeonData
	if data == nil then
		return
	end
	local accessories = loadAccessoryRows()
	local eggLabels = presentationLabels(cagePresentation)
	local itemLabels = presentationLabels(itemPresentation)
	table.clear(bossPreviewByFloor)
	for _, floorCfg in data.floorList do
		local monster = data.monstersById[floorCfg.bossMonsterId]
		if monster ~= nil then
			bossPreviewByFloor[floorCfg.floor] = BossDropPreviewRules.build({
				floorCfg = floorCfg,
				bossMonster = monster,
				bossParts = data.bossPartsByMonsterId[floorCfg.bossMonsterId] or {},
				accessories = accessories,
				eggLabels = eggLabels,
				itemLabels = itemLabels,
			})
		end
	end
end

function Present.startTutorialFor(player: Player)
	if player.Parent ~= Players or not IdleLoopAdapter.needsTutorial(player.UserId) then
		return
	end
	local data = dungeonData
	local current = world
	if data == nil or current == nil then
		return
	end
	local userId = player.UserId
	local existing = current.floors[userId]
	if existing ~= nil and existing.isTutorial ~= true then
		return
	end
	if current.memberOwner[userId] ~= nil and current.memberOwner[userId] ~= userId then
		return
	end
	player:SetAttribute("TutorialActive", true)
	if existing == nil then
		local slotIndex = IdleLoopAdapter.getSlotIndex(userId)
		if slotIndex == nil then
			return
		end
		local ok, nextWorld = DungeonRuntimeDomain.createTutorialInstance(current, data, userId, slotIndex, os.clock())
		if not ok or type(nextWorld) ~= "table" then
			return
		end
		world = nextWorld
	end
	pendingRespawn[userId] = nil
	local visual = ensureFloor(userId)
	setActiveFloor(player, 1)
	if visual == nil then
		return
	end
	local entrance = visual.layout.dungeonEntrance
	local boss = visual.layout.bossSpawn
	task.spawn(function()
		local deadline = os.clock() + 8
		local character = player.Character
		while
			(character == nil or not character:IsDescendantOf(Workspace))
			and player.Parent == Players
			and player:GetAttribute("TutorialActive") == true
			and os.clock() < deadline
		do
			RunService.Heartbeat:Wait()
			character = player.Character
		end
		if player.Parent ~= Players or character == nil or player:GetAttribute("TutorialActive") ~= true then
			return
		end
		local root = character:FindFirstChild("HumanoidRootPart")
		if root == nil then
			root = character:WaitForChild("HumanoidRootPart", 8)
		end
		if
			player.Parent ~= Players
			or player.Character ~= character
			or root == nil
			or not root:IsA("BasePart")
			or player:GetAttribute("TutorialActive") ~= true
		then
			return
		end
		RunService.Heartbeat:Wait()
		if
			player.Parent ~= Players
			or player.Character ~= character
			or player:GetAttribute("TutorialActive") ~= true
		then
			return
		end
		local origin = Vector3.new(entrance.x, entrance.y, entrance.z)
		local focus = Vector3.new(boss.x, entrance.y, boss.z)
		if (focus - origin).Magnitude < 0.05 then
			focus = origin + Vector3.new(0, 0, -1)
		end
		character:PivotTo(CFrame.lookAt(origin, focus))
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end)
	Present.syncRoster()
end

function DungeonRuntimeAdapter.triggerGymComedyCheat(userId: number, patternId: string): (boolean, string)
	local data = dungeonData
	local current = world
	if data == nil or current == nil then
		return false, "NotInBossFight"
	end
	local ownerId = current.memberOwner[userId]
	if ownerId == nil then
		return false, "NotInBossFight"
	end
	local runtime = current.floors[ownerId]
	local visual = floorModels[ownerId]
	if runtime == nil or visual == nil then
		return false, "NotInBossFight"
	end

	local layout = visual.layout
	local floorCfgForComedy = data.floorsByNumber[runtime.floor]
	local doorways: { { x: number, z: number, widthStuds: number? } } = {}
	for _, door in layout.bossDoorways do
		table.insert(doorways, {
			x = door.center.x,
			z = door.center.z,
			widthStuds = door.widthStuds,
		})
	end
	local forbidden: { { x: number, z: number, radius: number } } = {}
	for _, brazier in visual.braziers do
		if type(brazier) == "table" and type(brazier.x) == "number" and type(brazier.z) == "number" then
			table.insert(forbidden, {
				x = brazier.x,
				z = brazier.z,
				radius = Present.gimmickRules.P022_WARMTH_RADIUS,
			})
		end
	end
	for _, pillar in visual.arenaPillars do
		if type(pillar) == "table" and type(pillar.x) == "number" and type(pillar.z) == "number" then
			table.insert(forbidden, {
				x = pillar.x,
				z = pillar.z,
				radius = pillar.radius or Present.gimmickRules.P058_PILLAR_RADIUS,
			})
		end
	end
	for _, hazard in visual.hazardWorld.hazards do
		if hazard.isSafeArea ~= true and hazard.geometry.shape ~= "ExpandingJumpRing" then
			local hazardRadius = hazard.geometry.radius or hazard.geometry.outerRadius or 12
			table.insert(forbidden, {
				x = hazard.originX,
				z = hazard.originZ,
				radius = math.min(24, hazardRadius),
			})
		end
	end
	local comedyContext: DungeonRuntimeDomain.ComedyStepContext = {
		bossX = visual.bossX,
		bossZ = visual.bossZ,
		arenaCenterX = layout.bossArenaCenter.x,
		arenaCenterZ = layout.bossArenaCenter.z,
		arenaRadius = layout.bossArenaRadius,
		bossScale = if floorCfgForComedy ~= nil then floorCfgForComedy.bossScale else nil,
		doorways = doorways,
		forbiddenCircles = forbidden,
	}

	local now = os.clock()
	local ok, code, nextWorld, events =
		DungeonRuntimeDomain.forceTriggerGymComedy(current, data, userId, patternId :: any, now, comedyContext)
	if not ok then
		return false, code
	end
	Present.cancelPlan(visual)
	world = nextWorld
	for _, event in events do
		Present.applyStepEvent(visual, event, now)
	end
	Present.presentBoss(visual, true)
	pushFloor(ownerId)
	return true, code
end

function DungeonRuntimeAdapter.init(boot: LobbyWhiteboxAdapter.LobbyBoot)
	local ensureGymTails = require(script.Parent.GymTailAssets)
	ensureGymTails()
	if started then
		return
	end
	started = true
	local consts = TableData.rows("ConstDataSheet")
	broadcastMinGrade = LobbyBroadcastRules.sanitizeMinGrade(readConstOptional(consts, "LobbyDropBroadcastMinGrade", 4))
	C.USE_TEMP_COMBAT_PREFABS = readConstBoolean(consts, "UseTempCombatPrefabs", false)
	cagePresentation = readDropPresentation("EggDataSheet")
	itemPresentation = readDropPresentation("ItemDataSheet")
	for _, row in TableData.rows("AccessoryDataSheet") do
		local id = tonumber(row.Id)
		if id ~= nil and type(row.NameKey) == "string" then
			accessoryNameKeys[id] = row.NameKey
		end
	end
	dungeonData = DungeonTableLoader.build({
		consts = consts,
		dungeons = TableData.rows("DungeonDataSheet"),
		monsters = TableData.rows("MonsterDataSheet"),
		bossParts = TableData.rows("BossPartDataSheet"),
		bossPatterns = TableData.rows("BossPatternDataSheet"),
		mobWeapons = TableData.rows("MobWeaponDataSheet"),
	})
	world = DungeonRuntimeDomain.createWorld(dungeonData)
	buildBossPreviews()

	local existingFolder = Workspace:FindFirstChild("WildHunterDungeons")
	if existingFolder ~= nil then
		existingFolder:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "WildHunterDungeons"
	folder.Parent = Workspace

	actionEvent, syncEvent = ensureRemotes()
	ensureFieldChannels()
	requestGate = RequestGate.new({
		Actions = {
			EnterFloor = 0.5,
			CreateFloor = 0.5,
			OpenToParty = 0.5,
			JoinFloor = 0.5,
			LeaveFloor = 0.5,
			ReviveInDungeon = 0.5,
			ReviveOutside = 0.5,
			RequestSync = 0.4,
		},
		Capacity = 10,
		RefillPerSecond = 5,
		MaxActionLength = 32,
		Clock = os.clock,
	})
	attachPortal(boot)
	actionConnection = actionEvent.OnServerEvent:Connect(onDungeonAction)
	addedConnection = Players.PlayerAdded:Connect(watchPlayer)
	removingConnection = Players.PlayerRemoving:Connect(forgetPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end

	heartbeatConnection = RunService.Heartbeat:Connect(function(dt: number)
		if dt ~= dt or dt < 0 then
			dt = 0
		elseif dt > 0.25 then
			dt = 0.25
		end
		resolveZones()
		local decorNow = os.clock()
		Present.admission.step(decorNow)
		for _, floorVisual in floorModels do
			Present.updateSeveredDebris(floorVisual, decorNow)
			Present.applyDeathAnimSpeed(floorVisual, decorNow)
			if floorVisual.bossDiedAt ~= nil then
				local runtime = if world ~= nil then world.floors[floorVisual.ownerUserId] else nil
				local alive = runtime ~= nil and runtime.boss.phase ~= "Dead"
				Present.presentBoss(floorVisual, alive)
				if runtime ~= nil then
					Present.reconcileBreaks(floorVisual, runtime, alive)
				end
			end
		end
		for _, floorNumber in occupiedFloors() do
			local floorVisual = floorModels[floorNumber]
			if floorVisual ~= nil then
				Present.animateBossDecor(floorVisual, decorNow)
				renderBossTransform(floorVisual, dt)
			end
		end
		stepAccumulator += dt
		while stepAccumulator >= C.STEP_SEC do
			stepAccumulator -= C.STEP_SEC
			for _, floorNumber in occupiedFloors() do
				stepFloor(floorNumber, C.STEP_SEC)
			end
		end
		syncAccumulator += dt
		if syncAccumulator >= C.SYNC_SEC then
			syncAccumulator = 0
			for _, floorNumber in occupiedFloors() do
				pushFloor(floorNumber)
			end
		end
	end)

	-- Idle starts before Dungeon, so subscribe after the Dungeon remotes are ready
	-- and replay current state for players who loaded before subscription.
	local sessionReadyDisconnect =
		IdleLoopAdapter.onSessionReady(Present.admission.start(dungeonData, Present.startTutorialFor))
	local entryDisconnect = IdleLoopAdapter.onEntryBlockChanged(function(player)
		if player.Parent ~= Players then
			return
		end
		if not IdleLoopAdapter.isCarryingCage(player.UserId) then
			cancelAutoReturn(player.UserId)
		end
		pushSync(player, false)
	end)
	local monetizationAdapter = (require :: any)(script.Parent.MonetizationAdapter)
	local monthlyDisconnect = if type(monetizationAdapter.onMonthlyBoostGranted) == "function"
		then monetizationAdapter.onMonthlyBoostGranted(function(userId: number)
			local current = world
			if current == nil then
				return
			end
			local ownerId = current.memberOwner[userId]
			if ownerId ~= nil then
				pushFloor(ownerId)
			end
		end)
		else function() end
	entryBlockDisconnect = function()
		sessionReadyDisconnect()
		entryDisconnect()
		monthlyDisconnect()
	end
	for _, player in Players:GetPlayers() do
		pushSync(player, false)
	end

	CheatRuntimeAdapter.registerGymComedyTrigger(DungeonRuntimeAdapter.triggerGymComedyCheat)

	game:BindToClose(function()
		Present.admission.cleanup()
		for _, visual in floorModels do
			Present.cancelStage(visual)
			Present.clearSeveredDebris(visual)
			if visual.bossModel ~= nil then
				AnimationDriver.cleanup(visual.bossModel)
			end
		end
		if entryBlockDisconnect ~= nil then
			entryBlockDisconnect()
			entryBlockDisconnect = nil
		end
		for userId in autoReturnTasks do
			cancelAutoReturn(userId)
		end
		if actionConnection ~= nil then
			actionConnection:Disconnect()
			actionConnection = nil
		end
		if addedConnection ~= nil then
			addedConnection:Disconnect()
			addedConnection = nil
		end
		if removingConnection ~= nil then
			removingConnection:Disconnect()
			removingConnection = nil
		end
		if heartbeatConnection ~= nil then
			heartbeatConnection:Disconnect()
			heartbeatConnection = nil
		end
		if promptConnection ~= nil then
			promptConnection:Disconnect()
			promptConnection = nil
		end
		for _, connection in landmarkPromptConnections do
			connection:Disconnect()
		end
		table.clear(landmarkPromptConnections)
		for userId, connection in characterConnections do
			connection:Disconnect()
			characterConnections[userId] = nil
		end
		for userId, connection in deathConnections do
			connection:Disconnect()
			deathConnections[userId] = nil
		end
	end)
end

return DungeonRuntimeAdapter
