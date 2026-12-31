# TASK-290: G04 Kettlebell Disaster Server Authority, Swept/Bounce Hit Detection, Prop Mounting & Sync

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon` *(cross-system server/domain authority, `DungeonRuntimeDomain` G04 selection/stepping/off-balance counter-topple with Death > TailBreak > ExternalInterrupt priority, `DungeonRuntimeAdapter` `G04DisasterKettlebell` two-hand mounting -> slip-launch separation -> swept flight & wall-bounce AoE single-hit dedupe, animation driving, and client packet/state sync)*
- **Fallback Escalation**: Owned directly by Antigravity (`Gemini Neon`).
- **Status**: DONE (BossGymComedy 91/91, full verification 1361/1361 across 131 files, exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Integrate **G04: Kettlebell Disaster (`케틀벨 투척`)** end-to-end on the server across `DungeonRuntimeDomain` and `DungeonRuntimeAdapter` so B13 Polar Bear (`113`) and B15 Cute Pomeranian (`115`) pick up `G04DisasterKettlebell` (`GymHandSide = "BothKettlebell"`), accelerate through 3 swings, lock a straight-line + wall-bounce trajectory toward the arena target, slip-launch the kettlebell at `11/30s` with single-hit swept flight + bounce-landing damage, stumble into `SlipRecoil` (`Boss_Common_Brake`) -> `OffBalance` (`Boss_Common_Stun_Loop`), and topple into `5.0s` `GroggyExpose` when countered — with strict Death > TailBreak > ExternalInterrupt priority and guaranteed cleanup on every exit path.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` *(extend `ComedyStepContext` with optional `aimTargetX`/`aimTargetZ`; add G04 outcome/event fields; spawn/step G04 kettlebell FSM with frozen `boss.maxHp` counter threshold; accumulate valid `appliedHpDamage` ONLY during `SlipRecoil` / `OffBalance` with strict Death > TailBreak > ExternalInterrupt > CounterTopple priority; cancel flying projectile hazard on topple/death/tail-break/interrupt; transition to `5.0s` `GroggyExpose` on `KettlebellToppleKnockdown` or clean recovery on `KettlebellRecovered`)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(clone `ServerStorage.Prefabs.GymProps.G04DisasterKettlebell` with whitebox fallback; scale by `kettlebellScale = BossScale` and seat at `restOffsetY = 0.81`; mount via `GymHandSide = "BothKettlebell"` for 60 FPS `BossCutsceneDriver.pivotKettlebellToHands`; detach on `ComedyKettlebellSlipLaunched` and animate tumbling flight/bounce via `sampleKettlebellProjectile`; run swept-segment flight hit detection & wall-bounce landing AoE with per-player single-hit dedupe through `Present.applyPhase2Hit`; drive `Boss_Gym_Exercise_KettlebellSwing`, `Boss_Common_Brake`, `Boss_Common_Stun_Loop`, and `Boss_Gym_Defeat_FallBack`; broadcast `G04Kettlebell*` packets and extend `DungeonStateSync.boss.comedy`)*
- `tests/unit/BossGymComedyDomain.spec.luau` *(extend with deterministic Lune server-authority integration tests covering G04 spawn/run/3-swing aim-lock/slip-launch/wall-bounce/landing/recovery flow, `SlipRecoil` + `OffBalance` counter-topple -> `5.0s` `GroggyExpose` (ignoring swing-phase damage and canceling active projectile on early topple), Death & Tail-break priority across `Swinging` / `OffBalance` / `ToppleFall`, and reset/timeout cleanup)*

### Out of Scope (Do NOT touch)
- Client HUD callouts, localization (`WildHunter.csv`), telegraph/flight/bounce/sweat VFX, and SFX (`SoundDataSheet.xlsx`) (`TASK-291`, owned by Cursor `Grok 4.7 High`)
- `BossGymComedyRules.luau`, `BossClipTimingConfig.luau`, `ConstDataSheet.xlsx`, `DungeonTableLoader.luau` (`TASK-289` already DONE)
- `BossCutsceneDriver.luau` *(already tracks `GymHandSide = "BothKettlebell"` via `pivotKettlebellToHands` and `"KettlebellGrip"`!)*
- Any lobby / Pen / CompanionGradeVisual / Environment files
- Roblox Studio prefabs (`TASK-288` already DONE), `Boss.model.json`, or `default.project.json`

## 3. Reference
- Pure rules & types: `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` (`TASK-289`)
- Studio prefab & clip measurements: `docs/tasks/TASK-288.md` (`ServerStorage.Prefabs.GymProps.G04DisasterKettlebell`, `restOffsetY = 0.81`, `bodyRadiusStuds = 1.40`, `kettlebellScale = BossScale`, `Boss_Gym_Exercise_KettlebellSwing` `59/30s`, `swingReleaseSec = 11/30s`, `Boss_Common_Brake` -> `Boss_Common_Stun_Loop`)
- Design rules: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 2, Section 4 `G04 Kettlebell Disaster`, Section 6 `구현 시 지킬 사항`)

## 4. Specification & Data Contracts
- **Server Authority & Single-Resolution Rules**:
  1. `DungeonRuntimeDomain` selects among unused `{ "G02", "G03", "G01", "G04" }` strictly AFTER signature budget slots & B15 `P035` reservation (`HP <= 0.30`).
  2. `createKettlebellState` freezes `counterThreshold = computeKettlebellCounterThreshold(boss.maxHp, comedyCfg)` at G04 spawn.
  3. Valid `appliedHpDamage` accumulates toward `counterThreshold` ONLY during `SlipRecoil` or `OffBalance`. Reaching threshold transitions immediately to `ToppleFall` (`1.15s`, cancelling any active flying/bouncing projectile hazard) -> `BossCombatFSM.applyComedyKnockdown` (`5.0s` `GroggyExpose`).
  4. Missing the counter window resolves cleanly into `Resolved_Recovered` with zero rage buff.
  5. Straight-line swept flight hits (`"Dodge"`) and wall-bounce landing AoE hits (`"JumpOrDodge"`) share per-instance player hit dedupe (`visual.g04KettlebellHitUsers`) so no player can be double-hit by the same kettlebell.
  6. Boss death has exclusive priority over `ToppleFall` / `OffBalance`; Tail break during any G04 subPhase cancels G04 cleanly (halting active projectile hazard and granting zero knockdown); encounter reset/timeout/leave destroys `G04DisasterKettlebell` and clears `activeComedy`.
- **Server -> Client Packet Contract (for `TASK-291`)**:
  - `G04KettlebellSpawn`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = kettlebellX, originZ = kettlebellZ, floorY, kettlebellScale, totalSwings, counterThreshold }`
  - `G04KettlebellRun`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossX, originZ = bossZ, targetX = kettlebellX, targetZ = kettlebellZ, floorY }`
  - `G04KettlebellSwing`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossX, originZ = bossZ, floorY, swingIndex, totalSwings, swingSpeedMult, kettlebellScale }`
  - `G04KettlebellAimLock`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = traj.startX, originZ = traj.startZ, impactX = traj.impactX, impactZ = traj.impactZ, bounceX = traj.bounceX, bounceZ = traj.bounceZ, lineHalfWidth = traj.lineHalfWidth, bounceRadius = traj.bounceRadius, flightDurationSec = traj.flightDurationSec, bounceDurationSec = traj.bounceDurationSec, floorY }`
  - `G04KettlebellLaunch`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = traj.startX, originZ = traj.startZ, impactX = traj.impactX, impactZ = traj.impactZ, bounceX = traj.bounceX, bounceZ = traj.bounceZ, lineHalfWidth = traj.lineHalfWidth, bounceRadius = traj.bounceRadius, flightDurationSec = traj.flightDurationSec, bounceDurationSec = traj.bounceDurationSec, floorY, kettlebellScale }`
  - `G04KettlebellWallBounce`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = traj.impactX, originZ = traj.impactZ, targetX = traj.bounceX, targetZ = traj.bounceZ, bounceRadius = traj.bounceRadius, bounceDurationSec = traj.bounceDurationSec, floorY }`
  - `G04KettlebellBounceLand`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = traj.bounceX, originZ = traj.bounceZ, bounceRadius = traj.bounceRadius, floorY }`
  - `G04KettlebellOffBalance`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossX, originZ = bossZ, floorY, offBalanceSec, counterThreshold }`
  - `G04KettlebellTopple`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossX, originZ = bossZ, floorY, kettlebellScale }`
  - `G04KettlebellEnd`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossX, originZ = bossZ, floorY, reason }`
  - `DungeonStateSync` `boss.comedy` when `G04`: `{ patternId = "G04", subPhase, instanceId, swingIndex, totalSwings, projectilePhase, counterDamageDealt, counterThreshold }`

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossGymComedyDomain.spec.luau` passes all G02 + G03 + G01 + G04 server-authority, aim-lock/slip-launch/bounce, off-balance counter-topple, Tail-break/death priority, and reset/timeout cleanup tests.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).
- [x] Zero Roblox engine globals inside `DungeonRuntimeDomain.luau`.

## 6. Handoff Prompt (Copy & Paste)
> Executed directly by Antigravity (`Gemini Neon`) in this session.
