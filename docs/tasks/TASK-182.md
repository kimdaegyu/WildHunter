# TASK-182: Phase 5 — Pure Luau Rules for B13F Polar Bear (`P022`/`P031`), B14F Mammoth (`P006`/`P025`) & B15F Pomeranian (`P061`/`P035`)

- **Owner**: Cursor (`Grok 4.7 High`) / Antigravity (Spec & Review)
- **Recommended Model**: Cursor **`Grok 4.7 High`** *(100% pure-Luau rules, exact state machines & timing formulas, and deterministic Lune unit/sim tests)*
- **Fallback Escalation**: Escalate to **Antigravity (`Gemini Neon`)** directly if `Grok 4.7 High` fails verification after 1 retry.
- **Depends On**: `TASK-180`, `TASK-181` (`DONE`)
- **Status**: DONE (`verify.ps1` exit 0; 1003/1003 tests, 108 files)
- **Pillar**: BossAction

## 1. Goal
Build the 100% pure-Luau foundation for **Phase 5 (Final Bosses)** of [BOSS_PATTERN_AND_AGGRO_DESIGN.md](../BOSS_PATTERN_AND_AGGRO_DESIGN.md) (**B13F Polar Bear `113`**: `P022`/`P031`, **B14F Glacier Mammoth `114`**: `P006`/`P025`, **B15F Cute Pomeranian `115`**: `P061`/`P035`):
1. Extend `BossGimmickRules.luau` with:
   - **`P022` Frostbite & Warmth Brazier State Machine (`createBraziers`, `stepFrostbite`)**: places `3` arena braziers (`radius = 12.0`); standing outside warmth raises chill (`+10/s`, freezing at `100`), standing inside warmth cools chill (`-35/s`); pausing chill when `frostPauseUntil > now`.
   - **`P031` Cross-Collision Boomerang (`createCrossBoomerangs`, `stepCrossBoomerangs`)**: `N >= 2` spawns 2 homing boomerangs that shatter when they collide with each other (`dist <= 6.0`); Solo `N = 1` spawns 1 boomerang that shatters on boss body collision (`dist <= 9.0`), granting a `5.0s` frostbite pause (`frostPauseSec = 5.0`); never extinguishes the final remaining brazier (`#braziers <= 1`).
   - **`P025` Shrinking Arena Outer Ring (`computeShrinkSafeRadius`)**: shrinks safe radius linearly from `arenaRadius` down to `P025_MIN_SAFE_RADIUS (36.0)` over `18.0s` (leaving enough center clearance for `1.5x`-scale B14F Mammoth and shortening charge distance).
   - **`P061` Moving Safe Ring (`createMovingSafeRing`, `sampleMovingSafeRing`, `isInsideMovingSafeRing`)**: orbits/glides smoothly around arena interior at `speed = 10.0` studs/s (`radius = 13.0`, always walk-followable at `WalkSpeed = 16`); broken `Tail` cuts Pomeranian clone count from `3` down to `1`.
2. Extend `BossMultiStageRules.luau` with Phase 5 structured plans (`P022`, `P031`, `P006`, `P025`, `P061`, `P035`, plus `isPhase5Pattern` included in `isStructuredPattern`) and `VfxContractRules.luau` with `bossPatternPhase5VfxManifest()` (4 entries).
3. Add complete Lune unit tests and `tests/sim/BossPhase5Sim.spec.luau` covering all 6 patterns (Solo `N=1` & Party `N=3`, broken `Tail`, Enrage `1.5x`).

## 2. Scope & Files
### Create / Modify
- **Modify** `src/ReplicatedStorage/Shared/Rules/BossGimmickRules.luau`
- **Modify** `src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau`
- **Modify** `src/ReplicatedStorage/Shared/Rules/VfxContractRules.luau`
- **Create** `tests/sim/BossPhase5Sim.spec.luau`
- **Modify** `tests/unit/BossGimmickRules.spec.luau`
- **Modify** `tests/unit/BossMultiStageRules.spec.luau`
- **Modify** `tests/unit/VfxContractRules.spec.luau`

### Out of Scope (Do NOT touch)
- `BossHazardRules.luau`, `BossPatternStageRules.luau`, `BossAggroRules.luau`, `BossCombatFSM.luau`.
- `DungeonRuntimeDomain.luau` or any Server/Client Adapters (`DungeonRuntimeAdapter.luau`, `CombatRuntimeAdapter.luau`, `BossTelegraphController.luau`, `DungeonHudController.client.luau`, `VfxManager.luau`) — handled in `TASK-183`.
- Any Excel/CSV tables (`MonsterDataSheet.xlsx`, `BossPartDataSheet.xlsx`, `BossPatternDataSheet.xlsx`, `DropTableDataSheet.xlsx`, `EggDataSheet.xlsx`, `WildHunter.csv`) or `DungeonTableLoader.luau` — handled in `TASK-183` (including B14F `114` / B15F `115` dedicated boss registration).
- Any prior VFX manifests (Zone 1: 28, Phase 2: 6, Phase 3: 3, Phase 4A: 4, Phase 4B: 3, Phase 4C: 4, Phase 4D: 4).
- Any existing Phase 2–4D patterns or `docs/HANDOFF.md`.

## 3. Specification & Data Contracts

> **Critical Sibling Dual-Import Rule**: Every `require` of a sibling pure module in `Shared/Rules/` MUST use:
> ```luau
> local loadModule = require :: any
> local Sibling = if script then require((script.Parent :: any).Sibling) else loadModule("./Sibling")
> ```
> Zero Roblox engine globals. Always `--!strict` and immutable state returns (never mutate caller inputs).

---

### 3.1 `BossGimmickRules.luau` Extensions (Phase 5)
Add exported constants (keep all Phase 4A–4D constants untouched):
```luau
BossGimmickRules.P022_BRAZIER_COUNT = 3
BossGimmickRules.P022_WARMTH_RADIUS = 12.0
BossGimmickRules.P022_CHILL_RATE_PER_SEC = 10.0
BossGimmickRules.P022_WARM_RATE_PER_SEC = 35.0
BossGimmickRules.P022_FREEZE_THRESHOLD = 100.0
BossGimmickRules.P031_BOOMERANG_SPEED = 14.0
BossGimmickRules.P031_PAIR_COLLIDE_RADIUS = 6.0
BossGimmickRules.P031_BOSS_COLLIDE_RADIUS = 9.0
BossGimmickRules.P031_FROST_PAUSE_SEC = 5.0
BossGimmickRules.P006_AIRBORNE_DURATION_SEC = 0.70
BossGimmickRules.P006_POST_LAND_JUMP_DELAY_SEC = 1.35
BossGimmickRules.P025_HP_THRESHOLD = 0.20
BossGimmickRules.P025_MIN_SAFE_RADIUS = 36.0
BossGimmickRules.P025_SHRINK_DURATION_SEC = 18.0
BossGimmickRules.P061_SAFE_RING_RADIUS = 13.0
BossGimmickRules.P061_SAFE_RING_SPEED = 10.0
BossGimmickRules.P035_HP_THRESHOLD = 0.30
BossGimmickRules.P035_CLIMAX_GROGGY_SEC = 3.0
```

Add exported types:
```luau
export type BrazierState = {
	brazierId: number,
	x: number,
	z: number,
	radius: number,
	lit: boolean,
}

export type FrostbiteStepResult = {
	nextChillByUser: { [number]: number },
	frozenUserIds: { number },
}

export type CrossBoomerangState = {
	boomId: number,
	targetUserId: number,
	x: number,
	z: number,
	damage: number,
	expiresAt: number,
	destroyed: boolean,
}

export type CrossBoomerangStepResult = {
	nextBoomerangs: { CrossBoomerangState },
	hitEvents: { { userId: number, damage: number } },
	shatteredByCrossOrBoss: boolean,
	frostPauseSec: number,
}

export type MovingSafeRingState = {
	centerX: number,
	centerZ: number,
	orbitRadius: number,
	ringRadius: number,
	startAngleRad: number,
	angularSpeedRad: number,
	startServerTime: number,
	expiresAt: number,
}
```

Required new exported functions:
1. **`BossGimmickRules.createBraziers(centerX: number, centerZ: number, arenaRadius: number, baseAngleRad: number): { BrazierState }`**
   - Places `P022_BRAZIER_COUNT (3)` lit braziers evenly spaced (`120°` apart) at `orbitR = math.clamp(arenaRadius * 0.50, 22, 42)` around `(centerX, centerZ)`, each with `radius = P022_WARMTH_RADIUS (12.0)`.
2. **`BossGimmickRules.stepFrostbite(chillByUser: { [number]: number }, braziers: { BrazierState }, players: { { userId: number, x: number, z: number, alive: boolean? } }, dt: number, now: number, frostPauseUntil: number?): FrostbiteStepResult`**
   - Immutable! Copies `chillByUser`.
   - For each alive player: if inside any `lit` brazier (`dist <= brazier.radius`), decrease chill by `P022_WARM_RATE_PER_SEC * dt` (clamped `>= 0`). Else if `frostPauseUntil == nil or now >= frostPauseUntil`, increase chill by `P022_CHILL_RATE_PER_SEC * dt`.
   - If chill reaches `>= P022_FREEZE_THRESHOLD (100.0)`: record `userId` in `frozenUserIds` and reset their chill to `0`.
3. **`BossGimmickRules.canExtinguishBrazier(braziers: { BrazierState }): boolean`**
   - Counts `lit` braziers; returns `true` ONLY if `litCount > 1` (last remaining brazier can NEVER be extinguished!).
4. **`BossGimmickRules.createCrossBoomerangs(startId: number, targetUserIds: { number }, bossX: number, bossZ: number, baseAngleRad: number, damage: number, expiresAt: number): { CrossBoomerangState }`**
   - If `#targetUserIds >= 2`: creates 2 boomerangs targeting `targetUserIds[1]` and `targetUserIds[2]` spawned `10` studs left/right of boss.
   - Else (Solo `N = 1`): creates 1 boomerang targeting `targetUserIds[1] or 0` spawned `10` studs in front of boss.
5. **`BossGimmickRules.stepCrossBoomerangs(boomerangs: { CrossBoomerangState }, bossX: number, bossZ: number, soloMode: boolean, players: { { userId: number, x: number, z: number, alive: boolean? } }, dt: number, now: number): CrossBoomerangStepResult`**
   - Immutable! Moves active boomerangs toward their target at `P031_BOOMERANG_SPEED (14.0)` studs/s.
   - Pair collision (`#active >= 2`): if two active boomerangs come within `P031_PAIR_COLLIDE_RADIUS (6.0)` of each other, destroy both and set `shatteredByCrossOrBoss = true`, `frostPauseSec = P031_FROST_PAUSE_SEC (5.0)`.
   - Solo boss collision (`soloMode == true`): if an active boomerang after `0.8s` (or simply when within `P031_BOSS_COLLIDE_RADIUS (9.0)` AND `target` is within `14` studs of boss — or simpler: if `soloMode` and `dist(boom, boss) <= P031_BOSS_COLLIDE_RADIUS (9.0)` when `boom` has traveled past spawn, i.e., `expiresAt - now <= 7.2` assuming `8.0s` lifetime): destroy boomerang, set `shatteredByCrossOrBoss = true`, `frostPauseSec = P031_FROST_PAUSE_SEC (5.0)`.
   - Player hit: if an active boomerang is within `3.5` studs of an alive player, emit `{ userId, damage }` and destroy that boomerang.
   - Expire boomerangs where `now >= boom.expiresAt`.
6. **`BossGimmickRules.computeShrinkSafeRadius(arenaRadius: number, startTime: number, now: number): number`**
   - Computes `alpha = math.clamp((now - startTime) / P025_SHRINK_DURATION_SEC, 0, 1)`.
   - Lerps linearly from `arenaRadius` to `math.min(arenaRadius, P025_MIN_SAFE_RADIUS (36.0))`.
7. **`BossGimmickRules.createMovingSafeRing(centerX: number, centerZ: number, arenaRadius: number, startAngleRad: number, startServerTime: number, durationSec: number): MovingSafeRingState`**
   - `orbitRadius = math.clamp(arenaRadius * 0.36, 16, 26)`.
   - `angularSpeedRad = P061_SAFE_RING_SPEED / orbitRadius` *(exact tangential speed = `10.0` studs/s, easily followed by `WalkSpeed = 16`!)*.
   - `ringRadius = P061_SAFE_RING_RADIUS (13.0)`, `expiresAt = startServerTime + math.max(1, durationSec)`.
8. **`BossGimmickRules.sampleMovingSafeRing(ring: MovingSafeRingState, now: number): (number, number)`**
   - `elapsed = math.max(0, now - ring.startServerTime)`.
   - `angle = ring.startAngleRad + ring.angularSpeedRad * elapsed`.
   - Returns `ring.centerX + math.cos(angle) * ring.orbitRadius`, `ring.centerZ + math.sin(angle) * ring.orbitRadius`.
9. **`BossGimmickRules.isInsideMovingSafeRing(ring: MovingSafeRingState?, px: number, pz: number, now: number): boolean`**
   - If `ring == nil`: return `false`. Samples `(rx, rz)` at `now`, returns `dist(px, pz, rx, rz) <= ring.ringRadius`.

---

### 3.2 `BossMultiStageRules.luau` — Phase 5 Patterns (`P022`, `P031`, `P006`, `P025`, `P061`, `P035`)
- Keep all Phase 2–4D predicates (`isPhase2Pattern`..`isPhase4DPattern`) unchanged!
- Add `BossMultiStageRules.isPhase5Pattern(patternCode: string): boolean` (`P022`, `P031`, `P006`, `P025`, `P061`, `P035`) and include it in `BossMultiStageRules.isStructuredPattern(patternCode)`.
- Extend `CastPlan` with optional fields:
  - `brazierSpawns: { BossGimmickRules.BrazierState }?` (`P022`)
  - `crossBoomerangSpawns: { BossGimmickRules.CrossBoomerangState }?` (`P031`)
  - `frostShrinkStartServerTime: number?` (`P025`)
  - `movingSafeRing: BossGimmickRules.MovingSafeRingState?` (`P061`)
  - `p061CloneCount: number?` (`P061`: `3` when tail intact, `1` when `ctx.brokenParts.Tail == true`!)
- Build the 6 Phase 5 patterns in `buildCastPlan`:
  1. **`P022`** *(B13F Polar Bear — Frostbite Roar & 3 Warmth Braziers)*:
     - Calls `BossGimmickRules.createBraziers(centerX, centerZ, arenaRadius, math.atan2(dirZ, dirX))`, attaches `plan.brazierSpawns`.
     - 1 chill pulse `Circle` (`radius = 22`, `originRef = "BossStart"`, `defenseTag = "Unblockable"`, `hitMode = "Instant"`, `start = startTime`, `lock = startTime + 0.60 * ts`, `hitStart = startTime + 1.35 * ts`, `hitEnd = hitStart + 0.25 * ts`, `damage = baseDamage * 1.15`, `Knockback (12)`).
     - `HyperArmor / HyperArmor / Vulnerable`, `recoveryEnd = hitEnd + 1.40 * ts`.
  2. **`P031`** *(B13F Polar Bear — Cross-Collision Homing Boomerangs)*:
     - Collects living `userIds` (up to 2) from `ctx.targetPositions`; calls `BossGimmickRules.createCrossBoomerangs(1, userIds, ctx.originX, ctx.originZ, math.atan2(dirZ, dirX), baseDamage * 1.35, startTime + 8.0)`, attaches `plan.crossBoomerangSpawns`.
     - 1 throw warning `Circle` (`radius = 14`, `originRef = "BossStart"`, `defenseTag = "Unblockable"`, `hitMode = "Instant"`, `start = startTime`, `lock = startTime + 0.50 * ts`, `hitStart = startTime + 1.10 * ts`, `hitEnd = hitStart + 0.20 * ts`, `damage = baseDamage * 0.90`, `Knockback (10)`).
     - `HyperArmor / HyperArmor / Vulnerable`, `recoveryEnd = hitEnd + 1.30 * ts`.
  3. **`P006`** *(B14F Mammoth — `0.70s` Airborne Leap Slam -> Landing Roll Buffer -> Expanding Jump Ring)*:
     - `invulnWindowStartServerTime = startTime + 0.45 * ts`, `invulnWindowEndServerTime = invulnWindowStartServerTime + BossGimmickRules.P006_AIRBORNE_DURATION_SEC (0.70)`.
     - Stage 1 (Landing Slam — **`Blockable`**): `Circle` (`radius = 22`, `originRef = "BossStart"`, `defenseTag = "Blockable"`, `hitMode = "Instant"`, `start = startTime`, `lock = startTime + 0.45 * ts`, `hitStart = invulnWindowEndServerTime + 0.20`, `hitEnd = hitStart + 0.25 * ts`, `damage = baseDamage * 1.45`, `Knockdown (16, 1.2s)`).
     - Stage 2 (Jump Wave — **`Jump`**): `ExpandingJumpRing` (`startR = 5`, `speed = 32`, `thickness = 4.5`, `waveHeight = 4.0`, `maxReach`), `start = stage1.hitStartServerTime`, `lock = stage1.hitEndServerTime`, `hitStart = stage1.hitStartServerTime + BossGimmickRules.P006_POST_LAND_JUMP_DELAY_SEC (1.35)` *(fixed `>= 1.35s` after landing so player finishes `0.45s` roll and jumps cleanly!)*, `hitEnd = hitStart + 0.20 * ts`, `damage = baseDamage * 1.30`.
     - Apply `applyHitStartGaps(stages, MIN_MANDATORY_DODGE_GAP_SEC)`. `HyperArmor / HyperArmor / Vulnerable`, `recoveryEnd = stage2.hitEnd + 1.80 * ts`.
  4. **`P025`** *(B14F Mammoth — HP 20% Arctic Fury Outer Arena Shrink)*:
     - `plan.frostShrinkStartServerTime = startTime + 1.40`.
     - 1 roar blast `Donut` (`innerRadius = BossGimmickRules.P025_MIN_SAFE_RADIUS (36.0)`, `outerRadius = maxArenaReach`, `originRef = "ArenaCenter"`, `originX = centerX`, `originZ = centerZ`, `defenseTag = "Unblockable"`, `hitMode = "Instant"`, `start = startTime`, `lock = startTime + 0.60`, `hitStart = startTime + 1.80`, `hitEnd = hitStart + 0.30`, `damage = baseDamage * 1.50`, `Knockback (14)`).
     - `SuperArmorHard / SuperArmorHard / Vulnerable`, `recoveryEnd = hitEnd + 1.60 * ts`.
  5. **`P061`** *(B15F Pomeranian — Moving Safe Ring + Off-Beat Clone Slashes, Tail Break Reduces Clones)*:
     - `tailBroken = type(ctx.brokenParts) == "table" and ctx.brokenParts.Tail == true`.
     - `cloneCount = if tailBroken then 1 else 3`, `plan.p061CloneCount = cloneCount`.
     - `ring = BossGimmickRules.createMovingSafeRing(centerX, centerZ, arenaRadius, math.atan2(dirZ, dirX), startTime, 5.8)`. Attach `plan.movingSafeRing = ring`.
     - `cloneCount` staggered full-arena slash stages (`Circle`, `radius = maxArenaReach`, `originRef = "ArenaCenter"`, `originX = centerX`, `originZ = centerZ`, `defenseTag = "Unblockable"`, `hitMode = "Instant"`):
       - Stage `i` (`1..cloneCount`): `hitStart = startTime + 1.80 + (i - 1) * 1.45`, `lock = hitStart - 0.50`, `start = math.max(startTime, hitStart - 1.00)`, `hitEnd = hitStart + 0.20`, `damage = baseDamage * 1.35`, `Knockback (12)` (last stage `Knockdown (16, 1.2s)`).
     - Apply `applyHitStartGaps(stages, MIN_MANDATORY_DODGE_GAP_SEC)`. `SuperArmorHard / HyperArmor / Vulnerable`, `recoveryEnd = last.hitEnd + 2.00 * ts`.
  6. **`P035`** *(B15F Pomeranian — HP 30% Climax: Locked Beam -> Side-Step -> Jump Wave -> `3.0s` Max-Charge Groggy)*:
     - Stage 1 (Locked Beam — `Line` `length = 68`, `width = 12`, `originRef = "BossStart"`, `defenseTag = "Unblockable"`, `hitMode = "Instant"`): `start = startTime`, `lock = startTime + 0.70 * ts`, `hitStart = lock + math.max(0.85, 0.90 * ts)`, `hitEnd = hitStart + 0.25 * ts`, `damage = baseDamage * 1.55`, `Knockdown (16, 1.2s)`.
     - Stage 2 (Sequential Jump Wave — `ExpandingJumpRing`, separated cleanly so upper/lower animation never conflicts and player lands safely): `start = stage1.hitStartServerTime`, `lock = stage1.hitEndServerTime`, `hitStart = stage1.hitStartServerTime + 1.50`, `hitEnd = hitStart + 0.20 * ts`, `damage = baseDamage * 1.35`, spawns `ExpandingJumpRing` `Swept` hazard (`speed = 32`, `maxReach`).
     - Apply `applyHitStartGaps(stages, MIN_MANDATORY_DODGE_GAP_SEC)`.
     - Post-landing Max-Charge Groggy Reward: `postLandingGroggyStartServerTime = stage2.hitEndServerTime + 0.85`, `postLandingGroggyDurationSec = BossGimmickRules.P035_CLIMAX_GROGGY_SEC (3.0)`.
     - `SuperArmorHard / SuperArmorHard / GroggyExpose`, `recoveryEnd = postLandingGroggyStartServerTime + 3.0`.

---

### 3.3 `VfxContractRules.luau` — Phase 5 VFX Manifest
- **DO NOT** modify any prior manifests (Zone 1: 28, Phase 2: 6, Phase 3: 3, Phase 4A: 4, Phase 4B: 3, Phase 4C: 4, Phase 4D: 4).
- Add **`VfxContractRules.bossPatternPhase5VfxManifest(): { VfxManifestEntry }`** returning 4 entries:
  1. `VFX_Boss_BrazierWarmth` (`"World"`, `essential = true`, `14.0`, `0.10`)
  2. `VFX_Boss_FrostShrink` (`"Telegraph"`, `essential = true`, `18.0`, `0.10`)
  3. `VFX_Boss_MovingSafeRing` (`"Telegraph"`, `essential = true`, `6.0`, `0.10`)
  4. `VFX_Boss_ClimaxBeam` (`"Telegraph"`, `essential = true`, `2.0`, `0.10`)

## 4. Edge Cases & Required Sim Scenarios (`tests/sim/BossPhase5Sim.spec.luau`)
1. **B13F (`P022` & `P031`)**:
   - `P022` spawns 3 lit braziers; outside warmth accumulates chill to `100` (freeze), inside warmth reduces chill; `canExtinguishBrazier` returns `false` when only `1` brazier remains lit.
   - `P031` 2P boomerangs shatter on pair collision (`dist <= 6.0`) granting `frostPauseSec = 5.0`; Solo `N = 1` boomerang shatters on boss body collision (`dist <= 9.0`) pausing frostbite accumulation for `5.0s`.
2. **B14F (`P006` & `P025`)**:
   - `P006` holds `0.70s` airborne `Invulnerable`, Stage 1 `Blockable` slam → Stage 2 `Jump` ring maintains `>= 1.35s` gap even under Enrage `1.5x`.
   - `P025` shrinks safe radius smoothly down to `36.0` (never smaller than `36.0`).
3. **B15F (`P061` & `P035`)**:
   - `P061` moving safe ring glides at `10.0` studs/s (`isInsideMovingSafeRing` tracks orbiting center over time); intact tail spawns `3` off-beat clone stages, broken `Tail` cuts it to `1`.
   - `P035` separates locked `Line` beam and `ExpandingJumpRing` by `>= 1.30s` under Enrage `1.5x` and opens `3.0s` post-landing `GroggyExpose` (wide enough for Greatsword `Charge3` `2.41s`).

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/BossGimmickRules.spec.luau` covers all Phase 5 functions + keeps all Phase 4A–4D tests green.
- [ ] `tests/unit/BossMultiStageRules.spec.luau` covers all 6 Phase 5 patterns, `isPhase5Pattern`, and `isStructuredPattern`.
- [ ] `tests/unit/VfxContractRules.spec.luau` verifies `bossPatternPhase5VfxManifest()` (4 entries) while all prior manifests remain unchanged.
- [ ] `tests/sim/BossPhase5Sim.spec.luau` deterministically simulates all §4 scenarios (1P & 3P, broken Tail, Enrage `1.5x`).
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Handoff Prompt (Copy & Paste into Cursor)
> **Recommended Cursor Model**: **`Grok 4.7 High`** *(if verification fails after 1 retry, stop and hand back to Antigravity `Gemini Neon`)*
```text
Read docs/tasks/TASK-182.md and implement strictly within its Scope & Files and Data Contracts.
Follow AGENTS.md: 100% pure Luau with dual-import for sibling modules in Shared/Rules/, --!strict, no Roblox engine globals, and immutable state returns.
Do NOT modify anything listed under Out of Scope (especially do not touch BossHazardRules, BossPatternStageRules, DungeonRuntimeDomain, any Server/Client Adapters, Excel/CSV tables, existing Phase 2/3/4A/4B/4C/4D patterns, existing VFX manifests, or docs/HANDOFF.md).
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-182.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
