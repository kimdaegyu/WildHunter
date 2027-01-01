# TASK-319: Boss Rhythm Rules (Interval, Recovery, Track-Stop, Turn Rate) & Pilot Tuning

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (`scripts/verify.ps1` exit 0 — PASS 1474/1474 tests, 131 files)
- **Pillar**: BossAction
- **Prerequisites**: `TASK-318` must be `DONE`.

## 1. Goal (1-2 sentences)
Implement boss-specific attack intervals, recovery scaling with guaranteed floors, lead-time-based aim lock-on (`TrackStopSec`), and per-boss turn rates, then apply initial pilot tuning values for B2, B7, B10, and B15 in `MonsterDataSheet.xlsx` so shared-kit pairs (B2 vs B15, B7 vs B10) demand distinct positioning and dodge timing.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossCombatFSM.luau`
- `src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau`
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` (attack interval wait only)
- `src/ReplicatedStorage/Shared/Table/MonsterDataSheet.xlsx` (pilot rows 102, 107, 110, 115 only; sync via `scripts/sync-content.ps1 -TablesOnly`)
- `tests/unit/BossCombatFSM.spec.luau`
- `tests/sim/BossNeutralPilotSim.spec.luau`

### Out of Scope (Do NOT touch)
- Neutral combos N16/N17/N18/N20 (handled in `TASK-320`/`TASK-321`).
- Adaptive player-behavior tracking, whiff rewards, or enrage evolution (handled in `TASK-322`/`TASK-323`).
- Non-pilot boss rows in `MonsterDataSheet.xlsx` (keep B1/B3..B6/B8..B9/B11..B14 and Tutorial 100 unchanged until pilot gate).
- Downed/airborne extra damage, re-launch, wake-up i-frames, or B15 `P044_Hyper` `1.35s` hit gap / `2.50s` exhaustion.

## 3. Reference
- Plan SSOT: `docs/BOSS_COMBAT_DIFFERENTIATION_PLAN.md` §3.2, §4.2, §6 (조준과 회전), §8 (2A).

## 4. Specification & Data Contracts
- **Attack Interval (`DungeonRuntimeDomain.luau` & `BossCombatFSM.luau`)**:
  - Apply `AttackIntervalMult` strictly to the post-recovery idle wait (`baseIdleWait * attackIntervalMult`), distinct from per-pattern `CooldownSec`. If base extra delay is `0`, scale `POST_PATTERN_IDLE_SEC` with a non-negative finite floor.
- **Recovery Scaling & Floor Guarantee**:
  - `finalRecovery = math.max(patternGuaranteedRecovery, baseRecovery * recoveryMult)`.
  - Preserve existing B6–B8 extended punish windows, tail-break bonuses, wall-crash bonuses, and B15 `P044_Hyper` `2.50s` exhaustion without double-adding bonuses.
- **Track-Stop Lead Time Conversion (`BossCombatFSM.luau` / `BossMultiStageRules.luau`)**:
  - Add pure helper `BossCombatFSM.computeLockAtFromLeadTime(hitStartSec: number, leadTimeSec: number, stageStartSec: number): number` returning `math.clamp(hitStartSec - leadTimeSec, stageStartSec, hitStartSec)`.
  - Apply per-boss aiming lead-time targets for tracking attacks (pilot values: B2 `0.40s`, B7 `0.45s`, B10 `0.50s`, B15 `0.30s`; full roster table ready for B1 `0.65s`, B4 `0.55s`, B8 `0.35s` etc. without altering non-pilot behavior yet).
  - Verify multi-stage patterns compute each stage's `start`, `lockAt`, and `hitStart` independently, and enforce per-boss turn-rate limits strictly during the tracking phase (zero rotation after lock).
- **Pilot 4-Boss Sheet Values (`MonsterDataSheet.xlsx` — draft pilot tuning)**:
  - B2 Fox (102): `ChargeWidthMult = 0.90`, `ChargeSpeedMult = 1.15`, `PatternCastSpeedMult = 1.05`, `AttackIntervalMult = 0.85`, `RecoveryMult = 0.95`.
  - B7 Bull (107): `ChargeWidthMult = 1.30`, `ChargeSpeedMult = 1.00`, `PatternCastSpeedMult = 1.00`, `AttackIntervalMult = 1.00`, `RecoveryMult = 1.05`.
  - B10 Magma Rhino (110): `ChargeWidthMult = 1.60`, `ChargeSpeedMult = 0.90`, `PatternCastSpeedMult = 0.95`, `AttackIntervalMult = 1.10`, `RecoveryMult = 1.10`.
  - B15 Pomeranian (115): `ChargeWidthMult = 1.20`, `ChargeSpeedMult = 1.20`, `PatternCastSpeedMult = 1.15`, `AttackIntervalMult = 0.80`, `RecoveryMult = 0.95`.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] Unit tests verify `computeLockAtFromLeadTime`, turn-rate clamping before/after lock, attack interval scaling, and recovery floor preservation.
- [ ] Paired comparison sim tests in `tests/sim/BossNeutralPilotSim.spec.luau` prove B2 vs B15 (on shared N01/N05/N06/N08) and B7 vs B10 (on shared N03/N06/N09/N10) produce measurably different lock-to-hit timing, N06 width/speed, and punish windows under identical distance/RNG inputs.
- [ ] Regression confirms Tutorial (100), non-pilot bosses, B15 `P044_Hyper` (`1.35s`/`2.50s`), and downed/airborne hit protection remain unchanged.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-319.md and implement strictly within its Scope & Files and Data Contracts.
Edit MonsterDataSheet.xlsx for pilot rows (102, 107, 110, 115) only and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-319.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
