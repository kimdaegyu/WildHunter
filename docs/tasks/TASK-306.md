# TASK-306: G08 Flex Battle Pure State Machine, Best-of-3 Timing & Early-Lockout Rules, Podium Placement Solver, 8-Pattern Scheduler & Deterministic Tests

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(pure-Luau G08 Flex Battle Best-of-3 rhythm/timing FSM using existing attack input, per-player early-attack lockout preventing spam while keeping 4-player parties fair, podium placement solver, shockwave hit evaluator incorporating `TASK-305`'s measured B13/B15 constants, scheduler expansion to all 8 patterns `{ "G02", "G03", "G01", "G04", "G06", "G05", "G07", "G08" }`, `ConstDataSheet.xlsx` sync via `DungeonTableLoader`, and deterministic Lune unit/simulation tests)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (PASS 1438/1438 tests across 131 files; filtered BossGymComedy 167/167, exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Extend `BossGymComedyRules.luau` with the 100% pure-Luau **G08: Flex Battle (`근육 대결`)** podium placement solver, Best-of-3 attack-timing FSM (`PodiumDrop -> RunToPodium -> RoundTelegraph -> FlexWindow -> RoundResult -> PrideCollapse/ChampionPose/Exhausted -> Resolved_PlayerWin/Resolved_BossWin`), per-`userId` early-attack spam lockout, and shockwave hit evaluator using `TASK-305`'s measured B13/B15 constants; expand B13/B15 scheduling to all 8 patterns `{ "G02", "G03", "G01", "G04", "G06", "G05", "G07", "G08" }`; append 8 `BossG08*` rows to `ConstDataSheet.xlsx` and wire `DungeonTableLoader.luau`; and verify all solo/4-player timing, lockout, shockwave, and B13/B15 timelines via deterministic Lune unit & simulation tests.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` *(extend pure rules with G08 types, measured `TASK-305` constants, podium scale/deckTopY/timing-radii/collapse-baseline-lift helpers, podium placement solver, shockwave hit evaluator, G08 Best-of-3 FSM with `onFlexBattleBossHit` per-`userId` early lockout, `ActiveComedyState` union, and full 8-pattern `{ "G02", "G03", "G01", "G04", "G06", "G05", "G07", "G08" }` pilot candidate pool — zero Roblox engine globals)*
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` *(append 8 `BossG08*` tuning rows, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` to regenerate `ConstDataSheet.txt` — NEVER hand-edit `.txt`)*
- `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau` *(add the 8 `BossG08*` defaults to `DEFAULT_CONSTS` and pass them into `BossGymComedyRules.resolveConfig(...)`)*
- `tests/unit/BossGymComedyDomain.spec.luau` *(ONLY update the 17 existing `candidateRoll` lines so G03/G01/G04/G06/G05/G07 keep their exact indices when the pilot pool expands from 7 to 8 candidates: lines `458, 538, 597` change `0.25` -> `0.18`; lines `725, 907, 980` change `0.42` -> `0.31`; lines `1039, 1130, 1227, 1269` change `0.50` -> `0.43`; lines `1299, 1426, 1467, 1508` change `0.64` -> `0.56`; lines `1535, 1607` change `0.78` -> `0.68`; line `1820` change `0.92` -> `0.81`. Make ZERO other changes to this file)*
- `tests/unit/BossGymComedyRules.spec.luau` *(update B13/B15 pool tests for all 8 patterns `{ "G02", "G03", "G01", "G04", "G06", "G05", "G07", "G08" }` + add exhaustive G08 unit tests covering: measured `TASK-305` constants & B13/B15 helpers, podium placement solver avoiding doorways/B13 braziers/all-blocked `nil`, `PodiumDrop -> RunToPodium` arrival & timeout fallback, round-by-round telegraph/window shortening across rounds 1..3, `onFlexBattleBossHit` valid `FlexWindow` counter -> `RoundResult` (`0.55s`) -> 2 wins `PrideCollapse` (`1.90s`) -> `Resolved_PlayerWin` (`5.5s` `GroggyExpose`), early-attack grace (`< 0.20s`) vs per-`userId` lockout (`0.40s`) blocking spammer while allowing party teammate to counter cleanly, boss round win -> `StompWave` shockwave (`impactNormalized = 0.39285715` once, `R=22`) -> 2 boss wins `ChampionPose` (`R=26`, `1.25x` impact once) -> `Exhausted` (`1.80s`) -> `Resolved_BossWin`, `evaluateFlexBattleShockwaveHit`, Tail-break & abort cancellations across all subPhases, NaN/Inf guards, and `BossG08*` const loading)*
- `tests/sim/BossGymComedy.spec.luau` *(add deterministic B13/B15 G08 simulations: solo clean 2-0 player victory -> `PrideCollapse` -> `5.5s` `GroggyExpose`, 4-player party where player 1 spams early (locked out) and player 2 counters cleanly in `FlexWindow` -> 2-1 player victory, boss 2-0 win -> round shockwave + champion shockwave -> `Exhausted` -> `Resolved_BossWin`, Tail-break cancellation mid-round/mid-collapse, and 8-candidate pool scheduling respecting `maxPerEncounter = 3` and `40s` cooldown)*

### Out of Scope (Do NOT touch)
- `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `BossCombatFSM.luau`, `BossPoseRules.luau`, `CheatRules.luau`, `CheatRuntimeAdapter.luau` (`TASK-307`, owned by Antigravity `Gemini Neon`)
- Client HUD, localization (`WildHunter.csv`), VFX, SFX (`SoundDataSheet.xlsx`), `BossGymComedyVfx.luau`, `DungeonHudController.client.luau`, `BossTelegraphController.luau`, `BossCutsceneDriver.luau`, `CheatController.client.luau` (`TASK-308`, owned by Cursor `Grok 4.7 High`)
- `BossClipTimingConfig.luau` *(all G08 clips are already registered)*
- Any lobby / Pen / CompanionGradeVisual / Environment files
- Roblox Studio prefabs or `src/ReplicatedStorage/Animations/Boss.model.json` (`TASK-305` already DONE) or `default.project.json`

## 3. Reference
- Measured Studio constants, podium extents, `podiumScale`, `deckTopY`, timing-ring radii, `collapseBaselineLift`, and `HitFlinch` / `Defeat_FallBack` / `StompWave` timings: `docs/tasks/TASK-305.md` (`## Delivery Record`)
- Design rules: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 2 `전투 시간과 발동 규칙`, Section 4 `G08 Flex Battle`)
- Existing G02..G07 pure rules: `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau`

## 4. Specification & Data Contracts

### A. Measured Constants from `TASK-305` Delivery Record
- **Verified Native Clips (`HasARD = true` on B13 & B15)**:
  - `FLEX_BATTLE_PODIUM_PREFAB_NAME = "G08FlexPodium"`
  - `FLEX_BATTLE_POSE_CLIP_NAME = "Boss_Gym_Intro_Flex"` (`lengthSec = 1.967`, `speedMult = 1.0`, `looped = true`)
  - `FLEX_BATTLE_FLINCH_CLIP_NAME = "Boss_Common_HitFlinch"` (`lengthSec = 0.320`, `speedMult = 0.58181818` -> `0.55s`)
  - `FLEX_BATTLE_COLLAPSE_CLIP_NAME = "Boss_Gym_Defeat_FallBack"` (`lengthSec = 1.967`, MUST override `Looped = false`; pause at `97%` before `0.35s` hip-compensated blend into `Boss_Common_Knockdown_Loop`)
  - `FLEX_BATTLE_COLLAPSE_GROGGY_CROSSFADE_SEC = 0.35`
  - `FLEX_BATTLE_SHOCKWAVE_CLIP_NAME = "Boss_Common_StompWave"` (`lengthSec = 1.867`, `speedMult = 1.77777778` -> `1.05s`, `impactNormalized = 0.39285715` -> impact ~`0.4125s`)
- **B13 / B15 Measured Scale, Deck & Ring Helpers**:
  - `getFlexBattlePodiumScale(monsterId)`: `113 -> 1.22`, `115 -> 1.00`, fallback `1.00`
  - `getFlexBattleDeckTopY(monsterId)`: `113 -> 1.0004`, `115 -> 0.8200`, fallback `0.8200`
  - `getFlexBattleTimingRadii(monsterId)`: `113 -> { outerRadius = 22, innerRadius = 12 }`, `115 -> { outerRadius = 22, innerRadius = 11 }`, fallback `{ outerRadius = 22, innerRadius = 11 }`
  - `getFlexBattleCollapseBaselineLift(monsterId)`: `113 -> 0.10`, `115 -> 0.20`, fallback `0.15`

### B. `BossGymComedyRules.luau` Extended Types & API
Preserve ALL existing G02..G07 exported types, constants, and function signatures with 100% backward compatibility.

```luau
export type ComedyPatternId = "G02" | "G03" | "G01" | "G04" | "G06" | "G05" | "G07" | "G08"

-- Extend ComedyConfig with 16 G08 fields (keeping all existing fields intact):
export type ComedyConfig = {
	-- existing G02..G07 & shared fields ...
	g08DropSec: number,                      -- default 0.85 (podium drop-in telegraph beat)
	g08RunTimeoutSec: number,                -- default 4.0 (max time for boss to reach podium)
	g08WinsRequired: number,                 -- default 2 (Best of 3 -> first to 2 wins)
	g08TelegraphBaseSec: number,             -- default 1.15 (Round 1 Wait telegraph; -0.15s per round, floor 0.55s)
	g08WindowBaseSec: number,                -- default 0.65 (Round 1 FlexWindow; -0.07s per round, floor 0.35s)
	g08EarlyGraceSec: number,                -- default 0.20 (grace at start of RoundTelegraph so trailing swings do not lock out)
	g08EarlyLockoutSec: number,              -- default 0.40 (per-userId early-attack spam lockout duration)
	g08PlayerWinBeatSec: number,             -- default 0.55 (HitFlinch x0.5818 recoil beat on player round win)
	g08BossShockwaveSec: number,             -- default 1.05 (StompWave x1.7778 cast duration on boss round win)
	g08RoundShockwaveRadius: number,         -- default 22.0 (round-win flex shockwave radius in studs)
	g08RoundShockwaveDamageMult: number,     -- default 1.00 (round-win flex shockwave damage multiplier)
	g08ChampionPoseSec: number,              -- default 1.05 (StompWave x1.7778 champion finale shockwave cast)
	g08ChampionShockwaveRadius: number,      -- default 26.0 (champion finale shockwave radius in studs)
	g08ChampionShockwaveDamageMult: number,  -- default 1.25 (champion finale shockwave damage multiplier)
	g08CollapseSec: number,                  -- default 1.90 (Defeat_FallBack 97% pause collapse beat before GroggyExpose)
	g08CollapseDownSec: number,              -- default 5.50 (GroggyExpose knockdown duration on player 2-win victory)
	g08ExhaustedSec: number,                 -- default 1.80 (brief exhaustion after boss champion pose)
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

export type FlexBattleHitOutcome =
	"Ignored"
	| "EarlyLockedOut"
	| "LockedOut"
	| "PlayerRoundWon"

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
	roundIndex: number,              -- 1..3
	roundTelegraphSec: number,
	roundWindowSec: number,
	playerWins: number,              -- 0..2
	bossWins: number,                -- 0..2
	lastRoundWinner: ("None" | "Player" | "Boss"),
	lastWinnerUserId: number?,
	earlyLockoutUntil: { [number]: number }, -- per-userId totalElapsed timestamp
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

-- New Pure API (never mutates caller inputs; returns fresh copies)
function BossGymComedyRules.getFlexBattlePodiumScale(monsterId: number?): number
function BossGymComedyRules.getFlexBattleDeckTopY(monsterId: number?): number
function BossGymComedyRules.getFlexBattleTimingRadii(monsterId: number?): FlexBattleTimingRadii
function BossGymComedyRules.getFlexBattleCollapseBaselineLift(monsterId: number?): number
function BossGymComedyRules.getFlexBattleRoundDurations(
	roundIndex: number,
	config: ComedyConfig?
): (number, number) -- (telegraphSec, windowSec)
function BossGymComedyRules.resolveFlexBattlePlacement(
	ctx: FlexBattlePlacementContext,
	config: ComedyConfig?
): FlexBattlePlacement?
function BossGymComedyRules.evaluateFlexBattleShockwaveHit(
	originX: number,
	originZ: number,
	radius: number,
	targetX: number,
	targetZ: number
): boolean
function BossGymComedyRules.createFlexBattleState(
	instanceId: number,
	placement: FlexBattlePlacement,
	monsterId: number,
	startedAt: number,
	config: ComedyConfig?
): FlexBattleState
function BossGymComedyRules.stepFlexBattle(
	state: FlexBattleState,
	dt: number,
	bossX: number,
	bossZ: number,
	config: ComedyConfig?
): (FlexBattleState, { G08StepEvent })
function BossGymComedyRules.onFlexBattleBossHit(
	state: FlexBattleState,
	userId: number,
	config: ComedyConfig?
): (FlexBattleState, FlexBattleHitOutcome, { G08StepEvent })
function BossGymComedyRules.onFlexBattleBossTailBroken(state: FlexBattleState): (FlexBattleState, boolean)
function BossGymComedyRules.cancelFlexBattle(state: FlexBattleState): FlexBattleState
```

### C. Rules & Edge Cases
1. **Candidate Pool & Selection (Full 8-Pattern Pool)**:
   - `getCandidatePool(113)` and `getCandidatePool(115)` return `{ "G02", "G03", "G01", "G04", "G06", "G05", "G07", "G08" }`. Any other `monsterId` (or NaN/Inf) returns `{}`.
   - `maxPerEncounter = 3` remains unchanged (each B13/B15 fight picks up to 3 distinct patterns out of the 8 candidates with `40s` cooldown and zero repeats).
   - `trySelectComedy` preserves exact nil-default ordering (`G02 -> G03 -> G01 -> G04 -> G06 -> G05 -> G07 -> G08`) and finite `candidateRoll` indexing across remaining unused candidates (`math.floor(roll * count) + 1`).
2. **Podium Placement Solver (`resolveFlexBattlePlacement`)**:
   - Reject (`return nil`) if `arenaRadius <= 0` or any core coordinate is non-finite.
   - Probes candidate points: first arena center `(arenaCenterX, arenaCenterZ)`, then 12 radial candidates at distance `math.min(20, arenaRadius * 0.28)` around `(arenaCenterX, arenaCenterZ)` (`baseAngleRad + i * (2*pi / 12)`).
   - Podium footprint clearance: require distance to arena wall `>= 14.0` studs (`distFromCenter + 14.0 <= arenaRadius`), distance to any doorway `>= (doorway.widthStuds or 16) * 0.5 + 12.0`, and distance to any forbidden circle (e.g. B13 braziers) `>= math.max(0, circle.radius) + 12.0`.
   - Pick the valid candidate with maximum minimum clearance to doorways/forbidden circles (deterministic order tie-break: center first, then lowest angle index). Return `nil` if zero candidates are valid.
   - Set `facingYawRad = math.atan2(arenaCenterX - podiumX, arenaCenterZ - podiumZ)` (or `0` when placed at center, facing `+Z` toward arena front/camera so the front golden dumbbell crest faces players cleanly).
   - Populate `podiumScale`, `deckTopY`, `outerRingRadius`, `innerRingRadius` from `getFlexBattlePodiumScale(ctx.monsterId)`, `getFlexBattleDeckTopY(ctx.monsterId)`, and `getFlexBattleTimingRadii(ctx.monsterId)`.
3. **Round Durations (`getFlexBattleRoundDurations`)**:
   - `idx = math.max(1, math.floor(finiteOr(roundIndex, 1)))`
   - `telegraphSec = math.max(0.55, active.g08TelegraphBaseSec - (idx - 1) * 0.15)` -> R1 `1.15s`, R2 `1.00s`, R3 `0.85s`.
   - `windowSec = math.max(0.35, active.g08WindowBaseSec - (idx - 1) * 0.07)` -> R1 `0.65s`, R2 `0.58s`, R3 `0.51s`.
4. **State Machine (`stepFlexBattle`)**:
   - Non-positive / non-finite `dt` or `resolved == true`: no-op returning `(copy, {})`.
   - Always advance `totalElapsed += dt` and `subPhaseElapsed += dt`.
   - `PodiumDrop`: when `subPhaseElapsed >= active.g08DropSec` (`0.85s`) -> transition to `RunToPodium` (`subPhaseElapsed = 0`), emit `{ kind = "FlexBattleRunStarted", x = podiumX, z = podiumZ }`.
   - `RunToPodium`: check distance `dist(boss, podium) <= 3.5` OR `subPhaseElapsed >= active.g08RunTimeoutSec` (`4.0s`) -> transition to `RoundTelegraph` (`subPhaseElapsed = 0`, `roundIndex = 1`, compute `roundTelegraphSec`/`roundWindowSec`), emit `{ kind = "FlexBattleRoundStarted", roundIndex = 1, playerWins = 0, bossWins = 0, telegraphSec = roundTelegraphSec, windowSec = roundWindowSec }`.
   - `RoundTelegraph`: when `subPhaseElapsed >= roundTelegraphSec` -> transition to `FlexWindow` (`subPhaseElapsed = 0`), emit `{ kind = "FlexBattleWindowOpened", roundIndex = roundIndex, playerWins = playerWins, bossWins = bossWins, windowSec = roundWindowSec }`.
   - `FlexWindow`: when `subPhaseElapsed >= roundWindowSec` (no valid player hit arrived in time) -> `bossWins += 1`, `lastRoundWinner = "Boss"`, `lastWinnerUserId = nil`, `roundShockwaveFired = false`, transition to `RoundResult` (`subPhaseElapsed = 0`), emit `{ kind = "FlexBattleRoundWonByBoss", roundIndex = roundIndex, playerWins = playerWins, bossWins = bossWins, x = podiumX, z = podiumZ, radius = active.g08RoundShockwaveRadius }`.
   - `RoundResult`:
     - If `lastRoundWinner == "Player"`: when `subPhaseElapsed >= active.g08PlayerWinBeatSec` (`0.55s`):
       - If `playerWins >= active.g08WinsRequired` (`2`): transition to `PrideCollapse` (`subPhaseElapsed = 0`), emit `{ kind = "FlexBattlePrideCollapseStarted", playerWins = playerWins, bossWins = bossWins }`.
       - Else: `roundIndex += 1`, compute next `roundTelegraphSec`/`roundWindowSec`, transition to `RoundTelegraph` (`subPhaseElapsed = 0`), emit `{ kind = "FlexBattleRoundStarted", roundIndex = roundIndex, playerWins = playerWins, bossWins = bossWins, telegraphSec = roundTelegraphSec, windowSec = roundWindowSec }`.
     - If `lastRoundWinner == "Boss"`:
       - `norm = subPhaseElapsed / math.max(0.05, active.g08BossShockwaveSec)`
       - If `not roundShockwaveFired` and `norm >= FLEX_BATTLE_SHOCKWAVE_IMPACT_NORMALIZED` (`0.39285715`): set `roundShockwaveFired = true`, `shockwaveCount += 1`, emit `{ kind = "FlexBattleShockwaveImpact", roundIndex = roundIndex, x = podiumX, z = podiumZ, radius = active.g08RoundShockwaveRadius, damageMult = active.g08RoundShockwaveDamageMult, isChampion = false }`. (Guaranteed AT MOST ONCE per round.)
       - When `subPhaseElapsed >= active.g08BossShockwaveSec` (`1.05s`):
         - If `bossWins >= active.g08WinsRequired` (`2`): `roundShockwaveFired = false`, transition to `ChampionPose` (`subPhaseElapsed = 0`), emit `{ kind = "FlexBattleChampionPoseStarted", playerWins = playerWins, bossWins = bossWins, x = podiumX, z = podiumZ, radius = active.g08ChampionShockwaveRadius }`.
         - Else: `roundIndex += 1`, compute next `roundTelegraphSec`/`roundWindowSec`, transition to `RoundTelegraph` (`subPhaseElapsed = 0`), emit `{ kind = "FlexBattleRoundStarted", roundIndex = roundIndex, playerWins = playerWins, bossWins = bossWins, telegraphSec = roundTelegraphSec, windowSec = roundWindowSec }`.
   - `PrideCollapse`: when `subPhaseElapsed >= active.g08CollapseSec` (`1.90s`) -> transition to `Resolved_PlayerWin` (`resolved = true`, `grantCollapseDownReward = true`, `downDurationSec = active.g08CollapseDownSec` (`5.5s`)), emit `{ kind = "FlexBattleCollapseKnockdown", playerWins = playerWins, bossWins = bossWins }`.
   - `ChampionPose`:
     - `norm = subPhaseElapsed / math.max(0.05, active.g08ChampionPoseSec)`
     - If `not roundShockwaveFired` and `norm >= FLEX_BATTLE_SHOCKWAVE_IMPACT_NORMALIZED` (`0.39285715`): set `roundShockwaveFired = true`, `shockwaveCount += 1`, emit `{ kind = "FlexBattleShockwaveImpact", roundIndex = roundIndex, x = podiumX, z = podiumZ, radius = active.g08ChampionShockwaveRadius, damageMult = active.g08ChampionShockwaveDamageMult, isChampion = true }`. (Guaranteed AT MOST ONCE.)
     - When `subPhaseElapsed >= active.g08ChampionPoseSec` (`1.05s`) -> transition to `Exhausted` (`subPhaseElapsed = 0`), emit `{ kind = "FlexBattleExhausted", playerWins = playerWins, bossWins = bossWins }`.
   - `Exhausted`: when `subPhaseElapsed >= active.g08ExhaustedSec` (`1.80s`) -> transition to `Resolved_BossWin` (`resolved = true`, `grantCollapseDownReward = false`, `downDurationSec = 0`), emit `{ kind = "FlexBattleCompleted", playerWins = playerWins, bossWins = bossWins }`.
5. **Existing Attack Input Handler (`onFlexBattleBossHit`)**:
   - Reject non-finite `userId` or `resolved == true` -> return `(copy, "Ignored", {})`.
   - If `subPhase == "RoundTelegraph"`:
     - If `subPhaseElapsed < active.g08EarlyGraceSec` (`0.20s`): return `(copy, "Ignored", {})` *(trailing swing from previous beat is not penalized)*.
     - Otherwise: set `next.earlyLockoutUntil[userId] = next.totalElapsed + active.g08EarlyLockoutSec` (`0.40s`), return `(next, "EarlyLockedOut", { { kind = "FlexBattleEarlyMiss", roundIndex = next.roundIndex, userId = userId } })`.
   - If `subPhase == "FlexWindow"`:
     - Check `lockoutUntil = state.earlyLockoutUntil[userId]`: if `lockoutUntil ~= nil and state.totalElapsed < lockoutUntil`, return `(copy, "LockedOut", {})`.
     - Otherwise: `next.playerWins += 1`, `next.lastRoundWinner = "Player"`, `next.lastWinnerUserId = userId`, `next.subPhase = "RoundResult"`, `next.subPhaseElapsed = 0`, `next.roundShockwaveFired = false`, return `(next, "PlayerRoundWon", { { kind = "FlexBattleRoundWonByPlayer", roundIndex = next.roundIndex, playerWins = next.playerWins, bossWins = next.bossWins, userId = userId, x = next.podiumX, z = next.podiumZ } })`.
   - In all other subPhases (`PodiumDrop`, `RunToPodium`, `RoundResult`, `PrideCollapse`, `ChampionPose`, `Exhausted`): return `(copy, "Ignored", {})`.
6. **Cancellation Priority**:
   - `onFlexBattleBossTailBroken(state)`: if `resolved == false` (any active subPhase), transition to `"Cancelled_TailBroken"`, `resolved = true`, `grantCollapseDownReward = false`, `downDurationSec = 0`, return `(nextState, true)`.
   - `cancelFlexBattle(state)`: if `resolved == false`, transition to `"Cancelled_Aborted"`, `resolved = true`, `grantCollapseDownReward = false`, `downDurationSec = 0`.
7. **Shockwave Hit Evaluator (`evaluateFlexBattleShockwaveHit`)**:
   - Return `false` if any argument is non-finite or `radius <= 0`.
   - Return `(targetX - originX)^2 + (targetZ - originZ)^2 <= radius * radius`.
8. **`ConstDataSheet.xlsx` & `DungeonTableLoader.luau`**:
   - Append these 8 rows to `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` (then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`):

| Key | Value | Type | Desc |
|---|---:|---|---|
| `BossG08WinsRequired` | `2` | `number` | G08 Flex Battle rounds required to win (Best of 3) |
| `BossG08TelegraphBaseSec` | `1.15` | `number` | G08 Round 1 pose telegraph duration in seconds |
| `BossG08WindowBaseSec` | `0.65` | `number` | G08 Round 1 valid attack timing window in seconds |
| `BossG08EarlyLockoutSec` | `0.4` | `number` | G08 per-player early-attack spam lockout duration in seconds |
| `BossG08RoundShockwaveRadius` | `22` | `number` | G08 boss round-win flex shockwave radius in studs |
| `BossG08ChampionShockwaveRadius` | `26` | `number` | G08 boss champion finale shockwave radius in studs |
| `BossG08ChampionShockwaveDamageMult` | `1.25` | `number` | G08 boss champion finale shockwave damage multiplier |
| `BossG08CollapseDownSec` | `5.5` | `number` | G08 boss GroggyExpose knockdown duration after player 2-win victory |

   - Wire all 8 defaults into `DungeonTableLoader.luau` (`DEFAULT_CONSTS` + `BossGymComedyRules.resolveConfig({...})`).

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/BossGymComedyRules.spec.luau` verifies: B13/B15 pool `{ "G02", "G03", "G01", "G04", "G06", "G05", "G07", "G08" }`, deterministic `candidateRoll` & nil-default ordering across 8 patterns with `maxPerEncounter = 3`, measured `TASK-305` constants (`B13 podiumScale = 1.22`, `B15 = 1.00`, `B13 deckTopY = 1.0004`, `B15 = 0.82`, `radii = 22->12 / 22->11`, `collapseBaselineLift = 0.10 / 0.20`, `impactNormalized = 0.39285715`), podium placement solver (center preference, doorways, B13 braziers, all-blocked `nil`), `PodiumDrop -> RunToPodium` arrival & timeout, round duration shortening across R1..R3, `onFlexBattleBossHit` early grace (`< 0.20s`), per-`userId` early lockout (`0.40s`) blocking spammer while teammate counters cleanly, 2-0 / 2-1 player victory -> `PrideCollapse` -> `Resolved_PlayerWin` (`5.5s`), boss 2-0 win -> single round shockwave (`R=22`) + single champion shockwave (`R=26`, `1.25x`) -> `Exhausted` -> `Resolved_BossWin`, `evaluateFlexBattleShockwaveHit`, Tail-break & abort cancellations across all subPhases, NaN/Inf guards, and `DungeonTableLoader` `BossG08*` const loading.
- [ ] `tests/sim/BossGymComedy.spec.luau` deterministically simulates: solo 2-0 player win -> `5.5s` `GroggyExpose`, 4-player party with early spammer + clean teammate counter -> 2-1 player win, boss 2-0 win -> shockwaves -> `Exhausted` -> `Resolved_BossWin`, Tail-break cancellation mid-round/mid-collapse, and 8-candidate pool scheduling respecting `maxPerEncounter = 3` and `40s` cooldown.
- [ ] `tests/unit/BossGymComedyDomain.spec.luau` passes cleanly with ONLY the 17 `candidateRoll` lines updated (`458, 538, 597`: `0.25 -> 0.18`; `725, 907, 980`: `0.42 -> 0.31`; `1039, 1130, 1227, 1269`: `0.50 -> 0.43`; `1299, 1426, 1467, 1508`: `0.64 -> 0.56`; `1535, 1607`: `0.78 -> 0.68`; `1820`: `0.92 -> 0.81`).
- [ ] Zero Roblox engine globals inside `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` ran cleanly after editing `ConstDataSheet.xlsx`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-305.md (Delivery Record) and docs/tasks/TASK-306.md, and implement strictly within TASK-306's Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (especially DungeonRuntimeDomain, DungeonRuntimeAdapter, BossCombatFSM, BossPoseRules, CheatRules, BossClipTimingConfig, client UI/VFX, Boss.model.json, or any lobby/Pen files). In tests/unit/BossGymComedyDomain.spec.luau, ONLY update the 17 `candidateRoll` lines (458, 538, 597: 0.25 -> 0.18; 725, 907, 980: 0.42 -> 0.31; 1039, 1130, 1227, 1269: 0.50 -> 0.43; 1299, 1426, 1467, 1508: 0.64 -> 0.56; 1535, 1607: 0.78 -> 0.68; 1820: 0.92 -> 0.81).
Edit ConstDataSheet.xlsx (never hand-edit ConstDataSheet.txt) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossGymComedy -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-306.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
