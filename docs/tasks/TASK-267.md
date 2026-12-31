# TASK-267: Gym Lv.10 Rear-Bottom Barbell Slot & Lv.15 Rear-Wall Pull-Up Bar Station (Yellow-Track Routing & Pull-Up Kinematics)

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon` *(cross-system server/client workout station synchronization, patrol track branch/exit routing, and procedural pull-up bone kinematics)*
- **Fallback Escalation**: Owned directly by Antigravity (`Gemini Neon`).
- **Status**: DONE (full verification 1261/1261 across 126 files, exit 0)
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Add two high-tier 1F Gym workout stations matching `헬스장슬롯추가.png`: (1) convert the rear-bottom red-box zone (Station `19`) into a Barbell station unlocked & placed at **Pen Level 10**, and (2) add a rear-wall blue-line **Pull-Up Bar** station (Station `20`) unlocked & placed at **Pen Level 15**, sized so the largest tamed monster hangs and performs pull-ups cleanly with yellow-track entry/exit routing.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/PenWorkoutRules.luau`
- `src/ServerScriptService/Server/Adapters/PenWorkoutAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/PenWorkoutDriver.luau`
- `tests/unit/PenWorkoutRules.spec.luau`
- `tests/unit/GymExerciseRules.spec.luau`

### Out of Scope (Do NOT touch)
- Companion grade visuals, equipment skins, pumping aura VFX, or `GradeDataSheet` scale (`TASK-268`, owned by Cursor `Grok 4.7 High`)
- 11–15 tier Pen fence top ornament redesign & Studio 3D `PullUpBar` prefab authoring (`TASK-269`, owned by Codex `GPT-6.3 Astra`)
- `FacilityUpgradeDataSheet.xlsx` (`PenSlots` and `UpgradeGoldCost` remain unchanged)
- `PenWorldController.client.luau` overhead/aura styling (handled in `TASK-268`)

## 3. Reference (Optional — KDS Reuse)
- Layout reference: user-supplied `헬스장슬롯추가.png` (top-down Pen view: `-Z` gate on left, `+Z` rear wall on right, `+X` Top row, `-X` Bottom row, yellow oval track with rear-arc branches into blue pull-up bar and red bottom-rear barbell zone).

## 4. Specification & Data Contracts

### A. Pure Workout Rules (`PenWorkoutRules.luau`)
1. **Types & Constants**:
   - Extend `StationKind` with `"PullUp"`.
   - Extend `WorkoutPropType` with `"PullUpBar"`.
   - Extend `WorkoutStation.row` to `"Top" | "Center" | "Bottom" | "Back"` and add optional `unlockPenLevel: number?`.
   - Raise `Rules.MAX_STATIONS = 20`, `Rules.MAX_ALL_STATIONS = 20`, `Rules.EXERCISE_STATION_START = 21`.
   - Add Pull-Up constants:
     - `Rules.PULL_UP_BAR_HEIGHT_STUDS = 19.5` (tall enough for the largest Mythic/Stage14 boss scaled to `0.75 * 1.12` to hang with raised arms and clear feet above ground).
     - `Rules.PULL_UP_BAR_WIDTH_STUDS = 18.0`
     - `Rules.PULL_UP_STROKE_STUDS = 2.6`
     - `Rules.BARBELL_REAR_UNLOCK_PEN_LEVEL = 10`
     - `Rules.PULL_UP_UNLOCK_PEN_LEVEL = 15`
   - Export `PullUpPose`:
     ```luau
     export type PullUpPose = {
         pull: number,
         armRaiseAngle: number,
         foreArmBendAngle: number,
         kneeBendAngle: number,
         spineArchAngle: number,
         liftStuds: number,
     }
     ```
2. **Station Specs (`buildStations`)**:
   - **Station `19`** (`Bottom` row, red-box area): `kind = "Barbell"`, `propType = "Barbell"`, `x = -side * 0.31`, `z = depth * 0.38`, `yaw = -math.pi / 2`, `unlockPenLevel = 10`.
   - **Station `20`** (`Back` row, blue-line area): `kind = "PullUp"`, `propType = "PullUpBar"`, `x = 0`, `z = depth * 0.445`, `yaw = 0`, `unlockPenLevel = 15`.
3. **Facility-Level Unlock Contract (Backward-Compatible)**:
   - Extend `isEquipmentVisibleForStation`, `isStationSelectable`, and `pickStation` with an optional trailing `penLevel: number?` parameter:
     - For stations with `unlockPenLevel` (`19` -> Lv.10, `20` -> Lv.15):
       - When `penLevel` is provided: unlocked iff `sanitizePenLevel(penLevel) >= unlockPenLevel` (independent of `PenSlots` cap `18`, and immediately active at Pen Lv.10 / Lv.15).
       - When `penLevel == nil`: falls back to `stationId <= unlockedStationCount(maxPenSlots)` for backward compatibility with existing tests.
     - For Station `19` when unlocked via `penLevel >= 10`: Barbell equipment is visible and selectable even if `highestClearedFloor == 0` (`pickClipForStation` uses `OverheadSquat` fallback when `allowPenLevelBarbell == true`).
     - For Station `20` (`PullUp`): visible & selectable whenever unlocked (`penLevel >= 15`); `pickClipForStation("PullUp", ...)` returns `"Boss_Gym_Exercise_PullUp", "PullUpBar"`.
4. **Yellow-Track Entry & Exit Routing (`stationEntryDistance`, `approachStep`)**:
   - `row == "Back"` (`Station 20`): branch point is the exact rear-arc apex `entryS = 2 * straightZ + (math.pi * laneHalfX) * 0.5` (`x = 0, z = +trackHalfZ`).
   - `row == "Bottom"` with `station.z > straightZ` (`Station 19`): branch point lies along the lower-rear curved section of the yellow loop (`angle = math.pi * 0.82`) so monsters branch cleanly into the red box and re-enter the bottom straight (`-X`) upon finishing.
5. **Procedural Pull-Up Kinematics (`Rules.pullUpPose(u: number, maxStrokeStuds: number?): PullUpPose`)**:
   - `u in [0, 1]` drives smooth `pull = math.sin(math.pi * u) ^ 2`.
   - Arms stay raised overhead gripping the bar; elbows bend as `pull` rises to `1`, knees tuck gently behind, and `liftStuds = pull * stroke`.

### B. Server Adapter (`PenWorkoutAdapter.luau`)
- Read `plot:GetAttribute("PenLevel")` (`resolvePenLevel(plot)`).
- Pass `penLevel` to `Rules.isStationSelectable` and `Rules.pickStation`.
- When `plan.kind == "Barbell"` at `highestClearedFloor < 1` (Pen Lv.10 unlock before B1F clear), fall back clip to `"Boss_Gym_Exercise_OverheadSquat"` with `propType = "Barbell"`.
- When `plan.kind == "PullUp"`, set `GymClip = "Boss_Gym_Exercise_PullUp"`, `GymProp = "PullUpBar"`, `GymPeriod = 2.4`, `GymSfx = "BossSwing"`.

### C. Client Workout Driver (`PenWorkoutDriver.luau`)
- Track `penLevel` alongside `unlockedCount` and `clearedFloor` in `syncUnlockedEquipment` so upgrading the Pen to Lv.10 spawns Station `19`'s Barbell and upgrading to Lv.15 spawns Station `20`'s Pull-Up Bar immediately.
- Support `propKind == "PullUpBar"`:
  - Clone `ReplicatedStorage.Prefabs.GymProps.PullUpBar` if present (authored in `TASK-269`), otherwise build a clean dark-iron & gold-accented fallback `PullUpBar` frame (`barHeight = 19.5`, `width = 18.0`, `TopBar` part, `BarHeightStuds` attribute, `CanCollide = false`).
  - Place at `pivot * CFrame.new(zone.x, 0, zone.z) * CFrame.Angles(0, zone.yaw, 0)` and seat cleanly on `groundTopY`.
- During `Gym.animate` for `propType == "PullUpBar"`:
  - Keep the pull-up rack visible (never hide the rack like handheld dumbbells!).
  - Resolve bar world height (`groundTopY + barHeightStuds`), calibrate monster bone axes once, apply `Rules.pullUpPose(u)`, and dynamically position the model vertically so the monster's hands stay locked to the bar height while feet remain safely off the floor for every monster scale.
  - On `Gym.release`, reset bone transforms cleanly so the monster returns to ground patrol immediately.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/PenWorkoutRules.spec.luau` verifies 20 stations, Station 19 (`Barbell`, Lv.10), Station 20 (`PullUp`, Lv.15), yellow-track entry points for both new stations, and `pullUpPose` bounds/edge cases.
- [ ] `tests/unit/GymExerciseRules.spec.luau` verifies Lv.10/Lv.15 unlock gating while preserving all B1F–B15F exercise rules.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`).
- [ ] Zero Roblox engine globals inside `Shared/Rules/PenWorkoutRules.luau`.

## 6. Handoff Prompt (Copy & Paste)
> Executed directly by Antigravity (`Gemini Neon`) in this session.
