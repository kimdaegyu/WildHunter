# TASK-233: Publish Updated OverheadSquat, BackSquat & New AirSquatBentArms Boss Animations (Remove Snatch)

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(per `AGENTS.md`: Mixamo FBX → Roblox Studio `HasARD = true` animation publishing, `LocalMonsterKFS` sync, and skinned boss playback verification)*
- **Fallback Escalation**: Report blockers to Antigravity (`Gemini Neon`) if rig retargeting or `Boss.model.json` contract adjustment is needed.
- **Status**: DONE
- **Pillar**: Idle / BossAction / Art

## 1. Goal (1-2 sentences)
Convert and publish the 3 updated/new Mixamo exercise FBX files (`Overhead Squat.fbx`, `Back Squat.fbx`, `Air Squat Bent Arms.fbx`) with **`AnimationRigData` (`HasARD = true`)** into Roblox Studio (`ReplicatedStorage.Animations` + `ReplicatedStorage.LocalMonsterKFS`), remove the retired `Boss_Gym_Exercise_Snatch` clip from Studio, and update the 3 published `AnimationId`s in `src/ReplicatedStorage/Animations/Boss.model.json`.

## 2. Scope & Files
### Modify (Roblox Studio Cloud Place + 3 Animation IDs in Repo)
- `ReplicatedStorage.LocalMonsterKFS` (Studio):
  - Replace `Boss_Gym_Exercise_OverheadSquat` ← `assets/animations/mixamo_boss_exercise/Overhead Squat.fbx`
  - Replace `Boss_Gym_Exercise_BackSquat` ← `assets/animations/mixamo_boss_exercise/Back Squat.fbx`
  - Add `Boss_Gym_Exercise_AirSquatBentArms` ← `assets/animations/mixamo_boss_exercise/Air Squat Bent Arms.fbx`
  - Remove `Boss_Gym_Exercise_Snatch`
- `ReplicatedStorage.Animations` (Studio):
  - Publish the 3 clips above with **`AnimationRigData` (`HasARD = true`)** and remove `Boss_Gym_Exercise_Snatch` if present in Studio.
- `src/ReplicatedStorage/Animations/Boss.model.json`:
  - Update ONLY the 3 `AnimationId` values for:
    - `Boss_Gym_Exercise_OverheadSquat`
    - `Boss_Gym_Exercise_BackSquat`
    - `Boss_Gym_Exercise_AirSquatBentArms` *(currently holds a temporary fallback ID until published)*

### Out of Scope (Do NOT touch)
- Do NOT modify any Luau scripts under `src/` (`AnimationContractRules`, `BossCutsceneRules`, `PenWorkoutRules`, `DungeonRuntimeAdapter`, `PenWorkoutDriver`, `BossCutsceneDriver` are already updated and verified).
- Do NOT modify any `.xlsx` / `.txt` data sheets, localization files, or `default.project.json` (`$ignoreUnknownInstances: true` MUST remain untouched).
- Do NOT touch any other animations (`BicepCurl`, `AirSquat`, `PushUp`, `Burpee`, `KettlebellSwing`, combat clips, or idle clips).

## 3. Specification & Rig Contract (CRITICAL)
1. **Source FBX Files** (`D:\WildHunter\assets\animations\mixamo_boss_exercise\`):
   - `Overhead Squat.fbx` → `Boss_Gym_Exercise_OverheadSquat` (B1F unlock, `Barbell` held overhead)
   - `Air Squat Bent Arms.fbx` → `Boss_Gym_Exercise_AirSquatBentArms` (B9F unlock, `None` prop, Squat variation)
   - `Back Squat.fbx` → `Boss_Gym_Exercise_BackSquat` (B13F unlock, `Barbell` held on upper back/shoulders)
2. **Skinned Boss Rig Contract**:
   - Every published clip MUST include **`AnimationRigData` (`HasARD = true`)** (same format as `Boss_Gym_Intro_Flex`) so Roblox natively retargets R15 poses onto `HumanoidRigDescription` bones on Live servers and Studio.
   - Register matching `KeyframeSequence`s in `ReplicatedStorage.LocalMonsterKFS` for Studio fallback.
   - Ensure smooth loop continuity (reversed return to opening pose if the source FBX is a one-way rep, matching `TASK-223` practice) and zero root XZ drift.
   - Verify playback on an actual skinned `HumanoidRigDescription` boss rig (`Stage2/Boss` and/or `Stage5/Boss`), confirming non-zero bone travel throughout the loop and no underground foot/barbell sinking.
3. **Retire `Snatch`**:
   - Delete `Boss_Gym_Exercise_Snatch` from `ReplicatedStorage.LocalMonsterKFS` (and `ReplicatedStorage.Animations` if present as a Studio instance).
   - Do NOT delete `assets/animations/mixamo_boss_exercise/Snatch.fbx` on disk unless explicitly requested by the user.
4. **Cleanup & Save**:
   - Remove any temporary test/preview clones from `Workspace` before calling `save_place`.

## 4. Acceptance Criteria
- [x] `Boss_Gym_Exercise_OverheadSquat`, `Boss_Gym_Exercise_BackSquat`, and `Boss_Gym_Exercise_AirSquatBentArms` published with `HasARD = true` (verified via readback).
- [x] Matching `KeyframeSequence`s registered in `ReplicatedStorage.LocalMonsterKFS`, and `Boss_Gym_Exercise_Snatch` removed from Studio.
- [x] Verified smooth looped playback on skinned `Stage2/Boss` (non-frozen, zero root drift).
- [x] `src/ReplicatedStorage/Animations/Boss.model.json` updated with the 3 new `rbxassetid://...` IDs.
- [x] Temporary Workspace clones removed and Cloud Place saved (`save_place`).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.

## 5. Codex Handoff Prompt (Copy & Paste)
> Select model: **`Codex (GPT-6.3 Astra)`**
```text
Read docs/tasks/TASK-233.md and docs/ASSET_SPEC.md (§1–§2) and execute strictly within Scope & Files.
Do NOT modify any Luau scripts under src/, .xlsx/.txt tables, localization files, default.project.json, or any animations other than OverheadSquat, BackSquat, AirSquatBentArms, and removing Snatch.

1) Convert and publish 3 Mixamo FBX clips from `assets/animations/mixamo_boss_exercise/`:
   - `Overhead Squat.fbx` -> `Boss_Gym_Exercise_OverheadSquat`
   - `Back Squat.fbx` -> `Boss_Gym_Exercise_BackSquat`
   - `Air Squat Bent Arms.fbx` -> `Boss_Gym_Exercise_AirSquatBentArms`
   CRITICAL: All 3 published clips MUST include `AnimationRigData` (`HasARD = true`), smooth loop continuity, zero root XZ drift, and matching `KeyframeSequence`s in `ReplicatedStorage.LocalMonsterKFS`. Remove `Boss_Gym_Exercise_Snatch` from `ReplicatedStorage.LocalMonsterKFS` (and Studio `ReplicatedStorage.Animations` if present).
2) Verify looped playback on an actual skinned `HumanoidRigDescription` boss rig (`Stage2/Boss`) — never only an R15 dummy — and update ONLY those 3 `AnimationId`s in `src/ReplicatedStorage/Animations/Boss.model.json`.
3) Clean up any temporary Workspace preview instances, call `save_place`, run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, update Status in `docs/tasks/TASK-233.md` to DONE, and report the 3 new AnimationIds and verification summary concisely.
```
