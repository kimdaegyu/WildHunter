# TASK-293: G06 Treadmill Overdrive Pure State Machine, Wall-Crash Trajectory, Scheduler Expansion, ConstDataSheet & Deterministic Tests

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(pure-Luau G06 state machine, `10 -> 20 -> 40 -> 80 -> 999` speed-tier button step + cooldown debounce, belt-anchor & rear wall-crash/rebound solver incorporating `TASK-292`'s measured clearances and yaw correction, scheduler expansion to `{ "G02", "G03", "G01", "G04", "G06" }`, `BossClipTimingConfig` `Boss_Common_Chase_Loop` entry, `ConstDataSheet.xlsx` sync via `DungeonTableLoader`, and deterministic Lune unit/simulation tests)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (PASS 1374/1374 tests; filtered BossGymComedy 104/104)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Extend `BossGymComedyRules.luau` with the 100% pure-Luau **G06: Treadmill Overdrive (`러닝머신 폭주`)** placement solver, belt-running & `10 → 20 → 40 → 80 → 999` speed-button escalation FSM (with per-hit debounce), rear airborne flail-launch + wall-crash/rebound pose solver using `TASK-292`'s exact measured offsets and wall-parallel yaw correction, and `5.0s` `GroggyExpose` reward; expand B13/B15 comedy scheduling to `{ "G02", "G03", "G01", "G04", "G06" }`; add `Boss_Common_Chase_Loop` to `BossClipTimingConfig.luau` and 7 `BossG06*` rows to `ConstDataSheet.xlsx`; and verify all boundaries and B13/B15 timelines via deterministic Lune unit & simulation tests.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` *(extend pure rules with G06 types, measured `TASK-292` constants, treadmill scale/beltY/contact-trim/speed-tier helpers, treadmill placement solver, rear wall-crash & yaw-corrected rebound solver, G06 treadmill FSM, `ActiveComedyState` union, and `{ "G02", "G03", "G01", "G04", "G06" }` pilot candidate pool — zero Roblox engine globals)*
- `src/ReplicatedStorage/Shared/Config/BossClipTimingConfig.luau` *(add measured `Boss_Common_Chase_Loop = entry(0.880, true, nil, nil)` from `TASK-292` Delivery Record; `Boss_Common_Walk_Loop`, `Boss_Common_Charge_Sprint_Loop`, `Boss_Common_Knockdown_Flail_Loop`, and `Boss_Gym_Defeat_FallBack` already exist)*
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` *(append 7 `BossG06*` tuning rows, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` to regenerate `ConstDataSheet.txt` — NEVER hand-edit `.txt`)*
- `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau` *(add the 7 `BossG06*` defaults to `DEFAULT_CONSTS` and pass them into `BossGymComedyRules.resolveConfig(...)`)*
- `tests/unit/BossGymComedyDomain.spec.luau` *(ONLY update the 7 existing `candidateRoll` lines so G01 stays index 3 and G04 stays index 4 when the pilot pool expands from 4 to 5 candidates: lines `725, 907, 980` change `0.60` -> `0.50`, and lines `1039, 1130, 1227, 1269` change `0.85` -> `0.70`; note lines `458, 538, 597` at `0.35` already map to index 2 `G03`! Make ZERO other changes to this file)*
- `tests/unit/BossGymComedyRules.spec.luau` *(update B13/B15 pool tests for `{ "G02", "G03", "G01", "G04", "G06" }` + add exhaustive G06 unit tests for scale/beltY/contact-trim/speed-tier helpers, treadmill placement solver, rear wall-crash & rebound solver with B13/B15 yaw & wall inset, full `TreadmillDrop` -> `RunningToTreadmill` -> `RunningOnBelt` (`10 -> 20 -> 40 -> 80 -> 999` with hit cooldown debounce) -> `OverdriveSpin` -> `LaunchingBackward` -> `WallCrashFall` -> `Resolved_WallCrashed` (`5.0s` `GroggyExpose`), natural timeout `Resolved_Finished`, airborne flight sampling, Tail-break & abort cancellations across all subPhases, NaN/Inf guards, `BossClipTimingConfig` `Boss_Common_Chase_Loop` entry, and `BossG06*` const loading)*
- `tests/sim/BossGymComedy.spec.luau` *(add deterministic B13/B15 G06 simulations: full button-mash escalation `10 -> 20 -> 40 -> 80 -> 999` -> backward flail launch -> wall impact -> yaw-corrected rebound -> `5.0s` `GroggyExpose`, ignored treadmill clean finish `Resolved_Finished`, Tail-break cancellation mid-run and mid-launch, and 5-candidate encounter scheduling respecting `maxPerEncounter = 3` and `40s` cooldown)*

### Out of Scope (Do NOT touch)
- `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `BossCombatFSM.luau`, `BossPoseRules.luau` (`TASK-294`, owned by Antigravity `Gemini Neon`)
- Client HUD, localization (`WildHunter.csv`), VFX, SFX (`SoundDataSheet.xlsx`), `BossGymComedyVfx.luau`, `DungeonHudController.client.luau`, `BossTelegraphController.luau`, `BossCutsceneDriver.luau` (`TASK-295`, owned by Cursor `Grok 4.7 High`)
- Any lobby / Pen / CompanionGradeVisual / Environment files
- Roblox Studio prefabs or `src/ReplicatedStorage/Animations/Boss.model.json` (`TASK-292` already DONE) or `default.project.json`

## 3. Reference
- Measured Studio constants, belt contact trims, clip timings & wall-rebound correction: `docs/tasks/TASK-292.md` (`## Delivery Record`)
- Design rules: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 2 `전투 시간과 발동 규칙`, Section 4 `G06 Treadmill Overdrive`, Section 5 `애니메이션과 모델 제작`)
- Existing G02/G03/G01/G04 pure rules: `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau`

## 4. Specification & Data Contracts

### A. Measured Constants from `TASK-292` Delivery Record
- **Verified Native Clips (`HasARD = true` on B13 & B15)**:
  - `TREADMILL_WALK_CLIP_NAME = "Boss_Common_Walk_Loop"` (`0.867s`, looped)
  - `TREADMILL_CHASE_CLIP_NAME = "Boss_Common_Chase_Loop"` (`0.880s`, looped — add to `BossClipTimingConfig.luau`)
  - `TREADMILL_SPRINT_CLIP_NAME = "Boss_Common_Charge_Sprint_Loop"` (`1.067s`, looped)
  - `TREADMILL_FLAIL_CLIP_NAME = "Boss_Common_Knockdown_Flail_Loop"` (`0.800s`, looped)
  - Wall-crash knockdown uses existing `BossGymComedyRules.FALLBACK_CLIP_NAME` (`"Boss_Gym_Defeat_FallBack"`, `FALLBACK_BLEND_OUT_SEC = 1.15`)
- **Speed Tier Table (`1..5`)**:
  - `TREADMILL_SPEED_VALUES = { 10, 20, 40, 80, 999 }`
  - Tier `1` (`10`): clip `Boss_Common_Walk_Loop`, `animSpeed = 1.05`
  - Tier `2` (`20`): clip `Boss_Common_Chase_Loop`, `animSpeed = 1.15`
  - Tier `3` (`40`): clip `Boss_Common_Charge_Sprint_Loop`, `animSpeed = 1.35`
  - Tier `4` (`80`): clip `Boss_Common_Charge_Sprint_Loop`, `animSpeed = 1.80`
  - Tier `5` (`999`): clip `Boss_Common_Charge_Sprint_Loop`, `animSpeed = 2.20` (during `OverdriveSpin`), then `Boss_Common_Knockdown_Flail_Loop` × `1.30` during `LaunchingBackward`
- **`G06OverdriveTreadmill` Geometry, Scale & Contact Trims (`TASK-292` Delivery Record)**:
  - `TREADMILL_DIST_RATIO = 28 / 75` *(28 studs on R = 75 arena; facing inward `-Z` toward center, open rear `+Z` toward outer wall)*
  - `TREADMILL_BELT_TOP_Y = 1.28` *(`beltTopY = 1.28 * treadmillScale`; B13 = `3.328`, B15 = `2.176`)*
  - `TREADMILL_BOSS_DECK_OFFSET_Z = 1.55` *(`bossDeckOffsetZ = 1.55 * treadmillScale` along model `+Z`; B13 = `+4.030`, B15 = `+2.635`)*
  - `TREADMILL_CONSOLE_HITBOX_OFFSET_Z = -5.80` *(local `-Z` center of queryable front `Hitbox`)*
  - `TREADMILL_REAR_LIP_OFFSET_Z = 7.67` *(local `+Z` rear belt exit)*
  - `TREADMILL_ARRIVAL_TOLERANCE_STUDS = 2.5`
  - `TREADMILL_FLIGHT_APEX_HEIGHT = 10.0` *(studs above arena `floorY` during backward flail flight)*
  - `treadmillScale = 2 * bossScale` (clamped `[1.0, 4.0]`, default `2.0`; B13 `1.30` -> `2.60`, B15 `0.85` -> `1.70`)
  - Downward foot-contact trims (studs subtracted from scaled half-body height above `beltTopY`):
    - B13 (`monsterId == 113`): `{ walk = 0.45, chase = 0.11, sprint = 0.46 }`
    - B15 (`monsterId == 115`): `{ walk = 0.26, chase = 0.10, sprint = 0.25 }`
    - Fallback: `{ walk = 0.35, chase = 0.10, sprint = 0.35 }`
  - **Wall-Crash Rebound Correction (`TASK-292` measured to prevent hand-into-wall clipping)**:
    - B13 (`monsterId == 113`): `wallInsetStuds = 14.0` (radius `61` on R=75), `lateralOffsetStuds = -3.0`, `yawOffsetDeg = 101.0`
    - B15 (`monsterId == 115`): `wallInsetStuds = 12.0` (radius `63` on R=75), `lateralOffsetStuds = 0.0`, `yawOffsetDeg = 90.0`
    - Fallback: `wallInsetStuds = 13.0`, `lateralOffsetStuds = 0.0`, `yawOffsetDeg = 95.0`

### B. `BossGymComedyRules.luau` Extended Types & API
Preserve ALL existing G02, G03, G01, and G04 exported types, constants, and function signatures with 100% backward compatibility.

```luau
export type ComedyPatternId = "G02" | "G03" | "G01" | "G04" | "G06"

-- Extend ComedyConfig with 9 G06 fields (keeping all existing G02/G03/G01/G04 fields intact):
export type ComedyConfig = {
	-- existing G02/G03/G01/G04/shared fields ...
	g06DropSec: number,             -- default 0.80 (treadmill drop-in beat before boss runs)
	g06RunTimeoutSec: number,       -- default 3.00 (approach timeout)
	g06RunDurationSec: number,      -- default 10.00 (active cardio window before clean finish)
	g06ButtonCooldownSec: number,   -- default 0.45 (min seconds between speed-tier increments)
	g06OverdriveWindupSec: number,  -- default 0.45 (frantic 999 spin before launching off belt)
	g06LaunchDurationSec: number,   -- default 0.70 (airborne backward flail flight to wall)
	g06WallCrashFallSec: number,    -- default 1.15 (Boss_Gym_Defeat_FallBack duration after wall hit)
	g06WallCrashDownSec: number,    -- default 5.00 (GroggyExpose duration after wall crash)
	g06LaunchApexHeight: number,    -- default 10.00 (flight arc peak height above floorY)
}

export type TreadmillSpeedTierInfo = {
	tier: number,        -- 1..5
	speedLabel: number,  -- 10, 20, 40, 80, 999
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
	faceX: number,      -- unit inward vector (-Z of treadmill, boss & console facing)
	faceZ: number,
	rearX: number,      -- unit outward vector (+Z of treadmill, backward launch direction)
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
	y: number, -- height above arena floorY
	z: number,
	progress: number, -- [0, 1]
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
	speedTier: number,            -- 1..5 (10, 20, 40, 80, 999)
	speedValue: number,           -- 10, 20, 40, 80, or 999
	buttonHitCount: number,       -- 0..4
	buttonCooldownRemaining: number,
	launchStartX: number,
	launchStartZ: number,
	launchDurationSec: number,
	launchApexHeight: number,
	despawnTreadmillOnLaunch: boolean, -- true (clears treadmill before WallCrashFall/GroggyExpose per TASK-292)
	resolved: boolean,
	grantWallCrashDownReward: boolean,
	downDurationSec: number,
}

export type ActiveComedyState = MirrorState | SquatState | ProteinState | KettlebellState | TreadmillState

-- New Pure API (never mutates caller inputs; returns fresh copies)
function BossGymComedyRules.computeTreadmillScale(bossScale: number?, monsterId: number?): number
function BossGymComedyRules.computeTreadmillBeltTopY(treadmillScale: number): number
function BossGymComedyRules.getTreadmillContactTrims(monsterId: number?): TreadmillContactTrims
function BossGymComedyRules.getTreadmillReboundProfile(monsterId: number?): TreadmillReboundProfile
function BossGymComedyRules.getTreadmillSpeedTierInfo(tier: number): TreadmillSpeedTierInfo
function BossGymComedyRules.resolveTreadmillPlacement(ctx: TreadmillPlacementContext): TreadmillPlacement?
function BossGymComedyRules.sampleTreadmillLaunch(state: TreadmillState): TreadmillFlightSample
function BossGymComedyRules.createTreadmillState(
	instanceId: number,
	placement: TreadmillPlacement,
	monsterId: number,
	startedAt: number,
	config: ComedyConfig?
): TreadmillState
function BossGymComedyRules.stepTreadmill(
	state: TreadmillState,
	dt: number,
	bossX: number,
	bossZ: number,
	config: ComedyConfig?
): (TreadmillState, { G06StepEvent })
function BossGymComedyRules.hitTreadmillSpeedButton(
	state: TreadmillState,
	config: ComedyConfig?
): (TreadmillState, boolean, boolean) -- (nextState, tierIncreased, reachedOverdrive999)
function BossGymComedyRules.onTreadmillBossTailBroken(state: TreadmillState): (TreadmillState, boolean)
function BossGymComedyRules.cancelTreadmill(state: TreadmillState): TreadmillState
```

### C. Rules & Edge Cases
1. **Candidate Pool & Selection**:
   - `getCandidatePool(113)` and `getCandidatePool(115)` return `{ "G02", "G03", "G01", "G04", "G06" }`. Any other `monsterId` (or NaN/Inf) returns `{}`.
   - `maxPerEncounter = 3` remains unchanged (each B13/B15 fight picks up to 3 distinct patterns out of the 5 candidates with 40s cooldown and zero repeats).
   - `trySelectComedy` preserves exact nil-default ordering (`"G02"` -> `"G03"` -> `"G01"` -> `"G04"` -> `"G06"`) and finite `candidateRoll` indexing across remaining unused candidates (`[0, 0.20) -> G02`, `[0.20, 0.40) -> G03`, `[0.40, 0.60) -> G01`, `[0.60, 0.80) -> G04`, `[0.80, 1.00) -> G06` when all 5 are unused).
2. **Scale, Belt Elevation, Contact Trims & Speed Tiers (`TASK-292` Measured)**:
   - `computeTreadmillScale(bossScale, monsterId)`:
     - If `isFinite(bossScale)` and `bossScale > 0`, return `math.clamp(math.round((bossScale * 2) * 100) / 100, 1.0, 4.0)`.
     - Else if `monsterId == 113` -> `2.60`; else if `monsterId == 115` -> `1.70`; else `2.00`.
   - `computeTreadmillBeltTopY(treadmillScale)`:
     - `safeScale = if isFinite(treadmillScale) and treadmillScale > 0 then treadmillScale else 2.0`
     - Return `TREADMILL_BELT_TOP_Y * safeScale` (`1.28 * safeScale`).
   - `getTreadmillContactTrims(monsterId)`: returns exact `TASK-292` downward trims (`113`, `115`, or default).
   - `getTreadmillReboundProfile(monsterId)`: returns exact `TASK-292` rebound profile (`113`: inset `14`, lateral `-3`, yaw `+101°`; `115`: inset `12`, lateral `0`, yaw `+90°`; default: inset `13`, lateral `0`, yaw `+95°`).
   - `getTreadmillSpeedTierInfo(tier)`: clamps `math.floor(finiteOr(tier, 1))` to `1..5` and returns the corresponding `TreadmillSpeedTierInfo` (`10 / 20 / 40 / 80 / 999`).
3. **Treadmill Placement & Wall-Rebound Solver (`resolveTreadmillPlacement`)**:
   - Reject immediately (`return nil`) if `arenaRadius <= 0` or any core coordinate is non-finite.
   - `scale = computeTreadmillScale(ctx.bossScale, ctx.monsterId)`, `beltTopY = computeTreadmillBeltTopY(scale)`.
   - Probes 16 evenly spaced angles (`angle = baseAngleRad + i * (2*pi/16)`, `i = 0..15`) at `dist = arenaRadius * (28 / 75)` (`28` studs on R=75).
   - Outward unit vector (`+Z` rear of treadmill): `rearX = math.cos(angle)`, `rearZ = math.sin(angle)`.
   - Inward unit vector (`-Z` front console / boss facing): `faceX = -rearX`, `faceZ = -rearZ`.
   - Right perpendicular vector in treadmill local `+X` (when facing `faceX, faceZ`): `rightX = -faceZ`, `rightZ = faceX` *(verify: for `face = (0, -1)`, `right = (1, 0)`!)*.
   - Positions:
     - `treadmillX = centerX + rearX * dist`, `treadmillZ = centerZ + rearZ * dist`
     - `bossDeckX = treadmillX + rearX * (TREADMILL_BOSS_DECK_OFFSET_Z * scale)`, `bossDeckZ = treadmillZ + rearZ * (TREADMILL_BOSS_DECK_OFFSET_Z * scale)`
     - `consoleX = treadmillX + faceX * (math.abs(TREADMILL_CONSOLE_HITBOX_OFFSET_Z) * scale)`, `consoleZ = treadmillZ + faceZ * (math.abs(TREADMILL_CONSOLE_HITBOX_OFFSET_Z) * scale)`
     - `rearLipDist = dist + TREADMILL_REAR_LIP_OFFSET_Z * scale`
     - `reboundProfile = getTreadmillReboundProfile(ctx.monsterId)`
     - `wallImpactRadius = math.max(rearLipDist + 8.0, arenaRadius - 5.0)`
     - `wallImpactX = centerX + rearX * wallImpactRadius`, `wallImpactZ = centerZ + rearZ * wallImpactRadius`
     - `reboundRadius = math.clamp(arenaRadius - reboundProfile.wallInsetStuds, rearLipDist + 4.0, arenaRadius - 10.0)`
     - `reboundX = centerX + rearX * reboundRadius + rightX * reboundProfile.lateralOffsetStuds`
     - `reboundZ = centerZ + rearZ * reboundRadius + rightZ * reboundProfile.lateralOffsetStuds`
     - Rotate `(faceX, faceZ)` by `math.rad(reboundProfile.yawOffsetDeg)` around `+Y` (standard Roblox CFrame.Angles(0, rad, 0) horizontal rotation: `rx = faceX * cos(r) + faceZ * sin(r)`, `rz = -faceX * sin(r) + faceZ * cos(r)`, normalized) to produce `(reboundFaceX, reboundFaceZ)`!
   - Reject candidate if `rearLipDist >= arenaRadius - 18.0` (must leave ample rear flight lane to wall), OR `treadmill`/`bossDeck`/`console`/`rebound` is within `(doorway.widthStuds or 16) * 0.5 + 8` of any doorway, OR within `math.max(0, circle.radius) + 10` of any forbidden circle (e.g. B13 braziers).
   - Prefer valid candidates whose `dist(boss, bossDeck)` is within `[10, 56]` studs (closest to `28` studs, deterministic lowest-index tie-break); fallback to max min-clearance; return `nil` if zero valid candidates.
4. **Airborne Launch Sampling (`sampleTreadmillLaunch`)**:
   - While `subPhase == "LaunchingBackward"`:
     - `t = math.clamp(subPhaseElapsed / math.max(0.1, launchDurationSec), 0, 1)`
     - Linear XZ from `(launchStartX, launchStartZ)` to `(wallImpactX, wallImpactZ)` over `t in [0, 0.78]`, then quick wall-bounce pull from `(wallImpactX, wallImpactZ)` to `(reboundX, reboundZ)` over `t in [0.78, 1.0]`!
     - Parabolic airborne height `y = beltTopY * (1 - t) + launchApexHeight * 4 * t * (1 - t)` (peaks smoothly near `~10` studs at mid-flight and lands cleanly at `floorY` `y = 0` at `t = 1`).
     - `inFlight = true`.
   - When `subPhase == "WallCrashFall"` or `"Resolved_WallCrashed"`: `(reboundX, 0, reboundZ)`, `progress = 1`, `inFlight = false`.
   - Otherwise: `(bossDeckX, beltTopY, bossDeckZ)`, `progress = 0`, `inFlight = false`.
5. **G06 State Machine (`stepTreadmill`)**:
   - Non-positive / non-finite `dt` or `resolved == true`: no-op returning `(copy, {})`.
   - Tick down `buttonCooldownRemaining = math.max(0, buttonCooldownRemaining - dt)`.
   - `TreadmillDrop`: after `g06DropSec` (`0.80s`) -> `RunningToTreadmill` (emits `"TreadmillRunStarted"`).
   - `RunningToTreadmill`: if `dist(boss, bossDeck) <= 2.5` OR `subPhaseElapsed >= g06RunTimeoutSec` (`3.0s`) -> `RunningOnBelt` (`subPhaseElapsed = 0`, `speedTier = 1`, `speedValue = 10`, `buttonCooldownRemaining = 0`, emits `"TreadmillMounted"`).
   - `RunningOnBelt`: after `g06RunDurationSec` (`10.0s`) without reaching tier `5` (`999`) -> `Resolved_Finished` (`resolved = true`, `grantWallCrashDownReward = false`, `downDurationSec = 0`, emits `"TreadmillFinished"`).
   - `OverdriveSpin`: after `g06OverdriveWindupSec` (`0.45s`) -> `LaunchingBackward` (`subPhaseElapsed = 0`, `launchStartX = bossDeckX`, `launchStartZ = bossDeckZ`, emits `"TreadmillLaunched"`).
   - `LaunchingBackward`: after `launchDurationSec` (`0.70s`) -> `WallCrashFall` (`subPhaseElapsed = 0`, emits `"TreadmillWallImpact"`).
   - `WallCrashFall`: after `g06WallCrashFallSec` (`1.15s`) -> `Resolved_WallCrashed` (`resolved = true`, `grantWallCrashDownReward = true`, `downDurationSec = active.g06WallCrashDownSec` (`5.0s`), emits `"TreadmillCrashKnockdown"`).
6. **Speed Button Hit (`hitTreadmillSpeedButton`) & Cancellation Priority**:
   - `hitTreadmillSpeedButton(state, config)`:
     - Valid ONLY while `resolved == false` and `subPhase == "RunningOnBelt"` and `speedTier < 5` and `buttonCooldownRemaining <= 0`. Otherwise returns `(copy, false, false)`.
     - Increments `speedTier += 1`, `buttonHitCount += 1`, updates `speedValue = TREADMILL_SPEED_VALUES[speedTier]`, sets `buttonCooldownRemaining = active.g06ButtonCooldownSec` (`0.45s`).
     - If `speedTier >= 5` (`999`): transitions immediately to `subPhase = "OverdriveSpin"`, `subPhaseElapsed = 0`, returns `(nextState, true, true)`.
     - Else stays in `RunningOnBelt` and returns `(nextState, true, false)`.
   - `onTreadmillBossTailBroken(state)`: if `resolved == false` (any active subPhase including `RunningOnBelt`, `OverdriveSpin`, `LaunchingBackward`, `WallCrashFall`), transitions to `"Cancelled_TailBroken"`, `resolved = true`, `grantWallCrashDownReward = false`, `downDurationSec = 0`, returns `(nextState, true)`.
   - `cancelTreadmill(state)`: if `resolved == false`, transitions to `"Cancelled_Aborted"`, `resolved = true`, `grantWallCrashDownReward = false`, `downDurationSec = 0`.
7. **`BossClipTimingConfig.luau`**:
   - Add in alphabetical order inside `CLIPS`:
     - `Boss_Common_Chase_Loop = entry(0.880, true, nil, nil),`
8. **`ConstDataSheet.xlsx` & `DungeonTableLoader.luau`**:
   - Append these 7 rows to `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` (then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`):

| Key | Value | Type | Desc |
|---|---:|---|---|
| `BossG06RunDurationSec` | `10` | `number` | G06 active treadmill running window duration in seconds before clean finish |
| `BossG06ButtonCooldownSec` | `0.45` | `number` | G06 minimum seconds between speed button tier increments (10-20-40-80-999) |
| `BossG06OverdriveWindupSec` | `0.45` | `number` | G06 frantic 999 overdrive spin duration before launching boss backward |
| `BossG06LaunchDurationSec` | `0.7` | `number` | G06 airborne backward flail flight duration from treadmill to wall rebound |
| `BossG06WallCrashFallSec` | `1.15` | `number` | G06 FallBack animation duration after wall impact before GroggyExpose |
| `BossG06WallCrashDownSec` | `5` | `number` | G06 boss knockdown GroggyExpose duration after 999 treadmill wall crash |
| `BossG06LaunchApexHeight` | `10` | `number` | G06 airborne backward launch arc peak height in studs above floor |

   - Wire all 7 defaults into `DungeonTableLoader.luau` (`DEFAULT_CONSTS` + `BossGymComedyRules.resolveConfig({...})`).

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/BossGymComedyRules.spec.luau` verifies: B13/B15 pool `{ "G02", "G03", "G01", "G04", "G06" }`, deterministic `candidateRoll` & nil-default ordering across 5 patterns with `maxPerEncounter = 3`, treadmill scale (`B13=2.60`, `B15=1.70`) / `beltTopY` (`3.328` / `2.176`) / contact trims / rebound profiles (`B13 inset 14, lateral -3, yaw +101°`; `B15 inset 12, lateral 0, yaw +90°`), speed tier info (`10/20/40/80/999` + clip names & playback speeds), placement solver (rear flight clearance, doorways, B13 braziers, all-blocked `nil`), full `TreadmillDrop` -> `RunningToTreadmill` -> `RunningOnBelt` -> 4 debounced button hits (`10->20->40->80->999`, rejecting hits during cooldown and outside `RunningOnBelt`) -> `OverdriveSpin` -> `LaunchingBackward` (arc sampling peaking near 10 studs and ending at rebound) -> `WallCrashFall` -> `Resolved_WallCrashed` (`5.0s`), ignored-treadmill `Resolved_Finished`, Tail-break & abort cancellations across all subPhases, NaN/Inf sanitization, `BossClipTimingConfig` `Boss_Common_Chase_Loop` entry, and `DungeonTableLoader` `BossG06*` const loading.
- [ ] `tests/sim/BossGymComedy.spec.luau` deterministically simulates: B13/B15 G06 full 4-hit escalation (`10->20->40->80->999`) -> backward launch -> wall crash -> `5.0s` `GroggyExpose`, ignored treadmill clean finish (`Resolved_Finished`), Tail-break cancellation mid-run & mid-launch, and 5-candidate pool scheduling respecting `maxPerEncounter = 3` and `40s` cooldown.
- [ ] `tests/unit/BossGymComedyDomain.spec.luau` passes cleanly with ONLY the 7 `candidateRoll` lines updated (`725, 907, 980`: `0.60 -> 0.50`; `1039, 1130, 1227, 1269`: `0.85 -> 0.70`).
- [ ] Zero Roblox engine globals inside `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` ran cleanly after editing `ConstDataSheet.xlsx`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-292.md (Delivery Record) and docs/tasks/TASK-293.md, and implement strictly within TASK-293's Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (especially DungeonRuntimeDomain, DungeonRuntimeAdapter, BossCombatFSM, BossPoseRules, client UI/VFX, Boss.model.json, or any lobby/Pen files). In tests/unit/BossGymComedyDomain.spec.luau, ONLY update the 7 `candidateRoll` lines (725, 907, 980: 0.60 -> 0.50; 1039, 1130, 1227, 1269: 0.85 -> 0.70).
Edit ConstDataSheet.xlsx (never hand-edit ConstDataSheet.txt) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossGymComedy -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-293.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
