# TASK-301: G07 Cheat Day Food Prefabs (Burger, Pizza, Chicken), Tantrum/Belly-Slam Clip Native Verification & B13/B15 Arena Readability

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(Blender MCP / Roblox Studio MCP 3D food-prop craft for 3 high-contrast Cheat Day dishes, native `HasARD = true` Play-mode verification of `Boss_Common_Knockdown_Flail_Loop` tantrum & belly-slam/eat clip candidates on skinned `Stage13/Boss` & `Stage15/Boss`, triangular 3-food arena layout & top-down readability measurement)*
- **Fallback Escalation**: Report blockers (e.g., frozen clip with `HasARD = false`, severe floor/tail clipping on `Stage13/Boss` or `Stage15/Boss`, or Blender MCP issue) to Antigravity (`Gemini Neon`).
- **Status**: DONE
- **Pillar**: BossAction / Art

## 1. Goal (1-2 sentences)
Author 3 dedicated Cheat Day food-dish prefabs (`ServerStorage.Prefabs.GymProps.G07CheatBurger`, `G07CheatPizza`, `G07CheatChicken`) with bottom-center floor pivots and high top-down readability for **G07: Cheat Day (`음식 쟁탈전`)**, and verify native Play-mode playback (`HasARD = true`), floor-contact trims, and clip timings for tantrum (`Boss_Common_Knockdown_Flail_Loop`), belly-slam (`Boss_Common_LeapSlam` vs `Boss_Common_StompWave`), and boss-eat (`Boss_Gym_Comedy_ProteinDrink` vs `Boss_Common_Basic_TwoHandSlam`) on skinned `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`) rigs so `TASK-302` has exact measured constants.

## 2. Scope & Files
### Create / Modify (Roblox Studio Cloud Place + Delivery Record)
- **Roblox Studio Cloud Place** (`ServerStorage.Prefabs.GymProps/` — automatically mirrored to `ReplicatedStorage.Prefabs.GymProps/` by `PrefabRegistry.init()`; NEVER map into `default.project.json`):
  1. `ServerStorage.Prefabs.GymProps.G07CheatBurger` *(NEW — oversized juicy double cheeseburger with sesame bun, lettuce, melted cheddar, patty, and skewer flag on a glowing gold/red checkered diner platter)*
  2. `ServerStorage.Prefabs.GymProps.G07CheatPizza` *(NEW — oversized steaming pepperoni cheese pizza with golden crust on a brushed-metal/red-rim round pizza pan)*
  3. `ServerStorage.Prefabs.GymProps.G07CheatChicken` *(NEW — oversized crispy golden-brown fried chicken drumstick duo/platter with white bone cuff and herb garnish on a diner tray)*
- **Repo (ONLY this ticket's Delivery Record)**:
  - `docs/tasks/TASK-301.md` *(fill out `## Delivery Record` with saved place version, scale-1.0 extents & `foodScale` for all 3 dishes, recommended pickup ring radius & triangular spawn distance ratio on R=75 Glacier, native `HasARD` + `lengthSec` + `looped` + `tantrumDownwardTrim` + tail clearance for `Boss_Common_Knockdown_Flail_Loop`, belly-slam clip recommendation with measured `impactNormalized`, boss-eat clip recommendation with duration, and top-down `40°` pitch / `48°` FOV readability notes for `TASK-302`)*

### Out of Scope (Do NOT touch)
- All 12 pre-existing `ServerStorage.Prefabs.GymProps` (`EgoMirror`, `EgoMirrorShard`, `G03OverloadBarbell`, `G03WeightPlate`, `G01ProteinShaker`, `G04DisasterKettlebell`, `G06OverdriveTreadmill`, `G05PushUpMat`, `Barbell`, `Kettlebell`, `OfflineGoldDumbbell`, `PullUpBar`)
- Any Luau code under `src/` or tests under `tests/` (`TASK-302`, `TASK-303`, `TASK-304`)
- Any Excel sheets (`*.xlsx`) or localization CSV (`src/localization/WildHunter.csv`)
- `default.project.json`, `PrefabRegistry.luau`, or `Boss.model.json` *(if any target clip fails `HasARD = true` in Play mode, stop and report the blocker in `## Delivery Record` to Antigravity instead of editing `Boss.model.json`)*
- Any manual Blender editing by the user (use Blender MCP first if connected, otherwise build high-craft multi-part geometry directly via Roblox Studio MCP)

## 3. Reference
- Design & Art Direction: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 4 `G07 Cheat Day`, Section 5 `애니메이션과 모델 제작`)
- Rig & Animation Contract: `docs/ASSET_SPEC.md` (Skinned `MeshPart` + `mixamorig:*` `Bone` + `HumanoidRigDescription` + `AnimationRigData` `HasARD = true`)
- Recent GymProp Delivery Standard: `docs/tasks/TASK-297.md` (`G05PushUpMat` bottom-center floor pivot, role attributes, Play-mode bone sampling on `Stage13/Boss` & `Stage15/Boss`, `40°` pitch / `48°` FOV Glacier R=75 trial)
- Target Boss Baseline (`DungeonDataSheet.txt` / `Boss.model.json`):
  - `Stage13/Boss` (monsterId `113`, Polar Bear): `BossScale = 1.30`, Arena `Circle`, `Diameter = 150` (`R = 75`)
  - `Stage15/Boss` (monsterId `115`, Cute Pomeranian): `BossScale = 0.85`, Arena `Octagon`, `Diameter = 150` (`R = 75`)
  - Primary Clips to Verify Natively (`HasARD = true`) in Play Mode:
    - **Tantrum (`떼쓰기`)**: `Boss_Common_Knockdown_Flail_Loop` = `rbxassetid://78645707892974` *(already in `Boss.model.json` & `BossClipTimingConfig.luau` at `0.800s` looped — verify `HasARD = true`, bone Y bounds, `tantrumDownwardTrim`, and tail clearance on both rigs)*
    - **Belly Slam (`배치기`) candidates**:
      - `Boss_Common_LeapSlam` = `rbxassetid://70748473939494` (`2.750s`, `hitStart 1.250`)
      - `Boss_Common_StompWave` = `rbxassetid://120799737564174` (`1.867s`, `hitStart 0.733`)
    - **Boss Eat (`음식 먹기`) candidates**:
      - `Boss_Gym_Comedy_ProteinDrink` = `rbxassetid://131205038728761` (`1.800s` looped — quick head-tilt gulp)
      - `Boss_Common_Basic_TwoHandSlam` = `rbxassetid://109570573954565` (`2.080s` — scooping/chomping silhouette)
  - Already-Verified Reference Clips:
    - `Boss_Common_Charge_Sprint_Loop` = `rbxassetid://92884287741841` (food race sprint)
    - `Boss_Common_Knockdown_Loop` = `rbxassetid://95498552425853` (post-tantrum groggy loop)
    - `Boss_Common_Exhausted_Tired` = `rbxassetid://120383750498195` (post-feast full-belly breath)

## 4. Specification & 3D Asset / Animation Contracts

### A. Prefabs — `ServerStorage.Prefabs.GymProps.G07CheatBurger`, `G07CheatPizza`, `G07CheatChicken`
All 3 food prefabs MUST share the exact same structural contract so server spawning and client VFX treat them uniformly:
- **Hierarchy, Pivot & Axis Contract**:
  - `Model.Name` = `"G07CheatBurger"` | `"G07CheatPizza"` | `"G07CheatChicken"`
  - `Model.PrimaryPart = FoodRoot` (invisible `Part`, `Transparency = 1`, `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false`).
  - **Bottom-Center Floor Pivot**: Configure `Model.WorldPivot` / `FoodRoot.PivotOffset` so the model's pivot sits at the **bottom-center floor contact `(0, 0, 0)`** of the platter base (`+Y` upward from arena floor).
  - **Target Base Dimensions (at Scale `1.0`)**:
    - Platter Diameter (`X / Z`): `~4.4–5.0` studs (bold, cartoonishly appetizing "Cheat Day feast" scale that reads unmistakably from `40°` top-down camera against snow/royal-ice floors!)
    - Total Height (`Y`): `~3.2–4.2` studs for Burger & Chicken, `~1.6–2.4` studs for Pizza (slightly tilted or elevated on a pedestal/pan rim so toppings pop from `40°` pitch!).
- **Visual Craft & Top-Down Readability (`FoodRole` attribute on EVERY visible `BasePart`)**:
  - `"Plate"`: High-contrast white/charcoal diner platter or metallic pizza pan with a crisp red/gold trim ring so every dish pops cleanly on Glacier `WH_RoyalIceTile`.
  - `"Main"`: Primary food silhouette — golden-tan sesame bun + brown patties (`Burger`), melted golden cheese + crisp crust (`Pizza`), crispy golden-orange fried drumsticks (`Chicken`).
  - `"Topping"`: Vivid flavor accents — red tomato, bright green lettuce, yellow cheddar slices, white sesame seeds (`Burger`); bright crimson pepperoni discs & basil leaves (`Pizza`); crisp white bone cuffs, herb garnish, and dipping cup (`Chicken`).
  - `"Accent"`: Subtle emissive/warm rim highlight or toothpick/cheat-day pennant so players spot all 3 dishes instantly across a `R = 75` arena.
- **Required Attachments (parented to `FoodRoot`, exact local positions recorded in `## Delivery Record`)**:
  - `VFX_Steam`: centered just above the top of the dish `(0, foodTopY + 0.4, 0)` (rising warm steam & aroma sparkle origin).
  - `UI_Overhead`: above the dish `(0, foodTopY + 2.8, 0)` for the stud-scaled pickup / buff indicator `BillboardGui`.
- **Collision / Physics Flags**:
  - ALL parts (including `FoodRoot`): `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false` *(players and boss run directly over/into the dish to claim it via distance check; dishes must NEVER block movement or intercept melee raycasts!)*.

### B. Native Play-Mode Animation Verification (CRITICAL)
Run Play-mode server verification on cloned skinned `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`) (`HumanoidRigDescription`, WITHOUT `AnimationDriver` or `LocalMonsterKFS`):
1. **Tantrum (`Boss_Common_Knockdown_Flail_Loop`, `rbxassetid://78645707892974`)**:
   - Confirm **`HasARD = true`**, non-frozen limb flailing, exact `lengthSec`, and `looped` status on BOTH `Stage13/Boss` and `Stage15/Boss`.
   - Sample 60+ Heartbeats over at least 1.5 cycles and measure lowest bone Y (`Hips`, `Spine2`, `Head`, `LeftHand`, `RightHand`, `LeftFoot`, `RightFoot`) and intact `Tail` clearance.
   - Record exact **`tantrumDownwardTrim`** for B13 (`113`) and B15 (`115`) so the boss flails directly on the arena floor without hovering in mid-air or burying half the body underground.
   - Verify transition from `Boss_Common_Knockdown_Flail_Loop` (`Tantrum`) -> `Boss_Common_Knockdown_Loop` (`GroggyExpose`) stays grounded smoothly.
2. **Belly Slam (`배치기`) Clip Comparison**:
   - Verify `HasARD = true` and measure `lengthSec`, peak apex/windup, and exact **`impactNormalized`** on BOTH rigs for `Boss_Common_LeapSlam` (`70748473939494`) vs `Boss_Common_StompWave` (`120799737564174`).
   - Recommend the single best Belly Slam clip + playback `speedMult` (targeting `~1.15–1.35s` total cast so players have clear dodge timing right after the boss eats a dish!).
3. **Boss Eat (`음식 먹기`) Clip Comparison**:
   - Confirm whether a short `~0.80–0.90s` beat of `Boss_Gym_Comedy_ProteinDrink` (`131205038728761`, already verified `HasARD = true`) or `Boss_Common_Basic_TwoHandSlam` (`109570573954565`) reads better as "gobbling the food before belly-slamming" on B13 & B15, and record recommended clip + `speedMult`.

### C. Triangular 3-Food Glacier R=75 Layout & Top-Down Readability Check
1. Place all 3 food prefabs (`G07CheatBurger`, `G07CheatPizza`, `G07CheatChicken`) in a `120°` triangular spread at `foodDist = 34` studs (`34 / 75` of `R = 75`) on a simulated Glacier floor (`WH_RoyalIceTile`) alongside `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`).
2. Verify from the `40°` pitch / `48°` vertical FOV camera (64–72 studs distance) that:
   - All 3 dishes are immediately distinguishable as Burger / Pizza / Chicken against bright ice/snow.
   - Recommended `foodScale` (default `1.0` or adjusted) looks proportional to both players (~5 studs tall) and bosses without looking tiny or obstructing combat.
   - Recommended `pickupRadius` (`~5.5` studs) matches visual platter + glowing pickup ring clearance cleanly.
3. **Cleanup, Save & Verify**:
   - Confirm ALL 12 pre-existing `GymProps` are completely unmodified.
   - Remove ALL temporary preview clones/markers from `Workspace`, restore Edit camera, and call `save_place`.
   - Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` (must exit `0`).

## 5. Acceptance Criteria
- [ ] `ServerStorage.Prefabs.GymProps.G07CheatBurger`, `G07CheatPizza`, and `G07CheatChicken` exist with bottom-center floor pivot `(0, 0, 0)`, transparent `FoodRoot` PrimaryPart, `FoodRole` attributes (`Plate`, `Main`, `Topping`, `Accent`), `VFX_Steam` & `UI_Overhead` attachments, and ALL parts `Anchored = true` + `CanCollide/CanTouch/CanQuery/CastShadow = false`.
- [ ] All 12 pre-existing `ServerStorage.Prefabs.GymProps` remain completely untouched.
- [ ] `Boss_Common_Knockdown_Flail_Loop` (`78645707892974`), Belly Slam candidate (`Boss_Common_LeapSlam` vs `Boss_Common_StompWave`), and Boss Eat candidate verified natively (`HasARD = true`, non-frozen, without `LocalMonsterKFS`) on actual skinned `Stage13/Boss` and `Stage15/Boss`, with exact `lengthSec`, `tantrumDownwardTrim`, `impactNormalized`, tail clearance, and recommended `speedMult` recorded.
- [ ] Recommended `foodScale`, `foodDistRatio`, `pickupRadius`, and `40°` pitch / `48°` FOV Glacier R=75 readability verified and recorded in `## Delivery Record`.
- [ ] All temporary Workspace objects removed, Edit camera restored, Cloud Place saved (`save_place`), and `scripts/verify.ps1` exits `0`.
- [ ] `## Delivery Record` below is filled out completely and `Status` updated to `DONE`.

## Delivery Record
### Cloud delivery

Saved WildHunter place 94325734099221 as **version 208**. Blender MCP generated procedural geometry in memory. Studio materialized it as native parts with fitted sphere meshes, with no external asset uploads. Only the three new models under ServerStorage.Prefabs.GymProps were added. All 12 previous names, descendant counts and geometry/appearance/physics fingerprints matched before and after. No edits targeted those instances.

| Model | Scale 1 GetExtentsSize X × Y × Z | Visible top Y | VFX_Steam Y | UI_Overhead Y | BaseParts including root |
|---|---|---:|---:|---:|---:|
| G07CheatBurger | 4.94 × 4.185 × 4.94 | 4.160 | 4.560 | 6.960 | 96 |
| G07CheatPizza | 4.94 × 1.7125 × 4.94 | 1.6875 | 2.0875 | 4.4875 | 63 |
| G07CheatChicken | 4.94 × 3.530 × 4.94 | 3.505 | 3.905 | 6.305 | 43 |

All pivots and transparent FoodRoot PrimaryPart frames are identity at platter floor (0,0,0). Both sockets are FoodRoot children at local (0,Y,0). Studio bounds include 0.025 below the visible base for the invisible root. Spawn by pivot, without a half-height lift. Checked every BasePart for Anchored=true and CanCollide/CanTouch/CanQuery/CastShadow=false and all four FoodRole values per model.

### Native animation measurements

Play server, Stage13/Boss and Stage15/Boss clones with HumanoidRigDescription, anchored skinned body, identity PivotOffset, imported scale multiplied by 1.30 / 0.85, body center 13 / 8.5 studs above test floor. Direct Animator:LoadAnimation with published IDs only, no AnimationDriver or LocalMonsterKFS lookup. AnimationClipProvider returned **HasARD=true** for all six. Both rigs moved on every track. Lengths and default loops matched across rigs.

| Clip | Asset | lengthSec | Looped | B13 / B15 motion evidence (studs above floor) |
|---|---:|---:|---|---|
| Knockdown_Flail_Loop | 78645707892974 | 0.800000012 | true | Upright right hand 20.207–29.075 / 12.323–17.225 |
| Knockdown_Loop | 95498552425853 | 1.720000029 | true | Head settles to 6.564 / 4.247 in uncompensated blend |
| LeapSlam | 70748473939494 | 2.750000000 | false | Hips peak 14.033 / 8.428 at 0.683 s, both hands peak at 0.900 s |
| StompWave | 120799737564174 | 1.866666675 | false | Right foot peaks 8.691 / 5.026 at 0.567 s |
| ProteinDrink | 131205038728761 | 1.799999952 | true | Right hand 16.428–22.247 / 10.141–13.381, highest at 1.100 s |
| Basic_TwoHandSlam | 109570573954565 | 2.079999924 | false | Hips reach 34.089 / 20.837 at 0.567 s |

**Tantrum.** Raw 1× pass sampled 145 Heartbeats per rig. The flail is authored upright. Apply local X rotation −90° for face-down playback and set body center Y to floor + half scaled body depth. From 10 × bossScale subtract **tantrumDownwardTrim = 8.469599 (113) / 5.913044 (115)** world studs. Do not scale again. The corrected 1× pass sampled 110 Heartbeats per rig before blending (>2 cycles). Values below are minimum Y above floor, with corrected ranges for moving bones. Tail uses the oriented part box lower bound with its constraint intact.

| Pose | Hips | Spine2 | Head | LeftHand | RightHand | LeftFoot | RightFoot | Tail min |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 113 upright | 13.559 | 19.710 | 23.494 | 20.987 | 20.207 | 2.260 | 2.260 | 9.399 |
| 115 upright | 8.135 | 11.996 | 14.264 | 12.758 | 12.323 | 1.453 | 1.453 | 5.415 |
| 113 face down | 4.581 | 6.068–6.345 | 6.119–7.236 | 7.580–11.833 | 7.437–12.475 | 6.719–11.570 | 6.770–11.569 | 5.649 |
| 115 face down | 2.421 | 3.531–3.715 | 3.569–4.206 | 3.993–6.360 | 3.921–6.733 | 3.553–6.249 | 3.581–6.249 | 2.734 |

**GroggyExpose.** Knockdown_Loop already folds the hips. Crossfade over 0.35 s and compensate in PreSimulation. Let F be the trimmed face-down body frame, H₀ the initial flail hips frame relative to the body and H the current animated hips frame relative to the body (TransformedWorldCFrame). Set body to F × H₀ × inverse(H) through the blend and groggy hold. Across 101 further Heartbeats maximum hip Y step was 0.000122 / 0.000092 studs, minimum head Y 3.870 / 2.421, tail clearance 5.649 / 2.734. Grounding uses body depth and bone/box measurements, not a deformed skin vertex scan.

**Belly Slam.** Choose **LeapSlam, speedMult 2.20** for a 1.250 s cast. Both rigs show a bilateral overhead windup and plunge. HitStart coincides with MoveEnd at 1.250 s source, impactNormalized = 1.25/2.75 = **0.45454545**, about 0.568 s played. StompWave raises one foot, HitStart = 0.733333349 s, impactNormalized ≈ 0.39285715 on both. Use the marker for gameplay.

**Eat.** Choose **ProteinDrink, speedMult 2.10**, one cycle only (0.857 s). Gulp markers at 0.650 and 1.100 s source give two hand-to-mouth beats at about 0.310 and 0.524 s. TwoHandSlam launches both feet high and reads as a second attack. Speed recommendations use measured source lengths and 1× motion.

### Glacier trial and gate

Recommend **foodScale = 1.20 for all three**, **foodDistRatio = 34/75 ≈ 0.453333**, **pickupRadius = 5.5** world studs. At R=75 use 34 studs at 0°/120°/240° (58.89 studs between centers). Scaled platter diameter 5.928 leaves 2.536 studs to ring centerline. Edit captures on WH_RoyalIceTile at 40° pitch, 48° vertical FOV, 1232×545, both bosses and a 5-stud reference. At 68 studs scale 1.0 the far pizza was small. At 72 and 64 studs scale 1.20 the paired white cuffs, layered bun with flag and pepperoni discs stayed distinct. Scaled burger reaches 4.992 studs, close to player height. Rings remained separate.

Removed preview folder, rings, reference block and clones. Stopped Play and verified restored Edit CFrame, Focus and 70° FOV. Full powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 **exit 0**, stylua, selene, content and Lune **1402/1402** across 131 files.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`GPT-6.3 Astra`** (Codex with Roblox Studio MCP / Blender MCP)
```text
Read docs/tasks/TASK-301.md and docs/ASSET_SPEC.md (§1–§2) and execute strictly within TASK-301's Scope & Files and 3D Asset / Animation Contracts.
Use Roblox Studio MCP (`list_roblox_studios`, `execute_luau`, `screen_capture`, `save_place`; use Blender MCP first if connected, otherwise build high-craft multi-part geometry directly in Studio — zero manual Blender editing) to:
1. Build 3 Cheat Day food prefabs under `ServerStorage.Prefabs.GymProps/`: `G07CheatBurger`, `G07CheatPizza`, and `G07CheatChicken` (bottom-center floor pivot `(0, 0, 0)`, transparent `FoodRoot` PrimaryPart, `FoodRole` attributes `Plate`/`Main`/`Topping`/`Accent`, `VFX_Steam` & `UI_Overhead` attachments, and ALL parts `Anchored=true` + `CanCollide/CanTouch/CanQuery/CastShadow=false`). Do NOT modify any of the 12 pre-existing `GymProps`.
2. Verify native Play-mode playback (`HasARD = true`, non-frozen, without `LocalMonsterKFS`) on actual skinned `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`) rigs for:
   - Tantrum: `Boss_Common_Knockdown_Flail_Loop` (`78645707892974`) — measure `lengthSec`, `looped`, `tantrumDownwardTrim`, tail clearance, and transition to `Boss_Common_Knockdown_Loop`.
   - Belly Slam comparison: `Boss_Common_LeapSlam` (`70748473939494`) vs `Boss_Common_StompWave` (`120799737564174`) — recommend best clip, `impactNormalized`, and `speedMult`.
   - Boss Eat comparison: `Boss_Gym_Comedy_ProteinDrink` (`131205038728761`) vs `Boss_Common_Basic_TwoHandSlam` (`109570573954565`) — recommend best short gobble clip & `speedMult`.
3. Verify triangular 3-food Glacier R=75 layout (`foodDist = 34`, `120°` spread), `foodScale`, and `pickupRadius` readability at `40°` pitch / `48°` FOV.
4. Remove all temporary Workspace clones/markers, restore Edit camera, call `save_place`, run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, fill in `## Delivery Record` in `docs/tasks/TASK-301.md`, and update `Status` to `DONE`.
Do NOT edit any Luau scripts under `src/`, tests under `tests/`, `.xlsx`/`.csv` files, `Boss.model.json`, or `default.project.json` (handled by TASK-302..304). Do NOT update `docs/HANDOFF.md` unless recording an unresolved Studio watchlist item.
```
