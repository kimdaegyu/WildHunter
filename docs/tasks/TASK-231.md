# TASK-231: Gym Workout Zone Rules, Unified 19-Slot Equipment Unlock & Updated Floor Exercise Order

- **Owner**: Antigravity (`Gemini Neon`) *(implemented directly per user request)*
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (1107/1107 PASS)
- **Pillar**: Idle / BossAction

## 1. Goal (1-2 sentences)
Update `PenWorkoutRules` and `BossCutsceneRules` (pure Luau + unit tests) to apply the new odd-floor exercise unlock order, strictly separate Gym exercise pools by equipment zone (Dumbbell-only, Barbell-only, Squat/Kettlebell center, no PushUp/Burpee in Gym), and unify Barbell/Kettlebell stations inside the 19-slot Pen upgrade progression so locked-slot equipment is never placed early.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/PenWorkoutRules.luau`
- `src/ReplicatedStorage/Shared/Rules/BossCutsceneRules.luau`
- `tests/unit/PenWorkoutRules.spec.luau`
- `tests/unit/BossCutsceneRules.spec.luau`

### Out of Scope (Do NOT touch)
- `src/ServerScriptService/Server/Adapters/*` (`PenWorkoutAdapter.luau`, `LobbyWhiteboxAdapter.luau`, `DungeonRuntimeAdapter.luau` — handled by `TASK-232`).
- `src/StarterPlayer/StarterPlayerScripts/Client/*` (`PenWorkoutDriver.luau`, `BossCutsceneDriver.luau` — handled by `TASK-232`).
- `src/ReplicatedStorage/Animations/Boss.model.json` or Studio prefabs (handled by `TASK-230`).
- `.xlsx` tables or localization files.

## 3. Specification & Data Contracts

### A. New Floor Exercise Unlock & Boss Intro Order (Both Gym Unlocks & Boss Intro)
| Floor Cleared | ExerciseId | Clip Name | PropType | Boss Camera Framing | Gym Usage |
|---|---|---|---|---|---|
| `0` (Default) | `DumbbellCurl` | `Boss_Gym_Idle_DumbbellCurl` | `DualDumbbell` | `UpperBody` | Default owned (`Dumbbell` stations) |
| `0` (Default) | `Squat` | `Boss_Gym_Idle_Squat` | `None` | `FullBody` | Default owned (`Squat` / fallback `Kettlebell` stations) |
| `B1F` (`1`) | `OverheadSquat` | `Boss_Gym_Exercise_OverheadSquat` | `Barbell` | `FullBody` | Added to `Barbell` station random pool |
| `B3F` (`3`) | `AirSquat` | `Boss_Gym_Exercise_AirSquat` | `None` | `FullBody` | Added to `Squat` station random pool |
| `B5F` (`5`) | `BicepCurl` | `Boss_Gym_Exercise_BicepCurl` | `DualDumbbell` | `UpperBody` | Added to `Dumbbell` station random pool |
| `B7F` (`7`) | `KettlebellSwing` | `Boss_Gym_Exercise_KettlebellSwing` | `Kettlebell` | `FullBody` | Activates `Kettlebell` station (`id = 10`) |
| `B9F` (`9`) | `Snatch` | `Boss_Gym_Exercise_Snatch` | `Barbell` | `FullBody` | Added to `Barbell` station random pool |
| `B11F` (`11`) | `PushUp` | `Boss_Gym_Exercise_PushUp` | `None` | `FullBody` | **Boss Only** — NEVER used in 1F Gym |
| `B13F` (`13`) | `BackSquat` | `Boss_Gym_Exercise_BackSquat` | `Barbell` | `FullBody` | Added to `Barbell` station random pool |
| `B15F` (`15`) | `Burpee` | `Boss_Gym_Exercise_Burpee` | `None` | `FullBody` | **Boss Only** — NEVER used in 1F Gym |

- **Boss Intro Mapping (`BossCutsceneRules.resolveBossIntroExercise(floorNumber)`)**:
  - `floor <= 0` or `nil` (Tutorial): `DumbbellCurl` (`UpperBody`, `DualDumbbell`).
  - Odd floor `1, 3, 5, 7, 9, 11, 13, 15`: uses the exact row in the table above.
  - Even floor `2, 4, 6, 8, 10, 12, 14`: uses `floor - 1` (e.g., B2F → `OverheadSquat`, B6F → `BicepCurl`, B12F → `PushUp`, B14F → `BackSquat`).
  - Floor `> 15`: clamps to `15` (`Burpee`, `FullBody`, `None`).

### B. Unified 19-Slot Gym Layout (`PenWorkoutRules.buildStations`)
Replace the old separate `id = 20..26` special stations with a single unified `1..19` station layout so **every piece of equipment is gated by Pen upgrade slots (`maxPenSlots`)** and no stations overlap:

- **Top Blue Side Row (`row = "Top"`, `x = +side * 0.31`, `yaw = math.pi / 2`)**:
  - `id = 1` (`z = -0.38`): `kind = "Dumbbell"`, `propType = "DualDumbbell"` *(Lv.1 open)*
  - `id = 3` (`z = -0.24`): `kind = "Dumbbell"`, `propType = "DualDumbbell"` *(Lv.1 open)*
  - `id = 5` (`z = -0.10`): `kind = "Barbell"`, `propType = "Barbell"` *(Lv.2 open, `PenSlots >= 5`)*
  - `id = 7` (`z = +0.04`): `kind = "Dumbbell"`, `propType = "DualDumbbell"` *(Lv.4 open)*
  - `id = 9` (`z = +0.18`): `kind = "Barbell"`, `propType = "Barbell"` *(Lv.6 open, `PenSlots >= 9`)*
  - `id = 11` (`z = +0.32`): `kind = "Dumbbell"`, `propType = "DualDumbbell"` *(Lv.8 open)*
- **Bottom Blue Side Row (`row = "Bottom"`, `x = -side * 0.31`, `yaw = -math.pi / 2`)**:
  - `id = 13` (`z = -0.04`): `kind = "Barbell"`, `propType = "Barbell"` *(Lv.10 open, `PenSlots >= 13`)*
  - `id = 15` (`z = +0.10`): `kind = "Dumbbell"`, `propType = "DualDumbbell"` *(Lv.12 open)*
  - `id = 17` (`z = +0.24`): `kind = "Dumbbell"`, `propType = "DualDumbbell"` *(Lv.14 open)*
  - `id = 19` (`z = +0.38`): `kind = "Dumbbell"`, `propType = "DualDumbbell"`
- **Center Red Row (`row = "Center"`, `x = 0`, `yaw = 0`)**:
  - `id = 2` (`z = -0.28`): `kind = "Squat"`, `propType = "None"` *(Lv.1 open)*
  - `id = 4` (`z = -0.21`): `kind = "Squat"`, `propType = "None"` *(Lv.1 open)*
  - `id = 6` (`z = -0.14`): `kind = "Squat"`, `propType = "None"`
  - `id = 8` (`z = -0.07`): `kind = "Squat"`, `propType = "None"`
  - `id = 10` (`z = +0.21`): `kind = "Kettlebell"`, `propType = "Kettlebell"` *(Lv.7 open, `PenSlots >= 10` — matches right-center Kettlebell spot in `헬스장최초.png` / `운동.png`)*
  - `id = 12` (`z = 0.00`): `kind = "Squat"`, `propType = "None"`
  - `id = 14` (`z = +0.07`): `kind = "Squat"`, `propType = "None"`
  - `id = 16` (`z = +0.14`): `kind = "Squat"`, `propType = "None"`
  - `id = 18` (`z = +0.28`): `kind = "Squat"`, `propType = "None"`

### C. Strict Zone & Equipment Rules (`PenWorkoutRules.luau`)
Update `StationKind` to include `"Barbell"` and `"Kettlebell"` (keep legacy union members if needed for type compatibility, or narrow cleanly while keeping `StationKind` exported).
1. **Equipment Visibility & Slot Gating (`isEquipmentVisibleForStation`)**:
   ```luau
   function Rules.isEquipmentVisibleForStation(
       stationId: number?,
       maxPenSlots: number?,
       highestClearedFloor: number?
   ): (boolean, WorkoutPropType)
   ```
   - Returns `(false, "None")` if `stationId` is invalid or `stationId > Rules.unlockedStationCount(maxPenSlots)`.
   - `Dumbbell` station (`1, 3, 7, 11, 15, 17, 19`): visible whenever slot is unlocked → `(true, "DualDumbbell")`.
   - `Barbell` station (`5, 9, 13`): visible ONLY when slot is unlocked **AND** at least 1 barbell exercise is unlocked (`highestClearedFloor >= 1`) → `(true, "Barbell")`; otherwise `(false, "None")`.
   - `Kettlebell` station (`10`): visible ONLY when slot is unlocked **AND** KettlebellSwing is unlocked (`highestClearedFloor >= 7`) → `(true, "Kettlebell")`; otherwise `(false, "None")`.
   - `Squat` station (`2, 4, 6, 8, 12, 14, 16, 18`): no floor prop → `(false, "None")`.
2. **Station Usability (`isStationSelectable`) & `pickStation`**:
   - Only stations `1..unlocked` (`unlocked = unlockedStationCount(maxPenSlots)`) are eligible. NEVER pick `id >= 20`, NEVER pick `PushUp` or `Burpee` in Gym!
   - `Barbell` stations (`5, 9, 13`) are ONLY selectable when `highestClearedFloor >= 1` (at least 1 barbell exercise unlocked). When `highestClearedFloor == nil` or `< 1`, skip `Barbell` stations so companions never do Dumbbell or Squat at a Barbell spot.
   - `Kettlebell` station (`10`) is ALWAYS selectable once `unlocked >= 10`:
     - If `highestClearedFloor >= 7`: uses `Kettlebell` (`Boss_Gym_Exercise_KettlebellSwing`, prop `"Kettlebell"`, situation `"PenKettlebellSwing"`).
     - If `highestClearedFloor < 7` (or `nil`): falls back to `Squat` pool (`Boss_Gym_Idle_Squat` / `Boss_Gym_Exercise_AirSquat`, prop `"None"`, situation `"PenSquat"`).
3. **Strict Random Pool per Station (`pickClipForStation`)**:
   - `kind == "Dumbbell"`:
     - Pool = `{ "Boss_Gym_Idle_DumbbellCurl" }` + (if `floor >= 5` then `"Boss_Gym_Exercise_BicepCurl"`).
     - Equal probability (`roll` selects uniformly from pool). Always returns prop `"DualDumbbell"`.
   - `kind == "Barbell"`:
     - Pool = (if `floor >= 1` then `"Boss_Gym_Exercise_OverheadSquat"`) + (if `floor >= 9` then `"Boss_Gym_Exercise_Snatch"`) + (if `floor >= 13` then `"Boss_Gym_Exercise_BackSquat"`).
     - Equal probability (`roll` selects uniformly from unlocked barbell pool: 1/1 for B1~8, 1/2 for B9~12, 1/3 for B13~15). Always returns prop `"Barbell"`. (If `floor < 1`, return `"", "None"`).
   - `kind == "Squat"`:
     - Pool = `{ "Boss_Gym_Idle_Squat" }` + (if `floor >= 3` then `"Boss_Gym_Exercise_AirSquat"`).
     - Equal probability. Always returns prop `"None"`.
   - `kind == "Kettlebell"`:
     - If `floor >= 7`: return `"Boss_Gym_Exercise_KettlebellSwing", "Kettlebell"`.
     - Else: delegate to `"Squat"` pool (returns `"Boss_Gym_Idle_Squat"` or `"Boss_Gym_Exercise_AirSquat"`, `"None"`).
   - **NEVER** return `Boss_Gym_Exercise_PushUp` or `Boss_Gym_Exercise_Burpee` from `PenWorkoutRules.pickClipForStation`!
4. **Backward Compatibility for `buildAllStations` / `buildGymExerciseStations`**:
   - `Rules.MAX_ALL_STATIONS = 19` (all Gym stations live in `1..19`).
   - `Rules.buildGymExerciseStations(side, depth)` returns `{}` (empty table) and `Rules.buildAllStations(side, depth)` returns `Rules.buildStations(side, depth)`.
   - `Rules.stationKind(id)` returns `"Dumbbell" | "Barbell" | "Squat" | "Kettlebell"` for `1..19` and `nil` outside `1..19`.
   - `Rules.isStationKindUnlocked(kind, highestClearedFloor)`:
     - `"Dumbbell"` / `"Squat"`: `true` (`floor >= 0`)
     - `"Barbell"`: `floor >= 1`
     - `"Kettlebell"` / `"KettlebellSwing"`: `floor >= 7`
     - `"PushUp"` / `"Burpee"`: `false` (Boss-only — never unlocked for Gym stations!)

## 4. Acceptance Criteria (Automated Tests Only)
- [ ] Unit tests in `tests/unit/PenWorkoutRules.spec.luau` verify:
  - Unified 19 stations (`1,3,7,11,15,17,19` Dumbbell; `5,9,13` Barbell; `10` Kettlebell; `2,4,6,8,12,14,16,18` Squat).
  - Lv.1 (`maxPenSlots = 4`) even with `highestClearedFloor = 15`: only slots `1..4` (2 Dumbbells + 2 Squats) are selectable and visible; ZERO Barbells and ZERO Kettlebells appear!
  - Dual unlock gate: Barbell slots (`5, 9, 13`) invisible & unselectable when `floor = 0` even if `maxPenSlots = 18`; become visible & selectable at `floor >= 1`.
  - Kettlebell slot (`10`): when `maxPenSlots >= 10` and `floor < 7`, equipment is hidden (`false, "None"`) and station runs Squat pool (`Squat` / `AirSquat`); at `floor >= 7`, Kettlebell equipment is visible and runs `KettlebellSwing`.
  - Strict pools: Dumbbell pool (`B0..4` = 1 clip, `B5+` = 2 clips); Barbell pool (`B1..8` = 1 clip, `B9..12` = 2 clips, `B13+` = 3 clips); Squat pool (`B0..2` = 1 clip, `B3+` = 2 clips).
  - `PushUp` and `Burpee` are NEVER returned by `pickStation` or `pickClipForStation` at any floor `0..15`.
- [ ] Unit tests in `tests/unit/BossCutsceneRules.spec.luau` verify all floors `0..15` (odd, even, tutorial, `> 15`) match the new order (`B1-2 OverheadSquat`, `B3-4 AirSquat`, `B5-6 BicepCurl`, `B7-8 KettlebellSwing`, `B9-10 Snatch`, `B11-12 PushUp`, `B13-14 BackSquat`, `B15 Burpee`) and `UpperBody` vs `FullBody` framing.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `lune`).
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 5. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-231.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (adapters, client drivers, Studio prefabs, Boss.model.json, or .xlsx tables).
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Workout -SkipContentCheck` and `-Filter BossCutscene -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-231.md` to `DONE` (with pass totals) and report changed files, exit code, and test totals concisely.
```
