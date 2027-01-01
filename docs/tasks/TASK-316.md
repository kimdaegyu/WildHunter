# TASK-316: Boss Speed & Charge Multiplier Schema, Loader & Single-Timeline Rules

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (`scripts/verify.ps1` exit 0 — PASS 1465/1465 tests, 131 files)
- **Pillar**: BossAction
- **Prerequisites**: `TASK-315` must be `DONE`.

## 1. Goal (1-2 sentences)
Add boss combat pacing and charge multiplier columns to `MonsterDataSheet.xlsx` (defaulting to `1` for full regression parity), validate and load them in `DungeonTableLoader`, and compute a single authoritative attack timeline and N06 charge width/speed in `BossMultiStageRules` without double-multiplying speed.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Table/MonsterDataSheet.xlsx` (edit `.xlsx` only, then sync `.txt` via `scripts/sync-content.ps1 -TablesOnly`)
- `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau`
- `src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau`
- `src/ReplicatedStorage/Shared/Rules/BossNeutralHabitRules.luau` (remove/avoid duplicate `attackSpeedMult` usage if unused)
- `tests/unit/BossMultiStageRules.spec.luau`
- `tests/sim/BossTimelines.spec.luau`

### Out of Scope (Do NOT touch)
- `DungeonRuntimeDomain.luau` / `DungeonRuntimeAdapter.luau` runtime wiring (handled in `TASK-317`).
- Client telegraph/afterimage visuals (handled in `TASK-318`).
- `P002`, `P002_Magma`, `P044_Hyper` charge width overrides (deferred until N06 pilot validation passes).
- Normal mob weapon speed calculation or Tutorial Buff Chick (100) behavior.
- Downed/airborne extra damage or re-launch (deferred).

## 3. Reference
- Plan SSOT: `docs/BOSS_COMBAT_DIFFERENTIATION_PLAN.md` §2, §3.2, §4.1, §4.2, §8 (1B).
- Content pipeline: run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` after editing `MonsterDataSheet.xlsx`. Never hand-edit `MonsterDataSheet.txt`.

## 4. Specification & Data Contracts
- **MonsterDataSheet.xlsx New Columns** (append at right end; set all rows to `1` initially for 1.0 parity):
  - `PatternCastSpeedMult` (finite `> 0`, default `1`)
  - `ChargeWidthMult` (finite `> 0`, default `1`)
  - `ChargeSpeedMult` (finite `> 0`, default `1`)
  - `AttackIntervalMult` (finite `> 0`, default `1`)
  - `RecoveryMult` (finite `> 0`, default `1`)
- **Loader Contract (`DungeonTableLoader.luau`)**:
  - Parse each optional column into `MonsterConfig` with helper `positiveFiniteOr(raw, 1)` (missing, empty, `<= 0`, `NaN`, or `Inf` falls back to `1`).
  - Existing `AttackSpeedMult` remains the single source of truth for boss neutral speed; normal mob `MobWeaponId` speed calculation MUST remain unchanged.
- **Single-Timeline & N06 Charge Contract (`BossMultiStageRules.luau`)**:
  - Extend `CastPlanContext` with optional fields:
    ```luau
    neutralSpeedMult: number?,
    patternCastSpeedMult: number?,
    chargeWidthMult: number?,
    chargeSpeedMult: number?,
    recoveryMult: number?,
    ```
  - **Application Order (§4.2)**:
    1. Select exactly ONE speed multiplier per pattern: `neutralSpeedMult` for neutral codes (`N01..N10`), `patternCastSpeedMult` for non-neutral general/allowed signature patterns (never apply to jump-wave ring spacing or gimmick timers).
    2. Adjustable windup = `math.max(patternTelegraphFloor, baseWindup / appliedSpeed)`. Apply existing enrage speed factor at most once in allowed segments. Never apply `patternCastSpeedMult` to charge travel time, recovery, or gimmick timers.
    3. Verify monotonic stage timestamps: `start <= lockAt <= hitStart <= hitEnd <= recoveryEnd`.
    4. Preserve safety floors: melee check telegraph `>= 0.45s`, heavy/sweep/post-backstep N08 telegraph `>= 0.65s`, jump-wave individual telegraph `>= 0.90s`, mandatory dodge re-input gap `>= 1.30s`, general punish window `>= math.max(1.40, existingPatternGuarantee)` (preserve B6–B8 extended windows, tail-break bonuses, and B15 `P044_Hyper` `2.50s` exhaustion).
  - **N06 Charge Width & Speed (§3.2)**:
    - `finalWidth = 11.0 * positiveFiniteOr(ctx.chargeWidthMult, 1)`.
    - `baseChargeSpeed = 32 / 0.55` (~58.18 studs/s). `travelDuration = actualLen / (baseChargeSpeed * positiveFiniteOr(ctx.chargeSpeedMult, 1))`.
    - Shortened travel time must NEVER pull follow-up/recovery timings earlier than guaranteed floors.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `scripts/sync-content.ps1 -TablesOnly` succeeds cleanly and `MonsterDataSheet.txt` reflects the new columns.
- [ ] Regression test confirms all multipliers = `1` (or omitted/NaN/Inf/0/negative) produces identical timings/hitboxes to baseline for all bosses, Tutorial (100), and normal mobs.
- [ ] Isolated multiplier tests verify changing `neutralSpeedMult`, `patternCastSpeedMult`, `chargeWidthMult`, `chargeSpeedMult`, or `recoveryMult` alters ONLY its intended segment while honoring all timing floors (`0.45 / 0.65 / 0.90 / 1.30 / 1.40`) and B15 `P044_Hyper` (`1.35s` hit gap, `2.50s` exhaustion).
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-316.md and implement strictly within its Scope & Files and Data Contracts.
Edit MonsterDataSheet.xlsx (never hand-edit .txt) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-316.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
