# TASK-322: Adaptive Player-Behavior Tracking & Whiff/Wall-Crash Punish Rules (Pure)

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (`scripts/verify.ps1` exit 0 — PASS 1490/1490 tests, 132 files)
- **Pillar**: BossAction
- **Prerequisites**: `TASK-321` must be `DONE`.

## 1. Goal (1-2 sentences)
Add pure-Luau per-target observed-behavior counters with caps and decay to `BossNeutralHabitRules` so repeated player habits nudge the NEXT attack's selection weights (never mid-attack), and formalize pure whiff vs hit vs wall-crash punish exposure resolution without duplicate reward stacking.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossNeutralHabitRules.luau`
- `src/ReplicatedStorage/Shared/Rules/BossCombatFSM.luau` (whiff/hit/wall-crash outcome exposure helper)
- `tests/unit/BossNeutralHabitRules.spec.luau`
- `tests/unit/BossCombatFSM.spec.luau`

### Out of Scope (Do NOT touch)
- `DungeonRuntimeDomain.luau` / `DungeonRuntimeAdapter.luau` wiring and enrage triggers (handled in `TASK-323`).
- `MonsterDataSheet.xlsx` or client VFX.
- Reading live dodge inputs to alter an in-progress attack (explicitly forbidden).
- Downed/airborne extra damage or re-launch (deferred).

## 3. Reference
- Plan SSOT: `docs/BOSS_COMBAT_DIFFERENTIATION_PLAN.md` §6 (반복 행동 대응, 헛친 뒤의 보상), §8 (3).

## 4. Specification & Data Contracts
- **Per-Target Adaptive Behavior State (`BossNeutralHabitRules.luau`)**:
  ```luau
  export type BehaviorTag =
  	"FarKite"
  	| "RearLinger"
  	| "CloseSpam"
  	| "SameSideStrafe"
  	| "RangedChargeHold"
  	| "ChargeSideDodge"

  export type TargetHabitMemory = {
  	scores: { [BehaviorTag]: number },
  	lastUpdatedAt: number,
  }

  function BossNeutralHabitRules.recordObservedBehavior(
  	memory: TargetHabitMemory?,
  	tag: BehaviorTag,
  	now: number,
  	amount: number?
  ): TargetHabitMemory

  function BossNeutralHabitRules.decayBehaviorMemory(
  	memory: TargetHabitMemory?,
  	now: number
  ): TargetHabitMemory?

  function BossNeutralHabitRules.computeAdaptiveWeightMultiplier(
  	monsterId: number,
  	patternCode: string,
  	memory: TargetHabitMemory?,
  	tailBroken: boolean?
  ): number
  ```
  - **Rules**:
    1. Track strictly per `userId` (never leak across party members; cleared on player leave/encounter reset).
    2. Clamp per-tag score to `[0, 3.0]`, decay exponentially/linearly over time (`now - lastUpdatedAt`), and cap total adaptive multiplier to `[1.0, 2.2]`.
    3. Map observed tags to next-exchange preferences:
       - `FarKite` -> chase charge (`N06`)
       - `RearLinger` -> rear sweep (`N05`, weakened if `tailBroken == true`)
       - `CloseSpam` -> backstep counter (`N08`)
       - `SameSideStrafe` -> lateral sweep (`N04`)
       - `RangedChargeHold` -> ranged throw/breath (`N10`)
       - `ChargeSideDodge` -> direction-change/return attack (`N08`/`N18`/`N20`)
    4. Must still obey range, cooldown, broken-part, and anti-repeat gates first.
- **Whiff vs Hit vs Wall-Crash Resolution (`BossCombatFSM.luau`)**:
  ```luau
  export type AttackOutcome = "AllMissed" | "HitAny" | "WallCrash"

  export type ExposureResolution = {
  	baseRecoverySec: number,
  	bonusExposureSec: number,
  	totalRecoverySec: number,
  	outcome: AttackOutcome,
  }

  function BossCombatFSM.resolveAttackOutcomeExposure(
  	outcome: AttackOutcome,
  	baseRecoverySec: number,
  	whiffBonusSec: number,
  	wallCrashBonusSec: number
  ): ExposureResolution
  ```
  - **Rules**:
    1. Distinguish `AllMissed` (zero party members hit), `HitAny` (`>= 1` player hit — NO whiff bonus for the party just because one player dodged), and `WallCrash`.
    2. Never stack `whiffBonusSec` and `wallCrashBonusSec` together on the same charge (`WallCrash` takes precedence and grants `wallCrashBonusSec` once).
    3. Separate `baseRecoverySec` and `bonusExposureSec` for telemetry/sim measurement.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] Unit tests in `tests/unit/BossNeutralHabitRules.spec.luau` verify score clamping, time decay, per-user isolation, tail-broken rear-sweep weakening, and adaptive multiplier cap.
- [ ] Unit tests in `tests/unit/BossCombatFSM.spec.luau` verify `AllMissed` vs `HitAny` vs `WallCrash` separation and zero duplicate bonus stacking.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-322.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-322.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
