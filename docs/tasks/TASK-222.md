# TASK-222: Low-Crouch Head-Height Under-Jabs & Mutant Flexing Skill Cast Animation

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(per `AGENTS.md`: 3D animation authoring, Blender MCP / Studio MCP FBX conversion, `AnimationRigData` publishing, and Studio visual rig verification)*
- **Fallback Escalation**: Coordinate with Antigravity (`Gemini Neon`) if runtime marker timing or playback speed needs follow-up tuning.
- **Status**: DONE
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Re-verify and republish **`Boss_Common_Basic_Jab`** and **`Boss_Common_Basic_RightCross`** strictly from the user's low-crouch player-head-height Mixamo clips (`Punching_left_jab_under.fbx` and `Punching_right_jab_under.fbx`) preserving their genuine lowered body crouch and downward punch height, and author/publish **`Boss_Common_SkillCast`** (plus legacy/cast mirror slots) from **`Mutant Flexing Muscles.fbx`** so bosses flex menacingly when casting AoE/Combo skills instead of doing an awkward spin.

## 2. Scope & Files
### Source Assets (Read-Only Input)
- `assets/animations/mixamo_boss/Punching_left_jab_under.fbx` → `Boss_Common_Basic_Jab`
- `assets/animations/mixamo_boss/Punching_right_jab_under.fbx` → `Boss_Common_Basic_RightCross`
- `assets/animations/mixamo_boss/Mutant Flexing Muscles.fbx` → `Boss_Common_SkillCast` *(and synced into `Boss_AshWyvern_TailSweep_01`, `Boss_AshWyvern_AshRoarSlam_01`, `Boss_Common_HeavySlam`, `Boss_102_P015_BurstCast`)*

### Create / Modify
- `src/ReplicatedStorage/Animations/Boss.model.json` *(update published Roblox `AnimationId`s ONLY for the target clips listed in §4)*

### Out of Scope (Do NOT touch)
- Do NOT modify `Boss_AshWyvern_Idle`, `Boss_Common_Chase_Loop`, `Boss_AshWyvern_Walk`, `Boss_Common_Brake`, `Boss_Common_Basic_LeftHook`, `Boss_Common_Basic_OneTwo`, `Boss_Common_Basic_TwoHandSlam`, `Boss_Common_Basic_OneTwoSlam`, `Boss_Common_Swipe_Left`, `Boss_Common_Swipe_Right`, `Boss_AshWyvern_ClawSwipe_01`, `Boss_Common_LeapSlam`, `Boss_102_P002_*`, `Boss_Pen_*`, `Boss_Gym_*`, or CC clips (`Knockdown`, `Stun`, `PartBreak`, `HitFlinch`).
- Do NOT modify any Luau scripts, `.xlsx` data sheets, or `.gitignore` *(code routing for `Boss_Common_SkillCast` and animation-driven `BasicAttack` hit windows were already wired by Antigravity)*.
- Do NOT remove `"$ignoreUnknownInstances": true` in `default.project.json` or remap `ServerStorage.Prefabs`.

## 3. Reference
- `docs/ASSET_SPEC.md` *(§1 Boss Rig Standard — `HumanoidRigDescription` + `HasARD = true`, §2 Keyframe Markers)*
- `docs/tasks/TASK-221.md` *(Mixamo FBX-to-R15 conversion pipeline)*
- `src/ReplicatedStorage/Animations/Boss.model.json` *(target registry — already contains `Boss_Common_SkillCast`)*

## 4. Target Clip Catalog (3 New Published Clips + 4 Synced Cast Mirror Slots)

| # | Target Clip Name | Source FBX (`assets/animations/mixamo_boss/`) | Synced Mirror Slots in `Boss.model.json` | Direction & Mandatory Keyframe Markers |
|---|---|---|---|---|
| 1 | `Boss_Common_Basic_Jab` | **`Punching_left_jab_under.fbx`** | — | **Preserve the full lowered crouch & downward punch aimed at player head height** (`Hand Y ≈ 3.8–5.6 studs` on `Stage2/Boss` / `4.2–6.2 studs` on `Stage5/Boss` at `HitStart..HitEnd`) — do NOT lift `Hips` or torso back up into an upright standing jab! Verify true **left-arm** punch. Markers: `Telegraph`, `HitStart`, `HitEnd` aligned to exact punch extension window. |
| 2 | `Boss_Common_Basic_RightCross` | **`Punching_right_jab_under.fbx`** | — | **Preserve the full lowered crouch & downward punch aimed at player head height** (`Hand Y ≈ 3.8–5.6 studs` on `Stage2/Boss` / `4.2–6.2 studs` on `Stage5/Boss` at `HitStart..HitEnd`) — true **right-arm** punch mirrored from `Punching_left_jab_under`. Markers: `Telegraph`, `HitStart`, `HitEnd` aligned to exact punch extension window. |
| 3 | `Boss_Common_SkillCast` | **`Mutant Flexing Muscles.fbx`** | `Boss_AshWyvern_TailSweep_01`, `Boss_AshWyvern_AshRoarSlam_01`, `Boss_Common_HeavySlam`, `Boss_102_P015_BurstCast` | Heavy menacing muscle-flexing cast animation for boss AoE/Combo skill telegraphs. Keep facing straight forward (`-Z`), grounded feet (`120 Hz min Y >= 0`), zero root XZ drift, natural head gaze forward. Markers: `Telegraph` (early flex windup), `SFX` (peak flex roar/burst), `HitStart` (peak flex release), `HitEnd` (post-peak release). |

## 5. Critical Conversion & Verification Rules
1. **True Low-Crouch Under-Jab Fidelity (`Punching_*_jab_under.fbx`)**:
   - The user explicitly noticed that `Punching_left_jab_under.fbx` and `Punching_right_jab_under.fbx` are specifically the **crouched-down, downward-aimed punches targeting player head height**.
   - Inspect the raw FBX `Hips` drop and torso/arm downward trajectory in Blender first so that our `Hips` Y ground-calibration does **NOT** accidentally raise the crouch back up to standing height!
   - Confirm via `Stage2/Boss` and `Stage5/Boss` readback that during `HitStart..HitEnd`, the striking hand visibly drops to player head height (`Hand Y ≈ 3.8–5.6` Stage2 / `4.2–6.2` Stage5) while 120 Hz minimum mesh/bone Y remains strictly **`>= 0`**.
2. **Exact `HitStart` / `HitEnd` Marker Coverage (Animation-Driven Server Hits)**:
   - Because the server now opens melee damage windows strictly on **`HitStart` → `HitEnd`** markers, place `HitStart` right as the fist accelerates toward the target and `HitEnd` right after full extension (at least `0.16s–0.25s` active window so fast hits never slip between ticks).
   - Also inspect and report the **actual published clip durations and exact `HitStart`/`HitEnd` marker timestamps** of all 6 `Boss_Common_Basic_*` clips (`Jab`, `RightCross`, `LeftHook`, `OneTwo`, `TwoHandSlam`, `OneTwoSlam`) from Studio readback so we have an exact timing reference table.
3. **Skill Cast (`Mutant Flexing Muscles.fbx`)**:
   - Convert with `HasARD = true`, zero root XZ drift, zero ground penetration at 120 Hz (`min Y >= 0`), facing forward (`-Z`), and sync its published AssetId into `Boss_Common_SkillCast` + the 4 cast mirror slots (`Boss_AshWyvern_TailSweep_01`, `Boss_AshWyvern_AshRoarSlam_01`, `Boss_Common_HeavySlam`, `Boss_102_P015_BurstCast`).
4. **Mandatory Studio Visual Screenshot Check (`screen_capture`)**:
   - Capture front + side screenshots of `Stage2/Boss` at impact/peak for:
     - `Boss_Common_Basic_Jab` (confirm crouched posture & low player-head-height left punch)
     - `Boss_Common_Basic_RightCross` (confirm crouched posture & low player-head-height right punch)
     - `Boss_Common_SkillCast` (confirm forward-facing `Mutant Flexing Muscles` flex silhouette, grounded feet, zero limb twist)

## 6. Acceptance Criteria
### Automated & Visual Gate
- [x] All 3 clips (`Boss_Common_Basic_Jab`, `Boss_Common_Basic_RightCross`, `Boss_Common_SkillCast`) published with **`HasARD = true`**, zero root XZ drift, 120 Hz `min Y >= 0`, and exact Keyframe Markers verified via Studio readback.
- [x] `src/ReplicatedStorage/Animations/Boss.model.json` updated for `Boss_Common_Basic_Jab`, `Boss_Common_Basic_RightCross`, `Boss_Common_SkillCast`, and the 4 synced cast slots (`Boss_AshWyvern_TailSweep_01`, `Boss_AshWyvern_AshRoarSlam_01`, `Boss_Common_HeavySlam`, `Boss_102_P015_BurstCast`).
- [x] `Stage2/Boss` and `Stage5/Boss` readback confirms low crouch & striking `Hand Y` in player-head range (`3.8–5.6` / `4.2–6.2`) for both Under-Jabs, plus Studio `screen_capture` front+side visual verification for all 3 clips.
- [x] Report exact published duration + `HitStart`/`HitEnd` marker timestamps for all 6 `Boss_Common_Basic_*` clips.
- [x] No stale `LocalMonsterKFS` copies shadow the published cloud clips.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.

### Studio / Visual QA Checklist (Pending User Playtest After Delivery)
- [ ] Fight **Stage 1 Boss (`Frenzied Iron Rabbit`)** in Studio Playtest:
  - Confirm `Jab` and `RightCross` visibly crouch lower and punch directly at player head height.
  - Confirm AoE/Combo skill casts (`P001_RingDonut`, `P001_Cross`, etc.) play `Mutant Flexing Muscles` instead of the old awkward spin.
  - Confirm every punch/combo strike deals damage cleanly at the animation hit moment.

## 7. Handoff Prompt (Copy & Paste)
> Select model: **`Codex (GPT-6.3 Astra)`**
```text
Read docs/tasks/TASK-222.md and docs/ASSET_SPEC.md (§1–§2) and execute strictly within Scope & Files.
Do NOT modify any Luau scripts, .xlsx tables, .gitignore, or out-of-scope animations (Idle, Walk/Chase, Brake, LeftHook, OneTwo, TwoHandSlam, OneTwoSlam, Swipe_Left/Right, LeapSlam, CC clips, Gym/Pen clips).

Convert and publish 3 Mixamo FBX clips from `assets/animations/mixamo_boss/` WITH AnimationRigData (`HasARD = true`), zero root XZ drift, zero 120 Hz ground penetration (`min Y >= 0`), and exact Keyframe Markers:
1) `Boss_Common_Basic_Jab` <- `Punching_left_jab_under.fbx`
2) `Boss_Common_Basic_RightCross` <- `Punching_right_jab_under.fbx`
   - CRITICAL: Preserve the authentic lowered crouch and downward player-head-height punch trajectory from these two `*_jab_under.fbx` files (do NOT let Hips Y calibration lift the boss back up into a high standing punch!).
   - Verify true left-arm (`Jab`) vs right-arm (`RightCross`) strike, striking Hand Y around `3.8–5.6 studs` (Stage2/Boss) / `4.2–6.2 studs` (Stage5/Boss) during `HitStart..HitEnd`, and a clean `0.16s–0.25s` `HitStart` -> `HitEnd` marker window aligned to the exact punch extension.
3) `Boss_Common_SkillCast` <- `Mutant Flexing Muscles.fbx`
   - Facing forward (`-Z`), grounded feet (`min Y >= 0`), menacing muscle-flexing silhouette for boss AoE/Combo skill casting, with `Telegraph`, `SFX`, `HitStart`, `HitEnd` markers.
   - Sync the published AssetId into `Boss_Common_SkillCast` AND the 4 cast slots in `src/ReplicatedStorage/Animations/Boss.model.json`: `Boss_AshWyvern_TailSweep_01`, `Boss_AshWyvern_AshRoarSlam_01`, `Boss_Common_HeavySlam`, and `Boss_102_P015_BurstCast`.

4) MANDATORY VISUAL CHECK: Capture front + side Studio screenshots (`screen_capture`) on `Stage2/Boss` for `Boss_Common_Basic_Jab` (impact), `Boss_Common_Basic_RightCross` (impact), and `Boss_Common_SkillCast` (peak flex) to verify low crouch, player-head punch height, forward facing, and zero limb twist before finalizing.
5) Also read back and report the exact published clip durations and `HitStart`/`HitEnd` marker timestamps of all 6 `Boss_Common_Basic_*` clips (`Jab`, `RightCross`, `LeftHook`, `OneTwo`, `TwoHandSlam`, `OneTwoSlam`).
6) Ensure no stale `LocalMonsterKFS` copies shadow these clips, update `src/ReplicatedStorage/Animations/Boss.model.json`, and run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
On completion, update Status in docs/tasks/TASK-222.md to DONE and concisely report the 3 published AssetIds, synced slots, Stage2/Stage5 readback + screenshot summary, the 6 `Basic_*` duration/marker table, changed files, and verify.ps1 totals.
```
