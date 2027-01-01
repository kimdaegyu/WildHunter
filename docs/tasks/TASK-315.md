# TASK-315: N08 Lock-Time Server Movement & Stage Sync (Adapter)

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon` *(cross-system server domain + adapter lock-time movement and telegraph synchronization)*
- **Fallback Escalation**: N/A (handled directly by Antigravity `Gemini Neon`).
- **Status**: DONE (`scripts/verify.ps1` exit 0 — PASS 1461/1461 tests, 131 files)
- **Pillar**: BossAction
- **Prerequisites**: `TASK-314` must be `DONE`.

## 1. Goal (1-2 sentences)
Wire `BossMultiStageRules.resolveN08PounceAtLock` into `DungeonRuntimeAdapter` and `DungeonRuntimeDomain` so N08 locks target position once after the wall-clamped backstep, aligns server dash movement with the locked hitbox/telegraph, and hits each target at most once per active window.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `tests/sim/BossNeutralPilotSim.spec.luau`

### Out of Scope (Do NOT touch)
- `N06` charge width/speed or `MonsterDataSheet.xlsx` (handled in `TASK-316`/`TASK-317`).
- Client VFX/afterimage scaling (handled in `TASK-318`).
- Downed/airborne extra damage, re-launch, or wake-up i-frames (deferred).
- B15 `N06_DropKick` behavior (distinct from N08).

## 3. Reference
- Plan SSOT: `docs/BOSS_COMBAT_DIFFERENTIATION_PLAN.md` §3.1, §8 (1A).
- Pattern lock flow in `DungeonRuntimeAdapter.luau` (`didLock` branch near `P002_Magma` / `N07`).

## 4. Specification & Data Contracts
- **Lock-Time Sync Contract**:
  1. When `nextStage.patternCode == "N08"` locks (`didLock == true` at `backstepEnd + 0.30s`):
     - Read the boss's actual post-backstep, wall-clamped position `(visual.bossX, visual.bossZ)`.
     - Read the locked target's position once (`Present.targetPosition(targetUserId)`).
     - Call `BossMultiStageRules.resolveN08PounceAtLock(...)` with `brokenParts.Tail == true` and current arena bounds.
     - Update `nextStage.originX`, `nextStage.originZ`, `nextStage.dirX`, `nextStage.dirZ`, `nextStage.geometry.length = resolved.hitboxLength`, `plan.lockedChargeEndX = resolved.endX`, `plan.lockedChargeEndZ = resolved.endZ`, and `plan.chargeHitsWall = resolved.hitWall`.
  2. **Post-Lock Immutability**: After `didLock`, neither direction nor destination changes. On `HitStart` of N08, dash the boss smoothly from `(nextStage.originX, nextStage.originZ)` to `(plan.lockedChargeEndX, plan.lockedChargeEndZ)` instead of applying a divergent hardcoded `moveDist2`.
  3. **Domain Alignment**: Ensure `DungeonRuntimeDomain.luau` N08 pattern tuning does not apply a conflicting `moveDist2` delta that fights `lockedChargeEndX/Z`.
  4. **Single-Hit Guarantee**: Ensure a player hit during the N08 active stage cannot be damaged twice in the same active window. Preserve normal vs tail-broken windup (`0.65s` / `0.76s`) and recovery windows.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Domain/sim tests verify N08 lock-time retargeting, post-lock immutability, wall-clamped trajectory shortening, tail-broken cap (`26`), and single-hit deduplication.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Gemini Neon` (Antigravity direct)**
```text
Read docs/tasks/TASK-315.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-315.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
