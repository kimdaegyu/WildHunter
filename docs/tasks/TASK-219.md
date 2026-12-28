# TASK-219: Wide-Stance Open-Elbow Beast Brawler & Full-Body Torso-Hip-Leg Rotation

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(per `AGENTS.md`: 3D animation authoring, `AnimationRigData` publishing, and Studio rig verification)*
- **Fallback Escalation**: Coordinate with Antigravity (`Gemini Neon`) if runtime blending or hitbox alignment requires code adjustments.
- **Status**: DONE
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Eliminate the cramped, tucked-elbow, narrow-legged feel observed in the `TASK-218` Studio playtest video by widening the boss's stance and lowering posture slightly, **flaring both elbows wide open** for heavy impact readability, and driving every strike with **big, unmistakable `LowerTorso + UpperTorso` rotation coupled with active hip/leg weight transfer and rear-foot pivoting**.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Animations/Boss.model.json` *(update published Roblox `AnimationId`s for the 11 clips below + 2 mirrored legacy slots: `Boss_AshWyvern_Walk` and `Boss_AshWyvern_ClawSwipe_01`)*

### Out of Scope (Do NOT touch)
- Do NOT modify `Boss_Pen_Idle`, `Boss_Pen_Walk`, `Boss_Gym_*`, `Boss_Common_LeapSlam`, `Boss_Common_HeavySlam`, or CC clips (`Knockdown`, `Stun`, `PartBreak`, `HitFlinch`, `Boss_102_*`).
- Do NOT modify any Luau gameplay/adapter scripts (`DungeonRuntimeAdapter.luau`, `BossPoseRules.luau`, `BossMultiStageRules.luau`) or `.xlsx` data sheets.
- Do NOT remove `"$ignoreUnknownInstances": true` in `default.project.json` or remap `ServerStorage.Prefabs`.

## 3. Reference
- `docs/ASSET_SPEC.md` *(§1 Boss Rig Standard — `HumanoidRigDescription` + `HasARD = true`, §2 Keyframe Markers)*
- `docs/tasks/TASK-218.md` *(baseline metrics — playtest video showed feet too narrow at `3.28 studs`, elbows tucked tight in front of torso making strikes look cramped/lacking impact, and static lower body not turning with torso)*
- `src/ReplicatedStorage/Animations/Boss.model.json` *(target registry)*

## 4. Playtest-Driven Biomechanical Calibration (Exact Targets)

### Diagnosis from `TASK-218` Playtest Video → `TASK-219` Fixes
| Metric (`Stage2 / Stage5`) | `TASK-218` (Playtest Feedback) | **`TASK-219` Target** |
|---|---|---|
| **Idle / Guard Foot X Width** | `3.28 / 3.44` *(too narrow, stick-like legs under massive torso)* | **`5.2–6.4` (Stage2) / `5.5–6.8` (Stage5)** *(wide athletic power stance, toes/knees turned out `15°–25°`)* |
| **Idle / Chase / Guard `Head Y`** | `12.17–12.69 / 12.71–13.20` *(slightly too high/stiff)* | **`9.2–11.2` (Stage2) / `9.8–11.8` (Stage5)** *(slightly lower, heavier forward crouch)* |
| **Strike Impact `Head Y`** | `10.75–10.91 / 11.18–11.32` | **`8.0–10.0` (Stage2) / `8.5–10.6` (Stage5)** |
| **Idle / Guard Elbow X Width** | Tucked close to ribs/chest *(cramped, weak silhouette)* | **`>= 9.5` (Stage2) / `>= 10.2` (Stage5)** *(elbows flared wide open — muscular brawler silhouette!)* |
| **Strike Torso Yaw Sweep** (`LowerTorso + UpperTorso` total windup→follow-through) | Small/arm-only look | **`>= 110°` total yaw sweep** (`LowerTorso` `>= 45°` + `UpperTorso` `>= 65°`) |
| **Lower-Body Drive on Strikes** | Legs barely react to punches | **Active hip rotation (`>= 45°`), deep front-leg weight shift (`Z stride >= 3.8 / 4.2`), and rear-leg/foot inward pivot & heel drive** |
| **Non-Slam Strike `Hand Y` (`HitStart..HitEnd`)** | `5.06–5.51 / 5.58–6.05` *(keep player-head impact height!)* | **`4.2–6.2` (Stage2) / `4.6–6.8` (Stage5)** *(with wide outward sweeping elbow/arm arc)* |
| **Slam Impact `Hand Y`** | `1.05–1.22 / 1.26–1.36` | **`0.6–1.5` (Stage2 & Stage5, strictly `>= 0`)** |

### Core Mechanical Rules (All 11 Clips)
1. **Wide Athletic Power Stance & Slightly Lower Crouch (NO Narrow Legs, NO Flat Frog Squat)**:
   - Widen `Idle`, `Chase_Loop`, `Brake`, and Guard foot X spacing to **`5.2–6.4 studs` (Stage2) / `5.5–6.8 studs` (Stage5)** (`UpperLeg` lateral abduction `16°–24°`, natural outward knee/foot turnout `15°–25°`, knee bend `34°–42°`).
   - Pitch `LowerTorso + UpperTorso` forward **`36°–46°`** so `Head Y` sits firmly at **`9.2–11.2 studs` (Stage2) / `9.8–11.8 studs` (Stage5)** — grounded, menacing, and heavy without collapsing to the floor (`TASK-216` was `6.3`).
2. **Wide-Flared Elbows & Big Open-Arc Impact (`팔꿈치를 확 벌리고 시원하게 휘두르기`)**:
   - **Never tuck elbows into the ribs or in front of the chest!**
   - In `Idle`, `Chase_Loop`, `Brake`, and Guard bookends: abduct both `UpperArm`s outward (`32°–48°`) with elbows flared laterally (`Elbow X Width >= 9.5 studs` on Stage2 / `>= 10.2 studs` on Stage5) so the boss reads immediately as a broad-shouldered muscle beast.
   - During every punch and swipe: pull the striking elbow **far wide and back** on windup (`Hand Y >= 11.5`), swing the **non-striking off-arm outward/back** for heavy athletic counterbalance (never folded across chest), and whip the striking arm through a **huge, wide-radius downward arc** through **`Hand Y = 4.2–6.2` (Stage2) / `4.6–6.8` (Stage5)** with full follow-through across the body.
3. **Full-Body Kinetic Chain: Strong Torso Twist Driven by Hips & Legs**:
   - **Windup (Load)**: Rotate `LowerTorso` **`22°–35°`** and `UpperTorso` an additional **`35°–50°`** away from the strike, shifting weight onto the bent rear leg while bracing/cocking the front leg.
   - **Impact & Follow-Through (Whip)**: Explosively snap `LowerTorso` **`25°–40°`** and `UpperTorso` an additional **`35°–50°`** into the strike (total combined torso yaw sweep **`>= 110°`**, hip yaw sweep **`>= 45°`**).
   - **Active Lower-Body Coupling**: Simultaneously drive the **front leg forward-diagonal** (`Z stride >= 3.8` Stage2 / `>= 4.2` Stage5, keeping stance width `>= 4.5` X so it never crosses into a tightrope), plant the front knee deep to absorb weight, and **pivot the rear thigh, shin, and foot inward** with the hip turn (slight rear heel lift/push-off) so the entire body visibly throws its mass behind the hit.
4. **Zero Ground Penetration (`Y >= 0`) & Zero Root XZ Drift**:
   - Keep `HumanoidRootPart` XZ translation strictly `0` (all weight shifts, hip twists, and leg strides are animated via `LowerTorso` + leg joints).
   - Verify at **120 Hz** on `Stage2/Boss` and `Stage5/Boss` that minimum vertex/bone height stays strictly **`>= 0`**.

---

## 5. Target Clip Catalog (11 Clips + 2 Legacy Mirrors)

Preserve all exact durations, exact Keyframe Markers, `HasARD = true`, and unbroken `OneTwo`/`OneTwoSlam` combo flow:

| # | Exact Clip Name | Target Duration | Mirror Slot | Wide-Stance, Open-Elbow & Full-Body Rotation Direction | Mandatory Keyframe Markers (sec) |
|---|---|---|---|---|---|
| 1 | `Boss_AshWyvern_Idle` | **`1.80s–2.20s`** *(seamless loop)* | — | Wide grounded brawler idle (`Foot X 5.2–6.4`, `Head Y 9.2–11.2`): elbows flared wide (`Elbow X >= 9.5`), heavy rhythmic torso sway & slight left-right weight shift between legs so the lower body breathes with the upper body. | — *(looped)* |
| 2 | `Boss_Common_Chase_Loop` | **`0.88s`** *(seamless 2-stomp loop)* | `Boss_AshWyvern_Walk` (mirror ID) | Wide-tracked heavy beast charge (`Head Y 9.2–11.2`, wide stance): big alternating shoulder/torso twist (`±18°–24°`), flared elbows pumping wide outside the torso, and heavy stomping strides with hip roll. | `Footstep` (L stomp), `Footstep` (R stomp) |
| 3 | `Boss_Common_Brake` | **`0.45s–0.55s`** | — | Heavy wide-legged skid brace: front foot digs wide forward-out, hips drop slightly, both elbows flare wide for balance, settling smoothly into wide hunched `Idle`. | `Footstep` (`0.12`) |
| 4 | `Boss_Common_Basic_Jab` | **`0.72s`** | — | Heavy brawling left lead-haymaker (NOT a narrow boxing jab): load weight back & twist torso/hips right (`-45°`) with left elbow flared wide → step left foot forward-out, pivot right rear leg/hips hard (`+65°`, total yaw `>= 110°`), whip wide-arc downward left punch through `Hand Y 4.2–6.2` → recover to wide guard. | `Telegraph` (`0.08`), `HitStart` (`0.30`), `HitEnd` (`0.44`) |
| 5 | `Boss_Common_Basic_RightCross` | **`0.92s`** | — | Crushing full-body right cross: deep right hip/torso windup (`-55°`) loading rear right leg, right elbow flared wide & high, left arm extended forward-wide → drive off rear right foot (clear inward pivot), whip hips & chest `>= 120°` into a huge downward right haymaker through `Hand Y 4.2–6.2` → big follow-through & recover. | `Telegraph` (`0.10`), `HitStart` (`0.38`), `HitEnd` (`0.54`) |
| 6 | `Boss_Common_Basic_LeftHook` | **`1.15s`** | — | Massive wide-elbow left hook: big left torso/hip coil (`-60°`) opening chest & throwing left elbow wide back → pivot off left/right feet as hips & upper torso whip `>= 130°` right, ripping a giant wide-radius downward hook through `Hand Y 4.2–6.2` with full body follow-through → recover to wide guard. | `Telegraph` (`0.12`), `HitStart` (`0.46`), `HitEnd` (`0.64`) |
| 7 | `Boss_Common_Basic_OneTwo` | **`1.55s`** | — | Unbroken full-body 1-2 chain (zero neutral reset): ① wide-elbow downward left punch with hip/leg twist right (`0.30–0.42s`) → ② immediately use that right-turned hip torque as the coil for a massive wide-arc downward right cross (`0.78–0.94s`) with deep front step & rear-foot pivot (`Hand Y 4.2–6.2`) → recover to wide guard. | `Telegraph` (`0.08`), `HitStart` (`0.30`), `HitEnd` (`0.42`), `HitStart` (`0.78`), `HitEnd` (`0.94`) |
| 8 | `Boss_Common_Basic_TwoHandSlam` | **`1.85s`** | — | Wide-elbow sky-high overhead hoist (`0.00–0.55s`, elbows flared wide apart — NOT narrow prayer hands!) while loading hips back → explosive wide forward lunge slamming both fists down onto `Y = 0.6–1.5` (`0.72–0.92s`, strictly `>= 0`) with deep squat absorb → push back up into wide hunched guard. | `Telegraph` (`0.15`), `HitStart` (`0.72`), `HitEnd` (`0.92`), `SFX` (`0.72`) |
| 9 | `Boss_Common_Basic_OneTwoSlam` | **`2.75s`** | — | Unbroken full-body 3-hit brawling chain: ① wide-elbow downward left punch with hip twist (`0.28–0.40s`) → ② huge sweeping downward right hook driven by hip/rear-foot pivot (`0.72–0.86s`) → ③ swing both flared arms sky-high from follow-through (`0.95–1.38s`) → ④ wide-stance crushing two-hand slam (`Y = 0.6–1.5`, `1.55–1.75s`, strictly `>= 0`) → ⑤ recover to wide hunched guard. | `Telegraph` (`0.08`), `HitStart` (`0.28`), `HitEnd` (`0.40`), `HitStart` (`0.72`), `HitEnd` (`0.86`), `Telegraph` (`0.95`), `HitStart` (`1.55`), `HitEnd` (`1.75`), `SFX` (`1.55`) |
| 10 | `Boss_Common_Swipe_Left` | **`2.55s`** | `Boss_AshWyvern_ClawSwipe_01` (mirror ID) | Huge Monster-Hunter wide-arc left claw sweep: deep hip & torso windup (`-65°`) loading back leg with left elbow/claw flung wide & high (`0.00–1.05s`) → explosive forward-diagonal lunge, rear-foot pivot, and `>= 135°` full-body torso/hip whip tearing a massive wide-radius downward claw arc through `Hand Y 4.2–6.2` (`1.15–1.35s`) → heavy follow-through into wide guard. | `Telegraph` (`0.15`), `HitStart` (`1.15`), `HitEnd` (`1.35`), `SFX` (`1.15`) |
| 11 | `Boss_Common_Swipe_Right` | **`2.55s`** | — | Mirrored huge wide-arc right claw sweep: deep hip & torso windup (`+65°`) loading back leg with right elbow/claw flung wide & high (`0.00–1.05s`) → explosive forward-diagonal lunge, rear-foot pivot, and `>= 135°` full-body torso/hip whip tearing a massive wide-radius downward right claw arc through `Hand Y 4.2–6.2` (`1.15–1.35s`) → heavy follow-through into wide guard. | `Telegraph` (`0.15`), `HitStart` (`1.15`), `HitEnd` (`1.35`), `SFX` (`1.15`) |

## 6. Acceptance Criteria
### Automated Gate
- [ ] All 11 clips published with **`HasARD = true`**, zero root XZ drift, exact durations, and all mandatory Keyframe Markers verified via Studio readback.
- [ ] All 11 clips + 2 mirrored legacy slots (`Boss_AshWyvern_Walk`, `Boss_AshWyvern_ClawSwipe_01`) updated in `src/ReplicatedStorage/Animations/Boss.model.json`.
- [ ] Skinned boss rig readback on `Stage2/Boss` and `Stage5/Boss` confirms:
  - **Wider Lowered Stance**: Idle/Guard foot X width **`5.2–6.4` (Stage2) / `5.5–6.8` (Stage5)** and Idle/Chase/Guard `Head Y` **`9.2–11.2` (Stage2) / `9.8–11.8` (Stage5)** (Strike `Head Y` `8.0–10.0` / `8.5–10.6`).
  - **Open Flared Elbows**: Idle/Guard elbow X separation **`>= 9.5 studs` (Stage2) / `>= 10.2 studs` (Stage5)** (no tucked-in chest/rib arms).
  - **Full-Body Torso + Hip + Leg Rotation**: Across all 6 `Basic_*` (non-slam punches) and 2 `Swipe_*` clips, combined `LowerTorso + UpperTorso` yaw sweep **`>= 110°`**, `LowerTorso` hip yaw sweep **`>= 45°`**, and strike Z stride **`>= 3.8` (Stage2) / `>= 4.2` (Stage5)** with visible rear-foot pivot.
  - **Player-Head Impact Height & Zero Ground Penetration**: Non-slam `HitStart..HitEnd` `Hand Y` in **`4.2–6.2` (Stage2) / `4.6–6.8` (Stage5)**, slam `Hand Y` in **`0.6–1.5`**, and 120 Hz minimum vertex/bone height strictly **`>= 0`**.
- [ ] No stale `LocalMonsterKFS` copies shadow the published cloud clips.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.

### Studio / Visual QA Checklist (Pending User Playtest After Delivery)
- [ ] Fight **Stage 1/2 Boss** in Studio Playtest:
  - Confirm stance is visibly wider and slightly lower/heavier than `TASK-218`.
  - Confirm elbows are clearly spread wide (no cramped tucked arms) and attacks feel punchy, open, and impactful.
  - Confirm upper-body rotation is bold and clearly drives hip/leg weight transfer and rear-foot pivoting.

## 7. Handoff Prompt (Copy & Paste)
> Select model: **`Codex (GPT-6.3 Astra)`**
```text
Read docs/tasks/TASK-219.md and docs/ASSET_SPEC.md (§1–§2) and execute strictly within Scope & Files.
Do NOT modify Boss_Pen_Idle, Boss_Pen_Walk, Boss_Gym_*, Boss_Common_LeapSlam, Boss_Common_HeavySlam, CC clips, Luau scripts, or .xlsx tables.
User playtest video feedback on TASK-218: feet are still too narrow (3.28 studs), elbows are tucked too close together making attacks look cramped and lacking impact, and upper-body rotation does not visibly drive lower-body movement.
Re-author and republish the 11 boss combat animations listed in TASK-219 (Boss_AshWyvern_Idle, Boss_Common_Chase_Loop, Boss_Common_Brake, 6 Boss_Common_Basic_*, 2 Boss_Common_Swipe_*) WITH AnimationRigData (HasARD = true), zero root XZ drift, zero ground penetration below Y = 0 at 120 Hz, and exact Keyframe Markers:
- Wide athletic stance & slightly lower crouch (NO narrow stick-legs, NO flat frog squat):
  * Widen Idle/Guard foot X width to 5.2–6.4 studs (Stage2) / 5.5–6.8 studs (Stage5) with 15°–25° outward knee/foot turnout and 34°–42° knee bend.
  * Pitch torso forward 36°–46° so Idle/Chase/Guard Head Y lands in 9.2–11.2 studs (Stage2) / 9.8–11.8 studs (Stage5), and Strike Impact Head Y lands in 8.0–10.0 / 8.5–10.6.
- Wide-flared elbows & open-arc impact:
  * Keep elbows flared wide away from ribs/chest in Idle/Chase/Guard (Elbow X width >= 9.5 studs on Stage2 / >= 10.2 studs on Stage5) and throughout TwoHandSlam overhead hoist (never narrow tucked elbows!).
  * Swing punches and swipes in big, wide-radius downward arcs passing through player head height Hand Y = 4.2–6.2 studs (Stage2) / 4.6–6.8 studs (Stage5) at HitStart..HitEnd, with the off-arm flared outward for counterbalance.
- Bold full-body torso + hip + leg rotation on every strike:
  * Drive every punch and swipe with >= 110° total combined torso yaw sweep (windup -> follow-through) including >= 45° LowerTorso/hip yaw rotation, deep front-diagonal lunge stride (Z stride >= 3.8 Stage2 / >= 4.2 Stage5), active weight shift from rear leg to front leg, and clear rear-leg/foot inward pivot following the hip turn.
  * Preserve unbroken OneTwo / OneTwoSlam combo chaining with zero neutral resets, and TwoHandSlam / OneTwoSlam ground impact at Y = 0.6–1.5 studs (>= 0).
Ensure no stale LocalMonsterKFS copies shadow the new cloud clips. Update src/ReplicatedStorage/Animations/Boss.model.json (including mirrored Boss_AshWyvern_Walk and Boss_AshWyvern_ClawSwipe_01), report measured Head Y (Idle/Chase/Guard/Strike), Idle/Guard Foot X width, Idle/Guard Elbow X width, combined torso yaw sweep, LowerTorso hip yaw sweep, strike Z stride, striking Hand Y (windup -> HitStart..HitEnd), slam Hand Y, and 120 Hz min Y on Stage2/Boss and Stage5/Boss, and run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
On completion, update Status in docs/tasks/TASK-219.md to DONE and report the 11 published AssetIds, readback measurements, changed files, and verify.ps1 totals concisely.
```
