# TASK-169: Phase 2A — Pure Luau Multi-Stage Patterns (`P065`/`P045`/`P041`/`P010`/`P001`), `JustDodgeRules`, & Per-Player `Reflect` Dedupe

- **Owner**: Cursor (Implementation via Copy-Paste Handoff) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(100% pure-Luau rules, explicit Luau type contracts, and Lune unit/sim tests — zero guesswork)*
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Depends On**: `TASK-167`, `TASK-168` (`DONE`)
- **Status**: DONE (verify.ps1 exit 0; 916/916 tests)
- **Pillar**: BossAction

## 1. Goal
Build the 100% pure-Luau logic foundation for **Phase 2** of [BOSS_PATTERN_AND_AGGRO_DESIGN.md](../BOSS_PATTERN_AND_AGGRO_DESIGN.md) (Tutorial `Buff Chick` + B1F `Rabbit` vertical slice) and fix the pre-Phase-4 multiplayer `Reflect` dedupe bug identified during `TASK-168`:
1. Structured multi-stage pattern planner (`BossMultiStageRules.luau`) for `P065`, `P045`, `P041`, `P010`, and `P001` (`RingDonut` / `Cross`) with Enrage `>= 1.30s` mandatory-dodge spacing, `Tail`-break Stage 2 cancellation, dynamic arena corner reach (`SquareCourt` `~104.7` studs + boss eccentricity), and walk-escape margin verification.
2. Precision `JustDodgeRules.luau` enforcing `DodgeRoll`-only Just Dodge (`+15` gauge once per `dodgeSerial`), `Blockable` `+10%` `3.0s` duration-refresh boss vulnerability (no 4-player stacking, capped at `1.375x` with `GroggyExpose`), and `Jump`-only evasion for `ExpandingJumpRing` (roll i-frame blocked, wake-up i-frame preserved).
3. Per-player `Reflect` deduplication in `BossCombatFSM.luau` + `DungeonRuntimeDomain.luau` (`attackerUserId:attackSerial`), plus Phase 2 VFX manifest entries in `VfxContractRules.luau` without breaking Zone 1's 28-entry manifest.

## 2. Scope & Files
### Create / Modify
- **Create** `src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau`
- **Create** `src/ReplicatedStorage/Shared/Rules/JustDodgeRules.luau`
- **Modify** `src/ReplicatedStorage/Shared/Rules/BossCombatFSM.luau`
- **Modify** `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau`
- **Modify** `src/ReplicatedStorage/Shared/Rules/VfxContractRules.luau`
- **Create** `tests/unit/BossMultiStageRules.spec.luau`
- **Create** `tests/unit/JustDodgeRules.spec.luau`
- **Create** `tests/sim/BossArenaGeometry.spec.luau`
- **Modify** `tests/unit/BossCombatFSM.spec.luau`
- **Modify** `tests/unit/DungeonRuntimeDomain.spec.luau`
- **Modify** `tests/unit/VfxContractRules.spec.luau`

### Out of Scope (Do NOT touch)
- Any Server/Client Adapters (`DungeonRuntimeAdapter.luau`, `CombatRuntimeAdapter.luau`, `BossTelegraphController.luau`, `DungeonHudController.client.luau`) — handled in `TASK-170` (Phase 2B).
- Any Excel/CSV data sheets (`BossPatternDataSheet.xlsx`, `SoundDataSheet.xlsx`, `WildHunter.csv`) or `DungeonTableLoader.luau` — handled in `TASK-170` (Phase 2B).
- `BossAggroRules.luau` / `Approach` chase movement — handled in Phase 3 (`TASK-171+`).
- `VfxContractRules.defaultZone1VfxManifest()` (MUST stay at exact 28 entries).
- `docs/HANDOFF.md` or any Studio prefabs/scenes.

## 3. Specification & Data Contracts

> **Critical Sibling Dual-Import Rule**: Every `require` of a sibling pure module in `Shared/Rules/` MUST use:
> ```luau
> local loadModule = require :: any
> local BossPatternStageRules = if script
> 	then require((script.Parent :: any).BossPatternStageRules)
> 	else loadModule("./BossPatternStageRules")
> ```

---

### 3.1 `BossCombatFSM.luau` & `DungeonRuntimeDomain.luau` — Per-Player `Reflect` Dedupe Fix
- In `BossCombatFSM.luau`:
  - Add optional `attackerUserId: number?` to `BossHitInput`.
  - Change `BossState.reflectedAttackSerials` type from `{ [number]: boolean }?` to `{ [string]: boolean }?` and update `copySerials`.
  - During `damageState == "Reflect"`, build key as:
    ```luau
    local uid = if hit.attackerUserId ~= nil then hit.attackerUserId else 0
    local serial = if hit.attackSerial ~= nil then hit.attackSerial else NIL_SERIAL_KEY
    local serialKey = tostring(uid) .. ":" .. tostring(serial)
    ```
  - Result: Two players (`userId = 10` and `userId = 20`) hitting during `Reflect` with the same `attackSerial = 3` are BOTH reflected once independently; a 2nd hit from `userId = 10` with `attackSerial = 3` returns `reflectedDamage = 0`. Existing callers omitting `attackerUserId` (`uid = 0`) stay 100% backward compatible.
- In `DungeonRuntimeDomain.luau`:
  - In `copyBoss`, update `reflectedSerials` table type to `{ [string]: boolean }` so world copies preserve string keys cleanly.
  - In `applyPlayerBossHit`, pass `attackerUserId = command.userId` into `BossCombatFSM.applyHit`.

---

### 3.2 `BossMultiStageRules.luau` (100% Pure Luau — ZERO Roblox Globals)

Constants:
```luau
BossMultiStageRules.PLAYER_WALK_SPEED = 16
BossMultiStageRules.DEFAULT_REACTION_BUFFER_SEC = 0.30
BossMultiStageRules.MIN_MANDATORY_DODGE_GAP_SEC = 1.30
BossMultiStageRules.DEFAULT_ARENA_REACH_MARGIN = 4.0
```

Exported types:
```luau
export type Phase2PatternCode =
	"P065"
	| "P045"
	| "P041"
	| "P010"
	| "P001"
	| "P001_RingDonut"
	| "P001_Cross"

export type CastPlanContext = {
	resetSeq: number,
	castId: number,
	originX: number,
	originZ: number,
	dirX: number,
	dirZ: number,
	floorY: number,
	startServerTime: number,
	baseDamage: number,
	speedMult: number?, -- default 1 (e.g. 1.15 when Enraged)
	arenaShape: string?, -- "Circle" | "Octagon" | "SquareCourt" (default "Circle")
	arenaRadius: number?, -- default 75 (Tutorial = 62)
	arenaCenterX: number?, -- default 0
	arenaCenterZ: number?, -- default 0
	isTutorialFirstCast: boolean?, -- P045: omits residual zone & downgrades Knockdown -> Knockback
	isEnraged: boolean?, -- P010: 2-wave stomp when true (1-wave otherwise unless waveCount overridden)
	waveCount: number?, -- optional override for P010 (clamped 1..2)
	useCrossVariant: boolean?, -- when patternCode == "P001", selects P001_Cross if true
	brokenParts: { [string]: boolean }?,
}

export type StageBlueprint = {
	stageId: number,
	stage: BossPatternStageRules.ResolvedStageState,
	damage: number,
	impactType: string, -- "Knockback" | "Knockdown" | "Launch" | "Flinch"
	knockbackDist: number,
	downDurationSec: number,
	requiresUnbrokenPart: string?, -- e.g. "Tail" for P001 Stage 2 Donut
	spawnsHazardSpec: BossHazardRules.HazardSpec?, -- Swept ExpandingJumpRing (P010) or Periodic residual (P045)
}

export type CastPlan = {
	patternCode: string,
	resolvedVariant: string,
	castDamageState: BossCombatFSM.BossDamageState,
	activeDamageState: BossCombatFSM.BossDamageState,
	recoveryDamageState: BossCombatFSM.BossDamageState,
	recoveryEndServerTime: number,
	stages: { StageBlueprint },
}
```

Required exported functions:
1. **`BossMultiStageRules.isPhase2Pattern(patternCode: string): boolean`**
   - Returns `true` for `"P065"`, `"P045"`, `"P041"`, `"P010"`, `"P001"`, `"P001_RingDonut"`, `"P001_Cross"`.
2. **`BossMultiStageRules.computeMaxArenaReach(arenaShape: string?, arenaRadius: number, bossX: number, bossZ: number, centerX: number?, centerZ: number?): number`**
   - Computes dynamic max reach from boss `(bossX, bossZ)` to the farthest arena corner so jump rings/arena waves never miss corners:
     - `cx = centerX or 0`, `cz = centerZ or 0`, `r = math.max(1, arenaRadius)`
     - `eccentricity = math.sqrt((bossX - cx)^2 + (bossZ - cz)^2)`
     - `baseReach = if arenaShape == "SquareCourt" then r * math.sqrt(2) else r`
     - Returns `baseReach + eccentricity + DEFAULT_ARENA_REACH_MARGIN`.
3. **`BossMultiStageRules.computeWalkEscapeMargin(walkSpeed: number, timeToHitSec: number, lockDurationSec: number, reactionBufferSec: number?): number`**
   - Implements §2.2 formula: `math.max(0, walkSpeed) * math.max(0, timeToHitSec - lockDurationSec - (reactionBufferSec or 0.30))`.
   - Rejects NaN/Inf cleanly (returns `0`).
4. **`BossMultiStageRules.enforceMinDodgeGap(hitTimes: { number }, minGapSec: number?): { number }`**
   - Pure helper: given sorted stage hit-start timestamps (already scaled by `1 / speedMult`), shifts any stage `i >= 2` forward so `out[i] - out[i - 1] >= (minGapSec or 1.30)` (preserving each stage's `lockAt` and `hitEnd` offset relative to its `hitStart`).
5. **`BossMultiStageRules.buildCastPlan(patternCode: string, ctx: CastPlanContext): (CastPlan?, string?)`**
   - Validates finite numbers in `ctx`, normalizes `(dirX, dirZ)`, clamps `speedMult > 0` (default `1`), `timeScale = 1 / speedMult`.
   - Builds exact Phase 2 patterns (all stage geometries MUST pass `BossPatternStageRules.validateGeometry`, all damage states set `castDamageState = "HyperArmor"`, `activeDamageState = "HyperArmor"`, `recoveryDamageState = "Vulnerable"`):
     - **`P065`** *(Basic Front Cone)*:
       - 1 stage: `Cone` (`radius = 15`, `halfAngleDeg = 55`), `defenseTag = "Unblockable"`, `hitMode = "Instant"`, `originRef = "BossStart"`, `lockAt = 0.55 * ts`, `hitStart = 1.15 * ts`, `hitEnd = 1.35 * ts`, `damage = baseDamage * 1.15`, `impactType = "Knockback"`, `knockbackDist = 10`, `downDurationSec = 0`. `recoveryEnd = start + 2.55 * ts`.
     - **`P045`** *(Blockable Ground Slam + Optional Residual Zone)*:
       - 1 stage: `Circle` (`radius = 18`), `defenseTag = "Blockable"`, `hitMode = "Instant"`, `originRef = "BossStart"`, `lockAt = 0.65 * ts`, `hitStart = 1.35 * ts`, `hitEnd = 1.55 * ts`, `damage = baseDamage * 1.35`.
       - If `ctx.isTutorialFirstCast == true`: `impactType = "Knockback"`, `knockbackDist = 10`, `downDurationSec = 0`, `spawnsHazardSpec = nil`.
       - Else: `impactType = "Knockdown"`, `knockbackDist = 14`, `downDurationSec = 1.2`, and `spawnsHazardSpec` is a `Periodic` `Circle` (`radius = 16`, `defenseTag = "Unblockable"`, `tickIntervalSec = 0.5`, `hitStartTime = stage.hitStartServerTime`, `expiresAt = stage.hitStartServerTime + 6.0`, `damage = baseDamage * 0.25`, `persistOnCancel = true`, `dedupeGroup = "P045_Residual"`).
       - `recoveryEnd = start + 2.85 * ts`.
     - **`P041`** *(3-Hit Rhythm Slam Combo — Only 3rd Hit Knocks Down)*:
       - 3 stages, `defenseTag = "Unblockable"`, `hitMode = "Instant"`, `originRef = "BossStart"`:
         - Stage 1: `Cone` (`radius = 16`, `halfAngleDeg = 60`), raw offsets `start = 0`, `lock = 0.45`, `hitStart = 1.10`, `hitEnd = 1.30`, `damage = baseDamage * 1.0`, `impactType = "Knockback"`, `knockbackDist = 8`, `downDurationSec = 0`.
         - Stage 2: `Cone` (`radius = 17`, `halfAngleDeg = 65`), raw offsets `start = 1.45`, `lock = 1.90`, `hitStart = 2.55`, `hitEnd = 2.75`, `damage = baseDamage * 1.15`, `impactType = "Knockback"`, `knockbackDist = 10`, `downDurationSec = 0`.
         - Stage 3: `Circle` (`radius = 20`), raw offsets `start = 2.95`, `lock = 3.35`, `hitStart = 4.05`, `hitEnd = 4.30`, `damage = baseDamage * 1.55`, `impactType = "Knockdown"`, `knockbackDist = 16`, `downDurationSec = 1.3`.
       - After scaling by `timeScale`, **enforce `MIN_MANDATORY_DODGE_GAP_SEC = 1.30` between consecutive stage `hitStartServerTime` values** (shifting later stage's `start/lock/hitStart/hitEnd` uniformly by any positive shift so Enrage `1.15x` or `1.5x` NEVER compresses inter-hit gaps below `1.30s`!).
       - `recoveryEnd = lastStage.hitEndServerTime + 1.45 * ts` (guarantees generous post-combo recovery).
     - **`P010`** *(Purple Jump-Ring Stomp — 1-Wave or 2-Wave)*:
       - `waves = clamp(ctx.waveCount or (if ctx.isEnraged then 2 else 1), 1, 2)`.
       - `maxReach = computeMaxArenaReach(ctx.arenaShape, ctx.arenaRadius or 75, ctx.originX, ctx.originZ, ctx.arenaCenterX, ctx.arenaCenterZ)`.
       - `ringSpeed = 32`, `ringStartR = 4.0`, `ringThickness = 4.5`, `waveHeight = 4.0`.
       - For wave `i = 1..waves`:
         - Wave 1 raw `hitStart = 1.10`, Wave 2 raw `hitStart = 2.65` (enforced `>= 1.50s` gap between waves even after `timeScale` so players land cleanly before the 2nd jump!).
         - Stage geometry: `ExpandingJumpRing` (`radius = ringStartR`, `ringThickness = 4.5`, `waveHeight = 4.0`), `defenseTag = "Jump"`, `hitMode = "Swept"`, `originRef = "BossStart"`, `lockAt = hitStart - 0.55 * ts`.
         - `spawnsHazardSpec`: `Swept` `ExpandingJumpRing`, `ringStartR = 4.0`, `ringSpeed = 32`, `ringMaxR = maxReach`, `hitStartTime = stage.hitStartServerTime`, `expiresAt = stage.hitStartServerTime + (maxReach - ringStartR) / ringSpeed + 0.1`, `damage = baseDamage * 1.25`, `defenseTag = "Jump"`, `persistOnCancel = false`, `dedupeGroup = "P010_Wave_" .. tostring(i)`.
       - `recoveryEnd = lastStage.hitStartServerTime + 1.65 * ts` (grants clean landing + counter window after wave launch).
     - **`P001` / `P001_RingDonut`** *(B1F Rabbit Signature: Inner Circle → Outer Donut, Tail-Break Cancels Stage 2)*:
       - Stage 1: `Circle` (`radius = 22`), `defenseTag = "Unblockable"`, `hitMode = "Instant"`, `originRef = "BossStart"`, raw `start = 0`, `lock = 0.45`, `hitStart = 1.10`, `hitEnd = 1.30`, `damage = baseDamage * 1.25`, `impactType = "Knockback"`, `knockbackDist = 14`, `downDurationSec = 0`.
       - Stage 2 (`requiresUnbrokenPart = "Tail"`): `Donut` (`innerRadius = 22.5`, `outerRadius = 38`), `defenseTag = "Unblockable"`, `hitMode = "Instant"`, `originRef = "BossStart"`, raw `start = 1.95`, `lock = 2.25`, `hitStart = 2.95`, `hitEnd = 3.15`, `damage = baseDamage * 1.50`, `impactType = "Knockdown"`, `knockbackDist = 16`, `downDurationSec = 1.2`.
       - Enforce `>= 1.30s` gap between Stage 1 and Stage 2 `hitStartServerTime` even under Enrage.
       - Note `innerRadius = 22.5 > 22` eliminates the `r = 21` double-hit blindspot from the v1 review!
       - If `ctx.brokenParts ~= nil and ctx.brokenParts.Tail == true`, omit Stage 2 immediately.
       - `recoveryEnd = lastStage.hitEndServerTime + 1.45 * ts`.
     - **`P001_Cross`** *(B1F Rabbit Cross Variant)*:
       - 1 stage: `Cross` (`length = 32`, `width = 10`, `angleRad = 0`), `defenseTag = "Unblockable"`, `hitMode = "Instant"`, `originRef = "BossStart"`, raw `start = 0`, `lock = 0.55`, `hitStart = 1.30`, `hitEnd = 1.50`, `damage = baseDamage * 1.40`, `impactType = "Knockdown"`, `knockbackDist = 14`, `downDurationSec = 1.1`. `recoveryEnd = start + 2.90 * ts`.
6. **`BossMultiStageRules.filterStagesForBrokenParts(plan: CastPlan, brokenParts: { [string]: boolean }, nowServerTime: number?): (CastPlan, { number })`**
   - Pure helper for mid-cast part break (e.g., breaking `Tail` during `P001` Stage 1): removes any stage whose `requiresUnbrokenPart` is `true` in `brokenParts` AND (if `nowServerTime` given) has not yet hit (`stage.hitStartServerTime > nowServerTime`). Returns `(filteredPlan, removedStageIds)`.

---

### 3.3 `JustDodgeRules.luau` (100% Pure Luau — ZERO Roblox Globals)

Constants:
```luau
JustDodgeRules.JUST_DODGE_GAUGE_BONUS = 15
JustDodgeRules.BLOCKABLE_VULN_MULT = 1.10
JustDodgeRules.BLOCKABLE_VULN_DURATION_SEC = 3.0
JustDodgeRules.GROGGY_DAMAGE_MULT = 1.25
JustDodgeRules.MAX_VULN_AND_GROGGY_MULT = 1.375
```

Exported types:
```luau
export type IFrameSource = "None" | "DodgeRoll" | "Wakeup" | "Cheat"

export type JustDodgeInput = {
	defenseTag: BossPatternStageRules.DefenseTag,
	iframeSource: IFrameSource,
	dodgeSerial: number?,
	lastRewardedDodgeSerial: number?,
	currentGauge: number,
	gaugeMax: number,
}

export type JustDodgeResult = {
	evaded: boolean,
	triggeredJustDodge: boolean,
	gaugeGain: number,
	nextGauge: number,
	nextLastRewardedDodgeSerial: number?,
	triggerBlockableVuln: boolean,
}
```

Required exported functions:
1. **`JustDodgeRules.canEvadeBySource(defenseTag: BossPatternStageRules.DefenseTag, iframeSource: IFrameSource): boolean`**
   - `"None"` → `false`.
   - `"Cheat"` or `"Wakeup"` → `true` (even for `"Jump"`, preserving existing wake-up i-frame grace per §2.2).
   - `"DodgeRoll"` → `false` when `defenseTag == "Jump"`, `true` for `"Unblockable"`, `"Blockable"`, `"Gimmick"`.
2. **`JustDodgeRules.evaluateJustDodge(input: JustDodgeInput): JustDodgeResult`**
   - Computes `evaded = canEvadeBySource(input.defenseTag, input.iframeSource)`.
   - `triggeredJustDodge` is `true` **ONLY** when `evaded == true` AND `input.iframeSource == "DodgeRoll"` AND `input.defenseTag ~= "Jump"`.
   - If `triggeredJustDodge`:
     - If `input.dodgeSerial ~= nil and input.lastRewardedDodgeSerial == input.dodgeSerial`: **already rewarded for this dodge roll** → `gaugeGain = 0`, `nextGauge = clampedCurrent`, `nextLastRewardedDodgeSerial = input.lastRewardedDodgeSerial`, `triggerBlockableVuln = false` (no duplicate reward from overlapping hazards in the same roll).
     - Otherwise: `nextGauge = math.min(gaugeMax, currentGauge + 15)`, `gaugeGain = nextGauge - currentGauge`, `nextLastRewardedDodgeSerial = input.dodgeSerial`, `triggerBlockableVuln = (input.defenseTag == "Blockable")`.
   - If not `triggeredJustDodge`: `gaugeGain = 0`, `nextGauge = clampedCurrent`, `nextLastRewardedDodgeSerial = input.lastRewardedDodgeSerial`, `triggerBlockableVuln = false`.
3. **`JustDodgeRules.refreshBossVulnWindow(currentUntil: number, now: number, triggered: boolean): number`**
   - If `triggered`: returns `math.max(sanitizedCurrentUntil, now + 3.0)` (4 players Just-Dodging simultaneously refreshes the `3.0s` timer without stacking damage!).
   - Otherwise returns `sanitizedCurrentUntil`.
4. **`JustDodgeRules.resolveBossDamageMult(bossVulnUntil: number, now: number, isGroggyExpose: boolean): number`**
   - `vulnMult = if now < bossVulnUntil then 1.10 else 1.0`
   - `groggyMult = if isGroggyExpose then 1.25 else 1.0`
   - Returns `math.min(1.375, vulnMult * groggyMult)`.

---

### 3.4 `VfxContractRules.luau` — Phase 2 VFX Manifest
- **DO NOT** modify `defaultZone1VfxManifest()` (existing test asserts `#manifest == 28`).
- Add **`VfxContractRules.bossPatternPhase2VfxManifest(): { VfxManifestEntry }`** returning fresh entries:
  1. `VFX_Telegraph_Donut` (`"Telegraph"`, `essential = true`, `1.2`, `0`)
  2. `VFX_Telegraph_Cross` (`"Telegraph"`, `essential = true`, `1.2`, `0`)
  3. `VFX_Telegraph_JumpRing` (`"Telegraph"`, `essential = true`, `1.5`, `0`)
  4. `VFX_Boss_DetonatePillar` (`"Telegraph"`, `essential = false`, `0.45`, `0.05`)
  5. `VFX_Boss_ResidualZone` (`"Telegraph"`, `essential = true`, `6.0`, `0`)
  6. `VFX_JustDodge_Flash` (`"CombatHit"`, `essential = true`, `0.4`, `0.08`)

## 4. Edge Cases
1. **Per-player Reflect dedupe**: Player A (`userId = 10`, `attackSerial = 5`) and Player B (`userId = 20`, `attackSerial = 5`) both hit a `Reflect` boss → BOTH receive `reflectedDamage > 0` once; a 2nd hit from Player A (`attackSerial = 5`) returns `0`; both survive `DungeonRuntimeDomain.step` world copies.
2. **Enrage `>= 1.30s` floor**: `P041` and `P001_RingDonut` under `speedMult = 1.5` (extreme enrage) still keep consecutive `hitStartServerTime` gaps `>= 1.30s` (`P010` 2-wave keeps `>= 1.50s`).
3. **No `r = 21` blindspot in `P001`**: A player standing at `r = 22.25` (between Stage 1 `Circle r=22` and Stage 2 `Donut inner=22.5`) is outside both; a player inside `r = 20` is hit by Stage 1 only and safe during Stage 2!
4. **Tail-break mid-cast cancellation**: Breaking `Tail` after `P001` Stage 1 (`now = start + 1.35`) removes Stage 2 Donut via `filterStagesForBrokenParts` and returns `{ 2 }`.
5. **Tutorial first `P045`**: `isTutorialFirstCast = true` produces `spawnsHazardSpec = nil` and `impactType = "Knockback"`; normal `P045` produces `Periodic` `persistOnCancel = true` hazard and `impactType = "Knockdown"`.
6. **Jump Ring vs DodgeRoll vs Wakeup**: `JustDodgeRules` returns `evaded = false, triggeredJustDodge = false` for `(Jump, DodgeRoll)`, `evaded = true, triggeredJustDodge = false` for `(Jump, Wakeup)`, and `evaded = true, triggeredJustDodge = true, triggerBlockableVuln = true, gaugeGain = 15` for `(Blockable, DodgeRoll)`.
7. **4-player simultaneous JustDodge**: All 4 players dodge the same `Blockable` slam on their own `dodgeSerial` → each gets `+15` gauge once, boss vuln stays `1.10x` (never `1.4641x`), and expires at `now + 3.0s`.
8. **Arena Corner & Escape Geometry (`BossArenaGeometry.spec.luau`)**: `SquareCourt` corner at `(74, 74)` (`r ≈ 104.65`) with eccentric boss at `(-20, -20)` is reached by `P010`'s dynamic `maxReach` (`> 135`); every Phase 2 stage leaves positive walk-escape margin at center, gate, wall, and behind boss tail; 24-hazard cap blocks a 2-spec `(SafeArea + AoE)` group at 23 active hazards (0 invisible one-shots).

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/BossMultiStageRules.spec.luau` verifies all 5 patterns (`P065`, `P045`, `P041`, `P010`, `P001_RingDonut`, `P001_Cross`), Enrage `>= 1.30s` floor, Tutorial `P045` variant, `P001` Tail-break cancellation & zero overlap, dynamic `computeMaxArenaReach`, and walk-escape margin.
- [ ] `tests/unit/JustDodgeRules.spec.luau` verifies `DodgeRoll`/`Wakeup`/`Cheat`/`None` × `Unblockable`/`Blockable`/`Jump`, 1-per-`dodgeSerial` gauge dedupe, 4-player `Blockable` vuln refresh without stacking, and `1.375x` `GroggyExpose` cap.
- [ ] `tests/unit/BossCombatFSM.spec.luau` & `tests/unit/DungeonRuntimeDomain.spec.luau` verify per-player `Reflect` dedupe across two players with identical `attackSerial` and world copy persistence.
- [ ] `tests/unit/VfxContractRules.spec.luau` verifies `bossPatternPhase2VfxManifest()` (6 entries, `essential` flags) while `defaultZone1VfxManifest()` remains 28 entries.
- [ ] `tests/sim/BossArenaGeometry.spec.luau` verifies escape feasibility across center/gate/wall/SquareCourt corner/tail positions and `MAX_HAZARDS = 24` atomic safe-area protection.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Handoff Prompt (Copy & Paste into Cursor)
> **Recommended Cursor Model**: **`Grok 4.7 High`** *(escalate to `Claude Sonnet 5.5` only if verification fails after 1 retry)*
```text
Read docs/tasks/TASK-169.md and implement strictly within its Scope & Files and Data Contracts.
Follow AGENTS.md (100% pure Luau with dual-import for sibling modules in Shared/Rules/, --!strict, no Roblox engine globals).
Do NOT modify anything listed under Out of Scope (especially do not touch Adapters, Excel/CSV tables, defaultZone1VfxManifest's 28 entries, or docs/HANDOFF.md).
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-169.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
