# TASK-180: Phase 4D — Pure Luau Rules for B10F Rhino (`P062`/`P038`), B11F Bear (`P028`/`P032`) & B12F Dragon (`P034`/`P008`/`P014`)

- **Owner**: Cursor (`Grok 4.7 High`) / Antigravity (Spec & Review)
- **Recommended Model**: Cursor **`Grok 4.7 High`** *(100% pure-Luau rules, exact state machines & timing formulas, and deterministic Lune unit/sim tests)*
- **Fallback Escalation**: Escalate to **Antigravity (`Gemini Neon`)** directly if `Grok 4.7 High` fails verification after 1 retry.
- **Depends On**: `TASK-178`, `TASK-179` (`DONE`)
- **Status**: DONE (`verify.ps1` exit 0; 997/997 tests, 107 files)
- **Pillar**: BossAction

## 1. Goal
Build the 100% pure-Luau foundation for **Phase 4D** of [BOSS_PATTERN_AND_AGGRO_DESIGN.md](../BOSS_PATTERN_AND_AGGRO_DESIGN.md) (**B10F Lava Rhino `110`**: `P062`/`P038`, **B11F Flame Bear `111`**: `P028`/`P032`, **B12F Flame Dragon `112`**: `P034`/`P008`/`P014`):
1. Extend `BossGimmickRules.luau` with:
   - **`P062` Safe V-Angle Resolver (`resolveSafeVAngle`)**: ensures the safe wedge always faces inward toward arena center (never pointing into the outer wall).
   - **`P028` Chain Tether State Machine (`createChainTether`, `stepChainTether`)**: `N >= 2` uses `"PlayerLink"` (break by separating `>= 28` studs); Solo `N = 1` uses `"BossTether"` (stay within `<= 16` studs of boss); immediately dissolves on any participant death.
   - **`P034` Hit-Count White Spear Barrier (`createSpearBarrier`, `recordSpearHit`)**: total required hits `= 6 * clamp(playerCount, 1, 4)` (`hitWeight` clamped `>= 1` for heavy swings); breaking within `6.0s` cancels blast and opens a `3.0s` stun/groggy counter window.
   - **`P008` Gaze Direction Check (`evaluateGazeCheck`)**: `"LookAway"` (Red orb — pass if facing dot `<= 0.25`) vs `"LookAt"` (Blue orb — pass if facing dot `>= 0.25`).
   - **`P014` Safe Dome Geometry & Reach Check (`createSafeDome`, `isInsideSafeDome`)**: places a `radius = 12.0` cyan dome reachable by all living players within the `4.5s` charge window (`walkSpeed * (4.5 - 0.5) = 64` studs).
2. Extend `BossMultiStageRules.luau` with Phase 4D structured plans (`P062`, `P038`, `P028`, `P032`, `P034`, `P008`, `P014`, plus `isPhase4DPattern` included in `isStructuredPattern`) and `VfxContractRules.luau` with `bossPatternPhase4DVfxManifest()` (4 entries).
3. Add complete Lune unit tests and `tests/sim/BossPhase4DSim.spec.luau` covering all 7 patterns (Solo `N=1` & Party `N=3`, Enrage `1.5x`).

## 2. Scope & Files
### Create / Modify
- **Modify** `src/ReplicatedStorage/Shared/Rules/BossGimmickRules.luau`
- **Modify** `src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau`
- **Modify** `src/ReplicatedStorage/Shared/Rules/VfxContractRules.luau`
- **Create** `tests/sim/BossPhase4DSim.spec.luau`
- **Modify** `tests/unit/BossGimmickRules.spec.luau`
- **Modify** `tests/unit/BossMultiStageRules.spec.luau`
- **Modify** `tests/unit/VfxContractRules.spec.luau`

### Out of Scope (Do NOT touch)
- `BossHazardRules.luau`, `BossPatternStageRules.luau`, `BossAggroRules.luau`, `BossCombatFSM.luau`.
- `DungeonRuntimeDomain.luau` or any Server/Client Adapters (`DungeonRuntimeAdapter.luau`, `CombatRuntimeAdapter.luau`, `BossTelegraphController.luau`, `DungeonHudController.client.luau`, `VfxManager.luau`) — handled in `TASK-181`.
- Any Excel/CSV tables (`BossPatternDataSheet.xlsx`, `SoundDataSheet.xlsx`, `WildHunter.csv`) or `DungeonTableLoader.luau` — handled in `TASK-181`.
- `VfxContractRules.defaultZone1VfxManifest()` (28), `bossPatternPhase2VfxManifest()` (6), `bossPatternPhase3VfxManifest()` (3), `bossPatternPhase4AVfxManifest()` (4), `bossPatternPhase4BVfxManifest()` (3), `bossPatternPhase4CVfxManifest()` (4).
- Any existing Phase 2/3/4A/4B/4C patterns or `docs/HANDOFF.md`.

## 3. Specification & Data Contracts

> **Critical Sibling Dual-Import Rule**: Every `require` of a sibling pure module in `Shared/Rules/` MUST use:
> ```luau
> local loadModule = require :: any
> local Sibling = if script then require((script.Parent :: any).Sibling) else loadModule("./Sibling")
> ```
> Zero Roblox engine globals. Always `--!strict` and immutable state returns (never mutate caller inputs).

---

### 3.1 `BossGimmickRules.luau` Extensions (Phase 4D)
Add exported constants (keep all Phase 4A/4B/4C constants untouched):
```luau
BossGimmickRules.P028_DURATION_SEC = 4.5
BossGimmickRules.P028_PLAYER_BREAK_DIST = 28.0
BossGimmickRules.P028_BOSS_MAX_DIST = 16.0
BossGimmickRules.P032_RETURN_DELAY_SEC = 2.0
BossGimmickRules.P034_HITS_PER_PLAYER = 6
BossGimmickRules.P034_DURATION_SEC = 6.0
BossGimmickRules.P034_BREAK_STUN_SEC = 3.0
BossGimmickRules.P008_GAZE_DOT_THRESHOLD = 0.25
BossGimmickRules.P014_CHARGE_DURATION_SEC = 4.5
BossGimmickRules.P014_DOME_RADIUS = 12.0
```

Add exported types:
```luau
export type ChainTetherMode = "PlayerLink" | "BossTether"

export type ChainTetherState = {
	tetherId: number,
	mode: ChainTetherMode,
	userIdA: number,
	userIdB: number?, -- nil when mode == "BossTether"
	expiresAt: number,
	resolved: boolean,
	brokenCleanly: boolean,
}

export type ChainStepResult = {
	nextTether: ChainTetherState,
	dissolvedNow: boolean,
	penaltyUserIds: { number },
}

export type SpearBarrierState = {
	castId: number,
	hitsRequired: number,
	hitsLanded: number,
	expiresAt: number,
	broken: boolean,
}

export type SpearHitOutcome = {
	nextBarrier: SpearBarrierState,
	brokenNow: boolean,
	cancelBlast: boolean,
	stunDurationSec: number,
}

export type GazeMode = "LookAway" | "LookAt"

export type SafeDomeState = {
	x: number,
	z: number,
	radius: number,
	expiresAt: number,
}
```

Required new exported functions:
1. **`BossGimmickRules.resolveSafeVAngle(bossX: number, bossZ: number, centerX: number, centerZ: number, arenaRadius: number, candidateAngleRad: number): number`**
   - Projects `(bossX + cos(a) * 24, bossZ + sin(a) * 24)` from `(centerX, centerZ)`.
   - If that point is within `arenaRadius - 10`, returns `candidateAngleRad` unchanged; otherwise returns `math.atan2(centerZ - bossZ, centerX - bossX)` so the V safe wedge always opens toward the arena interior.
2. **`BossGimmickRules.createChainTether(tetherId: number, userIds: { number }, expiresAt: number): ChainTetherState`**
   - If `#userIds >= 2`: `mode = "PlayerLink"`, `userIdA = userIds[1]`, `userIdB = userIds[2]`.
   - Else (Solo `N = 1` or empty): `mode = "BossTether"`, `userIdA = userIds[1] or 0`, `userIdB = nil`.
3. **`BossGimmickRules.stepChainTether(tether: ChainTetherState, bossX: number, bossZ: number, playersById: { [number]: { x: number, z: number, alive: boolean? } }, now: number): ChainStepResult`**
   - Immutable! If `tether.resolved`: return copy unchanged with `dissolvedNow = false, penaltyUserIds = {}`.
   - If `pA == nil or pA.alive == false` or (`mode == "PlayerLink"` and `(pB == nil or pB.alive == false)`): immediately set `resolved = true, brokenCleanly = true`, return `dissolvedNow = true, penaltyUserIds = {}` *(no death-cascade penalty!)*.
   - For `"PlayerLink"`: compute distance between `pA` and `pB`. If `dist >= P028_PLAYER_BREAK_DIST (28.0)`: set `resolved = true, brokenCleanly = true`, return `dissolvedNow = true, penaltyUserIds = {}`. If `now >= tether.expiresAt`: set `resolved = true, brokenCleanly = false`, return `dissolvedNow = true, penaltyUserIds = { userIdA, userIdB }`.
   - For `"BossTether"`: compute distance between `pA` and `(bossX, bossZ)`. If `now >= tether.expiresAt`: set `resolved = true`; if `dist <= P028_BOSS_MAX_DIST (16.0)` then `brokenCleanly = true, penaltyUserIds = {}` else `brokenCleanly = false, penaltyUserIds = { userIdA }`.
4. **`BossGimmickRules.createSpearBarrier(castId: number, playerCount: number, expiresAt: number): SpearBarrierState`**
   - `hitsRequired = P034_HITS_PER_PLAYER * math.clamp(math.floor(finiteOr(playerCount, 1)), 1, 4)` (`6 * N`).
5. **`BossGimmickRules.recordSpearHit(barrier: SpearBarrierState, hitWeight: number, now: number): SpearHitOutcome`**
   - Immutable! If `barrier.broken` or `now > barrier.expiresAt`: return copy unchanged (`brokenNow = false, cancelBlast = false, stunDurationSec = 0`).
   - Add `math.max(1, math.floor(finiteOr(hitWeight, 1)))` to `hitsLanded`.
   - If `hitsLanded >= hitsRequired`: set `broken = true`, return `brokenNow = true, cancelBlast = true, stunDurationSec = P034_BREAK_STUN_SEC (3.0)`.
6. **`BossGimmickRules.evaluateGazeCheck(mode: GazeMode, playerLookX: number, playerLookZ: number, playerX: number, playerZ: number, bossX: number, bossZ: number): boolean`**
   - Normalizes `(playerLookX, playerLookZ)` and `(bossX - playerX, bossZ - playerZ)`. Computes `dot`.
   - If `mode == "LookAway"`: returns `dot <= P008_GAZE_DOT_THRESHOLD (0.25)`.
   - If `mode == "LookAt"`: returns `dot >= P008_GAZE_DOT_THRESHOLD (0.25)`.
7. **`BossGimmickRules.createSafeDome(bossX: number, bossZ: number, centerX: number, centerZ: number, arenaRadius: number, expiresAt: number): SafeDomeState`**
   - Places dome halfway between `(bossX, bossZ)` and `(centerX, centerZ)` offset laterally by `18` studs, clamped within `math.max(8, arenaRadius - P014_DOME_RADIUS - 6)` from `(centerX, centerZ)` so every living player can reach it in `< 4.0s`.
8. **`BossGimmickRules.isInsideSafeDome(dome: SafeDomeState?, px: number, pz: number): boolean`**
   - Returns `true` if `dome ~= nil` and `hypot(px - dome.x, pz - dome.z) <= dome.radius`.

---

### 3.2 `BossMultiStageRules.luau` — Phase 4D Patterns (`P062`, `P038`, `P028`, `P032`, `P034`, `P008`, `P014`)
- Keep `isPhase2Pattern`, `isPhase3Pattern`, `isPhase4APattern`, `isPhase4BPattern`, `isPhase4CPattern` unchanged!
- Add `BossMultiStageRules.isPhase4DPattern(patternCode: string): boolean` (`P062`, `P038`, `P028`, `P032`, `P034`, `P008`, `P014`) and include it in `BossMultiStageRules.isStructuredPattern(patternCode)`.
- Extend `CastPlanContext` with optional fields:
  - `gazeMode: BossGimmickRules.GazeMode?` (for `P008`, default `"LookAway"`)
- Extend `CastPlan` with optional fields:
  - `chainTetherSpawn: { userIds: { number }, expiresAt: number }?` (`P028`)
  - `spearBarrierSpawn: { hitsRequired: number, expiresAt: number }?` (`P034`)
  - `gazeCheck: { mode: BossGimmickRules.GazeMode, checkAtServerTime: number }?` (`P008`)
  - `safeDomeSpawn: BossGimmickRules.SafeDomeState?` (`P014`, `P038`)
- Build the 7 Phase 4D patterns in `buildCastPlan`:
  1. **`P062`** *(B10F Rhino — Jekyll Charge + V-Safe Wedge)*:
     - Stage 1: `Line` (`length = 34`, `width = 12`, `originRef = "BossStart"`, `defenseTag = "Unblockable"`, `hitMode = "Instant"`, `start = startTime`, `lock = startTime + 0.50 * ts`, `hitStart = lock + math.max(0.80, 0.85 * ts)`, `hitEnd = hitStart + 0.20 * ts`, `damage = baseDamage * 1.25`, `Knockback (12)`).
     - Stage 2: `Pizza` (`sliceCount = 6`, `activeMask = 0x3E` — slice 0 is the safe V wedge!, `radius = 40`, `startAngleRad = BossGimmickRules.resolveSafeVAngle(...)`), `originRef = "BossStart"`, `defenseTag = "Unblockable"`, `hitMode = "Instant"`, `start = stage1.hitStartServerTime - 0.15 * ts`, `lock = stage1.hitEndServerTime`, `hitStart = stage1.hitStartServerTime + 1.45 * ts`, `hitEnd = hitStart + 0.25 * ts`, `damage = baseDamage * 1.55`, `Knockdown (16, 1.2s)`.
     - Apply `applyHitStartGaps(stages, MIN_MANDATORY_DODGE_GAP_SEC)`. `HyperArmor / HyperArmor / Vulnerable`, `recoveryEnd = stage2.hitEnd + 1.50 * ts`.
  2. **`P038`** *(B10F Rhino — 3 Red + 1 Blue Safe Orb & Sweeping Laser)*:
     - Compute `safeDome = BossGimmickRules.createSafeDome(ctx.originX, ctx.originZ, centerX, centerZ, arenaRadius, startTime + 4.4)`. Attach `plan.safeDomeSpawn = safeDome`.
     - 2 sweep `Cone` stages (`radius = 46`, `halfAngleDeg = 45`, `originRef = "BossStart"`, `defenseTag = "Unblockable"`, `hitMode = "Instant"`):
       - Stage 1 (`start = startTime`, `lock = startTime + 0.80`, `hitStart = startTime + 1.65`, `hitEnd = hitStart + 0.30 * ts`, `damage = baseDamage * 1.35`, `Knockback (12)`).
       - Stage 2 (return sweep, `dir = (-dirX, -dirZ)`, `start = stage1.hitStartServerTime`, `lock = stage1.hitEndServerTime`, `hitStart = stage1.hitStartServerTime + 1.45 * ts`, `hitEnd = hitStart + 0.30 * ts`, `damage = baseDamage * 1.45`, `Knockdown (14, 1.1s)`).
     - Apply `applyHitStartGaps(stages, MIN_MANDATORY_DODGE_GAP_SEC)`. `HyperArmor / SuperArmorHard / Vulnerable`, `recoveryEnd = stage2.hitEnd + 1.50 * ts`.
  3. **`P028`** *(B11F Bear — Chain Tether, PlayerLink / Solo BossTether)*:
     - Collect living `userIds` from `ctx.targetPositions` (sorted, up to 2).
     - `expiresAt = startTime + BossGimmickRules.P028_DURATION_SEC` *(fixed `4.5s`!)*.
     - Attach `plan.chainTetherSpawn = { userIds = userIds, expiresAt = expiresAt }`.
     - 1 warning pulse `Circle` (`radius = 16`, `defenseTag = "Gimmick"`, `hitMode = "Instant"`, `damage = 0`, `start = startTime`, `lock = startTime + 0.40 * ts`, `hitStart = startTime + 0.80 * ts`, `hitEnd = hitStart + 0.20 * ts`).
     - `HyperArmor / HyperArmor / Vulnerable`, `recoveryEnd = expiresAt + 1.20 * ts`.
  4. **`P032`** *(B11F Bear — Boomerang Dumbbell Outbound -> 2.0s Vuln Wait -> Return)*:
     - 3 outbound `Line` stages at angles `-60°, 0°, +60°` relative to `(dirX, dirZ)` (`length = 44`, `width = 7`, `defenseTag = "Unblockable"`, `hitMode = "Instant"`, `start = startTime`, `lock = startTime + 0.55 * ts`, `hitStart = lock + math.max(0.80, 0.85 * ts)`, `hitEnd = hitStart + 0.20 * ts`, `damage = baseDamage * 1.15`, `dedupeKey = "P032_Out"`).
     - 3 return `Line` stages along the same 3 corridors at `hitStart = outHitStart + BossGimmickRules.P032_RETURN_DELAY_SEC` *(fixed `2.0s` wait so boss stays `Vulnerable` in between!)*, `damage = baseDamage * 1.35`, `dedupeKey = "P032_Ret"`.
     - `HyperArmor / Vulnerable / Vulnerable`, `recoveryEnd = retHitEnd + 1.50 * ts`.
  5. **`P034`** *(B12F Dragon — White Spear Hit-Count Barrier `6 * N`)*:
     - `playerCount = math.max(1, #(ctx.targetPositions or {}))`, `expiresAt = startTime + BossGimmickRules.P034_DURATION_SEC` *(fixed `6.0s`, never compressed!)*.
     - Attach `plan.spearBarrierSpawn = { hitsRequired = BossGimmickRules.P034_HITS_PER_PLAYER * math.clamp(playerCount, 1, 4), expiresAt = expiresAt }`.
     - `invulnWindowStartServerTime = startTime + 0.40`, `invulnWindowEndServerTime = expiresAt`.
     - 1 detonation `Circle` (`radius = maxArenaReach`, `originRef = "ArenaCenter"`, `originX = centerX`, `originZ = centerZ`, `defenseTag = "Gimmick"`, `hitMode = "Instant"`, `start = startTime`, `lock = startTime + 0.40`, `hitStart = expiresAt`, `hitEnd = expiresAt + 0.30`, `damage = baseDamage * 2.10`, `Knockdown (20, 1.4s)`).
     - `SuperArmorHard / Invulnerable / Vulnerable`, `recoveryEnd = expiresAt + 2.00 * ts`.
  6. **`P008`** *(B12F Dragon — Red/Blue Orb Gaze Flash)*:
     - `mode = ctx.gazeMode or "LookAway"`, `checkAt = startTime + 2.0` *(fixed `2.0s` read time!)*.
     - Attach `plan.gazeCheck = { mode = mode, checkAtServerTime = checkAt }`.
     - 1 flash `Circle` (`radius = maxArenaReach`, `originRef = "BossStart"`, `defenseTag = "Gimmick"`, `hitMode = "Instant"`, `start = startTime`, `lock = startTime + 0.40`, `hitStart = checkAt`, `hitEnd = checkAt + 0.25`, `damage = baseDamage * 1.40`, `Knockback (14)`).
     - `HyperArmor / SuperArmorHard / Vulnerable`, `recoveryEnd = checkAt + 1.60 * ts`.
  7. **`P014`** *(B12F Dragon — Wipe Breath & Timed Safe Dome)*:
     - `chargeEnd = startTime + BossGimmickRules.P014_CHARGE_DURATION_SEC` *(fixed `4.5s`, never compressed!)*.
     - `safeDome = BossGimmickRules.createSafeDome(ctx.originX, ctx.originZ, centerX, centerZ, arenaRadius, chargeEnd + 0.6)`. Attach `plan.safeDomeSpawn = safeDome`.
     - `invulnWindowStartServerTime = startTime + 0.40`, `invulnWindowEndServerTime = chargeEnd`.
     - 1 full-arena breath `Circle` (`radius = maxArenaReach`, `originRef = "ArenaCenter"`, `originX = centerX`, `originZ = centerZ`, `defenseTag = "Gimmick"`, `hitMode = "Instant"`, `start = startTime`, `lock = startTime + 0.50`, `hitStart = chargeEnd`, `hitEnd = chargeEnd + 0.35`, `damage = baseDamage * 2.30`, `Knockdown (22, 1.5s)`).
     - `SuperArmorHard / Invulnerable / Vulnerable`, `recoveryEnd = chargeEnd + 2.20 * ts`.

---

### 3.3 `VfxContractRules.luau` — Phase 4D VFX Manifest
- **DO NOT** modify Zone 1 (28), Phase 2 (6), Phase 3 (3), Phase 4A (4), Phase 4B (3), or Phase 4C (4) manifests.
- Add **`VfxContractRules.bossPatternPhase4DVfxManifest(): { VfxManifestEntry }`** returning 4 entries:
  1. `VFX_Boss_ChainTether` (`"World"`, `essential = true`, `4.5`, `0.10`)
  2. `VFX_Boss_SpearBarrier` (`"World"`, `essential = true`, `6.0`, `0.10`)
  3. `VFX_Boss_GazeFlash` (`"Telegraph"`, `essential = true`, `2.2`, `0.10`)
  4. `VFX_Boss_SafeDome` (`"Telegraph"`, `essential = true`, `4.8`, `0.10`)

## 4. Edge Cases & Required Sim Scenarios (`tests/sim/BossPhase4DSim.spec.luau`)
1. **B10F (`P062` & `P038`)**:
   - `P062` near outer wall redirects V-safe slice inward toward arena center; `stage2.hitStart - stage1.hitStart >= 1.30s` at `speedMult = 1.5`.
   - `P038` spawns `safeDomeSpawn` inside arena bounds and keeps `>= 1.30s` sweep gap.
2. **B11F (`P028` & `P032`)**:
   - `P028` 2P `"PlayerLink"` breaks cleanly at `dist >= 28`, dissolves cleanly with `0` penalty when 1 player dies, and Solo `N=1` `"BossTether"` passes when `dist <= 16`.
   - `P032` outbound → `2.0s` fixed delay (boss `activeDamageState == "Vulnerable"`) → return with 3 deduped corridors.
3. **B12F (`P034`, `P008`, `P014`)**:
   - `P034` scales `hitsRequired = 6 * N` (`N=1 -> 6`, `N=3 -> 18`), heavy hits (`hitWeight = 2`) break faster and open `3.0s` stun (`cancelBlast = true`), and `isBackToBackDowntimeBlocked("P034", "P014") == true`.
   - `P008` `"LookAway"` passes when facing away (`dot <= 0.25`) and fails facing boss; `"LookAt"` passes facing boss (`dot >= 0.25`).
   - `P014` keeps fixed `4.5s` charge even under Enrage `1.5x` and `isInsideSafeDome` protects players inside the `radius = 12.0` dome.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossGimmickRules.spec.luau` covers all Phase 4D functions + keeps all Phase 4A/4B/4C tests green.
- [x] `tests/unit/BossMultiStageRules.spec.luau` covers all 7 Phase 4D patterns, `isPhase4DPattern`, and `isStructuredPattern`.
- [x] `tests/unit/VfxContractRules.spec.luau` verifies `bossPatternPhase4DVfxManifest()` (4 entries) while all prior manifests remain unchanged.
- [x] `tests/sim/BossPhase4DSim.spec.luau` deterministically simulates all §4 scenarios (1P & 3P, Enrage `1.5x`).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content checks + all `lune` tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Handoff Prompt (Copy & Paste into Cursor)
> **Recommended Cursor Model**: **`Grok 4.7 High`** *(if verification fails after 1 retry, stop and hand back to Antigravity `Gemini Neon`)*
```text
Read docs/tasks/TASK-180.md and implement strictly within its Scope & Files and Data Contracts.
Follow AGENTS.md: 100% pure Luau with dual-import for sibling modules in Shared/Rules/, --!strict, no Roblox engine globals, and immutable state returns.
Do NOT modify anything listed under Out of Scope (especially do not touch BossHazardRules, BossPatternStageRules, DungeonRuntimeDomain, any Server/Client Adapters, Excel/CSV tables, existing Phase 2/3/4A/4B/4C patterns, existing VFX manifests, or docs/HANDOFF.md).
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-180.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
