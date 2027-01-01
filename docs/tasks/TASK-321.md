# TASK-321: Pilot Combos Wiring (B2 N17, B7 N18, B10 N16, B15 N20) & Domain/Adapter Sync

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon` *(multi-step combo state machine across BossMultiStageRules, Domain, and Adapter with safe cancellation & gimmick/signature handoff)*
- **Fallback Escalation**: N/A (handled directly by Antigravity `Gemini Neon`).
- **Status**: DONE (`scripts/verify.ps1` exit 0 — PASS 1484/1484 tests, 132 files)
- **Pillar**: BossAction
- **Prerequisites**: `TASK-320` must be `DONE`.

## 1. Goal (1-2 sentences)
Build and wire the 4 pilot neutral combos sequentially (`B2 N17` -> `B7 N18` -> `B10 N16` -> `B15 N20`) by reusing existing neutral animations/markers, with readable continuation tells, safe mid-combo cancellation (wall crash, tail break, CC, target loss, reset), and preserved signature/comedy gimmick priority.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau`
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `src/ReplicatedStorage/Shared/Table/MonsterDataSheet.xlsx` (enable pilot combo counts/chance for B2/B7/B10/B15; sync via `scripts/sync-content.ps1 -TablesOnly`)
- `tests/sim/BossNeutralPilotSim.spec.luau`
- `tests/sim/BossTimelines.spec.luau`

### Out of Scope (Do NOT touch)
- Non-pilot combos (`N11..N15`, `N19`) and non-pilot bosses (deferred until pilot validation passes).
- Adaptive player-behavior tracking, whiff rewards, or enrage unlocks (handled in `TASK-322`/`TASK-323`).
- Downed/airborne extra damage or re-launch (deferred).

## 3. Reference
- Plan SSOT: `docs/BOSS_COMBAT_DIFFERENTIATION_PLAN.md` §5, §8 (2B).

## 4. Specification & Data Contracts
- **4 Pilot Combo Implementations (Reuse Existing Animations & Markers)**:
  1. **B2 `N17` (`N01 -> N08`)**: Quick jab (light stagger, readable backstep continuation cue) -> N08 lock-time flying kick -> full punish window. Verify felt difference vs legacy `followUpAfterCode`.
  2. **B7 `N18` (`N06 -> N06`)**: First charge with readable brake-turn cue -> return charge -> full punish window. **Wall-crash override**: if step 1 hits the wall, cancel step 2 immediately and prioritize existing wall-crash stun/down reward.
  3. **B10 `N16` (`N10 -> N06`)**: Ranged attack -> wide magma-rhino charge with readable line width -> full punish window.
  4. **B15 `N20` (`N01 -> N08 -> N06`)**: Light jab -> return kick -> through-dropkick -> clear exhaustion window. Forbid consecutive placement with `P044_Hyper`.
- **Combat Safety & Cancellation Rules**:
  1. Intermediate hits prefer light stagger; heavy knockback/launch goes on the final step only. Every distinct dodge input gap respects `>= 1.30s` and preserves existing hit protection (no forced chain hits).
  2. On wall crash, tail-break invalidating a pending step, boss CC (stun/knockdown), target loss/departure, or encounter reset, immediately cancel remaining combo steps and clean up any queued hit/afterimage state so zero stale hits fire after cancel/restart.
  3. Never snap a locked strike onto a different player if the target leaves mid-step.
  4. Check pending HP signature slots and comedy gimmicks at safe exchange boundaries; combos must never consume signature slots or starve first-clear/repeat-clear comedy gimmicks.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Sim tests verify all 4 pilot combos (`N17`, `N18`, `N16`, `N20`) including B7 N18 wall-crash step-2 cancel, B15 N20/P044_Hyper separation, mid-combo target leave/boss CC/reset cleanup, and zero signature/comedy starvation.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Gemini Neon` (Antigravity direct)**
```text
Read docs/tasks/TASK-321.md and implement strictly within its Scope & Files and Data Contracts.
Edit MonsterDataSheet.xlsx for pilot rows only and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-321.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
