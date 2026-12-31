# TASK-280: G03 Overhead Squat Overload Barbell & Plate Prefabs + B13/B15 Rig & Timing Verification

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(Blender MCP / Roblox Studio MCP 3D prop authoring, stackable plate rigging, and skinned boss overhead-squat grip/timing verification)*
- **Fallback Escalation**: Report blockers (e.g., Blender MCP unavailable, frozen `Boss_Gym_Exercise_OverheadSquat` / `Boss_Gym_Defeat_FallBack` retargeting, severe head/floor barbell clipping on B13/B15) to Antigravity (`Gemini Neon`).
- **Status**: DONE
- **Pillar**: BossAction / Art

## 1. Goal (1-2 sentences)
Author the dedicated **G03: One More Rep (Overhead Squat)** overload barbell prefab (`ServerStorage.Prefabs.GymProps.G03OverloadBarbell`) with 5 progressive stackable plate pairs (`PlatePair_1..5`) and a non-colliding flying weight plate prefab (`ServerStorage.Prefabs.GymProps.G03WeightPlate`), without modifying the existing Pen/Cutscene `Barbell`. Measure and verify `Boss_Gym_Exercise_OverheadSquat` (plus `Boss_Gym_Defeat_FallBack`) directly on skinned `Stage13/Boss` and `Stage15/Boss` rigs so `TASK-281` has exact single-shockwave-per-rep timestamps, squat-bottom leg-vulnerability windows, and hand-grip fit parameters.

## 2. Scope & Files
### Create / Modify (Roblox Studio Cloud Place + Delivery Record)
- **Roblox Studio Cloud Place** (`ServerStorage.Prefabs.GymProps/` — automatically mirrored to `ReplicatedStorage.Prefabs.GymProps/` by `PrefabRegistry.init()`; NEVER map into `default.project.json`):
  1. `ServerStorage.Prefabs.GymProps.G03OverloadBarbell` *(NEW dedicated G03 overload barbell with constant inner grip span and `PlatePair_1..5`)*
  2. `ServerStorage.Prefabs.GymProps.G03WeightPlate` *(NEW standalone non-colliding bumper plate visual for client scatter VFX on topple)*
- **Ticket Delivery Record**:
  - Fill out `## Delivery Record` in `docs/tasks/TASK-280.md` with saved place version, prefab extents & inner grip span, measured `Boss_Gym_Exercise_OverheadSquat` & `Boss_Gym_Defeat_FallBack` durations/loop behavior/squat-bottom timestamps on `Stage13/Boss` & `Stage15/Boss`, overhead grip fit check (including any needed `BARBELL_GRIP_OVERRIDES` for `Stage13/Boss` or `Stage15/Boss`), and recommended barbell scale/drop-clearance constants for `TASK-281` (Cursor `Grok 4.7 High`).

### Out of Scope (Do NOT touch)
- Existing `ServerStorage.Prefabs.GymProps.Barbell`, `EgoMirror`, `EgoMirrorShard`, or any Pen workout stations (Pen regression safety)
- Any Luau code under `src/` or tests under `tests/` (`TASK-281`, `TASK-282`, `TASK-283`)
- Any Excel sheets (`*.xlsx`) or localization CSV (`src/localization/WildHunter.csv`)
- `default.project.json`, `PrefabRegistry.luau`, or `Boss.model.json`
- `G01` (Protein Shaker) props (handled after G03)
- Any manual Blender editing by the user (use Blender MCP if connected, otherwise build high-craft multi-part geometry directly via Roblox Studio MCP)

## 3. Reference
- Design & Art Direction: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 3 `G03 · One More Rep`, Section 5 `애니메이션과 모델 제작`)
- Rig & Animation Contract: `docs/ASSET_SPEC.md` (Skinned `MeshPart` + `HumanoidRigDescription` + `AnimationRigData` `HasARD = true`)
- Existing Barbell Grip Contract: `src/ReplicatedStorage/Shared/Rules/BossCutsceneRules.luau` (`DEFAULT_BARBELL_GRIP_PROFILE`, `computeOpenPalmBarOffset`, `computeOverheadPalmTargets`, `computeLevelBarbellAxis`) and `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossCutsceneDriver.luau` (`resolvePropGripOffset(..., "BarbellGripCenter")`)
- Target Boss Baseline (`DungeonDataSheet.txt` / `Boss.model.json`):
  - `Stage13/Boss` (monsterId `113`, Polar Bear): `BossScale = 1.30`, Arena `Circle`, `Diameter = 150` (`R = 75`)
  - `Stage15/Boss` (monsterId `115`, Cute Pomeranian): `BossScale = 0.85`, Arena `Octagon`, `Diameter = 150` (`R = 75`)
  - Published clips to verify:
    - `Boss_Gym_Exercise_OverheadSquat` = `rbxassetid://104963748942111`
    - `Boss_Gym_Defeat_FallBack` = `rbxassetid://124260347745807`

## 4. Specification & 3D Asset Contracts

### A. Prefab 1 — `ServerStorage.Prefabs.GymProps.G03OverloadBarbell`
- **Hierarchy & PrimaryPart Contract**:
  - `Model.Name = "G03OverloadBarbell"`
  - `Model.PrimaryPart = BarShaft` (horizontal barbell shaft aligned along local **`+X`**, centered at local `(0, 0, 0)`).
  - **Constant Hand Grip Span (CRITICAL)**:
    - Inner shaft span between the left and right inner sleeve collars MUST remain **fixed** regardless of how many plate pairs (`1..5`) are visible.
    - Sleeve length on both sides MUST accommodate all 5 plate pairs cleanly within a fixed total shaft length so toggling `PlatePair_2..5` visibility NEVER alters hand spacing or forces runtime rescaling.
    - Record the exact base `totalLengthStuds`, `innerGripSpanStuds`, and `maxPlateRadiusStuds` in `## Delivery Record`.
  - **Required Attachments (parented to `BarShaft`)**:
    - `BarbellGripCenter` at local `(0, 0, 0)` *(matches `BossCutsceneDriver` lookup contract)*.
    - `Grip_L` at local `(-gripHalfSpan, 0, 0)` and `Grip_R` at local `(+gripHalfSpan, 0, 0)` marking the canonical two-hand grip seats inside the inner collars.
    - `VFX_Origin` at local `(0, 0, 0)` (sweat/tremble/shock burst reference) and `UI_Overhead` centered above the largest plate radius (e.g. `(0, maxPlateRadius + 1.4, 0)`).
- **Stackable Plate Pair Structure (`PlatePair_1` .. `PlatePair_5`)**:
  - Organize the 5 progressive weight pairs as explicit child `Model` or `Folder` containers named **`PlatePair_1`**, **`PlatePair_2`**, **`PlatePair_3`**, **`PlatePair_4`**, **`PlatePair_5`** (ordered inner-to-outer along both `-X` and `+X` sleeves).
  - Every `BasePart` inside `G03OverloadBarbell` MUST carry string attribute `BarbellRole`:
    - `"Shaft"`: Knurled metallic steel bar + outer loadable sleeves.
    - `"Collar"`: Inner sleeve stops & outer locking collars.
    - `"PlatePair"`: Bumper weight plates inside `PlatePair_1..5`, ALSO carrying numeric attribute `PlatePairIndex` (`1`..`5`) and string attribute `PlateSide` (`"Left"` or `"Right"`).
  - **Visual Escalation (Gymnimals Comic Weight Readability)**:
    - Each successive pair (`1` → `5`) should read unmistakably heavier from a top-down 40° combat camera (distinct olympic bumper palette & beveled rim accents, e.g., `1`: slate/iron, `2`: cobalt blue, `3`: gym yellow/gold, `4`: crimson red, `5`: oversized glowing/trimmed gold-obsidian mega bumper) so players immediately count reps & feel the impending overload on Rep 5.
  - **Collision / Physics Flags on ALL Parts**:
    - `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false` (combat hit detection targets the boss's body/legs, never the barbell prop).

### B. Prefab 2 — `ServerStorage.Prefabs.GymProps.G03WeightPlate`
- `Model.Name = "G03WeightPlate"`, `PrimaryPart` = beveled stylized olympic bumper plate (`~2.4 × 2.4 × 0.45` studs, circular rim + center hub detail, `BarbellRole = "LoosePlate"`).
- Every part MUST have: `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false` (client VFX clones & scatters plates ballistically on boss topple without blocking player movement).

### C. Studio Verification on `Stage13/Boss` & `Stage15/Boss` (CRITICAL)
1. **Skinned-Rig Animation Verification (`Boss_Gym_Exercise_OverheadSquat` & `Boss_Gym_Defeat_FallBack`)**:
   - Load `Boss_Gym_Exercise_OverheadSquat` (`rbxassetid://104963748942111`) directly in Play-mode server test on cloned `Stage13/Boss` and `Stage15/Boss` (`HumanoidRigDescription`, WITHOUT `AnimationDriver` or `LocalMonsterKFS`).
   - Confirm `HasARD = true` native bone retargeting works (non-frozen).
   - Measure and record exact:
     - `lengthSec` and whether the clip is a full cycle (descent → bottom hold → ascent back to start) or half-cycle.
     - Existing `KeyframeMarker`s (if any).
     - Exact hip/pelvis lowest-Y curve timestamps per cycle:
       - `squatWindowStartSec` (boss begins clear knee bend / descent — start of 3x leg-knockdown window)
       - `squatBottomSec` (lowest point of squat — **single shockwave release beat per rep**, confirming ZERO duplicate release on the ascent/return half!)
       - `squatWindowEndSec` (boss finishes rising out of the squat — end of 3x leg-knockdown window)
   - Also check `Boss_Gym_Defeat_FallBack` (`rbxassetid://124260347745807`) on `Stage13/Boss` & `Stage15/Boss`: confirm `HasARD = true`, non-frozen bone motion, exact `lengthSec`, and whether it cleanly reads as a comic butt-plant/fall-back without overlapping death visuals.
2. **Overhead Grip Alignment, Plate Clearance & Camera Readability Trial**:
   - Test `G03OverloadBarbell` (with 1 pair vs all 5 pairs visible) held overhead by `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`) at both standing-top and lowest-squat frames.
   - Verify:
     - Both hands sit cleanly inside `Grip_L..Grip_R` (constant grip width from 1 pair to 5 pairs).
     - No severe barbell-through-head/ear clipping on `Stage13/Boss` or `Stage15/Boss`, and outer `PlatePair_5` stays above floor at lowest squat depth.
     - Record recommended `barbellScale` formula (and per-rig values for B13 `1.30x` & B15 `0.85x`) and whether `Stage13/Boss` or `Stage15/Boss` needs a `BARBELL_GRIP_OVERRIDES` entry in `BossCutsceneRules`.
   - Test resting drop pose on the arena floor (`R = 75`, inset ~`32–44` studs from center so radial shockwaves and melee leg access have ample space) from a `40°` pitch, `48°` FOV camera on both B13 and B15.
3. **Cleanup & Save**:
   - Confirm existing `ServerStorage.Prefabs.GymProps.Barbell`, `EgoMirror`, and `EgoMirrorShard` are untouched.
   - Delete ALL temporary preview clones/markers from `Workspace`, restore camera, and call `save_place`.

## 5. Acceptance Criteria
- [x] `ServerStorage.Prefabs.GymProps.G03OverloadBarbell` exists with `PrimaryPart = BarShaft` along `+X`, `BarbellGripCenter`/`Grip_L`/`Grip_R`/`VFX_Origin`/`UI_Overhead` attachments, 5 progressive `PlatePair_1..5` containers with `BarbellRole`, `PlatePairIndex`, `PlateSide` attributes, constant inner grip span, and all parts non-colliding (`CanCollide/CanTouch/CanQuery/CastShadow = false`).
- [x] `ServerStorage.Prefabs.GymProps.G03WeightPlate` exists with all parts non-colliding (`CanCollide/CanTouch/CanQuery/CastShadow = false`).
- [x] Existing `ServerStorage.Prefabs.GymProps.Barbell`, `EgoMirror`, and `EgoMirrorShard` remain completely unmodified.
- [x] `Boss_Gym_Exercise_OverheadSquat` and `Boss_Gym_Defeat_FallBack` verified animating natively (`HasARD = true`) on actual skinned `Stage13/Boss` and `Stage15/Boss` rigs, with exact `lengthSec`, `squatWindowStartSec`, `squatBottomSec`, and `squatWindowEndSec` recorded.
- [x] Overhead two-hand grip alignment, 5-plate stack clearance (top & lowest squat), floor drop readability, and recommended `barbellScale` / drop-clearance constants recorded in `## Delivery Record`.
- [x] All temporary Workspace objects removed and Roblox Studio Cloud Place saved (`save_place`).
- [x] `## Delivery Record` below is filled out completely and `Status` updated to `DONE`.

## Delivery Record
### Studio delivery

- WildHunter place `94325734099221`, cloud version **199** confirmed by `save_place`. Built directly in Studio because Blender MCP was unavailable. No publish or runtime edits.
- `ServerStorage.Prefabs.GymProps.G03OverloadBarbell` has 115 parts. At scale 1, bounds are **26.10 × 6 × 6** studs. `totalLengthStuds = 26.10` includes the end caps, the steel shaft is 26.00, `innerGripSpanStuds = 16.00` between stops at ±8, and `maxPlateRadiusStuds = 3.00`. The +X BarShaft pivot, BarbellGripCenter and VFX_Origin are at zero. Grip_L/R are at X = ∓5.8 (11.6 apart), UI_Overhead at Y = 4.4.
- Five mirrored folders from iron through blue, yellow, red and gold/obsidian. Absolute X centers are 8.68, 9.47, 10.26, 11.05, 11.93. Visible radii are 1.65, 1.94, 2.22, 2.52, 3.00. Toggle descendants by pair index only. `G03WeightPlate` has 21 LoosePlate parts with a Bumper primary, X-axis thickness 0.45 and diameter 2.40.
- Studio assertions passed for anchored, collision/touch/query/shadow disabled, roles, paired sides and indices. Barbell, EgoMirror and EgoMirrorShard were read only and retained 32/28/3 descendants. Removed previews and verified original Edit camera CFrame, Focus and 70° FOV before saving.

### TASK-281 clip data

Play server on actual Stage13/Boss ×1.30 and Stage15/Boss ×0.85 clones, using each skinned rig's Animator directly by asset ID with HumanoidRigDescription. No AnimationDriver or LocalMonsterKFS lookup. Both published sequences contain AnimationRigData (`HasARD = true`), no KeyframeMarkers, and native bone motion on both rigs. Source and loaded tracks both report looped.

| Clip | lengthSec at 1× | Observed behavior |
| --- | --- | --- |
| Boss_Gym_Exercise_OverheadSquat · 104963748942111 | 56/30 = 1.8666666746 in Studio | 57 keys, one full descent and rise, matching endpoints, no flat hold |
| Boss_Gym_Defeat_FallBack · 124260347745807 | 59/30 = 1.9666666985 in Studio | 60 keys, one backward fall with no return. Set Looped false before playback. |

- Both rigs use **squatWindowStartSec = 0**, **squatBottomSec = 27/30 = 0.900**, **squatWindowEndSec = 53/30 = 1.766666…**. These are measured curve boundaries, not authored events. Descent starts immediately, ascent peaks at frame 53, then settles through frame 56. Use [0, 53/30) for 3× leg accumulation.
- Sampled native Hips Y in studs above the test floor (root at half scaled mesh height). Frames 0 / 26 / 27 / 28 / 53 gave B13 **13.432 / 5.810 / 5.735 / 5.775 / 13.471** and B15 **8.056 / 3.341 / 3.294 / 3.319 / 8.081**. One minimum per cycle. Trigger once when local clip time crosses 0.900, latch by rep, cancel on interrupt, and consume the fifth beat as the finisher. No ascent trigger. Actual wave damage belongs to TASK-281.
- Fall-back Hips Y at frames 0 → 30 → 58 was 13.686 → 7.933 → 6.523 and 8.214 → 4.654 → 3.782 respectively. The feet-up tumble reads clearly around frames 30–34. The tail is visible underneath and the final arms-wide supine pose can resemble death if held. Blend to recovery after the tumble, release the bar before falling and give death exclusive priority. Isolated clip trial only, no live death-state arbitration tested.

### Grip and drop

40° pitch, 48° vertical FOV Play-client captures on scaled clones with the existing palm-frame, open-palm offset and overhead targets. Level the axis in XZ and center on the two live palm seats. Keep default 0.62 knuckle ratio, 1.75 lift and 8° tilt. No BARBELL_GRIP_OVERRIDES needed. Choose `barbellScale = round(100 * meanHorizontalWristSpan / 11.6) / 100` using the mean of the horizontal wrist spans at frames 0 and 27 during calibration (or use the tested values below), then keep it fixed. Values already include boss scale.

| Rig | Bar scale | Grip seat error at top / bottom (studs) | Pair 5 floor clearance at top / bottom | Resting shaft Y above floor with 1 / 5 pairs |
| --- | --- | --- | --- | --- |
| B13 | 1.24 | 0.23 / 0.25 | 29.39 / 21.12 | 2.096 / 3.770 |
| B15 | 0.78 | 0.06 / 0.11 | 17.60 / 12.60 | 1.337 / 2.390 |

Top and bottom are frames 53 and 27. Error is the distance from the left palm target to Grip_L, symmetric about the midpoint. Both hands stayed on the knurled zones inside the collars with one and five pairs. No visible head or ear penetration. The lowest rim stays well clear at both poses.

Tested on flat R=75 circle and octagon mock floors with the bar tangential at radius **38** and the boss **15** studs inward. Both loads remained readable and clear of the legs. Use `shaftY = floorY + visibleRadius * barbellScale + 0.05`. Reserve at least `13.05 * barbellScale` on either side along the shaft. The isolated preview used daylight lighting. Live combat, shockwave timing under latency and final arena lighting remain integration checks.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`GPT-6.3 Astra`** (Codex with Roblox Studio MCP / Blender MCP)
```text
Read docs/tasks/TASK-280.md and execute strictly within its Scope & Files and 3D Asset Contracts.
Use Roblox Studio MCP (`list_roblox_studios`, `execute_luau`, `screen_capture`, `save_place`; use Blender MCP first if connected, otherwise build high-craft multi-part geometry directly in Studio — zero manual Blender editing) to:
1. Build `ServerStorage.Prefabs.GymProps.G03OverloadBarbell` (PrimaryPart `BarShaft` along `+X`, constant inner grip span between collars, `BarbellGripCenter`/`Grip_L`/`Grip_R`/`VFX_Origin`/`UI_Overhead` attachments, 5 progressive `PlatePair_1..5` bumper plate pairs with `BarbellRole`, `PlatePairIndex = 1..5`, `PlateSide = "Left"|"Right"`, all parts `Anchored=true` and `CanCollide/CanTouch/CanQuery/CastShadow = false`) and `ServerStorage.Prefabs.GymProps.G03WeightPlate`. Do NOT modify the existing `GymProps.Barbell`, `EgoMirror`, or `EgoMirrorShard`.
2. Verify `Boss_Gym_Exercise_OverheadSquat` (`rbxassetid://104963748942111`) and `Boss_Gym_Defeat_FallBack` (`rbxassetid://124260347745807`) play natively (`HasARD = true`, non-frozen, without `LocalMonsterKFS`) on actual skinned `Stage13/Boss` and `Stage15/Boss` rigs, and measure exact `lengthSec`, loop structure, `squatWindowStartSec`, `squatBottomSec` (single shockwave beat per rep), and `squatWindowEndSec`.
3. Verify overhead two-hand grip alignment and full 5-plate clearance (top & lowest squat frames) plus floor-drop readability at 40° pitch / 48° FOV on both `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`), then remove all temporary Workspace clones and restore camera.
4. Call `save_place`, fill in `## Delivery Record` in `docs/tasks/TASK-280.md` with all measured constants for TASK-281, and update `Status` to `DONE`.
Do NOT edit any files under `src/`, `tests/`, `default.project.json`, or `.xlsx`/`.csv` files (handled by TASK-281..283). Do NOT update `docs/HANDOFF.md` unless recording an unresolved Studio watchlist item.
```
