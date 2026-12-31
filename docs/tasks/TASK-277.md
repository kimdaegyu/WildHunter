# TASK-277: G02 Ego Mirror Pure Scheduler, State Machine, ConstDataSheet & Deterministic Tests

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(pure-Luau scheduler & G02 state machine rules, `BossClipTimingConfig` timing mirror, `ConstDataSheet.xlsx` sync via `DungeonTableLoader`, and deterministic Lune unit/simulation tests)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (PASS 1291/1291 tests; filtered BossGymComedy 21/21)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Implement the 100% pure-Luau boss gym-comedy scheduler and **G02: Ego Mirror** state machine (`BossGymComedyRules.luau`) incorporating `TASK-276`'s measured Studio geometry & flex timings, expose G02 tuning constants through `ConstDataSheet.xlsx` / `DungeonTableLoader.luau` and `BossClipTimingConfig.luau`, and verify all trigger boundaries, B13/B15 gimmick conflict rules, and race conditions via deterministic Lune unit & simulation tests.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` *(NEW — 100% pure Luau, zero Roblox engine globals)*
- `src/ReplicatedStorage/Shared/Config/BossClipTimingConfig.luau` *(add measured `Boss_Gym_Intro_Flex` entry from `TASK-276` Delivery Record)*
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` *(append 10 `BossComedy*` / `BossG02*` tuning rows, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` to regenerate `ConstDataSheet.txt` — NEVER hand-edit `.txt`)*
- `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau` *(read the new `BossComedy*` / `BossG02*` consts with fallback defaults onto `LoadedDungeonData.bossComedyConfig`)*
- `tests/unit/BossGymComedyRules.spec.luau` *(NEW — exhaustive deterministic unit tests for scheduler, placement solver, G02 FSM, Tail 3x multiplier, race guards, clip timing, and const loading)*
- `tests/sim/BossGymComedy.spec.luau` *(NEW — deterministic B13/B15 encounter timeline simulations: 15s high-DPS farm, 60s target-gear fight, 120s low-DPS fight, Tail-break vs Mirror-shatter mutual exclusion, and B15 `P035` preservation)*

### Out of Scope (Do NOT touch)
- `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `BossPoseRules.luau` (`TASK-278`, owned by Antigravity `Gemini Neon`)
- Client HUD, localization (`WildHunter.csv`), VFX, SFX (`SoundDataSheet.xlsx`), `BossTelegraphController.luau`, `BossCombatOverlay.luau`, `DungeonHudController.client.luau` (`TASK-279`, owned by Cursor `Grok 4.7 High`)
- Any lobby / Pen / CompanionGradeVisual / Environment files currently modified in the working tree (`LobbyWhiteboxAdapter.luau`, `BossVisual.luau`, `PenWorkoutDriver.luau`, `CompanionGradeVisualRules.luau`, `EnvironmentRules.luau`, etc.)
- `Roblox Studio` prefabs (`TASK-276` is already DONE) or `default.project.json`

## 3. Reference
- Measured Studio constants & animation timings: `docs/tasks/TASK-276.md` (`## Delivery Record`)
- Design rules: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 2 `전투 시간과 발동 규칙`, Section 3 `G02 · Ego Mirror`)
- Existing signature schedule to preserve: `src/ReplicatedStorage/Shared/Rules/BossSignatureBudgetRules.luau` (B13 `113` = `P022@0.75`, `P031@0.40`; B15 `115` = `P044_Hyper@0.70`, `P035@0.30`)

## 4. Specification & Data Contracts

### A. Measured Constants from `TASK-276` Delivery Record
- `Boss_Gym_Intro_Flex` (`rbxassetid://114998436495204`):
  - `lengthSec = 1.967` (nominal `59 / 30 = 1.9666666984558105`, `looped = true`)
  - `poseBeatSec = { 0.0, 1.2 }`
  - `vfxDelaySec = 0.20` -> delayed sparkle/heart VFX beats fire at `0.20s` and `1.40s` per cycle (at 1x speed)
- Placement geometry on `R = 75` arenas:
  - `MIRROR_DIST_RATIO = 0.72` (`54` studs at `R = 75`)
  - `standOffsetStuds = math.clamp(math.round(11 * bossScale + 3), 8, 24)` -> B13 (`1.30`) = `17`, B15 (`0.85`) = `12`
  - `mirrorScale = math.max(1.4, math.round(15 * bossScale) / 10)` -> B13 (`1.30`) = `2.0`, B15 (`0.85`) = `1.4`

### B. `BossGymComedyRules.luau` Exported Types & API
Use dual-import pattern if importing any sibling pure module (`if script then require(...) else loadModule("./...")`). Zero Roblox engine globals.

```luau
export type ComedyPatternId = "G02"

export type ComedyConfig = {
	minElapsedSec: number,          -- default 12
	hpGateRatio: number,            -- default 0.65
	fallbackElapsedSec: number,     -- default 35
	minHpRatio: number,             -- default 0.15 (<= 0.15 always suppresses new trigger)
	cooldownSec: number,            -- default 40 (measured from previous comedy end)
	maxPerEncounter: number,        -- default 3
	g02MirrorHpRatio: number,       -- default 0.04 (fraction of scaled boss maxHp; floor 100)
	g02SpottedSec: number,          -- default 0.75
	g02RunTimeoutSec: number,       -- default 3.0
	g02FlexDurationSec: number,     -- default 7.5
	g02ShockFreezeSec: number,      -- default 0.55
	g02ShatterDownSec: number,      -- default 5.5
	g02TailBreakMult: number,       -- default 3.0 (Tail partBreakDamage ONLY; never HP damage)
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
	b15ClimaxConsumed: boolean?, -- for monsterId == 115, true once P035 has been triggered/consumed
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
	forbiddenCircles: { ForbiddenCircle }?, -- B13 braziers, active hazards, pillars
	baseAngleRad: number?,
}

export type MirrorPlacement = {
	mirrorX: number,
	mirrorZ: number,
	mirrorFaceX: number, -- unit vector pointing inward toward arena center
	mirrorFaceZ: number,
	mirrorScale: number,
	standX: number,      -- mirrorPos + mirrorFace * standOffsetStuds
	standZ: number,
	bossFaceX: number,   -- unit vector facing the mirror (-mirrorFaceX)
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

export type G02StepEvent =
	"RunStarted"
	| "FlexStarted"
	| "FlexSparkleBeat"
	| "MirrorShatterKnockdown"
	| "MirrorExpired"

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

-- Constants
BossGymComedyRules.MIRROR_DIST_RATIO = 0.72
BossGymComedyRules.FLEX_CLIP_NAME = "Boss_Gym_Intro_Flex"
BossGymComedyRules.FLEX_CLIP_LENGTH_SEC = 59 / 30
BossGymComedyRules.FLEX_POSE_BEATS_SEC = { 0.0, 1.2 }
BossGymComedyRules.FLEX_VFX_DELAY_SEC = 0.20
BossGymComedyRules.MIRROR_ARRIVAL_TOLERANCE_STUDS = 2.5
BossGymComedyRules.MIN_MIRROR_HP = 100
BossGymComedyRules.B15_CLIMAX_HP_THRESHOLD = 0.30

-- Pure API (never mutates caller inputs; returns fresh copies)
function BossGymComedyRules.getDefaultConfig(): ComedyConfig
function BossGymComedyRules.resolveConfig(overrides: { [string]: any }?): ComedyConfig
function BossGymComedyRules.getCandidatePool(monsterId: number): { ComedyPatternId }
function BossGymComedyRules.createSchedulerState(monsterId: number): SchedulerState
function BossGymComedyRules.resetScheduler(monsterId: number): SchedulerState
function BossGymComedyRules.canSelectComedy(scheduler: SchedulerState, ctx: ComedySelectContext, config: ComedyConfig?): boolean
function BossGymComedyRules.trySelectComedy(scheduler: SchedulerState, ctx: ComedySelectContext, config: ComedyConfig?): ComedyPatternId?
function BossGymComedyRules.markComedyStarted(scheduler: SchedulerState, patternId: ComedyPatternId): SchedulerState
function BossGymComedyRules.markComedyEnded(scheduler: SchedulerState, now: number): SchedulerState
function BossGymComedyRules.computeStandOffset(bossScale: number?): number
function BossGymComedyRules.computeMirrorScale(bossScale: number?): number
function BossGymComedyRules.computeMirrorMaxHp(scaledBossMaxHp: number, config: ComedyConfig?): number
function BossGymComedyRules.resolveMirrorPlacement(ctx: MirrorPlacementContext): MirrorPlacement?
function BossGymComedyRules.createMirrorState(
	instanceId: number,
	placement: MirrorPlacement,
	mirrorMaxHp: number,
	tailBroken: boolean,
	startedAt: number,
	config: ComedyConfig?
): MirrorState
function BossGymComedyRules.stepMirror(
	state: MirrorState,
	dt: number,
	bossX: number,
	bossZ: number,
	config: ComedyConfig?
): (MirrorState, { G02StepEvent })
function BossGymComedyRules.damageMirror(state: MirrorState, damage: number): (MirrorState, boolean)
function BossGymComedyRules.onBossTailBroken(state: MirrorState): (MirrorState, boolean)
function BossGymComedyRules.cancelMirror(state: MirrorState): MirrorState
function BossGymComedyRules.getTailBreakMultiplier(state: MirrorState?, tailBroken: boolean, config: ComedyConfig?): number
function BossGymComedyRules.isTerminal(state: MirrorState?): boolean
```

### C. Rules & Edge Cases
1. **Pilot Candidate Pool**: `monsterId == 113` (B13 Polar Bear) and `monsterId == 115` (B15 Cute Pomeranian) return `{ "G02" }`. Any other `monsterId` (or NaN/Inf) returns `{}`.
2. **Scheduler Gates (`canSelectComedy` / `trySelectComedy`)**:
   - Returns `false` / `nil` if ANY of:
     - Candidate pool has no unused pattern (`usedPatterns[id] ~= true`), OR `usedCount >= config.maxPerEncounter`.
     - `ctx.bossPhase ~= "Idle"`, OR `ctx.introFrozen == true`, OR `ctx.hasActiveComedy == true`, OR `ctx.hasReadySignatureSlot == true`.
     - `scheduler.monsterId == 115` and `ctx.hpRatio <= 0.30` and `ctx.b15ClimaxConsumed ~= true` (preserves B15's `P035` climax attack).
     - `ctx.hpRatio <= config.minHpRatio` (`<= 0.15`) or non-finite/negative.
     - `ctx.elapsedSec < config.minElapsedSec` (`< 12`), OR (`ctx.hpRatio > config.hpGateRatio` (`> 0.65`) AND `ctx.elapsedSec < config.fallbackElapsedSec` (`< 35`)).
     - `scheduler.lastEndedAt ~= nil` and `(ctx.now - scheduler.lastEndedAt) < config.cooldownSec` (`< 40`).
   - **Zero Queueing**: Never stores a pending trigger while boss is non-Idle.
   - `markComedyStarted` increments `usedCount` and marks `usedPatterns[patternId] = true` (even if cancelled mid-way, the same pattern does not repeat in the same encounter).
3. **Placement Solver (`resolveMirrorPlacement`)**:
   - Probes 16 evenly spaced angles (`angle = baseAngleRad + i * (2*pi/16)`, `i = 0..15`) at `mirrorDist = arenaRadius * 0.72`.
   - Rejects any candidate if:
     - `arenaRadius - mirrorDist < 12` (arena too tiny for wall clearance), OR
     - distance from `(mirrorX, mirrorZ)` or `(standX, standZ)` to any doorway is `< (doorway.widthStuds or 16) * 0.5 + 8`, OR
     - distance from `(mirrorX, mirrorZ)` or `(standX, standZ)` to any forbidden circle (B13 braziers, active hazards, pillars) is `< math.max(0, circle.radius) + 10`, OR
     - `(standX, standZ)` is not strictly inside `arenaRadius - 8` from center.
   - Among valid candidates, prefer those whose `dist(boss, stand)` is within `[14, 58]` studs (picking the one closest to `32` studs; tie-break deterministically by lowest angle index). If no valid candidate is within `[14, 58]`, pick the valid candidate with maximum minimum-clearance from obstacles. If **zero** candidates are valid, return `nil`.
4. **Mirror Durability (`computeMirrorMaxHp`)**:
   - `math.max(MIN_MIRROR_HP, math.floor(scaledBossMaxHp * config.g02MirrorHpRatio + 0.5))`.
   - Because `scaledBossMaxHp` already incorporates party HP scaling (`DungeonSessionRules`), NEVER apply a second party multiplier.
5. **G02 State Machine Transitions**:
   - `Spotted` -> after `g02SpottedSec` (`0.75s`) -> `RunningToMirror` (emits `"RunStarted"`).
   - `RunningToMirror` -> if `dist(boss, stand) <= 2.5` OR `subPhaseElapsed >= g02RunTimeoutSec` (`3.0s`) -> `Flexing` (emits `"FlexStarted"`, resets `flexCycleElapsed = 0`, `nextBeatIndex = 1`).
   - `Flexing`:
     - Advances `flexCycleElapsed` in steps so `FlexSparkleBeat` fires once at `0.20s` and once at `1.40s` per `1.9667s` cycle (wraps cleanly across multi-cycle `dt` without skipping or duplicating beats).
     - When `subPhaseElapsed >= g02FlexDurationSec` (`7.5s`) -> `Resolved_Expired` (`resolved = true`, `grantMirrorDownReward = false`, emits `"MirrorExpired"`).
   - `damageMirror(state, damage)`:
     - Valid while `subPhase` is `"Spotted"`, `"RunningToMirror"`, or `"Flexing"` (players can smash the mirror immediately upon spotting it).
     - Non-positive / NaN / Inf `damage` is a no-op (`shatteredNow = false`).
     - When `mirrorHp` reaches `0`: clamps `mirrorHp = 0`, transitions to `"ShockFreeze"`, `subPhaseElapsed = 0`, returns `shatteredNow = true`. Calling `damageMirror` again while in `"ShockFreeze"` or terminal state is a no-op (`shatteredNow = false`).
   - `ShockFreeze` -> after `g02ShockFreezeSec` (`0.55s`) -> `Resolved_MirrorShattered` (`resolved = true`, `grantMirrorDownReward = true`, `downDurationSec = config.g02ShatterDownSec`, emits `"MirrorShatterKnockdown"`).
   - `onBossTailBroken(state)`:
     - If `state.resolved == false` (including `Spotted`, `RunningToMirror`, `Flexing`, and `ShockFreeze`): transitions to `"Cancelled_TailBroken"`, `resolved = true`, `grantMirrorDownReward = false`, `showTailHint = false`, returns `(nextState, true)`.
     - Guarantees Tail break reward ALWAYS takes priority and mirror knockdown is NEVER double-granted.
   - `getTailBreakMultiplier(state, tailBroken, config)`:
     - Returns `config.g02TailBreakMult` (`3.0`) **ONLY** when `state ~= nil and state.subPhase == "Flexing" and tailBroken ~= true and state.tailAlreadyBrokenAtStart ~= true`.
     - Returns `1.0` in all other phases (`Spotted`, `RunningToMirror`, `ShockFreeze`, terminal) or when Tail is already broken.
6. **`BossClipTimingConfig.luau`**:
   - Add `Boss_Gym_Intro_Flex = entry(1.967, true, nil, nil)` in alphabetical order inside `CLIPS`.
7. **`ConstDataSheet.xlsx` & `DungeonTableLoader.luau`**:
   - Append these 10 rows to `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` (then run `scripts/sync-content.ps1 -TablesOnly`):

| Key | Value | Type | Desc |
|---|---:|---|---|
| `BossComedyMinElapsedSec` | `12` | `number` | Minimum boss encounter seconds before comedy pattern check |
| `BossComedyHpGateRatio` | `0.65` | `number` | Boss HP ratio threshold for first comedy pattern check |
| `BossComedyFallbackElapsedSec` | `35` | `number` | Fallback encounter seconds to allow comedy pattern above HP gate |
| `BossComedyMinHpRatio` | `0.15` | `number` | Boss HP ratio at or below which new comedy triggers are suppressed |
| `BossComedyCooldownSec` | `40` | `number` | Minimum seconds after a comedy ends before another can trigger |
| `BossComedyMaxPerEncounter` | `3` | `number` | Maximum comedy pattern triggers per boss encounter |
| `BossG02MirrorHpRatio` | `0.04` | `number` | G02 Ego Mirror HP as fraction of scaled boss max HP |
| `BossG02FlexDurationSec` | `7.5` | `number` | G02 Ego Mirror flexing window duration in seconds |
| `BossG02ShatterDownSec` | `5.5` | `number` | G02 boss knockdown GroggyExpose duration after mirror shatter |
| `BossG02TailBreakMult` | `3` | `number` | G02 Tail-only part-break accumulation multiplier during flexing |

   - In `DungeonTableLoader.luau`, add `bossComedyConfig: BossGymComedyRules.ComedyConfig?` to `LoadedDungeonData`, add the 10 defaults to `DEFAULT_CONSTS`, and populate `bossComedyConfig` via `BossGymComedyRules.resolveConfig(...)` when loading dungeon tables.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossGymComedyRules.spec.luau` covers: scheduler boundaries (`12s`, `0.65`, `35s`, `0.15`, `40s`, max 3, single-use per pattern, non-pilot bosses), signature & B15 `P035` priority guards, placement solver (B13/B15 scales, doorways, braziers/hazards, fully blocked fallback `nil`), G02 FSM happy paths (`Expired` & `MirrorShattered`), `FlexSparkleBeat` timings (`0.20s`/`1.40s` across cycles), Tail 3x multiplier gating (pre-broken tail vs intact tail), same-tick Tail-break vs Mirror-shatter mutual exclusion, NaN/Inf/negative input sanitization, `BossClipTimingConfig.get("Boss_Gym_Intro_Flex")`, and `DungeonTableLoader` const parsing.
- [x] `tests/sim/BossGymComedy.spec.luau` deterministically simulates 15s high-DPS farm, 60s target-gear B13 & B15 fights, 120s low-DPS fight, and Tail-vs-Mirror race.
- [x] Zero Roblox engine globals inside `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` ran cleanly after editing `ConstDataSheet.xlsx`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests). PASS 1291/1291.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-276.md (Delivery Record) and docs/tasks/TASK-277.md, and implement strictly within TASK-277's Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (especially DungeonRuntimeDomain, DungeonRuntimeAdapter, client UI/VFX, or any lobby/Pen files).
Edit ConstDataSheet.xlsx (never hand-edit ConstDataSheet.txt) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossGymComedy -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-277.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
