# TASK-171: Phase 3A — Pure Luau Aggro (`BossAggroRules`), `Approach` / Candidate Pre-Validation, & Phase 3 Patterns (`P002`/`P015`/`P036`/`P047`)

- **Owner**: Cursor (`Grok 4.7 High`) / Antigravity (Spec & Review)
- **Recommended Model**: Cursor **`Grok 4.7 High`** *(100% pure-Luau rules, exact formulas & type contracts, and deterministic Lune unit/sim tests)*
- **Fallback Escalation**: Escalate to **Antigravity (`Gemini Neon`)** directly if `Grok 4.7 High` fails verification after 1 retry.
- **Depends On**: `TASK-169`, `TASK-170` (`DONE`)
- **Status**: DONE (945/945 tests, verify exit 0)
- **Pillar**: BossAction

## 1. Goal
Build the 100% pure-Luau foundation for **Phase 3** of [BOSS_PATTERN_AND_AGGRO_DESIGN.md](../BOSS_PATTERN_AND_AGGRO_DESIGN.md) (`Approach` chase + 2–4P Aggro + B2F Fox `102` & B3F Wolf `103` patterns):
1. Create `BossAggroRules.luau` implementing `MainTarget` vs `PatternTarget` separation, weapon/part/action threat math, `12s` half-life decay, `3.0s` lock + `1.20x`/`1.35x` hysteresis, anti-kiting (`48+` studs / `4.0s` zero-damage → `2.5x` decay, excluding forced refuge/invuln), `Farthest` anti-repeat grace, Solo `N=1` fallback, and `LockAtSec` target-loss resolution.
2. Upgrade `BossCombatFSM.luau` with `"Approach"` phase (entry `> 22`, exit `<= 18` or `<= 40` with ready mid-range pattern, `3.0s` timeout event, `"Vulnerable"` damage state) and strict candidate pre-validation in `choosePattern` (zero out-of-range fallback & anti-repeat big pattern when `strictRange = true`).
3. Extend `BossMultiStageRules.luau` with Phase 3 patterns (`P002`, `P015`, `P036`, `P047` + HP-threshold helper) and `VfxContractRules.luau` with `bossPatternPhase3VfxManifest()` (3 entries).
4. Add complete Lune unit tests and `tests/sim/BossAggroSim.spec.luau` covering every requirement in design §6.1 #4.

## 2. Scope & Files
### Create / Modify
- **Create** `src/ReplicatedStorage/Shared/Rules/BossAggroRules.luau`
- **Modify** `src/ReplicatedStorage/Shared/Rules/BossCombatFSM.luau`
- **Modify** `src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau`
- **Modify** `src/ReplicatedStorage/Shared/Rules/VfxContractRules.luau`
- **Create** `tests/unit/BossAggroRules.spec.luau`
- **Create** `tests/sim/BossAggroSim.spec.luau`
- **Modify** `tests/unit/BossCombatFSM.spec.luau`
- **Modify** `tests/unit/BossMultiStageRules.spec.luau`
- **Modify** `tests/unit/VfxContractRules.spec.luau`
- **Modify** `tests/sim/BossArenaGeometry.spec.luau`

### Out of Scope (Do NOT touch)
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` or any Server/Client Adapters (`DungeonRuntimeAdapter.luau`, `CombatRuntimeAdapter.luau`, `BossTelegraphController.luau`, `DungeonHudController.client.luau`, `VfxManager.luau`) — handled in `TASK-172` (Phase 3B, Antigravity `Gemini Neon`).
- Any Excel/CSV tables (`BossPatternDataSheet.xlsx`, `SoundDataSheet.xlsx`, `WildHunter.csv`) or `DungeonTableLoader.luau` — handled in `TASK-172`.
- `VfxContractRules.defaultZone1VfxManifest()` (MUST stay 28 entries) and `bossPatternPhase2VfxManifest()` (MUST stay 6 entries).
- `docs/HANDOFF.md` or any Studio prefabs/scenes.

## 3. Specification & Data Contracts

> **Critical Sibling Dual-Import Rule**: Every `require` of a sibling pure module in `Shared/Rules/` MUST use:
> ```luau
> local loadModule = require :: any
> local Sibling = if script then require((script.Parent :: any).Sibling) else loadModule("./Sibling")
> ```
> Zero Roblox engine globals (`game`, `workspace`, `RunService`, `Players`, `os.time()`, `math.random()`, `task.wait()`). Always `--!strict` and immutable state returns (never mutate caller inputs).

---

### 3.1 `BossAggroRules.luau` (100% Pure Luau)

Exported constants:
```luau
BossAggroRules.THREAT_HALF_LIFE_SEC = 12.0
BossAggroRules.THREAT_DECAY_LAMBDA = math.log(2) / 12.0
BossAggroRules.MIN_LOCK_SEC = 3.0
BossAggroRules.CLOSE_CHALLENGER_DIST = 30.0
BossAggroRules.CURRENT_MELEE_DIST = 22.0
BossAggroRules.CLOSE_SWITCH_MULT = 1.20
BossAggroRules.FAR_VS_MELEE_SWITCH_MULT = 1.35
BossAggroRules.ANTI_KITE_DIST = 48.0
BossAggroRules.ANTI_KITE_DURATION_SEC = 4.0
BossAggroRules.ANTI_KITE_DECAY_MULT = 2.5
BossAggroRules.STUN_OR_BREAK_TOP_THREAT_RATIO = 0.15
BossAggroRules.GUARD_BLOCK_THREAT_BONUS = 0.12
BossAggroRules.PERFECT_GUARD_THREAT_BONUS = 0.25
BossAggroRules.PROXIMITY_PRESENCE_RATE = 0
BossAggroRules.WEAPON_THREAT_MULT = {
	Hammer = 1.20,
	Greatsword = 1.15,
	DualBlades = 1.00,
	Staff = 0.85,
}
BossAggroRules.PART_THREAT_MULT = {
	Body = 1.00,
	Default = 1.00,
	Tail = 0.90,
}
```

Exported types:
```luau
export type PatternTargetRule = "MainAggro" | "Farthest" | "RandomSubTarget" | "AllInArena"
export type TargetLossOutcome = "CancelAndRecast" | "HoldLockedPosition"

export type AggroState = {
	threatByUserId: { [number]: number },
	mainTargetUserId: number?,
	mainTargetLockedUntil: number,
	noDamageSecByUserId: { [number]: number },
	lastFarthestTargetUserId: number?,
}

export type AggroCandidate = {
	userId: number,
	distance: number,
	alive: boolean?,
	inArena: boolean?,
}

export type ThreatHitInput = {
	userId: number,
	appliedDamage: number,
	weaponType: string?,
	partId: string?,
	isMaxChargeOrSpecial: boolean?,
	triggeredStunOrBreak: boolean?,
	grantHitRewards: boolean?,
}
```

Required exported functions:
1. **`BossAggroRules.createInitial(): AggroState`**
   - Returns `{ threatByUserId = {}, mainTargetUserId = nil, mainTargetLockedUntil = 0, noDamageSecByUserId = {}, lastFarthestTargetUserId = nil }`.
2. **`BossAggroRules.recordHitThreat(state: AggroState, input: ThreatHitInput): AggroState`**
   - Always returns a fresh copy (never mutates `state`).
   - If `input.grantHitRewards == false` or `input.userId` is not finite: return copy unchanged (blocks threat on `Invulnerable` / `Reflect`).
   - Sanitize `dmg = nonNegativeFinite(input.appliedDamage)`.
   - `mWeapon = WEAPON_THREAT_MULT[input.weaponType or ""] or 1.00`
   - `mPart = PART_THREAT_MULT[input.partId or ""] or 1.00`
   - `mAction = if input.isMaxChargeOrSpecial == true then 1.25 else 1.00`
   - `delta = dmg * mWeapon * mPart * mAction`
   - Compute `topThreat` = max threat across all existing entries in `nextState.threatByUserId` (and `nextState.threatByUserId[uid] + delta`).
   - Apply `nextState.threatByUserId[uid] = (nextState.threatByUserId[uid] or 0) + delta`.
   - If `input.triggeredStunOrBreak == true` and `topThreat > 0`: add `topThreat * 0.15` **once** per hit call (never double-counted if stun and tail break happen on the same hit).
   - If `dmg > 0`: reset `nextState.noDamageSecByUserId[uid] = 0`.
3. **`BossAggroRules.stepDecay(state: AggroState, dt: number, candidates: { AggroCandidate }?, excludeAntiKite: boolean?): AggroState`**
   - If `dt` is non-finite or `<= 0`, return copy unchanged.
   - Map `candidates` by `userId` (`alive ~= false and inArena ~= false`).
   - Anti-kiting tracking (for current `mainTargetUserId` if present and eligible):
     - If `excludeAntiKite == true` *(forced refuge / prison / boss `Invulnerable`)*: keep `noDamageSecByUserId[mainId]` unchanged (neither increment nor reset).
     - Else if `mainCandidate.distance >= 48.0`: `noDamageSecByUserId[mainId] = (prev or 0) + dt`.
     - Else: `noDamageSecByUserId[mainId] = 0`.
   - For every `userId, threat` in `nextState.threatByUserId`:
     - `isAntiKite = (userId == nextState.mainTargetUserId) and (excludeAntiKite ~= true) and (mainCandidate ~= nil and mainCandidate.distance >= 48.0) and ((nextState.noDamageSecByUserId[userId] or 0) >= 4.0)`
     - `mult = if isAntiKite then 2.5 else 1.0`
     - `decayed = threat * math.exp(-THREAT_DECAY_LAMBDA * dt * mult)`
     - Clamp tiny dust `< 1e-6` to `0`.
4. **`BossAggroRules.removeParticipant(state: AggroState, userId: number): AggroState`**
   - Removes `userId` from `threatByUserId` and `noDamageSecByUserId`; clears `mainTargetUserId` if equal to `userId` (also resets `mainTargetLockedUntil = 0`); clears `lastFarthestTargetUserId` if equal to `userId`.
5. **`BossAggroRules.resolveMainTarget(state: AggroState, candidates: { AggroCandidate }, now: number, bossIsIdle: boolean): (AggroState, number?, boolean)`**
   - Returns `(nextState, mainTargetUserId, didSwitch)`.
   - Eligible candidates: `alive ~= false and inArena ~= false`, deduplicated by `userId`, finite `distance >= 0`.
   - If `#eligible == 0`: `nextState.mainTargetUserId = nil`, `nextState.mainTargetLockedUntil = 0`, return `(nextState, nil, state.mainTargetUserId ~= nil)`.
   - If current `mainTargetUserId` is `nil` or NOT in `eligible` *(died or left arena — bypasses `3.0s` lock)*:
     - Pick highest threat (`threat > 0`), tiebreak by nearest `distance`, then lowest `userId`. If all threats are `<= 0`, pick nearest `distance`, then lowest `userId`.
     - Set `nextState.mainTargetUserId = picked`, `nextState.mainTargetLockedUntil = now + 3.0`.
     - Return `(nextState, picked, picked ~= state.mainTargetUserId)`.
   - If current `mainTargetUserId` IS in `eligible`:
     - If `not bossIsIdle` or `now < state.mainTargetLockedUntil`: keep current, return `(nextState, currentId, false)`.
     - Evaluate switch hysteresis:
       - `currentThreat = nextState.threatByUserId[currentId] or 0`
       - `currentDist = currentCandidate.distance`
       - For each other eligible candidate `c` with `cThreat > 0`:
         - `threshold = if c.distance <= 30.0 then 1.20 elseif currentDist <= 22.0 then 1.35 else 1.20`
         - Eligible to steal if `(currentThreat <= 0 and cThreat > 0)` OR `(cThreat >= currentThreat * threshold)`.
       - Among stealing challengers, pick highest `cThreat` (tiebreak: nearest `distance`, then lowest `userId`).
       - If a winner exists: set `nextState.mainTargetUserId = winner`, `nextState.mainTargetLockedUntil = now + 3.0`, return `(nextState, winner, true)`.
       - Otherwise (including all-zero tiebreak): keep `currentId`, return `(nextState, currentId, false)`.
6. **`BossAggroRules.selectPatternTarget(state: AggroState, rule: PatternTargetRule, candidates: { AggroCandidate }, rng: () -> number): (AggroState, number?)`**
   - **NEVER mutates `mainTargetUserId` or `mainTargetLockedUntil`**.
   - Filter eligible (`alive ~= false and inArena ~= false`, deduplicated). If `#eligible == 0`, return `(copy, nil)`.
   - If `#eligible == 1` *(Solo `N = 1` fallback)*: return `(copy, eligible[1].userId)`.
   - `"MainAggro"` / `"AllInArena"`: return `mainTargetUserId` if in eligible, else nearest eligible (tiebreak lowest `userId`).
   - `"Farthest"`: sort eligible by `distance` desc (tiebreak lowest `userId`). If `sorted[1].userId == state.lastFarthestTargetUserId` and `#sorted >= 2`, pick `sorted[2].userId` (anti-repeat rest 1 cycle); else pick `sorted[1].userId`. Store `nextState.lastFarthestTargetUserId = picked`.
   - `"RandomSubTarget"`: collect eligible excluding `mainTargetUserId` (sorted by `userId` asc for determinism); if non-empty, pick index `math.clamp(math.floor(rng() * #pool) + 1, 1, #pool)`; else fallback to `mainTargetUserId`.
7. **`BossAggroRules.resolveTargetLossOutcome(locked: boolean): TargetLossOutcome`**
   - Returns `"HoldLockedPosition"` if `locked == true`, else `"CancelAndRecast"`.

---

### 3.2 `BossCombatFSM.luau` — `Approach` Phase & Strict Candidate Pre-Validation
- Constants:
  ```luau
  BossCombatFSM.APPROACH_ENTER_DIST = 22
  BossCombatFSM.APPROACH_EXIT_DIST = 18
  BossCombatFSM.APPROACH_MIDRANGE_EXIT_DIST = 40
  BossCombatFSM.APPROACH_TIMEOUT_SEC = 3.0
  ```
- Expand `BossPhase`: add `"Approach"`.
- `resolveDamageState`: returns `"Vulnerable"` when `state.phase == "Approach"` (unless overridden by `damageStateOverride`).
- Add pure helpers:
  - `BossCombatFSM.shouldEnterApproach(targetDistance: number): boolean` → finite `targetDistance > 22`.
  - `BossCombatFSM.shouldExitApproach(targetDistance: number, hasReadyMidRangePattern: boolean?): boolean` → finite `targetDistance <= (if hasReadyMidRangePattern == true then 40 else 18)`.
  - `BossCombatFSM.startApproach(state: BossState, timeoutSec: number?): BossState` → if `state.phase == "Dead"`, return copy; else set `phase = "Approach"`, `phaseElapsed = 0`, `statusDuration = positiveOr(timeoutSec, 3.0)`, `activePattern = nil`, `facingLocked = false`, `movedDistInPattern = 0`.
  - `BossCombatFSM.stopApproach(state: BossState): BossState` → if `state.phase == "Approach"`, return copy with `phase = "Idle"`, `phaseElapsed = 0`, `statusDuration = 0`.
- In `BossCombatFSM.step(state, dt)`:
  - When `state.phase == "Approach"`: advance `phaseElapsed += elapsed`. If `statusDuration <= 0 or phaseElapsed >= statusDuration`, transition to `"Idle"`, `phaseElapsed = 0`, `statusDuration = 0`, and return events `{ "ApproachTimeout" }`.
- In `BossCombatFSM.choosePattern(patterns, targetDistance, rng, context)`:
  - Add optional fields on `PatternSelectContext`:
    - `strictRange: boolean?`
    - `lastMajorPatternCode: string?`
    - `validateCandidate: ((BossPatternConfig) -> boolean)?`
  - **When `context ~= nil and context.strictRange == true`**:
    - Filter `patterns` strictly by: `distance >= p.minRange and distance <= p.maxRange`, HP ratio (`minHpRatio..maxHpRatio`), `requiredUnbrokenPart`, `requiredBrokenPart`, cooldown ready (`readyAt == nil or now == nil or now >= readyAt`), and `validateCandidate == nil or validateCandidate(p) == true`.
    - Anti-repeat: if `context.lastMajorPatternCode ~= nil` and `#eligible >= 2`, remove rows matching `p.patternCode == context.lastMajorPatternCode` if at least 1 candidate remains.
    - Roll weighted among remaining `eligible`. **NEVER fall back to out-of-range or cooldown-locked patterns — return `nil` when empty** (so caller enters `Approach` or waits!).
  - **When `strictRange ~= true`**: preserve 100% existing fallback behavior so all legacy tests stay untouched.

---

### 3.3 `BossMultiStageRules.luau` — Phase 3 Patterns (`P002`, `P015`, `P036`, `P047`)
- Keep `isPhase2Pattern(patternCode)` unchanged for backward compatibility.
- Add `BossMultiStageRules.isPhase3Pattern(patternCode: string): boolean` (`P002`, `P015`, `P036`, `P047`) and `BossMultiStageRules.isStructuredPattern(patternCode: string): boolean` (`isPhase2Pattern(code) or isPhase3Pattern(code)`).
- Extend `CastPlanContext` with optional fields:
  - `isFirstCast: boolean?`
  - `burstCount: number?`
  - `targetPositions: { { userId: number, x: number, z: number } }?`
  - `p047Threshold: number?` (`70` or `35`)
- Extend `StageBlueprint` with optional fields:
  - `sequenceIndex: number?`
  - `dedupeGroup: string?`
- Extend `CastPlan` with optional fields:
  - `postLandingGroggyStartServerTime: number?`
  - `postLandingGroggyDurationSec: number?`
- Add pure helper:
  ```luau
  function BossMultiStageRules.resolveP047Threshold(
      hpRatio: number,
      triggered70: boolean,
      triggered35: boolean
  ): (number?, boolean, boolean)
  ```
  - If `hpRatio <= 0.35 and not triggered35`: returns `3, true, true` *(simultaneous drop below 70% & 35% queues ONLY the 35% 3-wave trigger once!)*.
  - Elseif `hpRatio <= 0.70 and not triggered70`: returns `1, true, triggered35`.
  - Else: returns `nil, triggered70, triggered35`.
- Build exact Phase 3 patterns in `buildCastPlan`:
  1. **`P002`** *(B2F Fox — Eye-Lock Line Laser/Lunge)*:
     - 1 stage: `Line` (`length = 68`, `width = 12`), `defenseTag = "Unblockable"`, `hitMode = "Instant"`, `originRef = "BossStart"`.
     - `lockAt = start + 0.75 * ts`, `hitStart = lockAt + math.max(0.80, 0.85 * ts)` *(strictly `>= 0.80s` post-lock grace even under Enrage!)*, `hitEnd = hitStart + 0.25 * ts`, `recoveryEnd = hitEnd + 1.35 * ts`.
     - `damage = baseDamage * 1.45`, `impactType = "Knockdown"`, `knockbackDist = 16`, `downDurationSec = 1.2`.
     - Damage states: `HyperArmor / HyperArmor / Vulnerable`.
  2. **`P015`** *(B2F Fox — 2→5 Personal Tracking Circles)*:
     - `bursts = math.clamp(math.floor(ctx.burstCount or (if ctx.isFirstCast == true then 2 else 5)), 2, 5)`.
     - Targets = `ctx.targetPositions` (if non-empty, sorted by `userId` asc), else `{ { userId = 0, x = ctx.originX, z = ctx.originZ } }`.
     - Interval = `0.90s`, lock-to-detonate grace = `1.10s` (never compressed below `0.90s` / `1.10s` under Enrage so players always walk out of `r = 10` cleanly!).
     - For `burst = 1..bursts`, for each target: create `Circle` (`radius = 10`), `originRef = "TargetPos"`, `originX = t.x`, `originZ = t.z`, `defenseTag = "Unblockable"`, `hitMode = "Instant"`, `start = startTime + (burst - 1) * 0.90`, `lockAt = start + 0.20`, `hitStart = lockAt + 1.10`, `hitEnd = hitStart + 0.20`, `dedupeGroup = "P015_Burst_" .. tostring(burst)`, `damage = baseDamage * 1.10`, `impactType = "Knockback"`, `knockbackDist = 10`, `downDurationSec = 0`.
     - Damage states: `castDamageState = "HyperArmor"`, `activeDamageState = "Vulnerable"`, `recoveryDamageState = "Vulnerable"`.
     - `recoveryEnd = lastStage.hitEndServerTime + 1.50 * ts`.
  3. **`P036`** *(B3F Wolf — 3-Stage Memory Sequential `1 -> 2 -> 3`)*:
     - 3 `Circle` stages (`radius = 16`), `originRef = "ArenaCenter"`, `defenseTag = "Unblockable"`, `hitMode = "Instant"`, `sequenceIndex = 1, 2, 3`.
     - Centers placed around `(arenaCenterX or originX, arenaCenterZ or originZ)` at offset distance `22` studs along angles `baseAngle`, `baseAngle + 2*pi/3`, `baseAngle + 4*pi/3` (`baseAngle = math.atan2(dirZ, dirX)`). Distance between any two centers = `22 * sqrt(3) ≈ 38.1 > 32` → **zero overlap** so Stage 1's cleared safe zone is never covered by Stage 2/3!
     - Raw offsets:
       - Stage 1: `start = 0`, `lock = 0.35`, `hitStart = 1.60`, `hitEnd = 1.80`, `Knockback (10)`
       - Stage 2: `start = 0.45`, `lock = 0.80`, `hitStart = 2.95`, `hitEnd = 3.15`, `Knockback (10)`
       - Stage 3: `start = 0.90`, `lock = 1.25`, `hitStart = 4.30`, `hitEnd = 4.50`, `Knockdown (16, 1.2s)`
     - Scale by `ts` and pass through `applyHitStartGaps(stages, 1.30)`.
     - `damage = baseDamage * 1.35`, damage states `HyperArmor / HyperArmor / Vulnerable`, `recoveryEnd = last.hitEndServerTime + 1.50 * ts`.
  4. **`P047`** *(B3F Wolf — HP-Threshold Rolling Jump Waves + Post-Landing Groggy)*:
     - `waves = if ctx.waveCount ~= nil then clamp(floor(ctx.waveCount), 1, 3) elseif ctx.p047Threshold == 35 then 3 else 1`.
     - `maxReach = computeMaxArenaReach(...)`, `ringStartR = 4.0`, `ringSpeed = 32`, `ringThickness = 4.5`, `waveHeight = 4.0`.
     - Wave `i = 1..waves`: raw `hitStart = 1.10 + (i - 1) * 1.55`, `lockAt = hitStart - 0.55 * ts`, enforced `>= 1.50s` wave gap (`applyHitStartGaps(stages, 1.50)`), `defenseTag = "Jump"`, `hitMode = "Swept"`, `spawnsHazardSpec = ExpandingJumpRing` (`persistOnCancel = false`, `dedupeGroup = "P047_Wave_" .. tostring(i)`).
     - Damage states: `castDamageState = "SuperArmorHard"`, `activeDamageState = "SuperArmorHard"`, `recoveryDamageState = "GroggyExpose"`.
     - Post-landing Groggy:
       - `postLandingGroggyStartServerTime = last.stage.hitStartServerTime + 0.85` *(strictly after landing from final wave — `syncJumpLock` safe!)*
       - `postLandingGroggyDurationSec = 3.0` *(fits Greatsword `Charge3` `2.41s`)*
       - `recoveryEndServerTime = postLandingGroggyStartServerTime + 3.0`.

---

### 3.4 `VfxContractRules.luau` — Phase 3 VFX Manifest
- **DO NOT** modify `defaultZone1VfxManifest()` (28 entries) or `bossPatternPhase2VfxManifest()` (6 entries).
- Add **`VfxContractRules.bossPatternPhase3VfxManifest(): { VfxManifestEntry }`** returning 3 entries:
  1. `VFX_Boss_AggroMark` (`"Telegraph"`, `essential = true`, `1.0`, `0.10`)
  2. `VFX_Boss_EyeLockTether` (`"Telegraph"`, `essential = true`, `1.5`, `0.10`)
  3. `VFX_Boss_ApproachDust` (`"World"`, `essential = false`, `0.5`, `0.20`)

## 4. Edge Cases & Required Sim Scenarios (`tests/sim/BossAggroSim.spec.luau`)
1. **12s half-life decay**: after `dt = 12.0s`, threat is `50%` (`±1e-6`); after `24.0s`, `25%`.
2. **3.0s lock & hysteresis (`22 / 30 / 48`)**:
   - During `now < lockedUntil` or while boss is NOT `Idle`, a `10x` threat challenger does NOT steal `MainTarget`.
   - After `3.0s` lock in `Idle`: challenger at `d = 28 <= 30` steals at `1.20x` (not `1.19x`); challenger at `d = 40 > 30` vs current at `d = 18 <= 22` steals at `1.35x` (not `1.34x`); challenger at `d = 40 > 30` vs current at `d = 28 > 22` steals at `1.20x` (no gap!).
3. **All-zero tiebreak**: keeps current `MainTarget`; if none, picks nearest alive; if equidistant, lowest `userId`.
4. **Anti-kiting (`48+` studs / `4.0s`)**: accelerates decay to `2.5x` once `noDamageSec >= 4.0`, resets to `0` on dealing damage or moving `< 48`, and pauses cleanly when `excludeAntiKite = true` (refuge/invuln).
5. **Weapon / Part / Action / Stun-Break Threat**: `Hammer (1.20) > Greatsword (1.15) > DualBlades (1.00) > Staff (0.85)`; `Tail = 0.90`; `MaxCharge/Special = 1.25`; stun+break adds `+15%` of top threat max ONCE; `grantHitRewards = false` (`Invuln`/`Reflect`) adds `0` threat.
6. **`MainTarget` vs `PatternTarget` & `Farthest` anti-repeat**: `selectPatternTarget("Farthest")` never changes `mainTargetUserId`; consecutive `Farthest` calls rotate to the 2nd-farthest player when `N >= 2`; `N = 1` falls back cleanly to self.
7. **Target loss pre/post `LockAtSec`**: `resolveTargetLossOutcome(false) == "CancelAndRecast"`, `resolveTargetLossOutcome(true) == "HoldLockedPosition"`.
8. **Chase (`Approach`) & Strict `choosePattern`**: out-of-range distance (`55` studs) returns `nil` under `strictRange = true` → enters `Approach` (`Vulnerable`) → after `3.0s` emits `"ApproachTimeout"` → re-evaluates `P002` (`maxRange = 68`) cleanly! Anti-repeat skips `lastMajorPatternCode` when another candidate is eligible.
9. **Party transitions (`4 -> 2 -> 1 -> 0`) + barrier re-entry + stale `resetSeq`**: dropping players updates `MainTarget` immediately without waiting `3.0s`; `0` players clears `mainTargetUserId = nil`; re-entering resets cleanly; stale `resetSeq` packets rejected.
10. **Phase 3 Pattern Contracts**:
    - `P002` maintains `>= 0.80s` post-lock grace even at `speedMult = 1.5`.
    - `P015` first cast = 2 bursts, normal = 5 bursts, `0.90s` interval & `1.10s` lock-to-hit grace, `activeDamageState = "Vulnerable"`.
    - `P036` 3 stages have `sequenceIndex = 1, 2, 3`, pairwise center distance `> 32` (zero overlap), and `>= 1.30s` hit gaps under Enrage.
    - `P047` simultaneous HP drop `1.0 -> 0.30` queues only 3 waves (`35%`) once; `postLandingGroggyStartServerTime >= lastHitStart + 0.85` and duration `>= 3.0s` (`> 2.41s` Greatsword `Charge3`).

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/BossAggroRules.spec.luau` covers threat formula, decay, anti-kiting, lock/hysteresis, `Farthest` anti-repeat, Solo fallback, `removeParticipant`, and `resolveTargetLossOutcome`.
- [ ] `tests/sim/BossAggroSim.spec.luau` deterministically simulates all design §6.1 #4 scenarios (fixed seed, 12s half-life, 3s lock, 22/30/48, all-zero tiebreak, chase timeout re-eval, `4->2->1->0`, barrier re-entry, stale `resetSeq`).
- [ ] `tests/unit/BossCombatFSM.spec.luau` verifies `Approach` enter/exit/timeout/`Vulnerable` and `strictRange` + anti-repeat in `choosePattern` without regressing legacy callers.
- [ ] `tests/unit/BossMultiStageRules.spec.luau` & `tests/sim/BossArenaGeometry.spec.luau` verify `P002`, `P015`, `P036`, `P047` geometry, escape margins, zero overlap, and post-landing groggy timing.
- [ ] `tests/unit/VfxContractRules.spec.luau` verifies `bossPatternPhase3VfxManifest()` (3 entries) while Zone 1 (28) and Phase 2 (6) stay unchanged.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Handoff Prompt (Copy & Paste into Cursor)
> **Recommended Cursor Model**: **`Grok 4.7 High`** *(if verification fails after 1 retry, stop and hand back to Antigravity `Gemini Neon`)*
```text
Read docs/tasks/TASK-171.md and implement strictly within its Scope & Files and Data Contracts.
Follow AGENTS.md: 100% pure Luau with dual-import for sibling modules in Shared/Rules/, --!strict, no Roblox engine globals, and immutable state returns.
Do NOT modify anything listed under Out of Scope (especially do not touch DungeonRuntimeDomain, any Server/Client Adapters, Excel/CSV tables, defaultZone1VfxManifest's 28 entries, bossPatternPhase2VfxManifest's 6 entries, or docs/HANDOFF.md).
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-171.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
