# TASK-220: Boss Combat Animation Polish — Forward Head Gaze, Athletic Knee Bend & Heavy Stomping Chase

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(per `AGENTS.md`: 3D animation authoring, `AnimationRigData` publishing, and Studio rig verification)*
- **Fallback Escalation**: Coordinate with Antigravity (`Gemini Neon`) if runtime blending or move-speed sync requires code adjustments.
- **Status**: DONE
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Fix four visual issues observed in the `TASK-219` Studio playtest video while keeping `TASK-219`'s wide stance, flared elbows, and full-body rotation: **lift the boss's head to look forward at the player** (stop staring at the floor), **bend the knees athletically** instead of hinging stiff-legged at the waist, rebuild **`Boss_Common_Chase_Loop`** into a **big, heavy, ground-stomping ('쿵쿵') stride** with a slightly more upright torso so it no longer slides/shuffles, and **exaggerate overall motion amplitude** across all 11 clips.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Animations/Boss.model.json` *(update published Roblox `AnimationId`s for the 11 clips below + 2 mirrored legacy slots: `Boss_AshWyvern_Walk` and `Boss_AshWyvern_ClawSwipe_01`)*

### Out of Scope (Do NOT touch)
- Do NOT modify `Boss_Pen_Idle`, `Boss_Pen_Walk`, `Boss_Gym_*`, `Boss_Common_LeapSlam`, `Boss_Common_HeavySlam`, or CC clips (`Knockdown`, `Stun`, `PartBreak`, `HitFlinch`, `Boss_102_*`).
- Do NOT modify any Luau gameplay/adapter scripts (`DungeonRuntimeAdapter.luau`, `BossPoseRules.luau`, `BossMultiStageRules.luau`) or `.xlsx` data sheets.
- Do NOT remove `"$ignoreUnknownInstances": true` in `default.project.json` or remap `ServerStorage.Prefabs`.

## 3. Reference
- `docs/ASSET_SPEC.md` *(§1 Boss Rig Standard — `HumanoidRigDescription` + `HasARD = true`, §2 Keyframe Markers)*
- `docs/tasks/TASK-219.md` *(baseline metrics — keep wide stance `Foot X 5.2–6.4`, flared elbows `>= 9.5`, full-body torso/hip yaw `>= 110° / >= 45°`, and player-head `Hand Y 4.2–6.2`)*
- `src/ReplicatedStorage/Animations/Boss.model.json` *(target registry)*

## 4. Playtest Video Diagnosis (`TASK-219`) → `TASK-220` Exact Targets

| Problem Observed in `TASK-219` Video | Root Cause | **`TASK-220` Exact Biomechanical Target (`Stage2 / Stage5`)** |
|---|---|---|
| **1. Head staring down at the floor** | Torso pitched forward `~40°+` without counter-pitching `Head`/`Neck` upward | **Counter-pitch `Head` upward** so world-space **Head Gaze Pitch** (`asin(HeadForward.Y)`) stays **`-15°` to `+10°`** in `Idle`/`Chase`/`Brake`/Guard, and **`-22°` to `+10°`** during `Basic_*`/`Swipe_*` hits *(only `TwoHandSlam` ground impact may dip to `-30°` max)*. Boss eyes stay locked forward on the player! |
| **2. Stiff straight legs bowing at the waist** | High `LowerTorso` + barely bent knees + excessive waist-only pitch | **Athletic knee bend**: measured **Knee Flexion Angle** (`Thigh→Shin` bend, `0°`=straight) must be **`42°–58°`** in `Idle`/`Guard`/`Brake`, **`45°–65°`** in `Chase` stomp absorb (`>= 65°` swing lift), and **`50°–70°`** on strike lunge! Drop `LowerTorso` Y via the knees and moderate torso forward pitch to **`22°–32°`** (`Idle`/`Guard`) / **`26°–38°`** (`Strike`). |
| **3. Small shuffling walk that slides across the floor** | Tiny foot stride, minimal foot lift, flat hips, overly hunched walk | **Heavy '쿵쿵' Stomping Chase (`Boss_Common_Chase_Loop`)**: raise torso slightly more upright (**`12°–24°`** forward pitch, `Head Y = 10.8–12.6 / 11.6–13.4`), **Foot Z Stride `>= 6.5 / >= 7.0 studs`**, **Swing Foot Lift Y `>= 1.8 / >= 2.0 studs`**, **Hips Vertical Stomp Bounce `>= 0.85 / >= 0.95 studs`** landing sharply on each `Footstep` marker, **Arm Swing Z `>= 7.5 / >= 8.2 studs`**, torso yaw `>= 40°` + shoulder roll `±10°–14°`. |
| **4. Motions still read a bit small/restrained** | Conservative limb & bounce amplitudes | **Bigger, bolder silhouettes everywhere**: deeper knee-pump breathing in `Idle`, wider & higher windup coils, deeper forward-diagonal strike strides (`>= 4.5 / >= 5.0 studs`), and stronger follow-through arcs — while preserving `Foot X 5.2–6.4 / 5.5–6.8`, `Elbow X >= 9.5 / >= 10.2`, `Hand Y 4.2–6.2 / 4.6–6.8`, `Slam Hand Y 0.6–1.5`, `Root XZ Drift = 0`, and 120 Hz `min Y >= 0`. |

### Core Mechanical Rules (All 11 Clips)
1. **Eyes Locked Forward (`Head` Counter-Pitch)**:
   - Whenever `LowerTorso` + `UpperTorso` pitch forward by `θ`, apply upward counter-pitch on `Head` (and `Neck` if present) of approximately `+0.80θ` to `+1.00θ` so the boss's face/snout points straight ahead at the player rather than at the ground.
   - Verify world-space `Head` forward pitch across the full clip on `Stage2/Boss` and `Stage5/Boss`.
2. **Athletic Bent-Knee Power Stance (NO Stiff-Legged Bowing)**:
   - Bend both knees **`42°–58°`** in `Idle`/`Guard`/`Brake` (`UpperLeg` pitched forward, `LowerLeg` bent back, `Foot` counter-pitched flat on the floor with `min Y >= 0`) and lower `LowerTorso` accordingly.
   - Keep torso forward lean moderate and athletic (**`22°–32°`** in `Idle`/`Guard`, **`12°–24°`** in `Chase_Loop`, **`26°–38°`** in `Strike` impact) so the silhouette reads as a coiled, muscular predator ready to pounce — NOT a straight-legged person bending over to tie their shoes.
3. **Heavy Ground-Shaking Stomp Walk (`Boss_Common_Chase_Loop` + `Boss_AshWyvern_Walk`)**:
   - Raise upper body more upright (`12°–24°` forward pitch, `Head` looking straight forward) so the boss towers menacingly while charging.
   - Drive a huge, unmistakable 2-stomp stride inside `0.88s`:
     - **Lift phase**: hoist the swinging knee high (`Knee Flexion >= 65°`, `Foot Lift Y >= 1.8 studs` Stage2 / `>= 2.0 studs` Stage5) while reaching the leg far forward.
     - **Stomp phase (`Footstep` marker)**: slam the foot down hard with a **`>= 0.85–1.35 stud` downward pelvis/hips drop** (`쿵!`) and deep knee shock absorption (`45°–65°`), paired with heavy opposite-arm pumping (`Hand Z swing >= 7.5 / >= 8.2 studs`, elbows flared wide) and bold side-to-side shoulder roll (`±10°–14°`) + torso twist (`>= 40°` peak-to-peak).
   - Ensure the foot contact & hip drop align cleanly with the two `Footstep` markers so the fast chase speed feels weighty and grounded instead of sliding.
4. **Big, Expressive Combat Silhouettes (Keep All `TASK-219` Strengths)**:
   - Retain `TASK-219`'s wide stance (`Foot X 5.2–6.4` Stage2 / `5.5–6.8` Stage5), wide-flared elbows (`Elbow X >= 9.5` Stage2 / `>= 10.2` Stage5), huge torso/hip rotation (`Combined Torso Yaw >= 110°`, `LowerTorso Hip Yaw >= 45°`), rear-foot inward pivot, unbroken `OneTwo`/`OneTwoSlam` chaining, and player-head hit height (`Hand Y 4.2–6.2` Stage2 / `4.6–6.8` Stage5; `Slam Hand Y 0.6–1.5`).
   - Amplify lower-body knee drive: sink deeper into the knees during windup coil (`50°–65°`), explode off the rear leg into a bold front lunge (`Strike Z Stride >= 4.5` Stage2 / `>= 5.0` Stage5, front knee `50°–70°`), and sweep arms through larger, cleaner follow-through arcs.
5. **Zero Ground Penetration (`Y >= 0`) & Zero Root XZ Drift**:
   - Keep `HumanoidRootPart` XZ translation strictly `0`.
   - Verify at **120 Hz** on `Stage2/Boss` and `Stage5/Boss` that minimum skinned-mesh vertex & bone height stays strictly **`>= 0`**.

---

## 5. Target Clip Catalog (11 Clips + 2 Legacy Mirrors)

Preserve all exact durations, exact Keyframe Markers, `HasARD = true`, and unbroken `OneTwo`/`OneTwoSlam` combo flow:

| # | Exact Clip Name | Target Duration | Mirror Slot | `TASK-220` Direction (Forward Gaze + Bent Knees + Big Motion) | Mandatory Keyframe Markers (sec) |
|---|---|---|---|---|---|
| 1 | `Boss_AshWyvern_Idle` | **`1.80s–2.20s`** *(seamless loop)* | — | Athletic bent-knee wide stance (`Knee 42°–58°`, `Foot X 5.2–6.4`, `Torso Pitch 22°–32°`), **head up glaring straight forward** (`Head Gaze -15°..+10°`), flared elbows (`>= 9.5`), big heavy breathing chest heave & rhythmic knee-bounce weight shift. | — *(looped)* |
| 2 | `Boss_Common_Chase_Loop` | **`0.88s`** *(seamless 2-stomp loop)* | `Boss_AshWyvern_Walk` (mirror ID) | **Heavy '쿵쿵' beast stomp**: more upright torso (`12°–24°` lean), head staring straight ahead, huge long strides (`Foot Z >= 6.5 / 7.0`), high knee/foot lift (`Foot Lift Y >= 1.8 / 2.0`), unmistakable heavy pelvis drop (`>= 0.85 / 0.95`) slamming on each `Footstep` marker, big flared-elbow arm swings (`Hand Z >= 7.5 / 8.2`) & bold shoulder roll/twist. | `Footstep` (L stomp), `Footstep` (R stomp) |
| 3 | `Boss_Common_Brake` | **`0.45s–0.55s`** | — | Heavy bent-knee skid plant (`Knee 50°–65°`): front foot digs wide forward-out with big dust-kicking weight drop, both flared arms throw out wide for balance, **head stays up locked on player**, settling cleanly into bent-knee `Idle`. | `Footstep` (`0.12`) |
| 4 | `Boss_Common_Basic_Jab` | **`0.72s`** | — | Big bent-knee brawling left haymaker: drop into bent knees & coil hips/torso right with left elbow flared wide → explode off rear foot into deep bent-knee front lunge (`Z >= 4.5 / 5.0`), whip `>= 110°` torso/hip rotation & huge downward arc (`Hand Y 4.2–6.2`), **eyes locked forward on player** → recover. | `Telegraph` (`0.08`), `HitStart` (`0.30`), `HitEnd` (`0.44`) |
| 5 | `Boss_Common_Basic_RightCross` | **`0.92s`** | — | Crushing full-body right cross: deep bent-knee right coil loading rear leg, right elbow flung wide & high, **head tracking forward** → drive off pivoting rear foot into deep front-knee lunge (`Knee 50°–70°`), whip `>= 120°` torso/hip arc through `Hand Y 4.2–6.2` with huge follow-through → recover. | `Telegraph` (`0.10`), `HitStart` (`0.38`), `HitEnd` (`0.54`) |
| 6 | `Boss_Common_Basic_LeftHook` | **`1.15s`** | — | Massive wide-elbow left hook: deep athletic crouch-coil opening chest wide, **head glared forward** → big explosive lower-body pivot & `>= 130°` torso whip ripping a giant wide-radius downward hook through `Hand Y 4.2–6.2` with dramatic follow-through → recover. | `Telegraph` (`0.12`), `HitStart` (`0.46`), `HitEnd` (`0.64`) |
| 7 | `Boss_Common_Basic_OneTwo` | **`1.55s`** | — | Unbroken bent-knee 1-2 chain (zero neutral reset, **head up on target throughout**): ① big wide-elbow left punch with hip/knee drive (`0.30–0.42s`) → ② ride the hip torque directly into a huge lunging right cross (`0.78–0.94s`, `Hand Y 4.2–6.2`) with deep front-knee plant & rear-foot pivot → recover. | `Telegraph` (`0.08`), `HitStart` (`0.30`), `HitEnd` (`0.42`), `HitStart` (`0.78`), `HitEnd` (`0.94`) |
| 8 | `Boss_Common_Basic_TwoHandSlam` | **`1.85s`** | — | Giant sky-high wide-elbow hoist (`0.00–0.55s`) rising slightly out of bent knees with **head glaring forward** → explosive deep-squat forward lunge (`Knee 55°–75°`) smashing both fists down to `Y = 0.6–1.5` (`0.72–0.92s`, strictly `>= 0`, `Head Gaze >= -30°`) → powerful push-up back into bent-knee guard. | `Telegraph` (`0.15`), `HitStart` (`0.72`), `HitEnd` (`0.92`), `SFX` (`0.72`) |
| 9 | `Boss_Common_Basic_OneTwoSlam` | **`2.75s`** | — | Unbroken 3-hit bent-knee brawling chain (**head locked forward** through hits 1–2 & hoist): ① big left punch (`0.28–0.40s`) → ② huge sweeping right hook with hip/rear-foot pivot (`0.72–0.86s`) → ③ massive wide-elbow overhead hoist (`0.95–1.38s`) → ④ deep-knee crushing two-hand slam (`Y = 0.6–1.5`, `1.55–1.75s`, strictly `>= 0`) → ⑤ recover. | `Telegraph` (`0.08`), `HitStart` (`0.28`), `HitEnd` (`0.40`), `HitStart` (`0.72`), `HitEnd` (`0.86`), `Telegraph` (`0.95`), `HitStart` (`1.55`), `HitEnd` (`1.75`), `SFX` (`1.55`) |
| 10 | `Boss_Common_Swipe_Left` | **`2.55s`** | `Boss_AshWyvern_ClawSwipe_01` (mirror ID) | Huge Monster-Hunter bent-knee left claw sweep: deep crouched hip/torso coil loading rear knee with left arm flung wide & high (`0.00–1.05s`), **head glaring forward** → massive lunging step, rear-foot pivot, and `>= 135°` full-body whip tearing a giant downward claw arc through `Hand Y 4.2–6.2` (`1.15–1.35s`) → big follow-through into bent-knee guard. | `Telegraph` (`0.15`), `HitStart` (`1.15`), `HitEnd` (`1.35`), `SFX` (`1.15`) |
| 11 | `Boss_Common_Swipe_Right` | **`2.55s`** | — | Mirrored huge bent-knee right claw sweep: deep crouched hip/torso coil loading rear knee with right arm flung wide & high (`0.00–1.05s`), **head glaring forward** → massive lunging step, rear-foot pivot, and `>= 135°` full-body whip tearing a giant downward right claw arc through `Hand Y 4.2–6.2` (`1.15–1.35s`) → big follow-through into bent-knee guard. | `Telegraph` (`0.15`), `HitStart` (`1.15`), `HitEnd` (`1.35`), `SFX` (`1.15`) |

## 6. Acceptance Criteria
### Automated Gate
- [x] All 11 clips published with **`HasARD = true`**, zero root XZ drift, exact durations, and all mandatory Keyframe Markers verified via Studio readback.
- [x] All 11 clips + 2 mirrored legacy slots (`Boss_AshWyvern_Walk`, `Boss_AshWyvern_ClawSwipe_01`) updated in `src/ReplicatedStorage/Animations/Boss.model.json`.
- [x] Skinned boss rig readback on `Stage2/Boss` and `Stage5/Boss` confirms:
  - **Forward Head Gaze**: World-space `Head` forward pitch in **`-15°..+10°`** (`Idle`/`Chase`/`Brake`/Guard), **`-22°..+10°`** (`Basic_*`/`Swipe_*` hits), and **`>= -30°`** (`TwoHandSlam` impact).
  - **Athletic Knee Bend & Balanced Torso Lean**: Measured Knee Flexion Angle **`42°–58°`** (`Idle`/`Guard`/`Brake`), **`45°–65°`** (`Chase` stomp absorb, `>= 65°` swing), **`50°–70°`** (`Strike` front lunge); Torso forward pitch **`22°–32°`** (`Idle`/`Guard`), **`12°–24°`** (`Chase`), **`26°–38°`** (`Strike`).
  - **Heavy Stomping Chase (`Boss_Common_Chase_Loop`)**: `Foot Z Stride >= 6.5` (Stage2) / `>= 7.0` (Stage5), `Swing Foot Lift Y >= 1.8` / `>= 2.0`, `Hips Y Stomp Bounce >= 0.85` / `>= 0.95` aligned to `Footstep` markers, `Arm Swing Z >= 7.5` / `>= 8.2`, and `Head Y` in `10.8–12.6` / `11.6–13.4`.
  - **Preserved `TASK-219` Gains + Big Motion**: `Idle/Guard Foot X 5.2–6.4 / 5.5–6.8`, `Elbow X >= 9.5 / >= 10.2`, `Combined Torso Yaw >= 110°`, `LowerTorso Hip Yaw >= 45°`, `Strike Z Stride >= 4.5 / >= 5.0`, `Non-Slam Hand Y 4.2–6.2 / 4.6–6.8`, `Slam Hand Y 0.6–1.5`, and 120 Hz `min Y >= 0`.
- [x] No stale `LocalMonsterKFS` copies shadow the published cloud clips.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.

### Published clip readback

Studio sampled the downloaded sequences at 120 Hz plus marker times on Stage2/Boss and Stage5/Boss clones. Both rigs also played all 11 asset IDs directly. Heights and separations are in studs, angles in degrees. Paired distances use Stage2 / Stage5 order. Ground minima include all bones and weighted body vertices (7,606 / 7,216) with the resting mesh bottom at zero. Head forward and chest (Spine2) use world rotation relative to bind orientation. Chest pitch measures the upper torso only. The lower spine bends further to meet the head-height targets. Knee flexion measures the angle between the thigh and shin vectors.

| Clip | AssetId | Full gaze | Chest / hip yaw sweep | Hit foot Z separation | Hit hand Y | Min Y |
|---|---:|---|---|---|---|---|
| Boss_AshWyvern_Idle | 85550095344742 | -8.00–-4.00 | 18.0 / 12.0 | — | — | 0.0650 / 0.2856 |
| Boss_Common_Chase_Loop | 118007319364050 | -7.01–-3.01 | 52.0 / 58.0 | — | — | 0.0629 / 0.1372 |
| Boss_Common_Brake | 110131788330978 | -7.00–-5.22 | 26.0 / 29.0 | — | — | 0.0632 / 0.1286 |
| Boss_Common_Basic_Jab | 113398040624653 | -13.00–-5.22 | 139.6 / 60.8 | 5.24–5.45 / 5.65–5.90 | 4.85–5.43 / 5.76–6.40 | 0.0629 / 0.2872 |
| Boss_Common_Basic_RightCross | 136380312396391 | -13.00–-5.22 | 143.9 / 61.0 | 5.24–5.45 / 5.65–5.89 | 4.90–5.47 / 5.74–6.38 | 0.0637 / 0.2786 |
| Boss_Common_Basic_LeftHook | 77430651546489 | -13.00–-5.22 | 149.0 / 61.0 | 5.24–5.45 / 5.65–5.90 | 4.80–5.32 / 5.71–6.28 | 0.0641 / 0.2852 |
| Boss_Common_Basic_OneTwo | 120163075071467 | -13.00–-5.22 | 151.9 / 66.0 | 5.24–5.45 / 5.65–5.90 | 4.85–5.47 / 5.74–6.40 | 0.0640 / 0.2696 |
| Boss_Common_Swipe_Left | 105069127535950 | -13.00–-5.22 | 160.0 / 61.0 | 5.24–5.45 / 5.65–5.90 | 4.80–5.32 / 5.71–6.28 | 0.0645 / 0.2682 |
| Boss_Common_Swipe_Right | 73609772921083 | -13.00–-5.22 | 160.0 / 61.0 | 5.24–5.45 / 5.65–5.89 | 4.86–5.37 / 5.69–6.27 | 0.0644 / 0.2731 |
| Boss_Common_Basic_TwoHandSlam | 98340970592888 | -20.00–-1.00 | 112.9 / 54.0 | 5.36–5.36 / 5.79–5.79 | — · slam 0.73–0.86 / 1.37–1.43 | 0.0468 / 0.1485 |
| Boss_Common_Basic_OneTwoSlam | 117631163449284 | -20.00–-1.00 | 152.0 / 66.0 | 5.24–5.45 / 5.65–5.90 | 4.85–5.43 / 5.69–6.40 · slam 0.73–0.86 / 1.37–1.43 | 0.0468 / 0.1487 |

- Idle measured knee 45.77–56.51 / 45.59–56.30, chest pitch 24–30, head Y 10.78–11.12 / 11.69–12.16, foot X 5.70–5.87 / 6.08–6.26 and elbow X 11.27–12.09 / 12.46–13.33.
- Attack guard measured knee 51.14 / 50.94, chest pitch 27, head Y 10.97 / 11.95, foot X 5.79 / 6.18 and elbow X 11.72 / 12.93.
- Brake measured knee 47.13–57.17 / 46.96–56.96, chest pitch 22–31, head Y 10.78–11.04 / 11.69–12.08, foot X 5.43–6.25 / 5.81–6.68 and elbow X 10.78–13.55 / 11.87–14.78.
- Chase measured knee 61.19 / 60.94–60.96 at contact and 112.44–112.52 / 111.81–111.94 at mid-swing, chest pitch 15.01–21.00, shoulder roll ±12, head Y 11.21–12.06 / 12.28–13.32, foot X 4.78–5.33 / 5.10–5.67 and elbow X 10.77–11.36 / 11.85–12.53. Smaller of the two limb excursions measured foot Z 7.51 / 8.11, ankle lift 3.07 / 3.34 and hand Z 12.00 / 13.07. Hip bounce measured 1.14 / 1.24 with contact heights 7.568–7.571 / 8.528–8.530 at 0.00 L and 0.44 R.
- Across non-slam hit windows, gaze measured −13 to −9, front knee 62.19–66.21 / 61.94–65.96, chest pitch 32–36 and head Y 9.96–10.25 / 10.70–11.09. Both slam impacts measured gaze −20, front knee 68.22 / 67.96, chest pitch 36 and head Y 9.72–9.74 / 10.40–10.42.
- All cloud sequences retained AnimationRigData, timing, marker names and values, loop flags and priorities. HumanoidRootPart and LowerTorso XZ translation stayed zero. Both mirrors matched in Studio. LocalMonsterKFS contained no matching clips.
- verify.ps1 exited 0 with 1,094/1,094 tests in 115 files. Visual QA remains pending.

### Studio / Visual QA Checklist (Pending User Playtest After Delivery)
- [ ] Fight **Stage 1/2 Boss** in Studio Playtest:
  - Confirm the boss's **head looks forward at the player** (never staring down at the floor) while the torso leans athletically forward.
  - Confirm the **knees are clearly bent** in a grounded, powerful stance (no stiff-legged waist bowing).
  - Confirm **chasing/walking feels heavy and stompy ('쿵쿵')** with big strides, lifted feet, upright-leaning torso, and no sliding/shuffling feel.
  - Confirm all combat animations read **big, bold, and expressive**.

## 7. Handoff Prompt (Copy & Paste)
> Select model: **`Codex (GPT-6.3 Astra)`**
```text
Read docs/tasks/TASK-220.md and docs/ASSET_SPEC.md (§1–§2) and execute strictly within Scope & Files.
Do NOT modify Boss_Pen_Idle, Boss_Pen_Walk, Boss_Gym_*, Boss_Common_LeapSlam, Boss_Common_HeavySlam, CC clips, Luau scripts, or .xlsx tables.
User playtest video feedback on TASK-219:
1) Head is pitched too far down staring at the floor — keep the torso forward lean, but lift/counter-pitch the Head so the boss looks forward at the player.
2) Knees are barely bent while only the upper body bows forward at the waist — bend the knees athletically and lower the hips naturally with a balanced torso lean.
3) Boss_Common_Chase_Loop feels small and slides across the floor with no heavy '쿵쿵' stomp feel — make the torso slightly more upright during Chase and author huge, weighty stomping strides with high foot lift, unmistakable pelvis drop on each Footstep marker, and big arm/shoulder swings.
4) Make motions bigger and bolder overall while preserving TASK-219's wide stance, flared elbows, and full-body torso/hip rotation.

Re-author and republish the 11 boss combat animations listed in TASK-220 (Boss_AshWyvern_Idle, Boss_Common_Chase_Loop, Boss_Common_Brake, 6 Boss_Common_Basic_*, 2 Boss_Common_Swipe_*) WITH AnimationRigData (HasARD = true), zero root XZ drift, zero ground penetration below Y = 0 at 120 Hz, and exact Keyframe Markers:
- Forward Head Gaze (counter-pitch Head upward against torso lean):
  * World-space Head forward pitch (asin(HeadForward.Y)) must stay in -15°..+10° for Idle/Chase/Brake/Guard, -22°..+10° for Basic_*/Swipe_* hits, and >= -30° on TwoHandSlam ground impact.
- Athletic Knee Bend & Balanced Torso Lean (NO stiff-legged waist bowing):
  * Measured Knee Flexion Angle: 42°–58° (Idle/Guard/Brake), 45°–65° (Chase stomp absorb, >= 65° swing lift), 50°–70° (Strike front lunge).
  * Moderate torso forward lean: 22°–32° (Idle/Guard, Head Y 9.8–11.5 Stage2 / 10.5–12.2 Stage5), 12°–24° (Chase, Head Y 10.8–12.6 / 11.6–13.4), 26°–38° (Strike impact, Head Y 8.6–10.5 / 9.2–11.2).
- Heavy '쿵쿵' Stomping Chase (Boss_Common_Chase_Loop):
  * Foot Z Stride >= 6.5 studs (Stage2) / >= 7.0 studs (Stage5), Swing Foot Lift Y >= 1.8 / >= 2.0 studs, Hips Vertical Stomp Bounce >= 0.85 / >= 0.95 studs aligned sharply with the 2 Footstep markers, Arm Swing Z >= 7.5 / >= 8.2 studs with flared elbows, torso yaw >= 40° & shoulder roll ±10°–14°.
- Preserve TASK-219 strengths & amplify motion:
  * Idle/Guard Foot X 5.2–6.4 / 5.5–6.8, Elbow X >= 9.5 / >= 10.2, combined torso yaw >= 110°, LowerTorso hip yaw >= 45°, Strike Z Stride >= 4.5 / >= 5.0, non-slam HitStart..HitEnd Hand Y 4.2–6.2 / 4.6–6.8, slam Hand Y 0.6–1.5, unbroken OneTwo / OneTwoSlam chaining, zero neutral reset.

Ensure no stale LocalMonsterKFS copies shadow the new cloud clips. Update src/ReplicatedStorage/Animations/Boss.model.json (including mirrored Boss_AshWyvern_Walk and Boss_AshWyvern_ClawSwipe_01), report all Stage2/Boss and Stage5/Boss readback metrics (Head Gaze pitch, Knee Flexion angles, Torso pitch, Head Y, Chase Foot Z Stride / Foot Lift Y / Hips Bounce / Arm Swing Z, Foot X, Elbow X, Torso/Hip yaw, Strike Z Stride, Hand Y, and 120 Hz min Y), and run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
On completion, update Status in docs/tasks/TASK-220.md to DONE and report the 11 published AssetIds, readback measurements, changed files, and verify.ps1 totals concisely.
```
