# TASK-228: Boss Intro Multi-Exercise Cutscene, Gym 8-Exercise Runtime & 15-Tier Prefab Wiring

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon`
- **Depends On**: `TASK-223` (Studio prefabs/animations), `TASK-224` (15-tier contracts), `TASK-225` (exercise & framing pure rules)
- **Status**: DONE (1106/1106 PASS)
- **Pillar**: Idle / BossAction

## 1. Goal (1-2 sentences)
Integrate the 8 odd-floor exercise animations, barbell/kettlebell props, upper-body vs full-body boss intro camera framing, Gym layout stations (`gym_workout_layout.jpg`), and 15-tier Gym/Training Dummy prefab switching in the live server/client adapters.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Animations/Boss.model.json` (wire published `HasARD = true` AnimationIds from `TASK-223`)
- `src/ServerScriptService/Server/Adapters/PenWorkoutAdapter.luau` (read owner's `highestClearedFloor`, unlock odd-floor stations & random Dumbbell/Squat clips, replicate chosen clip + prop type)
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/PenWorkoutDriver.luau` (drive all 8 exercises, equip/restore Barbell & Kettlebell props at Yellow Boxes 4~6 & Kettlebell station, render Red Circles 1~3 floor workouts, full cleanup on retrieve/dismantle/upgrade/rejoin)
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossCutsceneDriver.luau` & `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` (play floor-mapped boss exercise during pre-combat & intro cutscene, mount DualDumbbell/Barbell/Kettlebell prop, apply `UpperBody` vs `FullBody` camera framing from `BossCutsceneRules.computeFraming`)
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau` (remove 10-tier clamp so `PenFence_Lv1..15` and `TrainingDummy_Lv1..15` mount directly up to tier 15)
- `tests/unit/` (verify any domain/contract updates)

### Out of Scope (Do NOT touch)
- Pure rule math already owned by `TASK-224`/`TASK-225`.
- Cage hatch & selling flows (`TASK-226`, `TASK-227`).

## 3. Specification & Edge Cases
1. **Boss Intro Cutscene**:
   - Odd floor `B1/B3/B5/B7/B9/B11/B13/B15` plays that floor's unlock exercise; even floor `B2..B14` plays previous odd floor's exercise; Tutorial plays `DumbbellCurl`.
   - `UpperBody` (`DumbbellCurl`, `BicepCurl`) keeps boss centered in hero close-up; `FullBody` (`AirSquat`, `PushUp`, `Burpee`, `Snatch`, `OverheadSquat`, `BackSquat`, `KettlebellSwing`) frames the entire boss body head-to-toe in center screen.
   - Equipment prop (`Barbell`, `Kettlebell`, `DualDumbbell`) attaches cleanly on intro start and detaches cleanly on combat start / defeat / cleanup.
2. **Gym Multi-Exercise Runtime**:
   - Companions at `Dumbbell` / `Squat` stations randomly select between legacy and unlocked `BicepCurl` / `AirSquat`.
   - Stations `PushUp`, `Burpee`, `AirSquat`, `Snatch`, `OverheadSquat`, `BackSquat`, `KettlebellSwing` unlock progressively as `highestClearedFloor` crosses `1, 3, 5, 7, 9, 11, 13, 15`.
   - Barbell props at Yellow Boxes 4~6 and Kettlebell prop hide/detach from rack while in use and always restore on workout end, companion recall, dismantle, gym upgrade, or player leave.
3. **15-Tier Prefabs**:
   - `LobbyWhiteboxAdapter` mounts `PenFence_Lv1..15` and `TrainingDummy_Lv1..15` (with safe downward fallback if a tier is missing).

## 4. Acceptance Criteria
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.
- [ ] User Studio playtest checklist provided for B1~B15 boss intro framing, Gym 8-exercise stations, and Lv11~15 Gym/Dummy swaps.
