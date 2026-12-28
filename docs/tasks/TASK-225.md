# TASK-225: 8-Exercise Odd-Floor Unlock, Gym Station Layout & Boss Intro Framing Pure Rules

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (1105/1105 PASS)
- **Pillar**: Idle / BossAction

## 1. Goal (1-2 sentences)
Extend `PenWorkoutRules` and `BossCutsceneRules` (plus `BossAnimationDataSheet`/`BossCutsceneDataSheet`) with the 8 odd-floor exercise unlocks, random legacy+Mixamo clip selection for Dumbbell/Squat, `gym_workout_layout.jpg` station coordinates, and upper-body vs full-body boss intro camera framing.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/PenWorkoutRules.luau`
- `src/ReplicatedStorage/Shared/Rules/BossCutsceneRules.luau`
- `src/ReplicatedStorage/Shared/Table/BossAnimationDataSheet.xlsx` (add 8 exercise clip rows; run `scripts/sync-content.ps1 -TablesOnly`)
- `src/ReplicatedStorage/Shared/Table/BossCutsceneDataSheet.xlsx` (add exercise situation mappings; run `scripts/sync-content.ps1 -TablesOnly`)
- `tests/unit/PenWorkoutRules.spec.luau`
- `tests/unit/BossCutsceneRules.spec.luau`

### Out of Scope (Do NOT touch)
- `PenWorkoutAdapter.luau`, `PenWorkoutDriver.luau`, `BossCutsceneDriver.luau`, `DungeonRuntimeAdapter.luau` (handled by `TASK-228`).
- Studio prefabs or animation uploads (handled by `TASK-223`).
- `Back Squat2.fbx` (reserve asset, do NOT reference).

## 3. Specification & Data Contracts
### A. Odd-Floor Exercise Unlock Table (8 Exercises)
| Odd Floor Cleared | ExerciseId | Clip Name | PropType | Boss Camera Framing | Gym Station / Usage |
|---|---|---|---|---|---|
| `B1F` (1) | `BicepCurl` | `Boss_Gym_Exercise_BicepCurl` | `DualDumbbell` | `UpperBody` | Added to random pool for `Dumbbell` stations alongside `Boss_Gym_Idle_DumbbellCurl` |
| `B3F` (3) | `AirSquat` | `Boss_Gym_Exercise_AirSquat` | `None` | `FullBody` | Added to random pool for `Squat` stations alongside `Boss_Gym_Idle_Squat` + Red Circle 3 (`AirSquat`) |
| `B5F` (5) | `PushUp` | `Boss_Gym_Exercise_PushUp` | `None` | `FullBody` | Red Circle 1 (`PushUp`) |
| `B7F` (7) | `Burpee` | `Boss_Gym_Exercise_Burpee` | `None` | `FullBody` | Red Circle 2 (`Burpee`) |
| `B9F` (9) | `Snatch` | `Boss_Gym_Exercise_Snatch` | `Barbell` | `FullBody` | Yellow Box 4 (`Snatch`, Barbell) |
| `B11F` (11) | `OverheadSquat` | `Boss_Gym_Exercise_OverheadSquat` | `Barbell` | `FullBody` | Yellow Box 5 (`OverheadSquat`, Barbell) |
| `B13F` (13) | `BackSquat` | `Boss_Gym_Exercise_BackSquat` | `Barbell` | `FullBody` | Yellow Box 6 (`BackSquat`, Barbell) |
| `B15F` (15) | `KettlebellSwing` | `Boss_Gym_Exercise_KettlebellSwing` | `Kettlebell` | `FullBody` | Kettlebell floor station (`KettlebellSwing`, Kettlebell) |

### B. `PenWorkoutRules.luau` Extensions
- Keep ALL existing exported functions/constants backward-compatible so existing tests remain green.
- Add:
  ```luau
  export type ExerciseId =
      "DumbbellCurl"
      | "Squat"
      | "BicepCurl"
      | "AirSquat"
      | "PushUp"
      | "Burpee"
      | "Snatch"
      | "OverheadSquat"
      | "BackSquat"
      | "KettlebellSwing"

  export type WorkoutPropType = "None" | "DualDumbbell" | "Barbell" | "Kettlebell"
  export type ExerciseStationKind =
      "Dumbbell"
      | "Squat"
      | "PushUp"
      | "Burpee"
      | "AirSquat"
      | "Snatch"
      | "OverheadSquat"
      | "BackSquat"
      | "KettlebellSwing"

  function PenWorkoutRules.unlockedExercisesForFloor(highestClearedFloor: number?): { [ExerciseId]: boolean }
  function PenWorkoutRules.isStationKindUnlocked(kind: ExerciseStationKind, highestClearedFloor: number?): boolean
  function PenWorkoutRules.pickClipForStation(
      kind: ExerciseStationKind,
      highestClearedFloor: number?,
      roll: number
  ): (string, WorkoutPropType)
  function PenWorkoutRules.buildGymExerciseStations(side: number, depth: number): { WorkoutStation }
  ```
- **Random variant rule**:
  - For `Dumbbell` station: if `BicepCurl` is unlocked (`highestClearedFloor >= 1`), randomly pick 50/50 (`roll < 0.5`) between `Boss_Gym_Idle_DumbbellCurl` and `Boss_Gym_Exercise_BicepCurl`; otherwise always `Boss_Gym_Idle_DumbbellCurl`.
  - For `Squat` station: if `AirSquat` is unlocked (`highestClearedFloor >= 3`), randomly pick 50/50 (`roll < 0.5`) between `Boss_Gym_Idle_Squat` and `Boss_Gym_Exercise_AirSquat`; otherwise always `Boss_Gym_Idle_Squat`.
- **Gym Layout (`docs/references/gym_workout_layout.jpg`)**:
  - Normalized station coordinates inside the `50×130` Gym floor matching the reference:
    - Red Circle 1 (`PushUp`): center lane left-front
    - Red Circle 2 (`Burpee`): center lane mid-front
    - Red Circle 3 (`AirSquat`): center lane mid
    - Yellow Box 4 (`Snatch`, Barbell): top wall mid-left
    - Yellow Box 5 (`OverheadSquat`, Barbell): top wall mid-right
    - Yellow Box 6 (`BackSquat`, Barbell): bottom wall mid
    - `KettlebellSwing`: center-right open floor lane
  - `pickStation` overload/optional `highestClearedFloor` parameter filters unlocked exercise stations cleanly while keeping legacy calls (when `highestClearedFloor == nil`) 100% backward-compatible.

### C. `BossCutsceneRules.luau` Extensions
- Add:
  ```luau
  export type CameraFramingMode = "UpperBody" | "FullBody"
  export type BossIntroExerciseSpec = {
      exerciseId: ExerciseId,
      clipName: string,
      propType: "None" | "DualDumbbell" | "Barbell" | "Kettlebell",
      framingMode: CameraFramingMode,
  }
  function BossCutsceneRules.resolveBossIntroExercise(floorNumber: number?): BossIntroExerciseSpec
  function BossCutsceneRules.computeFraming(bossHeightStuds: number?, mode: CameraFramingMode?): FaceFramingSpec
  ```
- **Floor Mapping Rule**:
  - `floorNumber <= 0` or `nil` (Tutorial): `DumbbellCurl` (`Boss_Gym_Idle_DumbbellCurl`, `DualDumbbell`, `UpperBody`).
  - Odd floor `f` in `1, 3, 5, 7, 9, 11, 13, 15`: uses that odd floor's unlocked exercise from the table above.
  - Even floor `f` in `2, 4, 6, 8, 10, 12, 14`: uses previous odd floor `f - 1` (e.g., B2F → B1F `BicepCurl`, B4F → B3F `AirSquat`, ..., B14F → B13F `BackSquat`).
  - Floor `> 15`: clamps to `15` (`KettlebellSwing`).
- **Framing Rule**:
  - `UpperBody`: matches existing `computeFaceCloseUpFraming` (centered on boss upper torso/face).
  - `FullBody`: pulls camera back and centers `lookOffsetY` around torso-mid so the boss's entire body from head to feet (plus barbell/floor pushup/squat posture) is clearly framed in center screen (`baseDistance = math.clamp(height * 1.65, 15.0, 30.0)`, `holdDistance = math.clamp(height * 1.48, 13.5, 27.0)`, `lookOffsetY = -height * 0.28`, `eyeHeightOffset = math.clamp(height * 0.04, 0.3, 1.0)`).

## 4. Acceptance Criteria (Automated Tests Only)
- [ ] Unit tests verify all floors `0..15` (odd, even, tutorial, out-of-range), `UpperBody` vs `FullBody` framing math, 8 exercise unlock gates, and 50/50 random clip selection for Dumbbell/Squat.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` succeeds cleanly.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 5. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-225.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. After updating BossAnimationDataSheet.xlsx and BossCutsceneDataSheet.xlsx, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter <keyword> -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-225.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
