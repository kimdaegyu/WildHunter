# TASK-218: Midpoint Hunched Predator Stance & Big Sweeping Downward Strikes (Player-Head Impact)

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(per `AGENTS.md`: 3D animation authoring, `AnimationRigData` publishing, and Studio rig verification)*
- **Fallback Escalation**: Coordinate with Antigravity (`Gemini Neon`) if runtime blending or hitbox alignment requires code adjustments.
- **Status**: DONE
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Dial the **11 boss combat animations** into the **exact visual midpoint** between `TASK-216` (too low / frog-splayed) and `TASK-217` (too upright / tiny timid punches overhead): a **heavy, forward-leaning beast-brawler stance with narrow forward-tracking legs** (`Head Y ≈ 10.5–12.5` on `Stage2`), paired with **big, exaggerated, full-body windups and steep downward-sweeping strikes** whose fists visually smash right through **player head height (`Hand Y ≈ 4.5–6.5 studs`)**.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Animations/Boss.model.json` *(update published Roblox `AnimationId`s for the 11 clips below + 2 mirrored legacy slots: `Boss_AshWyvern_Walk` and `Boss_AshWyvern_ClawSwipe_01`)*

### Out of Scope (Do NOT touch)
- Do NOT modify `Boss_Pen_Idle`, `Boss_Pen_Walk`, `Boss_Gym_*`, `Boss_Common_LeapSlam`, `Boss_Common_HeavySlam`, or CC clips (`Knockdown`, `Stun`, `PartBreak`, `HitFlinch`, `Boss_102_*`).
- Do NOT modify any Luau gameplay/adapter scripts (`DungeonRuntimeAdapter.luau`, `BossPoseRules.luau`, `BossMultiStageRules.luau`) or `.xlsx` data sheets.
- Do NOT remove `"$ignoreUnknownInstances": true` in `default.project.json` or remap `ServerStorage.Prefabs`.

## 3. Reference
- `docs/ASSET_SPEC.md` *(§1 Boss Rig Standard — `HumanoidRigDescription` + `HasARD = true`, §2 Keyframe Markers)*
- `docs/tasks/TASK-216.md` *(too extreme: `Head Y ≈ 6.3`, `Hand Y ≈ 2.0–3.1`, frog-splayed legs)*
- `docs/tasks/TASK-217.md` *(too upright & timid: `Head Y ≈ 16.4`, `Hand Y ≈ 9.2–11.5`, cramped small arm swings punching high above player's head)*
- `src/ReplicatedStorage/Animations/Boss.model.json` *(target registry)*

## 4. Exact Midpoint Calibration & Big-Motion Rules (Do NOT Ask — Targets Are Geometrically Verified)

### Why Both Previous Passes Missed & How `TASK-218` Nails the Sweet Spot
| Metric (`Stage2 / Stage5`) | `TASK-216` (Too Low/Frog) | `TASK-217` (Too Upright/Small) | **`TASK-218` Target (Exact Midpoint + Big Motion)** |
|---|---|---|---|
| **Idle / Chase / Guard `Head Y`** | `6.2–6.5` | `16.3–17.7` | **`10.5–12.8` (Stage2) / `11.2–13.8` (Stage5)** |
| **Strike Lunge `Head Y`** | `~6.0` | `~15.5` | **`8.5–11.0` (Stage2) / `9.2–11.8` (Stage5)** |
| **Idle / Guard Lateral Foot X** | Too wide (frog) | `3.28 / 3.44` (good!) | **`3.2–4.2` studs (keep narrow, forward-tracking knees!)** |
| **Strike Non-Slam `Hand Y` (`HitStart..HitEnd`)** | `2.0–3.1` (floor) | `9.2–11.5` (empty sky) | **`4.5–6.5` (Stage2) / `5.0–7.2` (Stage5)** *(player head = 5.0!)* |
| **Arm Motion Scale** | Low drag | Tiny cramped pokes | **BIG, sweeping, exaggerated Monster-Hunter-style arcs!** |

### Mechanical Rules (All 11 Clips)
1. **Midpoint Hunched Beast Posture (NO Frog Splay, NO Upright Pillar)**:
   - **Narrow, Forward-Tracking Legs**: Keep `Idle`/`Chase`/`Guard` lateral foot X separation compact (**`3.2–4.2 studs`**, `UpperLeg` lateral abduction **`<= 12°`**) with knees pointing forward — NEVER splay legs sideways into a frog squat.
   - **Athletic Beast Knee Bend & Torso Lean**: Bend knees **`28°–36°`** (linebacker/gorilla-brawler stance) and pitch `LowerTorso + UpperTorso` forward **`32°–42°`** in `Idle`, `Chase_Loop`, `Brake`, and Guard bookends so `Head Y` lands squarely in **`10.5–12.8 studs` (Stage2) / `11.2–13.8 studs` (Stage5)**.
2. **BIG, Exaggerated Monster-Hunter Arm & Torso Motion (`모션은 크게크게`)**:
   - **NO timid, cramped boxing jabs!** Every punch and claw swipe MUST read clearly from an isometric third-person camera at `25–35` studs away:
     - **Big Telegraph Windup**: Pull the striking arm **far back and high** behind the shoulder (`Hand Y ≈ 12.5–15.5 studs`), rotating `LowerTorso + UpperTorso` **`40°–60°`** away from the target so the silhouette dramatically opens up before impact.
     - **Explosive Forward-Downward Strike Lunge**: Take a **deep front-to-back lunge stride** (`3.5–5.2 studs` Z separation, keeping legs narrow in X), pitch torso forward **`45°–55°`**, whip the torso **`80°–120°`** into the strike, and **extend the full arm steeply downward (`35°–50°` below horizontal)** so the fist/claw sweeps cleanly through **`Y = 4.5–6.5 studs` (Stage2) / `5.0–7.2 studs` (Stage5)** at `HitStart..HitEnd`!
     - **Big Sweeping Follow-Through**: Carry the arm well past the centerline with heavy beast momentum before recovering smoothly into the hunched guard.
3. **Zero Ground Penetration (`Y >= 0`) & Zero Root XZ Drift**:
   - Keep `HumanoidRootPart` XZ translation strictly `0`.
   - Verify at **120 Hz** on `Stage2/Boss` and `Stage5/Boss` that minimum vertex/bone height stays strictly **`>= 0`**.

---

## 5. Target Clip Catalog (11 Clips + 2 Legacy Mirrors)

Preserve all exact durations, exact Keyframe Markers, `HasARD = true`, and unbroken `OneTwo`/`OneTwoSlam` combo flow:

| # | Exact Clip Name | Target Duration | Mirror Slot | Midpoint Posture & Big Sweeping Motion Direction | Mandatory Keyframe Markers (sec) |
|---|---|---|---|---|---|
| 1 | `Boss_AshWyvern_Idle` | **`1.80s–2.20s`** *(seamless loop)* | — | Heavy midpoint beast-brawler idle: narrow forward-tracking legs (`X <= 4.2`), knees bent `28°–34°`, torso hunched `32°–40°` (`Head Y ≈ 10.5–12.8`), big expressive chest heave & menacing arm sway at mid-guard height. | — *(looped)* |
| 2 | `Boss_Common_Chase_Loop` | **`0.88s`** *(seamless 2-stomp loop)* | `Boss_AshWyvern_Walk` (mirror ID) | Aggressive leaning predator charge-stomp: maintain **`34°–42°` forward hunch** (`Head Y ≈ 10.5–12.8`) with narrow forward-tracking high-knee stomps ('쿵쿵') and **big, powerful arm swings** (NOT tiny jog arms). | `Footstep` (L stomp), `Footstep` (R stomp) |
| 3 | `Boss_Common_Brake` | **`0.45s–0.55s`** | — | Heavy skidding brace from `Chase_Loop` directly into the midpoint hunched `Idle` guard (`32°–40°` lean, narrow staggered legs, big arm counter-balance). | `Footstep` (`0.12`) |
| 4 | `Boss_Common_Basic_Jab` | **`0.72s`** | — | Big heavy beast straight-punch (NOT a tiny jab): pull left shoulder/fist far back (`40°` coil) → deep forward-Z lunge (`45°–52°` torso lean) → **full-extension steep downward left haymaker/straight** driving fist from high windup (`>= 12.5`) straight down through **`Y = 4.5–6.5 studs`** → recoil to hunched guard. | `Telegraph` (`0.08`), `HitStart` (`0.30`), `HitEnd` (`0.44`) |
| 5 | `Boss_Common_Basic_RightCross` | **`0.92s`** | — | Big power cross: huge right torso/shoulder coil (`50°–60°`) pulling right fist high & far back → explosive forward-Z lunge (`48°–55°` lean) and **full-arm downward-driving right cross** smashing through **`Y = 4.5–6.5 studs`** with big follow-through across body → recover to hunched guard. | `Telegraph` (`0.10`), `HitStart` (`0.38`), `HitEnd` (`0.54`) |
| 6 | `Boss_Common_Basic_LeftHook` | **`1.15s`** | — | Giant sweeping beast hook: swing left arm wide & back (`55°` torso coil) → step forward-Z into a **massive wide-arc downward-angled left hook** ripping across **`Y = 4.5–6.5 studs`** with huge follow-through → recover to hunched guard. | `Telegraph` (`0.12`), `HitStart` (`0.46`), `HitEnd` (`0.64`) |
| 7 | `Boss_Common_Basic_OneTwo` | **`1.55s`** | — | Unbroken big-arc 1-2 chain (zero neutral reset): big downward left straight (`Y = 4.5–6.5`, `0.30–0.42s`) → ride torso twist directly into a **massive full-body downward right cross (`Y = 4.5–6.5`, `0.78–0.94s`)** with deep forward-Z lunge → recover to hunched guard. | `Telegraph` (`0.08`), `HitStart` (`0.30`), `HitEnd` (`0.42`), `HitStart` (`0.78`), `HitEnd` (`0.94`) |
| 8 | `Boss_Common_Basic_TwoHandSlam` | **`1.85s`** | — | Dramatic sky-high two-hand raise (`0.00–0.55s`) → explosive forward lunge slamming both fists cleanly onto **`Y = 0.6–1.5 studs` (strictly `>= 0`)** (`0.72–0.92s`) → pull smoothly back into **midpoint hunched guard (`Head Y ≈ 10.5–12.8`)**. | `Telegraph` (`0.15`), `HitStart` (`0.72`), `HitEnd` (`0.92`), `SFX` (`0.72`) |
| 9 | `Boss_Common_Basic_OneTwoSlam` | **`2.75s`** | — | Unbroken big-arc 3-hit brawling chain: ① big downward left straight (`Y = 4.5–6.5`, `0.28–0.40s`) → ② huge sweeping downward right hook (`Y = 4.5–6.5`, `0.72–0.86s`) → ③ swing both arms sky-high from follow-through (`0.95–1.38s`) → ④ crushing two-hand ground slam (`Y = 0.6–1.5`, `1.55–1.75s`, strictly `>= 0`) → ⑤ recover to **midpoint hunched guard**. | `Telegraph` (`0.08`), `HitStart` (`0.28`), `HitEnd` (`0.40`), `HitStart` (`0.72`), `HitEnd` (`0.86`), `Telegraph` (`0.95`), `HitStart` (`1.55`), `HitEnd` (`1.75`), `SFX` (`1.55`) |
| 10 | `Boss_Common_Swipe_Left` | **`2.55s`** | `Boss_AshWyvern_ClawSwipe_01` (mirror ID) | Huge Monster-Hunter beast claw sweep: big coiled windup pulling left claw high & far back (`0.00–1.05s`) → deep forward-Z lunge (`48°–55°` lean) and **massive 130° full-arm downward claw arc** tearing across **`Y = 4.5–6.5 studs`** (`1.15–1.35s`) → big follow-through into hunched guard. | `Telegraph` (`0.15`), `HitStart` (`1.15`), `HitEnd` (`1.35`), `SFX` (`1.15`) |
| 11 | `Boss_Common_Swipe_Right` | **`2.55s`** | — | Mirrored huge Monster-Hunter right claw sweep: big coiled windup pulling right claw high & far back (`0.00–1.05s`) → deep forward-Z lunge (`48°–55°` lean) and **massive 130° full-arm downward right claw arc** tearing across **`Y = 4.5–6.5 studs`** (`1.15–1.35s`) → big follow-through into hunched guard. | `Telegraph` (`0.15`), `HitStart` (`1.15`), `HitEnd` (`1.35`), `SFX` (`1.15`) |

## 6. Acceptance Criteria
### Automated Gate
- [ ] All 11 clips published with **`HasARD = true`**, zero root XZ drift, exact durations, and all mandatory Keyframe Markers verified via Studio readback.
- [ ] All 11 clips + 2 mirrored legacy slots (`Boss_AshWyvern_Walk`, `Boss_AshWyvern_ClawSwipe_01`) updated in `src/ReplicatedStorage/Animations/Boss.model.json`.
- [ ] Skinned boss rig readback on `Stage2/Boss` and `Stage5/Boss` confirms:
  - **Midpoint Hunched Posture**: `Head Y` in `Idle`/`Chase`/`Guard` sits in **`10.5–12.8 studs` (Stage2) / `11.2–13.8 studs` (Stage5)** (squarely between `TASK-216` `6.3` and `TASK-217` `16.4`).
  - **Narrow Non-Frog Stance + Deep Forward Stride**: Idle/Guard lateral foot X width **`<= 4.2 studs`**, while melee strikes hit **`>= 3.0 studs` front-to-back Z stride separation**.
  - **Big Downward Strikes Through Player Head Height**: Across all 6 `Basic_*` (non-slam punches) and 2 `Swipe_*` clips, windup hand height starts high (`>= 12.0 studs`) and drives steeply downward (`35°–50°`) through **`Y = 4.5–6.5 studs` (Stage2) / `5.0–7.2 studs` (Stage5)** at `HitStart..HitEnd` (NOT `9–11 studs` in empty air!).
  - **Zero Ground Penetration**: 120 Hz minimum vertex/bone height strictly **`>= 0`**.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.

### Studio / Visual QA Checklist (Pending User Playtest After Delivery)
- [ ] Fight **Stage 1/2 Boss** in Studio Playtest:
  - Confirm boss posture is right in the natural midpoint (heavy forward-leaning beast — neither flat frog sprawl nor upright human pillar).
  - Confirm punches and swipes have **big, dramatic, sweeping arcs** and visually pass right through the player's head/upper chest instead of high overhead.

## 7. Handoff Prompt (Copy & Paste)
> Select model: **`Codex (GPT-6.3 Astra)`**
```text
Read docs/tasks/TASK-218.md and docs/ASSET_SPEC.md (§1–§2) and execute strictly within Scope & Files.
Do NOT modify Boss_Pen_Idle, Boss_Pen_Walk, Boss_Gym_*, Boss_Common_LeapSlam, Boss_Common_HeavySlam, CC clips, Luau scripts, or .xlsx tables.
Do NOT stop to ask about relaxing targets — TASK-218 targets are explicitly calibrated to the midpoint between TASK-216 (Head Y 6.3, Hand Y 2.5) and TASK-217 (Head Y 16.4, Hand Y 10.0) at prefab scale:
Re-author and republish the 11 boss combat animations listed in TASK-218 (Boss_AshWyvern_Idle, Boss_Common_Chase_Loop, Boss_Common_Brake, 6 Boss_Common_Basic_*, 2 Boss_Common_Swipe_*) WITH AnimationRigData (HasARD = true), zero root XZ drift, zero ground penetration below Y = 0 at 120 Hz, and exact Keyframe Markers:
- Midpoint hunched beast posture (NO frog-splayed legs, NO upright human pillar):
  * Keep Idle/Guard lateral foot X width narrow (<= 4.2 studs, UpperLeg abduction <= 12°, knees tracking forward bent 28°–36°).
  * Pitch LowerTorso + UpperTorso forward 32°–42° in Idle/Chase/Guard so Head Y lands squarely in 10.5–12.8 studs (Stage2) / 11.2–13.8 studs (Stage5).
- BIG, exaggerated, sweeping Monster-Hunter-style attacks driving down to player head height:
  * Eliminate tiny cramped boxing pokes! Pull the striking arm far back and high on windup (Hand Y >= 12.0 studs, 40°–60° torso coil), take a deep front-to-back lunge stride (>= 3.0 studs Z separation while keeping X narrow), pitch torso 45°–55° forward into the strike, and extend the full arm steeply downward (35°–50° below horizontal) with a wide sweeping follow-through so the striking fist/claw passes cleanly through Hand Y = 4.5–6.5 studs (Stage2) / 5.0–7.2 studs (Stage5) at HitStart..HitEnd!
  * Keep TwoHandSlam / OneTwoSlam ground slams impacting cleanly at Y = 0.6–1.5 studs (>= 0) and recovering smoothly to the midpoint hunched guard.
  * Preserve unbroken OneTwo / OneTwoSlam combo chaining with zero neutral resets.
Ensure no stale LocalMonsterKFS copies shadow the new cloud clips. Update src/ReplicatedStorage/Animations/Boss.model.json (including mirrored Boss_AshWyvern_Walk and Boss_AshWyvern_ClawSwipe_01), report measured Head Y (Idle/Chase/Guard/Strike), Idle/Guard lateral foot X width, striking Hand Y (windup -> HitStart..HitEnd), downward strike angle, front-to-back Z stride separation, and 120 Hz min Y on Stage2/Boss and Stage5/Boss, and run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
On completion, update Status in docs/tasks/TASK-218.md to DONE and report the 11 published AssetIds, readback measurements, changed files, and verify.ps1 totals concisely.
```
