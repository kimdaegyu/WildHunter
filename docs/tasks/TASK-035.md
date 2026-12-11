# TASK-035: MHW Boss 4-Part Combat Core, Restraint-Seal Breaks & Multi-Hit Tick Rules

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Claude Sonnet 5.5` *(coordinated Excel schema extension across `BossPartDataSheet` + `BossPatternDataSheet` + `WeaponMoveDataSheet`, pure-Luau 4-part conditional Stun/Knockdown + PartBreak stagger FSM, 3D volume part-priority math, and multi-hit tick validation without breaking existing tests)*
- **Status**: DONE
- **Pillar**: BossAction / HackAndSlash (Phase 4.5-A of `docs/ROADMAP_V1.md`)

## 1. Goal (1-2 sentences)
Upgrade WildHunter's pure-Luau boss combat core and Excel tables to **Monster Hunter: World** part-based rules: uniform damage on field mobs vs. 4-part boss combat (`Head` = Weak + Stun + orbiting laurel crown seal, `Back` = Armored->Softened + X-chain seal, `Tail` = Normal + shackle seal, `Leg` = non-breakable Knockdown channel), immediate `PartBreak` stagger + party-wide break rewards + broken-part pattern weakening/sealing, balanced 1-hit-1-part volume priority selection (`BossHitboxRules`), and multi-hit tick validation (`attackSerial` + `hitIndex`).

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Rules/BossHitboxRules.luau`
  - 100% pure Luau (`--!strict`, ZERO Roblox globals):
    - `selectBestPart(candidates, origin, attackDir, strikeCenter)` — resolves **exactly 1 winning part per hit tick** from all overlapped 3D hitbox parts (prevents multi-part double hits on wide swings), weighting **3D proximity to the attacker's facing ray & strike center (~80%)** as primary and **unbroken break-part / weak-point bonus (~15–20%)** strictly as a mild tie-breaker so intentional `Leg` strikes are never hijacked by `Head`.
    - `computeHitTickTimes(hitStartSec, hitEndSec, hitCount)` — deterministic timestamp generator for multi-hit skills (e.g., 3-hit `1.0s` whirlwind ticking at `0.0s`, `0.333s`, `0.667s` or evenly spaced across `[hitStartSec, hitEndSec]`).
- `tests/unit/BossHitboxRules.spec.luau`
  - Pure Lune unit tests covering 1-hit-1-part collapse across overlapping `Head`/`Torso`/`Back`/`Tail`, intentional `Leg` targeting not pulled to `Head`, close tie-breaker favoring unbroken weak part, multi-hit tick spacing (`HitCount = 1, 2, 3, 4`), and `NaN`/zero-vector sanitization.
- `tests/sim/BossPartCombatSim.spec.luau`
  - Deterministic Lune simulation verifying the full B1F Boss 4-part loop: `Head`-only Stun accumulation (blocked while `Stunned`), `Leg`-only Knockdown accumulation (blocked while `KnockedDown`), `Back` hitzone softening (`0.75x -> 1.25x`), `Head`/`Back`/`Tail` break triggering immediate `PartBreak` stagger cancelling active patterns, `WeakenedByBrokenPart` damage/range reduction + `RequiredUnbrokenPart` skip, party-wide break reward recipients, and 3-hit advancing whirlwind hitting `Head -> Back -> Tail` across 3 ticks (`1` part per tick).

### Modify — Excel Data Sheets (edit `.xlsx` via `openpyxl`, then run `scripts/sync-content.ps1 -TablesOnly`)
- `src/ReplicatedStorage/Shared/Table/BossPartDataSheet.xlsx` (+ regenerated `BossPartDataSheet.txt`)
  - Append the 6 new columns from `docs/DATA_SCHEMA.md` §10 (`BrokenHitZoneMult`, `StunMult`, `KnockdownMult`, `PartBreakFlinchSec`, `BreakFxStyle`, `BreakRewardDrops`) and update Monster `101` (`Boss_AshWyvern` slot — B1F Frenzied Beast-Rabbit) to the 4 canonical parts (`Head`, `Back`, `Tail`, `Leg`).
- `src/ReplicatedStorage/Shared/Table/BossPatternDataSheet.xlsx` (+ regenerated `BossPatternDataSheet.txt`)
  - Append the 4 new columns from `docs/DATA_SCHEMA.md` §11 (`RequiredBrokenPart`, `WeakenedByBrokenPart`, `BrokenDamageMult`, `BrokenRangeMult`) to rows `1..4` (`ClawSwipe`, `TailSweep`, `LungingBite`, `AshRoarSlam`).
- `src/ReplicatedStorage/Shared/Table/WeaponMoveDataSheet.xlsx` (+ regenerated `WeaponMoveDataSheet.txt`)
  - Tune `StunDamage` to MHW weapon identity: keep high `StunDamage` on `Hammer` (all moves) and `Greatsword` `Tackle` (blunt shoulder bash, `42`), keep small/zero `StunDamage` on pure slash/magic normal attacks (`Greatsword` `Normal1..3` = `0`, `DualBlades` `Normal1..3` = `0`, `Staff` `Normal1..3` = `0`; keep moderate values on heavy impact skills/finishers if appropriate, see §4.1C). Keep all existing 34 rows, `Id`s, and timing columns unchanged.

### Modify — Pure Luau Config, Rules & Domain (`--!strict`, ZERO Roblox globals)
- `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau`
  - Parse the 6 new optional `BossPartDataSheet` columns (`brokenHitZoneMult`, `stunMult`, `knockdownMult`, `partBreakFlinchSec`, `breakFxStyle`, `breakRewardDrops`) and 4 new optional `BossPatternDataSheet` columns (`requiredBrokenPart`, `weakenedByBrokenPart`, `brokenDamageMult`, `brokenRangeMult`) with backward-compatible defaults. Allow `BreakThresholdRatio == 0` (non-breakable parts like `Leg`).
- `src/ReplicatedStorage/Shared/Rules/BossCombatFSM.luau`
  - Add `"PartBreak"` to `BossPhase`.
  - Extend `BossPartConfig` and `BossPatternConfig` with the new optional fields.
  - In `createInitial`: when `part.breakThresholdRatio <= 0`, mark part as non-breakable (`threshold = 0`, never triggers `broken = true`).
  - In `applyHit`:
    - Use `brokenHitZoneMult` when `part.broken == true` (fallback `hitZoneMult`).
    - Conditional `StunDamage` / `KnockdownDamage`: multiply by `partConfig.stunMult` / `partConfig.knockdownMult` when conditional mode is configured on the boss parts; block `stunAccum` while `state.phase == "Stunned"` and block `knockdownAccum` while `state.phase == "KnockedDown"`. Preserve legacy 1.0 fallback when synthetic `partsById` has no `stunMult`/`knockdownMult` configured (keeps `BossCombatFSM.spec.luau` green).
    - On part break: if `partBreakFlinchSec > 0` and neither `triggeredKnockdown` nor `triggeredStun` fired on this hit, immediately cancel any active pattern and enter `"PartBreak"` phase for `partBreakFlinchSec` (`triggeredPartBreakStagger = true` on `BossHitResult`).
  - In `choosePattern`: support `requiredBrokenPart` (`brokenParts[part] == true`).
  - Export `BossCombatFSM.resolvePatternEffectiveStats(pattern, brokenParts): { damageMult: number, hitboxRange: number, moveDist: number }` applying `weakenedByBrokenPart`, `brokenDamageMult`, `brokenRangeMult`.
  - In `step`: advance `"PartBreak"` phase just like `"Stunned"`/`"KnockedDown"` (unaffected by enrage speed mult) back to `"Idle"`.
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau`
  - Expose `breakRecipientUserIds: { number }` and `triggeredPartBreakStagger: boolean` on `BossHitOutcome` (populated with `sortedUserIds(runtime.session.encounterParticipants)` whenever `hitResult.brokenPartId ~= nil`, fixing the single-player break-reward bug without altering `participantUserIds` kill-only semantics).
  - In `stepFloor`: apply `BossCombatFSM.resolvePatternEffectiveStats` when computing `BossHitStart` damage and `moveDist` (and expose `effectiveHitboxRange: number?` on `FloorStepEvent`).
- `src/ServerScriptService/Server/Domain/CombatSessionDomain.luau`
  - Support multi-hit tick validation (`attackSerial: number?`, `hitIndex: number?` on `HitValidationInput`; `lastAttackSerial: number`, `consumedHitTicks: { [number]: boolean }` on `CombatantState`):
    - When `attackSerial` & `hitIndex` are provided, validate `1 <= hitIndex <= move.hitCount` (`"InvalidHitTick"`) and reject duplicate `(attackSerial, hitIndex)` (`"DuplicateHitTick"`).
    - Divide per-tick `motionValue`, `stunDamage`, `knockdownDamage` evenly by `move.hitCount` when `hitIndex ~= nil and move.hitCount > 1` so total move DPS matches table balance while each tick resolves against its own live `partId`.
    - Apply `combatGauge` gain/spend and `Skill1`/`Skill2` cooldown only on the first tick of an `attackSerial` (not per multi-hit tick).
    - Keep legacy single-call callers (`attackSerial == nil`) 100% backward-compatible.
- `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau`
  - Add `"PartBreak"` to `BossPoseId` (`rootOffsetY = -0.25`, `pitchDeg = -18`, `rollDeg = 0`, `animClipName = prefix .. "_PartBreak"`, `statusTint = "Amber"`).
- `src/ReplicatedStorage/Shared/Rules/VfxContractRules.luau`
  - Add the 3 distinct Boss restraint-seal VFX entries to `defaultZone1VfxManifest()` (`VFX_Seal_HeadCrown`, `VFX_Seal_BackChains`, `VFX_Seal_TailShackle`, total `26` entries) and export `VfxContractRules.resolveBossSealVfx(breakFxStyle: string?): string?`.

### Modify — Existing Tests (Sync With Updated 4-Part `BossPartDataSheet` & 26 VFX Manifest)
- `tests/unit/DungeonTableLoader.spec.luau`: update `BossPartDataSheet` assertions for Monster `101`'s 4 rows (`Head`, `Tail`, `Back`, `Leg`) + new columns.
- `tests/unit/DungeonRuntimeDomain.spec.luau`: replace `"Horn"` with `"Head"` and verify `breakRecipientUserIds` contains all encounter participants.
- `tests/sim/BossTimelines.spec.luau` & `tests/sim/BossClashSim.spec.luau`: replace `"Horn"` with `"Head"` and pass `"Head"` / `"Leg"` on stun/knockdown hits where real `BossPartDataSheet` is loaded.
- `tests/unit/VfxContractRules.spec.luau`: update manifest count from `23` to `26` and assert `resolveBossSealVfx`.

### Out of Scope (Do NOT touch)
- Roblox Runtime Adapters & Client Controllers (`DungeonRuntimeAdapter.luau`, `CombatRuntimeAdapter.luau`, `CombatController.client.luau`, `VfxManager.luau`, `DungeonHudController.client.luau`) — **strictly deferred to `TASK-035B`**.
- `FieldMobDomain.luau` (normal field mobs intentionally retain uniform whole-body damage).
- Localization CSV (`WildHunter.csv`) and Phase 5 UI Modals (`TASK-036`–`TASK-038`).

## 3. Architecture & Safety Constraints
- **Excel-First**: Edit `.xlsx` with `openpyxl` and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`. Never hand-edit `.txt`.
- **100% Pure Logic Boundary**: Zero Roblox engine globals (`game`, `workspace`, `Vector3`, `CFrame`, `Instance`, `RunService`, `Players`) inside `Shared/Rules/`, `Shared/Config/`, and `Server/Domain/`. Never mutate caller inputs.
- **Strict Backward Compatibility**:
  - `BossCombatFSM.spec.luau` uses synthetic `HORN` without `stunMult`/`knockdownMult`/`partBreakFlinchSec`; keep legacy defaults (`stunMult = 1`, `knockdownMult = 1`, `partBreakFlinchSec = 0`) when none of the parts in `partsById` define conditional fields so `BossCombatFSM.spec.luau` passes unchanged.
  - `CombatSessionDomain.validateAndResolveHit` with `attackSerial == nil` MUST preserve exact legacy single-hit behavior for all existing `CombatSessionDomain.spec.luau` tests.

## 4. Specification & Data Contracts

### 4.1 Excel Sheet Updates

#### A. `BossPartDataSheet.xlsx` (Monster `101` — 4 Canonical Parts)
| `Id` | `MonsterId` | `BreakPartId` | `HitZone` | `HitZoneMult` | `BreakThresholdRatio` | `BreakRewardItemId` | `BreakRewardCount` | `BrokenHitZoneMult` | `StunMult` | `KnockdownMult` | `PartBreakFlinchSec` | `BreakFxStyle` | `BreakRewardDrops` |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| `1` | `101` | `Head` | `Weak` | `1.5` | `0.22` | `105` | `1` | `1.5` | `1.0` | `0` | `1.8` | `HeadCrown` | `105:1-1:1.0` |
| `2` | `101` | `Tail` | `Normal` | `1.1` | `0.25` | `102` | `2` | `1.1` | `0` | `0` | `1.6` | `TailShackle` | `102:2-2:1.0` |
| `3` | `101` | `Back` | `Armored` | `0.75` | `0.28` | `101` | `4` | `1.25` | `0` | `0` | `1.8` | `BackChains` | `101:4-4:1.0` |
| `4` | `101` | `Leg` | `Normal` | `1.0` | `0` | `0` | `0` | `1.0` | `0` | `1.0` | `0` | `None` | *(blank)* |

*(Note: Keep `Id=1..3` order `Head`, `Tail`, `Back` + `Id=4` `Leg` so existing reward item IDs `105`/`102`/`101` stay valid in `ItemDataSheet`.)*

#### B. `BossPatternDataSheet.xlsx` (append 4 columns to rows `1..4`)
| `Id` (`PatternCode`) | `RequiredUnbrokenPart` | `RequiredBrokenPart` | `WeakenedByBrokenPart` | `BrokenDamageMult` | `BrokenRangeMult` |
|---|---|---|---|---|---|
| `1` (`ClawSwipe`) | *(blank)* | *(blank)* | *(blank)* | `1.0` | `1.0` |
| `2` (`TailSweep`) | `Tail` | *(blank)* | *(blank)* | `1.0` | `1.0` |
| `3` (`LungingBite`) | *(blank)* | *(blank)* | `Head` | `0.75` | `0.80` |
| `4` (`AshRoarSlam`) | *(blank)* | *(blank)* | `Back` | `0.75` | `0.85` |

#### C. `WeaponMoveDataSheet.xlsx` (`StunDamage` MHW Alignment)
- Keep `Hammer` (`10201..10208`) high `StunDamage` (`24..110`) unchanged.
- Keep `Greatsword` `Tackle` (`10110`) `StunDamage = 42` unchanged (signature blunt bash).
- Set pure-slash/magic normal combos to `StunDamage = 0`:
  - `Greatsword` `Normal1..3` (`10101..10103`): `StunDamage = 0` (keep `Charge1..3`, `Special`, `Skill1..2` low/moderate impact stun or `0` on `Charge1` — specifically keep `Tackle = 42` as GS primary stun tool and keep `Charge3 = 20`, `Special = 20`, `Charge1/2/Skill1/2 = 0` so Hammer & GS Tackle clearly dominate head stun).
  - `DualBlades` `Normal1..3`, `Charge1..2`, `Skill1..2` (`10301..10305`, `10307..10308`): `StunDamage = 0` (`Special = 10` light stagger impact).
  - `Staff` `Normal1..3`, `Charge1..2`, `Skill1` (`10401..10405`, `10407`): `StunDamage = 0` (`Special = 18`, `Skill2 = 12`).
- Keep `KnockdownDamage` differentiated across all 4 weapons so every weapon can trip `Leg` at its own speed (Hammer/Greatsword heaviest per hit, DualBlades fast multi-hit).

### 4.2 `src/ReplicatedStorage/Shared/Rules/BossHitboxRules.luau`
```luau
--!strict
local BossHitboxRules = {}

export type Vec3 = { x: number, y: number, z: number }

export type PartHitCandidate = {
	partId: string,
	partPos: Vec3,
	hitZone: "Weak" | "Normal" | "Armored",
	isBreakable: boolean,
	isBroken: boolean,
}

export type PartSelectResult = {
	partId: string,
	score: number,
}

-- Selects exactly 1 winning boss part from all overlapped 3D volume candidates.
-- Primary (~80%): 3D proximity to strikeCenter + alignment with attackDir ray.
-- Tie-breaker (~15-20%): small bonus for unbroken breakable parts and Weak zones.
function BossHitboxRules.selectBestPart(
	candidates: { PartHitCandidate },
	attackerPos: Vec3,
	attackDir: Vec3,
	strikeCenter: Vec3
): PartSelectResult?

-- Computes deterministic hit-tick timestamps inside [hitStartSec, hitEndSec] for HitCount >= 1.
function BossHitboxRules.computeHitTickTimes(
	hitStartSec: number,
	hitEndSec: number,
	hitCount: number
): { number }

return BossHitboxRules
```

#### Scoring Formula for `selectBestPart`
1. Return `nil` if `#candidates == 0`. Deduplicate or compare all candidates cleanly (multiple parts with the same `partId` such as `Part_LegL` / `Part_LegR` each compete by their own `partPos`, and the best score wins).
2. Normalize `attackDir` (fallback `{ x = 0, y = 0, z = -1 }` if zero/non-finite).
3. For each candidate:
   - `distToCenter = distance3D(candidate.partPos, strikeCenter)` (distance in studs from weapon strike center)
   - `rayPenalty`: perpendicular 3D distance from `candidate.partPos` to the ray `(attackerPos, attackDir)` (plus small penalty if behind `attackerPos`).
   - `spatialCost = distToCenter * 0.70 + rayPenalty * 0.30` *(lower is better; primary 80% driver)*
   - `tieBreakBonus`:
     - `+0.55` studs credit if `candidate.isBreakable and not candidate.isBroken`
     - `+0.35` studs credit if `candidate.hitZone == "Weak"`
     - *(Max total tie-break credit = `0.90` studs — wins close ties within ~0.9 studs, NEVER overrides an intentional `Leg` hit `>= 1.5` studs closer than `Head`!)*
   - `score = -spatialCost + tieBreakBonus` *(higher wins; deterministic tie-break by `partId` alphabetical order)*.
4. **`computeHitTickTimes(hitStartSec, hitEndSec, hitCount)`**:
   - Clamp `count = math.max(1, math.floor(hitCount))`. Sanitize non-finite timings.
   - If `count == 1` or `hitEndSec <= hitStartSec`: return `{ hitStartSec }`.
   - Else evenly distribute ticks across `[hitStartSec, hitEndSec)`: `t_i = hitStartSec + ((i - 1) / count) * (hitEndSec - hitStartSec)` for `i = 1..count` (e.g., `0.0..1.0` with `count = 3` yields `{ 0, 0.3333..., 0.6666... }`).

### 4.3 `BossCombatFSM.luau` & `DungeonRuntimeDomain.luau` Contracts
- `BossPhase = "Idle" | "Telegraph" | "Active" | "Recovery" | "Stunned" | "KnockedDown" | "PartBreak" | "Dead"`
- `BossHitResult` adds: `triggeredPartBreakStagger: boolean`
- `BossHitOutcome` adds: `triggeredPartBreakStagger: boolean`, `breakRecipientUserIds: { number }`
- **Conditional Stun / Knockdown Rules**:
  - Detect `hasConditionalParts`: true if any entry in `partsById` defines `stunMult ~= nil` or `knockdownMult ~= nil`.
  - Effective `stunMult`: if `hasConditionalParts` then `(if partConfig ~= nil then (partConfig.stunMult or 0) else 0)` else `1`.
  - Effective `knockdownMult`: if `hasConditionalParts` then `(if partConfig ~= nil then (partConfig.knockdownMult or 0) else 0)` else `1`.
  - If `state.phase == "Stunned"`, skip `stunAccum` addition (prevents infinite stun chaining while already stunned).
  - If `state.phase == "KnockedDown"`, skip `knockdownAccum` addition (prevents infinite knockdown chaining while already downed).
  - Status transition priority on a single hit: `bossKilled -> Dead` > `triggeredKnockdown -> KnockedDown` > `triggeredStun -> Stunned` > `triggeredPartBreakStagger -> PartBreak` (`enterStatus` cancels `activePattern`).

## 5. Edge Cases to Verify
1. **Head-Only Stun & Leg-Only Knockdown**: Hitting `Tail` or `Back` with Hammer (`stunDamage = 85`, `knockdownDamage = 75`) adds `0` to `stunAccum` and `0` to `knockdownAccum`; hitting `Head` adds `85` stun / `0` knockdown; hitting `Leg` adds `0` stun / `75` knockdown.
2. **No Chain-Stacking During CC**: While Boss is `Stunned`, additional `Head` hits deal HP/PartBreak damage but add `0` to `stunAccum`; while `KnockedDown`, additional `Leg` hits add `0` to `knockdownAccum`.
3. **Back Armor Softening & Leg Non-Breakability**:
   - `Back` takes `0.75x` damage before break, triggers `PartBreak` stagger (`1.8s`) cancelling an active `Telegraph`/`Active` pattern on break, and takes `1.25x` damage on subsequent hits.
   - `Leg` (`breakThresholdRatio = 0`) NEVER breaks and never drops a break reward regardless of `partBreakDamage`.
4. **Weakened Boss Pattern After Break**:
   - Breaking `Head` reduces `LungingBite` `damageMult` by `0.75x` and `hitboxRange`/`moveDist` by `0.80x` (still usable).
   - Breaking `Back` reduces `AshRoarSlam` `damageMult` by `0.75x` and `hitboxRange`/`moveDist` by `0.85x`.
   - Breaking `Tail` disables `TailSweep` (`RequiredUnbrokenPart = Tail`).
5. **Party-Wide Break Rewards**: With 2 participants `{ 1, 2 }` in the Boss Arena, player `1` breaking `Head` returns `breakRecipientUserIds = { 1, 2 }` while `bossKilled == false`.
6. **1-Hit-1-Part & Balanced Priority**:
   - Overlapping `Head`, `Back`, `Tail` at equal distances picks unbroken `Head` (`Weak` + breakable).
   - Player aiming at `Leg` (`0.5` studs from `strikeCenter`) with `Head` `3.0` studs away MUST pick `Leg`, NOT `Head`.
   - 3-hit advancing whirlwind (`attackSerial = 10`, `hitIndex = 1, 2, 3`) resolves 3 separate ticks cleanly (`Head`, `Back`, `Tail`), rejects duplicate `hitIndex = 2` (`"DuplicateHitTick"`), rejects `hitIndex = 4` (`"InvalidHitTick"`), and only consumes/grants gauge & starts cooldown once.

## 6. Acceptance Criteria (Automated Tests Only)
- [x] `BossPartDataSheet.xlsx`, `BossPatternDataSheet.xlsx`, and `WeaponMoveDataSheet.xlsx` updated and synced via `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
- [x] `BossHitboxRules.luau` created (`--!strict`, zero Roblox globals) and `BossCombatFSM`, `DungeonTableLoader`, `DungeonRuntimeDomain`, `CombatSessionDomain`, `BossPoseRules`, `VfxContractRules` updated cleanly.
- [x] `tests/unit/BossHitboxRules.spec.luau` and `tests/sim/BossPartCombatSim.spec.luau` pass all edge cases, and all updated legacy specs pass with zero regressions.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + Excel/Loc/Atlas checks + all Lune tests).
- [ ] **Next Gate Note**: After `TASK-035` and `TASK-035B` (runtime adapter/client overlap & VFX hooks) both pass `verify.ps1`, **PAUSE implementation before Phase 5 UI (`TASK-036`)** so the user can produce the B1F Tripo 3D models + Blender tail split + R15 Avatar Setup + NoCapMoCap animations and run a live Roblox Studio combat playtest.
