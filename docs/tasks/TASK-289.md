# TASK-289: G04 Kettlebell Disaster Pure State Machine, Trajectory/Bounce Solver, Scheduler Expansion, ConstDataSheet & Deterministic Tests

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(pure-Luau G04 state machine, kettlebell drop placement solver, ray-circle wall-bounce trajectory & swept-segment hit solver, off-balance counter-topple threshold, scheduler expansion to `{ "G02", "G03", "G01", "G04" }`, `BossClipTimingConfig` entries, `ConstDataSheet.xlsx` sync via `DungeonTableLoader`, and deterministic Lune unit/simulation tests)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (PASS 1358/1358 tests; filtered BossGymComedy 88/88)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Extend `BossGymComedyRules.luau` with the 100% pure-Luau **G04: Kettlebell Disaster (`케틀벨 투척`)** placement solver, accelerating 3-swing FSM with slip-launch at `TASK-288`'s measured `11/30s` peak, deterministic straight-flight + 1-bounce arena wall trajectory & swept hit-detection math, and post-slip `SlipRecoil` (`Boss_Common_Brake`) -> `OffBalance` (`Boss_Common_Stun_Loop`) counter-topple (`5.0s` `GroggyExpose`) state machine; expand B13/B15 comedy scheduling to `{ "G02", "G03", "G01", "G04" }`; add measured clip timings & 8 `BossG04*` rows in `ConstDataSheet.xlsx`; and verify all boundaries and B13/B15 timelines via deterministic Lune unit & simulation tests.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` *(extend pure rules with G04 types, measured `TASK-288` constants, kettlebell scale/restY/release-offset helpers, drop placement solver, straight-flight + wall-bounce trajectory & swept-hit helpers, off-balance counter threshold, G04 kettlebell FSM, `ActiveComedyState` union, and `{ "G02", "G03", "G01", "G04" }` pilot candidate pool — zero Roblox engine globals)*
- `src/ReplicatedStorage/Shared/Config/BossClipTimingConfig.luau` *(add measured `Boss_Common_Stun_Loop = entry(2.200, true, nil, nil)` and `Boss_Gym_Exercise_KettlebellSwing = entry(1.967, true, nil, nil)` from `TASK-288` Delivery Record; `Boss_Common_Brake` and `Boss_Gym_Defeat_FallBack` already exist)*
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` *(append 8 `BossG04*` tuning rows, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` to regenerate `ConstDataSheet.txt` — NEVER hand-edit `.txt`)*
- `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau` *(add the 8 `BossG04*` defaults to `DEFAULT_CONSTS` and pass them into `BossGymComedyRules.resolveConfig(...)`)*
- `tests/unit/BossGymComedyDomain.spec.luau` *(ONLY update the 6 existing `candidateRoll` lines so G03 stays index 2 and G01 stays index 3 when the pilot pool expands from 3 to 4 candidates: lines `458, 538, 597` change `0.50` -> `0.35`, and lines `725, 907, 980` change `0.85` -> `0.60`; make ZERO other changes to this file)*
- `tests/unit/BossGymComedyRules.spec.luau` *(update B13/B15 pool tests for `{ "G02", "G03", "G01", "G04" }` + add exhaustive G04 unit tests for scale/restY/release-offset helpers, drop placement solver, ray-circle flight + wall-bounce trajectory, swept-segment hit detection, accelerating 3-swing slip-launch at `11/30s`, `SlipRecoil` -> `OffBalance` counter-topple vs recovery, projectile completion & landing events, Tail-break/abort cancellations across all subPhases, NaN/Inf guards, `BossClipTimingConfig` entries, and `BossG04*` const loading)*
- `tests/sim/BossGymComedy.spec.luau` *(add deterministic B13/B15 G04 simulations: full 3-swing slip-launch -> wall bounce -> dodge -> `OffBalance` counter-topple -> `ToppleFall` -> `5.0s` `GroggyExpose`, missed counter -> safe recovery (`Resolved_Recovered`), Tail-break cancellation mid-swing and during `OffBalance` (halting projectile hazard), and 4-candidate encounter scheduling respecting `maxPerEncounter = 3` and `40s` cooldown)*

### Out of Scope (Do NOT touch)
- `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `BossCombatFSM.luau`, `BossPoseRules.luau` (`TASK-290`, owned by Antigravity `Gemini Neon`)
- Client HUD, localization (`WildHunter.csv`), VFX, SFX (`SoundDataSheet.xlsx`), `BossGymComedyVfx.luau`, `DungeonHudController.client.luau`, `BossTelegraphController.luau`, `BossCutsceneDriver.luau` (`TASK-291`, owned by Cursor `Grok 4.7 High`)
- Any lobby / Pen / CompanionGradeVisual / Environment files
- Roblox Studio prefabs or `src/ReplicatedStorage/Animations/Boss.model.json` (`TASK-288` already DONE) or `default.project.json`

## 3. Reference
- Measured Studio constants & animation timings: `docs/tasks/TASK-288.md` (`## Delivery Record`)
- Design rules: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 2 `전투 시간과 발동 규칙`, Section 4 `G04 Kettlebell Disaster`, Section 5 `애니메이션과 모델 제작`)
- Existing G02/G03/G01 pure rules: `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau`

## 4. Specification & Data Contracts

### A. Measured Constants from `TASK-288` Delivery Record
- `Boss_Gym_Exercise_KettlebellSwing` (`rbxassetid://129712148228984`):
  - `KETTLEBELL_SWING_CLIP_NAME = "Boss_Gym_Exercise_KettlebellSwing"`
  - `KETTLEBELL_SWING_CLIP_LENGTH_SEC = 59 / 30` (`1.9666667`, `BossClipTimingConfig`: `entry(1.967, true, nil, nil)`)
  - `KETTLEBELL_SWING_BOTTOM_SEC = 0` *(B13 = `0`, B15 = `1/30`)*
  - `KETTLEBELL_SWING_RELEASE_SEC = 11 / 30` (`0.3666667s` — peak forward hand velocity on rising stroke where kettlebell slips out!)
- Off-Balance Stumble & Fall Clips (`TASK-288` verified `HasARD = true` on B13 & B15):
  - `KETTLEBELL_STUMBLE_ENTRY_CLIP_NAME = "Boss_Common_Brake"` (`lengthSec = 0.700`, non-looped)
  - `KETTLEBELL_STUMBLE_LOOP_CLIP_NAME = "Boss_Common_Stun_Loop"` (`lengthSec = 2.200`, looped, `BossClipTimingConfig`: `entry(2.200, true, nil, nil)`)
  - Knockdown uses existing `BossGymComedyRules.FALLBACK_CLIP_NAME` (`"Boss_Gym_Defeat_FallBack"`, `FALLBACK_BLEND_OUT_SEC = 1.15`)
- `G04DisasterKettlebell` Geometry, Scale & Bell-Center Release Offsets (`TASK-288` Delivery Record):
  - `KETTLEBELL_REST_OFFSET_Y = 0.81` (`pivotY = floorY + 0.81 * kettlebellScale`)
  - `KETTLEBELL_BODY_RADIUS_STUDS = 1.40`
  - `KETTLEBELL_DIST_RATIO = 40 / 75` *(40 studs on R = 75 arena)*
  - `KETTLEBELL_STAND_OFFSET_STUDS = 10`
  - `KETTLEBELL_ARRIVAL_TOLERANCE_STUDS = 2.5`
  - `MIN_KETTLEBELL_COUNTER_DAMAGE = 80`
  - `kettlebellScale = BossScale` (clamped to `[0.5, 2.5]`, default `1.0`; B13 = `1.30`, B15 = `0.85`; no B15 grip override needed).
  - Normalized continuous **bell-center** launch offsets (divide by `BossScale`, multiply once by `BossScale` at launch):
    - B13 (`monsterId == 113`): `{ right = 0.96723, height = 3.87972, forward = 7.35286 }`
    - B15 (`monsterId == 115`): `{ right = 0.63055, height = 4.47154, forward = 7.12450 }`
    - Fallback (other/nil): `{ right = 0.80, height = 4.18, forward = 7.24 }`

### B. `BossGymComedyRules.luau` Extended Types & API
Preserve ALL existing G02, G03, and G01 exported types, constants, and function signatures with 100% backward compatibility.

```luau
export type ComedyPatternId = "G02" | "G03" | "G01" | "G04"

-- Extend ComedyConfig with 11 G04 fields (keeping all existing G02/G03/G01 fields intact):
export type ComedyConfig = {
	-- existing G02/G03/G01/shared fields ...
	g04TotalSwings: number,        -- default 3 (clamped integer 2..5)
	g04DropSec: number,            -- default 0.80 (kettlebell drop-in beat before boss runs)
	g04RunTimeoutSec: number,      -- default 3.0
	g04FlightSpeed: number,        -- default 92.0 (studs/sec straight line skim toward wall)
	g04FlightDamageMult: number,   -- default 1.15 (straight line hit damage multiplier)
	g04BounceDamageMult: number,   -- default 0.95 (wall-bounce landing AoE damage multiplier)
	g04BounceDurationSec: number,  -- default 0.60 (airborne bounce arc duration from wall to landing)
	g04SlipRecoilSec: number,      -- default 0.70 (Boss_Common_Brake recoil immediately after slip)
	g04OffBalanceSec: number,      -- default 3.80 (Boss_Common_Stun_Loop counter-topple vulnerability window)
	g04CounterDpsSec: number,      -- default 1.60 (frozen threshold = scaledBossMaxHp * (1.60 / g01TargetClearSec))
	g04ToppleFallSec: number,      -- default 1.15 (Boss_Gym_Defeat_FallBack duration before GroggyExpose)
	g04ToppleDownSec: number,      -- default 5.00 (GroggyExpose duration after knocking over off-balance boss)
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
	y: number, -- height above arena floorY
	z: number,
	progress: number, -- [0, 1] within current segment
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
	swingIndex: number,          -- 0 before pickup, then 1..totalSwings
	totalSwings: number,         -- default 3
	swingElapsed: number,        -- raw clip-equivalent seconds within current swing [0, 59/30)
	swingSpeedMult: number,      -- 1.00 (swing 1) -> 1.25 (swing 2) -> 1.50 (final slip swing)
	aimLocked: boolean,
	aimDirX: number,
	aimDirZ: number,
	trajectory: KettlebellTrajectory?,
	projectilePhase: KettlebellProjectilePhase,
	projectileElapsed: number,
	counterDamageDealt: number,
	counterThreshold: number,    -- frozen at createKettlebellState
	resolved: boolean,
	grantToppleDownReward: boolean,
	downDurationSec: number,
}

export type ActiveComedyState = MirrorState | SquatState | ProteinState | KettlebellState

-- New Pure API (never mutates caller inputs; returns fresh copies)
function BossGymComedyRules.computeKettlebellScale(bossScale: number?, monsterId: number?): number
function BossGymComedyRules.computeKettlebellRestY(floorY: number, kettlebellScale: number): number
function BossGymComedyRules.getKettlebellReleaseOffset(monsterId: number?): KettlebellReleaseOffset
function BossGymComedyRules.computeKettlebellSwingSpeed(swingIndex: number, totalSwings: number): number
function BossGymComedyRules.computeKettlebellCounterThreshold(scaledBossMaxHp: number, config: ComedyConfig?): number
function BossGymComedyRules.resolveKettlebellPlacement(ctx: KettlebellPlacementContext): KettlebellPlacement?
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
function BossGymComedyRules.sampleKettlebellProjectile(
	state: KettlebellState
): KettlebellProjectileSample
function BossGymComedyRules.isPointHitByKettlebellSweep(
	prevX: number,
	prevZ: number,
	curX: number,
	curZ: number,
	targetX: number,
	targetZ: number,
	hitRadius: number
): boolean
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
function BossGymComedyRules.stepKettlebell(
	state: KettlebellState,
	dt: number,
	bossX: number,
	bossZ: number,
	aimTargetX: number?,
	aimTargetZ: number?,
	config: ComedyConfig?
): (KettlebellState, { G04StepEvent })
function BossGymComedyRules.applyKettlebellCounterDamage(
	state: KettlebellState,
	validDamage: number,
	config: ComedyConfig?
): (KettlebellState, boolean, number) -- (nextState, toppledNow, appliedDamage)
function BossGymComedyRules.onKettlebellBossTailBroken(state: KettlebellState): (KettlebellState, boolean)
function BossGymComedyRules.cancelKettlebell(state: KettlebellState): KettlebellState
```

### C. Rules & Edge Cases
1. **Candidate Pool & Selection**:
   - `getCandidatePool(113)` and `getCandidatePool(115)` return `{ "G02", "G03", "G01", "G04" }`. Any other `monsterId` (or NaN/Inf) returns `{}`.
   - `maxPerEncounter = 3` remains unchanged (so each B13/B15 fight picks up to 3 distinct patterns out of the 4 candidates with 40s cooldown and zero repeats).
   - `trySelectComedy` preserves exact nil-default ordering (`"G02"` -> `"G03"` -> `"G01"` -> `"G04"`) and finite `candidateRoll` indexing across remaining unused candidates (`[0, 0.25) -> G02`, `[0.25, 0.50) -> G03`, `[0.50, 0.75) -> G01`, `[0.75, 1.00) -> G04` when all 4 are unused).
2. **Scale, Rest Y & Bell-Center Release Offset (`TASK-288` Measured)**:
   - `computeKettlebellScale(bossScale, monsterId)`:
     - If `isFinite(bossScale)` and `bossScale > 0`, return `math.clamp(math.round(bossScale * 100) / 100, 0.5, 2.5)`.
     - Else if `monsterId == 113` -> `1.30`; else if `monsterId == 115` -> `0.85`; else `1.0`.
   - `computeKettlebellRestY(floorY, kettlebellScale)`:
     - `safeScale = if isFinite(kettlebellScale) and kettlebellScale > 0 then kettlebellScale else 1`
     - Return `finiteOr(floorY, 0) + KETTLEBELL_REST_OFFSET_Y * safeScale` (`0.81 * safeScale`).
   - `getKettlebellReleaseOffset(monsterId)`:
     - `113` -> `{ right = 0.96723, height = 3.87972, forward = 7.35286 }`
     - `115` -> `{ right = 0.63055, height = 4.47154, forward = 7.12450 }`
     - default -> `{ right = 0.80, height = 4.18, forward = 7.24 }`
3. **Swing Acceleration (`computeKettlebellSwingSpeed`)**:
   - `total = math.clamp(math.floor(finiteOr(totalSwings, 3)), 2, 5)`
   - `idx = math.clamp(math.floor(finiteOr(swingIndex, 1)), 1, total)`
   - Linearly ramp from `1.00` on swing `1` to `1.50` on the final slip swing (`total`):
     `1.00 + 0.50 * ((idx - 1) / (total - 1))` (for default `total = 3`: swing 1 = `1.00`, swing 2 = `1.25`, swing 3 = `1.50`).
4. **Frozen Off-Balance Counter Threshold (`computeKettlebellCounterThreshold`)**:
   - `scaledBossMaxHp` ALREADY carries the single party multiplier. NEVER apply a second party multiplier!
   - `refPartyDps = scaledBossMaxHp / active.g01TargetClearSec` (default `/ 55`).
   - `raw = math.ceil(refPartyDps * active.g04CounterDpsSec)` (default `1.6s` of reference party DPS = `~2.9%` of `scaledBossMaxHp` — rewarding and responsive after dodging the kettlebell!).
   - Return `math.max(MIN_KETTLEBELL_COUNTER_DAMAGE, raw)` (non-finite or `<= 0` returns `80`).
5. **Drop Placement Solver (`resolveKettlebellPlacement`)**:
   - Probes 16 evenly spaced angles (`angle = baseAngleRad + i * (2*pi/16)`, `i = 0..15`) at `kbDist = arenaRadius * (40 / 75)` (`40` studs on `R = 75` arena).
   - `kettlebellX = centerX + cos(angle) * kbDist`, `kettlebellZ = centerZ + sin(angle) * kbDist`.
   - `inwardX = -cos(angle)`, `inwardZ = -sin(angle)`.
   - `standX = kettlebellX + inwardX * 10`, `standZ = kettlebellZ + inwardZ * 10`.
   - `bossFaceX = -inwardX`, `bossFaceZ = -inwardZ` (initially faces outward toward the kettlebell; turns toward aim target once swinging).
   - Reject candidate if `arenaRadius <= 0` or `dist(kb, center) > arenaRadius - 12` or `dist(stand, center) >= arenaRadius - 8`, or within `(doorway.widthStuds or 16) * 0.5 + 8` of a doorway, or within `math.max(0, circle.radius) + 10` of a forbidden circle.
   - Prefer valid candidates whose `dist(boss, stand)` is within `[14, 54]` studs (closest to `30` studs, deterministic lowest-index tie-break); fallback to max min-clearance; return `nil` if zero valid candidates.
6. **Straight Flight + 1-Bounce Trajectory Solver (`computeKettlebellTrajectory`)**:
   - Sanitize `dirX, dirZ`: normalize `(aimDirX, aimDirZ)`; if degenerate/non-finite, fallback to unit vector from `(bossX, bossZ)` toward `(arenaCenterX, arenaCenterZ)` or `(0, -1)`.
   - Compute bell-center launch origin using `off = getKettlebellReleaseOffset(monsterId)` and `safeScale = computeKettlebellScale(kettlebellScale, monsterId)`:
     - Right perpendicular vector in XZ for forward `(dirX, dirZ)` is `rightX = -dirZ`, `rightZ = dirX`.
     - `rawStartX = bossX + dirX * (off.forward * safeScale) + rightX * (off.right * safeScale)`
     - `rawStartZ = bossZ + dirZ * (off.forward * safeScale) + rightZ * (off.right * safeScale)`
     - `startHeight = math.max(1.2, off.height * safeScale)`
   - Effective wall boundary radius: `wallMargin = math.max(4.0, KETTLEBELL_BODY_RADIUS_STUDS * safeScale + 2.0)`, `effR = math.max(12.0, finiteOr(arenaRadius, 75) - wallMargin)`.
   - Clamp `(rawStartX, rawStartZ)` inside radius `effR - 4.0` around `(arenaCenterX, arenaCenterZ)` to guarantee forward ray intersects the boundary circle cleanly.
   - **Ray-Circle Wall Intersection**:
     - Solve `|(start - center) + t * dir|^2 = effR^2` for the positive root `t > 0` (`ox = startX - centerX`, `oz = startZ - centerZ`, `b = ox * dirX + oz * dirZ`, `c = ox*ox + oz*oz - effR*effR`, `disc = math.max(0, b*b - c)`, `t = math.max(6.0, -b + math.sqrt(disc))`).
     - `impactX = startX + dirX * t`, `impactZ = startZ + dirZ * t`, `flightDist = t`.
     - `speed = math.max(20.0, active.g04FlightSpeed)` (default `92`), `flightDurationSec = math.clamp(flightDist / speed, 0.35, 1.40)`.
     - `lineHalfWidth = math.max(3.5, KETTLEBELL_BODY_RADIUS_STUDS * safeScale + 2.2)`.
   - **1-Bounce Reflection**:
     - Inward wall normal `nx, nz = normalize(centerX - impactX, centerZ - impactZ)` (fallback `(-dirX, -dirZ)`).
     - Reflect `dir` across wall normal: `dotDN = dirX * nx + dirZ * nz`, `rx = dirX - 2 * dotDN * nx`, `rz = dirZ - 2 * dotDN * nz`. If `rx * nx + rz * nz <= 0.15`, blend or fallback to `(nx, nz)` so the bounce ALWAYS rebounds cleanly inward into the arena! Normalize `(rx, rz)`.
     - `bounceDist = math.clamp(effR * 0.34, 16.0, 28.0)`.
     - `(bounceX, bounceZ)` = `(impactX + rx * bounceDist, impactZ + rz * bounceDist)`, clamped within `effR - 2.0` of center.
     - `bounceDurationSec = math.clamp(active.g04BounceDurationSec, 0.30, 1.50)` (default `0.60`), `bounceRadius = math.max(8.5, KETTLEBELL_BODY_RADIUS_STUDS * safeScale * 5.0 + 3.0)`, `bounceApexHeight = math.max(7.0, 8.5 * safeScale)`.
7. **Projectile Sampling & Swept-Segment Hit Detection**:
   - `sampleKettlebellProjectile(state)`:
     - `"Flying"` (with `trajectory`): `t = clamp(projectileElapsed / flightDurationSec, 0, 1)`, linear XZ from `start` to `impact`, parabolic skim height `y = lerp(startHeight, restY + 1.2, t) + 2.0 * sin(pi * t)`, `activeHazard = true`.
     - `"Bouncing"` (with `trajectory`): `t = clamp(projectileElapsed / bounceDurationSec, 0, 1)`, linear XZ from `impact` to `bounce`, high comic bounce arc `y = restY + (bounceApexHeight - restY) * 4 * t * (1 - t)`, `activeHazard = false` (damage applies once on landing AoE!).
     - `"Landed"` (with `trajectory`): `(bounceX, restY, bounceZ)`, `progress = 1`, `activeHazard = false`.
     - `"Held"` or `"Cancelled"` or nil trajectory: `(kettlebellX, restY, kettlebellZ)`, `progress = 0`, `activeHazard = false`.
   - `isPointHitByKettlebellSweep(prevX, prevZ, curX, curZ, targetX, targetZ, hitRadius)`:
     - Returns `false` if any argument is non-finite or `hitRadius <= 0`.
     - Computes exact closest point on 2D segment `(prevX, prevZ) -> (curX, curZ)` to `(targetX, targetZ)` (handling zero-length segment cleanly) and returns `distSq <= hitRadius * hitRadius`.
8. **G04 State Machine (`stepKettlebell`)**:
   - Non-positive / non-finite `dt` or `resolved == true`: no-op returning `(copy, {})`.
   - `KettlebellDrop` -> after `g04DropSec` (`0.80s`) -> `RunningToKettlebell` (emits `"KettlebellRunStarted"`).
   - `RunningToKettlebell` -> if `dist(boss, stand) <= 2.5` OR `subPhaseElapsed >= g04RunTimeoutSec` (`3.0s`) -> `Swinging` (`swingIndex = 1`, `swingElapsed = 0`, `swingSpeedMult = computeKettlebellSwingSpeed(1, totalSwings)`, `aimLocked = false`; emits `"KettlebellPickupStarted"` and `"KettlebellSwingStarted"`).
   - `Swinging`:
     - While `aimLocked == false`: if finite `(aimTargetX, aimTargetZ)` is supplied and `dist(boss, aimTarget) > 0.5`, update `(aimDirX, aimDirZ)` and `(bossFaceX, bossFaceZ)` toward `(aimTargetX, aimTargetZ)`.
     - Advance `swingElapsed += dt * swingSpeedMult`.
     - For swings `1 .. (totalSwings - 1)`: when `swingElapsed + BEAT_EPS >= KETTLEBELL_SWING_CLIP_LENGTH_SEC` (`59/30`), wrap `swingElapsed` remainder (converted cleanly via next speed), increment `swingIndex += 1`, update `swingSpeedMult`, and emit `"KettlebellSwingStarted"`.
       - When entering the **final slip swing** (`swingIndex == totalSwings`) and `aimLocked == false`: lock `aimLocked = true`, compute `trajectory = computeKettlebellTrajectory(...)` from `(bossX, bossZ)` along `(aimDirX, aimDirZ)`, lock `(bossFaceX, bossFaceZ) = (trajectory.dirX, trajectory.dirZ)`, and emit `"KettlebellAimLocked"`!
     - On the **final slip swing** (`swingIndex == totalSwings`): as soon as `swingElapsed + BEAT_EPS >= KETTLEBELL_SWING_RELEASE_SEC` (`11/30`):
       - Ensure `aimLocked` & `trajectory` exist (compute if `totalSwings` skipped).
       - Set `projectilePhase = "Flying"`, `projectileElapsed = 0`.
       - Transition `subPhase = "SlipRecoil"`, `subPhaseElapsed = 0`.
       - Emit `"KettlebellSlipLaunched"`!
   - **Projectile Progression (runs during `SlipRecoil` and `OffBalance` whenever `projectilePhase == "Flying"` or `"Bouncing"`)**:
     - `"Flying"`: advance `projectileElapsed`; when `>= trajectory.flightDurationSec`, carry over remainder into `"Bouncing"` and emit `"KettlebellWallBounced"`.
     - `"Bouncing"`: advance `projectileElapsed`; when `>= trajectory.bounceDurationSec`, set `projectilePhase = "Landed"`, `projectileElapsed = trajectory.bounceDurationSec`, and emit `"KettlebellBounceLanded"`.
   - `SlipRecoil`: after `g04SlipRecoilSec` (`0.70s`) -> `"OffBalance"` (`subPhaseElapsed = 0`, emits `"KettlebellOffBalanceStarted"`).
   - `OffBalance`: after `g04OffBalanceSec` (`3.80s`) -> `"Resolved_Recovered"` (`resolved = true`, `grantToppleDownReward = false`, `downDurationSec = 0`, emits `"KettlebellRecovered"`).
   - `ToppleFall`: after `g04ToppleFallSec` (`1.15s`) -> `"Resolved_Toppled"` (`resolved = true`, `grantToppleDownReward = true`, `downDurationSec = active.g04ToppleDownSec` (`5.0s`), emits `"KettlebellToppleKnockdown"`).
9. **Off-Balance Counter-Topple (`applyKettlebellCounterDamage`) & Cancellation Priority**:
   - `applyKettlebellCounterDamage(state, validDamage, config)`:
     - Valid ONLY while `resolved == false` and (`subPhase == "SlipRecoil"` or `subPhase == "OffBalance"`). Any damage during `KettlebellDrop`, `RunningToKettlebell`, `Swinging`, `ToppleFall`, or terminal states returns `(copy, false, 0)` *(boss still takes normal HP damage, only counter-topple buildup accumulates after slipping!)*.
     - Non-positive / NaN / Inf `validDamage` -> `(copy, false, 0)`.
     - `counterDamageDealt = math.min(counterThreshold, counterDamageDealt + validDamage)`.
     - When `counterDamageDealt >= counterThreshold`: transition to `"ToppleFall"`, `subPhaseElapsed = 0`, set `projectilePhase = if projectilePhase == "Flying" or projectilePhase == "Bouncing" then "Cancelled" else projectilePhase` *(safely cancels remaining flying hazard on topple, matching G03's shockwave-cancel principle!)*, return `(nextState, true, validDamage)`.
   - `onKettlebellBossTailBroken(state)`: if `resolved == false` (including `Swinging`, `SlipRecoil`, `OffBalance`, `ToppleFall`), transitions to `"Cancelled_TailBroken"`, `resolved = true`, `projectilePhase = "Cancelled"`, `grantToppleDownReward = false`, `downDurationSec = 0`, returns `(nextState, true)`.
   - `cancelKettlebell(state)`: if `resolved == false`, transitions to `"Cancelled_Aborted"`, `resolved = true`, `projectilePhase = "Cancelled"`, `grantToppleDownReward = false`, `downDurationSec = 0`.
10. **`BossClipTimingConfig.luau`**:
    - Add in alphabetical order inside `CLIPS`:
      - `Boss_Common_Stun_Loop = entry(2.200, true, nil, nil),`
      - `Boss_Gym_Exercise_KettlebellSwing = entry(1.967, true, nil, nil),`
11. **`ConstDataSheet.xlsx` & `DungeonTableLoader.luau`**:
    - Append these 8 rows to `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` (then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`):

| Key | Value | Type | Desc |
|---|---:|---|---|
| `BossG04TotalSwings` | `3` | `number` | G04 kettlebell swing count before slipping on final swing |
| `BossG04FlightSpeed` | `92` | `number` | G04 slipped kettlebell straight flight speed in studs per second |
| `BossG04FlightDamageMult` | `1.15` | `number` | G04 slipped kettlebell straight-line hit damage multiplier |
| `BossG04BounceDamageMult` | `0.95` | `number` | G04 kettlebell wall-bounce landing AoE damage multiplier |
| `BossG04BounceDurationSec` | `0.6` | `number` | G04 airborne duration in seconds from wall impact to bounce landing |
| `BossG04OffBalanceSec` | `3.8` | `number` | G04 off-balance counter-topple window duration in seconds after recoil |
| `BossG04CounterDpsSec` | `1.6` | `number` | G04 reference party DPS seconds required during off-balance to topple boss |
| `BossG04ToppleDownSec` | `5` | `number` | G04 boss knockdown GroggyExpose duration after off-balance counter topple |

    - Wire all 8 defaults into `DungeonTableLoader.luau` (`DEFAULT_CONSTS` + `BossGymComedyRules.resolveConfig({...})`).

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossGymComedyRules.spec.luau` verifies: B13/B15 pool `{ "G02", "G03", "G01", "G04" }`, deterministic `candidateRoll` & nil-default ordering across 4 patterns with `maxPerEncounter = 3`, kettlebell scale (`B13=1.30`, `B15=0.85`) / `restOffsetY = 0.81` / bell-center release offsets, swing speed ramp (`1.00 -> 1.25 -> 1.50`), drop placement solver (wall clearance, doorways, B13 braziers, all-blocked `nil`), ray-circle wall intersection + inward bounce trajectory + swept-segment hit detection (tunneling prevention & edge cases), full `KettlebellDrop` -> `RunningToKettlebell` -> `Swinging` (aim lock on final swing + slip launch at `11/30s`) -> `SlipRecoil` (`0.70s`) -> `OffBalance` (`3.80s`) -> `Resolved_Recovered` vs counter-topple -> `ToppleFall` (`1.15s`) -> `Resolved_Toppled` (`5.0s`), projectile `Flying -> Bouncing -> Landed` transitions, frozen counter threshold (solo vs 4P single scaling, floor `80`), Tail-break & abort cancellations halting active projectile hazard, NaN/Inf sanitization, `BossClipTimingConfig` `Boss_Gym_Exercise_KettlebellSwing` & `Boss_Common_Stun_Loop` entries, and `DungeonTableLoader` `BossG04*` const loading.
- [x] `tests/sim/BossGymComedy.spec.luau` deterministically simulates: B13/B15 G04 full 3-swing slip-launch -> wall bounce -> dodge -> `OffBalance` counter-topple -> `5.0s` `GroggyExpose`, missed counter -> clean recovery (`Resolved_Recovered`), Tail-break cancellation mid-swing and during `OffBalance`, and 4-candidate pool scheduling respecting `maxPerEncounter = 3` and `40s` cooldown.
- [x] `tests/unit/BossGymComedyDomain.spec.luau` passes cleanly with ONLY the 6 `candidateRoll` lines updated (`458, 538, 597`: `0.50 -> 0.35`; `725, 907, 980`: `0.85 -> 0.60`).
- [x] Zero Roblox engine globals inside `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` ran cleanly after editing `ConstDataSheet.xlsx`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-288.md (Delivery Record) and docs/tasks/TASK-289.md, and implement strictly within TASK-289's Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (especially DungeonRuntimeDomain, DungeonRuntimeAdapter, BossCombatFSM, BossPoseRules, client UI/VFX, Boss.model.json, or any lobby/Pen files). In tests/unit/BossGymComedyDomain.spec.luau, ONLY update the 6 `candidateRoll` lines (458, 538, 597: 0.50 -> 0.35; 725, 907, 980: 0.85 -> 0.60).
Edit ConstDataSheet.xlsx (never hand-edit ConstDataSheet.txt) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossGymComedy -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-289.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
