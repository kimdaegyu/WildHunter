# TASK-176: Phase 4B — Pure Luau Rules for B6F Gorilla (`P056`/`P048`) & B7F Bull (`P058`/`P055`), Cover-Rock Shadow & Tracking Dumbbell Gimmicks

- **Owner**: Cursor (`Grok 4.7 High`) / Antigravity (Spec & Review)
- **Recommended Model**: Cursor **`Grok 4.7 High`** *(100% pure-Luau rules, exact geometry/gimmick math, and deterministic Lune unit/sim tests)*
- **Fallback Escalation**: Escalate to **Antigravity (`Gemini Neon`)** directly if `Grok 4.7 High` fails verification after 1 retry.
- **Depends On**: `TASK-174`, `TASK-175` (`DONE`)
- **Status**: DONE (`verify.ps1` exit 0; 981/981 tests, 105 files)
- **Pillar**: BossAction

## 1. Goal
Build the 100% pure-Luau foundation for **Phase 4B** of [BOSS_PATTERN_AND_AGGRO_DESIGN.md](../BOSS_PATTERN_AND_AGGRO_DESIGN.md) (**B6F Gorilla `106`**: `P056`, `P048` and **B7F Bull `107`**: `P058`, `P055`):
1. Extend `BossGimmickRules.luau` with:
   - **`P056` Cover-Rock Placement & Shadow Check**: 4-direction cover rocks with detour reachability verification (guarantees every surviving player can reach at least 1 cover rock shadow within charge time; extends charge if needed) + pure ray-shadow `isCoveredByRock` check (only registered cover rocks protect!).
   - **`P058` Tracking Dumbbell & Pillar Collision**: homing dumbbell state (`speed = 11.5 < WalkSpeed 16`), target selection that NEVER double-pressures `MainTarget` when `N >= 2` (Solo `N = 1` targets self), pillar collision detection that shatters the dumbbell and opens a `5.0s` boss weaken window (`+20%` damage taken & delays `P055` spin).
2. Extend `BossMultiStageRules.luau` with Phase 4B structured plans (`P056`, `P048`, `P058`, `P055`, plus `isPhase4BPattern` included in `isStructuredPattern`) and `VfxContractRules.luau` with `bossPatternPhase4BVfxManifest()` (3 entries).
3. Add complete Lune unit tests and `tests/sim/BossPhase4BSim.spec.luau` verifying solo/party safety, cover-rock shadow math, 50% post-wave groggy window (`> 2.41s`), B6F `P048` jump-only variant, tracking dumbbell pillar collision + `5s` weaken, and `P055` spin delay.

## 2. Scope & Files
### Create / Modify
- **Modify** `src/ReplicatedStorage/Shared/Rules/BossGimmickRules.luau`
- **Modify** `src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau`
- **Modify** `src/ReplicatedStorage/Shared/Rules/VfxContractRules.luau`
- **Create** `tests/sim/BossPhase4BSim.spec.luau`
- **Modify** `tests/unit/BossGimmickRules.spec.luau`
- **Modify** `tests/unit/BossMultiStageRules.spec.luau`
- **Modify** `tests/unit/VfxContractRules.spec.luau`

### Out of Scope (Do NOT touch)
- `BossHazardRules.luau`, `BossPatternStageRules.luau`, `BossAggroRules.luau`, `BossCombatFSM.luau`.
- `DungeonRuntimeDomain.luau` or any Server/Client Adapters (`DungeonRuntimeAdapter.luau`, `CombatRuntimeAdapter.luau`, `BossTelegraphController.luau`, `DungeonHudController.client.luau`, `VfxManager.luau`) — handled in `TASK-177`.
- Any Excel/CSV tables (`BossPatternDataSheet.xlsx`, `SoundDataSheet.xlsx`, `WildHunter.csv`) or `DungeonTableLoader.luau` — handled in `TASK-177`.
- `VfxContractRules.defaultZone1VfxManifest()` (28), `bossPatternPhase2VfxManifest()` (6), `bossPatternPhase3VfxManifest()` (3), `bossPatternPhase4AVfxManifest()` (4).
- Any existing Phase 2/3/4A patterns or `docs/HANDOFF.md`.

## 3. Specification & Data Contracts

> **Critical Sibling Dual-Import Rule**: Every `require` of a sibling pure module in `Shared/Rules/` MUST use:
> ```luau
> local loadModule = require :: any
> local Sibling = if script then require((script.Parent :: any).Sibling) else loadModule("./Sibling")
> ```
> Zero Roblox engine globals. Always `--!strict` and immutable state returns (never mutate caller inputs).

---

### 3.1 `BossGimmickRules.luau` Extensions (Phase 4B)
Add exported constants (keep all Phase 4A constants untouched):
```luau
BossGimmickRules.P056_COVER_ROCK_COUNT = 4
BossGimmickRules.P056_COVER_ROCK_OFFSET = 32.0
BossGimmickRules.P056_COVER_ROCK_RADIUS = 5.0
BossGimmickRules.P056_COVER_SHADOW_DEPTH = 26.0
BossGimmickRules.P056_COVER_SHADOW_HALF_PAD = 1.2
BossGimmickRules.P056_BASE_CHARGE_SEC = 4.5
BossGimmickRules.P056_GROGGY_HP_THRESHOLD = 0.50
BossGimmickRules.P056_GROGGY_DURATION_SEC = 3.0
BossGimmickRules.P058_DUMBBELL_SPEED = 11.5
BossGimmickRules.P058_DUMBBELL_RADIUS = 4.5
BossGimmickRules.P058_DUMBBELL_DURATION_SEC = 8.0
BossGimmickRules.P058_PILLAR_RADIUS = 5.5
BossGimmickRules.P058_PILLAR_OFFSET = 34.0
BossGimmickRules.P058_WEAKEN_DURATION_SEC = 5.0
BossGimmickRules.P058_WEAKEN_DAMAGE_MULT = 1.20
BossGimmickRules.P055_WEAKENED_SPIN_DELAY_SEC = 1.80
BossGimmickRules.PLAYER_WALK_SPEED = 16.0
```

Add exported types:
```luau
export type CoverRock = {
	rockId: number,
	x: number,
	z: number,
	radius: number,
}

export type CoverPlanResult = {
	rocks: { CoverRock },
	chargeDurationSec: number,
	allReachable: boolean,
}

export type ArenaPillar = {
	pillarId: number,
	x: number,
	z: number,
	radius: number,
}

export type TrackingDumbbellState = {
	orbId: number,
	targetUserId: number,
	x: number,
	z: number,
	radius: number,
	speed: number,
	damage: number,
	expiresAt: number,
	destroyed: boolean,
	hitTarget: boolean,
}

export type DumbbellStepResult = {
	nextDumbbells: { TrackingDumbbellState },
	hitEvents: { { userId: number, orbId: number, damage: number } },
	pillarCollisions: { { orbId: number, pillarId: number, x: number, z: number } },
	weakenDurationSec: number,
}
```

Required new exported functions:
1. **`BossGimmickRules.buildCoverRocks(arenaCenterX: number, arenaCenterZ: number, arenaRadius: number, baseAngleRad: number?, playerPositions: { { x: number, z: number } }?, baseChargeSec: number?): CoverPlanResult`**
   - Place 4 `CoverRock`s (`rockId = 1..4`) at `offset = math.min(P056_COVER_ROCK_OFFSET, math.max(12, arenaRadius - 18))`, angles `baseAngle + (i - 1) * (math.pi / 2)`, `radius = P056_COVER_ROCK_RADIUS (5.0)`.
   - Compute required charge time: for each player position in `playerPositions` (if non-empty), find minimum distance to the shadow spot behind each rock (`rockPos + outwardDir * (rock.radius + 3.0)`).
   - Required walk time = `maxMinDist / PLAYER_WALK_SPEED + 0.60` (reaction + safety margin).
   - `chargeSec = math.max(positiveOr(baseChargeSec, P056_BASE_CHARGE_SEC), math.min(7.5, requiredWalkTime))`.
   - `allReachable = (maxMinDist <= (chargeSec - 0.30) * PLAYER_WALK_SPEED)`.
   - Return `{ rocks = rocks, chargeDurationSec = chargeSec, allReachable = allReachable }`.
2. **`BossGimmickRules.isCoveredByRock(blastOriginX: number, blastOriginZ: number, px: number, pz: number, rocks: { CoverRock }): boolean`**
   - Only checks registered `rocks`! If `rocks` is empty or any coord is non-finite, return `false`.
   - For each `rock` in `rocks`:
     - Vector from blast origin to rock: `rx = rock.x - blastOriginX`, `rz = rock.z - blastOriginZ`, `rockDist = math.sqrt(rx*rx + rz*rz)`. Skip if `rockDist < 1e-4`.
     - Unit ray `ux = rx / rockDist`, `uz = rz / rockDist`.
     - Vector from blast origin to player: `vx = px - blastOriginX`, `vz = pz - blastOriginZ`.
     - Projection `along = vx * ux + vz * uz`, perpendicular `perp = math.abs(vx * -uz + vz * ux)`.
     - Covered if `along >= rockDist` AND `along <= rockDist + P056_COVER_SHADOW_DEPTH` AND `perp <= rock.radius + P056_COVER_SHADOW_HALF_PAD`!
   - Return `true` if any rock covers the player, else `false`.
3. **`BossGimmickRules.selectDumbbellTargets(candidates: { { userId: number, alive: boolean? } }, mainTargetUserId: number?): { number }`**
   - Filter eligible (`alive ~= false`, finite `userId`, deduplicated), sorted by `userId` asc.
   - If `#eligible == 0`: return `{}`.
   - If `#eligible == 1`: return `{ eligible[1].userId }` *(Solo `N = 1` fallback)*.
   - If `#eligible >= 2`: collect non-`mainTargetUserId` players first (NEVER simultaneously pressures `MainTarget` with boss melee + dumbbell when `N >= 2`!), take up to `2` userIds.
4. **`BossGimmickRules.buildArenaPillars(arenaCenterX: number, arenaCenterZ: number, arenaRadius: number, baseAngleRad: number?): { ArenaPillar }`**
   - Places 3 symmetric `ArenaPillar`s (`pillarId = 1..3`) at `offset = math.min(P058_PILLAR_OFFSET, math.max(14, arenaRadius - 18))`, angles `baseAngle + (i - 1) * (2 * math.pi / 3)`, `radius = P058_PILLAR_RADIUS (5.5)`.
5. **`BossGimmickRules.createTrackingDumbbell(orbId: number, targetUserId: number, x: number, z: number, damage: number, now: number): TrackingDumbbellState`**
   - Returns initialized state with `radius = P058_DUMBBELL_RADIUS`, `speed = P058_DUMBBELL_SPEED`, `expiresAt = now + P058_DUMBBELL_DURATION_SEC`, `destroyed = false`, `hitTarget = false`.
6. **`BossGimmickRules.stepTrackingDumbbells(dumbbells: { TrackingDumbbellState }, pillars: { ArenaPillar }, players: { { userId: number, x: number, z: number, alive: boolean? } }, dt: number, now: number): DumbbellStepResult`**
   - Immutable! Map alive `players` by `userId`.
   - For each dumbbell:
     - If `destroyed` or `now > expiresAt`: skip (do not include in `nextDumbbells`).
     - Advance `(x, z)` toward `targetPlayer` (if alive) by `math.min(dist, orb.speed * elapsed)` (if `dt > 0`).
     - Check pillar collision first: for each `pillar` in `pillars`:
       - If `dist(orb, pillar) <= orb.radius + pillar.radius`: mark `destroyed = true`, emit `{ orbId, pillarId, x = orb.x, z = orb.z }` in `pillarCollisions`, set `weakenDurationSec = P058_WEAKEN_DURATION_SEC (5.0)`!
     - Else if `targetPlayer` is alive and `dist(orb, targetPlayer) <= orb.radius + 1.5`:
       - Mark `destroyed = true`, `hitTarget = true`, emit `{ userId = targetPlayer.userId, orbId = orb.orbId, damage = orb.damage }` in `hitEvents`!
     - Keep alive undestroyed dumbbells in `nextDumbbells`.
7. **`BossGimmickRules.resolveBossWeakenMult(weakenUntil: number?, now: number): number`**
   - Returns `P058_WEAKEN_DAMAGE_MULT (1.20)` if finite `weakenUntil ~= nil and now < weakenUntil`, else `1.0`.

---

### 3.2 `BossMultiStageRules.luau` — Phase 4B Patterns (`P056`, `P048`, `P058`, `P055`)
- Keep `isPhase2Pattern`, `isPhase3Pattern`, `isPhase4APattern` unchanged!
- Add `BossMultiStageRules.isPhase4BPattern(patternCode: string): boolean` (`P056`, `P048`, `P058`, `P055`) and include it in `BossMultiStageRules.isStructuredPattern(patternCode)`.
- Extend `CastPlanContext` with optional fields:
  - `hpRatio: number?` (for `P056` 50% post-wave groggy window)
  - `pillarWeakened: boolean?` (for `P055` delayed spin when `P058` weaken is active!)
  - `mainTargetUserId: number?` (for `P058` non-MainTarget dumbbell selection)
- Extend `CastPlan` with optional fields:
  - `coverRocks: { BossGimmickRules.CoverRock }?`
  - `arenaPillars: { BossGimmickRules.ArenaPillar }?`
  - `dumbbellSpawns: { { targetUserId: number, x: number, z: number, damage: number } }?`
  - `requiresCoverCheck: boolean?`
- Build the 4 Phase 4B patterns in `buildCastPlan`:
  1. **`P056`** *(B6F Gorilla — 4-Direction Cover Rocks + Arena Fury Wave + Post-Wave 50% Groggy)*:
     - Call `cover = BossGimmickRules.buildCoverRocks(centerX, centerZ, arenaRadius, baseAngle, ctx.targetPositions, 4.5)`.
     - 1 stage: `Circle` (`radius = arenaRadius`), `originRef = "ArenaCenter"`, `originX = centerX`, `originZ = centerZ`, `defenseTag = "Unblockable"`, `hitMode = "Instant"`.
     - `start = startTime`, `lock = startTime + 0.50 * ts`, `hitStart = startTime + cover.chargeDurationSec` *(NEVER compressed below `cover.chargeDurationSec` under Enrage so cover walkability is guaranteed!)*, `hitEnd = hitStart + 0.30 * ts`.
     - `damage = baseDamage * 2.10`, `impactType = "Knockdown"`, `knockbackDist = 20`, `downDurationSec = 1.4`.
     - Attach `plan.coverRocks = cover.rocks`, `plan.requiresCoverCheck = true`.
     - Damage states: `castDamageState = "SuperArmorHard"`, `activeDamageState = "SuperArmorHard"`, `recoveryDamageState = if (ctx.hpRatio or 1) <= 0.50 then "GroggyExpose" else "Vulnerable"`.
     - **Post-wave 50% Groggy (NEVER during cover!)**: if `(ctx.hpRatio or 1) <= 0.50`:
       - `plan.postLandingGroggyStartServerTime = hitEnd + 0.50`
       - `plan.postLandingGroggyDurationSec = 3.0` (`> 2.41s` Greatsword `Charge3`)
       - `plan.recoveryEndServerTime = hitEnd + 0.50 + 3.0`.
     - Else: `plan.recoveryEndServerTime = hitEnd + 1.60 * ts`.
  2. **`P048`** *(B6F Gorilla — Synchronized 2-Wave Jump Shockwave, Jump-Only First Intro)*:
     - 2 `ExpandingJumpRing` stages (`defenseTag = "Jump"`, `hitMode = "Swept"`), `ringStartR = 4.0`, `ringSpeed = 30`, `ringThickness = 4.5`, `waveHeight = 4.0`, `maxReach = computeMaxArenaReach(...)`.
     - Wave 1 `hitStart = startTime + 1.35 * ts`, Wave 2 `hitStart = startTime + 2.95 * ts`, enforced `applyHitStartGaps(stages, 1.50)` (`>= 1.50s` jump recovery!).
     - Each stage spawns `ExpandingJumpRing` hazard (`persistOnCancel = false`, `dedupeGroup = "P048_Wave_" .. tostring(i)`, `damage = baseDamage * 1.25`).
     - Damage states: `HyperArmor / HyperArmor / Vulnerable` *(NO `Reflect` on B6F!)*.
     - `recoveryEnd = last.hitEndServerTime + 1.45 * ts`.
  3. **`P058`** *(B7F Bull — Tracking Dumbbell Toss + Arena Pillars)*:
     - Call `pillars = BossGimmickRules.buildArenaPillars(centerX, centerZ, arenaRadius, baseAngle)` and `targets = BossGimmickRules.selectDumbbellTargets(ctx.targetPositions or {}, ctx.mainTargetUserId)`.
     - If `#targets == 0`, fallback target `{ userId = 0 }`.
     - Build `dumbbellSpawns`: for each target `uid` (index `i`), spawn at boss origin offset `8` studs toward angle `baseAngle + (i - 1) * 0.6`, `damage = baseDamage * 1.30`.
     - 1 short toss telegraph stage (`Circle`, `radius = 12`, `originRef = "BossStart"`, `defenseTag = "Unblockable"`, `hitMode = "Instant"`, `hitStart = startTime + 1.15 * ts`, `hitEnd = hitStart + 0.20 * ts`, `damage = baseDamage * 0.90`, `Knockback (10)`).
     - Attach `plan.arenaPillars = pillars`, `plan.dumbbellSpawns = dumbbellSpawns`.
     - Damage states: `HyperArmor / HyperArmor / Vulnerable`, `recoveryEnd = hitEnd + 1.10 * ts`.
  4. **`P055`** *(B7F Bull — 5-Ray Star Burst + Whirlwind Spin)*:
     - Stage 1: `Star` (`rayCount = 5`, `length = 42`, `width = 8`, `angleRad = 0`), `originRef = "BossStart"`, `defenseTag = "Unblockable"`, `hitMode = "Instant"`, `start = startTime`, `lock = startTime + 0.70 * ts`, `hitStart = startTime + 1.65 * ts`, `hitEnd = hitStart + 0.25 * ts`, `damage = baseDamage * 1.45`, `Knockdown (16, 1.2s)`.
     - Stage 2: Whirlwind Spin (`Circle`, `radius = 16`), `originRef = "BossStart"`, `defenseTag = "Unblockable"`, `hitMode = "Periodic"`.
       - `delay = if ctx.pillarWeakened == true then BossGimmickRules.P055_WEAKENED_SPIN_DELAY_SEC else 0` (`+1.80s` delay when weakened by `P058` pillar smash!).
       - `stage2Start = stage1.hitEndServerTime + 0.35 * ts + delay`, `lock = stage2Start + 0.45 * ts`, `hitStart = stage2Start + 1.15 * ts`, `hitEnd = hitStart + 3.00`.
       - `spawnsHazardSpec`: `Periodic` `Circle` (`radius = 16`, `tickIntervalSec = 0.50`, `persistOnCancel = false`, `damage = baseDamage * 0.70`, `hitStartTime = hitStart`, `expiresAt = hitEnd`, `dedupeGroup = "P055_Spin"`).
     - Enforce `applyHitStartGaps(stages, BossMultiStageRules.MIN_MANDATORY_DODGE_GAP_SEC)`.
     - Damage states: `HyperArmor / SuperArmorHard / Vulnerable`, `recoveryEnd = stage2.hitEndServerTime + 1.80 * ts` (dizzy window!).

---

### 3.3 `VfxContractRules.luau` — Phase 4B VFX Manifest
- **DO NOT** modify Zone 1 (28), Phase 2 (6), Phase 3 (3), or Phase 4A (4) manifests.
- Add **`VfxContractRules.bossPatternPhase4BVfxManifest(): { VfxManifestEntry }`** returning 3 entries:
  1. `VFX_Telegraph_Star` (`"Telegraph"`, `essential = true`, `1.6`, `0`)
  2. `VFX_Boss_CoverRock` (`"World"`, `essential = true`, `6.0`, `0.10`)
  3. `VFX_Boss_TrackingDumbbell` (`"Telegraph"`, `essential = true`, `8.0`, `0.10`)

## 4. Edge Cases & Required Sim Scenarios (`tests/sim/BossPhase4BSim.spec.luau`)
1. **`P056` Cover Rocks & Post-Wave 50% Groggy**:
   - Player standing directly behind a registered rock shadow (`along >= rockDist`, `perp <= rock.radius + 1.2`) is covered (`isCoveredByRock == true`); standing in front of rock or outside shadow is NOT covered (`false`); unregistered obstacles do NOT protect.
   - Player at the far rim of a 150-stud arena still has `allReachable == true` (charge auto-extends if needed, never compressed under Enrage).
   - At `hpRatio = 0.48 <= 0.50`, `postLandingGroggyStartServerTime >= hitEnd + 0.50` and `postLandingGroggyDurationSec == 3.0 > 2.41` (Greatsword `Charge3`), while during cast `castDamageState == "SuperArmorHard"` (never forces attacking while hiding behind cover!).
2. **`P048` B6F Jump-Only Variant**:
   - 2 `ExpandingJumpRing` waves (`defenseTag = "Jump"`, `Swept`), gap `>= 1.50s` even under `1.5x` Enrage, zero `Reflect` state!
3. **`P058` Tracking Dumbbell & Pillar Smash + `P055` Synergy**:
   - `N = 1` Solo selects self; `N = 3` Party selects up to 2 non-`MainTarget` players (zero simultaneous double-pressure on `MainTarget`).
   - Dumbbell chases at `11.5 < 16` studs/s; kiting it into a pillar shatters the dumbbell (`#pillarCollisions == 1`), opens `weakenDurationSec = 5.0`, raises boss damage mult to `1.20x` via `resolveBossWeakenMult`, and delays `P055` Stage 2 spin by `+1.80s` (`pillarWeakened = true`).
   - Letting dumbbell reach player deals damage once and destroys the dumbbell; expired dumbbells (`now > expiresAt`) vanish cleanly.
4. **`P055` Star + Spin**:
   - 5-ray `Star` (`length = 42`, `width = 8`) validates cleanly in `BossPatternStageRules.validateGeometry`, Stage 1→2 gap `>= 1.30s` under Enrage, Stage 2 spawns `Periodic` `0.50s` spin hazard (`persistOnCancel = false`).

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/BossGimmickRules.spec.luau` covers `buildCoverRocks`, `isCoveredByRock`, `selectDumbbellTargets`, `buildArenaPillars`, `stepTrackingDumbbells`, `resolveBossWeakenMult` + all existing Phase 4A tests.
- [ ] `tests/unit/BossMultiStageRules.spec.luau` covers `P056`, `P048`, `P058`, `P055`, `isPhase4BPattern`, and `isStructuredPattern`.
- [ ] `tests/unit/VfxContractRules.spec.luau` verifies `bossPatternPhase4BVfxManifest()` (3 entries) while Zone 1 (28), Phase 2 (6), Phase 3 (3), and Phase 4A (4) stay unchanged.
- [ ] `tests/sim/BossPhase4BSim.spec.luau` deterministically simulates all §4 scenarios (1P & 3P, Enrage `1.5x`, cover shadow, pillar smash + weaken + spin delay).
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Handoff Prompt (Copy & Paste into Cursor)
> **Recommended Cursor Model**: **`Grok 4.7 High`** *(if verification fails after 1 retry, stop and hand back to Antigravity `Gemini Neon`)*
```text
Read docs/tasks/TASK-176.md and implement strictly within its Scope & Files and Data Contracts.
Follow AGENTS.md: 100% pure Luau with dual-import for sibling modules in Shared/Rules/, --!strict, no Roblox engine globals, and immutable state returns.
Do NOT modify anything listed under Out of Scope (especially do not touch BossHazardRules, BossPatternStageRules, DungeonRuntimeDomain, any Server/Client Adapters, Excel/CSV tables, existing Phase 2/3/4A patterns, existing VFX manifests, or docs/HANDOFF.md).
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-176.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
