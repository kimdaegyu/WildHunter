# TASK-281: G03 Overhead Squat Pure State Machine, Scheduler Expansion, ConstDataSheet & Deterministic Tests

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(pure-Luau G03 state machine & barbell placement solver, scheduler expansion to G02+G03, `BossClipTimingConfig` timing entries, `ConstDataSheet.xlsx` sync via `DungeonTableLoader`, and deterministic Lune unit/simulation tests)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (PASS 1319/1319 tests; filtered BossGymComedy 49/49)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Extend `BossGymComedyRules.luau` with the 100% pure-Luau **G03: One More Rep (Overhead Squat)** placement solver, 5-rep progressive overload state machine, single-shockwave-per-rep latch, and 3x leg-knockdown vulnerability window using `TASK-280`'s measured Studio timings; expand B13/B15 comedy scheduling to `{ "G02", "G03" }`; add G03 clip timings & `ConstDataSheet.xlsx` tuning rows; and verify all boundaries, non-duplication guards, and B13/B15 timelines via deterministic Lune unit & simulation tests.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` *(extend pure rules with G03 types, barbell placement solver, G03 squat FSM, wave profile helper, 3x squat-window knockdown multiplier, `ActiveComedyState` union, and `{ "G02", "G03" }` pilot candidate pool — zero Roblox engine globals)*
- `src/ReplicatedStorage/Shared/Config/BossClipTimingConfig.luau` *(add measured `Boss_Gym_Defeat_FallBack` and `Boss_Gym_Exercise_OverheadSquat` entries from `TASK-280` Delivery Record)*
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` *(append 6 `BossG03*` tuning rows, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` to regenerate `ConstDataSheet.txt` — NEVER hand-edit `.txt`)*
- `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau` *(add the 6 `BossG03*` defaults to `DEFAULT_CONSTS` and pass them into `BossGymComedyRules.resolveConfig(...)`)*
- `tests/unit/BossGymComedyRules.spec.luau` *(update B13/B15 pool tests for `{ "G02", "G03" }` + add exhaustive G03 unit tests for placement solver, plate scaling/rest Y, 5-rep progression, single shockwave per rep, Rep 5 finisher non-duplication, `[0, 53/30)` 3x knockdown window, topple vs completion vs Tail-break/abort, `candidateRoll` selection, clip timings, and const loading)*
- `tests/sim/BossGymComedy.spec.luau` *(add deterministic B13/B15 G03 simulations: 5-rep full completion + finisher + exhaustion, mid-squat 3x leg-topple cancelling remaining waves, multi-comedy 120s fight cycling G02 -> 40s cooldown -> G03 -> pool exhausted, and Tail-break priority during `ToppleFall`)*

### Out of Scope (Do NOT touch)
- `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `BossCombatFSM.luau`, `BossPoseRules.luau` (`TASK-282`, owned by Antigravity `Gemini Neon`)
- `tests/unit/BossGymComedyDomain.spec.luau` (MUST remain green without modification!)
- Client HUD, localization (`WildHunter.csv`), VFX, SFX (`SoundDataSheet.xlsx`), `BossTelegraphController.luau`, `DungeonHudController.client.luau`, `BossCutsceneDriver.luau` (`TASK-283`, owned by Cursor `Grok 4.7 High`)
- Any lobby / Pen / CompanionGradeVisual / Environment files currently modified in the working tree
- Roblox Studio prefabs (`TASK-280` already DONE) or `default.project.json`

## 3. Reference
- Measured Studio constants & animation timings: `docs/tasks/TASK-280.md` (`## Delivery Record`)
- Design rules: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 2 `전투 시간과 발동 규칙`, Section 3 `G03 · One More Rep`, Section 5 `애니메이션과 모델 제작`)
- Existing G02 pure rules: `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau`

## 4. Specification & Data Contracts

### A. Measured Constants from `TASK-280` Delivery Record
- `Boss_Gym_Exercise_OverheadSquat` (`rbxassetid://104963748942111`):
  - `SQUAT_CLIP_NAME = "Boss_Gym_Exercise_OverheadSquat"`
  - `SQUAT_CLIP_LENGTH_SEC = 56 / 30` (`1.8666666746s`; `BossClipTimingConfig`: `entry(1.867, true, nil, nil)`)
  - `SQUAT_WINDOW_START_SEC = 0`
  - `SQUAT_BOTTOM_SEC = 27 / 30` (`0.900s` — single shockwave beat per rep; latched once per rep so ascent NEVER double-triggers)
  - `SQUAT_WINDOW_END_SEC = 53 / 30` (`1.7666666667s` — `[0, 53/30)` is the 3x leg-knockdown vulnerability window)
- `Boss_Gym_Defeat_FallBack` (`rbxassetid://124260347745807`):
  - `FALLBACK_CLIP_NAME = "Boss_Gym_Defeat_FallBack"`
  - `FALLBACK_CLIP_LENGTH_SEC = 59 / 30` (`1.9666666985s`; `BossClipTimingConfig`: `entry(1.967, false, nil, nil)` — non-looping!)
  - `FALLBACK_BLEND_OUT_SEC = 1.15` *(feet-up tumble reads around frames 30–34 (`1.00–1.13s`); blend out before the final supine pose at frame 58 so it never resembles death)*
- `G03OverloadBarbell` Geometry:
  - `BARBELL_DIST_RATIO = 38 / 75` (`38` studs on `R = 75` arena)
  - `BARBELL_STAND_OFFSET_STUDS = 15` (boss stands `15` studs inward facing the tangential barbell)
  - `BARBELL_BASE_HALF_LENGTH_STUDS = 13.05` (`26.10 / 2` — reserve `13.05 * barbellScale` along both tangent sides)
  - `BARBELL_PLATE_RADII = { 1.65, 1.94, 2.22, 2.52, 3.00 }` (5 progressive bumper pairs)
  - `BARBELL_FLOOR_LIFT_MARGIN = 0.05` (`shaftY = floorY + visibleRadius * barbellScale + 0.05`)
  - `BARBELL_ARRIVAL_TOLERANCE_STUDS = 2.5`
  - `MIN_TOPPLE_THRESHOLD = 50`

### B. `BossGymComedyRules.luau` Extended Types & API
Preserve ALL existing G02 exported types, constants, and function signatures with 100% backward compatibility.

```luau
export type ComedyPatternId = "G02" | "G03"

-- Extend ComedyConfig with 9 G03 fields (keeping all existing G02 fields intact):
export type ComedyConfig = {
	-- existing G02/shared fields ...
	g03TotalReps: number,              -- default 5 (clamped integer 1..5 in resolveConfig)
	g03DropSec: number,                -- default 0.80
	g03RunTimeoutSec: number,          -- default 3.0
	g03LegKnockdownMult: number,       -- default 3.0 (during [0, 53/30) squat window ONLY)
	g03ToppleThresholdRatio: number,   -- default 0.75 (fraction of base boss knockdown threshold; floor 50)
	g03ToppleFallSec: number,          -- default 1.15 (matches TASK-280 feet-up tumble blend-out)
	g03ToppleDownSec: number,          -- default 5.0 (GroggyExpose duration after topple)
	g03ExhaustedSec: number,           -- default 2.5 (brief tired window after completing all reps)
	g03ShockwaveDamageMult: number,    -- default 0.85 (base damage mult for reps 1-2 slow waves)
}

-- Extend ComedySelectContext with optional deterministic roll:
export type ComedySelectContext = {
	-- existing fields ...
	candidateRoll: number?, -- optional [0, 1) roll across unused candidates; nil picks first unused ("G02" then "G03")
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
	barAxisX: number,    -- tangential unit vector along barbell +X shaft
	barAxisZ: number,
	barbellScale: number,
	standX: number,      -- barbellPos + inwardUnit * 15
	standZ: number,
	bossFaceX: number,   -- unit vector facing outward toward barbell (-inwardUnit)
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
	repIndex: number,           -- 0 before Squatting, 1..totalReps during Squatting
	totalReps: number,          -- default 5 (clamped 1..5)
	platePairs: number,         -- 1..5 visible plate pairs on barbell
	repElapsed: number,         -- [0, SQUAT_CLIP_LENGTH_SEC) within current rep
	repShockwaveFired: boolean, -- latched once per rep at SQUAT_BOTTOM_SEC (0.900s)
	shockwavesEmitted: number,  -- count of regular SquatShockwave events (0..totalReps-1)
	finisherEmitted: boolean,   -- true once final rep emits SquatFinisherSlam (never duplicates SquatShockwave)
	legBuildup: number,
	legToppleThreshold: number,
	resolved: boolean,
	grantToppleDownReward: boolean,
	downDurationSec: number,
}

export type ActiveComedyState = MirrorState | SquatState

-- New Pure API (never mutates caller inputs; returns fresh copies)
function BossGymComedyRules.computeBarbellScale(bossScale: number?, monsterId: number?): number
function BossGymComedyRules.computeBarbellRestY(floorY: number, platePairs: number, barbellScale: number): number
function BossGymComedyRules.computeSquatToppleThreshold(baseKnockdownThreshold: number, config: ComedyConfig?): number
function BossGymComedyRules.resolveBarbellPlacement(ctx: BarbellPlacementContext): BarbellPlacement?
function BossGymComedyRules.getSquatWaveProfile(repIndex: number, totalReps: number?, config: ComedyConfig?): SquatWaveProfile
function BossGymComedyRules.createSquatState(
	instanceId: number,
	placement: BarbellPlacement,
	baseKnockdownThreshold: number,
	startedAt: number,
	config: ComedyConfig?
): SquatState
function BossGymComedyRules.stepSquat(
	state: SquatState,
	dt: number,
	bossX: number,
	bossZ: number,
	config: ComedyConfig?
): (SquatState, { G03StepEvent })
function BossGymComedyRules.isInSquatVulnerabilityWindow(state: SquatState?): boolean
function BossGymComedyRules.getSquatKnockdownMultiplier(state: SquatState?, config: ComedyConfig?): number
function BossGymComedyRules.applySquatKnockdownBuildup(
	state: SquatState,
	rawKnockdownDamage: number,
	config: ComedyConfig?
): (SquatState, boolean, number) -- (nextState, toppledNow, effectiveApplied)
function BossGymComedyRules.onSquatBossTailBroken(state: SquatState): (SquatState, boolean)
function BossGymComedyRules.cancelSquat(state: SquatState): SquatState

-- Existing helpers broadened to ActiveComedyState? (100% backward-compatible with MirrorState?):
function BossGymComedyRules.getTailBreakMultiplier(state: ActiveComedyState?, tailBroken: boolean, config: ComedyConfig?): number
function BossGymComedyRules.isTerminal(state: ActiveComedyState?): boolean
```

### C. Rules & Edge Cases
1. **Candidate Pool & Selection**:
   - `getCandidatePool(113)` and `getCandidatePool(115)` return `{ "G02", "G03" }`. Any other `monsterId` (or NaN/Inf) returns `{}`.
   - In `trySelectComedy(scheduler, ctx, config)`:
     - Collect all unused patterns from `pool` in order. If empty -> `nil`.
     - If `ctx.candidateRoll` is `nil` or non-finite -> return `remaining[1]` (deterministic default: `"G02"` first, preserving 100% compatibility with `BossGymComedyDomain.spec.luau`!).
     - If `ctx.candidateRoll` is finite -> clamp to `[0, 1 - 1e-9]`, return `remaining[math.floor(roll * #remaining) + 1]`.
2. **Barbell Scale & Floor Rest Y**:
   - `computeBarbellScale(bossScale, monsterId)`:
     - If `monsterId == 113` -> `1.24`; if `monsterId == 115` -> `0.78`.
     - Otherwise `scale = finiteOr(bossScale, 1)`, return `math.clamp(math.round((1.02 * scale - 0.09) * 100) / 100, 0.65, 1.80)` (matches `1.24` at `1.30` and `0.78` at `0.85`).
   - `computeBarbellRestY(floorY, platePairs, barbellScale)`:
     - `idx = math.clamp(math.floor(finiteOr(platePairs, 1)), 1, 5)`
     - `safeScale = if isFinite(barbellScale) and barbellScale > 0 then barbellScale else 1`
     - Return `finiteOr(floorY, 0) + BARBELL_PLATE_RADII[idx] * safeScale + BARBELL_FLOOR_LIFT_MARGIN`.
3. **Barbell Placement Solver (`resolveBarbellPlacement`)**:
   - Probes 16 evenly spaced angles (`angle = baseAngleRad + i * (2*pi/16)`, `i = 0..15`) at `barbellDist = arenaRadius * (38 / 75)`.
   - `barbellX = centerX + cos(angle) * barbellDist`, `barbellZ = centerZ + sin(angle) * barbellDist`.
   - `inwardX = -cos(angle)`, `inwardZ = -sin(angle)`; `barAxisX = -sin(angle)`, `barAxisZ = cos(angle)`.
   - `halfLen = BARBELL_BASE_HALF_LENGTH_STUDS * barbellScale`; endpoints `leftEnd = barbell - barAxis * halfLen`, `rightEnd = barbell + barAxis * halfLen`.
   - `standX = barbellX + inwardX * 15`, `standZ = barbellZ + inwardZ * 15`; `bossFaceX = -inwardX`, `bossFaceZ = -inwardZ`.
   - Reject any candidate if:
     - `arenaRadius <= 0` or `dist(leftEnd, center) > arenaRadius - 10` or `dist(rightEnd, center) > arenaRadius - 10` or `dist(stand, center) >= arenaRadius - 8`, OR
     - ANY of `{ barbell, leftEnd, rightEnd, stand }` is within `(doorway.widthStuds or 16) * 0.5 + 8` of a doorway, OR
     - ANY of `{ barbell, leftEnd, rightEnd, stand }` is within `math.max(0, circle.radius) + 10` of a forbidden circle.
   - Among valid candidates, prefer those whose `dist(boss, stand)` is within `[12, 56]` studs (closest to `28` studs, deterministic lowest-index tie-break); otherwise pick valid candidate with max min-clearance; return `nil` if zero candidates are valid.
4. **Wave Profiles (`getSquatWaveProfile`)**:
   - `safeTotal = math.clamp(math.floor(finiteOr(totalReps, config.g03TotalReps)), 1, 5)`
   - `safeRep = math.clamp(math.floor(finiteOr(repIndex, 1)), 1, safeTotal)`
   - `baseMult = config.g03ShockwaveDamageMult` (default `0.85`)
   - If `safeRep == safeTotal`: `{ tier = "Finisher", ringSpeed = 38, damageMult = baseMult * 1.6, telegraphLeadSec = 0.90, defenseTag = "JumpOrDodge", isFinisher = true }` (`0.85 * 1.6 = 1.36`)
   - Else if `safeRep <= 2`: `{ tier = "Slow", ringSpeed = 24, damageMult = baseMult, telegraphLeadSec = 0.90, defenseTag = "JumpOrDodge", isFinisher = false }`
   - Else (`3..4`): `{ tier = "Fast", ringSpeed = 34, damageMult = baseMult * 1.18, telegraphLeadSec = 0.70, defenseTag = "JumpOrDodge", isFinisher = false }`
5. **G03 State Machine (`stepSquat`)**:
   - `BarbellDrop` -> after `g03DropSec` (`0.80s`) -> `RunningToBarbell` (emits `"SquatRunStarted"`).
   - `RunningToBarbell` -> if `dist(boss, stand) <= 2.5` OR `subPhaseElapsed >= g03RunTimeoutSec` (`3.0s`) -> `Squatting` (`repIndex = 1`, `platePairs = 1`, `repElapsed = 0`, `repShockwaveFired = false`, emits `"SquatLiftStarted"`, then `"SquatRepStarted"`).
   - `Squatting`:
     - Advances `repElapsed` smoothly across arbitrary `dt` (looping with guard to handle multi-rep `dt` deterministically).
     - When `repShockwaveFired == false` and `repElapsed + BEAT_EPS >= SQUAT_BOTTOM_SEC` (`0.900s`):
       - Set `repShockwaveFired = true`.
       - If `repIndex < totalReps`: increment `shockwavesEmitted += 1` and emit `"SquatShockwave"`.
       - Else (`repIndex == totalReps`): set `finisherEmitted = true` and emit `"SquatFinisherSlam"` (**NEVER** emit `"SquatShockwave"` on the final rep — guarantees zero duplicate wave + finisher damage!).
     - When `repElapsed + BEAT_EPS >= SQUAT_CLIP_LENGTH_SEC` (`56/30`):
       - If `repIndex < totalReps`: increment `repIndex += 1`, set `platePairs = math.clamp(repIndex, 1, 5)`, `repElapsed = 0`, `repShockwaveFired = false`, emit `"SquatRepStarted"`.
       - Else (`repIndex == totalReps`): transition to `"Exhausted"`, `subPhaseElapsed = 0`, emit `"SquatExhaustedStarted"`.
   - `Exhausted` -> after `g03ExhaustedSec` (`2.5s`) -> `"Resolved_Completed"` (`resolved = true`, `grantToppleDownReward = false`, `downDurationSec = 0`, emits `"SquatCompleted"`).
   - `ToppleFall` -> after `g03ToppleFallSec` (`1.15s`) -> `"Resolved_Toppled"` (`resolved = true`, `grantToppleDownReward = true`, `downDurationSec = config.g03ToppleDownSec` (`5.0s`), emits `"SquatToppleKnockdown"`).
6. **3x Leg-Knockdown Vulnerability & Interruption (`applySquatKnockdownBuildup`)**:
   - Valid ONLY while `subPhase == "Squatting"` and `resolved == false` (hitting during `BarbellDrop`, `RunningToBarbell`, `ToppleFall`, `Exhausted`, or terminal states returns `(copy, false, 0)`).
   - Non-positive / NaN / Inf `rawKnockdownDamage` is a no-op `(copy, false, 0)`.
   - `mult = getSquatKnockdownMultiplier(state, config)` -> `config.g03LegKnockdownMult` (`3.0`) when `isInSquatVulnerabilityWindow(state)` (`repElapsed >= 0 and repElapsed < 53/30`), else `1.0`.
   - `applied = rawKnockdownDamage * mult`; `legBuildup = math.min(legToppleThreshold, legBuildup + applied)`.
   - If `legBuildup >= legToppleThreshold`: transition to `"ToppleFall"`, `subPhaseElapsed = 0`, return `(nextState, true, applied)`. Calling again while in `"ToppleFall"` is a no-op (`false, 0`).
   - **Cancellation & Priority**:
     - `onSquatBossTailBroken(state)`: if `resolved == false` (including `ToppleFall` and `Exhausted`), transitions to `"Cancelled_TailBroken"`, `resolved = true`, `grantToppleDownReward = false`, `downDurationSec = 0`, returns `(nextState, true)`.
     - `cancelSquat(state)`: if `resolved == false`, transitions to `"Cancelled_Aborted"`, `resolved = true`, `grantToppleDownReward = false`, `downDurationSec = 0`.
     - `getTailBreakMultiplier(state, tailBroken, config)`: returns `1.0` whenever `state == nil` or `state.patternId ~= "G02"`.
7. **`BossClipTimingConfig.luau`**:
   - Add in alphabetical order inside `CLIPS`:
     - `Boss_Gym_Defeat_FallBack = entry(1.967, false, nil, nil),`
     - `Boss_Gym_Exercise_OverheadSquat = entry(1.867, true, nil, nil),`
8. **`ConstDataSheet.xlsx` & `DungeonTableLoader.luau`**:
   - Append these 6 rows to `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` (then run `scripts/sync-content.ps1 -TablesOnly`):

| Key | Value | Type | Desc |
|---|---:|---|---|
| `BossG03TotalReps` | `5` | `number` | G03 overhead squat reps before finisher and exhaustion |
| `BossG03LegKnockdownMult` | `3` | `number` | G03 knockdown buildup multiplier during squat window |
| `BossG03ToppleThresholdRatio` | `0.75` | `number` | G03 leg-topple buildup threshold ratio of base boss knockdown threshold |
| `BossG03ToppleDownSec` | `5` | `number` | G03 boss knockdown GroggyExpose duration after squat topple |
| `BossG03ExhaustedSec` | `2.5` | `number` | G03 short exhaustion window after completing all reps |
| `BossG03ShockwaveDamageMult` | `0.85` | `number` | G03 base damage multiplier for slow squat shockwaves |

   - Wire all 6 defaults into `DungeonTableLoader.luau` (`DEFAULT_CONSTS` + `BossGymComedyRules.resolveConfig({...})`).

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossGymComedyRules.spec.luau` verifies: B13/B15 pool `{ "G02", "G03" }`, deterministic `candidateRoll` & nil-default ordering, barbell scale (`B13=1.24`, `B15=0.78`) & resting Y (`1..5` pairs), tangential barbell placement solver (shaft-end wall clearance, doorways, braziers, all-blocked `nil`), 5-rep progression (`PlatePair` 1→5), exact single shockwave at `0.900s` (ZERO ascent double-trigger), Rep 5 emitting ONLY `SquatFinisherSlam` (ZERO `SquatShockwave` duplicate), configurable `g03TotalReps` (e.g. `3` reps), `[0, 53/30)` 3x knockdown window vs `[53/30, 56/30)` 1x window, mid-squat topple cancelling remaining waves & entering `ToppleFall` (`1.15s`) -> `Resolved_Toppled` (`5.0s`), Tail-break cancellation during `Squatting`/`ToppleFall`, NaN/Inf/negative sanitization, `BossClipTimingConfig` entries (`Boss_Gym_Exercise_OverheadSquat`, `Boss_Gym_Defeat_FallBack` with `looped = false`), and `DungeonTableLoader` `BossG03*` const parsing.
- [x] `tests/sim/BossGymComedy.spec.luau` deterministically simulates: G03 full 5-rep completion (4 regular waves + 1 finisher + exhaustion), G03 mid-squat 3x leg-topple interruption, 120s encounter cycling `G02 -> 40s cooldown -> G03 -> pool exhausted`, and Tail-break priority during `ToppleFall`.
- [x] `tests/unit/BossGymComedyDomain.spec.luau` continues passing untouched.
- [x] Zero Roblox engine globals inside `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` ran cleanly after editing `ConstDataSheet.xlsx`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-280.md (Delivery Record) and docs/tasks/TASK-281.md, and implement strictly within TASK-281's Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (especially DungeonRuntimeDomain, DungeonRuntimeAdapter, BossCombatFSM, BossGymComedyDomain.spec.luau, client UI/VFX, or any lobby/Pen files).
Edit ConstDataSheet.xlsx (never hand-edit ConstDataSheet.txt) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossGymComedy -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-281.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
