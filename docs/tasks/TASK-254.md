# TASK-254: Boss Rear-Flank Tail Hunting, Tail-Break Knockdown (Wiggle Rollback), and Stun Dizzy VFX/SFX

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (Boss 256/256, full verification 1202/1202 across 125 files, exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Make flanking behind bosses to strike and sever their `Tail` genuinely achievable and rewarding: lower turret-like boss turn speed, add post-recovery turn inertia, tighten `N03` hitbox, elevate `Tail` into a `Weak (1.45x)` breakable part that immediately triggers a `5.5s` `KnockedDown` (`1.5x` `GroggyExpose`) burst window with the restored grounded floor-wiggle pose (Way A), and attach orbiting dizzy-star VFX + `BossDizzySpin` SFX while `Stunned` (keeping the current `Stunned` animation unchanged).

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Table/BossPartDataSheet.xlsx` *(update all 16 boss `Tail` rows: `HitZone = Weak`, `HitZoneMult = 1.45`, `BreakThresholdRatio = 0.17`, `PartBreakFlinchSec = 5.5`; run `scripts/sync-content.ps1 -TablesOnly`)*
- `src/ReplicatedStorage/Shared/Table/BossPatternDataSheet.xlsx` *(tighten `N03` rows from wide 15.5-stud `Circle` to forward `Cone` `HitboxRange = 16`, `HitboxWidth = 95`; pull `TrackStopSec` earlier: `N02` `1.5 -> 0.90`, `N03` `0.65 -> 0.45`, `N08` `0.85 -> 0.60`; run `scripts/sync-content.ps1 -TablesOnly`)*
- `src/ReplicatedStorage/Shared/Rules/BossCombatFSM.luau` *(Tail break -> immediate `KnockedDown` with `GroggyExpose` `1.5x` without mutating `knockdownThreshold`; add pure `resolveTurnRate` & `computePostRecoveryTurnDelay` helpers)*
- `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau` *(Way A knockdown rollback: `resolveSkinnedKnockdownPose` restores grounded lying pose + `computeKnockdownWiggleRollDeg` comical wiggle + anti-sink safety)*
- `src/ReplicatedStorage/Shared/Rules/BossHitboxRules.luau` *(add pure `isAttackerBehindBoss` rear 120° arc check and `preferRearTail` tie-break bonus for unbroken `Tail`)*
- `src/ServerScriptService/Server/Adapters/GymTailAssets.luau` *(scale `Round` tail collider radius +35% and lower Y offset by 0.6 studs so gorilla/bear/chick tails register cleanly on melee swings)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(use `BossCombatFSM.resolveTurnRate`, enforce post-recovery `turnLockedUntil` inertia, apply Way A grounded wiggle knockdown pose, keep `Boss_Common_Stun_Loop` unchanged for `Stunned`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau` *(pass rear-flank `preferRearTail` into `BossHitboxRules.selectBestPart`; allow player `Dodge` roll to pass cleanly past boss body collision without snagging)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau` *(while a tracked arena boss is in `Stunned`, render orbiting `VFX_Boss_DizzyStars` above head reusing `BossCutsceneRules.computeDizzyStarOffset` + play periodic/looped `BossDizzySpin` SFX; clean up immediately on exit/reset/despawn)*
- `tests/unit/BossCombatFSM.spec.luau`, `tests/unit/BossPoseRules.spec.luau`, `tests/unit/BossHitboxRules.spec.luau`

### Out of Scope (Do NOT touch)
- Do NOT change `Boss_Common_Stun_Loop` animation clip or `Boss.model.json` AnimationIds (`Stunned` animation stays as-is).
- Do NOT change ground telegraph visuals, `N07`/`N09` visual modes, or boss neon highlights (`TASK-255`).
- Do NOT change `P056`, `P058`, `P046` signature gimmick rules or timeout HUD banners (`TASK-256`).
- Do NOT change `Q/E/R` conditional skill bonuses, damage popup tiers, or KO/level-up modal ordering (`TASK-257`).
- Do NOT hand-edit generated `.txt` table files; always edit `.xlsx` and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.

## 3. Reference
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossCutsceneDriver.luau` (`spawnDizzyFolder` / `layoutDizzy`, lines 460–498) — reuse exact dizzy-star visual pattern & `BossCutsceneRules.computeDizzyStarOffset` math for `Stunned`.
- `src/ReplicatedStorage/Shared/Table/SoundDataSheet.txt` (row 40 `BossDizzySpin`) — already registered; no new sound row required.
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` (lines 74, 8698–8712, 9084–9100).

## 4. Specification & Data Contracts
- **Pure `BossCombatFSM.luau` Additions & Changes**:
  ```luau
  -- Raise GroggyExpose damage multiplier from 1.25 to 1.50 for decisive Large burst windows.
  -- local GROGGY_DAMAGE_MULT = 1.50

  function BossCombatFSM.resolveTurnRate(monsterId: number?): number
  -- Heavy bosses (104, 105, 106, 107, 110, 111, 113, 114): 1.8
  -- Agile bosses (101, 102, 103, 108, 109, 115): 2.8
  -- Tutorial & medium/default (100, 112, nil): 2.2

  function BossCombatFSM.computePostRecoveryTurnDelay(patternCategory: string?, tailBroken: boolean?): number
  -- Base 0.55s; heavy categories ("Melee", "Charge", "LeapSlam", "AoE"): 0.70s;
  -- if tailBroken == true then +0.15s. Clamped to [0.45, 0.95].
  ```
  - **Tail Break -> Immediate KnockedDown Burst**:
    - When `brokenPartId ~= nil` (or `pendingPartBreak == true`) and not `bossKilled`, not `triggeredKnockdown`, not `triggeredStun`, not `holdPattern`:
      1. Compute `downSec = math.max(5.5, flinchDuration(partConfig and partConfig.partBreakFlinchSec))`.
      2. Call `enterStatus(nextState, "KnockedDown", downSec)` and set `nextState.damageStateOverride = "GroggyExpose"`.
      3. Do **NOT** modify `nextState.knockdownAccum` or `nextState.knockdownThreshold` (preserve normal knockdown accumulation separately).
      4. Return `triggeredPartBreakStagger = true` AND `triggeredKnockdown = true` (keep `brokenPartId` and `bonusDrop` intact).
- **Pure `BossPoseRules.luau` Additions & Changes (Way A Rollback)**:
  ```luau
  function BossPoseRules.computeKnockdownWiggleRollDeg(elapsedSec: number, durationSec: number?): number
  -- Finite guards: invalid/negative -> 0.
  -- Smooth ramp-in over 0..0.35s, ramp-out over final 0.45s (if durationSec > 0.8),
  -- oscillates via math.sin(elapsedSec * 7.5) * 11.0, clamped to [-12, 12].

  function BossPoseRules.resolveSkinnedKnockdownPose(
      phase: string,
      standingFootOffset: number,
      lyingHalfHeight: number?,
      hasAuthoredKnockdownClip: boolean?,
      elapsedSec: number?,
      statusDurationSec: number?
  ): (boolean, number, number, number)
  ```
  - When `phase == "KnockedDown"`: ALWAYS return `useFaceDownOverride = true`, `pitchDeg = 90`, `rollDeg = BossPoseRules.computeKnockdownWiggleRollDeg(elapsedSec or 0, statusDurationSec)`, and anti-sink `rootOffsetY = clampedLying - standingFootOffset` (ignoring `hasAuthoredKnockdownClip` so Way A floor-lying wiggle always applies without ground clipping).
  - For any other phase (`Stunned`, `Idle`, etc.): return `false, 0, 0, 0`.
- **Pure `BossHitboxRules.luau` Additions**:
  ```luau
  function BossHitboxRules.isAttackerBehindBoss(
      attackerPos: Vec3,
      bossPos: Vec3,
      bossForward: Vec3,
      rearHalfAngleDeg: number?
  ): boolean
  -- Projects (attackerPos - bossPos) and bossForward onto XZ plane.
  -- Returns true when dot(unitToAttacker, unitForward) <= -math.cos(math.rad(rearHalfAngleDeg or 60)).
  -- Degenerate/zero vectors or NaN/Inf -> false.

  function BossHitboxRules.selectBestPart(
      candidates: { PartHitCandidate },
      attackerPos: Vec3,
      attackDir: Vec3,
      strikeCenter: Vec3,
      preferRearTail: boolean?
  ): PartSelectResult?
  -- When preferRearTail == true and candidate.partId == "Tail" and candidate.isBroken ~= true,
  -- add +2.20 tie-break bonus so rear swings consistently hit Tail over torso parts.
  ```
- **Adapter & Client Rules**:
  1. `DungeonRuntimeAdapter.luau`: Track `visual.turnLockedUntil: number?`; when boss transitions out of `Recovery -> Idle`, set `visual.turnLockedUntil = now + BossCombatFSM.computePostRecoveryTurnDelay(prevPatternCategory, isTailBroken)`. Skip yaw turning while `now < visual.turnLockedUntil`. Use `BossCombatFSM.resolveTurnRate(bossMonsterId)` instead of hardcoded `C.BOSS_TURN_RATE = 5`.
  2. `DungeonRuntimeAdapter.luau`: In `renderBossTransform` / `updateBossTargets`, pass `boss.phaseElapsed` and `boss.statusDuration` to `BossPoseRules.resolveSkinnedKnockdownPose` so the boss visibly lies flat and wiggles on the ground with zero clipping. Keep `Stunned` using its existing animation untouched.
  3. `BossTelegraphController.luau`: Track active stun dizzy folders per boss model (`stunDizzyByBoss`). When a boss enters `BossPhase == "Stunned"`, spawn `VFX_Boss_DizzyStars` above head (5 orbiting stars + halo, updated in `RenderStepped` via `BossCutsceneRules.computeDizzyStarOffset`) and play `SoundManager.playCue("BossDizzySpin")` on enter + every `1.35s` while stunned. Destroy folder and stop timer immediately on phase change, boss reset, or `model.Destroying`.
  4. `BossMultiStageRules.luau`: Keep `N03` stage geometry aligned with the tightened `Cone` (`radius = 16`, `halfAngleDeg = 47.5`) so server hit detection matches `BossPatternDataSheet.xlsx`.
  5. **Edge Cases**: NaN/Inf inputs in pure rules return safe defaults (`0` / `false`); rapid consecutive stun/knockdown or boss death cleans up dizzy VFX with zero orphan instances; `PendingStatusBreak == "PartBreak"` releasing after `SuperArmorHard` still triggers `KnockedDown` (`GroggyExpose`) cleanly.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `BossCombatFSM.spec.luau` verifies: `Tail` break enters `KnockedDown` (`>= 5.5s`, `GroggyExpose` `1.5x`) without mutating `knockdownThreshold`; `resolveTurnRate` returns heavy/medium/agile rates; `computePostRecoveryTurnDelay` returns clamped delays with tail-broken bonus.
- [x] `BossPoseRules.spec.luau` verifies: `resolveSkinnedKnockdownPose` returns `true, 90, wiggleRoll, antiSinkY` even when `hasAuthoredKnockdownClip == true`; `computeKnockdownWiggleRollDeg` stays within `[-12, 12]`, eases at edges, and handles NaN/0 safely.
- [x] `BossHitboxRules.spec.luau` verifies: `isAttackerBehindBoss` across rear 120° arc, flank, front, and degenerate inputs; `selectBestPart(..., true)` prioritizes unbroken `Tail` from behind and drops boost once broken.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` succeeds cleanly.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content checks + all `lune` tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-254.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
After updating BossPartDataSheet.xlsx and BossPatternDataSheet.xlsx, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-254.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
