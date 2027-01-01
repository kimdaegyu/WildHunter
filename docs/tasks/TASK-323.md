# TASK-323: Pilot Enrage Evolution, Adaptive/Whiff Wiring & Pilot Gate Verification (B2/B7/B10/B15)

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon` *(cross-system domain/adapter wiring for adaptive tracking, party hit/whiff outcome, pilot enrage changes, and full pilot gate simulation)*
- **Fallback Escalation**: N/A (handled directly by Antigravity `Gemini Neon`).
- **Status**: DONE (`scripts/verify.ps1` exit 0 — PASS 1495/1495 tests, 132 files)
- **Pillar**: BossAction
- **Prerequisites**: `TASK-322` must be `DONE`.

## 1. Goal (1-2 sentences)
Wire per-target behavior observation, `AllMissed / HitAny / WallCrash` outcome tracking, and 1 enrage evolution per pilot boss (B2, B7, B10, B15) into `DungeonRuntimeDomain` and `DungeonRuntimeAdapter`, then validate all pilot metrics and regressions before opening full-roster rollout.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `tests/sim/BossNeutralPilotSim.spec.luau`
- `tests/sim/BossTimelines.spec.luau`

### Out of Scope (Do NOT touch)
- Non-pilot boss enrage evolutions (B1, B3..B6, B8..B9, B11..B14 — handled in `TASK-324` after pilot approval).
- Downed/airborne extra damage, re-launch, wake-up i-frames, or consecutive hit protection (deferred).
- Reviving broken tails on enrage or shortening guaranteed recovery windows.

## 3. Reference
- Plan SSOT: `docs/BOSS_COMBAT_DIFFERENTIATION_PLAN.md` §6, §7, §8 (3 & 사용자 플레이 확인 지표).

## 4. Specification & Data Contracts
- **Adaptive Behavior & Whiff Wiring**:
  1. Store `habitMemoryByUserId: { [number]: BossNeutralHabitRules.TargetHabitMemory }` on floor runtime state; clone in `copyFloor`, clear departing users on leave, and wipe on encounter teardown/reset.
  2. Record server-observed behaviors at exchange boundaries only (never mutate in-flight attack direction/selection) and pass target memory into neutral pattern weighting.
  3. Track per-cast hit count (`castHitUserCount`) and `wallCrashed` flag; on active window end, resolve `AllMissed` vs `HitAny` vs `WallCrash` via `BossCombatFSM.resolveAttackOutcomeExposure` so whiff bonus applies only when `castHitUserCount == 0` and never stacks with wall crash.
- **Pilot Enrage Evolution (1 Change per Pilot Boss, Existing HP Threshold)**:
  1. **B2 Fox (102)**: Increase backstep-counter (`N08` / `N17`) preference weight on next safe exchange.
  2. **B7 Bull (107)**: Unlock `N18` (`N06 -> N06`) return charge on next safe exchange (wall crash still cancels step 2).
  3. **B10 Magma Rhino (110)**: Enhance magma trail persistence ONLY when escape-lane check passes.
  4. **B15 Pomeranian (115)**: Unlock `N20` (`N01 -> N08 -> N06`) 3-step combo on next safe exchange (still forbidden back-to-back with `P044_Hyper`).
  5. **Invariants**: Apply enrage unlocks/weights starting at the NEXT safe exchange; NEVER regenerate a broken tail; NEVER shrink guaranteed recovery windows or break existing HP signatures / comedy gimmicks.
- **Pilot Gate Metrics (in `BossNeutralPilotSim.spec.luau`)**:
  - Assert and log before/after comparison metrics for B2, B7, B10, B15: attack selection distribution, average combo length, lock-to-hit time, player regain-control timing, and punish window length (`nextDangerStart - max(playerControlAt, reachPunishAt, bossExposeStart)`).

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Sim tests verify adaptive response changes next-exchange distribution when player repeats a behavior, party `HitAny` suppresses whiff bonus, `WallCrash` does not double-stack, and all 4 pilot enrage evolutions preserve tail-break rewards, signatures, comedy gimmicks, and downed protection.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Gemini Neon` (Antigravity direct)**
```text
Read docs/tasks/TASK-323.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-323.md` to `DONE` (with pass totals). Report changed files, exit code, pilot metrics summary, and the user Studio playtest checklist from docs/BOSS_COMBAT_DIFFERENTIATION_PLAN.md §8 concisely.
```
