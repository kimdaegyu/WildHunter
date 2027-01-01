# TASK-314: Pilot Baseline & N08 Pure Retarget/Hitbox Rules

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (`scripts/verify.ps1` exit 0; 1459/1459 tests, 131 files)
- **Pillar**: BossAction
- **Prerequisites**: Complete and stabilize `TASK-312` and `TASK-313` before starting. Preserve all unrelated working tree changes.

## 1. Goal (1-2 sentences)
Record deterministic baseline timelines/selection distributions for the 4 pilot bosses (B2, B7, B10, B15) and implement pure lock-time N08 backstep-to-flying-kick retargeting and hitbox length calculation so stationary in-range targets are hit while post-lock side-steppers and out-of-range targets are cleanly missed.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau`
- `tests/unit/BossMultiStageRules.spec.luau`
- `tests/sim/BossNeutralPilotSim.spec.luau`

### Out of Scope (Do NOT touch)
- `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, client telegraph/VFX scripts (handled in `TASK-315`).
- `MonsterDataSheet.xlsx`, `BossPatternDataSheet.xlsx`, or generated `.txt` files.
- Downed/airborne extra damage, re-launch, wake-up invulnerability, or consecutive hit protection (explicitly deferred).
- `TASK-312` / `TASK-313` comedy pool or party clear changes.

## 3. Reference
- Plan SSOT: `docs/BOSS_COMBAT_DIFFERENTIATION_PLAN.md` §3.1, §8 (준비 / 1A).
- Existing `buildN08` in `src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau`.

## 4. Specification & Data Contracts
- **Inputs / Types** (add to `BossMultiStageRules.luau`):
  ```luau
  export type N08PounceResolution = {
  	originX: number,
  	originZ: number,
  	dirX: number,
  	dirZ: number,
  	endX: number,
  	endZ: number,
  	travelDist: number,
  	hitboxLength: number,
  	hitWall: boolean,
  }

  function BossMultiStageRules.resolveN08PounceAtLock(
  	backX: number,
  	backZ: number,
  	targetX: number,
  	targetZ: number,
  	fallbackDirX: number,
  	fallbackDirZ: number,
  	tailBroken: boolean,
  	arenaCenterX: number,
  	arenaCenterZ: number,
  	arenaRadius: number
  ): N08PounceResolution
  ```
- **Rules & Edge Cases**:
  1. **Start point**: Use the actual post-backstep, wall-clamped position `(backX, backZ)`.
  2. **Direction & overlap fallback**: Compute horizontal vector `(targetX - backX, targetZ - backZ)`. If horizontal distance `<= 1e-4` or non-finite, normalize `(fallbackDirX, fallbackDirZ)` (or `(0, 1)` if degenerate).
  3. **Forward distance formula**:
     - Overshoot draft = `6` studs past locked target position.
     - State cap: `40` studs when `tailBroken == false`, `26` studs when `tailBroken == true`.
     - `desiredDist = math.min(distToLockedTarget + 6, stateCap)` (clamped to `>= 8` when target is overlapping).
     - Clamp `(backX + dirX * desiredDist, backZ + dirZ * desiredDist)` against arena wall (`pad = 8` via `BossPoseRules.computeArenaClampedLungeWithWallHit`) to obtain `(endX, endZ, hitWall)` and `travelDist = distance((backX, backZ), (endX, endZ))`.
  4. **No double hitbox margin**: Set `hitboxLength = travelDist` (do NOT add an extra `+6` on top of the `+6` target overshoot). Keep width `12.0`, windup (`0.65s` normal / `0.76s` tail-broken), and recovery windows (`2.70s` / `3.10s`) preserved.
  5. **Update `buildN08`**: Use `resolveN08PounceAtLock` when `ctx.targetPositions` + `ctx.mainTargetUserId` supply a finite target position; otherwise fall back cleanly to the current `dirX/dirZ` path without double-adding `+6`.
  6. **Pilot Baseline**: In `tests/sim/BossNeutralPilotSim.spec.luau`, add deterministic baseline assertions capturing B2 (102), B7 (107), B10 (110), and B15 (115) current neutral timelines and selection distribution with injected RNG/clock so later tickets can measure diffs.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] Matrix unit test in `tests/unit/BossMultiStageRules.spec.luau` covers N08 across initial distance `0 / 9 / 18`, stationary / retreating / side-stepping post-lock, back-wall / landing-wall clamp, overlap fallback, and normal vs tail-broken (`40` vs `26` cap).
- [ ] Open-space stationary target at `0 / 9 / 18` is hit; post-lock lateral dodge, beyond-wall, and out-of-range tail-broken targets have no phantom extra reach.
- [ ] Pilot baseline test for B2, B7, B10, B15 passes deterministically in `tests/sim/BossNeutralPilotSim.spec.luau`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`).
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-314.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Preserve all unrelated working tree changes (including TASK-312/313). Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-314.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
