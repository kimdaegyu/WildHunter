# TASK-232: Wire Unified 19-Slot Gym Equipment Gating & Zone Workouts into Server/Client Adapters

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon`
- **Depends On**: `TASK-231` (pure rules in `PenWorkoutRules.luau` & `BossCutsceneRules.luau`)
- **Status**: DONE (1107/1107 PASS)
- **Pillar**: Idle / BossAction

## 1. Goal (1-2 sentences)
Wire the unified 19-slot Gym equipment gating (`PenSlots` + `highestClearedFloor`), strict Barbell/Dumbbell/Kettlebell/Squat station behavior, and collision zone filtering from `TASK-231` into `LobbyWhiteboxAdapter`, `PenWorkoutAdapter`, and `PenWorkoutDriver`.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau` *(stamp `StationKind` including `Barbell`/`Kettlebell` and `PropType` on `PenWorkout_Station1..19` anchors)*
- `src/ServerScriptService/Server/Adapters/PenWorkoutAdapter.luau` *(validate station occupancy & availability strictly within `1..unlocked` using `PenWorkoutRules`, pick strict station clip & prop type)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/PenWorkoutDriver.luau` *(gate Dumbbell/Barbell/Kettlebell ground equipment & collision zones via `Rules.isEquipmentVisibleForStation(id, unlockedCount, clearedFloor)`, remove legacy `20..26` duplicate spawns, ensure clean ground-prop restore on release/upgrade/recall)*
- `tests/unit/` *(verify adapter contract & regression tests if applicable)*

### Out of Scope (Do NOT touch)
- `PenFence_Lv1..15` Studio prefabs and `PushUp`/`Burpee` FBX animations (handled by `TASK-230`).
- Pure rule math already owned by `TASK-231`.

## 3. Specification & Edge Cases
1. **`LobbyWhiteboxAdapter.luau`**:
   - When generating `PenWorkout_Station1..19` attachments on `PlotGround`, stamp `StationId`, `StationKind` (`Dumbbell` / `Barbell` / `Squat` / `Kettlebell`), `StationYaw`, and `PropType` from `PenWorkoutRules.buildStations(side, depth)`.
2. **`PenWorkoutAdapter.luau`**:
   - Validate existing `GymPoint` leases strictly against `1..unlocked` and `Rules.isStationSelectable` (or `Barbell` floor gate) so upgrading/downgrading or floor resets never leave stale leases.
   - Use `Rules.pickStation(unlocked, occupied, ..., highestClearedFloor)` and `Rules.pickClipForStation(plan.kind, highestClearedFloor, rng:NextNumber())`.
   - Never assign `PushUp` or `Burpee` to Gym companions.
3. **`PenWorkoutDriver.luau`**:
   - Build `zones[1..19]` from `PenWorkout_Station1..19` (falling back to `Rules.buildStations(side, depth)` if an anchor is missing). Do NOT spawn legacy `id = 20..26` duplicate equipment.
   - In `syncUnlockedEquipment`: for each `id = 1..Rules.MAX_STATIONS`, call `Rules.isEquipmentVisibleForStation(id, unlockedCount, clearedFloor)`:
     - `DualDumbbell` → spawn dumbbell pair (scaled 1.5×, `sideOffset = ±2.4`).
     - `Barbell` → spawn Barbell prop at `(zone.x, 1.0, zone.z)` with `zone.yaw`.
     - `Kettlebell` → spawn Kettlebell prop at `(zone.x, 0.9, zone.z)` with `zone.yaw`.
     - `false / "None"` → destroy any existing ground prop for that slot.
   - In `prepare`: only register `activeZones[id]` collision circles for slots that either have visible floor equipment (`DualDumbbell`/`Barbell`/`Kettlebell`) OR are currently occupied by a squatting companion. Locked Barbell/Kettlebell slots MUST NOT leave invisible collision blockers!
   - Ensure `hideHeldGround()` and `Gym.release()` cleanly hide/restore ground Barbell, Kettlebell, and Dumbbell pairs on workout start/end, companion recall, dismantle, or Pen tier upgrade.

## 4. Acceptance Criteria
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.
- [ ] User Studio playtest checklist provided for Lv.1 Gym (no Barbell/Kettlebell), Pen upgrade unlocks, B1F~B15F workout pools, and Boss Intro order.
