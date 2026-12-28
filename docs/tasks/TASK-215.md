# TASK-215: Dynamic Lower-Body Footwork & Seamless Combo Flow for Boss Melee Animations

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(per `AGENTS.md`: 3D animation authoring, `AnimationRigData` publishing, and Studio rig verification)*
- **Fallback Escalation**: Coordinate with Antigravity (`Gemini Neon`) if runtime blending or timing code requires adjustments.
- **Status**: DONE
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Upgrade all 8 boss melee attack animations (`Boss_Common_Basic_*` 6 clips + `Boss_Common_Swipe_Left/Right` 2 clips) so the **lower body actively steps front-to-back, bends knees, and pivots hips/feet in sync with the upper-body torso rotation**, and so **multi-hit combos (`OneTwo`, `OneTwoSlam`) and consecutive attacks flow continuously without snapping back to a rigid neutral pose**.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Animations/Boss.model.json` *(update published Roblox `AnimationId`s for the 8 melee clips below + 1 mirrored legacy slot: `Boss_AshWyvern_ClawSwipe_01`)*

### Out of Scope (Do NOT touch)
- Do NOT modify `Boss_Common_Chase_Loop` or `Boss_Common_LeapSlam` *(already well-received in playtest; `Approach` walk playback speed was slowed directly in `DungeonRuntimeAdapter.luau` from `1.60x/1.85x` → `0.85x/1.05x` with `0.14s` combat clip cross-fade)*.
- Do NOT modify `DungeonRuntimeAdapter.luau`, `BossMultiStageRules.luau`, `BossPoseRules.luau`, or `BossPatternDataSheet.xlsx`.
- Do NOT modify unrelated boss CC/cutscene clips (`Knockdown`, `Stun`, `PartBreak`, `HitFlinch`, `Boss_Gym_*`, `Boss_102_*`).
- Do NOT remove `"$ignoreUnknownInstances": true` in `default.project.json` or remap `ServerStorage.Prefabs`.

## 3. Reference
- `SampleMovie/Sample.mp4` *(playtest feedback: upper-body twist and LeapSlam improved significantly, but lower body/legs still stay planted and stiff during punches/swipes, and combo hits feel choppy between strikes)*
- `docs/tasks/TASK-214.md` *(current 10-clip baseline, durations, markers, and `HasARD = true` verification standard)*
- `docs/ASSET_SPEC.md` *(§1 Boss Rig Standard — `HumanoidRigDescription` Skinned Mesh + `HasARD = true` publish rule, §2 Keyframe Markers)*
- `src/ReplicatedStorage/Animations/Boss.model.json` *(target registry)*

## 4. Specification & Motion Direction

### Critical Technical Contract (All 8 Clips)
1. **`AnimationRigData` Required (`HasARD = true`)**: Publish every clip with valid R15 `AnimationRigData` so skinned `HumanoidRigDescription` bosses (`Stage1..Stage15/Boss`) retarget natively in both Studio and Live servers.
2. **Zero Root XZ Drift & Zero Ground Penetration (`Y >= 0`)**: Keep `HumanoidRootPart` XZ translation strictly `0` (all footwork is expressed via hip/pelvis shift + `UpperLeg`/`LowerLeg`/`Foot` stride articulation in-place so server `MoveDist` handles world travel), and verify at 120 Hz on `Stage2/Boss` and `Stage5/Boss` that feet, knees, fists, and head stay cleanly `>= 0`.
3. **No Stale `LocalMonsterKFS` Shadowing**: Ensure no `LocalMonsterKFS` copies shadow the newly published cloud IDs.

### Core Motion Upgrades (Addressing Playtest Feedback)
1. **Dynamic Lower-Body Footwork & Hip Drive (하체 발 앞뒤 이동 + 상체 회전 연동)**:
   - NEVER leave `LeftUpperLeg`/`RightUpperLeg`/`LeftLowerLeg`/`RightLowerLeg`/`LeftFoot`/`RightFoot` planted stiffly side-by-side!
   - On every punch/swipe:
     - **Windup (예비 동작)**: Shift pelvis weight back onto the loaded rear leg (rear knee bent `35°–50°`), front foot light/poised, `LowerTorso` yaw coiling with the shoulders (`±20°–35°`).
     - **Strike (타격 동작)**: **Step/lunge the lead leg clearly forward and plant the rear leg back** (distinct front-to-back athletic stride split, lead knee bent `35°–55°` absorbing forward weight, rear leg extended behind with rear ankle/foot pivoting outward in the direction of the hip twist).
     - **Follow-through (잔심)**: Transfer weight smoothly across the staggered stance so the entire body — feet, knees, hips, torso, shoulders, and fists — moves as one unified heavy athlete/beast.
2. **Continuous Unbroken Combo Flow (연속 공격 자연스러운 연결)**:
   - **Zero Neutral Reset Between Combo Hits**: In `Boss_Common_Basic_OneTwo` and `Boss_Common_Basic_OneTwoSlam`, NEVER snap back to an upright neutral pose between Hit 1 → Hit 2 (or Hit 2 → Hit 3). Use the end of Hit 1's torso rotation and front-foot plant directly as the coil/pivot for Hit 2, and in `OneTwoSlam` swing Hit 2's follow-through momentum directly upward into the two-hand overhead slam windup while stepping feet wide!
   - **Unified Athletic Guard Bookends (`t = 0` and `t = duration`)**: Start and end all 8 melee clips in a **consistent, slightly staggered athletic combat guard** (knees softly bent `15°–20°`, torso leaned slightly forward `10°–14°`, hands up at chest/guard height) rather than a stiff upright stand, so consecutive attacks cross-fade (`0.14s`) seamlessly with zero snap or hitch.

---

### Target Clip Catalog (8 Clips + 1 Legacy Mirror)

| # | Exact Clip Name | Target Duration | Mirror Slot | Lower-Body Footwork & Combo Flow Choreography | Mandatory Keyframe Markers (sec) |
|---|---|---|---|---|---|
| 1 | `Boss_Common_Basic_Jab` | **`0.72s`** | — | Guard stance → load right rear knee (`0.00–0.22s`) → **step left foot forward into a bent-knee lunge** while hips (`LowerTorso`) and shoulders whip left jab forward, right rear leg braced behind (`0.30–0.44s`) → fluid weight pull-back into athletic guard (`0.44–0.72s`). | `Telegraph` (`0.08`), `HitStart` (`0.30`), `HitEnd` (`0.44`) |
| 2 | `Boss_Common_Basic_RightCross` | **`0.92s`** | — | Guard → shift weight back onto bent right leg while coiling hips/torso right (`0.00–0.28s`) → **step left foot forward & pivot right rear hip/foot hard inward** driving explosive right cross with full torso rotation (`0.38–0.54s`) → weight settles smoothly back to staggered guard (`0.54–0.92s`). | `Telegraph` (`0.10`), `HitStart` (`0.38`), `HitEnd` (`0.54`) |
| 3 | `Boss_Common_Basic_LeftHook` | **`1.15s`** | — | Guard → step right foot slightly back/wide loading left hip (`0.00–0.34s`) → **drive off left foot, pivoting left heel/hip and stepping right leg forward/across** as giant sweeping left hook rips across (`0.46–0.64s`) → heavy momentum deceleration into athletic guard (`0.64–1.15s`). | `Telegraph` (`0.12`), `HitStart` (`0.46`), `HitEnd` (`0.64`) |
| 4 | `Boss_Common_Basic_OneTwo` | **`1.55s`** | — | **Unbroken 1-2 kinetic chain**: Step left foot forward with fast torso-twisted left jab (`0.30–0.42s`) → **DO NOT reset to neutral**; immediately pivot off the planted left foot and **drive the right hip/rear foot forward-and-around** straight into a massive right cross (`0.78–0.94s`, deep front-to-back stance) → smooth step-back into guard (`0.94–1.55s`). | `Telegraph` (`0.08`), `HitStart` (`0.30`), `HitEnd` (`0.42`), `HitStart` (`0.78`), `HitEnd` (`0.94`) |
| 5 | `Boss_Common_Basic_TwoHandSlam` | **`1.85s`** | — | Guard → step one foot back to brace while arching torso and raising both fists high overhead (`0.00–0.55s`) → **step forward forcefully into a wide, deeply bent-knee slam squat (`65°–80°` knees)** slamming both fists cleanly onto `Y >= 0` (`0.72–0.92s` impact hold) → push smoothly up into athletic guard (`0.92–1.85s`). | `Telegraph` (`0.15`), `HitStart` (`0.72`), `HitEnd` (`0.92`), `SFX` (`0.72`) |
| 6 | `Boss_Common_Basic_OneTwoSlam` | **`2.75s`** | — | **Unbroken 3-hit brawling chain (zero neutral resets)**: ① Step left foot forward on left jab (`0.28–0.40s`) → ② immediately pivot hips/feet directly into sweeping right cross/hook (`0.72–0.86s`) → ③ ride Hit 2's follow-through momentum directly upward, **stepping feet wide & bracing** as both arms swing high overhead (`0.95–1.38s`) → ④ lunge forward into a **deep knee-bent two-hand ground slam** (`1.55–1.75s`, fists cleanly `Y >= 0`) → ⑤ heavy pull-up into guard (`1.75–2.75s`). | `Telegraph` (`0.08`), `HitStart` (`0.28`), `HitEnd` (`0.40`), `HitStart` (`0.72`), `HitEnd` (`0.86`), `Telegraph` (`0.95`), `HitStart` (`1.55`), `HitEnd` (`1.75`), `SFX` (`1.55`) |
| 7 | `Boss_Common_Swipe_Left` | **`2.55s`** | `Boss_AshWyvern_ClawSwipe_01` (mirror ID) | Giant cone claw swipe with full footwork: load deeply onto back-left leg (`0.00–1.05s`, crouched & coiled) → **step right foot far forward/wide and pivot back-left hip/foot** while whipping torso 130° across with huge left claw arc (`1.15–1.35s`) → heavy staggered follow-through back to guard (`1.35–2.55s`). | `Telegraph` (`0.15`), `HitStart` (`1.15`), `HitEnd` (`1.35`), `SFX` (`1.15`) |
| 8 | `Boss_Common_Swipe_Right` | **`2.55s`** | — | Mirrored giant cone claw swipe with full footwork: load deeply onto back-right leg (`0.00–1.05s`) → **step left foot far forward/wide and pivot back-right hip/foot** while whipping torso 130° across with huge right claw arc (`1.15–1.35s`) → heavy staggered follow-through back to guard (`1.35–2.55s`). | `Telegraph` (`0.15`), `HitStart` (`1.15`), `HitEnd` (`1.35`), `SFX` (`1.15`) |

## 5. Acceptance Criteria
### Automated Gate
- [x] All 8 clips published with **`HasARD = true`**, zero root XZ drift, exact durations, and all 35 mandatory Keyframe Markers verified via Studio readback.
- [x] All 8 clips + 1 mirrored legacy slot (`Boss_AshWyvern_ClawSwipe_01`) updated in `src/ReplicatedStorage/Animations/Boss.model.json`.
- [x] Skinned boss rig readback on `Stage2/Boss` and `Stage5/Boss` confirms:
  - Measurable front-to-back foot/knee stride separation and `LowerTorso` hip rotation during strikes (no rigid static legs).
  - Continuous momentum across `OneTwo` and `OneTwoSlam` (no neutral-pose reset between hits).
  - 120 Hz minimum vertex/bone height strictly `>= 0` (zero floor penetration).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.

### Studio / Visual QA Checklist (Pending User Playtest After Delivery)
- [ ] Fight **B2F Crimson Striker Fox (`Stage2/Boss`)** in Studio Playtest:
  - Confirm legs visibly step front-to-back and pivot naturally with every punch/swipe.
  - Confirm `OneTwo` and `OneTwoSlam` (and consecutive attacks) chain smoothly without stiff hiccups.
  - Confirm `Approach` walk feels heavy and rhythmic at the newly lowered `0.85x` (`1.05x` enraged) playback speed.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Codex (GPT-6.3 Astra)`**
```text
Read docs/tasks/TASK-215.md and docs/ASSET_SPEC.md (§1–§2) and execute strictly within Scope & Files.
Do NOT modify Boss_Common_Chase_Loop, Boss_Common_LeapSlam, DungeonRuntimeAdapter.luau, or BossPatternDataSheet.xlsx (Approach walk speed was already slowed to 0.85x/1.05x and combat clip cross-fade set to 0.14s in code).
Re-author and republish the 8 melee boss animations listed in TASK-215 (6 Boss_Common_Basic_* + 2 Boss_Common_Swipe_*) WITH AnimationRigData (HasARD = true), zero root XZ drift, zero ground penetration below Y = 0, and exact Keyframe Markers:
- Active lower-body footwork on all 8 clips: clearly step/lunge lead foot forward and brace/pivot rear foot & knee in sync with LowerTorso hip rotation and upper-body twist (eliminate stiff planted legs).
- Seamless combo flow: in Boss_Common_Basic_OneTwo and Boss_Common_Basic_OneTwoSlam, chain directly from Hit 1 follow-through into Hit 2 (and Hit 3 overhead windup -> knee-bent slam) with ZERO neutral-pose reset between hits; also start/end all 8 clips in a consistent slightly staggered athletic guard pose so consecutive attacks blend smoothly.
Ensure no stale LocalMonsterKFS copies shadow the newly published cloud clips. Update src/ReplicatedStorage/Animations/Boss.model.json (including mirrored Boss_AshWyvern_ClawSwipe_01), verify HasARD = true + lower-body stride separation + 120 Hz ground clearance (Y >= 0) on Stage2/Boss and Stage5/Boss, and run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
On completion, update Status in docs/tasks/TASK-215.md to DONE and report the 8 published AssetIds, HasARD/marker/stride/rig readback summary, changed files, and verify.ps1 totals concisely.
```
