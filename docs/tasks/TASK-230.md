# TASK-230: Fix Gym Entrance Z-Fighting (`PenFence_Lv1..15`) & PushUp/Burpee Floor Clipping

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(per `AGENTS.md`: 3D Studio prefab geometry polish, Mixamo boss animation Y-calibration/republish with `HasARD = true`, and Studio visual verification)*
- **Fallback Escalation**: Coordinate with Antigravity (`Gemini Neon`) if `LobbyWhiteboxAdapter` depth-stretching also needs code-side adjustment after prefab cleanup.
- **Status**: DONE
- **Pillar**: Idle / BossAction / Art

## 1. Goal (1-2 sentences)
Eliminate camera-angle Z-fighting / coplanar overlapping parts on the Gym entrance (`PenFence_Lv1..15` in `ServerStorage.Prefabs`) and lift the `Hips` Y trajectory of `Boss_Gym_Exercise_PushUp` and `Boss_Gym_Exercise_Burpee` so boss hands, arms, and chests rest cleanly on top of the floor (`Y >= 0.05` studs) without sinking underground.

## 2. Scope & Files
### Modify (Studio Cloud Place + 2 Animation IDs in Repo)
- `ServerStorage.Prefabs.PenFence_Lv1` .. `PenFence_Lv15` (Roblox Studio Cloud Place — NEVER map into `default.project.json`)
- `ReplicatedStorage.Animations` & `ReplicatedStorage.LocalMonsterKFS` (Studio — republish `Boss_Gym_Exercise_PushUp` & `Boss_Gym_Exercise_Burpee` with `HasARD = true`)
- `src/ReplicatedStorage/Animations/Boss.model.json` *(update ONLY the 2 published `AnimationId`s for `Boss_Gym_Exercise_PushUp` and `Boss_Gym_Exercise_Burpee`)*

### Out of Scope (Do NOT touch)
- Do NOT modify any Luau scripts under `src/` (`PenWorkoutRules`, `BossCutsceneRules`, `PenWorkoutAdapter`, `PenWorkoutDriver`, `LobbyWhiteboxAdapter` are handled by `TASK-231` and `TASK-232`).
- Do NOT modify any `.xlsx` data sheets, localization files, or `default.project.json` (`$ignoreUnknownInstances: true` MUST remain untouched).
- Do NOT modify any other boss animations (`BicepCurl`, `AirSquat`, `Snatch`, `OverheadSquat`, `BackSquat`, `KettlebellSwing`, combat clips, or idle clips).

## 3. Specification & Verification Requirements

### A. Gym Entrance Z-Fighting / Coplanar Overlap Fix (`PenFence_Lv1..15`)
- **Observed Issue**: Rotating the camera around the Gym entrance causes dark wall panels, purple/gold neon trims, diagonal arch braces, entrance pillars, and top emblem/dumbbell arch parts to flicker and clip through each other (especially visible on `PenFence_Lv5` and other arched/neon tiers).
- **Required Fix**:
  1. Audit all 15 prefabs (`PenFence_Lv1` .. `PenFence_Lv15`) in `ServerStorage.Prefabs`, focusing on the entrance arch, side pillars, diagonal braces, front wall faces, neon strips, and top emblem/dumbbell bar.
  2. Eliminate every coplanar face overlap (`BasePart` pairs sharing the exact same world X, Y, or Z face plane) by offsetting trim/neon/overlay faces outward by `0.04–0.08` studs or trimming inner overlapping core lengths by `0.06–0.1` studs so no two surfaces occupy the same plane.
  3. Preserve the exact `50 × 130` stud footprint, `PrimaryPart` pivot, `FenceLeft` part name/size contract (used by `LobbyWhiteboxAdapter` depth fitting), entrance opening clearance (`>= 20` studs height on `TallArch` tiers), and `EggSlot_1..4` clearance.
  4. Verify via Studio `screen_capture` from at least 3 camera angles (front-center, front-left 35°, front-right 35° / top-down) on `PenFence_Lv5`, `PenFence_Lv10`, and `PenFence_Lv15` (and spot-check `Lv1`) that entrance Z-fighting is completely gone.

### B. PushUp & Burpee Floor Penetration Fix (`Boss_Gym_Exercise_PushUp`, `Boss_Gym_Exercise_Burpee`)
- **Observed Issue**: During the prone/lowest frames of `Boss_Gym_Exercise_PushUp` and `Boss_Gym_Exercise_Burpee`, the boss's hands, forearms, and chest sink below the floor plane (`Y < 0`) in both the 1F Gym and Dungeon Boss Arenas (especially noticeable on broad/muscular boss rigs like Stage 5 Bull and Boar).
- **Source FBX**:
  - `assets/animations/mixamo_boss_exercise/Push Up.fbx` → `Boss_Gym_Exercise_PushUp`
  - `assets/animations/mixamo_boss_exercise/Burpee.fbx` → `Boss_Gym_Exercise_Burpee`
- **Required Fix**:
  1. Recalibrate the `Hips` Y curve on both clips so that throughout the entire loop at 60–120 Hz, the lowest point of the hands, wrists, elbows, chest, knees, and feet stays strictly **above the ground (`min Y >= 0.05` studs)** on actual skinned boss rigs (`Stage2/Boss` AND a bulky boss rig such as `Stage5/Boss`), while keeping palms visually planted on the ground during the push-up bottom pose (not floating high in mid-air).
  2. Maintain zero root XZ drift and smooth loop continuity.
  3. Publish both clips with **`AnimationRigData` (`HasARD = true`)** AND sync matching `KeyframeSequence`s into `ReplicatedStorage.LocalMonsterKFS`.
  4. Update ONLY `Boss_Gym_Exercise_PushUp` and `Boss_Gym_Exercise_Burpee` in `src/ReplicatedStorage/Animations/Boss.model.json`.
  5. Verify via Studio `screen_capture` (front + side low-angle ground-level view) at the lowest prone frame on `Stage2/Boss` and `Stage5/Boss` that hands rest cleanly on the floor with zero underground clipping.

### C. Cleanup & Save
- Remove any temporary test/preview instances from `Workspace` before `save_place`.
- Save the Studio Cloud Place after verification.

## 4. Acceptance Criteria
- [x] All `PenFence_Lv1..15` entrance assemblies audited and fixed for coplanar Z-fighting with `50 × 130` footprint and `PrimaryPart` preserved.
- [x] Studio `screen_capture` confirms clean entrance rendering from multiple camera angles on `PenFence_Lv5`, `PenFence_Lv10`, `PenFence_Lv15`.
- [x] `Boss_Gym_Exercise_PushUp` and `Boss_Gym_Exercise_Burpee` republished with `HasARD = true` + `LocalMonsterKFS` synced + `src/ReplicatedStorage/Animations/Boss.model.json` updated.
- [x] Studio readback & `screen_capture` on `Stage2/Boss` and `Stage5/Boss` confirm `min Y >= 0.05` studs at lowest prone frames with zero hand/chest floor penetration.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.

## 5. Codex Handoff Prompt (Copy & Paste)
> Select model: **`Codex (GPT-6.3 Astra)`**
```text
Read docs/tasks/TASK-230.md and docs/ASSET_SPEC.md (§1–§2) and execute strictly within Scope & Files.
Do NOT modify any Luau scripts under src/, .xlsx tables, localization files, default.project.json, or any animations other than Boss_Gym_Exercise_PushUp and Boss_Gym_Exercise_Burpee.

1) Audit and fix coplanar overlapping / Z-fighting parts on the Gym entrance across `ServerStorage.Prefabs.PenFence_Lv1` .. `PenFence_Lv15` (especially arch pillars, diagonal braces, dark wall panels, neon trims, and top dumbbell/crown emblems) by offsetting/trimming overlapping faces cleanly (`0.04–0.08` studs) while preserving the exact `50 × 130` footprint, `PrimaryPart`, and `FenceLeft` contract. Verify with multi-angle `screen_capture` on Lv5, Lv10, Lv15.
2) Fix floor penetration on `Boss_Gym_Exercise_PushUp` (`Push Up.fbx`) and `Boss_Gym_Exercise_Burpee` (`Burpee.fbx`) by raising `Hips` Y during the prone/ground frames so hands, forearms, chest, and feet stay cleanly above the floor (`min Y >= 0.05` studs) on both `Stage2/Boss` and bulky `Stage5/Boss` without floating awkwardly. Republish BOTH with `AnimationRigData` (`HasARD = true`), sync `ReplicatedStorage.LocalMonsterKFS`, and update ONLY those 2 IDs in `src/ReplicatedStorage/Animations/Boss.model.json`. Verify lowest prone frames with ground-level `screen_capture`.
3) Clean up temporary Workspace preview instances, `save_place`, run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, update Status in `docs/tasks/TASK-230.md` to DONE, and concisely report fixed tiers, new AnimationIds, min-Y readbacks, and verify.ps1 totals.
```
