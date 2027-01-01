# TASK-317: Single-Timeline Speed & N06 Charge Width/Speed Domain-Adapter Sync

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon` *(cross-system domain + adapter + network telegraph payload synchronization)*
- **Fallback Escalation**: N/A (handled directly by Antigravity `Gemini Neon`).
- **Status**: DONE (`scripts/verify.ps1` exit 0 — PASS 1468/1468 tests, 131 files)
- **Pillar**: BossAction
- **Prerequisites**: `TASK-316` must be `DONE`.

## 1. Goal (1-2 sentences)
Plumb the boss speed and charge multipliers from `MonsterDataSheet` through `DungeonRuntimeDomain` and `DungeonRuntimeAdapter` into `BossMultiStageRules` so server hitboxes, FSM clocks, wall-crash termination, and client telegraph packets share one single-source timeline and N06 charge width/speed.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `tests/sim/BossNeutralPilotSim.spec.luau`
- `tests/sim/BossTimelines.spec.luau`

### Out of Scope (Do NOT touch)
- Client VFX rendering internals in `BossTelegraphController.luau` (handled in `TASK-318`).
- `MonsterDataSheet.xlsx` pilot balance tuning values (handled in `TASK-319` after client width visuals sync).
- Downed/airborne extra damage or re-launch (deferred).

## 3. Reference
- Plan SSOT: `docs/BOSS_COMBAT_DIFFERENTIATION_PLAN.md` §3.2, §4.2, §8 (1B).

## 4. Specification & Data Contracts
- **Single-Timeline Wiring**:
  1. Pass `neutralSpeedMult = monster.attackSpeedMult`, `patternCastSpeedMult = monster.patternCastSpeedMult`, `chargeWidthMult = monster.chargeWidthMult`, `chargeSpeedMult = monster.chargeSpeedMult`, and `recoveryMult = monster.recoveryMult` into `CastPlanContext` when building boss plans.
  2. Prevent double multiplication: when a `CastPlan` already baked speed into stage timestamps (`plan.syncFsmTiming == true`), FSM stepping MUST NOT re-multiply by `attackSpeedMult` or `enrageSpeedMult`.
  3. Synchronize FSM `telegraphSec`, `hitStartSec`, `hitEndSec`, `recoveryEndSec`, and N06 dash lerp duration (`hitEnd - hitStart`) with the resolved `CastPlan`.
- **Charge Width & Escape Safety**:
  1. Server line hitbox checks `halfWidth = finalWidth * 0.5` on both sides of the locked centerline.
  2. Include `finalWidth` in the telegraph/charge packet sent to clients so `TASK-318` can render matching dust/afterimage/shockwave width before lock-on.
  3. When arena shrink or active ground hazards would leave no viable escape lane for `finalWidth`, clamp `finalWidth` down (or exclude N06 if still un-escapable).
  4. On wall crash, terminate the active charge path and emit a single wall-crash event (no duplicate triggers, no phantom post-wall hit or trail).

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Tests verify N06 width boundary inside/outside (`halfWidth - eps` hit vs `halfWidth + eps` miss), wall-crash single-trigger cancellation, escape-lane width clamp under shrunk arena, and zero double-speed multiplication.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Gemini Neon` (Antigravity direct)**
```text
Read docs/tasks/TASK-317.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-317.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
