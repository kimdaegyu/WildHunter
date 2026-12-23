# TASK-178: Phase 4C — Pure Luau Rules for B8F Tiger (`P046`/`P059`) & B9F Lion (`P044`/`P054`), Reflect/Airborne Windows & Stone Prison Gimmick

- **Owner**: Cursor (`Grok 4.7 High`) / Antigravity (Spec & Review)
- **Recommended Model**: Cursor **`Grok 4.7 High`** *(100% pure-Luau rules, exact state machines & timing formulas, and deterministic Lune unit/sim tests)*
- **Fallback Escalation**: Escalate to **Antigravity (`Gemini Neon`)** directly if `Grok 4.7 High` fails verification after 1 retry.
- **Depends On**: `TASK-176`, `TASK-177` (`DONE`)
- **Status**: DONE (`verify.ps1` exit 0; 990/990 tests, 106 files)
- **Pillar**: BossAction

## 1. Goal
Build the 100% pure-Luau foundation for **Phase 4C** of [BOSS_PATTERN_AND_AGGRO_DESIGN.md](../BOSS_PATTERN_AND_AGGRO_DESIGN.md) (**B8F Tiger `108`**: `P046`, `P059` and **B9F Lion `109`**: `P044`, `P054`):
1. Extend `BossGimmickRules.luau` with:
   - **Anti-Back-to-Back Downtime Guard (`isBackToBackDowntimeBlocked`)**: blocks `P046 -> P059` (`Reflect` immediately followed by airborne `Invulnerable` leap) and `P034 -> P014` so players never sit through consecutive untouchable windows.
   - **`P054` Stone Prison Weak-Wall State Machine**: traps 1 target inside a `radius = 9.0` stone ring with 1 glowing Weak Wall (`weakWallX`, `weakWallZ` for Solo Soft-Aim); breaking the wall frees the player, cancels prison detonation, and opens a `2.6s` counter window (`bossHeadBowDurationSec`).
   - **`P044` Snipe Exclusion (`filterEligibleSnipeTargets`)**: strictly excludes any player currently trapped in a `P054` Stone Prison from `Farthest` clone sniping.
2. Extend `BossMultiStageRules.luau` with Phase 4C structured plans (`P046`, `P059`, `P044`, `P054`, plus `isPhase4CPattern` included in `isStructuredPattern`) and `VfxContractRules.luau` with `bossPatternPhase4CVfxManifest()` (4 entries).
3. Add complete Lune unit tests and `tests/sim/BossPhase4CSim.spec.luau` verifying `P046` reflect timing & `P046 -> P059` block, `P059` `0.80s` airborne `Invulnerable` + inner→donut→staggered 3-hit gaps (`>= 1.30s`), `P044` prison exclusion & `>= 0.80s` post-lock grace, and `P054` solo weak-wall escape within `4.0s` charge.

## 2. Scope & Files
### Create / Modify
- **Modify** `src/ReplicatedStorage/Shared/Rules/BossGimmickRules.luau`
- **Modify** `src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau`
- **Modify** `src/ReplicatedStorage/Shared/Rules/VfxContractRules.luau`
- **Create** `tests/sim/BossPhase4CSim.spec.luau`
- **Modify** `tests/unit/BossGimmickRules.spec.luau`
- **Modify** `tests/unit/BossMultiStageRules.spec.luau`
- **Modify** `tests/unit/VfxContractRules.spec.luau`

### Out of Scope (Do NOT touch)
- `BossHazardRules.luau`, `BossPatternStageRules.luau`, `BossAggroRules.luau`, `BossCombatFSM.luau`.
- `DungeonRuntimeDomain.luau` or any Server/Client Adapters (`DungeonRuntimeAdapter.luau`, `CombatRuntimeAdapter.luau`, `BossTelegraphController.luau`, `DungeonHudController.client.luau`, `VfxManager.luau`) — handled in `TASK-179`.
- Any Excel/CSV tables (`BossPatternDataSheet.xlsx`, `SoundDataSheet.xlsx`, `WildHunter.csv`) or `DungeonTableLoader.luau` — handled in `TASK-179`.
- `VfxContractRules.defaultZone1VfxManifest()` (28), `bossPatternPhase2VfxManifest()` (6), `bossPatternPhase3VfxManifest()` (3), `bossPatternPhase4AVfxManifest()` (4), `bossPatternPhase4BVfxManifest()` (3).
- Any existing Phase 2/3/4A/4B patterns or `docs/HANDOFF.md`.

## 3. Specification & Data Contracts

> **Critical Sibling Dual-Import Rule**: Every `require` of a sibling pure module in `Shared/Rules/` MUST use:
> ```luau
> local loadModule = require :: any
> local Sibling = if script then require((script.Parent :: any).Sibling) else loadModule("./Sibling")
> ```
> Zero Roblox engine globals. Always `--!strict` and immutable state returns (never mutate caller inputs).

---

### 3.1 `BossGimmickRules.luau` Extensions (Phase 4C)
Add exported constants (keep all Phase 4A/4B constants untouched):
```luau
BossGimmickRules.P046_REFLECT_DURATION_SEC = 4.0
BossGimmickRules.P046_REFLECT_DAMAGE_RATIO = 0.40
BossGimmickRules.P059_AIRBORNE_DURATION_SEC = 0.80
BossGimmickRules.P054_PRISON_RADIUS = 9.0
BossGimmickRules.P054_CHARGE_DURATION_SEC = 4.0
BossGimmickRules.P054_HEAD_BOW_DURATION_SEC = 2.6
BossGimmickRules.P044_CLONE_LATERAL_OFFSET = 18.0
```

Add exported types:
```luau
export type StonePrisonState = {
	prisonId: number,
	trappedUserId: number,
	x: number,
	z: number,
	radius: number,
	weakWallX: number,
	weakWallZ: number,
	hp: number,
	maxHp: number,
	broken: boolean,
	detonateAt: number,
}

export type PrisonDamageOutcome = {
	nextPrison: StonePrisonState,
	escapedNow: boolean,
	cancelDetonation: boolean,
	bossHeadBowDurationSec: number,
}
```

Required new exported functions:
1. **`BossGimmickRules.isBackToBackDowntimeBlocked(lastPatternCode: string?, candidatePatternCode: string?): boolean`**
   - Returns `true` if `(lastPatternCode == "P046" and candidatePatternCode == "P059")` or `(lastPatternCode == "P034" and candidatePatternCode == "P014")`.
   - Returns `false` otherwise (including `nil` inputs).
2. **`BossGimmickRules.createStonePrison(prisonId: number, trappedUserId: number, x: number, z: number, weakDirX: number, weakDirZ: number, maxHp: number, detonateAt: number): StonePrisonState`**
   - Normalizes `(weakDirX, weakDirZ)` (fallback `(0, 1)`).
   - Computes `weakWallX = x + ndx * P054_PRISON_RADIUS`, `weakWallZ = z + ndz * P054_PRISON_RADIUS`.
   - Clamps `maxHp = math.max(1, finiteOr(maxHp, 100))`.
3. **`BossGimmickRules.damagePrisonWall(prison: StonePrisonState, damage: number, now: number): PrisonDamageOutcome`**
   - Immutable! If `prison.broken` or `now > prison.detonateAt`: return copy unchanged with `escapedNow = false, cancelDetonation = false, bossHeadBowDurationSec = 0`.
   - Subtract `nonNegFinite(damage)` from `hp`.
   - If `nextHp <= 0`: set `broken = true, hp = 0`, return `escapedNow = true, cancelDetonation = true, bossHeadBowDurationSec = P054_HEAD_BOW_DURATION_SEC (2.6)`.
   - Else return `escapedNow = false, cancelDetonation = false, bossHeadBowDurationSec = 0`.
4. **`BossGimmickRules.isPlayerTrappedInPrison(prisons: { StonePrisonState }?, userId: number, now: number): boolean`**
   - Returns `true` if any unbroken prison in `prisons` has `prison.trappedUserId == userId` and `now <= prison.detonateAt`.
5. **`BossGimmickRules.filterEligibleSnipeTargets(candidates: { { userId: number, distance: number, alive: boolean? } }, prisons: { StonePrisonState }?, now: number): { { userId: number, distance: number, alive: boolean? } }`**
   - Returns a new array containing only alive candidates who are NOT trapped in an active unbroken prison (`not isPlayerTrappedInPrison(prisons, c.userId, now)`).

---

### 3.2 `BossMultiStageRules.luau` — Phase 4C Patterns (`P046`, `P059`, `P044`, `P054`)
- Keep `isPhase2Pattern`, `isPhase3Pattern`, `isPhase4APattern`, `isPhase4BPattern` unchanged!
- Add `BossMultiStageRules.isPhase4CPattern(patternCode: string): boolean` (`P046`, `P059`, `P044`, `P054`) and include it in `BossMultiStageRules.isStructuredPattern(patternCode)`.
- Extend `CastPlanContext` with optional fields:
  - `activePrisons: { BossGimmickRules.StonePrisonState }?` (for `P044` trapped-target exclusion)
  - `prisonWallMaxHp: number?` (for `P054`)
- Extend `CastPlan` with optional fields:
  - `reflectWindowStartServerTime: number?`
  - `reflectWindowEndServerTime: number?`
  - `reflectDamageRatio: number?`
  - `invulnWindowStartServerTime: number?`
  - `invulnWindowEndServerTime: number?`
  - `cloneOrigin: { x: number, z: number }?`
  - `prisonSpawn: { targetUserId: number, x: number, z: number, weakDirX: number, weakDirZ: number, wallHp: number, detonateAt: number }?`
- Build the 4 Phase 4C patterns in `buildCastPlan`:
  1. **`P046`** *(B8F Tiger — White Reflect Shield, 4.0s Deal-Cut + Guaranteed Grounded Counter)*:
     - 1 short warning pulse stage: `Circle` (`radius = 16`, `originRef = "BossStart"`, `defenseTag = "Gimmick"`, `hitMode = "Instant"`, `start = startTime`, `lock = startTime + 0.45 * ts`, `hitStart = startTime + 0.95 * ts`, `hitEnd = hitStart + 0.20 * ts`, `damage = 0` — visual pose/shield activation pulse only, zero unfair instant AoE damage!).
     - Reflect window: `reflectWindowStartServerTime = startTime + 0.95 * ts`, `reflectWindowEndServerTime = reflectWindowStartServerTime + 4.0` *(fixed `4.0s` shield duration!)*, `reflectDamageRatio = BossGimmickRules.P046_REFLECT_DAMAGE_RATIO (0.40)`.
     - Damage states: `castDamageState = "HyperArmor"`, `activeDamageState = "Reflect"`, `recoveryDamageState = "Vulnerable"`.
     - Guaranteed grounded counter recovery: `recoveryEndServerTime = reflectWindowEndServerTime + 2.00 * ts`.
  2. **`P059`** *(B8F Tiger — High Leap Airborne Invuln + Inner Circle -> Outer Donut -> Staggered 3rd Slam)*:
     - Airborne Invulnerable window ONLY during leap: `invulnWindowStartServerTime = startTime + 0.45 * ts`, `invulnWindowEndServerTime = invulnWindowStartServerTime + 0.80` *(fixed `0.80s` airborne!)*.
     - Stage 1 (Landing Inner Circle): `Circle` (`radius = 18`), `originRef = "BossStart"`, `defenseTag = "Unblockable"`, `hitMode = "Instant"`, `start = startTime`, `lock = startTime + 0.45 * ts`, `hitStart = invulnWindowEndServerTime + 0.15`, `hitEnd = hitStart + 0.20 * ts`, `damage = baseDamage * 1.25`, `Knockback (12)`.
     - Stage 2 (Outer Donut): `Donut` (`innerRadius = 18.5`, `outerRadius = 38`), `originRef = "BossStart"`, `defenseTag = "Unblockable"`, `hitMode = "Instant"`, `start = stage1.hitStartServerTime - 0.30 * ts`, `lock = stage1.hitStartServerTime`, `hitStart = stage1.hitStartServerTime + 1.35 * ts`, `hitEnd = hitStart + 0.20 * ts`, `damage = baseDamage * 1.35`, `Knockback (12)`.
     - Stage 3 (Staggered Off-Beat Slam): `Circle` (`radius = 22`), `originRef = "BossStart"`, `defenseTag = "Unblockable"`, `hitMode = "Instant"`, `start = stage2.hitStartServerTime - 0.20 * ts`, `lock = stage2.hitStartServerTime + 0.20 * ts`, `hitStart = stage2.hitStartServerTime + 1.55 * ts`, `hitEnd = hitStart + 0.25 * ts`, `damage = baseDamage * 1.55`, `Knockdown (16, 1.2s)`.
     - Enforce `applyHitStartGaps(stages, BossMultiStageRules.MIN_MANDATORY_DODGE_GAP_SEC)` (`>= 1.30s` under Enrage!).
     - Damage states: `castDamageState = "HyperArmor"`, `activeDamageState = "HyperArmor"`, `recoveryDamageState = "Vulnerable"`.
     - `recoveryEndServerTime = stage3.hitEndServerTime + 1.60 * ts`.
  3. **`P044`** *(B9F Lion — Farthest Clone Snipe, Excluding Imprisoned Targets)*:
     - Compute lateral clone origin perpendicular to `(dirX, dirZ)`: `cloneX = ctx.originX + (-dirZ) * 18`, `cloneZ = ctx.originZ + dirX * 18` (clamped inside `arenaRadius - 8` from `(centerX, centerZ)`).
     - Attach `plan.cloneOrigin = { x = cloneX, z = cloneZ }`.
     - 1 `Line` stage (`length = 58`, `width = 10`, `originRef = "BossStart"`, `originX = cloneX`, `originZ = cloneZ`, `defenseTag = "Unblockable"`, `hitMode = "Instant"`):
       - `start = startTime`, `lock = startTime + 0.70 * ts`, `hitStart = lock + math.max(0.80, 0.85 * ts)` *(strictly `>= 0.80s` post-lock grace even under Enrage!)*, `hitEnd = hitStart + 0.25 * ts`.
       - `damage = baseDamage * 1.50`, `impactType = "Knockdown"`, `knockbackDist = 16`, `downDurationSec = 1.2`.
     - Damage states: `HyperArmor / HyperArmor / Vulnerable`, `recoveryEndServerTime = hitEnd + 1.40 * ts`.
  4. **`P054`** *(B9F Lion — Stone Prison Weak-Wall Escape + Detonation)*:
     - Select target from `ctx.targetPositions` (preferring non-`mainTargetUserId` if `#targets >= 2`; Solo `N = 1` targets self; empty fallback `{ userId = 0, x = ctx.originX + dirX * 14, z = ctx.originZ + dirZ * 14 }`).
     - Weak-wall exit direction points back toward `(centerX, centerZ)` (or `(dirX, dirZ)` if at center) so escaping always opens toward the arena interior, never into a wall!
     - `detonateAt = startTime + BossGimmickRules.P054_CHARGE_DURATION_SEC` *(fixed `4.0s` minimum charge — NEVER compressed under Enrage so Solo weapons always break out!)*
     - 1 detonation stage: `Circle` (`radius = 10`), `originRef = "TargetPos"`, `originX = target.x`, `originZ = target.z`, `defenseTag = "Unblockable"`, `hitMode = "Instant"`, `start = startTime`, `lock = startTime + 0.20`, `hitStart = detonateAt`, `hitEnd = detonateAt + 0.25 * ts`, `damage = baseDamage * 1.95`, `Knockdown (18, 1.4s)`.
     - Attach `plan.prisonSpawn = { targetUserId = target.userId, x = target.x, z = target.z, weakDirX = weakDirX, weakDirZ = weakDirZ, wallHp = ctx.prisonWallMaxHp or math.max(80, ctx.baseDamage * 4), detonateAt = detonateAt }`.
     - Damage states: `SuperArmorHard / SuperArmorHard / Vulnerable`, `recoveryEndServerTime = hitEnd + 1.50 * ts`.

---

### 3.3 `VfxContractRules.luau` — Phase 4C VFX Manifest
- **DO NOT** modify Zone 1 (28), Phase 2 (6), Phase 3 (3), Phase 4A (4), or Phase 4B (3) manifests.
- Add **`VfxContractRules.bossPatternPhase4CVfxManifest(): { VfxManifestEntry }`** returning 4 entries:
  1. `VFX_Boss_StateReflect` (`"Telegraph"`, `essential = true`, `4.0`, `0.10`)
  2. `VFX_Boss_StateInvuln` (`"Telegraph"`, `essential = true`, `1.2`, `0.10`)
  3. `VFX_Boss_PrisonWall` (`"World"`, `essential = true`, `4.5`, `0.10`)
  4. `VFX_Boss_CloneStrike` (`"Telegraph"`, `essential = true`, `1.5`, `0.10`)

## 4. Edge Cases & Required Sim Scenarios (`tests/sim/BossPhase4CSim.spec.luau`)
1. **`P046` Reflect & Anti-Back-to-Back Downtime**:
   - `reflectWindowEndServerTime - reflectWindowStartServerTime == 4.0`; `recoveryEndServerTime >= reflectWindowEndServerTime + 1.30`; `isBackToBackDowntimeBlocked("P046", "P059") == true` and `isBackToBackDowntimeBlocked("P065", "P059") == false`.
2. **`P059` Airborne Invuln & 3-Hit Off-Beat Timing**:
   - `invulnWindowEndServerTime - invulnWindowStartServerTime == 0.80`; Stage 1 (`Circle r=18`) → Stage 2 (`Donut 18.5..38`, no `r=18` blindspot!) → Stage 3 (`Circle r=22`) all maintain `>= 1.30s` gaps even at `speedMult = 1.5`.
3. **`P054` Stone Prison Escape & `P044` Exclusion**:
   - Solo (`N = 1`) target trapped in `P054` (`detonateAt = start + 4.0`, never compressed under `speedMult = 1.5`) has `weakWallX/Z` pointing toward arena center.
   - `filterEligibleSnipeTargets` excludes the trapped player while `not broken`, and includes them again once `damagePrisonWall` breaks the wall (`escapedNow == true`, `cancelDetonation == true`, `bossHeadBowDurationSec == 2.6`).
   - `P044` clone `Line` keeps `>= 0.80s` post-lock grace even at `speedMult = 1.5`, and `cloneOrigin` stays clamped inside the arena.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossGimmickRules.spec.luau` covers `isBackToBackDowntimeBlocked`, `createStonePrison`, `damagePrisonWall`, `isPlayerTrappedInPrison`, and `filterEligibleSnipeTargets` + all Phase 4A/4B tests.
- [x] `tests/unit/BossMultiStageRules.spec.luau` covers `P046`, `P059`, `P044`, `P054`, `isPhase4CPattern`, and `isStructuredPattern`.
- [x] `tests/unit/VfxContractRules.spec.luau` verifies `bossPatternPhase4CVfxManifest()` (4 entries) while Zone 1 (28), Phase 2 (6), Phase 3 (3), Phase 4A (4), and Phase 4B (3) remain unchanged.
- [x] `tests/sim/BossPhase4CSim.spec.luau` deterministically simulates all §4 scenarios (1P & 3P, Enrage `1.5x`).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content checks + all `lune` tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Handoff Prompt (Copy & Paste into Cursor)
> **Recommended Cursor Model**: **`Grok 4.7 High`** *(if verification fails after 1 retry, stop and hand back to Antigravity `Gemini Neon`)*
```text
Read docs/tasks/TASK-178.md and implement strictly within its Scope & Files and Data Contracts.
Follow AGENTS.md: 100% pure Luau with dual-import for sibling modules in Shared/Rules/, --!strict, no Roblox engine globals, and immutable state returns.
Do NOT modify anything listed under Out of Scope (especially do not touch BossHazardRules, BossPatternStageRules, DungeonRuntimeDomain, any Server/Client Adapters, Excel/CSV tables, existing Phase 2/3/4A/4B patterns, existing VFX manifests, or docs/HANDOFF.md).
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-178.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
