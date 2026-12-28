# TASK-221: Mixamo Mocap Boss Combat Animations — FBX-to-R15 (`HasARD = true`) Conversion & Publish

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(per `AGENTS.md`: 3D animation authoring, Blender MCP / Studio MCP retargeting, `AnimationRigData` publishing, and Studio visual rig verification)*
- **Fallback Escalation**: Coordinate with Antigravity (`Gemini Neon`) if runtime playback speed or marker timing requires Luau adapter adjustments.
- **Status**: DONE
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Replace the procedural boss combat animations with the user-supplied **Mixamo mocap `.fbx` clips** in `assets/animations/mixamo_boss/`, faithfully preserving their natural human/monster weight, athletic knee bend, forward head gaze, heavy stomping walk, and full-body punch/swipe follow-through while converting them into **Roblox R15 `KeyframeSequence` + `AnimationRigData` (`HasARD = true`)** clips with exact Keyframe Markers, zero root XZ drift, zero ground penetration, and mandatory **Studio front/side visual screenshot verification**.

## 2. Scope & Files
### Source Assets (Read-Only Input)
- `assets/animations/mixamo_boss/`:
  - `Idle.fbx`
  - `Walk.fbx`
  - `Brake.fbx`
  - `Jab Left.fbx`, `Jab Right.fbx`
  - `Punching_left_jab_under.fbx`, `Punching_right_jab_under.fbx`
  - `LeftHook.fbx`, `RightHook.fbx`
  - `OneTwo.fbx`
  - `TwoHandSlam.fbx`
  - `Swipe Left.fbx`, `Swipe Right.fbx`

### Create / Modify
- `src/ReplicatedStorage/Animations/Boss.model.json` *(update published Roblox `AnimationId`s for the 11 target clips + 2 mirrored legacy slots: `Boss_AshWyvern_Walk` and `Boss_AshWyvern_ClawSwipe_01`)*

### Out of Scope (Do NOT touch)
- Do NOT modify `Boss_Pen_Idle`, `Boss_Pen_Walk`, `Boss_Gym_*`, `Boss_Common_LeapSlam`, `Boss_Common_HeavySlam`, or CC clips (`Knockdown`, `Stun`, `PartBreak`, `HitFlinch`, `Boss_102_*`).
- Do NOT modify any Luau gameplay/adapter scripts (`DungeonRuntimeAdapter.luau`, `BossPoseRules.luau`, `BossMultiStageRules.luau`), `.xlsx` data sheets, or `.gitignore`.
- Do NOT remove `"$ignoreUnknownInstances": true` in `default.project.json` or remap `ServerStorage.Prefabs`.

## 3. Reference
- `docs/ASSET_SPEC.md` *(§1 Boss Rig Standard — `HumanoidRigDescription` + `HasARD = true`, §2 Keyframe Markers)*
- `src/ReplicatedStorage/Shared/Table/BossAnimationDataSheet.txt` *(`Boss_Common_Chase_Loop` `CycleSec = 0.88`)*
- `src/ReplicatedStorage/Animations/Boss.model.json` *(target registry)*

## 4. Source FBX → 11 Boss Clip Mapping

| # | Target Clip Name | Source FBX (`assets/animations/mixamo_boss/`) | Target Duration | Mirror Slot | Mandatory Keyframe Markers (align to real mocap peaks!) |
|---|---|---|---|---|---|
| 1 | `Boss_AshWyvern_Idle` | `Idle.fbx` | **`1.80s–3.50s`** *(seamless loop)* | — | — *(looped)* |
| 2 | `Boss_Common_Chase_Loop` | `Walk.fbx` | **`0.88s`** *(seamless 2-step loop, matches `CycleSec = 0.88`)* | `Boss_AshWyvern_Walk` (mirror ID) | `Footstep` (L contact), `Footstep` (R contact) |
| 3 | `Boss_Common_Brake` | `Brake.fbx` | **`0.45s–0.75s`** | — | `Footstep` *(plant contact)* |
| 4 | `Boss_Common_Basic_Jab` | **`Punching_left_jab_under.fbx`** *(prefer if it aims lower toward player head; fallback `Jab Left.fbx`)* | **`0.65s–0.90s`** | — | `Telegraph`, `HitStart`, `HitEnd` |
| 5 | `Boss_Common_Basic_RightCross` | **`Punching_right_jab_under.fbx`** *(prefer if it aims lower toward player head; fallback `Jab Right.fbx` or `RightHook.fbx`)* | **`0.80s–1.10s`** | — | `Telegraph`, `HitStart`, `HitEnd` |
| 6 | `Boss_Common_Basic_LeftHook` | `LeftHook.fbx` | **`0.95s–1.30s`** | — | `Telegraph`, `HitStart`, `HitEnd` |
| 7 | `Boss_Common_Basic_OneTwo` | `OneTwo.fbx` | **`1.30s–1.80s`** | — | `Telegraph`, `HitStart` (hit 1), `HitEnd` (hit 1), `HitStart` (hit 2), `HitEnd` (hit 2) |
| 8 | `Boss_Common_Basic_TwoHandSlam` | `TwoHandSlam.fbx` | **`1.50s–2.10s`** | — | `Telegraph`, `HitStart`, `HitEnd`, `SFX` *(at ground impact)* |
| 9 | `Boss_Common_Basic_OneTwoSlam` | **Splice `OneTwo.fbx` → `TwoHandSlam.fbx`** *(seamless 0.12–0.18s blend from hit-2 follow-through directly into slam overhead hoist — zero neutral reset!)* | **`2.40s–3.10s`** | — | `Telegraph`, `HitStart` (1), `HitEnd` (1), `HitStart` (2), `HitEnd` (2), `Telegraph` (slam), `HitStart` (slam), `HitEnd` (slam), `SFX` (slam) |
| 10 | `Boss_Common_Swipe_Left` | `Swipe Left.fbx` | **`1.60s–2.55s`** | `Boss_AshWyvern_ClawSwipe_01` (mirror ID) | `Telegraph`, `HitStart`, `HitEnd`, `SFX` |
| 11 | `Boss_Common_Swipe_Right` | `Swipe Right.fbx` | **`1.60s–2.55s`** | — | `Telegraph`, `HitStart`, `HitEnd`, `SFX` |

## 5. Critical Conversion & Retargeting Rules (Do NOT Break Mocap Fidelity!)

1. **Preserve Real Mixamo Mocap Motion (NO Procedural Replacement)**:
   - Extract the actual bone animation curves from each `.fbx` (e.g., via Blender MCP / Python `bpy` or Roblox Studio FBX import) and map `mixamorig:*` joint rotations + `Hips` vertical/subtle weight shift cleanly onto standard **R15 `KeyframeSequence` + `AnimationRigData` (`HasARD = true`)**.
   - **Do NOT overwrite the mocap curves with hand-coded procedural poses.** Only apply minimal, surgical cleanup listed in rules 2–5 below.
2. **Coordinate System & Orientation Sanity (CRITICAL)**:
   - Mixamo FBX faces `+Z` (Blender `-Y`), while Roblox R15 faces `-Z`.
   - Ensure zero 180° backwards flipping, zero left/right arm inversion, and zero twisted shoulders/wrists/knees when retargeted onto `Stage2/Boss` and `Stage5/Boss` (`HumanoidRigDescription`).
   - Verify that `Idle.fbx` faces forward (`-Z` in Roblox local space), `Jab Left.fbx` / `LeftHook.fbx` / `Swipe Left.fbx` genuinely strike with the **left** arm, and `RightCross` / `Swipe Right.fbx` genuinely strike with the **right** arm!
3. **Zero Root XZ Drift (`In Place` Normalization)**:
   - If any source FBX (`Walk.fbx`, `Brake.fbx`, `TwoHandSlam.fbx`, `Swipe_*.fbx`, etc.) contains forward/lateral root locomotion drift, strip the net start-to-end XZ translation from `Hips` / `HumanoidRootPart` so `HumanoidRootPart` XZ drift is strictly `0` and looping/attack clips stay anchored in place (while keeping natural in-stride weight transfer).
4. **Zero Ground Penetration (`120 Hz min Y >= 0`) & Seamless Looping**:
   - Calibrate the vertical `Hips` Y offset against the boss rig's foot soles so 120 Hz skinned-mesh & bone sampling stays strictly **`>= 0`** on both `Stage2/Boss` and `Stage5/Boss` (feet touching the ground naturally, neither floating high nor sinking into the floor).
   - Ensure `Boss_AshWyvern_Idle` and `Boss_Common_Chase_Loop` loop seamlessly (first frame ≈ last frame with zero pop).
5. **Marker Alignment to Actual Mocap Peaks**:
   - Place **`Footstep`** markers at the exact frames where Left and Right feet strike the ground in `Walk.fbx` (`Boss_Common_Chase_Loop`) and `Brake.fbx`.
   - Place **`Telegraph`**, **`HitStart`**, **`HitEnd`**, and **`SFX`** markers at the actual windup start and peak strike/impact window of each Mixamo clip (do not blindly copy old timestamps if the mocap strike occurs at a different fraction of the clip!).
6. **Mandatory Visual Screenshot Gate BEFORE Final Sign-Off (`screen_capture`)**:
   - Play the converted clips on **`Stage2/Boss`** in Roblox Studio and capture **front + side screenshots** (`screen_capture`) for at least:
     - `Boss_AshWyvern_Idle` (front + side)
     - `Boss_Common_Chase_Loop` (side mid-stride & foot-plant)
     - `Boss_Common_Basic_TwoHandSlam` (impact frame)
     - `Boss_Common_Swipe_Left` (impact frame)
   - Visually confirm: **facing forward (`-Z`), head looking forward, bent knees, no twisted/broken limbs, no severe arm-through-torso clipping, feet on the ground**. If any retargeting axis/twist bug appears in the screenshots, fix it before finalizing!

## 6. Acceptance Criteria
### Automated & Visual Gate
- [x] All 11 clips converted from `assets/animations/mixamo_boss/*.fbx` and published with **`HasARD = true`**, zero root XZ drift, and exact Keyframe Markers aligned to actual mocap impact/footstep frames.
- [x] All 11 clips + 2 mirrored legacy slots (`Boss_AshWyvern_Walk`, `Boss_AshWyvern_ClawSwipe_01`) updated in `src/ReplicatedStorage/Animations/Boss.model.json`.
- [x] Studio `screen_capture` visual verification on `Stage2/Boss` confirms correct facing direction, natural Mixamo silhouette, no joint twist/inversion, and grounded feet.
- [x] Skinned boss rig readback on `Stage2/Boss` and `Stage5/Boss` confirms:
  - `HasARD = true` 11/11, `Root XZ Drift = 0`, 120 Hz `min Y >= 0`.
  - Correct handedness (`Left` clips use left arm, `Right` clips use right arm).
  - Seamless `Idle` & `Chase_Loop` (`0.88s`) loops and unbroken `OneTwoSlam` splice.
  - Note which source FBX was selected for `Basic_Jab` and `Basic_RightCross`.
- [x] No stale `LocalMonsterKFS` copies shadow the published cloud clips.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.

### Studio / Visual QA Checklist (Pending User Playtest After Delivery)
- [ ] Fight **Stage 1/2 Boss** in Studio Playtest:
  - Confirm Mixamo `Idle` & `Walk` look natural, weighty, and grounded with zero sliding/twisting.
  - Confirm `Jab`, `RightCross`, `LeftHook`, `OneTwo`, `TwoHandSlam`, `OneTwoSlam`, and `Swipe Left/Right` hit cleanly at the right marker timing with authentic mocap impact.

## 7. Handoff Prompt (Copy & Paste)
> Select model: **`Codex (GPT-6.3 Astra)`**
```text
Read docs/tasks/TASK-221.md and docs/ASSET_SPEC.md (§1–§2) and execute strictly within Scope & Files.
Do NOT modify Boss_Pen_Idle, Boss_Pen_Walk, Boss_Gym_*, Boss_Common_LeapSlam, Boss_Common_HeavySlam, CC clips, Luau scripts, .xlsx tables, or .gitignore.
The user has downloaded real Mixamo mocap .fbx files into `assets/animations/mixamo_boss/` (`Idle.fbx`, `Walk.fbx`, `Brake.fbx`, `Jab Left.fbx`, `Jab Right.fbx`, `Punching_left_jab_under.fbx`, `Punching_right_jab_under.fbx`, `LeftHook.fbx`, `RightHook.fbx`, `OneTwo.fbx`, `TwoHandSlam.fbx`, `Swipe Left.fbx`, `Swipe Right.fbx`).

Convert these real Mixamo FBX animations into the 11 boss combat clips listed in TASK-221 and publish them to Roblox WITH AnimationRigData (`HasARD = true`):
1) Preserve authentic Mixamo mocap curves (do NOT replace with procedural poses). Extract bone curves cleanly (via Blender MCP / Python or Studio FBX import) and map onto R15 KeyframeSequence + AnimationRigData (`HasARD = true`) for `HumanoidRigDescription` bosses (`Stage2/Boss`, `Stage5/Boss`).
2) Verify coordinate conversion (Mixamo +Z / Blender -Y -> Roblox -Z) so there is zero 180° backwards flip, zero left/right mirror swap (Left clips genuinely strike with left arm, Right clips with right arm), and zero twisted shoulders/elbows/wrists/knees.
3) Strip net root XZ drift (`HumanoidRootPart` XZ drift = 0, In Place) while preserving natural in-place weight shifts; calibrate Hips Y offset so 120 Hz sampled minimum bone/mesh Y is strictly >= 0 on both `Stage2/Boss` and `Stage5/Boss` without floating.
4) Retime `Walk.fbx` cleanly into a seamless `0.88s` 2-step `Boss_Common_Chase_Loop` (matching `BossAnimationDataSheet` `CycleSec = 0.88`), make `Boss_AshWyvern_Idle` loop seamlessly, choose the best lower-aiming left/right punch FBX (`Punching_*_jab_under.fbx` vs `Jab *.fbx`) for `Basic_Jab` / `Basic_RightCross`, and seamlessly splice `OneTwo.fbx` + `TwoHandSlam.fbx` (0.12–0.18s blend, zero neutral reset) for `Boss_Common_Basic_OneTwoSlam`.
5) Align all mandatory Keyframe Markers (`Telegraph`, `HitStart`, `HitEnd`, `Footstep`, `SFX`) to the actual mocap strike/footstep frames in each clip.
6) MANDATORY VISUAL CHECK: Capture front + side Studio screenshots (`screen_capture`) of `Stage2/Boss` playing `Idle`, `Chase_Loop`, `TwoHandSlam`, and `Swipe_Left` and visually verify facing direction, head gaze, bent knees, limb orientation, and ground contact BEFORE finalizing. Fix any retargeting artifacts immediately.
7) Ensure no stale `LocalMonsterKFS` copies shadow the cloud clips, update `src/ReplicatedStorage/Animations/Boss.model.json` (all 11 clips + 2 legacy mirrors `Boss_AshWyvern_Walk` and `Boss_AshWyvern_ClawSwipe_01`), and run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
On completion, update Status in docs/tasks/TASK-221.md to DONE and report the 11 published AssetIds, chosen source FBX per clip, readback & visual screenshot check summary, changed files, and verify.ps1 totals concisely.
```
