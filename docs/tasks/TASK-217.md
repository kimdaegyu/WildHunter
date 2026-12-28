# TASK-217: Natural Bipedal Combat Stance & Diagonal Top-Down Strikes (Player Head / Upper-Torso Impact)

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(per `AGENTS.md`: 3D animation authoring, `AnimationRigData` publishing, and Studio rig verification)*
- **Fallback Escalation**: Coordinate with Antigravity (`Gemini Neon`) if runtime blending or hitbox alignment requires code adjustments.
- **Status**: DONE
- **Approved height adjustment**: The user prioritized natural anatomy at the original 20-stud prefab scale. The original head, guard and non-slam contact heights below are superseded. Punches and swipes pass above a standard player's head. Runtime scale and hitboxes are unchanged.
- **Cloud readback**: All 11 clips retained AnimationRigData, exact markers and durations, and zero root XZ translation. Both legacy mirrors matched. No matching LocalMonsterKFS overrides were found.
- **Stage2 / Stage5**: Idle Head Y 16.33–16.52 / 17.46–17.70, Chase 15.73–16.45 / 16.81–17.60, Guard 16.39 / 17.54. Guard foot width 3.28 / 3.44. Strike Z separation 3.14–4.50 / 3.45–4.93. At 120 Hz, minimum skinned body vertex or bone Y was +0.0248 / +0.0739.
- **Contacts**: Windup-to-hit angles 22.0°–27.4° downward. Non-slam Hand Y 9.23–10.40 / 10.25–11.48. Both slams 1.05–1.16 / 1.40–1.43. Full verification passed 1,094/1,094 tests in 115 files. Stage 1/2 visual playtest remains pending.
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Relax the overly low, wide-splayed frog-crouch posture from `TASK-216` across all **11 boss combat clips** into a **natural, athletic bipedal brawler stance** (narrower shoulder-width leg stance, moderate forward torso lean, head reachable by player greatsword swings), and aim all punches and claw swipes on a **natural diagonal top-down trajectory (`위에서 아래로 뻗는 동작`)** into **player head / upper-torso height (`Y = 3.5–5.2 studs`)**.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Animations/Boss.model.json` *(update published Roblox `AnimationId`s for the 11 clips below + 2 mirrored legacy slots: `Boss_AshWyvern_Walk` and `Boss_AshWyvern_ClawSwipe_01`)*

### Out of Scope (Do NOT touch)
- Do NOT modify `Boss_Pen_Idle`, `Boss_Pen_Walk`, `Boss_Gym_*`, `Boss_Common_LeapSlam`, `Boss_Common_HeavySlam`, or CC clips (`Knockdown`, `Stun`, `PartBreak`, `HitFlinch`, `Boss_102_*`).
- Do NOT modify any Luau gameplay/adapter scripts (`DungeonRuntimeAdapter.luau`, `BossPoseRules.luau`, `BossMultiStageRules.luau`) or `.xlsx` data sheets.
- Do NOT remove `"$ignoreUnknownInstances": true` in `default.project.json` or remap `ServerStorage.Prefabs`.

## 3. Reference
- `docs/ASSET_SPEC.md` *(§1 Boss Rig Standard — `HumanoidRigDescription` + `HasARD = true`, §2 Keyframe Markers)*
- `docs/tasks/TASK-215.md` & `docs/tasks/TASK-216.md` *(preserve all exact durations, mandatory Keyframe Markers, `HasARD = true`, front-to-back footwork, and unbroken `OneTwo` / `OneTwoSlam` combo chaining)*
- `src/ReplicatedStorage/Animations/Boss.model.json` *(target registry)*

## 4. Playtest Diagnosis & Quantitative Sweet-Spot Targets
### Problem Observed in Studio Playtest (`TASK-216` Screenshot)
1. **Too Low / Almost Horizontal Torso**: Pitching the torso `42°–65°` forward on top of the beast rig's bulky anatomy made the boss look almost horizontal (like a push-up / quadrupedal sprawl) with `Head Y ≈ 6.2–6.5 studs`.
2. **Unnaturally Wide Frog-Splayed Legs**: Bending knees deeply (`35°–45°`) and splaying thighs wide laterally made the boss look permanently stuck in an awkward sumo/frog squat.
3. **Strikes Aimed Too Low**: Driving punches down to `Y = 1.98–3.27 studs` forced the entire upper body to collapse toward the floor on every jab/cross.

### Target Quantitative Envelope (Measured on `Stage2/Boss` & `Stage5/Boss` at prefab scale, ground `Y = 0`)
1. **Natural Bipedal Athletic Stance (`Idle`, `Chase_Loop`, `Brake`, Attack Guard Bookends)**:
   - **Narrow, Natural Leg Stance (NO frog/sumo sprawl)**: Keep feet at **natural shoulder-width** with minimal outward hip splay (`UpperLeg` lateral abduction **`<= 10°`**, toes/knees tracking forward). Keep Idle/Guard **lateral foot X separation compact (`~2.0–3.4 studs`)** — use front-to-back Z stride for athleticism, NOT wide lateral leg spreading!
   - **Moderate Knee Flex**: Relax knees to **`15°–25°`** athletic bend (NOT `35°–45°` deep frog squat).
   - **Moderate Forward Torso Lean**: Relax combined `LowerTorso + UpperTorso` forward pitch to **`18°–28°`** (intimidating bipedal heavyweight-boxer / werewolf brawler silhouette — clearly standing on two legs, NOT crawling!).
   - **Head Height Target**: **`7.0–8.5 studs`** in `Idle`, `Chase_Loop`, and Attack Guard bookends (dipping naturally to **`6.5–7.8 studs`** during melee strike lunges) so the boss looks upright and natural while a `5.2`-stud player's greatsword arc still visibly reaches the boss's head.
   - **Compact Guard Arms**: Hold fists/elbows naturally tucked near chest/ribcage height (**`Y ≈ 5.5–7.2 studs`**) in `Idle` / Guard — NOT dangling wide out to the sides like a crab.
2. **Diagonal Top-Down Strike Trajectory (`위에서 아래로 뻗는 타격`) — Player Head / Upper-Torso Zone**:
   - **Player Target Zone**: Player head is `Y ≈ 4.2–5.2 studs`, upper torso is `Y ≈ 3.2–4.2 studs`.
   - **Torso & Leg Mechanics During Strikes**: Lean moderately forward (**`24°–36°` combined torso pitch**, lead knee **`28°–40°`**) with a **clean front-to-back athletic boxer lunge** (narrow lateral width, clear front-to-back Z separation `>= 2.0 studs`).
   - **Arm Trajectory (`위 → 아래`)**: Chamber/wind up the striking fist at shoulder/chest height (**`Y ≈ 6.0–7.8 studs`**) and **extend the arm diagonally downward (`20°–35°` below horizontal)** so the striking fist/claw drives directly through **player head & upper-torso height (`Y = 3.5–5.2 studs`, sweet spot `~4.0–4.8 studs`)** at `HitStart..HitEnd`!
   - **Ground Slams (`TwoHandSlam`, `OneTwoSlam` final hit)**: Still slam both fists cleanly to ground impact (**`Y = 0.5–1.5 studs`**, strictly `>= 0`) with an athletic forward lunge/bend, then rise smoothly back into the natural bipedal guard (`Head Y ≈ 7.0–8.5 studs`).
3. **Zero Ground Penetration (`Y >= 0`) & Zero Root XZ Drift**:
   - Keep `HumanoidRootPart` XZ translation strictly `0`.
   - Verify at **120 Hz** on `Stage2/Boss` and `Stage5/Boss` that minimum vertex/bone height stays strictly **`>= 0`**.

---

## 5. Target Clip Catalog (11 Clips + 2 Legacy Mirrors)

Preserve all exact durations, exact Keyframe Markers, `HasARD = true`, front-to-back footwork, and unbroken `OneTwo`/`OneTwoSlam` combo flow while applying the **natural bipedal stance & diagonal top-down player-head strikes**:

| # | Exact Clip Name | Target Duration | Mirror Slot | Natural Bipedal Posture & Diagonal Strike Direction | Mandatory Keyframe Markers (sec) |
|---|---|---|---|---|---|
| 1 | `Boss_AshWyvern_Idle` | **`1.80s–2.20s`** *(seamless loop)* | — | Natural bipedal brawler idle: shoulder-width feet (narrow, non-splayed), knees softly bent `15°–22°`, torso leaned forward `18°–26°`, arms tucked in athletic boxing/beast guard (`Y ≈ 5.5–7.2`), heavy chest breathing, head at **`7.0–8.5 studs`** glaring forward. | — *(looped)* |
| 2 | `Boss_Common_Chase_Loop` | **`0.88s`** *(seamless 2-stomp loop)* | `Boss_AshWyvern_Walk` (mirror ID) | Heavy bipedal predator stride: maintain **`20°–28°` forward lean** and natural narrow leg track (knees tracking forward, NO wide frog waddle), heavy high-knee stomps ('쿵쿵'), rhythmic arm pump, head at **`7.0–8.5 studs`**. | `Footstep` (L stomp), `Footstep` (R stomp) |
| 3 | `Boss_Common_Brake` | **`0.45s–0.55s`** | — | Heavy bipedal skid stop from `Chase_Loop` straight into the natural bipedal `Idle` guard (`18°–26°` forward lean, shoulder-width staggered feet, zero crouch pop). | `Footstep` (`0.12`) |
| 4 | `Boss_Common_Basic_Jab` | **`0.72s`** | — | Bipedal guard → step left foot forward in a clean front-to-back boxer lunge (`24°–32°` torso lean, narrow lateral stance) → **punch left fist diagonally downward from shoulder (`Y ≈ 6.2–7.2`) into player head height (`Y = 3.6–5.2 studs`)** with crisp torso twist → retract to bipedal guard. | `Telegraph` (`0.08`), `HitStart` (`0.30`), `HitEnd` (`0.44`) |
| 5 | `Boss_Common_Basic_RightCross` | **`0.92s`** | — | Bipedal guard → coil right shoulder/hip back on bent rear leg → step left foot forward, pivot right rear hip/foot (`26°–35°` torso lean) and **drive right fist diagonally downward from high chamber into player head/upper-chest (`Y = 3.5–5.0 studs`)** → return to bipedal guard. | `Telegraph` (`0.10`), `HitStart` (`0.38`), `HitEnd` (`0.54`) |
| 6 | `Boss_Common_Basic_LeftHook` | **`1.15s`** | — | Bipedal guard → load left hip → pivot & step cleanly into a **heavy sweeping left hook angled slightly downward** from shoulder height across **player head/upper-chest (`Y = 3.6–5.2 studs`)** → return to bipedal guard. | `Telegraph` (`0.12`), `HitStart` (`0.46`), `HitEnd` (`0.64`) |
| 7 | `Boss_Common_Basic_OneTwo` | **`1.55s`** | — | Unbroken bipedal 1-2 combo (zero neutral reset): diagonal top-down left jab (`Y = 3.6–5.2`, `0.30–0.42s`) → immediately pivot hips/rear foot in athletic stance (`26°–35°` lean) into a heavy **diagonal top-down right cross (`Y = 3.5–5.0`, `0.78–0.94s`)** → recover to bipedal guard. | `Telegraph` (`0.08`), `HitStart` (`0.30`), `HitEnd` (`0.42`), `HitStart` (`0.78`), `HitEnd` (`0.94`) |
| 8 | `Boss_Common_Basic_TwoHandSlam` | **`1.85s`** | — | Bipedal guard → rear-leg brace & high overhead two-hand raise (`0.00–0.55s`) → athletic forward lunge/bend slamming both fists cleanly onto **`Y = 0.5–1.5 studs` (strictly `>= 0`)** (`0.72–0.92s`) → rise smoothly back into **natural bipedal guard (`Head Y ≈ 7.0–8.5`)**. | `Telegraph` (`0.15`), `HitStart` (`0.72`), `HitEnd` (`0.92`), `SFX` (`0.72`) |
| 9 | `Boss_Common_Basic_OneTwoSlam` | **`2.75s`** | — | Unbroken bipedal 3-hit combo: ① diagonal top-down left jab (`Y = 3.6–5.2`, `0.28–0.40s`) → ② diagonal sweeping right cross/hook (`Y = 3.5–5.0`, `0.72–0.86s`) → ③ swing both arms high overhead from follow-through (`0.95–1.38s`) → ④ athletic forward-lunge two-hand ground slam (`Y = 0.5–1.5`, `1.55–1.75s`, strictly `>= 0`) → ⑤ rise smoothly into **natural bipedal guard**. | `Telegraph` (`0.08`), `HitStart` (`0.28`), `HitEnd` (`0.40`), `HitStart` (`0.72`), `HitEnd` (`0.86`), `Telegraph` (`0.95`), `HitStart` (`1.55`), `HitEnd` (`1.75`), `SFX` (`1.55`) |
| 10 | `Boss_Common_Swipe_Left` | **`2.55s`** | `Boss_AshWyvern_ClawSwipe_01` (mirror ID) | Athletic bipedal windup coiling onto back-left leg (`0.00–1.05s`, shoulder-high raised left claw) → step right foot forward in a clean lunge (`28°–36°` torso lean, narrow lateral stance) and rip a **heavy downward-diagonal claw sweep** across **player head/upper-torso (`Y = 3.5–5.2 studs`)** (`1.15–1.35s`) → recover to bipedal guard. | `Telegraph` (`0.15`), `HitStart` (`1.15`), `HitEnd` (`1.35`), `SFX` (`1.15`) |
| 11 | `Boss_Common_Swipe_Right` | **`2.55s`** | — | Mirrored athletic bipedal windup coiling onto back-right leg (`0.00–1.05s`, shoulder-high raised right claw) → step left foot forward in a clean lunge (`28°–36°` torso lean, narrow lateral stance) and rip a **heavy downward-diagonal right claw sweep** across **player head/upper-torso (`Y = 3.5–5.2 studs`)** (`1.15–1.35s`) → recover to bipedal guard. | `Telegraph` (`0.15`), `HitStart` (`1.15`), `HitEnd` (`1.35`), `SFX` (`1.15`) |

## 6. Acceptance Criteria
### Automated Gate
- [ ] All 11 clips published with **`HasARD = true`**, zero root XZ drift, exact durations, and all mandatory Keyframe Markers verified via Studio readback.
- [ ] All 11 clips + 2 mirrored legacy slots (`Boss_AshWyvern_Walk`, `Boss_AshWyvern_ClawSwipe_01`) updated in `src/ReplicatedStorage/Animations/Boss.model.json`.
- [ ] Skinned boss rig readback on `Stage2/Boss` and `Stage5/Boss` confirms:
  - **Relaxed Natural Bipedal Posture**: `Head` / `HeadBase` height in `Idle`, `Chase_Loop`, and Attack Guard bookends sits in **`7.0–8.5 studs`** (clearly taller and more natural than `TASK-216`'s `6.2–6.5 studs` frog sprawl, while still leaned forward enough for player sword swings to hit the head).
  - **Narrow Natural Stance Width**: Idle/Guard lateral foot X separation is compact (`<= 3.6 studs`, no frog/sumo splay), while strike lunges retain clear **front-to-back Z foot separation (`>= 2.0 studs`)**.
  - **Diagonal Top-Down Strike Trajectory**: Across all 6 `Basic_*` (non-slam punches) and 2 `Swipe_*` clips, striking hand starts clearly higher at windup (`>= 5.8 studs`) and sweeps diagonally downward into **player head / upper-torso height (`Y = 3.5–5.2 studs`)** at `HitStart..HitEnd`.
  - **Zero Ground Penetration**: 120 Hz minimum vertex/bone height strictly **`>= 0`**.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.

### Studio / Visual QA Checklist (Pending User Playtest After Delivery)
- [ ] Fight **Stage 1/2 Boss** in Studio Playtest:
  - Confirm the boss stands in a natural, intimidating bipedal brawler stance (no wide frog-splayed legs or horizontal crawling posture).
  - Confirm player sword swings still naturally reach the boss's head.
  - Confirm boss punches and swipes clearly travel slightly downward (`위 → 아래`) into the player's head/upper chest.

## 7. Handoff Prompt (Copy & Paste)
> Select model: **`Codex (GPT-6.3 Astra)`**
```text
Read docs/tasks/TASK-217.md and docs/ASSET_SPEC.md (§1–§2) and execute strictly within Scope & Files.
Do NOT modify Boss_Pen_Idle, Boss_Pen_Walk, Boss_Gym_*, Boss_Common_LeapSlam, Boss_Common_HeavySlam, CC clips, Luau scripts, or .xlsx tables.
Re-author and republish the 11 boss combat animations listed in TASK-217 (Boss_AshWyvern_Idle, Boss_Common_Chase_Loop, Boss_Common_Brake, 6 Boss_Common_Basic_*, 2 Boss_Common_Swipe_*) WITH AnimationRigData (HasARD = true), zero root XZ drift, zero ground penetration below Y = 0 at 120 Hz, and exact Keyframe Markers:
- Relax the overly low horizontal crouch and wide frog-splayed legs from TASK-216 into a natural bipedal athletic brawler stance:
  * Narrow shoulder-width feet (UpperLeg lateral splay <= 10°, Idle/Guard lateral foot X separation <= 3.6 studs, knees bent moderately 15°–25°).
  * Moderate forward torso lean (18°–28° in Idle/Chase/Guard; 24°–36° during strikes) bringing Head Y to 7.0–8.5 studs (dipping to 6.5–7.8 studs on strike lunges) so the boss looks upright and natural while player sword swings still reach its head.
  * Tucked boxing/beast guard arms (Y ≈ 5.5–7.2 studs) instead of wide crab arms.
- Diagonal top-down strikes (위에서 아래로 뻗는 타격) aimed at player head / upper-torso height:
  * On all punches (Jab, RightCross, LeftHook, OneTwo, OneTwoSlam punches) and claw swipes (Swipe_Left, Swipe_Right), start the striking hand higher at windup (>= 5.8 studs) and extend diagonally downward (20°–35° below horizontal) so the fist/claw sweeps cleanly through Y = 3.5–5.2 studs at HitStart..HitEnd.
  * Keep TwoHandSlam / OneTwoSlam ground slams impacting cleanly at Y = 0.5–1.5 studs (>= 0) and recovering smoothly to the natural bipedal guard.
- Preserve front-to-back athletic stride separation (>= 2.0 studs on strikes) and unbroken OneTwo/OneTwoSlam combo chaining with zero neutral resets.
Ensure no stale LocalMonsterKFS copies shadow the new cloud clips. Update src/ReplicatedStorage/Animations/Boss.model.json (including mirrored Boss_AshWyvern_Walk and Boss_AshWyvern_ClawSwipe_01), report measured Head Y (Idle/Chase/Guard), Idle/Guard lateral foot X width, striking Hand Y (windup -> HitStart..HitEnd), front-to-back stride separation, and 120 Hz min Y on Stage2/Boss and Stage5/Boss, and run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
On completion, update Status in docs/tasks/TASK-217.md to DONE and report the 11 published AssetIds, readback measurements, changed files, and verify.ps1 totals concisely.
```
