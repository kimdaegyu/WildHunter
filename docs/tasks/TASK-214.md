# TASK-214: High-Impact Boss Basic Attacks, Knee-Bent LeapSlam & Giant-Stomp Walk Overhaul

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(per `AGENTS.md`: 3D animation authoring, `AnimationRigData` publishing, and Studio rig verification)*
- **Fallback Escalation**: Coordinate with Antigravity (`Gemini Neon`) if runtime timing or grounding code requires adjustments.
- **Status**: DONE
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Re-author and republish (with `AnimationRigData`, `HasARD = true`) the boss basic attack clips (`Boss_Common_Basic_*`, `Boss_Common_Swipe_*`), jump slam (`Boss_Common_LeapSlam`), and walk/chase loop (`Boss_Common_Chase_Loop`) to replace stiff, small-amplitude motions with exaggerated, high-impact silhouettes: full upper-body torso rotation on melee attacks, deep knee-bent crushing ground impact on leap slam, and a forward-hunched giant "thump-thump" stomping walk.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Animations/Boss.model.json` *(update published Roblox `AnimationId`s for the 10 clips below + 2 mirrored legacy parent slots: `Boss_AshWyvern_Walk` and `Boss_AshWyvern_ClawSwipe_01`)*
- `src/ReplicatedStorage/Shared/Table/BossAnimationDataSheet.xlsx` + synced `.txt` *(only if `Common_Chase_Loop` `CycleSec` changes from `0.64` to match the heavier giant-stomp loop duration, e.g. `0.84–0.92s`; run `scripts/sync-content.ps1 -TablesOnly`)*

### Out of Scope (Do NOT touch)
- Do NOT modify pure server/client combat rules (`BossMultiStageRules.luau`, `BossPoseRules.luau`, `BossCombatFSM.luau`, `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `AnimationDriver.luau`).
- Do NOT modify `BossPatternDataSheet.xlsx` timing windows — author clips to match the exact server timings listed in Section 4.
- Do NOT modify unrelated boss CC/cutscene clips (`Knockdown`, `Stun`, `PartBreak`, `HitFlinch`, `Boss_Gym_*`, `Boss_102_*`).
- Do NOT remove `"$ignoreUnknownInstances": true` in `default.project.json` or remap `ServerStorage.Prefabs`.

## 3. Reference
- `docs/ASSET_SPEC.md` *(§1 Boss Rig Standard — `HumanoidRigDescription` Skinned Mesh + `HasARD = true` publish rule, §2 Keyframe Markers)*
- `docs/tasks/TASK-210.md` & `docs/tasks/TASK-211.md` *(exact 6-variant `BasicAttack` timing windows and clip routing)*
- `src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau` *(`BASIC_ATTACK_TIMINGS` lines 870–935; `buildP066LeapSlam` lines 1375–1435: `lockAt = 0.55s`, `hitStart = 1.25s`, `hitEnd = 1.50s`, `recoveryEnd = 2.75s`, `leapPeakHeight = 14`)*
- `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau` *(`resolveBossCombatClip` lines 504–586)*
- `src/ReplicatedStorage/Animations/Boss.model.json` *(target registry)*

## 4. Specification & Motion Direction

### Critical Technical Contract (All 10 Clips)
1. **`AnimationRigData` Required (`HasARD = true`)**: Publish every clip with valid R15 `AnimationRigData` so skinned `HumanoidRigDescription` bosses (`Stage1..Stage15/Boss`) retarget natively in both Studio and Live servers.
2. **No Stale `LocalMonsterKFS` Shadowing**: Ensure any copies in Studio `ReplicatedStorage.LocalMonsterKFS` are updated or cleared so older animations do not override the newly published cloud IDs during Studio playtests.
3. **Zero Root XZ Drift**: Keep `HumanoidRootPart` XZ translation strictly `0` (server drives `MoveDist`, `Approach` velocity, and `LeapSlam` XZ/Y arc).
4. **Zero Ground Penetration (`Y >= 0`)**: On flat ground `Y = 0`, verify at 120 Hz on actual skinned boss rigs (especially `Stage2/Boss` *Sunken Jaw Crocodile* and `Stage5/Boss`) that fists, knees, feet, and head stay cleanly at/above `Y = 0` without burying underground — even during deep knee-bent slams and forward-hunched stomps.
5. **Anti-Stiff / Anti-Small-Motion Mandate (Top-Down Isometric Readability)**:
   - Because gameplay is viewed from an elevated 3/4 isometric camera, small arm-only twitches look weak ("깨작깨작").
   - Every action MUST drive from the **hips, spine/torso rotation, shoulder twist, and knee compression**, using sharp anticipation → explosive 3–5 frame snap → 2–5 frame impact hold → weighty follow-through.

---

### Group A — Boss Basic Attacks & Melee Swipes (Big Upper-Body Rotation & Wide Sweeps)
**Direction**: Rotate `LowerTorso` + `UpperTorso` aggressively on windup (`-40° to -65°` yaw coil + shoulder pull-back + slight knee dip), then whip the entire torso and striking arm through a massive arc (`+45° to +75°` yaw follow-through, `~90°–130°` total torso twist) with opposite-arm counter-swing so every blow looks heavy and brutal.

| # | Exact Clip Name | Target Duration | Mirror Slot in `Boss.model.json` | Motion Choreography (Big Torso Twist & Wide Arc) | Mandatory Keyframe Markers (sec) |
|---|---|---|---|---|---|
| 1 | `Boss_Common_Basic_Jab` | **`0.72s`** | — | Explosive shoulder-driven left jab: sharp torso coil right (`-35°`, `0.00–0.22s`) → full torso whip left (`+40°`) thrusting left fist far forward with right elbow pulled far back (`0.30–0.44s` impact hold) → snappy guard recoil (`0.44–0.72s`). | `Telegraph` (`0.08`), `HitStart` (`0.30`), `HitEnd` (`0.44`) |
| 2 | `Boss_Common_Basic_RightCross` | **`0.92s`** | — | Heavy full-body right haymaker/cross: deep torso coil right (`-55°`, `0.00–0.28s`) with knee bend → violent hip+torso rotation left (`+55°`) launching a wide, long-reach right punch (`0.38–0.54s` 3-frame hold) → weighty follow-through recovery (`0.54–0.92s`). | `Telegraph` (`0.10`), `HitStart` (`0.38`), `HitEnd` (`0.54`) |
| 3 | `Boss_Common_Basic_LeftHook` | **`1.15s`** | — | Massive sweeping left hook: huge windup pulling left arm wide back and coiling torso (`-60°`, `0.00–0.34s`) → giant horizontal torso-driven sweep (`+65°` full follow-through across body, `0.46–0.64s`) with leaning weight shift → balanced recoil (`0.64–1.15s`). | `Telegraph` (`0.12`), `HitStart` (`0.46`), `HitEnd` (`0.64`) |
| 4 | `Boss_Common_Basic_OneTwo` | **`1.55s`** | — | Full-torque 1-2 brawling combo: torso-whipped left jab (`0.30–0.42s`, `+40°` twist) immediately coiling right (`-55°`) and exploding into a huge right cross (`0.78–0.94s`, `+60°` opposite twist) with clear impact hold → heavy recovery (`0.94–1.55s`). | `Telegraph` (`0.08`), `HitStart` (`0.30`), `HitEnd` (`0.42`), `HitStart` (`0.78`), `HitEnd` (`0.94`) |
| 5 | `Boss_Common_Basic_TwoHandSlam` | **`1.85s`** | — | Crushing overhead double-fist smash: torso arches back with both arms raised maximally high (`0.00–0.55s`) → explosive downward full-body crunch, bending knees deeply (`~60°–75°`) and slamming both fists onto `Y >= 0` (`0.72–0.92s` heavy impact hold) → slow, weighty pull-up (`0.92–1.85s`). | `Telegraph` (`0.15`), `HitStart` (`0.72`), `HitEnd` (`0.92`), `SFX` (`0.72`) |
| 6 | `Boss_Common_Basic_OneTwoSlam` | **`2.75s`** | — | 3-hit powerhouse finisher: big torso-twisted left jab (`0.28–0.40s`) → sweeping torso-twisted right hook (`0.72–0.86s`) → dramatic back-arched overhead two-hand windup (`0.95–1.38s`) → earth-shattering knee-bent two-hand ground slam (`1.55–1.75s`, fists cleanly `Y >= 0`, knees deeply bent) → heavy breathing/pull-up punish window (`1.75–2.75s`). | `Telegraph` (`0.08`), `HitStart` (`0.28`), `HitEnd` (`0.40`), `HitStart` (`0.72`), `HitEnd` (`0.86`), `Telegraph` (`0.95`), `HitStart` (`1.55`), `HitEnd` (`1.75`), `SFX` (`1.55`) |
| 7 | `Boss_Common_Swipe_Left` | **`2.55s`** *(matches `P065`)* | `Boss_AshWyvern_ClawSwipe_01` (mirror ID) | Giant wide-arc cone claw swipe (Left→Right): long dramatic windup (`0.00–1.05s`) coiling torso deeply (`-65°`) with left arm drawn far back & low crouch → explosive full-torso 130° whip (`+65°`) sweeping giant claw arc across front (`1.15–1.35s`) → weighty follow-through deceleration (`1.35–2.55s`). | `Telegraph` (`0.15`), `HitStart` (`1.15`), `HitEnd` (`1.35`), `SFX` (`1.15`) |
| 8 | `Boss_Common_Swipe_Right` | **`2.55s`** *(matches `P065`)* | — | Mirrored giant wide-arc cone claw swipe (Right→Left): deep right torso coil (`+65°`, `0.00–1.05s`) → explosive full-torso 130° whip (`-65°`) sweeping right arm wide across front (`1.15–1.35s`) → weighty follow-through (`1.35–2.55s`). | `Telegraph` (`0.15`), `HitStart` (`1.15`), `HitEnd` (`1.35`), `SFX` (`1.15`) |

---

### Group B — Jump Slam (`Boss_Common_LeapSlam`, Pattern `P066_LeapSlam`)
**Direction**: Server drives the 14-stud vertical jump arc between `0.55s` and `1.25s`, with AoE impact at `1.25s–1.50s` and recovery ending at `2.75s`. The animation must amplify weight and impact massively — especially **deep knee bending and big full-body compression on the slam** ("찍을때 무릎을 굽히며 모션을 크게하면 강하게 찍도록").

| # | Exact Clip Name | Target Duration | Motion Choreography | Mandatory Keyframe Markers (sec) |
|---|---|---|---|---|
| 9 | `Boss_Common_LeapSlam` | **`2.75s`** | ① **Deep Coiled Crouch (`0.00–0.55s`)**: Drop hips low with knees deeply bent (`65°–80°`), torso pitched forward, arms swept back to telegraph launch.<br>② **Massive Airborne Windup (`0.55–1.12s`)**: Explode upward with torso arched back, **both arms raised maximally overhead** (fists/claws towering above head), legs tucked/splayed dynamically in mid-air.<br>③ **Crushing Knee-Bent Slam (`1.15–1.50s`)**: Whip torso violently downward while **deeply bending both knees (`75°–95°` deep hero/gorilla slam squat)**, dropping hips low and slamming both fists hard onto the ground (`Y >= 0`, zero floor burial) with a **heavy impact hold (`1.25–1.50s`)**.<br>④ **Weighty Recovery (`1.50–2.75s`)**: Push slowly back up from the deep squat to standing combat posture. | `Telegraph` (`0.10`), `MoveStart` (`0.55`), `MoveEnd` (`1.25`), `HitStart` (`1.25`), `HitEnd` (`1.50`), `SFX` (`1.25`) |

---

### Group C — Giant Stomping Walk (`Boss_Common_Chase_Loop`)
**Direction**: Replace the upright, tiny-step shuffling walk with a looming, heavy **forward-hunched giant stomp** ("상체를 앞으로 숙이고 거인이 작은 생명체를 '쿵쿵' 밟는 듯한 모션이 큰 동작으로").

| # | Exact Clip Name | Target Duration | Mirror Slot in `Boss.model.json` | Motion Choreography (Forward Hunch + '쿵쿵' Giant Stomp) | Mandatory Keyframe Markers (sec) |
|---|---|---|---|---|---|
| 10 | `Boss_Common_Chase_Loop` | **`0.84s–0.92s`** *(seamless 2-stomp loop; update `BossAnimationDataSheet.xlsx` row 5 `CycleSec` to match)* | `Boss_AshWyvern_Walk` (mirror ID) | - **Aggressive Forward Lean**: Pitch `LowerTorso` + `UpperTorso` forward **`22°–32°`** throughout the loop, head angled forward/down glaring at the tiny player.<br>- **High-Knee '쿵쿵' Stomp**: Lift each knee high (`55°–70°` hip flexion, foot lifted clearly high off the floor) and drive the foot straight down with sharp stomp deceleration.<br>- **Big Heavy Weight Shift**: Pronounced torso roll/sway (`±10°–14°`) toward the planted foot, strong vertical `LowerTorso` drop-compression on each stomp contact, wide shoulder counter-twist (`±25°–35°`), and big heavy arms swinging wide and low like a charging titan/gorilla.<br>- Exact loop match (`t = 0` == `t = duration`), zero root XZ drift, zero ground penetration below `Y = 0`. | `Footstep` (`0.00` or L stomp contact), `Footstep` (`duration * 0.5` or R stomp contact) |

## 5. Acceptance Criteria
### Automated Gate
- [x] All 10 clips are published with **`HasARD = true`** (`KeyframeSequence:FindFirstChildOfClass("AnimationRigData") ~= nil`), zero root XZ drift, exact durations, and all mandatory Keyframe Markers verified via Studio readback.
- [x] All 10 clips + 2 mirrored legacy slots (`Boss_AshWyvern_Walk`, `Boss_AshWyvern_ClawSwipe_01`) are updated in `src/ReplicatedStorage/Animations/Boss.model.json`.
- [x] If `Boss_Common_Chase_Loop` loop duration changed from `0.64s`, `BossAnimationDataSheet.xlsx` row 5 `CycleSec` is updated and synced via `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
- [x] Skinned boss rig playback readback verified on actual `HumanoidRigDescription` boss rigs (`Stage2/Boss` and `Stage5/Boss`): confirm bones visibly animate with large torso rotation (Basic/Swipe), deep knee bend + low slam crouch (`LeapSlam`), and forward hunch + high-knee stomp (`Chase_Loop`), with zero limb/head/fist burial below `Y = 0` at 120 Hz.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.

### Studio / Visual QA Checklist (Pending User Playtest After Delivery)
- [ ] Fight **Stage 2 Boss (`Sunken Jaw Crocodile`)** in Studio Playtest:
  - Confirm **Basic Attacks & Swipes** visibly twist the upper body and swing arms in large, high-impact arcs.
  - Confirm **LeapSlam (`P066_LeapSlam`)** raises arms high in mid-air and bends knees deeply into a heavy, impactful ground slam without burying fists/head underground.
  - Confirm **Walk (`Approach`)** leans the upper body forward with big, heavy "thump-thump" giant stomps instead of tiny upright steps.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Codex (GPT-6.3 Astra)`**
```text
Read docs/tasks/TASK-214.md and docs/ASSET_SPEC.md (§1–§2) and execute strictly within Scope & Files.
Do NOT modify server/client gameplay code or BossPatternDataSheet.xlsx.
Re-author and republish all 10 boss animations listed in TASK-214 (6 Boss_Common_Basic_*, 2 Boss_Common_Swipe_*, Boss_Common_LeapSlam, and Boss_Common_Chase_Loop) WITH AnimationRigData (HasARD = true), zero root XZ drift, zero ground penetration below Y = 0, and exact Keyframe Markers:
- Basic Attacks & Swipes: dramatic full upper-body torso rotation (90°–130° total twist) and huge wide arm swings with sharp snap + impact hold.
- Boss_Common_LeapSlam (2.75s): deep takeoff crouch (0.00–0.55s) -> huge overhead airborne windup (0.55–1.12s) -> crushing deep knee-bent ground slam with heavy impact hold (1.25–1.50s, fists cleanly Y >= 0) -> weighty recovery.
- Boss_Common_Chase_Loop (0.84–0.92s seamless loop): aggressive forward torso hunch (22°–32°), high-knee heavy "thump-thump" giant stomps with pronounced weight shift, torso sway, and wide arm swings, plus Footstep markers on both stomps.
Ensure no stale LocalMonsterKFS copies shadow the newly published cloud clips. Update src/ReplicatedStorage/Animations/Boss.model.json (including mirrored Boss_AshWyvern_Walk and Boss_AshWyvern_ClawSwipe_01), update BossAnimationDataSheet.xlsx row 5 CycleSec + run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` if Chase_Loop duration changed, verify HasARD = true + 120 Hz ground clearance + bone motion on Stage2/Boss and Stage5/Boss, and run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
On completion, update Status in docs/tasks/TASK-214.md to DONE and report the 10 published AssetIds, HasARD/marker/rig readback summary, changed files, and verify.ps1 totals concisely.
```
