# TASK-294: G06 Treadmill Overdrive Server Authority, Speed-Button Hit Routing, Belt Grounding, Rear Launch & Party Sync

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon` *(cross-system server/domain authority, `DungeonRuntimeDomain` G06 selection/stepping/speed-button escalation with Death > TailBreak > ExternalInterrupt priority, `DungeonRuntimeAdapter` `G06OverdriveTreadmill` spawning & `BossGimmickTarget` hit routing, belt-grounded boss positioning with `TASK-292` contact trims, speed-tier animation driving, backward flail launch + yaw-corrected wall rebound, treadmill despawn on launch, and client packet/state sync)*
- **Fallback Escalation**: Owned directly by Antigravity (`Gemini Neon`).
- **Status**: DONE (PASS 1377/1377 tests across 131 files, exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Integrate **G06: Treadmill Overdrive (`러닝머신 폭주`)** end-to-end on the server across `DungeonRuntimeDomain` and `DungeonRuntimeAdapter` so B13 Polar Bear (`113`) and B15 Cute Pomeranian (`115`) mount `G06OverdriveTreadmill`, respond to melee hits on its front `Hitbox` by escalating speed `10 → 20 → 40 → 80 → 999` (debounced `0.45s`), despawn the treadmill and launch backward (`Boss_Common_Knockdown_Flail_Loop`) into the outer arena wall on `999`, rebound cleanly with `TASK-292`'s wall-parallel yaw correction into `Boss_Gym_Defeat_FallBack` -> `5.0s` `GroggyExpose`, and clean up cleanly on every exit path with strict `Death > TailBreak > ExternalInterrupt` priority.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` *(add `ComedyTreadmillHitOutcome`, `applyComedyTreadmillHit`, G06 `FloorStepEvent` kinds & fields, G06 selection/spawning, stepping across `TreadmillDrop -> RunningToTreadmill -> RunningOnBelt -> OverdriveSpin -> LaunchingBackward -> WallCrashFall -> Resolved_WallCrashed / Resolved_Finished`, `BossCombatFSM.applyComedyKnockdown` (`5.0s` `GroggyExpose`), and `Death > TailBreak > ExternalInterrupt` cancellation)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(clone `ServerStorage.Prefabs.GymProps.G06OverdriveTreadmill` with whitebox fallback; register `GimmickKind = "TreadmillSpeedButton"` for `BossGimmickTarget` melee hit routing to `applyComedyTreadmillHit`; drive boss belt-grounded Y with `TASK-292` downward contact trims, tier animation clips & playback speeds `Walk 1.05 -> Chase 1.15 -> Sprint 1.35 / 1.80 / 2.20`, treadmill despawn on `ComedyTreadmillLaunched`, backward airborne launch `Flail 1.30` + wall-parallel rebound yaw + `FallBack 1.00`; broadcast `G06Treadmill*` packets and extend `DungeonStateSync.boss.comedy`)*
- `tests/unit/BossGymComedyDomain.spec.luau` *(extend with deterministic Lune server-authority integration tests covering G06 spawn/run/mount/4-hit speed escalation (`10->20->40->80->999`, cooldown debounce, invalid hits outside `RunningOnBelt`)/overdrive launch/wall crash -> `5.0s` `GroggyExpose`, ignored-treadmill clean `Resolved_Finished`, Death & Tail-break priority across `RunningOnBelt` / `LaunchingBackward` / `WallCrashFall`, and reset/timeout cleanup)*

### Out of Scope (Do NOT touch)
- Client HUD callouts, localization (`WildHunter.csv`), belt-slat/LED/spark/debris VFX, and SFX (`SoundDataSheet.xlsx`) (`TASK-295`, owned by Cursor `Grok 4.7 High`)
- `BossGymComedyRules.luau`, `BossClipTimingConfig.luau`, `ConstDataSheet.xlsx`, `DungeonTableLoader.luau` (`TASK-293` already DONE)
- Any lobby / Pen / CompanionGradeVisual / Environment files
- Roblox Studio prefabs (`TASK-292` already DONE), `Boss.model.json`, or `default.project.json`

## 3. Reference
- Pure rules & types: `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` (`TASK-293`)
- Studio prefab, belt contact trims, clips & wall-rebound correction: `docs/tasks/TASK-292.md` (`ServerStorage.Prefabs.GymProps.G06OverdriveTreadmill`, `treadmillScale = 2 * bossScale`, `beltTopY = 1.28`, `bossDeckOffsetZ = 1.55`, B13/B15 contact trims & rebound profiles, despawn on launch)
- Design rules: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 2, Section 4 `G06 Treadmill Overdrive`, Section 6 `구현 시 지킬 사항`)

## 4. Specification & Data Contracts
- **Server Authority & Single-Resolution Rules**:
  1. `DungeonRuntimeDomain` selects among unused `{ "G02", "G03", "G01", "G04", "G06" }` strictly AFTER signature budget slots & B15 `P035` reservation (`HP <= 0.30`).
  2. `applyComedyTreadmillHit` validates dungeon membership, alive boss, non-downed boss participant, active `G06` in `RunningOnBelt`, and `BossGymComedyRules.hitTreadmillSpeedButton` cooldown debounce (`0.45s`).
  3. Reaching speed tier `5` (`999`) enters `OverdriveSpin` (`0.45s`) -> `LaunchingBackward` (`0.70s`, immediately clearing the treadmill prop on launch per `TASK-292`!) -> `WallCrashFall` (`1.15s`, boss positioned at yaw-corrected `reboundX/Z` facing `reboundFaceX/Z`) -> `BossCombatFSM.applyComedyKnockdown` (`5.0s` `GroggyExpose`).
  4. Missing `999` within `10.0s` resolves cleanly into `Resolved_Finished` with zero rage buff.
  5. Boss death has exclusive priority over `LaunchingBackward` / `WallCrashFall`; Tail break during any G06 subPhase cancels G06 cleanly (granting zero knockdown); encounter reset/timeout/leave destroys `G06OverdriveTreadmill` and clears `activeComedy`.
- **Server -> Client Packet Contract (for `TASK-295`)**:
  - `G06TreadmillSpawn`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = treadmillX, originZ = treadmillZ, floorY, treadmillScale, speedTier = 1, speedValue = 10 }`
  - `G06TreadmillRun`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossX, originZ = bossZ, targetX = bossDeckX, targetZ = bossDeckZ, floorY }`
  - `G06TreadmillMount`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = treadmillX, originZ = treadmillZ, consoleX, consoleZ, floorY, treadmillScale, speedTier = 1, speedValue = 10 }`
  - `G06TreadmillSpeedUp`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = consoleX, originZ = consoleZ, treadmillX, treadmillZ, floorY, treadmillScale, speedTier, speedValue, reachedOverdrive999 }`
  - `G06TreadmillLaunch`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossDeckX, originZ = bossDeckZ, targetX = wallImpactX, targetZ = wallImpactZ, reboundX, reboundZ, floorY, treadmillScale, launchDurationSec, launchApexHeight }`
  - `G06TreadmillWallCrash`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = wallImpactX, originZ = wallImpactZ, reboundX, reboundZ, floorY, treadmillScale }`
  - `G06TreadmillKnockdown`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = reboundX, originZ = reboundZ, floorY, downDurationSec }`
  - `G06TreadmillEnd`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossX, originZ = bossZ, floorY, reason }`
  - `DungeonStateSync` `boss.comedy` when `G06`: `{ patternId = "G06", subPhase, instanceId, speedTier, speedValue, buttonHitCount }`

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossGymComedyDomain.spec.luau` passes all G02 + G03 + G01 + G04 + G06 server-authority, speed-button escalation/debounce, overdrive launch/wall-crash -> `5.0s` `GroggyExpose`, clean finish, Tail-break/death priority, and reset/timeout cleanup tests.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).
- [x] Zero Roblox engine globals inside `DungeonRuntimeDomain.luau`.

## 6. Handoff Prompt (Copy & Paste)
> Executed directly by Antigravity (`Gemini Neon`) in this session.
