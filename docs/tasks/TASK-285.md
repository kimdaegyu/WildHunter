# TASK-285: G01 Protein Rush Pure State Machine, Scheduler Expansion, ConstDataSheet & Deterministic Tests

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(pure-Luau G01 state machine, shaker placement solver, party-scaled DPS interrupt threshold, post-drink ProteinRage+Exhausted buff & speed-cap rules, scheduler expansion to `{ "G02", "G03", "G01" }`, `BossClipTimingConfig` entry, `ConstDataSheet.xlsx` sync via `DungeonTableLoader`, and deterministic Lune unit/simulation tests)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (PASS 1339/1339 tests; filtered BossGymComedy 69/69)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Extend `BossGymComedyRules.luau` with the 100% pure-Luau **G01: Protein Rush (`단백질 폭풍 섭취`)** placement solver, per-rig shaker scale/grip spec, 5-second drinking & 4-stage liquid drain FSM, fixed party-baseline DPS interrupt threshold, and post-drink `ProteinRage` (+40% ATK / +30% speed with enrage overlap cap) -> 2s `Exhausted` buff state machine using `TASK-284`'s measured Studio constants; expand B13/B15 comedy scheduling to `{ "G02", "G03", "G01" }`; add the `Boss_Gym_Comedy_ProteinDrink` timing entry & 8 `BossG01*` rows in `ConstDataSheet.xlsx`; and verify all boundaries and B13/B15 timelines via deterministic Lune unit & simulation tests.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` *(extend pure rules with G01 types, measured `TASK-284` constants, shaker placement solver, per-species grip spec helper, frozen DPS interrupt threshold calculator, G01 protein FSM, `ProteinBuffState` rage+exhausted helper + enrage-overlap speed cap, `ActiveComedyState` union, and `{ "G02", "G03", "G01" }` pilot candidate pool — zero Roblox engine globals)*
- `src/ReplicatedStorage/Shared/Config/BossClipTimingConfig.luau` *(add measured `Boss_Gym_Comedy_ProteinDrink = entry(1.800, true, nil, nil)` from `TASK-284` Delivery Record; `Boss_Common_Throw_Dumbbell` already exists as `entry(2.467, false, 1.033, 1.133)`)*
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` *(append 8 `BossG01*` tuning rows, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` to regenerate `ConstDataSheet.txt` — NEVER hand-edit `.txt`)*
- `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau` *(add the 8 `BossG01*` defaults to `DEFAULT_CONSTS` and pass them into `BossGymComedyRules.resolveConfig(...)`)*
- `tests/unit/BossGymComedyDomain.spec.luau` *(ONLY update the 3 `ctx.candidateRoll = 0.75` lines in the G03 tests to `ctx.candidateRoll = 0.50` so G03 stays index 2 when the pool expands from 2 to 3 candidates; make zero other changes to this file)*
- `tests/unit/BossGymComedyRules.spec.luau` *(update B13/B15 pool tests for `{ "G02", "G03", "G01" }` + add exhaustive G01 unit tests for shaker scale/restY/grip spec, placement solver, frozen DPS interrupt threshold (solo vs 4P, no double party scaling, no player-DPS inflation), Spotted -> RunningToShaker -> 5s Drinking (4->3->2->1->0 liquid drain + gulp beats at 0.65s/1.10s) -> SpitTake -> Resolved_Interrupted vs TossAndFlex (toss release at 31/30s) -> Resolved_Enraged, ProteinRage (8s, +40% dmg, +30% speed capped at 1.45x when overlapping Enrage) -> Exhausted (2s) -> Ended, Tail-break/abort cancellations across all subPhases, clip timing entry, and `BossG01*` const loading)*
- `tests/sim/BossGymComedy.spec.luau` *(add deterministic B13/B15 G01 simulations: 5s chug completion -> bottle toss -> 8s ProteinRage (+enrage overlap cap) -> 2s Exhausted, mid-chug DPS interrupt -> SpitTake -> 5s knockdown (including mid-chug party drop keeping frozen threshold), full 3-comedy encounter cycling `G02 -> 40s cooldown -> G03 -> 40s cooldown -> G01 -> pool exhausted`, and Tail-break priority during `SpitTake` / `TossAndFlex`)*

### Out of Scope (Do NOT touch)
- `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `BossCombatFSM.luau`, `BossPoseRules.luau` (`TASK-286`, owned by Antigravity `Gemini Neon`)
- Client HUD, localization (`WildHunter.csv`), VFX, SFX (`SoundDataSheet.xlsx`), `BossTelegraphController.luau`, `DungeonHudController.client.luau`, `BossCutsceneDriver.luau` (`TASK-287`, owned by Cursor `Grok 4.7 High`)
- Any lobby / Pen / CompanionGradeVisual / Environment files currently modified in the working tree
- Roblox Studio prefabs or `src/ReplicatedStorage/Animations/Boss.model.json` (`TASK-284` already DONE) or `default.project.json`

## 3. Reference
- Measured Studio constants & animation timings: `docs/tasks/TASK-284.md` (`## Delivery Record`)
- Design rules: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 2 `전투 시간과 발동 규칙`, Section 3 `G01 · Protein Rush`, Section 5 `애니메이션과 모델 제작`)
- Existing G02/G03 pure rules: `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau`

## 4. Specification & Data Contracts

### A. Measured Constants from `TASK-284` Delivery Record
- `Boss_Gym_Comedy_ProteinDrink` (`rbxassetid://131205038728761`):
  - `PROTEIN_DRINK_CLIP_NAME = "Boss_Gym_Comedy_ProteinDrink"`
  - `PROTEIN_DRINK_CLIP_LENGTH_SEC = 1.8` (`BossClipTimingConfig`: `entry(1.800, true, nil, nil)`)
  - `PROTEIN_GULP_BEATS_SEC = { 0.65, 1.10 }` *(2 Gulp markers per 1.8s cycle)*
- `Boss_Common_Throw_Dumbbell` (`rbxassetid://74849853635213`, already in `BossClipTimingConfig`):
  - `PROTEIN_THROW_CLIP_NAME = "Boss_Common_Throw_Dumbbell"`
  - `PROTEIN_THROW_RELEASE_SEC = 31 / 30` (`1.0333333333s` — HitStart release cue for empty bottle toss)
- `G01ProteinShaker` Geometry & Placement:
  - `SHAKER_REST_OFFSET_Y = 2.20` (`pivotY = floorY + 2.20 * shakerScale`)
  - `SHAKER_DIST_RATIO = 51 / 75` (`0.68` -> `51` studs on `R = 75` arena; leaves `24` studs to Circle wall and `>= 18.29` studs to Octagon wall)
  - `SHAKER_STAND_OFFSET_STUDS = 10` *(boss approaches from center and stops 10 studs inward of drop for full melee access)*
  - `SHAKER_ARRIVAL_TOLERANCE_STUDS = 2.5`
  - `SHAKER_LIQUID_MAX_STAGE = 4` *(4 stacked liquid stages: `4 -> 3 -> 2 -> 1 -> 0` empty)*
  - `SHAKER_SPOUT_LOCAL = { x = 0, y = 3.36, z = 0.69 }`
  - `MIN_PROTEIN_INTERRUPT_DAMAGE = 100`
  - Per-rig scale & grip specs (`TASK-284` Delivery Record, scale-1 shaker space, XYZ Euler degrees):
    - B13 Polar Bear (`113`, `BossScale = 1.30`): `shakerScale = 1.29`, prefab default grip `{ pos = { x = 0, y = 0.17, z = 0.69 }, rotDeg = { x = -25.85, y = 57.83, z = 57.40 }, isOverride = false }`
    - B15 Pomeranian (`115`, `BossScale = 0.85`): `shakerScale = 0.92`, clone override grip `{ pos = { x = 0, y = 0.19, z = 1.36 }, rotDeg = { x = -31.10, y = 62.22, z = 63.14 }, isOverride = true }`

### B. `BossGymComedyRules.luau` Extended Types & API
Preserve ALL existing G02 and G03 exported types, constants, and function signatures with 100% backward compatibility.

```luau
export type ComedyPatternId = "G02" | "G03" | "G01"

-- Extend ComedyConfig with 12 G01 fields (keeping all existing G02/G03 fields intact):
export type ComedyConfig = {
	-- existing G02/G03/shared fields ...
	g01SpottedSec: number,           -- default 1.0 (discovery pause + double bounce + ! -> heart)
	g01RunTimeoutSec: number,        -- default 3.0
	g01DrinkDurationSec: number,     -- default 5.0 (starts only after arriving and beginning to drink)
	g01TargetClearSec: number,       -- default 55.0 (on-tier reference clear duration; 45-65s midpoint)
	g01InterruptDpsSec: number,      -- default 3.0 (threshold = scaledBossMaxHp * (3.0 / 55.0), frozen at start)
	g01SpitTakeSec: number,          -- default 0.65 (brief spit-take & flying shaker beat before GroggyExpose)
	g01InterruptDownSec: number,     -- default 5.0 (GroggyExpose duration after interrupt)
	g01TossFlexSec: number,          -- default 1.65 (empty bottle toss at 31/30s + brief boast before rage)
	g01RageDurationSec: number,      -- default 8.0
	g01RageDamageMult: number,       -- default 1.40 (+40% attack damage)
	g01RageSpeedMult: number,        -- default 1.30 (+30% attack speed)
	g01RageExhaustedSec: number,     -- default 2.0 (brief post-rage tired window)
	g01MaxCombinedSpeedMult: number, -- default 1.45 (caps Enrage * ProteinRage speed so telegraphs stay readable)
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
	liquidStage: number,         -- 4 -> 3 -> 2 -> 1 -> 0
	drinkCycleElapsed: number,   -- [0, 1.8) within looping drink clip
	nextGulpBeatIndex: number,   -- 1..2 (0.65s, 1.10s)
	gulpBeatCount: number,
	damageDealt: number,         -- valid damage accumulated ONLY during Drinking
	interruptThreshold: number,  -- frozen at createProteinState (never re-scaled on mid-fight party change)
	tossReleased: boolean,       -- latched once at PROTEIN_THROW_RELEASE_SEC (31/30s) during TossAndFlex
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

export type ActiveComedyState = MirrorState | SquatState | ProteinState

-- New Pure API (never mutates caller inputs; returns fresh copies)
function BossGymComedyRules.computeShakerScale(bossScale: number?, monsterId: number?): number
function BossGymComedyRules.computeShakerRestY(floorY: number, shakerScale: number): number
function BossGymComedyRules.getShakerGripSpec(monsterId: number?): ShakerGripSpec
function BossGymComedyRules.computeProteinInterruptThreshold(scaledBossMaxHp: number, config: ComedyConfig?): number
function BossGymComedyRules.computeProteinLiquidStage(elapsedSec: number, durationSec: number): number
function BossGymComedyRules.resolveShakerPlacement(ctx: ShakerPlacementContext): ShakerPlacement?
function BossGymComedyRules.createProteinState(
	instanceId: number,
	placement: ShakerPlacement,
	scaledBossMaxHp: number,
	startedAt: number,
	config: ComedyConfig?
): ProteinState
function BossGymComedyRules.stepProtein(
	state: ProteinState,
	dt: number,
	bossX: number,
	bossZ: number,
	config: ComedyConfig?
): (ProteinState, { G01StepEvent })
function BossGymComedyRules.applyProteinDamage(
	state: ProteinState,
	validDamage: number,
	config: ComedyConfig?
): (ProteinState, boolean, number) -- (nextState, interruptedNow, appliedDamage)
function BossGymComedyRules.onProteinBossTailBroken(state: ProteinState): (ProteinState, boolean)
function BossGymComedyRules.cancelProtein(state: ProteinState): ProteinState

function BossGymComedyRules.createProteinBuffState(config: ComedyConfig?): ProteinBuffState
function BossGymComedyRules.stepProteinBuff(
	buff: ProteinBuffState,
	dt: number
): (ProteinBuffState, { ProteinBuffEvent })
function BossGymComedyRules.resolveProteinCombatModifiers(
	baseEnrageSpeedMult: number?,
	baseEnrageDamageMult: number?,
	isEnraged: boolean?,
	buff: ProteinBuffState?,
	config: ComedyConfig?
): ProteinCombatModifiers
```

### C. Rules & Edge Cases
1. **Candidate Pool & Selection**:
   - `getCandidatePool(113)` and `getCandidatePool(115)` return `{ "G02", "G03", "G01" }`. Any other `monsterId` (or NaN/Inf) returns `{}`.
   - `trySelectComedy` preserves exact nil-default ordering (`"G02"` -> `"G03"` -> `"G01"`) and finite `candidateRoll` indexing across remaining unused candidates.
2. **Shaker Scale, Rest Y & Grip Spec (`TASK-284` Measured)**:
   - `computeShakerScale(bossScale, monsterId)`:
     - If `monsterId == 113` -> `1.29`; if `monsterId == 115` -> `0.92`.
     - Otherwise `scale = finiteOr(bossScale, 1)`, return `math.clamp(math.round((0.92 + (scale - 0.85) * 0.37 / 0.45) * 100) / 100, 0.92, 1.29)`.
   - `computeShakerRestY(floorY, shakerScale)`:
     - `safeScale = if isFinite(shakerScale) and shakerScale > 0 then shakerScale else 1`
     - Return `finiteOr(floorY, 0) + SHAKER_REST_OFFSET_Y * safeScale` (`2.20 * safeScale`).
   - `getShakerGripSpec(monsterId)`:
     - If `monsterId == 115`: `{ posX = 0, posY = 0.19, posZ = 1.36, rotXDeg = -31.10, rotYDeg = 62.22, rotZDeg = 63.14, isOverride = true }`.
     - Default (including `113`): `{ posX = 0, posY = 0.17, posZ = 0.69, rotXDeg = -25.85, rotYDeg = 57.83, rotZDeg = 57.40, isOverride = false }`.
3. **Frozen Party-Baseline DPS Interrupt Threshold (`computeProteinInterruptThreshold`)**:
   - `scaledBossMaxHp` ALREADY carries the floor's single party multiplier (`1.0 / 1.7 / 2.4 / 3.2`). NEVER apply a second party multiplier!
   - `refPartyDps = scaledBossMaxHp / active.g01TargetClearSec` (default `scaledBossMaxHp / 55`).
   - `raw = math.ceil(refPartyDps * active.g01InterruptDpsSec)` (default `3s` of reference party DPS = `~5.45%` of `scaledBossMaxHp`, i.e., sustaining 60% of reference DPS across the 5s drink succeeds!).
   - Return `math.max(MIN_PROTEIN_INTERRUPT_DAMAGE, raw)` (for non-finite or `<= 0` `scaledBossMaxHp`, return `MIN_PROTEIN_INTERRUPT_DAMAGE` = `100`).
   - `createProteinState` freezes `interruptThreshold` once at spawn; subsequent party leaves or downed players do NOT mutate `interruptThreshold`.
4. **Shaker Placement Solver (`resolveShakerPlacement`)**:
   - Probes 16 evenly spaced angles (`angle = baseAngleRad + i * (2*pi/16)`, `i = 0..15`) at `shakerDist = arenaRadius * (51 / 75)`.
   - `shakerX = centerX + cos(angle) * shakerDist`, `shakerZ = centerZ + sin(angle) * shakerDist`.
   - `inwardX = -cos(angle)`, `inwardZ = -sin(angle)`.
   - `standX = shakerX + inwardX * 10`, `standZ = shakerZ + inwardZ * 10`.
   - `bossFaceX = -inwardX`, `bossFaceZ = -inwardZ`.
   - Reject candidate if:
     - `arenaRadius <= 0` or `dist(shaker, center) > arenaRadius - 12` or `dist(stand, center) >= arenaRadius - 8`, OR
     - either `shaker` or `stand` is within `(doorway.widthStuds or 16) * 0.5 + 8` of a doorway, OR
     - either `shaker` or `stand` is within `math.max(0, circle.radius) + 10` of a forbidden circle (e.g., B13 braziers or poison pools).
   - Among valid candidates, prefer those whose `dist(boss, stand)` is within `[16, 56]` studs (closest to `34` studs, deterministic lowest-index tie-break); otherwise pick valid candidate with max min-clearance; return `nil` if zero candidates are valid.
5. **Liquid Stage Calculation (`computeProteinLiquidStage`)**:
   - If `durationSec <= 0` or non-finite -> `0`.
   - `progress = math.clamp(finiteOr(elapsedSec, 0) / durationSec, 0, 1)`.
   - If `progress + BEAT_EPS >= 1` -> `0`.
   - Else `4 - math.floor(progress * 4)` (so `[0, 0.25) -> 4`, `[0.25, 0.50) -> 3`, `[0.50, 0.75) -> 2`, `[0.75, 1.0) -> 1`, `>= 1.0 -> 0`).
6. **G01 State Machine (`stepProtein`)**:
   - `Spotted` -> after `g01SpottedSec` (`1.0s`) -> `RunningToShaker` (emits `"ProteinRunStarted"`).
   - `RunningToShaker` -> if `dist(boss, stand) <= 2.5` OR `subPhaseElapsed >= g01RunTimeoutSec` (`3.0s`) -> `Drinking` (`subPhaseElapsed = 0`, `liquidStage = 4`, `drinkCycleElapsed = 0`, `nextGulpBeatIndex = 1`, emits `"ProteinDrinkStarted"`).
   - `Drinking`:
     - Advance `subPhaseElapsed` and `drinkCycleElapsed` (handles arbitrary `dt` cleanly with loop guard).
     - Whenever `drinkCycleElapsed` crosses `PROTEIN_GULP_BEATS_SEC[nextGulpBeatIndex]` (`0.65s`, `1.10s`) while `subPhaseElapsed < g01DrinkDurationSec`, increment `gulpBeatCount += 1`, advance `nextGulpBeatIndex` (wrapping across `1.8s` cycle length), and emit `"ProteinGulpBeat"`.
     - Recompute `nextLiquid = computeProteinLiquidStage(subPhaseElapsed, active.g01DrinkDurationSec)`. If `nextLiquid < liquidStage`, set `liquidStage = nextLiquid` and emit `"ProteinLiquidDrained"`.
     - When `subPhaseElapsed + BEAT_EPS >= active.g01DrinkDurationSec` (`5.0s`): set `liquidStage = 0`, transition to `"TossAndFlex"` (`subPhaseElapsed = 0`, `tossReleased = false`), emit `"ProteinDrinkCompleted"`.
   - `SpitTake` -> after `g01SpitTakeSec` (`0.65s`) -> `"Resolved_Interrupted"` (`resolved = true`, `grantInterruptDownReward = true`, `downDurationSec = active.g01InterruptDownSec` (`5.0s`), `grantProteinRageBuff = false`, emits `"ProteinInterruptKnockdown"`).
   - `TossAndFlex`:
     - When `tossReleased == false` and `subPhaseElapsed + BEAT_EPS >= PROTEIN_THROW_RELEASE_SEC` (`31/30`), set `tossReleased = true` and emit `"ProteinBottleTossed"`.
     - When `subPhaseElapsed + BEAT_EPS >= active.g01TossFlexSec` (`1.65s`): ensure `tossReleased = true` (emitting `"ProteinBottleTossed"` if skipped by huge `dt`), transition to `"Resolved_Enraged"` (`resolved = true`, `grantInterruptDownReward = false`, `downDurationSec = 0`, `grantProteinRageBuff = true`, `rageDurationSec = active.g01RageDurationSec` (`8.0s`), `rageExhaustedSec = active.g01RageExhaustedSec` (`2.0s`), emits `"ProteinRageGranted"`).
7. **Drinking Interrupt (`applyProteinDamage`)**:
   - Valid ONLY while `subPhase == "Drinking"` and `resolved == false` (hits during `Spotted`, `RunningToShaker`, `SpitTake`, `TossAndFlex`, or terminal states return `(copy, false, 0)` — bosses still take normal HP damage during chase/rage/boast, only the chug interrupt bar fills during `Drinking`!).
   - Non-positive / NaN / Inf `validDamage` is a no-op `(copy, false, 0)`.
   - `applied = validDamage`; `damageDealt = math.min(interruptThreshold, damageDealt + applied)`.
   - If `damageDealt >= interruptThreshold`: transition to `"SpitTake"`, `subPhaseElapsed = 0`, return `(nextState, true, applied)`. Calling again during `SpitTake` is a no-op (`false, 0`).
   - **Cancellation & Priority**:
     - `onProteinBossTailBroken(state)`: if `resolved == false` (including `SpitTake` and `TossAndFlex`), transitions to `"Cancelled_TailBroken"`, `resolved = true`, `grantInterruptDownReward = false`, `grantProteinRageBuff = false`, `downDurationSec = 0`, returns `(nextState, true)`.
     - `cancelProtein(state)`: if `resolved == false`, transitions to `"Cancelled_Aborted"`, `resolved = true`, `grantInterruptDownReward = false`, `grantProteinRageBuff = false`, `downDurationSec = 0`.
8. **Post-Drink Buff & Enrage Overlap Guard (`ProteinBuffState` & `resolveProteinCombatModifiers`)**:
   - `createProteinBuffState(config)` -> `{ phase = "Rage", remainingSec = active.g01RageDurationSec, exhaustedSec = active.g01RageExhaustedSec, damageMult = active.g01RageDamageMult, speedMult = active.g01RageSpeedMult }`.
   - `stepProteinBuff(buff, dt)`:
     - Handles arbitrary `dt` cleanly (e.g. a large `dt` crossing both `Rage` and `Exhausted` emits `"ProteinExhaustedStarted"` then `"ProteinBuffEnded"` in order!).
     - Non-positive / NaN `dt` is a no-op.
   - `resolveProteinCombatModifiers(baseEnrageSpeedMult, baseEnrageDamageMult, isEnraged, buff, config)`:
     - `enrageSpd = if isEnraged == true and isFinite(baseEnrageSpeedMult) and baseEnrageSpeedMult > 0 then baseEnrageSpeedMult else 1.0`
     - `enrageDmg = if isEnraged == true and isFinite(baseEnrageDamageMult) and baseEnrageDamageMult > 0 then baseEnrageDamageMult else 1.0`
     - `isRage = buff ~= nil and buff.phase == "Rage" and buff.remainingSec > 0`
     - `isExhausted = buff ~= nil and buff.phase == "Exhausted" and buff.remainingSec > 0`
     - `rageSpd = if isRage then buff.speedMult else 1.0`
     - `rageDmg = if isRage then buff.damageMult else 1.0`
     - `rawSpeed = enrageSpd * rageSpd`
     - `cappedSpeed = if isRage then math.min(active.g01MaxCombinedSpeedMult, rawSpeed) else enrageSpd` *(guarantees telegraphs never compress beyond `1 / 1.45` even when overlapping Enrage!)*
     - Return `{ damageMult = enrageDmg * rageDmg, speedMult = cappedSpeed, isRageActive = isRage, isExhausted = isExhausted }`.
9. **`BossClipTimingConfig.luau`**:
   - Add in alphabetical order inside `CLIPS`:
     - `Boss_Gym_Comedy_ProteinDrink = entry(1.800, true, nil, nil),`
10. **`ConstDataSheet.xlsx` & `DungeonTableLoader.luau`**:
    - Append these 8 rows to `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` (then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`):

| Key | Value | Type | Desc |
|---|---:|---|---|
| `BossG01TargetClearSec` | `55` | `number` | G01 reference clear seconds for on-tier party DPS baseline |
| `BossG01InterruptDpsSec` | `3` | `number` | G01 reference party DPS seconds required during drinking to interrupt |
| `BossG01DrinkDurationSec` | `5` | `number` | G01 active drinking window duration in seconds after reaching shaker |
| `BossG01InterruptDownSec` | `5` | `number` | G01 boss knockdown GroggyExpose duration after spit-take interrupt |
| `BossG01RageDurationSec` | `8` | `number` | G01 protein rage buff duration in seconds after completing drink |
| `BossG01RageDamageMult` | `1.4` | `number` | G01 boss attack damage multiplier during protein rage (+40%) |
| `BossG01RageSpeedMult` | `1.3` | `number` | G01 boss attack speed multiplier during protein rage (+30%) |
| `BossG01RageExhaustedSec` | `2` | `number` | G01 post-rage exhaustion duration in seconds |

    - Wire all 8 defaults into `DungeonTableLoader.luau` (`DEFAULT_CONSTS` + `BossGymComedyRules.resolveConfig({...})`).

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossGymComedyRules.spec.luau` verifies: B13/B15 pool `{ "G02", "G03", "G01" }`, deterministic `candidateRoll` & nil-default ordering across 3 patterns, shaker scale (`B13=1.29`, `B15=0.92`) / `restOffsetY = 2.20` / per-rig grip spec (`B13 default`, `B15 override`), shaker placement solver (wall clearance, doorways, B13 braziers, all-blocked `nil`), frozen DPS interrupt threshold (solo vs 4P `3.2x` scaling once, never re-scaled on mid-fight party change, floor `100`), `Spotted` (`1.0s`) -> `RunningToShaker` -> `Drinking` (`5.0s`, liquid stages `4->3->2->1->0`, gulp beats at `0.65s` and `1.10s`, damage during `RunningToShaker` does NOT fill interrupt bar) -> `SpitTake` (`0.65s`) -> `Resolved_Interrupted` (`5.0s`) vs `TossAndFlex` (`1.65s`, single bottle toss at `31/30s`) -> `Resolved_Enraged` (`8.0s` rage / `2.0s` exhausted), `ProteinBuffState` transitions + `resolveProteinCombatModifiers` enrage-overlap speed cap (`1.45x`), Tail-break cancellation during `Drinking`/`SpitTake`/`TossAndFlex`, NaN/Inf/negative sanitization, `BossClipTimingConfig` `Boss_Gym_Comedy_ProteinDrink` entry (`1.800s`, looped), and `DungeonTableLoader` `BossG01*` const loading.
- [x] `tests/sim/BossGymComedy.spec.luau` deterministically simulates: G01 full chug completion -> bottle toss -> 8s ProteinRage (+enrage overlap speed cap) -> 2s Exhausted, G01 mid-chug DPS interrupt -> SpitTake -> 5s knockdown (verifying frozen threshold even if party shrinks mid-drink), full 3-comedy encounter cycling `G02 -> 40s cooldown -> G03 -> 40s cooldown -> G01 -> pool exhausted`, and Tail-break priority during `SpitTake` and `TossAndFlex`.
- [x] `tests/unit/BossGymComedyDomain.spec.luau` passes cleanly with only the 3 G03 `candidateRoll` lines updated from `0.75` to `0.50`.
- [x] Zero Roblox engine globals inside `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` ran cleanly after editing `ConstDataSheet.xlsx`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-284.md (Delivery Record) and docs/tasks/TASK-285.md, and implement strictly within TASK-285's Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (especially DungeonRuntimeDomain, DungeonRuntimeAdapter, BossCombatFSM, BossPoseRules, client UI/VFX, Boss.model.json, or any lobby/Pen files). In tests/unit/BossGymComedyDomain.spec.luau, ONLY update the 3 G03 `ctx.candidateRoll = 0.75` lines to `0.50`.
Edit ConstDataSheet.xlsx (never hand-edit ConstDataSheet.txt) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossGymComedy -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-285.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
