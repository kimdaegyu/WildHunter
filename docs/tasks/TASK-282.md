# TASK-282: G03 Overhead Squat Server Authority, Jump+Dodge Shockwaves, Barbell Prop & Party Sync

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon` *(cross-system server/domain authority, BossCombatFSM comedy knockdown, Jump+Dodge expanding shockwave integration & immediate cancellation on topple, `G03OverloadBarbell` attachment/plate-stacking lifecycle, Tail-break/death exclusive priority, and party sync)*
- **Fallback Escalation**: Owned directly by Antigravity (`Gemini Neon`).
- **Status**: DONE (BossGymComedy 53/53, full verification 1323/1323 across 131 files, exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Integrate **G03: One More Rep (Overhead Squat)** end-to-end on the server across `DungeonRuntimeDomain` and `DungeonRuntimeAdapter` so B13 Polar Bear (`113`) and B15 Cute Pomeranian (`115`) drop, pick up, and squat the `G03OverloadBarbell` across progressive plate pairs, emit single-beat expanding shockwaves (evadable by both Jump and Dodge i-frames), apply `3x` leg-knockdown accumulation during `[0, 53/30)` with immediate shockwave cancellation and `ToppleFall` (`Boss_Gym_Defeat_FallBack`, non-looping `1.15s` blend-out) -> `GroggyExpose` knockdown, and enforce strict Tail-break / death / reset cleanup.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` *(broaden `activeComedy` to `BossGymComedyRules.ActiveComedyState?`; support deterministic `candidateRoll` selection between `G02` and `G03`; spawn/step G03 barbell squat FSM; emit `ComedySquat*` events including single-beat shockwaves & Rep 5 finisher; apply `[0, 53/30)` `3x` leg-knockdown buildup in `applyBossHit` with strict Death > TailBreak > ExternalInterrupt > Topple priority; clean up on all reset/timeout/leave paths)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(clone `ServerStorage.Prefabs.GymProps.G03OverloadBarbell` with whitebox fallback; toggle `PlatePair_1..5` visibility cleanly without rescaling; mount to boss via `GymHandSide = "BothBarbell"` for 60 FPS `BossCutsceneDriver` palm-grip tracking; drive `Boss_Gym_Exercise_OverheadSquat`, non-looping `Boss_Gym_Defeat_FallBack`, and `Boss_Common_Exhausted_Tired`; spawn `ExpandingJumpRing` hazards with `defenseTag = "Jump"` and `bypassIFrame = false` so both Jump and Dodge i-frames evade cleanly; cancel all active G03 shockwaves immediately on topple/cancel/reset; broadcast `G03Squat*` packets and extend `DungeonStateSync.boss.comedy`)*
- `tests/unit/BossGymComedyDomain.spec.luau` *(extend with deterministic Lune server-authority integration tests covering G03 spawn/rep/shockwave/finisher/exhausted flow, `[0, 53/30)` 3x leg-knockdown topple -> `ToppleFall` -> `GroggyExpose`, Death & Tail-break priority during `Squatting`/`ToppleFall`, Jump + Dodge hazard verification, and timeout/death/reset cleanup)*

### Out of Scope (Do NOT touch)
- Client HUD callouts, localization (`WildHunter.csv`), flying `G03WeightPlate` shatter VFX, sweat/tremble VFX, and SFX (`SoundDataSheet.xlsx`) (`TASK-283`, owned by Cursor `Grok 4.7 High`)
- `BossGymComedyRules.luau`, `BossClipTimingConfig.luau`, `ConstDataSheet.xlsx`, `DungeonTableLoader.luau` (`TASK-281` already DONE)
- `BossCombatFSM.luau` (existing `applyComedyKnockdown` already works cleanly for G03!)
- Any lobby / Pen / CompanionGradeVisual / Environment files
- `default.project.json` or `PrefabRegistry.luau`

## 3. Reference
- Pure rules & types: `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` (`TASK-281`)
- Studio prefab & clip measurements: `docs/tasks/TASK-280.md` (`ServerStorage.Prefabs.GymProps.G03OverloadBarbell`, `PlatePair_1..5`, `B13 = 1.24`, `B15 = 0.78`, `Boss_Gym_Exercise_OverheadSquat`, non-looping `Boss_Gym_Defeat_FallBack` blend-out at `1.15s`)
- Design rules: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 2, Section 3 `G03 · One More Rep`, Section 6 `구현 시 지킬 사항`)

## 4. Specification & Data Contracts
- **Server Authority & Single-Resolution Rules**:
  1. `DungeonRuntimeDomain` selects between unused `{ "G02", "G03" }` using `comedyContext.candidateRoll` (falling back to injected `rng()`), strictly AFTER signature budget slots & B15 `P035` reservation (`HP <= 0.30`).
  2. Each squat rep emits strictly ONE expanding wave at `0.900s`: Reps `1..totalReps-1` emit `ComedySquatShockwave`, and Rep `totalReps` emits ONLY `ComedySquatFinisherSlam` (never both).
  3. Expanding shockwaves use `BossHazardRules` `Swept` + `ExpandingJumpRing` (`defenseTag = "Jump"`, `waveHeight = 4.0`, `bypassIFrame = false`) so both jumping over the wave and dodging through with i-frames cleanly evade damage.
  4. During `Squatting`, `applyBossHit` feeds `BossGymComedyRules.applySquatKnockdownBuildup` (`3.0x` inside `[0, 53/30)`, `1.0x` outside). On reaching `legToppleThreshold`, G03 enters `ToppleFall` (`1.15s`), adapter immediately cancels all active G03 shockwaves and releases the barbell, and upon `ToppleFall` completion `BossCombatFSM.applyComedyKnockdown` opens a `5.0s` `GroggyExpose` window.
  5. Boss death has exclusive priority over `ToppleFall`; Tail break during `Squatting` or `ToppleFall` cancels G03 immediately without double-granting knockdown; timeout, player leave, or encounter reset destroys the barbell, cancels G03 shockwaves, and resets `comedyScheduler` / `activeComedy`.
- **Server -> Client Packet Contract (for `TASK-283`)**:
  - `G03SquatSpawn`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX, originZ, floorY, barbellScale, totalReps, platePairs }`
  - `G03SquatLift`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX, originZ, floorY, barbellScale, totalReps }`
  - `G03SquatRep`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX, originZ, floorY, repIndex, totalReps, platePairs, barbellScale }`
  - `G03SquatShockwave`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX, originZ, floorY, repIndex, totalReps, platePairs, waveTier, isFinisher }`
  - `G03SquatTopple`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX, originZ, floorY, platePairs, barbellScale }`
  - `G03SquatExhausted`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX, originZ, floorY, platePairs, exhaustedSec }`
  - `G03SquatEnd`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX, originZ, floorY, reason, platePairs }`
  - `DungeonStateSync` `boss.comedy` when `G03`: `{ patternId = "G03", subPhase, instanceId, repIndex, totalReps, platePairs, legBuildup, legToppleThreshold }`

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossGymComedyDomain.spec.luau` passes all G02 + G03 server-authority, Jump+Dodge hazard, 3x leg-topple, Tail-break/death priority, and reset/timeout cleanup tests.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).
- [x] Zero Roblox engine globals inside `DungeonRuntimeDomain.luau`.

## 6. Handoff Prompt (Copy & Paste)
> Executed directly by Antigravity (`Gemini Neon`) in this session.
