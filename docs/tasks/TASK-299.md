# TASK-299: G05 Push-Up Madness Server Authority, Alternating Cross Shockwaves, Back-Plate Stacking, Party Sync & F7 Cheat Wiring

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon` *(cross-system server/domain authority, `DungeonRuntimeDomain` G05 selection/stepping/damage-to-back-plate stacking with Death > TailBreak > ExternalInterrupt priority, `DungeonRuntimeAdapter` `G05PushUpMat` & `G03WeightPlate` 1..3 back-stacking with `TASK-297` prone pitch & `Spine2` tracking, alternating `+`/`×` 4-lane shockwave & finisher pulse hit resolution, `Boss_Gym_Exercise_PushUp` / `Boss_Common_Knockdown_Loop` animation driving, `G05PushUp*` client packet & `DungeonStateSync.boss.comedy` sync, F7 `TriggerGymComedy` G05 support, and deterministic Lune tests)*
- **Fallback Escalation**: Owned directly by Antigravity (`Gemini Neon`).
- **Status**: DONE (PASS 1399/1399 tests across 131 files, exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Integrate **G05: Push-Up Madness (`팔굽혀펴기 충격파`)** end-to-end on the server across `DungeonRuntimeDomain`, `DungeonRuntimeAdapter`, and `CheatRules` so B13 Polar Bear (`113`) and B15 Cute Pomeranian (`115`) drop `G05PushUpMat`, run to it, perform 5 escalating push-ups (`Boss_Gym_Exercise_PushUp`) emitting alternating 4-lane `+` / `×` ground shockwaves (leaving 45° safe lanes), accumulate player boss damage into 1→2→3 back-stacked `G03WeightPlate`s that trigger `CrushCollapse` -> `5.0s` `GroggyExpose` (`Boss_Common_Knockdown_Loop`), and support F7 `TriggerGymComedy` (`G05`/`5`/`pushup`) with strict `Death > TailBreak > ExternalInterrupt` priority and zero leaks on reset/timeout/leave.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` *(add G05 `FloorStepEvent` kinds & fields, `BossHitOutcome` back-plate/crush fields, G05 selection & `forceTriggerGymComedy` support, stepping across `MatDrop -> RunningToMat -> PushUpMadness -> CrushCollapse / FinisherFlex -> Exhausted -> Resolved_Crushed / Resolved_Completed`, damage->back-plate accumulation in `applyPlayerAttack`, `BossCombatFSM.applyComedyKnockdown` (`5.0s` `GroggyExpose`), and `Death > TailBreak > ExternalInterrupt` cancellation)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(clone `ServerStorage.Prefabs.GymProps.G05PushUpMat` and 1..3 back-stacked `G03WeightPlate`s with whitebox fallbacks; drive `Boss_Gym_Exercise_PushUp` escalating speed, `TASK-297` downward contact trim + prone pitch correction + `Spine2` back-plate tracking, `Boss_Common_Knockdown_Loop` crush blend, `Boss_Gym_Intro_Flex` / `Boss_Common_Exhausted_Tired` completion clips; resolve alternating `+`/`×` 4-lane shockwave & finisher pulse hits via `BossGymComedyRules.evaluatePushUpCrossHit`; broadcast `G05PushUp*` packets and extend `DungeonStateSync.boss.comedy`)*
- `src/ReplicatedStorage/Shared/Rules/CheatRules.luau` *(extend `TriggerGymComedySpec` & `parseTriggerGymComedy` to accept `"g05"`, `"5"`, `"pushup"`, `"push-up"` -> `"G05"`, and set `param1Default = "G05"` for rapid Studio playtesting)*
- `tests/unit/BossGymComedyDomain.spec.luau` *(extend with deterministic Lune server-authority integration tests covering G05 spawn/run/5-rep alternating `+`/`×` shockwaves/finisher pulse/exhausted completion, 1->2->3 back-plate overload crush -> `5.0s` `GroggyExpose`, Death & Tail-break priority across `PushUpMadness` / `CrushCollapse` / `FinisherFlex`, `forceTriggerGymComedy` for `"G05"`, and reset/timeout cleanup)*
- `tests/unit/CheatRules.spec.luau` *(extend `parseTriggerGymComedy` tests for `"G05"`, `"5"`, `"pushup"`, `"push-up"`)*

### Out of Scope (Do NOT touch)
- Client HUD callouts, localization (`WildHunter.csv`), alternating `+`/`×` lane telegraph/shockwave/plate-burst VFX, and SFX (`SoundDataSheet.xlsx`) (`TASK-300`, owned by Cursor `Grok 4.7 High`)
- `BossGymComedyRules.luau`, `BossClipTimingConfig.luau`, `ConstDataSheet.xlsx`, `DungeonTableLoader.luau` (`TASK-298` already DONE)
- Any lobby / Pen / CompanionGradeVisual / Environment files
- Roblox Studio prefabs (`TASK-297` already DONE), `Boss.model.json`, or `default.project.json`

## 3. Reference
- Pure rules & types: `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` (`TASK-298`)
- Studio prefab, prone contact trims, pitch correction & back-plate transform contract: `docs/tasks/TASK-297.md` (`## Delivery Record`)
- Design rules: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 2, Section 4 `G05 Push-Up Madness`, Section 6 `구현 시 지킬 사항`)

## 4. Specification & Data Contracts
- **Server Authority & Single-Resolution Rules**:
  1. `DungeonRuntimeDomain` selects among unused `{ "G02", "G03", "G01", "G04", "G06", "G05" }` strictly AFTER signature budget slots & B15 `P035` reservation (`HP <= 0.30`).
  2. During `PushUpMadness`, valid boss damage (`hitResult.grantHitRewards and hitResult.appliedHpDamage > 0`) feeds `BossGymComedyRules.applyPushUpBackDamage` to stack 1→2→3 back plates; reaching 3 plates enters `CrushCollapse` (`0.55s`) -> `BossCombatFSM.applyComedyKnockdown` (`5.0s` `GroggyExpose`).
  3. On each `"PushUpShockwave"`, server evaluates all live non-downed, non-invulnerable boss-zone players (also respecting jump height `>= 3.2` studs above floor) against `BossGymComedyRules.evaluatePushUpCrossHit` (`"Plus"` on odd reps, `"Cross"` on even reps) and deals `shockwaveDamage`.
  4. On `"PushUpFinisherPulse"`, server evaluates players within `28` studs (respecting i-frames & jump height) and deals `finisherDamage`, then enters `2.0s` `Exhausted` -> `Resolved_Completed`.
  5. Boss death has exclusive priority over `CrushCollapse` / `FinisherFlex`; Tail break during any G05 subPhase cancels G05 cleanly (granting zero knockdown); encounter reset/timeout/leave destroys `G05PushUpMat` and all back-stacked plates and clears `activeComedy`.
- **Server -> Client Packet Contract (for `TASK-300`)**:
  - `G05PushUpSpawn`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = matX, originZ = matZ, faceX, faceZ, floorY, matScale, totalReps }`
  - `G05PushUpRun`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossX, originZ = bossZ, targetX = matX, targetZ = matZ, floorY }`
  - `G05PushUpRep`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = matX, originZ = matZ, faceX, faceZ, floorY, matScale, repIndex, totalReps, wavePattern, repDurationSec, laneHalfWidth, laneLength, backPlates }`
  - `G05PushUpShockwave`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = matX, originZ = matZ, faceX, faceZ, floorY, matScale, repIndex, totalReps, wavePattern, laneHalfWidth, laneLength }`
  - `G05PushUpBackPlate`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossX, originZ = bossZ, floorY, matScale, backPlates, crushed }`
  - `G05PushUpCrush`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossX, originZ = bossZ, floorY, matScale, downDurationSec }`
  - `G05PushUpFinisher`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = matX, originZ = matZ, floorY, matScale, isPulse }`
  - `G05PushUpEnd`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossX, originZ = bossZ, floorY, reason }`
  - `DungeonStateSync` `boss.comedy` when `G05`: `{ patternId = "G05", subPhase, instanceId, repIndex, totalReps, wavePattern, backPlates, backLoadDamage, backLoadThreshold }`

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossGymComedyDomain.spec.luau` passes all G02 + G03 + G01 + G04 + G06 + G05 server-authority, 5-rep alternating `+`/`×` completion, 1->2->3 back-plate crush -> `5.0s` `GroggyExpose`, Tail-break/death priority, `forceTriggerGymComedy("G05")`, and reset/timeout cleanup tests.
- [x] `tests/unit/CheatRules.spec.luau` verifies `parseTriggerGymComedy` for `"G05"`, `"5"`, `"pushup"`, `"push-up"`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).
- [x] Zero Roblox engine globals inside `DungeonRuntimeDomain.luau` and `CheatRules.luau`.

## 6. Handoff Prompt (Copy & Paste)
> Executed directly by Antigravity (`Gemini Neon`) in this session.
