# TASK-320: Neutral Combo Selection, Cancellation & Exhaustion Rules (Pure)

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (`scripts/verify.ps1` exit 0 — PASS 1481/1481 tests, 132 files)
- **Pillar**: BossAction
- **Prerequisites**: `TASK-319` must be `DONE`.

## 1. Goal (1-2 sentences)
Create the pure-Luau `BossNeutralComboRules` module and optional combo data columns in `MonsterDataSheet.xlsx` / `DungeonTableLoader` governing combo length rolls, explicit combo composition validation, safe mid-combo cancellation, post-combo exhaustion recovery, and non-interference with HP signature budgets and comedy gimmicks.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossNeutralComboRules.luau` (new pure module)
- `src/ReplicatedStorage/Shared/Table/MonsterDataSheet.xlsx` (add `MinComboCount`, `MaxComboCount`, `ComboContinueChance`, `ComboRecoverySec` with safe defaults `1 / 1 / 0 / blank`; sync via `scripts/sync-content.ps1 -TablesOnly`)
- `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau`
- `tests/unit/BossNeutralComboRules.spec.luau` (new spec)

### Out of Scope (Do NOT touch)
- `DungeonRuntimeDomain.luau` / `DungeonRuntimeAdapter.luau` runtime integration (handled in `TASK-321`).
- `BossMultiStageRules.luau` stage builders for N16/N17/N18/N20 (handled in `TASK-321`).
- Downed/airborne extra damage or re-launch (deferred).

## 3. Reference
- Plan SSOT: `docs/BOSS_COMBAT_DIFFERENTIATION_PLAN.md` §4.1, §5 (연계 선택과 종료), §8 (2B).
- Dual-import pattern from `AGENTS.md` if importing sibling pure rule modules.

## 4. Specification & Data Contracts
- **MonsterDataSheet.xlsx Combo Columns** (all rows default to `MinComboCount=1`, `MaxComboCount=1`, `ComboContinueChance=0`, `ComboRecoverySec=` empty):
  - Validate in `DungeonTableLoader`: `minComboCount` positive integer (default `1`), `maxComboCount = math.max(minComboCount, positiveIntOr(raw, 1))`, `comboContinueChance` clamped `[0, 1]` (default `0`), `comboRecoverySec` optional positive finite number (nil = use last step's recovery rule).
- **Pure Module Contract (`BossNeutralComboRules.luau`)**:
  ```luau
  export type ComboCode = "N16" | "N17" | "N18" | "N20"
  export type ComboCancelReason = "WallCrash" | "TailBrokenMissingStep" | "BossCC" | "TargetLost" | "EncounterEnded" | "SignatureOrGimmickPriority"

  export type ComboDefinition = {
  	code: ComboCode,
  	steps: { string }, -- explicit neutral N-codes only; never nest another ComboCode
  	allowedMonsterIds: { [number]: boolean },
  	requiresUnbrokenTailForStep: { [number]: boolean }?,
  	forbidAfterPatternCodes: { [string]: boolean }?, -- e.g. N20 forbids consecutive placement with P044_Hyper
  	minSafeStopIndex: number?, -- nil = atomic (select whole or exclude)
  }

  export type ComboPlanResult = {
  	comboCode: ComboCode?,
  	steps: { string },
  	exhaustionRecoverySec: number?,
  }

  function BossNeutralComboRules.getDefinition(code: string): ComboDefinition?
  function BossNeutralComboRules.selectPilotCombo(ctx: ComboSelectContext, rng: () -> number): ComboPlanResult?
  function BossNeutralComboRules.shouldCancelRemainingSteps(reason: ComboCancelReason, inExhaustedOrRecovery: boolean): boolean
  function BossNeutralComboRules.computeComboRecoverySec(
  	lastStepGuaranteedSec: number,
  	lastStepScaledSec: number,
  	comboRecoverySec: number?
  ): number
  ```
- **Rules & Edge Cases**:
  1. Register pilot 4 combos: `N17` (`N01 -> N08`, B2), `N18` (`N06 -> N06`, B7), `N16` (`N10 -> N06`, B10), `N20` (`N01 -> N08 -> N06`, B15; `forbidAfterPatternCodes = { P044_Hyper = true }`).
  2. Never count N01 internal punches or `P044_Hyper` dashes as combo steps, and never nest combos inside combos.
  3. Filter candidates by distance, cooldown, tail state, arena space, and boss state before rolling. Chain deterministically up to `minComboCount`, then use injected `rng` and `comboContinueChance` up to `maxComboCount`. Atomic combos without a safe mid-stop are selected whole or excluded.
  4. Never cancel an already-shown Exhausted/Groggy/Punish pose into a follow-up step (`inExhaustedOrRecovery == true` -> cannot continue).
  5. `computeComboRecoverySec` returns `math.max(lastStepGuaranteedSec, lastStepScaledSec, comboRecoverySec or 0)` — never shrinks guaranteed recovery.
  6. Must NOT consume HP signature budget slots or block queued comedy gimmicks at safe exchange boundaries.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/BossNeutralComboRules.spec.luau` verifies all 4 pilot combo definitions, `min/max/chance` boundaries (`0`, `0.5`, `1`, `NaN`, `Inf`), `N20` + `P044_Hyper` exclusion, all `ComboCancelReason` paths, no post-exhaustion cancel, and recovery floor math.
- [ ] `scripts/sync-content.ps1 -TablesOnly` succeeds and `MonsterDataSheet.txt` stays synced.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-320.md and implement strictly within its Scope & Files and Data Contracts.
Edit MonsterDataSheet.xlsx (never hand-edit .txt) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-320.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
