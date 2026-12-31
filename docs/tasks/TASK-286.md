# TASK-286: G01 Protein Rush Server Authority, Frozen Party Interrupt, ProteinRage+Exhausted Buff, Shaker Prop & Sync

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon` *(cross-system server/domain authority, `BossCombatFSM` external speed multiplier integration with enrage overlap cap, frozen party-baseline DPS interrupt, `ProteinRage` -> `Exhausted` combat state lifecycle, `G01ProteinShaker` 4-stage liquid drain / right-hand mounting / B15 grip override / empty-bottle toss, Tail-break/death/reset exclusive priority, and party sync)*
- **Fallback Escalation**: Owned directly by Antigravity (`Gemini Neon`).
- **Status**: DONE (BossGymComedy 72/72, full verification 1342/1342 across 131 files, exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Integrate **G01: Protein Rush (`단백질 폭풍 섭취`)** end-to-end on the server across `BossCombatFSM`, `DungeonRuntimeDomain`, and `DungeonRuntimeAdapter` so B13 Polar Bear (`113`) and B15 Cute Pomeranian (`115`) spot and chase a pink `G01ProteinShaker`, drink for 5s while draining 4 liquid stages (`4 -> 3 -> 2 -> 1 -> 0`), suffer a spit-take knockdown (`5.0s` `GroggyExpose`) if players deal the frozen party-baseline DPS interrupt threshold during drinking, or toss the empty bottle (`31/30s`) and flex into an `8.0s` `ProteinRage` (+40% damage / +30% speed capped at `1.45x` when overlapping Enrage) followed by a `2.0s` `Exhausted` recovery window — with strict Death > TailBreak > ExternalInterrupt priority and guaranteed cleanup on every exit path.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossCombatFSM.luau` *(add optional `externalSpeedMult: number?` parameter to `BossCombatFSM.step` so `ProteinRage` accelerates pattern clocks smoothly with the `1.45x` enrage-overlap cap while preserving 100% existing behavior when `nil`)*
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` *(add `proteinBuff: BossGymComedyRules.ProteinBuffState?` to `FloorRuntimeState`; spawn/step G01 protein FSM with frozen `boss.maxHp` interrupt threshold; accumulate valid `appliedHpDamage` ONLY during `Drinking` with strict Death > TailBreak > ExternalInterrupt > SpitTake priority; grant `ProteinRage` -> `Exhausted` buff on completion, suppress new pattern starts during `Exhausted`, apply `resolveProteinCombatModifiers` to `BossCombatFSM.step` and `BossHitStart` damage, and clean up `activeComedy` & `proteinBuff` on death/reset/timeout/leave)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(clone `ServerStorage.Prefabs.GymProps.G01ProteinShaker` with whitebox fallback; apply `TASK-284` scale, floor `restOffsetY = 2.20`, discovery double-bounce, and B15-only `GymPropGrip` override; toggle `LiquidStage = 1..4` visibility cleanly; mount via `GymHandSide = "Right"` for 60 FPS `BossCutsceneDriver` hand tracking; drive `Boss_Gym_Comedy_ProteinDrink`, `Boss_Common_HitFlinch`, `Boss_Common_Throw_Dumbbell`, `Boss_Gym_Intro_Flex`, and `Boss_Common_Exhausted_Tired`; route `resolveProteinCombatModifiers` into hazard damage, telegraph timing, and attack clip speed; broadcast `G01Protein*` packets and extend `DungeonStateSync.boss.comedy` + `boss.proteinBuff`)*
- `tests/unit/BossGymComedyDomain.spec.luau` *(extend with deterministic Lune server-authority integration tests covering G01 spawn/chase/5s-drink/4-stage-drain/bottle-toss/8s-ProteinRage (+40% dmg, +30% speed & 1.45x enrage overlap cap)/2s-Exhausted flow, frozen party-baseline DPS interrupt during `Drinking` (ignoring chase damage and mid-drink party leave), Death & Tail-break priority during `Drinking`/`SpitTake`/`TossAndFlex`, boss still taking full HP damage during `ProteinRage`, and reset/timeout cleanup)*

### Out of Scope (Do NOT touch)
- Client HUD callouts, localization (`WildHunter.csv`), spit-take/flying-shaker/rage-aura VFX, and SFX (`SoundDataSheet.xlsx`) (`TASK-287`, owned by Cursor `Grok 4.7 High`)
- `BossGymComedyRules.luau`, `BossClipTimingConfig.luau`, `ConstDataSheet.xlsx`, `DungeonTableLoader.luau` (`TASK-285` already DONE)
- Any lobby / Pen / CompanionGradeVisual / Environment files
- Roblox Studio prefabs, `Boss.model.json`, or `default.project.json`

## 3. Reference
- Pure rules & types: `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` (`TASK-285`)
- Studio prefab & clip measurements: `docs/tasks/TASK-284.md` (`ServerStorage.Prefabs.GymProps.G01ProteinShaker`, `restOffsetY = 2.20`, `B13 = 1.29` default grip, `B15 = 0.92` clone grip override, `Boss_Gym_Comedy_ProteinDrink` `1.8s` gulp beats `[0.65, 1.10]`, `Boss_Common_Throw_Dumbbell` release at `31/30s`)
- Design rules: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 2, Section 3 `G01 · Protein Rush`, Section 6 `구현 시 지킬 사항`)

## 4. Specification & Data Contracts
- **Server Authority & Single-Resolution Rules**:
  1. `DungeonRuntimeDomain` selects among unused `{ "G02", "G03", "G01" }` strictly AFTER signature budget slots & B15 `P035` reservation (`HP <= 0.30`).
  2. `createProteinState` freezes `interruptThreshold = computeProteinInterruptThreshold(boss.maxHp, comedyCfg)` at G01 spawn — never re-scaled if players leave or go down mid-drink, and never inflated by player DPS.
  3. Valid `appliedHpDamage` accumulates toward `interruptThreshold` ONLY during `Drinking`. Reaching threshold transitions immediately to `SpitTake` (`0.65s`) -> `BossCombatFSM.applyComedyKnockdown` (`5.0s` `GroggyExpose`).
  4. Completing the `5.0s` drink enters `TossAndFlex` (`1.65s`, releasing empty shaker at `31/30s`), then grants `ProteinBuffState` (`8.0s` `Rage` -> `2.0s` `Exhausted`). Boss continues taking normal HP damage throughout `RunningToShaker`, `Drinking`, `TossAndFlex`, `Rage`, and `Exhausted`.
  5. `resolveProteinCombatModifiers` caps combined Enrage + ProteinRage speed at `1.45x` across `BossCombatFSM.step`, telegraph timings, and attack clip speeds so dodge/jump windows stay readable.
  6. Boss death has exclusive priority over `SpitTake`/`TossAndFlex` and clears `proteinBuff`; Tail break during any G01 subPhase cancels G01 cleanly without granting knockdown or rage; encounter reset/timeout/leave destroys `G01ProteinShaker` and clears `activeComedy` & `proteinBuff`.
- **Server -> Client Packet Contract (for `TASK-287`)**:
  - `G01ProteinSpawn`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = shakerX, originZ = shakerZ, floorY, shakerScale, interruptThreshold }`
  - `G01ProteinRun`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossX, originZ = bossZ, targetX = shakerX, targetZ = shakerZ, floorY }`
  - `G01ProteinDrink`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossX, originZ = bossZ, floorY, shakerScale, liquidStage = 4, drinkDurationSec, interruptThreshold }`
  - `G01ProteinGulp`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossX, originZ = bossZ, floorY, liquidStage }`
  - `G01ProteinSpitTake`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossX, originZ = bossZ, floorY, shakerScale, liquidStage }`
  - `G01ProteinBottleToss`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossX, originZ = bossZ, floorY, shakerScale }`
  - `G01ProteinRage`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossX, originZ = bossZ, floorY, rageDurationSec, rageDamageMult, rageSpeedMult }`
  - `G01ProteinExhausted`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossX, originZ = bossZ, floorY, exhaustedSec }`
  - `G01ProteinBuffEnd`: `{ kind, resetSeq, castId, stageId = 0, seq = 0, originX = bossX, originZ = bossZ, floorY }`
  - `G01ProteinEnd`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossX, originZ = bossZ, floorY, reason, liquidStage }`
  - `DungeonStateSync` `boss.comedy` when `G01`: `{ patternId = "G01", subPhase, instanceId, liquidStage, damageDealt, interruptThreshold }`
  - `DungeonStateSync` `boss.proteinBuff`: `{ phase, remainingSec, damageMult, speedMult }?`

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossGymComedyDomain.spec.luau` passes all G02 + G03 + G01 server-authority, frozen party DPS interrupt, ProteinRage (+enrage overlap cap) -> Exhausted, Tail-break/death priority, and reset/timeout cleanup tests.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).
- [x] Zero Roblox engine globals inside `BossCombatFSM.luau` and `DungeonRuntimeDomain.luau`.

## 6. Handoff Prompt (Copy & Paste)
> Executed directly by Antigravity (`Gemini Neon`) in this session.
