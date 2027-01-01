# TASK-298: G05 Push-Up Madness Pure State Machine, Alternating Cross Shockwaves, Back-Plate Stack Solver, Scheduler Expansion & Deterministic Tests

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(pure-Luau G05 state machine, alternating `+`/`×` 4-lane cross shockwave hit geometry, 1->2->3 back-plate load threshold & overload-crush FSM, mat placement & prone pitch/back-plate helpers incorporating `TASK-297`'s measured B13/B15 constants, scheduler expansion to `{ "G02", "G03", "G01", "G04", "G06", "G05" }`, `BossClipTimingConfig` `Boss_Gym_Exercise_PushUp` entry, `ConstDataSheet.xlsx` sync via `DungeonTableLoader`, and deterministic Lune unit/simulation tests)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (PASS 1396/1396 tests; filtered BossGymComedy 125/125)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Extend `BossGymComedyRules.luau` with the 100% pure-Luau **G05: Push-Up Madness (`팔굽혀펴기 충격파`)** mat placement solver, 5-rep escalating push-up FSM emitting alternating 4-lane `+` / `×` ground shockwaves (with pure 2D lane hit detection leaving 45° safe lanes), 1→2→3 back-stacked `G03WeightPlate` overload-crush mechanic (`5.0s` `GroggyExpose` via `Boss_Common_Knockdown_Loop`), and measured `TASK-297` B13/B15 prone pitch & back-plate transform helpers; expand B13/B15 comedy scheduling to `{ "G02", "G03", "G01", "G04", "G06", "G05" }`; add `Boss_Gym_Exercise_PushUp` to `BossClipTimingConfig.luau` and 8 `BossG05*` rows to `ConstDataSheet.xlsx`; and verify all boundaries and B13/B15 timelines via deterministic Lune unit & simulation tests.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` *(extend pure rules with G05 types, measured `TASK-297` constants, mat scale/topY/trim/pitch/back-plate helpers, mat placement solver, alternating `+`/`×` 4-lane shockwave hit evaluator, G05 push-up FSM, `ActiveComedyState` union, and `{ "G02", "G03", "G01", "G04", "G06", "G05" }` pilot candidate pool — zero Roblox engine globals)*
- `src/ReplicatedStorage/Shared/Config/BossClipTimingConfig.luau` *(add measured `Boss_Gym_Exercise_PushUp = entry(1.533, true, nil, nil)` from `TASK-297` Delivery Record in alphabetical order inside `CLIPS`)*
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` *(append 8 `BossG05*` tuning rows, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` to regenerate `ConstDataSheet.txt` — NEVER hand-edit `.txt`)*
- `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau` *(add the 8 `BossG05*` defaults to `DEFAULT_CONSTS` and pass them into `BossGymComedyRules.resolveConfig(...)`)*
- `tests/unit/BossGymComedyDomain.spec.luau` *(ONLY update the 14 existing `candidateRoll` lines so G03/G01/G04/G06 keep their exact indices when the pilot pool expands from 5 to 6 candidates: lines `458, 538, 597` change `0.35` -> `0.25`; lines `725, 907, 980` change `0.50` -> `0.42`; lines `1039, 1130, 1227, 1269` change `0.70` -> `0.58`; lines `1299, 1426, 1467, 1508` change `0.90` -> `0.75`. Make ZERO other changes to this file)*
- `tests/unit/BossGymComedyRules.spec.luau` *(update B13/B15 pool tests for `{ "G02", "G03", "G01", "G04", "G06", "G05" }` + add exhaustive G05 unit tests for mat scale/topY/trim/pitch/back-plate helpers, rep speed-mult & `+`/`×` alternating wave patterns, 4-lane cross hit geometry + 45° safe lanes, mat placement solver, full `MatDrop` -> `RunningToMat` -> `PushUpMadness` (5 reps, single shockwave per rep at `45/46` with zero duplicate at `bottomNormalized`) -> `FinisherFlex` -> `Exhausted` -> `Resolved_Completed`, back-plate 0->1->2->3 damage escalation -> `CrushCollapse` -> `Resolved_Crushed` (`5.0s`), Tail-break & abort cancellations across all subPhases, NaN/Inf guards, `BossClipTimingConfig` `Boss_Gym_Exercise_PushUp` entry, and `BossG05*` const loading)*
- `tests/sim/BossGymComedy.spec.luau` *(add deterministic B13/B15 G05 simulations: full 5-rep alternating `+`/`×` shockwave & safe-lane completion -> `FinisherFlex` -> `Exhausted` -> `Resolved_Completed`, 3-plate overload crush mid-rep -> `CrushCollapse` -> `5.0s` `GroggyExpose`, Tail-break cancellation mid-push-up & mid-collapse, and 6-candidate encounter scheduling respecting `maxPerEncounter = 3` and `40s` cooldown)*

### Out of Scope (Do NOT touch)
- `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `BossCombatFSM.luau`, `BossPoseRules.luau`, `CheatRules.luau`, `CheatRuntimeAdapter.luau` (`TASK-299`, owned by Antigravity `Gemini Neon`)
- Client HUD, localization (`WildHunter.csv`), VFX, SFX (`SoundDataSheet.xlsx`), `BossGymComedyVfx.luau`, `DungeonHudController.client.luau`, `BossTelegraphController.luau`, `BossCutsceneDriver.luau`, `CheatController.client.luau` (`TASK-300`, owned by Cursor `Grok 4.7 High`)
- Any lobby / Pen / CompanionGradeVisual / Environment files
- Roblox Studio prefabs or `src/ReplicatedStorage/Animations/Boss.model.json` (`TASK-297` already DONE) or `default.project.json`

## 3. Reference
- Measured Studio constants, clip timings, prone pitch correction & back-plate transform contract: `docs/tasks/TASK-297.md` (`## Delivery Record`)
- Design rules: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 2 `전투 시간과 발동 규칙`, Section 4 `G05 Push-Up Madness`, Section 5 `애니메이션과 모델 제작`)
- Existing G02/G03/G01/G04/G06 pure rules: `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau`

## 4. Specification & Data Contracts

### A. Measured Constants from `TASK-297` Delivery Record
- **Verified Native Clips (`HasARD = true` on B13 & B15)**:
  - `PUSHUP_CLIP_NAME = "Boss_Gym_Exercise_PushUp"` (`lengthSec = 1.5333333`, looped — add `Boss_Gym_Exercise_PushUp = entry(1.533, true, nil, nil)` to `BossClipTimingConfig.luau`)
  - `PUSHUP_CRUSH_CLIP_NAME = "Boss_Common_Knockdown_Loop"` *(recommended by `TASK-297` — preserves prone crush silhouette with `0.14s` crossfade; do NOT use `Boss_Gym_Defeat_FallBack`)*
  - `PUSHUP_CLIP_LENGTH_SEC = 1.5333333`
  - `PUSHUP_BOTTOM_NORMALIZED = 1 / 46` (`0.02173913`)
  - `PUSHUP_IMPACT_NORMALIZED = 45 / 46` (`0.97826087`, single wave trigger per rep; never re-trigger at bottom)
  - `PUSHUP_REP_SPEED_MULTS = { 1.00, 1.10, 1.22, 1.38, 1.55 }`
  - `PUSHUP_MAX_BACK_PLATES = 3`
- **`G05PushUpMat` Geometry, Contact & Back-Plate Constants (`TASK-297` Delivery Record)**:
  - `PUSHUP_MAT_DIST_RATIO = 18 / 75` *(18 studs on R = 75 arena; facing inward `-Z` toward center)*
  - `PUSHUP_MAT_TOP_Y = 0.43` *(`matTopY = 0.43 * matScale`; B13 = `1.118`, B15 = `0.731`)*
  - `PUSHUP_BOSS_FORWARD_OFFSET_Z = 0`
  - `PUSHUP_ARRIVAL_TOLERANCE_STUDS = 2.5`
  - `matScale = 2 * bossScale` (clamped `[1.0, 4.0]`, default `2.0`; B13 `1.30` -> `2.60`, B15 `0.85` -> `1.70`)
  - Downward contact trim (`pushUpDownwardTrim`):
    - B13 (`monsterId == 113`): `1.55`
    - B15 (`monsterId == 115`): `1.04`
    - Fallback: `1.30`
  - Prone toe-lift pitch correction profile (`getPushUpPitchProfile(monsterId)`):
    - B13 (`113`): `{ spineBaseY = -7.80536, spineSpan = 6.2721, dipPitchDeg = 2.8, extendPitchDeg = -1.2 }`
    - B15 (`115`): `{ spineBaseY = -5.1873, spineSpan = 3.882, dipPitchDeg = 2.3, extendPitchDeg = -1.2 }`
    - Fallback: `{ spineBaseY = -6.5, spineSpan = 5.0, dipPitchDeg = 2.5, extendPitchDeg = -1.2 }`
  - Back-stacked `G03WeightPlate` profile (`getPushUpBackPlateProfile(monsterId, bossScale)`):
    - `plateScale = 2.22 * safeBossScale` (B13 `2.886`, B15 `1.887`)
    - `stackSpacingStuds = 1.045 * safeBossScale` (B13 `1.3585`, B15 `0.88825`)
    - `backHeightFactor`: B13 (`113`) = `3.32`, B15 (`115`) = `2.91`, fallback = `3.10`
    - `backHeightDropU = 0.30` (`h - 0.30 * u`)
    - `backOffsetZFactor = 0.80` (`+0.80 * s`)
    - `backTiltDeg = 16.0` (`Rx(16° * u) * Translate(0, (j - 1) * stackSpacingStuds, 0) * Rz(90°)`)

### B. `BossGymComedyRules.luau` Extended Types & API
Preserve ALL existing G02, G03, G01, G04, and G06 exported types, constants, and function signatures with 100% backward compatibility.

```luau
export type ComedyPatternId = "G02" | "G03" | "G01" | "G04" | "G06" | "G05"

-- Extend ComedyConfig with 12 G05 fields (keeping all existing fields intact):
export type ComedyConfig = {
	-- existing G02/G03/G01/G04/G06/shared fields ...
	g05DropSec: number,             -- default 0.75 (mat drop-in beat before boss runs)
	g05RunTimeoutSec: number,       -- default 3.00 (approach timeout)
	g05TotalReps: number,           -- default 5 (number of alternating + / x push-up reps)
	g05ShockwaveDamageMult: number, -- default 0.85 (per-rep cross shockwave damage multiplier)
	g05FinisherDamageMult: number,  -- default 1.10 (completion chest-pump finisher pulse damage multiplier)
	g05LaneHalfWidth: number,       -- default 5.50 (half-width of each of the 4 shockwave lanes in studs)
	g05LaneLength: number,          -- default 68.0 (reach of each shockwave lane from mat center in studs)
	g05CrushDpsSec: number,         -- default 2.60 (reference party DPS seconds required to stack 3 plates & crush boss)
	g05CrushCollapseSec: number,    -- default 0.55 (brief crush-flatten beat before GroggyExpose)
	g05CrushDownSec: number,        -- default 5.00 (GroggyExpose duration after 3-plate overload crush)
	g05FinisherFlexSec: number,     -- default 1.15 (chest-pump flex duration on 5-rep completion; pulse fires at 0.55s)
	g05ExhaustedSec: number,        -- default 2.00 (brief post-completion exhaustion)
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
	faceX: number, -- unit inward vector (-Z of mat, boss head facing)
	faceZ: number,
	rearX: number, -- unit outward vector (+Z of mat, boss feet/tail)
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
	repIndex: number,              -- 0 before start, 1..totalReps during PushUpMadness
	totalReps: number,             -- default 5
	repElapsed: number,
	repDurationSec: number,        -- PUSHUP_CLIP_LENGTH_SEC / speedMult
	repSpeedMult: number,          -- 1.00..1.55
	wavePattern: PushUpWavePattern, -- "Plus" on odd reps (1,3,5), "Cross" on even reps (2,4)
	repShockwaveFired: boolean,
	shockwavesEmitted: number,
	finisherPulseFired: boolean,
	backLoadDamage: number,
	backLoadThreshold: number,
	backPlates: number,            -- 0..3
	laneHalfWidth: number,
	laneLength: number,
	shockwaveDamageMult: number,
	finisherDamageMult: number,
	resolved: boolean,
	grantCrushDownReward: boolean,
	downDurationSec: number,
}

export type ActiveComedyState = MirrorState | SquatState | ProteinState | KettlebellState | TreadmillState | PushUpState

-- New Pure API (never mutates caller inputs; returns fresh copies)
function BossGymComedyRules.computePushUpMatScale(bossScale: number?, monsterId: number?): number
function BossGymComedyRules.computePushUpMatTopY(matScale: number): number
function BossGymComedyRules.getPushUpDownwardTrim(monsterId: number?): number
function BossGymComedyRules.getPushUpPitchProfile(monsterId: number?): PushUpPitchProfile
function BossGymComedyRules.computePushUpPitchDeg(monsterId: number?, spineLocalY: number): (number, number) -- (pitchDeg, clampedU)
function BossGymComedyRules.getPushUpBackPlateProfile(monsterId: number?, bossScale: number?): PushUpBackPlateProfile
function BossGymComedyRules.getPushUpRepSpeedMult(repIndex: number): number
function BossGymComedyRules.getPushUpWavePattern(repIndex: number): PushUpWavePattern
function BossGymComedyRules.computePushUpBackLoadThreshold(referencePartyDps: number, config: ComedyConfig?): number
function BossGymComedyRules.resolvePushUpPlacement(ctx: PushUpPlacementContext): PushUpPlacement?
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
function BossGymComedyRules.createPushUpState(
	instanceId: number,
	placement: PushUpPlacement,
	monsterId: number,
	referencePartyDps: number,
	startedAt: number,
	config: ComedyConfig?
): PushUpState
function BossGymComedyRules.stepPushUp(
	state: PushUpState,
	dt: number,
	bossX: number,
	bossZ: number,
	config: ComedyConfig?
): (PushUpState, { G05StepEvent })
function BossGymComedyRules.applyPushUpBackDamage(
	state: PushUpState,
	damage: number,
	config: ComedyConfig?
): (PushUpState, boolean, boolean) -- (nextState, plateCountIncreased, crushed)
function BossGymComedyRules.onPushUpBossTailBroken(state: PushUpState): (PushUpState, boolean)
function BossGymComedyRules.cancelPushUp(state: PushUpState): PushUpState
```

### C. Rules & Edge Cases
1. **Candidate Pool & Selection**:
   - `getCandidatePool(113)` and `getCandidatePool(115)` return `{ "G02", "G03", "G01", "G04", "G06", "G05" }`. Any other `monsterId` (or NaN/Inf) returns `{}`.
   - `maxPerEncounter = 3` remains unchanged (each B13/B15 fight picks up to 3 distinct patterns out of the 6 candidates with 40s cooldown and zero repeats).
   - `trySelectComedy` preserves exact nil-default ordering (`"G02"` -> `"G03"` -> `"G01"` -> `"G04"` -> `"G06"` -> `"G05"`) and finite `candidateRoll` indexing across remaining unused candidates (`[0, 1/6) -> G02`, `[1/6, 2/6) -> G03`, `[2/6, 3/6) -> G01`, `[3/6, 4/6) -> G04`, `[4/6, 5/6) -> G06`, `[5/6, 1) -> G05` when all 6 are unused).
2. **Scale, Elevation, Pitch & Back-Plate Helpers (`TASK-297` Measured)**:
   - `computePushUpMatScale(bossScale, monsterId)`:
     - If `isFinite(bossScale)` and `bossScale > 0`, return `math.clamp(math.round((bossScale * 2) * 100) / 100, 1.0, 4.0)`.
     - Else if `monsterId == 113` -> `2.60`; else if `monsterId == 115` -> `1.70`; else `2.00`.
   - `computePushUpMatTopY(matScale)`: `PUSHUP_MAT_TOP_Y * safeScale` (`0.43 * safeScale`, default `safeScale = 2.0`).
   - `getPushUpDownwardTrim(monsterId)`: `113 -> 1.55`, `115 -> 1.04`, else `1.30`.
   - `computePushUpPitchDeg(monsterId, spineLocalY)`:
     - Uses `getPushUpPitchProfile(monsterId)`.
     - `u = math.clamp((finiteOr(spineLocalY, profile.spineBaseY) - profile.spineBaseY) / profile.spineSpan, 0, 1)`
     - `pitchDeg = profile.dipPitchDeg * (1 - u) + profile.extendPitchDeg * u`
     - Returns `(pitchDeg, u)`.
   - `getPushUpBackPlateProfile(monsterId, bossScale)`:
     - `safeBossScale = if isFinite(bossScale) and bossScale > 0 then bossScale elseif monsterId == 113 then 1.30 elseif monsterId == 115 then 0.85 else 1.0`
     - Returns `{ plateScale = 2.22 * safeBossScale, stackSpacingStuds = 1.045 * safeBossScale, backHeightFactor = (113 -> 3.32, 115 -> 2.91, else 3.10), backHeightDropU = 0.30, backOffsetZFactor = 0.80, backTiltDeg = 16.0 }`.
   - `getPushUpRepSpeedMult(repIndex)`: clamps `math.floor(finiteOr(repIndex, 1))` to `1..#PUSHUP_REP_SPEED_MULTS` and returns `{ 1.00, 1.10, 1.22, 1.38, 1.55 }[idx]`.
   - `getPushUpWavePattern(repIndex)`: odd reps (`1, 3, 5, ...`) return `"Plus"`, even reps (`2, 4, ...`) return `"Cross"`.
   - `computePushUpBackLoadThreshold(referencePartyDps, config)`: `math.max(1, finitePositive(referencePartyDps, 1) * active.g05CrushDpsSec)`.
3. **Mat Placement Solver (`resolvePushUpPlacement`)**:
   - Reject (`return nil`) if `arenaRadius <= 0` or any core coordinate is non-finite.
   - Probes 16 evenly spaced angles (`angle = baseAngleRad + i * (2*pi/16)`, `i = 0..15`) at `dist = arenaRadius * (18 / 75)` (`18` studs on R=75).
   - Outward unit vector (`+Z` rear/feet): `rearX = math.cos(angle)`, `rearZ = math.sin(angle)`.
   - Inward unit vector (`-Z` front/head): `faceX = -rearX`, `faceZ = -rearZ`.
   - `matX = centerX + rearX * dist`, `matZ = centerZ + rearZ * dist`.
   - Reject candidate if `matPos` is within `(doorway.widthStuds or 16) * 0.5 + 10` of any doorway, OR within `math.max(0, circle.radius) + 12` of any forbidden circle (e.g. B13 braziers), OR `dist + 8.4 * matScale > arenaRadius - 8.0`.
   - Prefer valid candidates whose `dist(boss, mat)` is within `[8, 48]` studs (closest to `20` studs, deterministic lowest-index tie-break); fallback to max min-clearance; return `nil` if zero valid candidates.
4. **Alternating 4-Lane Cross Shockwave Hit Geometry (`evaluatePushUpCrossHit`)**:
   - Return `false` if any numeric argument is non-finite or `laneHalfWidth <= 0` or `laneLength <= 0`.
   - Normalize `(faceX, faceZ)` (fallback `(0, -1)`). Compute `rightX = -fz`, `rightZ = fx`.
   - Local offsets: `dx = targetX - matX`, `dz = targetZ - matZ`.
   - `lz = dx * fx + dz * fz`, `lx = dx * rightX + dz * rightZ`.
   - Radial check: if `lx * lx + lz * lz > laneLength * laneLength`, return `false`.
   - If `wavePattern == "Plus"`: return `math.abs(lx) <= laneHalfWidth or math.abs(lz) <= laneHalfWidth`.
   - If `wavePattern == "Cross"`: rotate 45° (`INV_SQRT2 = math.sqrt(0.5)`): `rx = (lx + lz) * INV_SQRT2`, `rz = (-lx + lz) * INV_SQRT2`; return `math.abs(rx) <= laneHalfWidth or math.abs(rz) <= laneHalfWidth`.
5. **G05 State Machine (`stepPushUp`)**:
   - Non-positive / non-finite `dt` or `resolved == true`: no-op returning `(copy, {})`.
   - `MatDrop`: after `g05DropSec` (`0.75s`) -> `RunningToMat` (emits `"PushUpRunStarted"`).
   - `RunningToMat`: if `dist(boss, mat) <= 2.5` OR `subPhaseElapsed >= g05RunTimeoutSec` (`3.0s`) -> `PushUpMadness` (`subPhaseElapsed = 0`, `repIndex = 1`, `repElapsed = 0`, `repSpeedMult = getPushUpRepSpeedMult(1)`, `repDurationSec = PUSHUP_CLIP_LENGTH_SEC / repSpeedMult`, `wavePattern = "Plus"`, `repShockwaveFired = false`, emits `"PushUpStarted"` then `"PushUpRepStarted"`).
   - `PushUpMadness`:
     - Advance `repElapsed += dt`.
     - `norm = repElapsed / math.max(0.05, repDurationSec)`.
     - If `not repShockwaveFired` and `norm >= PUSHUP_IMPACT_NORMALIZED` (`45 / 46`): set `repShockwaveFired = true`, `shockwavesEmitted += 1`, emit `"PushUpShockwave"` (guaranteed AT MOST ONCE per rep, even on large `dt`, and never re-fired at `bottomNormalized`).
     - If `repElapsed >= repDurationSec`:
       - If `repIndex < totalReps`: increment `repIndex += 1`, `repElapsed = 0`, update `repSpeedMult = getPushUpRepSpeedMult(repIndex)`, `repDurationSec = PUSHUP_CLIP_LENGTH_SEC / repSpeedMult`, `wavePattern = getPushUpWavePattern(repIndex)`, `repShockwaveFired = false`, emit `"PushUpRepStarted"`.
       - Else (finished final rep): transition to `FinisherFlex` (`subPhaseElapsed = 0`, `finisherPulseFired = false`, emit `"PushUpFinisherFlex"`).
   - `CrushCollapse`: after `g05CrushCollapseSec` (`0.55s`) -> `Resolved_Crushed` (`resolved = true`, `grantCrushDownReward = true`, `downDurationSec = active.g05CrushDownSec` (`5.0s`), emits `"PushUpCrushKnockdown"`).
   - `FinisherFlex`:
     - At `subPhaseElapsed >= 0.55` (if `not finisherPulseFired`): set `finisherPulseFired = true`, emit `"PushUpFinisherPulse"`.
     - At `subPhaseElapsed >= g05FinisherFlexSec` (`1.15s`): transition to `Exhausted` (`subPhaseElapsed = 0`, emit `"PushUpExhausted"`).
   - `Exhausted`: after `g05ExhaustedSec` (`2.0s`) -> `Resolved_Completed` (`resolved = true`, `grantCrushDownReward = false`, `downDurationSec = 0`, emits `"PushUpCompleted"`).
6. **Back-Plate Damage Accumulation (`applyPushUpBackDamage`) & Cancellation Priority**:
   - Valid ONLY while `resolved == false` and `subPhase == "PushUpMadness"` and `isFinite(damage)` and `damage > 0`. Otherwise return `(copy, false, false)`.
   - `nextDamage = math.min(state.backLoadThreshold, state.backLoadDamage + damage)`
   - `ratio = nextDamage / math.max(1e-6, state.backLoadThreshold)`
   - `nextPlates = if ratio >= 1 - 1e-6 then 3 elseif ratio >= (2 / 3) - 1e-6 then 2 elseif ratio >= (1 / 3) - 1e-6 then 1 else 0`
   - `plateIncreased = nextPlates > state.backPlates`
   - If `nextPlates >= PUSHUP_MAX_BACK_PLATES` (`3`): transition immediately to `subPhase = "CrushCollapse"`, `subPhaseElapsed = 0`, `backPlates = 3`, `backLoadDamage = state.backLoadThreshold`, return `(nextState, plateIncreased, true)`.
   - Else stay in `PushUpMadness` and return `(nextState, plateIncreased, false)`.
   - `onPushUpBossTailBroken(state)`: if `resolved == false` (any active subPhase including `PushUpMadness`, `CrushCollapse`, `FinisherFlex`, `Exhausted`), transition to `"Cancelled_TailBroken"`, `resolved = true`, `grantCrushDownReward = false`, `downDurationSec = 0`, return `(nextState, true)`.
   - `cancelPushUp(state)`: if `resolved == false`, transition to `"Cancelled_Aborted"`, `resolved = true`, `grantCrushDownReward = false`, `downDurationSec = 0`.
7. **`BossClipTimingConfig.luau`**:
   - Add in alphabetical order inside `CLIPS`:
     - `Boss_Gym_Exercise_PushUp = entry(1.533, true, nil, nil),`
8. **`ConstDataSheet.xlsx` & `DungeonTableLoader.luau`**:
   - Append these 8 rows to `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` (then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`):

| Key | Value | Type | Desc |
|---|---:|---|---|
| `BossG05TotalReps` | `5` | `number` | G05 push-up rep count with alternating plus and cross ground shockwaves |
| `BossG05ShockwaveDamageMult` | `0.85` | `number` | G05 per-rep alternating cross shockwave damage multiplier |
| `BossG05FinisherDamageMult` | `1.1` | `number` | G05 completion chest-pump finisher pulse damage multiplier |
| `BossG05LaneHalfWidth` | `5.5` | `number` | G05 half-width in studs of each of the 4 shockwave lanes |
| `BossG05LaneLength` | `68` | `number` | G05 reach in studs of each shockwave lane from mat center |
| `BossG05CrushDpsSec` | `2.6` | `number` | G05 reference party DPS seconds required during push-ups to stack 3 back plates and crush boss |
| `BossG05CrushDownSec` | `5` | `number` | G05 boss knockdown GroggyExpose duration after 3-plate overload crush |
| `BossG05ExhaustedSec` | `2` | `number` | G05 brief exhaustion duration after completing all 5 push-up reps |

   - Wire all 8 defaults into `DungeonTableLoader.luau` (`DEFAULT_CONSTS` + `BossGymComedyRules.resolveConfig({...})`).

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/BossGymComedyRules.spec.luau` verifies: B13/B15 pool `{ "G02", "G03", "G01", "G04", "G06", "G05" }`, deterministic `candidateRoll` & nil-default ordering across 6 patterns with `maxPerEncounter = 3`, mat scale (`B13=2.60`, `B15=1.70`) / `matTopY` (`1.118` / `0.731`) / downward trims (`1.55` / `1.04`) / prone pitch curve / back-plate profile (`plateScale`, `stackSpacingStuds`, `backHeightFactor`), 5-rep escalating `speedMult` (`1.00..1.55`) & alternating `"Plus"/"Cross"` wave patterns, `evaluatePushUpCrossHit` (hits on all 4 lanes, misses in 45° safe lanes at melee range, misses beyond `laneLength`, rejects NaN/Inf), placement solver (doorways, B13 braziers, all-blocked `nil`), full 5-rep completion -> `FinisherFlex` (`PushUpFinisherPulse` once) -> `Exhausted` -> `Resolved_Completed`, back-plate 0->1->2->3 damage escalation -> `CrushCollapse` -> `Resolved_Crushed` (`5.0s`), Tail-break & abort cancellations across all subPhases, `BossClipTimingConfig` `Boss_Gym_Exercise_PushUp` entry, and `DungeonTableLoader` `BossG05*` const loading.
- [ ] `tests/sim/BossGymComedy.spec.luau` deterministically simulates: B13/B15 G05 full 5-rep alternating `+`/`×` completion, 3-plate overload crush mid-rep -> `5.0s` `GroggyExpose`, Tail-break cancellation mid-push-up & mid-collapse, and 6-candidate pool scheduling respecting `maxPerEncounter = 3` and `40s` cooldown.
- [ ] `tests/unit/BossGymComedyDomain.spec.luau` passes cleanly with ONLY the 14 `candidateRoll` lines updated (`458, 538, 597`: `0.35 -> 0.25`; `725, 907, 980`: `0.50 -> 0.42`; `1039, 1130, 1227, 1269`: `0.70 -> 0.58`; `1299, 1426, 1467, 1508`: `0.90 -> 0.75`).
- [ ] Zero Roblox engine globals inside `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` ran cleanly after editing `ConstDataSheet.xlsx`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-297.md (Delivery Record) and docs/tasks/TASK-298.md, and implement strictly within TASK-298's Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (especially DungeonRuntimeDomain, DungeonRuntimeAdapter, BossCombatFSM, BossPoseRules, CheatRules, client UI/VFX, Boss.model.json, or any lobby/Pen files). In tests/unit/BossGymComedyDomain.spec.luau, ONLY update the 14 `candidateRoll` lines (458, 538, 597: 0.35 -> 0.25; 725, 907, 980: 0.50 -> 0.42; 1039, 1130, 1227, 1269: 0.70 -> 0.58; 1299, 1426, 1467, 1508: 0.90 -> 0.75).
Edit ConstDataSheet.xlsx (never hand-edit ConstDataSheet.txt) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossGymComedy -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-298.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
