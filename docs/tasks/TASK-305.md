# TASK-305: G08 Flex Battle Posing Podium Prefab, Native Clip Verification (`HasARD = true`) & B13/B15 Arena Readability

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(Blender MCP / Roblox Studio MCP 3D craft for the G08 bodybuilding posing podium `G08FlexPodium`, native `HasARD = true` Play-mode verification of Flex Battle clips on skinned `Stage13/Boss` & `Stage15/Boss`, floor/tail clearance measurements, and Glacier R=75 top-down readability check)*
- **Fallback Escalation**: Report blockers (e.g., frozen clip with `HasARD = false`, severe floor/tail clipping on `Stage13/Boss` or `Stage15/Boss`, or Blender MCP issue) to Antigravity (`Gemini Neon`).
- **Status**: DONE
- **Pillar**: BossAction / Art

## 1. Goal (1-2 sentences)
Author the dedicated **G08: Flex Battle (`근육 대결`)** bodybuilding posing podium prefab (`ServerStorage.Prefabs.GymProps.G08FlexPodium`) with bottom-center floor pivot and crisp top-down contrast on Glacier `WH_RoyalIceTile`, and verify native Play-mode playback (`HasARD = true`), durations, floor-contact trims, and tail clearance for Flex Battle animation candidates (`Boss_Gym_Intro_Flex`, `Boss_Common_HitFlinch`, `Boss_Gym_Defeat_FallBack`, `Boss_Common_StompWave` vs `Boss_Common_Cast_Release_Roar`) on actual skinned `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`) rigs so `TASK-306` has exact measured constants.

## 2. Scope & Files
### Create / Modify (Roblox Studio Cloud Place + Delivery Record)
- **Roblox Studio Cloud Place** (`ServerStorage.Prefabs.GymProps/` — automatically mirrored to `ReplicatedStorage.Prefabs.GymProps/` by `PrefabRegistry.init()`; NEVER map into `default.project.json`):
  1. `ServerStorage.Prefabs.GymProps.G08FlexPodium` *(NEW — bold octagonal/stepped bodybuilding posing stage in dark obsidian-slate & brushed gold trim with twin low-profile stage spotlight posts on the rear-left/rear-right edges, front golden dumbbell crest plaque, and emissive stage rim ring)*
- **Repo (ONLY this ticket's Delivery Record)**:
  - `docs/tasks/TASK-305.md` *(fill out `## Delivery Record` with saved place version, scale-1.0 extents & recommended `podiumScale`, top deck Y height (`deckTopY`), attachment local positions, native `HasARD` + `lengthSec` + `looped` + tail clearance for all tested clips on `Stage13/Boss` and `Stage15/Boss`, recommended `Boss_Gym_Defeat_FallBack` floor/hip handling into `Boss_Common_Knockdown_Loop`, recommended boss shockwave clip (`Boss_Common_StompWave` vs `Boss_Common_Cast_Release_Roar`) with `speedMult` & `impactNormalized`, and `40°` pitch / `48°` FOV Glacier R=75 readability notes for `TASK-306`)*

### Out of Scope (Do NOT touch)
- All 15 pre-existing `ServerStorage.Prefabs.GymProps` (`EgoMirror`, `EgoMirrorShard`, `G03OverloadBarbell`, `G03WeightPlate`, `G01ProteinShaker`, `G04DisasterKettlebell`, `G06OverdriveTreadmill`, `G05PushUpMat`, `Barbell`, `Kettlebell`, `OfflineGoldDumbbell`, `PullUpBar`, `G07CheatBurger`, `G07CheatPizza`, `G07CheatChicken`)
- Any Luau code under `src/` or tests under `tests/` (`TASK-306`, `TASK-307`, `TASK-308`)
- Any Excel sheets (`*.xlsx`) or localization CSV (`src/localization/WildHunter.csv`)
- `default.project.json`, `PrefabRegistry.luau`, or `Boss.model.json` *(if any target clip fails `HasARD = true` in Play mode, stop and report the blocker in `## Delivery Record` to Antigravity instead of editing `Boss.model.json`)*
- Any manual Blender editing by the user (use Blender MCP first if connected, otherwise build high-craft multi-part geometry directly via Roblox Studio MCP)

## 3. Reference
- Design & Art Direction: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 4 `G08 Flex Battle`, Section 5 `애니메이션과 모델 제작`)
- Rig & Animation Contract: `docs/ASSET_SPEC.md` (Skinned `MeshPart` + `mixamorig:*` `Bone` + `HumanoidRigDescription` + `AnimationRigData` `HasARD = true`)
- Recent GymProp Delivery Standard: `docs/tasks/TASK-301.md` (`G07Cheat*` bottom-center floor pivot, role attributes, Play-mode bone sampling on `Stage13/Boss` & `Stage15/Boss`, `40°` pitch / `48°` FOV Glacier R=75 trial)
- Target Boss Baseline (`DungeonDataSheet.txt` / `Boss.model.json`):
  - `Stage13/Boss` (monsterId `113`, Polar Bear): `BossScale = 1.30`, Arena `Circle`, `Diameter = 150` (`R = 75`)
  - `Stage15/Boss` (monsterId `115`, Cute Pomeranian): `BossScale = 0.85`, Arena `Octagon`, `Diameter = 150` (`R = 75`)
  - Primary Clips to Verify Natively (`HasARD = true`) in Play Mode:
    - **Flex Pose (`포즈 자랑`)**: `Boss_Gym_Intro_Flex` = `rbxassetid://114998436495204` (`1.967s`, looped — verify continuous pose readability and tail clearance on podium)
    - **Round-Loss Flinch (`자존심 스크래치 움찔`)**: `Boss_Common_HitFlinch` = `rbxassetid://119819233195556` *(verify `HasARD = true`, exact `lengthSec`, `looped`, and crisp recoil readability on both rigs)*
    - **Pride Shattered Collapse (`2패 자존심 붕괴 낙하`)**: `Boss_Gym_Defeat_FallBack` = `rbxassetid://124260347745807` (`1.967s`, non-looped — verify `HasARD = true`, lowest bone Y, tail clearance, and smooth transition into `Boss_Common_Knockdown_Loop` = `rbxassetid://95498552425853`)
    - **Boss Round-Win / Champion Shockwave (`근육 압박 충격파`) candidates**:
      - `Boss_Common_StompWave` = `rbxassetid://120799737564174` (`1.867s`, `hitStart 0.733`)
      - `Boss_Common_Cast_Release_Roar` = `rbxassetid://74912150075549` (`5.400s`, `hitStart 1.867`)
  - Already-Verified Reference Clips:
    - `Boss_Common_Charge_Sprint_Loop` = `rbxassetid://92884287741841` (run to podium)
    - `Boss_Common_Knockdown_Loop` = `rbxassetid://95498552425853` (post-collapse groggy loop)
    - `Boss_Common_Exhausted_Tired` = `rbxassetid://120383750498195` (post-champion-pose exhaustion)

## 4. Specification & 3D Asset / Animation Contracts

### A. Prefab — `ServerStorage.Prefabs.GymProps.G08FlexPodium`
- **Hierarchy, Pivot & Axis Contract**:
  - `Model.Name` = `"G08FlexPodium"`
  - `Model.PrimaryPart = PodiumRoot` (invisible `Part`, `Transparency = 1`, `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false`).
  - **Bottom-Center Floor Pivot**: Configure `Model.WorldPivot` / `PodiumRoot.PivotOffset` so the model's pivot sits at the **bottom-center floor contact `(0, 0, 0)`** (`+Y` upward from arena floor, `-Z` forward facing toward the challenger/camera).
  - **Target Base Dimensions (at Scale `1.0`)**:
    - Footprint Diameter (`X / Z`): `~14.0–16.0` studs (wide enough so `Stage13/Boss` at `1.30x` stands comfortably inside the golden ring without spilling awkwardly off the edges, while leaving clear visual space for the shrinking timing ring around it).
    - Deck Height (`Y`): **Low-profile `~0.65–0.90` studs** (keeps boss grounding & melee hitboxes clean without elevating the boss out of player attack height!).
    - Rear Twin Spotlight Posts (`Y`): `~4.5–5.5` studs tall placed on the **rear-left and rear-right corners** (`+Z` back arc) so they frame the boss dramatically from `40°` top-down camera without EVER blocking the boss's front silhouette or melee approach!
- **Visual Craft & Top-Down Readability (`PodiumRole` attribute on EVERY visible `BasePart`)**:
  - `"Base"`: Stepped dark obsidian/charcoal octagonal stage deck (`#1E2430`) with subtle anti-slip rubber/matte finish so it contrasts sharply against bright Glacier `WH_RoyalIceTile`.
  - `"Trim"`: Brushed championship gold (`#F5B942`) outer rim bevel, front step trim, and front **golden dumbbell crest emblem** facing `-Z`.
  - `"Spotlight"`: Twin sleek rear spotlight housings with angled lamp heads pointing inward toward center stage + warm-gold emissive lenses.
  - `"Accent"`: Subtle neon-gold inner stage ring inset flush on the deck (`deckTopY`) that pairs cleanly with client-driven shrinking timing rings (`Wait` gold -> `FlexWindow` vivid emerald/gold flash).
- **Required Attachments (parented to `PodiumRoot`, exact local positions recorded in `## Delivery Record`)**:
  - `VFX_Center`: `(0, deckTopY + 0.15, 0)` (timing ring & shockwave origin).
  - `VFX_SpotlightL`: left rear lamp lens center (golden spotlight beam / flash origin).
  - `VFX_SpotlightR`: right rear lamp lens center (golden spotlight beam / flash origin).
  - `UI_Overhead`: `(0, 12.0, 0)` or recommended height above boss/podium for stud-scaled Flex Battle scoreboard / timing prompt `BillboardGui`.
- **Collision / Physics Flags**:
  - ALL parts (including `PodiumRoot`): `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false` *(players and boss fight/attack directly across the podium; it must NEVER block movement, trap players, or intercept melee raycasts!)*.

### B. Native Play-Mode Animation Verification (CRITICAL)
Run Play-mode server verification on cloned skinned `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`) (`HumanoidRigDescription`, WITHOUT `AnimationDriver` or `LocalMonsterKFS`):
1. **`Boss_Common_HitFlinch` (`119819233195556`)**:
   - Confirm **`HasARD = true`**, exact `lengthSec`, `looped`, and clear recoil motion on BOTH `Stage13/Boss` and `Stage15/Boss`.
   - Recommend playback `speedMult` for a crisp `~0.55s` round-loss flinch beat.
2. **`Boss_Gym_Defeat_FallBack` (`124260347745807`) -> `Boss_Common_Knockdown_Loop` (`95498552425853`)**:
   - Confirm **`HasARD = true`**, exact `lengthSec`, `looped`, bone Y bounds (`Hips`, `Spine2`, `Head`, `LeftHand`, `RightHand`, `LeftFoot`, `RightFoot`), and intact `Tail` clearance on BOTH rigs.
   - Verify whether `Boss_Gym_Defeat_FallBack` stays grounded upright (or needs a downward trim / hip-compensation blend into `Boss_Common_Knockdown_Loop` over `0.30–0.35s`) and record exact numbers for B13 (`113`) and B15 (`115`).
3. **Boss Shockwave Clip Comparison (`Boss_Common_StompWave` vs `Boss_Common_Cast_Release_Roar`)**:
   - Verify **`HasARD = true`**, exact `lengthSec`, and `impactNormalized` on BOTH rigs.
   - Recommend the single best clip + `speedMult` for a punchy `~0.90–1.15s` "ego flex shockwave" when the boss wins a round or takes the 2-win championship.
4. **`Boss_Gym_Intro_Flex` (`114998436495204`) on `G08FlexPodium`**:
   - Confirm clean foot contact (`deckTopY` vs floor placement) and intact `Tail` clearance on BOTH `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`).

### C. Glacier R=75 Layout & Top-Down Readability Check
1. Place `G08FlexPodium` on simulated Glacier `WH_RoyalIceTile` alongside `Stage13/Boss` (`1.30x`), `Stage15/Boss` (`0.85x`), and a 5-stud player reference block.
2. Verify from the `40°` pitch / `48°` vertical FOV camera (64–72 studs distance) that:
   - The podium silhouette, golden dumbbell emblem, and rear spotlight posts read unmistakably as a bodybuilding posing stage against bright snow/ice.
   - Recommended `podiumScale` (default `1.0` or adjusted) fits both `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`) cleanly without rear spotlights obstructing the boss or players.
   - Recommended shrinking timing ring outer radius (`~20–24` studs) and target inner ring radius (`~10–12` studs) read cleanly around the podium.
3. **Cleanup, Save & Verify**:
   - Confirm ALL 15 pre-existing `GymProps` are completely unmodified.
   - Remove ALL temporary preview clones/markers from `Workspace`, restore Edit camera, and call `save_place`.
   - Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` (must exit `0`).

## 5. Acceptance Criteria
- [ ] `ServerStorage.Prefabs.GymProps.G08FlexPodium` exists with bottom-center floor pivot `(0, 0, 0)`, transparent `PodiumRoot` PrimaryPart, `PodiumRole` attributes (`Base`, `Trim`, `Spotlight`, `Accent`), `VFX_Center`, `VFX_SpotlightL`, `VFX_SpotlightR`, `UI_Overhead` attachments, and ALL parts `Anchored = true` + `CanCollide/CanTouch/CanQuery/CastShadow = false`.
- [ ] All 15 pre-existing `ServerStorage.Prefabs.GymProps` remain completely untouched.
- [ ] `Boss_Gym_Intro_Flex`, `Boss_Common_HitFlinch`, `Boss_Gym_Defeat_FallBack`, and Boss Shockwave candidate (`Boss_Common_StompWave` vs `Boss_Common_Cast_Release_Roar`) verified natively (`HasARD = true`, non-frozen, without `LocalMonsterKFS`) on actual skinned `Stage13/Boss` and `Stage15/Boss`, with exact `lengthSec`, `impactNormalized`, fall/groggy floor-trim or hip-compensation details, tail clearance, and recommended `speedMult` recorded.
- [ ] Recommended `podiumScale`, `deckTopY`, timing-ring outer/inner radii, and `40°` pitch / `48°` FOV Glacier R=75 readability verified and recorded in `## Delivery Record`.
- [ ] All temporary Workspace objects removed, Edit camera restored, Cloud Place saved (`save_place`), and `scripts/verify.ps1` exits `0`.
- [ ] `## Delivery Record` below is filled out completely and `Status` updated to `DONE`.

## Delivery Record
### Cloud delivery

Saved place **94325734099221**, version **210** (unpublished). Blender MCP generated the stepped geometry in memory. Studio converted the dimensions to native parts and finished the corners, lights and crest. Only `ServerStorage.Prefabs.GymProps.G08FlexPodium` was added. GymProps went from 15 to 16 children. No writes targeted the original 15. Preview scenes were destroyed, Play stopped and the original Edit CFrame, Focus and 70° FOV restored. Full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exited **0**, 1423/1423 tests in 131 files, formatting, lint and content checks passed.

Scale 1 extents XYZ **15.874132 × 5.360861 × 15.770000** studs. Pivot identity at floor center, front −Z. Transparent PrimaryPart PodiumRoot center Y 0.41, PivotOffset Y −0.41. All 107 parts passed anchored and collision/touch/query/shadow disabled checks. Role counts include the root (23 Base, 32 Trim, 20 Spotlight, 32 Accent). Main deck **0.820** with halo surface at 0.830 and raised front crest outside the standing area.

| Attachment | PodiumRoot local XYZ | Floor-pivot XYZ |
|---|---|---|
| VFX_Center | 0, 0.560, 0 | 0, 0.970, 0 |
| VFX_SpotlightL | −6.026263, 3.784059, 2.311685 | −6.026263, 4.194059, 2.311685 |
| VFX_SpotlightR | 6.026263, 3.784059, 2.311685 | 6.026263, 4.194059, 2.311685 |
| UI_Overhead | 0, 23.090, 0 | 0, 23.500, 0 |

### Glacier trial

Edit captures used WH_RoyalIceTile at R75 (circle and simulated octagon), a 5-stud challenger, 40° pitch, 48° vertical FOV, 68 studs from target at floor +5. The original bear stance hid the lamps. Widening the rear mounts and scaling the bear podium brought both posts into view, though hands can overlap the lamp heads. The octagon, gold trim and top-facing dumbbell read against the ice. The narrow front badge alone is too small at this distance. Both ring colors separate clearly on the front arc. The boss occludes part of the far arc. Keep timing feedback on the near arc. UI_Overhead projects to 11.4% / 21.6% down the viewport at the tested framing.

| Boss | podiumScale | deckTopY above floor | Wait → FlexWindow radii (world studs) |
|---|---:|---:|---:|
| 113 / B13 | 1.22 | 1.0004 | 22 → 12 |
| 115 / B15 | 1.00 | 0.8200 | 22 → 11 |

### Native server Play measurements

Cloned Stage13/Boss and Stage15/Boss at prefab scale ×1.30 / ×0.85, reset body PivotOffset, anchored skinned body, retained HumanoidRigDescription and intact constrained Tail. Direct Animator playback by ID, no AnimationDriver or LocalMonsterKFS lookup. AnimationClipProvider confirmed AnimationRigData on **all six**. Both rigs returned identical track lengths and loop flags. Tail figures are sampled oriented-box lower bounds relative to the deck, with body center at deck + 13 / 8.5 before correction. Excluded the first two Heartbeats on clip changes. These are bone and box proxies, not deformed mesh measurements.

| Clip | lengthSec | Looped | Tail min 113 / 115 | Motion and recommendation |
|---|---:|---|---|---|
| Intro_Flex | 1.9666666984558105 | true | 8.648 / 4.957 | Alternating raised hands, right peak 25.940 / 15.409. Use 1×. |
| HitFlinch | 0.3199999928474426 | false | 9.061 / 5.206 | Brief recoil, right hand Y travel 2.140 / 0.970. Use speedMult 0.58181818 for 0.55 s. |
| Defeat_FallBack | 1.9666666984558105 | **true** | −0.022 / −0.117 | Override Looped=false. Already falls backward. |
| Knockdown_Loop | 1.7200000286102295 | true | 8.343 / 4.560 | Native downed pose applied. See hold limitation below. |
| StompWave | 1.8666666746139526 | false | 5.331 / 2.936 | Right foot peak 8.643 / 5.009. HitStart 0.7333333492, impactNormalized 0.39285715. |
| Cast_Release_Roar | 5.400000095367432 | false | 6.279 / 3.538 | Head excursion 4.491 / 3.020. HitStart 1.8666666746, impactNormalized 0.34567901. |

**Pick StompWave** at speedMult **1.77777778** for 1.05 s and impact near 0.4125 s. Bind to HitStart. Roar needs 5.142857× for the same beat, compressing its longer windup and recovery.

**Standing contact.** Flex raw sole proxy ranged −0.222…−0.172 / −0.061…−0.033. In PreSimulation translate body Y by deckWorldY + rest sole padding − minimum transformed foot/toe Y. Across 255 frames the corrected proxy stayed at 0.000 to three decimals, tail minima 8.853 / 5.003. Release foot locking before the fall.

| Raw Y bounds | Hips | Spine2 | Head | LeftHand | RightHand | LeftFoot | RightFoot |
|---|---|---|---|---|---|---|---|
| Fall 113 | 6.522–13.687 | 5.399–20.172 | 5.726–24.042 | 7.576–21.550 | 6.420–27.121 | 1.515–15.114 | 1.378–15.642 |
| Fall 115 | 3.781–8.214 | 2.744–12.336 | 2.924–14.596 | 4.360–12.623 | 3.703–15.711 | 1.044–8.781 | 0.974–9.089 |
| Knockdown 113 | 7.275 | 7.376 | 6.564 | 8.774–8.775 | 8.781 | 8.130 | 8.130 |
| Knockdown 115 | 4.247 | 4.712 | 4.247 | 5.538–5.539 | 5.543–5.545 | 4.666 | 4.666 |

**Collapse → hold.** Use zero downward trim and no added pitch. Raise the baseline by **0.10 / 0.20 world studs** for the intact tail. Tested fall minima 0.078 / 0.083. Pause the outgoing one-shot at about 97% progress before end reset. Capture hips world frame H₀, fade fall weight to zero and start Knockdown over **0.35 s**. In PreSimulation obtain H = inverse(body) × Hips.TransformedWorldCFrame and set body = H₀ × inverse(H) throughout blend and hold. Over 2.4 s the maximum hip Y step was 0.000122 on both. Hip Y held 6.624 / 3.983, head minima 6.694 / 3.583, tail minima 0.105 / 0.103. Apply to the visual body only. Release compensation on recovery.

**Verification exception for Antigravity / TASK-306.** Knockdown retargets into the downed pose and TimePosition wraps normally. Sustained visible motion during the hold could **not** be confirmed on either rig. The published sequence has 71 keys and about 5° of Head variation. Sampled head orientation stayed constant and forearm variation under 0.05° was negligible. Treat it as a static groggy hold pending retarget review if visible movement is required. No asset IDs or animation data changed.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`GPT-6.3 Astra`** (Codex with Roblox Studio MCP / Blender MCP)
```text
Read docs/tasks/TASK-305.md and docs/ASSET_SPEC.md (§1–§2) and execute strictly within TASK-305's Scope & Files and 3D Asset / Animation Contracts.
Use Roblox Studio MCP (`list_roblox_studios`, `execute_luau`, `screen_capture`, `save_place`; use Blender MCP first if connected, otherwise build high-craft multi-part geometry directly in Studio — zero manual Blender editing) to:
1. Build 1 bodybuilding posing podium prefab under `ServerStorage.Prefabs.GymProps/`: `G08FlexPodium` (bottom-center floor pivot `(0, 0, 0)`, transparent `PodiumRoot` PrimaryPart, `PodiumRole` attributes `Base`/`Trim`/`Spotlight`/`Accent`, `VFX_Center`/`VFX_SpotlightL`/`VFX_SpotlightR`/`UI_Overhead` attachments, low-profile deck `~0.65–0.90` studs, rear-arc twin spotlights, front golden dumbbell crest, and ALL parts `Anchored=true` + `CanCollide/CanTouch/CanQuery/CastShadow=false`). Do NOT modify any of the 15 pre-existing `GymProps`.
2. Verify native Play-mode playback (`HasARD = true`, non-frozen, without `LocalMonsterKFS`) on actual skinned `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`) rigs for:
   - `Boss_Gym_Intro_Flex` (`114998436495204`) on podium
   - `Boss_Common_HitFlinch` (`119819233195556`) — exact `lengthSec`, `looped`, and recommended `speedMult` for a `~0.55s` round-loss flinch
   - `Boss_Gym_Defeat_FallBack` (`124260347745807`) -> `Boss_Common_Knockdown_Loop` (`95498552425853`) — exact `lengthSec`, bone Y bounds, tail clearance, and floor/hip-compensation handling for B13 & B15
   - Boss shockwave comparison: `Boss_Common_StompWave` (`120799737564174`) vs `Boss_Common_Cast_Release_Roar` (`74912150075549`) — recommend best clip, `impactNormalized`, and `speedMult` for a `~0.90–1.15s` flex shockwave
3. Verify Glacier R=75 layout, `podiumScale`, `deckTopY`, and timing-ring outer/inner radii readability at `40°` pitch / `48°` FOV.
4. Remove all temporary Workspace clones/markers, restore Edit camera, call `save_place`, run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, fill in `## Delivery Record` in `docs/tasks/TASK-305.md`, and update `Status` to `DONE`.
Do NOT edit any Luau scripts under `src/`, tests under `tests/`, `.xlsx`/`.csv` files, `Boss.model.json`, or `default.project.json` (handled by TASK-306..308). Do NOT update `docs/HANDOFF.md` unless recording an unresolved Studio watchlist item.
```
