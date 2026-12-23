# TASK-174: Phase 4A — Pure Luau Rules for B4F Boar (`P023`/`P030`) & B5F Crocodile (`P042`/`P051`), Rotating Breath Hazard, & `BossGimmickRules`

- **Owner**: Cursor (`Grok 4.7 High`) / Antigravity (Spec & Review)
- **Recommended Model**: Cursor **`Grok 4.7 High`** *(100% pure-Luau rules, exact math & type contracts, and deterministic Lune unit/sim tests)*
- **Fallback Escalation**: Escalate to **Antigravity (`Gemini Neon`)** directly if `Grok 4.7 High` fails verification after 1 retry.
- **Depends On**: `TASK-171`, `TASK-172`, `TASK-173` (`DONE`)
- **Status**: DONE (`verify.ps1` exit 0; 968/968 tests, 104 files)
- **Pillar**: BossAction

## 1. Goal
Build the 100% pure-Luau foundation for **Phase 4A** of [BOSS_PATTERN_AND_AGGRO_DESIGN.md](../BOSS_PATTERN_AND_AGGRO_DESIGN.md) (**B4F Boar `104`**: `P023`, `P030` and **B5F Crocodile `105`**: `P042`, `P051`):
1. Extend `BossHazardRules.luau` with **Swept Rotating Cone** support (for `P023` 360° rotating breath: fixed angular velocity, CW/CCW direction, sub-stepped angle sweep, inner safe band, per-player hit cooldown, zero mid-rotation re-aiming) while keeping existing `Instant` / `Swept` Ring / `Periodic` / `SafeArea` contracts 100% unchanged.
2. Create `BossGimmickRules.luau` providing pure deterministic state machines for:
   - **`P030` Pizza Groggy Break**: accumulates damage + stun contribution during charge, cancels remaining pizza blast once on break, and grants a single `3.0s` `GroggyExpose` counter window (`> 2.41s` Greatsword `Charge3`).
   - **`P051` Cleanse Flower Spawning & Destruction**: places cleanse flower(s) inside the arena while strictly forbidding overlap with the boss body or any active `P042` poison puddle, and converts a destroyed flower into a `SafeArea` cleanse hazard (`groupId = "P042_Poison"`) that protects players from `P042` toxic ticks.
3. Extend `BossMultiStageRules.luau` with Phase 4A structured plans (`P023`, `P030`, `P042`, `P051`, plus `isPhase4APattern` included in `isStructuredPattern`) and `VfxContractRules.luau` with `bossPatternPhase4AVfxManifest()` (4 entries).
4. Add complete Lune unit tests and `tests/sim/BossPhase4ASim.spec.luau` verifying solo/party safety, `r * omega < 16` walkability, wall-pin prevention, safe pizza slice head/tail alignment, poison/flower non-overlap, and `>= 1.30s` Enrage dodge gaps.

## 2. Scope & Files
### Create / Modify
- **Create** `src/ReplicatedStorage/Shared/Rules/BossGimmickRules.luau`
- **Modify** `src/ReplicatedStorage/Shared/Rules/BossHazardRules.luau`
- **Modify** `src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau`
- **Modify** `src/ReplicatedStorage/Shared/Rules/VfxContractRules.luau`
- **Create** `tests/unit/BossGimmickRules.spec.luau`
- **Create** `tests/sim/BossPhase4ASim.spec.luau`
- **Modify** `tests/unit/BossHazardRules.spec.luau`
- **Modify** `tests/unit/BossMultiStageRules.spec.luau`
- **Modify** `tests/unit/VfxContractRules.spec.luau`

### Out of Scope (Do NOT touch)
- `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `CombatRuntimeAdapter.luau`, `BossTelegraphController.luau`, `DungeonHudController.client.luau`, `VfxManager.luau` — handled in `TASK-175` (Phase 4A Adapter/Client Wiring).
- Any Excel/CSV sheets (`BossPatternDataSheet.xlsx`, `SoundDataSheet.xlsx`, `WildHunter.csv`) or `DungeonTableLoader.luau` — handled in `TASK-175`.
- `VfxContractRules.defaultZone1VfxManifest()` (28), `bossPatternPhase2VfxManifest()` (6), `bossPatternPhase3VfxManifest()` (3).
- Any existing Phase 2/3 pattern behavior (`P065`, `P045`, `P041`, `P010`, `P001_*`, `P002`, `P015`, `P036`, `P047`) or `docs/HANDOFF.md`.

## 3. Specification & Data Contracts

> **Critical Sibling Dual-Import Rule**: Every `require` of a sibling pure module in `Shared/Rules/` MUST use:
> ```luau
> local loadModule = require :: any
> local Sibling = if script then require((script.Parent :: any).Sibling) else loadModule("./Sibling")
> ```
> Zero Roblox engine globals (`game`, `workspace`, `RunService`, `Players`, `os.time()`, `math.random()`, `task.wait()`). Always `--!strict` and immutable state returns (never mutate caller inputs).

---

### 3.1 `BossHazardRules.luau` — Swept Rotating Cone Extension
Extend `HazardSpec` with optional fields (all copied cleanly in `copyHazard`):
```luau
angularSpeedRadPerSec: number?,
sweepDir: number?, -- +1 (CW) or -1 (CCW); defaults to +1
sweptAngleRad: number?, -- accumulated rotation since hitStartTime (starts at 0)
innerSafeRadius: number?, -- optional safe inner band near boss body (r <= innerSafeRadius is safe)
hitCooldownSec: number?, -- per-user repeat hit cooldown for rotating cones (default 0.75)
lastHitAtByUser: { [number]: number }?,
```
In `BossHazardRules.step`:
- When `hazard.hitMode == "Swept"` and `hazard.geometry.shape == "Cone"` and `isFiniteNumber(hazard.angularSpeedRadPerSec)` and `(hazard.angularSpeedRadPerSec :: number) > 0`:
  - `prevAngle = hazard.sweptAngleRad or 0`
  - `dirSign = if hazard.sweepDir == -1 then -1 else 1`
  - `deltaAngle = (hazard.angularSpeedRadPerSec :: number) * elapsed * dirSign`
  - `nextAngle = prevAngle + deltaAngle`
  - Clamp total swept magnitude to `<= 2 * math.pi` (`if math.abs(nextAngle) > 2 * math.pi then nextAngle = dirSign * 2 * math.pi end`).
  - Store `hazard.sweptAngleRad = nextAngle`, `hazard.fired = true`.
  - Compute rotated unit direction `(rx, rz)` for `t ∈ { 0, 0.5, 1.0 }` using `angle = prevAngle + (nextAngle - prevAngle) * t`:
    - `c, s = math.cos(angle), math.sin(angle)`
    - `rx = baseDirX * c - baseDirZ * s`, `rz = baseDirX * s + baseDirZ * c`
  - Also update `hazard.geometry.angleRad = nextAngle` *(wait: DO NOT double-rotate if using `rx, rz`! Leave `hazard.geometry.angleRad = nil` and test `BossPatternStageRules.isPointInGeometry(originX, originZ, rx, rz, sample.x, sample.z, hazard.geometry)` directly!)*.
  - For each `sample` in `samples`:
    - Skip if `protectedBySafeArea(safeByGroup, hazard, sample)`.
    - If `innerSafeRadius ~= nil and innerSafeRadius > 0`: compute `distSq = (sample.x - originX)^2 + (sample.z - originZ)^2`; skip if `distSq <= innerSafeRadius * innerSafeRadius`.
    - Check cooldown: `cd = if positiveFinite(hazard.hitCooldownSec) then hazard.hitCooldownSec else 0.75`; skip if `lastHitAtByUser[uid] ~= nil and (now - lastHitAtByUser[uid]) < cd`.
    - If any of the 3 sub-step cones `(t = 0, 0.5, 1.0)` contains `(sample.x, sample.z)`:
      - Record `lastHitAtByUser[uid] = now` and `emitHit(events, hazard, uid)`.
- Keep existing `Swept` `ExpandingJumpRing` branch 100% untouched when `geometry.shape ~= "Cone"`.
- Also update `copyGeometry` in `BossHazardRules.luau` to preserve `invertHit`, `dangerOriginX`, `dangerOriginZ`, `dangerRadius` from `StageGeometry`.

---

### 3.2 `BossGimmickRules.luau` (NEW 100% Pure Luau)
Exported constants:
```luau
BossGimmickRules.P030_GROGGY_DURATION_SEC = 3.0
BossGimmickRules.P030_STUN_CONTRIBUTION_MULT = 2.0
BossGimmickRules.P051_FLOWER_SAFE_RADIUS = 16.0
BossGimmickRules.P051_FLOWER_SAFE_DURATION_SEC = 10.0
BossGimmickRules.P051_BOSS_CLEARANCE_PAD = 8.0
BossGimmickRules.P051_POISON_CLEARANCE_PAD = 6.0
BossGimmickRules.P051_ARENA_WALL_PAD = 12.0
BossGimmickRules.POISON_GROUP_ID = "P042_Poison"
```

Exported types:
```luau
export type GroggyBreakState = {
	castId: number,
	threshold: number,
	accumulated: number,
	broken: boolean,
	groggyDurationSec: number,
}

export type GroggyHitOutcome = {
	nextState: GroggyBreakState,
	triggeredBreak: boolean,
	cancelRemainingStages: boolean,
	groggyDurationSec: number,
}

export type ForbiddenCircle = {
	x: number,
	z: number,
	radius: number,
}

export type FlowerPlacementContext = {
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	bossX: number,
	bossZ: number,
	bossBodyRadius: number?,
	poisonZones: { ForbiddenCircle }?,
	count: number?,
	baseAngleRad: number?,
}

export type CleanseFlowerState = {
	flowerId: number,
	x: number,
	z: number,
	hp: number,
	maxHp: number,
	destroyed: boolean,
	expiresAt: number,
}

export type FlowerDamageOutcome = {
	nextFlower: CleanseFlowerState,
	destroyedNow: boolean,
	cleanseHazardSpec: BossHazardRules.HazardSpec?,
}
```

Required exported functions:
1. **`BossGimmickRules.createGroggyBreakState(castId: number, threshold: number, groggyDurationSec: number?): GroggyBreakState`**
   - Clamps `threshold` to `math.max(1, finiteOr(threshold, 1))` and `groggyDurationSec` to `positiveOr(groggyDurationSec, 3.0)`.
2. **`BossGimmickRules.recordGroggyDamage(state: GroggyBreakState, hpDamage: number, stunDamage: number?): GroggyHitOutcome`**
   - Immutable! If `state.broken == true`, return copy with `triggeredBreak = false, cancelRemainingStages = false, groggyDurationSec = 0`.
   - `gain = nonNegFinite(hpDamage) + nonNegFinite(stunDamage) * P030_STUN_CONTRIBUTION_MULT`.
   - `nextAccum = state.accumulated + gain`.
   - If `nextAccum >= state.threshold`: mark `broken = true`, return `triggeredBreak = true, cancelRemainingStages = true, groggyDurationSec = state.groggyDurationSec`.
   - Else return `triggeredBreak = false, cancelRemainingStages = false, groggyDurationSec = 0`.
3. **`BossGimmickRules.resolveFlowerPositions(ctx: FlowerPlacementContext): { { x: number, z: number } }`**
   - `desiredCount = math.clamp(math.floor(ctx.count or 1), 1, 3)`.
   - `maxR = math.max(10, ctx.arenaRadius - P051_ARENA_WALL_PAD)`.
   - `bossClear = math.max(4, ctx.bossBodyRadius or 6) + P051_BOSS_CLEARANCE_PAD`.
   - Candidate grid: iterate radii `{ math.min(28, maxR), math.min(44, maxR), math.min(maxR, 58) }` and 12 evenly spaced angles starting from `ctx.baseAngleRad or 0`.
   - Reject any candidate where:
     - `dist(cand, boss) < bossClear`, OR
     - for any `p` in `ctx.poisonZones`: `dist(cand, p) < math.max(0, p.radius) + P051_POISON_CLEARANCE_PAD`, OR
     - `dist(cand, alreadyPicked) < 18` (prevents stacked flowers when `count > 1`).
   - Pick up to `desiredCount` valid candidates.
   - **Emergency fallback** (if the entire arena is somehow blanketed in poison): pick the candidate at `r = math.min(44, maxR)` that **maximizes** minimum clearance from `(boss + poisonZones)` while still strictly keeping `dist(cand, boss) >= bossClear` — NEVER returns empty!
4. **`BossGimmickRules.createCleanseFlower(flowerId: number, x: number, z: number, maxHp: number, expiresAt: number): CleanseFlowerState`**
   - Clamps `maxHp = math.max(1, finiteOr(maxHp, 100))`.
5. **`BossGimmickRules.damageCleanseFlower(flower: CleanseFlowerState, damage: number, now: number, resetSeq: number, castId: number, floorY: number): FlowerDamageOutcome`**
   - Immutable! If `flower.destroyed` or `now > flower.expiresAt`: return unchanged with `destroyedNow = false, cleanseHazardSpec = nil`.
   - Subtract `nonNegFinite(damage)` from `hp`.
   - When `nextHp <= 0`: mark `destroyed = true`, `hp = 0`, and build `cleanseHazardSpec`:
     - `shape = "Circle"`, `radius = 16`, `isSafeArea = true`, `groupId = "P042_Poison"`, `hitMode = "Periodic"`, `defenseTag = "Gimmick"`, `damage = 0`, `originX = flower.x`, `originZ = flower.z`, `dirX = 0`, `dirZ = 1`, `floorY = floorY`, `startTime = now`, `hitStartTime = now`, `expiresAt = now + 10.0`, `tickIntervalSec = 1.0`, `persistOnCancel = true`.

---

### 3.3 `BossMultiStageRules.luau` — Phase 4A Patterns (`P023`, `P030`, `P042`, `P051`)
- Keep `isPhase2Pattern` & `isPhase3Pattern` unchanged!
- Add `BossMultiStageRules.isPhase4APattern(patternCode: string): boolean` (`P023`, `P030`, `P042`, `P051`) and include it in `BossMultiStageRules.isStructuredPattern(patternCode)`.
- Extend `CastPlanContext` with optional fields:
  - `sweepDir: number?` (`+1` CW / `-1` CCW for `P023`)
  - `groggyThreshold: number?` (for `P030`)
  - `poisonZones: { { x: number, z: number, radius: number } }?` (for `P051` flower placement)
  - `bossBodyRadius: number?`
- Extend `CastPlan` with optional fields:
  - `groggyBreakThreshold: number?`
  - `groggyBreakDurationSec: number?`
  - `flowerSpawns: { { x: number, z: number } }?`
- Build the 4 Phase 4A plans in `buildCastPlan`:
  1. **`P023`** *(B4F Boar — Short Charge + 360° Rotating Breath)*:
     - **Stage 1 (Short Charge)**: `Line` (`length = 22`, `width = 10`), `defenseTag = "Blockable"` *(Just Dodge bonus + future guard hook!)*, `hitMode = "Instant"`, `originRef = "BossStart"`.
       - `start = startTime`, `lock = startTime + 0.50 * ts`, `hitStart = startTime + 1.15 * ts`, `hitEnd = hitStart + 0.25 * ts`.
       - `damage = baseDamage * 1.15`, `impactType = "Knockback"`, `knockbackDist = 12`, `downDurationSec = 0`.
       - Clamp landing center inside `arenaRadius - 20` so Boar NEVER pins its back against the wall before rotating! Compute `landX, landZ` along `(dirX, dirZ)` by `18` studs clamped to `math.max(0, arenaRadius - 20)` from `(arenaCenterX, arenaCenterZ)`.
     - **Stage 2 (360° Rotating Cone Breath)**: `Cone` (`radius = 34`, `halfAngleDeg = 22`), `defenseTag = "Unblockable"`, `hitMode = "Swept"`, `originRef = "BossLanding"`, `originX = landX`, `originZ = landZ`.
       - `start = stage1.hitEndServerTime + 0.20 * ts`, `lock = start + 0.55 * ts` *(front-paw direction telegraph before rotation starts!)*, `hitStart = start + 1.35 * ts`, `hitEnd = hitStart + 4.80` *(fixed `4.80s` for `2*pi` rad → `angularSpeed = 2*pi / 4.80 ≈ 1.309 rad/s`!)*.
       - Walkability check: at `r = 12` studs, `r * omega = 12 * 1.309 = 15.7 < 16` (`WalkSpeed = 16`) AND `innerSafeRadius = 10` studs provides an inner safe band around the boss body! Never compressed under Enrage so `r * omega < 16` ALWAYS holds!
       - `spawnsHazardSpec`: `Swept` `Cone` (`radius = 34`, `halfAngleDeg = 22`, `angularSpeedRadPerSec = (2 * math.pi) / 4.80`, `sweepDir = if ctx.sweepDir == -1 then -1 else 1`, `innerSafeRadius = 10`, `hitCooldownSec = 0.75`, `persistOnCancel = false`, `damage = baseDamage * 0.90`, `hitStartTime = hitStart`, `expiresAt = hitEnd`).
       - `damage = baseDamage * 0.90`, `impactType = "Knockback"`, `knockbackDist = 10`, `downDurationSec = 0`.
     - Enforce `applyHitStartGaps(stages, MIN_MANDATORY_DODGE_GAP_SEC)`.
     - Damage states: `castDamageState = "HyperArmor"`, `activeDamageState = "SuperArmorHard"`, `recoveryDamageState = "Vulnerable"`.
     - `recoveryEnd = stage2.hitEndServerTime + 1.50 * ts`.
  2. **`P030`** *(B4F Boar — 6-Slice Pizza + Groggy Break)*:
     - 1 `Pizza` stage (`sliceCount = 6`, `radius = 42`, `activeMask = { [1] = false, [2] = true, [3] = true, [4] = false, [5] = true, [6] = true }`, `angleRad = -math.pi / 6`)!
       - **CRITICAL HEAD/TAIL ALIGNMENT**: With `angleRad = -math.pi / 6`, Slice 1 (`false`, SAFE) is centered directly on `0°` (**Boss Head / Front**) and Slice 4 (`false`, SAFE) is centered directly on `180°` (**Boss Tail / Rear**) — so melee players can safely attack Head OR Tail while charging Groggy break!
     - `originRef = "ArenaCenter"`, `originX = centerX`, `originZ = centerZ`, `defenseTag = "Unblockable"`, `hitMode = "Instant"`.
     - `start = startTime`, `lock = startTime + 0.50 * ts`, `hitStart = startTime + 3.20 * ts` *(generous charge window for Groggy break OR moving to Head/Tail safe slice!)*, `hitEnd = hitStart + 0.25 * ts`.
     - `damage = baseDamage * 1.65`, `impactType = "Knockdown"`, `knockbackDist = 18`, `downDurationSec = 1.4`.
     - Damage states: `castDamageState = "GroggyExpose"`, `activeDamageState = "SuperArmorHard"`, `recoveryDamageState = "Vulnerable"`.
     - `plan.groggyBreakThreshold = ctx.groggyThreshold or math.max(100, ctx.baseDamage * 8)`.
     - `plan.groggyBreakDurationSec = BossGimmickRules.P030_GROGGY_DURATION_SEC` (`3.0s`, fits Greatsword `Charge3` `2.41s`).
     - `recoveryEnd = hitEnd + 1.50 * ts`.
  3. **`P042`** *(B5F Crocodile — Toxic Puddle Drop, Outer Drop-Off, Up to 2 Random Sub-Targets)*:
     - Targets: take up to `2` entries from `ctx.targetPositions` (sorted by `userId` asc; if `N = 1`, targets that 1 solo player cleanly; if empty, falls back to `{ x = ctx.originX, z = ctx.originZ }`).
     - For each target `i`:
       - Stage `Circle` (`radius = 12`), `originRef = "TargetPos"`, `originX = t.x`, `originZ = t.z`, `defenseTag = "Unblockable"`, `hitMode = "Instant"`.
       - `start = startTime`, `lock = startTime + 1.40 * ts` *(gives players time to run to the arena rim to drop poison out of the way!)*, `hitStart = lock + 0.80` *(fixed `0.80s` post-lock escape grace!)*, `hitEnd = hitStart + 0.20 * ts`.
       - `spawnsHazardSpec`: `Periodic` `Circle` (`radius = 12`, `groupId = "P042_Poison"`, `dedupeGroup = "P042_PoisonTick"`, `tickIntervalSec = 0.50`, `persistOnCancel = true`, `damage = baseDamage * 0.35`, `hitStartTime = hitStart`, `expiresAt = hitStart + 12.0`).
       - `damage = baseDamage * 1.05`, `impactType = "Knockback"`, `knockbackDist = 10`, `downDurationSec = 0`, `dedupeGroup = "P042_Drop"`.
     - Damage states: `HyperArmor / HyperArmor / Vulnerable`.
     - `recoveryEnd = last.hitEndServerTime + 1.35 * ts`.
  4. **`P051`** *(B5F Crocodile — Cleanse Flower Spawn + 4-Hit Clockwise Sequential Cones)*:
     - Resolve `flowerSpawns = BossGimmickRules.resolveFlowerPositions({ arenaCenterX = centerX, arenaCenterZ = centerZ, arenaRadius = arenaRadius, bossX = ctx.originX, bossZ = ctx.originZ, bossBodyRadius = ctx.bossBodyRadius, poisonZones = ctx.poisonZones, count = 1, baseAngleRad = math.atan2(dirZ, dirX) })`.
     - Attach `plan.flowerSpawns = flowerSpawns`.
     - 4 sequential clockwise `Cone` stages (`radius = 28`, `halfAngleDeg = 55`, `originRef = "BossStart"`, `defenseTag = "Unblockable"`, `hitMode = "Instant"`):
       - Initial delay for Stage 1 = `2.60s` *(gives players time to break the flower & return safely!)*, then `+1.45s` per slash (`2.60, 4.05, 5.50, 6.95`), each rotated clockwise by `+90°` (`(i - 1) * math.pi / 2`) from `(dirX, dirZ)`.
       - `stageStart = math.max(startTime, hitStart - 1.10 * ts)`, `lockAt = hitStart - 0.55 * ts`, `hitEnd = hitStart + 0.20 * ts`.
       - Stage 1..3: `Knockback (10)`, Stage 4: `Knockdown (16, 1.2s)`, `damage = baseDamage * 1.20`.
       - Pass through `applyHitStartGaps(stages, BossMultiStageRules.MIN_MANDATORY_DODGE_GAP_SEC)` (`>= 1.30s` under Enrage!).
     - Damage states: `HyperArmor / HyperArmor / Vulnerable`.
     - `recoveryEnd = last.hitEndServerTime + 1.60 * ts`.

---

### 3.4 `VfxContractRules.luau` — Phase 4A VFX Manifest
- **DO NOT** modify `defaultZone1VfxManifest()` (28), `bossPatternPhase2VfxManifest()` (6), or `bossPatternPhase3VfxManifest()` (3).
- Add **`VfxContractRules.bossPatternPhase4AVfxManifest(): { VfxManifestEntry }`** returning 4 entries:
  1. `VFX_Telegraph_Pizza` (`"Telegraph"`, `essential = true`, `1.5`, `0`)
  2. `VFX_Telegraph_SafeArea` (`"Telegraph"`, `essential = true`, `2.0`, `0`)
  3. `VFX_Boss_BeamStream` (`"Telegraph"`, `essential = true`, `4.8`, `0.10`)
  4. `VFX_Boss_StateGroggy` (`"CombatHit"`, `essential = true`, `3.0`, `0.10`)

## 4. Edge Cases & Required Sim Scenarios (`tests/sim/BossPhase4ASim.spec.luau`)
1. **`P023` Rotating Breath Walkability & Wall Safety**:
   - Stage 1 is `Blockable` (Just Dodge bonus eligible!), landing center is clamped `<= arenaRadius - 20` (zero wall-pinning).
   - Stage 2 `Swept` Cone rotates full `2*pi` at `omega = 2*pi/4.80` (`12 * omega < 16` walkable!), hits a stationary player in path once per `0.75s` cooldown, NEVER hits a player inside `innerSafeRadius <= 10`, and NEVER hits a player walking smoothly along the safe side!
   - Non-re-aiming: rotating cone angle advances deterministically regardless of player movement.
2. **`P030` Pizza Safe Slices & Groggy Break**:
   - At `angle = 0°` (Head) and `180°` (Tail), `isPointInGeometry` returns `false` (SAFE!); at `±60°` / `±120°`, returns `true` (HIT!).
   - Reaching `groggyBreakThreshold` via `BossGimmickRules.recordGroggyDamage` triggers `triggeredBreak = true`, `cancelRemainingStages = true`, and `groggyDurationSec = 3.0 > 2.41` (Greatsword `Charge3`) — and subsequent hits do NOT double-trigger!
3. **`P042` Poison Drop & `P051` Cleanse Flower Synergy**:
   - Solo (`N = 1`) drops 1 toxic puddle; 4P drops at most 2 toxic puddles; each puddle persists `12.0s` (`persistOnCancel = true`) ticking every `0.50s` with `dedupeGroup = "P042_PoisonTick"` (overlapping puddles deal 1 tick per player, not 2!).
   - `BossGimmickRules.resolveFlowerPositions` NEVER places a flower under the boss (`dist >= bossRadius + 8`) or on top of any `P042` poison puddle (`dist >= poisonRadius + 6`), even when multiple poison puddles exist.
   - Destroying the flower spawns a `SafeArea` (`groupId = "P042_Poison"`, `r = 16`, `10s`) via `BossHazardRules.reserveGroup` — standing inside that `SafeArea` reduces `P042` poison ticks to **0**!
   - `P051`'s 4 clockwise slashes maintain `>= 1.30s` gaps even at `speedMult = 1.5`, with `>= 2.60s` initial delay on normal speed (`>= 1.73s` under 1.5x) so players return safely after cleansing.
4. **Hazard 24-Cap Safety**: reserving a `SafeArea` + attack group at `24/24` hazards fails atomically (zero invisible unavoidable damage).

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/BossGimmickRules.spec.luau` covers `P030` groggy break (idempotent single trigger, stun multiplier, NaN/negative guards) and `P051` flower placement (boss/poison avoidance, wall clamp, emergency fallback, destruction -> `SafeArea` spec).
- [ ] `tests/unit/BossHazardRules.spec.luau` covers `Swept` rotating Cone (CW/CCW, inner safe band, per-user cooldown, SafeArea protection, `2*pi` clamp) without regressing existing `Instant`/`Swept` Ring/`Periodic` tests.
- [ ] `tests/unit/BossMultiStageRules.spec.luau` covers `P023`, `P030`, `P042`, `P051`, `isPhase4APattern`, and `isStructuredPattern`.
- [ ] `tests/unit/VfxContractRules.spec.luau` verifies `bossPatternPhase4AVfxManifest()` (4 entries) while Zone 1 (28), Phase 2 (6), and Phase 3 (3) remain unchanged.
- [ ] `tests/sim/BossPhase4ASim.spec.luau` deterministically simulates all §4 scenarios (1P & 4P, Enrage `1.5x`, `P023`/`P030`/`P042`/`P051` end-to-end).
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Handoff Prompt (Copy & Paste into Cursor)
> **Recommended Cursor Model**: **`Grok 4.7 High`** *(if verification fails after 1 retry, stop and hand back to Antigravity `Gemini Neon`)*
```text
Read docs/tasks/TASK-174.md and implement strictly within its Scope & Files and Data Contracts.
Follow AGENTS.md: 100% pure Luau with dual-import for sibling modules in Shared/Rules/, --!strict, no Roblox engine globals, and immutable state returns.
Do NOT modify anything listed under Out of Scope (especially do not touch DungeonRuntimeDomain, any Server/Client Adapters, Excel/CSV tables, existing Phase 2/3 patterns, Zone 1/Phase 2/Phase 3 VFX manifests, or docs/HANDOFF.md).
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-174.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
