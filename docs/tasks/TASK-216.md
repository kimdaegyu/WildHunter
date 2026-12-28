# TASK-216: Low-Hunched Predator Posture & Downward-Aimed Boss Strikes (Player-Height Impact)

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(per `AGENTS.md`: 3D animation authoring, `AnimationRigData` publishing, and Studio rig verification)*
- **Fallback Escalation**: Coordinate with Antigravity (`Gemini Neon`) if runtime grounding or hitbox alignment requires code adjustments.
- **Status**: DONE
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Lower the boss's combat posture across **Idle, Walk/Brake, and all 8 Melee Attack clips (11 clips total)** into a deep forward-hunched beast stance (`head ~4.0–6.5 studs` per `docs/ASSET_SPEC.md §6.2` so players can hit the boss's head), and aim all punches and claw swipes **sharply downward through player head/torso height (`Y = 1.5–4.5 studs`)** instead of swinging horizontally through empty air above the player's head.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Animations/Boss.model.json` *(update published Roblox `AnimationId`s for the 11 clips below + 2 mirrored legacy slots: `Boss_AshWyvern_Walk` and `Boss_AshWyvern_ClawSwipe_01`)*

### Out of Scope (Do NOT touch)
- Do NOT modify `Boss_Pen_Idle`, `Boss_Pen_Walk`, `Boss_Gym_*`, `Boss_Common_LeapSlam`, or CC clips (`Knockdown`, `Stun`, `PartBreak`, `HitFlinch`, `Boss_102_*`).
- Do NOT modify any Luau gameplay/adapter scripts (`DungeonRuntimeAdapter.luau`, `BossPoseRules.luau`, `BossMultiStageRules.luau`) or `.xlsx` data sheets.
- Do NOT remove `"$ignoreUnknownInstances": true` in `default.project.json` or remap `ServerStorage.Prefabs`.

## 3. Reference
- `docs/ASSET_SPEC.md` *(§1 Boss Rig Standard — `HumanoidRigDescription` + `HasARD = true`, §2 Keyframe Markers, §6.2 `Boss_<Id>_Idle`: **"hunched forward, head 3.5–6.5 studs"**)*
- `docs/tasks/TASK-214.md` & `docs/tasks/TASK-215.md` *(preserve all TASK-215 lower-body footwork, hip rotation, combo chaining, exact durations, and exact Keyframe Markers)*
- `src/ReplicatedStorage/Animations/Boss.model.json` *(target registry)*

## 4. Problem Diagnosis & Quantitative Height Targets (Player vs Boss Scale)
- **Player Character Height**: `~5.0–5.5 studs` (`torso Y ≈ 2.0–3.8 studs`, `head Y ≈ 4.2–5.2 studs`).
- **Current Issue Observed in Studio Playtest**: Boss stands too upright (`head ~10–13 studs` unreachable by melee) and punches horizontally at boss chest height (`Y ≈ 8–10 studs`), visibly swinging over the player's head while damage registers below.
- **Target Quantitative Envelope (Measured on `Stage2/Boss` & `Stage5/Boss` at prefab scale, ground `Y = 0`)**:
  1. **Unified Deep Forward-Hunched Combat Stance (Idle, Walk, Brake, Attack Bookends)**:
     - Bend knees deeply (**`30°–45°`**) and drop pelvis (`LowerTorso`) lower to bring the center of mass closer to the player.
     - Pitch `LowerTorso` + `UpperTorso` aggressively forward (**`42°–55°` combined forward hunch**, gorilla/Rajang/werewolf predator silhouette), tilting the neck/head slightly up to glare forward at the player.
     - **Head Height Target**: Bring `Head` / `HeadBase` down into the **`4.0–6.8 studs`** range (matching `ASSET_SPEC.md §6.2` `3.5–6.5 studs` intent) so players' sword swings visually connect with the boss's head!
  2. **Downward-Aimed Melee Strike Zone (`HitStart`..`HitEnd`)**:
     - On every punch (`Jab`, `RightCross`, `LeftHook`, `OneTwo`) and claw swipe (`Swipe_Left`, `Swipe_Right`), pitch the torso even further forward (**`50°–65°`**) into the front-foot lunge (front knee **`45°–65°`**) and angle the striking shoulder/arm **sharply downward (`35°–55°` below horizontal)**.
     - **Striking Fist/Hand Height Target at `HitStart..HitEnd`**: **`Y = 1.5–4.5 studs`** above `Y = 0` (directly sweeping through the player's torso & head — NEVER swinging at `Y > 6.0 studs` in empty air!).
  3. **Zero Ground Penetration (`Y >= 0`) & Zero Root XZ Drift**:
     - Keep `HumanoidRootPart` XZ translation strictly `0`.
     - Verify at **120 Hz** on `Stage2/Boss` and `Stage5/Boss` that minimum vertex/bone height (head, fists, elbows, knees, feet) stays strictly **`>= 0`** (target `+0.03` to `+0.50` studs clearance during lowest crouch/slam frames).

---

## 5. Target Clip Catalog (11 Clips + 2 Legacy Mirrors)

Preserve all `TASK-215` strengths (**active front-to-back lower-body footwork, rear-foot pivot, hip rotation, unbroken `OneTwo`/`OneTwoSlam` combo chaining, exact durations, exact markers, `HasARD = true`**) while applying the **low forward-hunched posture & downward strike trajectory**:

| # | Exact Clip Name | Target Duration | Mirror Slot | Posture & Strike Height Direction | Mandatory Keyframe Markers (sec) |
|---|---|---|---|---|---|
| 1 | `Boss_AshWyvern_Idle` | **`1.80s–2.20s`** *(seamless loop)* | — | Deep forward-hunched predator combat idle: knees bent `32°–42°`, torso hunched forward `42°–52°`, arms hanging low/wide like a gorilla/beast ready to pounce, heavy chest breathing heave, head low and forward (`~4.0–6.8 studs`). Matches attack guard bookends cleanly. | — *(looped)* |
| 2 | `Boss_Common_Chase_Loop` | **`0.88s`** *(seamless 2-stomp loop)* | `Boss_AshWyvern_Walk` (mirror ID) | Deep forward-hunched giant stomp: maintain **`42°–52°` forward torso hunch** and bent knees throughout while lifting knees high and stomping straight down ('쿵쿵'), heavy low-hanging arms swinging wide, head looming low over the player (`~4.0–6.8 studs`). | `Footstep` (L stomp), `Footstep` (R stomp) |
| 3 | `Boss_Common_Brake` | **`0.45s–0.55s`** | — | Heavy low-crouched skid stop from `Chase_Loop` directly into the low forward-hunched `Idle` guard (`42°–52°` forward pitch, bent knees, zero upright pop). | `Footstep` (`0.12`) |
| 4 | `Boss_Common_Basic_Jab` | **`0.72s`** | — | Low hunched guard → step left foot forward into deep bent-knee lunge (`50°–60°` forward torso hunch) → **steep downward-angled left punch** driving fist through **`Y = 1.8–4.2 studs`** (player head/chest) with torso twist → recoil to low hunched guard. | `Telegraph` (`0.08`), `HitStart` (`0.30`), `HitEnd` (`0.44`) |
| 5 | `Boss_Common_Basic_RightCross` | **`0.92s`** | — | Low hunched guard → coil torso/hips right on bent rear leg → step left foot forward, pivot right hip/foot, hunch deeply (`52°–62°`) and **hammer/drive right fist sharply downward** through **`Y = 1.6–4.0 studs`** → return to low hunched guard. | `Telegraph` (`0.10`), `HitStart` (`0.38`), `HitEnd` (`0.54`) |
| 6 | `Boss_Common_Basic_LeftHook` | **`1.15s`** | — | Low hunched guard → load left hip low → pivot & step into a **low, hunched-over sweeping beast hook** that arcs horizontally-and-downward right through **`Y = 1.6–4.0 studs`** (swatting the player at ground level) → return to low hunched guard. | `Telegraph` (`0.12`), `HitStart` (`0.46`), `HitEnd` (`0.64`) |
| 7 | `Boss_Common_Basic_OneTwo` | **`1.55s`** | — | Unbroken low-hunched 1-2 chain (zero neutral/upright reset): downward-angled left jab (`Y ≈ 1.8–4.2`, `0.30–0.42s`) → directly pivot hips/feet while staying hunched low (`52°–62°`) into a heavy **downward-driving right cross (`Y ≈ 1.6–4.0`, `0.78–0.94s`)** → recover into low hunched guard. | `Telegraph` (`0.08`), `HitStart` (`0.30`), `HitEnd` (`0.42`), `HitStart` (`0.78`), `HitEnd` (`0.94`) |
| 8 | `Boss_Common_Basic_TwoHandSlam` | **`1.85s`** | — | Low hunched guard → brief back-arched overhead raise (`0.00–0.55s`) → lunge forward into deep knee-bent crouch (`65°–80°`) slamming both fists cleanly onto **`Y = 0.2–1.2 studs` (strictly `>= 0`)** (`0.72–0.92s`) → pull back into **low hunched guard** (never upright). | `Telegraph` (`0.15`), `HitStart` (`0.72`), `HitEnd` (`0.92`), `SFX` (`0.72`) |
| 9 | `Boss_Common_Basic_OneTwoSlam` | **`2.75s`** | — | Unbroken low-hunched 3-hit chain: ① downward left jab (`Y ≈ 1.8–4.2`, `0.28–0.40s`) → ② low sweeping right hook (`Y ≈ 1.6–4.0`, `0.72–0.86s`) → ③ swing both arms up from follow-through while stepping wide (`0.95–1.38s`) → ④ crushing deep knee-bent two-hand ground slam (`Y = 0.2–1.2`, `1.55–1.75s`, strictly `>= 0`) → ⑤ recover to **low hunched guard**. | `Telegraph` (`0.08`), `HitStart` (`0.28`), `HitEnd` (`0.40`), `HitStart` (`0.72`), `HitEnd` (`0.86`), `Telegraph` (`0.95`), `HitStart` (`1.55`), `HitEnd` (`1.75`), `SFX` (`1.55`) |
| 10 | `Boss_Common_Swipe_Left` | **`2.55s`** | `Boss_AshWyvern_ClawSwipe_01` (mirror ID) | Deep crouched coil onto back-left leg (`0.00–1.05s`) → step right foot far forward, hunch torso deeply (`55°–65°`) and rip a **massive low ground-skimming claw sweep** across **`Y = 1.5–3.8 studs`** (`1.15–1.35s`, 130° torso whip) → recover to low hunched guard. | `Telegraph` (`0.15`), `HitStart` (`1.15`), `HitEnd` (`1.35`), `SFX` (`1.15`) |
| 11 | `Boss_Common_Swipe_Right` | **`2.55s`** | — | Mirrored deep crouched coil onto back-right leg (`0.00–1.05s`) → step left foot far forward, hunch deeply (`55°–65°`) and rip a **massive low ground-skimming right claw sweep** across **`Y = 1.5–3.8 studs`** (`1.15–1.35s`) → recover to low hunched guard. | `Telegraph` (`0.15`), `HitStart` (`1.15`), `HitEnd` (`1.35`), `SFX` (`1.15`) |

## 6. Acceptance Criteria
### Automated Gate
- [ ] All 11 clips published with **`HasARD = true`**, zero root XZ drift, exact durations, and all mandatory Keyframe Markers verified via Studio readback.
- [ ] All 11 clips + 2 mirrored legacy slots (`Boss_AshWyvern_Walk`, `Boss_AshWyvern_ClawSwipe_01`) updated in `src/ReplicatedStorage/Animations/Boss.model.json`.
- [ ] Skinned boss rig readback on `Stage2/Boss` and `Stage5/Boss` confirms:
  - **Low Head Posture**: `Head` / `HeadBase` height during `Idle`, `Chase_Loop`, and attack guards stays clearly lowered forward (hunched `42°–55°`, visually reachable by a 5-stud player).
  - **Player-Height Strike Zone**: Striking hand/fist height at `HitStart..HitEnd` across all 6 `Basic_*` and 2 `Swipe_*` clips drops into **`Y <= 4.5 studs`** (player head/torso height, NOT `8–10 studs` overhead air).
  - **Preserved Footwork & Zero Ground Burial**: Active front-to-back foot separation (`>= 2.0` studs on melee strikes), zero combo neutral resets, and 120 Hz minimum vertex height strictly **`>= 0`** (no face/fist/knee floor clipping!).
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.

### Studio / Visual QA Checklist (Pending User Playtest After Delivery)
- [ ] Fight **Stage 1/2 Boss** in Studio Playtest:
  - Confirm boss stays hunched forward during Idle, Walk, and Attacks so the player's sword visibly reaches the boss's head.
  - Confirm boss punches and swipes clearly sweep downward into the player's head/torso instead of flying over the player's head.

## 7. Handoff Prompt (Copy & Paste)
> Select model: **`Codex (GPT-6.3 Astra)`**
```text
Read docs/tasks/TASK-216.md and docs/ASSET_SPEC.md (§1–§2, §6.2) and execute strictly within Scope & Files.
Do NOT modify Boss_Pen_Idle, Boss_Pen_Walk, Boss_Gym_*, Boss_Common_LeapSlam, CC clips, Luau scripts, or .xlsx tables.
Re-author and republish the 11 boss combat animations listed in TASK-216 (Boss_AshWyvern_Idle, Boss_Common_Chase_Loop, Boss_Common_Brake, 6 Boss_Common_Basic_*, 2 Boss_Common_Swipe_*) WITH AnimationRigData (HasARD = true), zero root XZ drift, zero ground penetration below Y = 0 at 120 Hz, and exact Keyframe Markers:
- Low forward-hunched beast posture across Idle, Walk, Brake, and all Attack bookends: bent knees (30°–45°) and deep forward torso hunch (42°–55°) bringing the boss's head low and forward so a 5-stud player can hit the boss's head (matching ASSET_SPEC §6.2).
- Downward-aimed melee strikes on all 6 Basic_* and 2 Swipe_* clips: crouch deeper (torso 50°–65° forward) and angle punches/swipes sharply downward so the striking fist/hand sweeps directly through player head/torso height (Y = 1.5–4.5 studs) at HitStart..HitEnd instead of swinging in empty air above the player's head.
- Preserve all TASK-215 lower-body footwork (front-to-back stride separation >= 2.0 studs, hip pivot) and unbroken OneTwo/OneTwoSlam combo chaining with zero neutral/upright resets.
Ensure no stale LocalMonsterKFS copies shadow the new cloud clips. Update src/ReplicatedStorage/Animations/Boss.model.json (including mirrored Boss_AshWyvern_Walk and Boss_AshWyvern_ClawSwipe_01), report measured Head height (Idle/Chase/Guard), striking Hand Y height at HitStart..HitEnd, foot separation, and 120 Hz min Y on Stage2/Boss and Stage5/Boss, and run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
On completion, update Status in docs/tasks/TASK-216.md to DONE and report the 11 published AssetIds, readback measurements, changed files, and verify.ps1 totals concisely.
```
