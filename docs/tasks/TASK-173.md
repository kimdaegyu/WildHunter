# TASK-173: Phase 3 Playtest Feedback — Shared Boss Walk/Idle Animations & Inverted B3F `P036` Safe-Zone (`1→2→3`) + 150-Stud Arena Danger VFX

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity **`Gemini Neon`** *(cross-system server animation locomotion, inverted hit-authority geometry, and 60FPS client 150-stud arena danger cutout VFX)*
- **Depends On**: `TASK-172` (`DONE`)
- **Status**: DONE (`verify.ps1` exit 0; 949/949 tests, 102 files; Studio playtest pending)
- **Pillar**: BossAction

## 1. Goal
Address both Phase 3 Studio playtest feedback items:
1. **Shared Boss Locomotion & Combat Idle Animation**: Eliminate frozen/sliding boss movement across all bosses (`Tutorial`, `B1F..B15F`) by populating shared 19-bone humanoid `Boss_AshWyvern_Walk` (`rbxassetid://130029680591901`) and `Boss_AshWyvern_Idle` (`rbxassetid://83397572104305`) in `Boss.model.json`, preloading them, mapping `Approach` and active lunge movement to brisk walk playback (`1.60x` / `1.85x` enraged), and keeping `Dead`/`KnockedDown`/`Stunned`/`PartBreak`/`Flinch` poses unhijacked.
2. **Inverted B3F Wolf `P036` (`1 → 2 → 3` Safe Circles + 150-Stud Arena Danger Zone)**:
   - Invert `P036` hit judgment so standing **inside** the active numbered circle (`1`, then `2`, then `3`, `r = 16`) takes **0 damage**, while standing anywhere **outside** that safe circle across the remaining 150-stud boss arena (`R = 75`) takes damage.
   - Give comfortable walk/roll transition timing (`hitStart = 2.20s / 4.05s / 5.90s`, Enrage floor `>= 1.60s`).
   - Upgrade `BossTelegraphController.luau` with a 36-wedge analytical ray-circle cutout renderer showing the full 150-stud crimson arena danger floor + inward-closing countdown fill + outer 150-stud crimson rim ONLY for the currently active wave (punched cleanly around its Ice Cyan Safe Circle with `1/2/3` badge & inward arrows), and outer-ring detonation bursts leaving the safe circle visibly untouched.

## 2. Scope & Files
### Modify
- `src/ReplicatedStorage/Animations/Boss.model.json` — wire shared `Boss_AshWyvern_Idle` & `Boss_AshWyvern_Walk` asset IDs.
- `src/ReplicatedStorage/Shared/Rules/AnimationContractRules.luau` — map `Approach` phase to `prefix .. "_Walk"`.
- `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau` — map `Approach` pose clip to `prefix .. "_Walk"`.
- `src/ReplicatedStorage/Shared/Rules/BossPatternStageRules.luau` — support `invertHit`, `dangerOriginX`, `dangerOriginZ`, `dangerRadius` on `StageGeometry` & `isPointInGeometry`.
- `src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau` — invert `buildP036` to safe circles (`isSafeArea = true`, `invertHit = true`, `dangerRadius = arenaRadius`) with `2.20 / 4.05 / 5.90s` timing (`>= 1.60s` Enrage gap).
- `src/ReplicatedStorage/Shared/Table/BossPatternDataSheet.xlsx` *(regenerates `.txt` via `scripts/sync-content.ps1 -TablesOnly`)* — sync `P036` (`Id = 14`) timings.
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` — preload shared boss walk/idle clips, play brisk `Walk` whenever `Approach` or lunge moves the boss, and gate `Idle` fallback to standing combat phases only.
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau` — render 150-stud crimson arena danger cutout around the active `invertHit` safe circle, inward-closing countdown fill, `1/2/3` badges, and outer-ring detonation bursts.
- Tests: `tests/unit/BossPatternStageRules.spec.luau`, `tests/unit/BossMultiStageRules.spec.luau`, `tests/sim/BossArenaGeometry.spec.luau`, `tests/unit/AnimationContractRules.spec.luau`.

## 3. Acceptance Criteria
- [x] `Boss_AshWyvern_Walk` & `Boss_AshWyvern_Idle` carry valid shared `AnimationId`s; `Approach` and boss lunges play looping walk at brisk chase speed instead of sliding frozen; incapacitated phases (`Dead`/`KnockedDown`/`Stunned`/`PartBreak`/`Flinch`) do not fall back to standing Idle.
- [x] `P036` `isPointInGeometry` returns `false` (SAFE) inside active Safe Circle `1/2/3` (`r = 16`) and `true` (HIT) everywhere outside across the 150-stud boss arena (`R = 75`).
- [x] `P036` stage gaps stay `>= 1.60s` even under `1.5x` Enrage so players comfortably reach Circle 1 → 2 → 3.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.
- [ ] **Pending User Studio Check**:
  1. B2F/B3F bosses visibly stride/run with animated legs during `Approach` and lunges (never sliding frozen in A-pose) and idle naturally between patterns.
  2. B3F Wolf `P036`: `1 / 2 / 3` cyan safe circles appear; the rest of the 150-stud arena turns crimson red with an inward-closing countdown around the active number; standing inside `1 → 2 → 3` in order takes 0 damage while standing anywhere outside takes damage and triggers outer-arena explosions.
