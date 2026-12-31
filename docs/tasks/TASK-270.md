# TASK-270: Convert & Publish Mixamo Pull-Up Boss Animations (`Enter`, Edited Repeating `Loop`, `Exit`) with `HasARD = true`

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(3D animation retargeting, keyframe sequence trimming/loop editing, Roblox Studio MCP publishing with `AnimationRigData`, and skinned boss rig verification)*
- **Fallback Escalation**: Report blockers to Antigravity (`Gemini Neon`) for spec/script adjustment.
- **Status**: DONE
- **Pillar**: Idle / Art

## 1. Goal (1-2 sentences)
Import the three Mixamo pull-up FBX files from `assets/animations/mixamo_boss_pullup/` onto a skinned `HumanoidRigDescription` boss rig (`Stage2/Boss`), edit `Freehang Climb.fbx` into a clean repeating pull-up loop (removing the climb-over-the-bar portion and appending a smooth return-to-hang), publish all three with **`AnimationRigData` (`HasARD = true`)**, and register them in `ReplicatedStorage.LocalMonsterKFS`.

## 2. Scope & Files
### Create / Modify (Roblox Studio Cloud Place & Animation Assets)
- **Source FBX files (Read-Only)**:
  - `D:\WildHunter\assets\animations\mixamo_boss_pullup\Stand To Freehang.fbx`
  - `D:\WildHunter\assets\animations\mixamo_boss_pullup\Freehang Climb.fbx`
  - `D:\WildHunter\assets\animations\mixamo_boss_pullup\Freehang Drop.fbx`
- **Roblox Studio Cloud Place**:
  - Publish 3 boss animations with **`AnimationRigData` (`HasARD = true`)** (same contract as `TASK-223` / `Boss_Gym_Intro_Flex`):
    1. `Boss_Gym_PullUp_Enter` ← `Stand To Freehang.fbx` (`Loop = false`)
    2. `Boss_Gym_PullUp_Loop` ← `Freehang Climb.fbx` **edited into a repeating pull-up loop** (`Loop = true`)
    3. `Boss_Gym_PullUp_Exit` ← `Freehang Drop.fbx` (`Loop = false`)
  - Register matching `KeyframeSequence` copies inside `ReplicatedStorage.LocalMonsterKFS` (`Boss_Gym_PullUp_Enter`, `Boss_Gym_PullUp_Loop`, `Boss_Gym_PullUp_Exit`) for Studio fallback.
  - Save the updated Cloud Place via `save_place`.
- **Ticket Delivery Record**:
  - Update `## Delivery Record` in this file (`docs/tasks/TASK-270.md`) with the 3 published `rbxassetid://...` IDs and exact clip durations (`EnterSec`, `LoopCycleSec`, `ExitSec`) so Cursor (`TASK-272`) can wire them directly into `Boss.model.json` and `BossAnimationDataSheet.xlsx`.

### Out of Scope (Do NOT touch)
- `src/ReplicatedStorage/Shared/Rules/PenWorkoutRules.luau`, `PenWorkoutAdapter.luau`, `PenWorkoutDriver.luau` (already handled by Antigravity in `TASK-271`)
- `src/ReplicatedStorage/Animations/Boss.model.json` and `src/ReplicatedStorage/Shared/Table/BossAnimationDataSheet.xlsx` (handled by Cursor in `TASK-272` right after this ticket)
- `default.project.json`

## 3. Reference (Optional — KDS Reuse)
- Follow the exact publishing & verification contract proven in `docs/tasks/TASK-223.md` (which published the 8 exercise clips from `assets/animations/mixamo_boss_exercise/` with `HasARD = true` and reversed-return loops for `OverheadSquat` / `BackSquat`).
- In-place XZ baking reference: `scripts/studio/bake_inplace_kfs.luau`.

## 4. Specification & Animation Contracts

### A. Clip 1 — `Boss_Gym_PullUp_Enter` (from `Stand To Freehang.fbx`)
- **Action**: Monster jumps up from standing on the floor and catches the overhead pull-up bar in a clean dead-hang pose.
- **Constraints**:
  - `Loop = false`.
  - Strip horizontal XZ drift (keep vertical Y motion and full bone rotations intact).
  - Verify the final keyframe ends in a stable two-hand overhead hanging pose that blends seamlessly into `Boss_Gym_PullUp_Loop` frame 0.

### B. Clip 2 — `Boss_Gym_PullUp_Loop` (Edited from `Freehang Climb.fbx`)
- **CRITICAL EDIT**: `Freehang Climb.fbx` contains BOTH the initial pull-up lift AND climbing up/over the ledge afterward.
- **Required Transformation**:
  1. Inspect the imported `Freehang Climb.fbx` keyframes on `Stage2/Boss` to locate:
     - `t_hang`: opening clean dead-hang pose (arms extended overhead, body hanging vertically).
     - `t_peak`: peak of the pull-up where the head/chin/chest reaches bar height with elbows strongly bent — **STRICTLY BEFORE** the hands push down onto the ledge or the legs/torso swing up to climb over!
  2. Trim all frames after `t_peak` (discard the climb-up / mantle portion completely).
  3. Build a seamless ping-pong repeating loop:
     - Forward segment: `t_hang → t_peak` (pulling up).
     - Optional brief hold (~0.08–0.15s) at `t_peak` for weight/power feel.
     - Reversed return segment: `t_peak → t_hang` (lowering smoothly back to dead-hang so last frame matches frame 0 identically!).
  4. Strip horizontal XZ drift, preserve vertical pull-up lift (`Position.Y` relative to hang), and set `Loop = true`.
  5. Target clean cycle duration: **`~1.8 – 2.6` seconds per rep** (record exact `LoopCycleSec` in Delivery Record).

### C. Clip 3 — `Boss_Gym_PullUp_Exit` (from `Freehang Drop.fbx`)
- **Action**: Monster releases the bar from the hanging pose and drops cleanly back down onto its feet on the floor.
- **Constraints**:
  - `Loop = false`.
  - Strip horizontal XZ drift; preserve vertical drop/landing recovery so the final frame ends cleanly standing upright on the ground.

### D. Boss Rig Verification Contract (CRITICAL — Prevents Frozen Bosses)
- Every published clip MUST include **`AnimationRigData` (`HasARD = true`)** so Roblox natively retargets onto skinned `HumanoidRigDescription` bosses on **both Live servers and Studio**.
- Fetch back each published `rbxassetid://...` via Studio and verify:
  1. `HasARD == true`
  2. Matches `ReplicatedStorage.LocalMonsterKFS` keyframe count
  3. Plays visibly on a skinned `Stage2/Boss` clone stepped at 60 Hz (non-zero bone travel on arms, forearms, spine, and hips throughout each clip).
- Clean up all temporary preview/rig clones in `Workspace` before calling `save_place`.

## 5. Acceptance Criteria
- [x] All 3 clips (`Boss_Gym_PullUp_Enter`, `Boss_Gym_PullUp_Loop`, `Boss_Gym_PullUp_Exit`) published with `HasARD = true` and verified playing cleanly on `Stage2/Boss`.
- [x] `Boss_Gym_PullUp_Loop` contains ONLY the repeating pull-up motion (no climb-over-the-bar portion) and loops seamlessly (`start pose == end pose`).
- [x] All 3 `KeyframeSequence` assets saved in `ReplicatedStorage.LocalMonsterKFS` and Studio Cloud Place saved via `save_place`.
- [x] Delivery Record below filled with all 3 `rbxassetid://...` IDs and exact durations (`EnterSec`, `LoopCycleSec`, `ExitSec`).

## Delivery Record (Fill in on completion)
| Clip Name | Published AnimationId | Duration / CycleSec | HasARD |
| --- | --- | --- | --- |
| `Boss_Gym_PullUp_Enter` | `rbxassetid://123724781342134` | `EnterSec = 1.7` | true |
| `Boss_Gym_PullUp_Loop` | `rbxassetid://84216220289999` | `LoopCycleSec = 2.1` | true |
| `Boss_Gym_PullUp_Exit` | `rbxassetid://126756505291119` | `ExitSec = 4/3` (40/30 s) | true |

Roblox returned track lengths of 1.7000000476837158, 2.0999999046325684 and 1.3333333730697632 seconds respectively. Fetched clips matched the 52, 62 and 41 local keyframe counts. All three had zero root XZ translation and showed hip, spine, bilateral arm and forearm travel on skinned Stage2/Boss clones at 60 Hz.

The loop uses source frames 0–20 at 30 fps, suppresses the early knee tuck, scales the vertical lift by 1.4 for Stage2 proportions and corrects the grip. It eases up for 1 s, holds for 0.1 s and reverses for 1 s. Published endpoints matched exactly. Maximum wrist displacement from hang was 0.025 studs. Exit starts at Enter’s hang height and rejoins the source landing trajectory by frame 15.

Removed preview clones and saved the Cloud Place as version 189.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`GPT-6.3 Astra`** (Codex with Roblox Studio MCP)
```text
Read docs/tasks/TASK-270.md and execute strictly within its Scope & Files and Animation Contracts.
Convert the 3 Mixamo FBX files under assets/animations/mixamo_boss_pullup/ (`Stand To Freehang.fbx`, `Freehang Climb.fbx`, `Freehang Drop.fbx`) onto a skinned `HumanoidRigDescription` boss rig (`Stage2/Boss`) using Roblox Studio MCP:
1. `Boss_Gym_PullUp_Enter` (from `Stand To Freehang.fbx`, Loop=false, XZ in-place).
2. `Boss_Gym_PullUp_Loop` (edited from `Freehang Climb.fbx`: trim strictly at the pull-up peak BEFORE the climb-over/mantle phase, append a smooth reversed return back to dead-hang so it loops seamlessly, Loop=true, XZ in-place).
3. `Boss_Gym_PullUp_Exit` (from `Freehang Drop.fbx`, Loop=false, XZ in-place).
CRITICAL: Publish all 3 with AnimationRigData (`HasARD = true`), register matching KeyframeSequences in `ReplicatedStorage.LocalMonsterKFS`, verify 60 Hz bone motion on a `Stage2/Boss` clone, remove temporary preview objects, and call `save_place`.
Do NOT edit files under `src/` (handled by TASK-271 and TASK-272). Fill in the Delivery Record table in `docs/tasks/TASK-270.md` with the 3 `rbxassetid://...` IDs and exact durations, and update `Status` to `DONE`.
```
