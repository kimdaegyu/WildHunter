# TASK-292: G06 Treadmill Overdrive Prop Prefab, Run/Flail Clips & B13/B15 Rig/Foot-Contact Verification

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(Blender MCP / Roblox Studio MCP 3D overdrive treadmill craft, native `HasARD = true` verification of running & backward-flail clips on skinned `Stage13/Boss` & `Stage15/Boss`, foot-to-belt contact elevation, melee Speed-Button hitbox reachability, and rear wall-crash readability)*
- **Fallback Escalation**: Report blockers (e.g., frozen clip with `HasARD = false`, severe handrail/deck clipping on `Stage13/Boss` or `Stage15/Boss`, or Blender MCP issue) to Antigravity (`Gemini Neon`).
- **Status**: DONE
- **Pillar**: BossAction / Art

## 1. Goal (1-2 sentences)
Author the dedicated combat treadmill prefab (`ServerStorage.Prefabs.GymProps.G06OverdriveTreadmill`) with a bottom-center floor pivot, melee-targetable front Speed Console `Hitbox`, and distinct animated belt slats/LED display/glowing Speed `+` button for **G06: Treadmill Overdrive (`러닝머신 폭주`)**, and verify native Play-mode playback (`HasARD = true`), belt foot-contact height, running-to-999 flail clip suitability, and top-down (`40°` pitch / `48°` FOV) console & wall-crash readability on skinned `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`) rigs so `TASK-293` has exact measured constants.

## 2. Scope & Files
### Create / Modify (Roblox Studio Cloud Place + Delivery Record)
- **Roblox Studio Cloud Place** (`ServerStorage.Prefabs.GymProps/` — automatically mirrored to `ReplicatedStorage.Prefabs.GymProps/` by `PrefabRegistry.init()`; NEVER map into `default.project.json`):
  1. `ServerStorage.Prefabs.GymProps.G06OverdriveTreadmill` *(NEW dedicated combat treadmill prefab for G06 Treadmill Overdrive — oversized high-contrast gym steel chassis, chevron running belt slats, angled LED speed display, oversized glowing Speed `+` button console, and query-only `Hitbox` PrimaryPart)*
- **Repo (ONLY this ticket's Delivery Record — unless a clip lacks `HasARD = true` and requires a new published animation entry)**:
  - `docs/tasks/TASK-292.md` *(fill out `## Delivery Record` with saved place version, treadmill scale-1.0 extents, `beltTopY`, `bossDeckOffsetZ`, `Hitbox` local bounds/offset, `treadmillScale` for B13 & B15, native `HasARD` + `lengthSec` measurements for running & flail clips, recommended speed-tier playback multipliers for `10/20/40/80/999`, and rear wall-crash clearance notes for `TASK-293`)*

### Out of Scope (Do NOT touch)
- All existing `ServerStorage.Prefabs.GymProps` (`EgoMirror`, `EgoMirrorShard`, `G03OverloadBarbell`, `G03WeightPlate`, `G01ProteinShaker`, `G04DisasterKettlebell`, `Barbell`, `Kettlebell`, `OfflineGoldDumbbell`, or any Pen stations)
- Any Luau code under `src/` or tests under `tests/` (`TASK-293`, `TASK-294`, `TASK-295`)
- Any Excel sheets (`*.xlsx`) or localization CSV (`src/localization/WildHunter.csv`)
- `default.project.json`, `PrefabRegistry.luau`, or `Boss.model.json` *(do NOT touch `Boss.model.json` unless a verified clip fails `HasARD = true` and needs a newly published replacement)*
- Any manual Blender editing by the user (use Blender MCP first if connected, otherwise build high-craft multi-part geometry directly via Roblox Studio MCP)

## 3. Reference
- Design & Art Direction: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 4 `G06 Treadmill Overdrive`, Section 5 `애니메이션과 모델 제작`)
- Rig & Animation Contract: `docs/ASSET_SPEC.md` (Skinned `MeshPart` + `mixamorig:*` `Bone` + `HumanoidRigDescription` + `AnimationRigData` `HasARD = true`)
- Existing Attackable Gym Prop Contract: `docs/tasks/TASK-276.md` (`EgoMirror` bottom-center pivot facing `-Z`, invisible query-only `Hitbox` `PrimaryPart` with `CanQuery = true, CanCollide = false`, non-colliding visuals)
- Target Boss Baseline (`DungeonDataSheet.txt` / `Boss.model.json`):
  - `Stage13/Boss` (monsterId `113`, Polar Bear): `BossScale = 1.30`, Arena `Circle`, `Diameter = 150` (`R = 75`)
  - `Stage15/Boss` (monsterId `115`, Cute Pomeranian): `BossScale = 0.85`, Arena `Octagon`, `Diameter = 150` (`R = 75`)
  - Existing clips to verify natively (`HasARD = true`):
    - `Boss_Common_Walk_Loop` = `rbxassetid://123942644802599` (registered in `Boss.model.json` & `BossClipTimingConfig` as `0.867s`, looped)
    - `Boss_Common_Chase_Loop` = `rbxassetid://78358193598999` (registered in `Boss.model.json`)
    - `Boss_Common_Charge_Sprint_Loop` = `rbxassetid://92884287741841` (registered in `Boss.model.json` & `BossClipTimingConfig` as `1.067s`, looped)
    - `Boss_Common_Knockdown_Flail_Loop` = `rbxassetid://78645707892974` (registered in `Boss.model.json` & `BossClipTimingConfig` as `0.800s`, looped — candidate for backward airborne launch at speed `999`!)
    - Wall-crash knockdown (already verified `HasARD = true` in `TASK-280`): `Boss_Gym_Defeat_FallBack` = `rbxassetid://124260347745807`

## 4. Specification & 3D Asset / Animation Contracts

### A. Prefab — `ServerStorage.Prefabs.GymProps.G06OverdriveTreadmill`
- **Hierarchy, Pivot & Front/Rear Axis Contract (CRITICAL for Server Placement & Melee Hitbox)**:
  - `Model.Name = "G06OverdriveTreadmill"`
  - `Model.PrimaryPart = Hitbox` (invisible `Part`, `Transparency = 1`, `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = true`, `CastShadow = false`).
  - **Bottom-Center Floor Pivot & Axis Alignment**:
    - Configure `Model.WorldPivot` / `Hitbox.PivotOffset` so the model's pivot sits at the **bottom-center floor contact `(0, 0, 0)`** of the full treadmill footprint:
      - Local **`-Z`**: **Front** (Speed Console + glowing Speed `+` Button + Boss running facing direction). When server places the treadmill via `CFrame.lookAt(Vector3.new(x, floorY, z), Vector3.new(arenaCenterX, floorY, arenaCenterZ))`, the front Speed Console faces **inward toward the arena center** so melee players can run straight up to whack the Speed Button!
      - Local **`+Z`**: **Rear** (Open belt exit + backward overdrive launch lane pointing cleanly toward the outer arena wall!).
      - Local **`±X`**: Left/Right safety handrails.
      - Local **`+Y`**: Upward from arena floor (`Y = 0`).
  - **`Hitbox` Placement (Melee Speed-Button Target)**:
    - Size and position `Hitbox` generously around the **front Speed Console & Speed `+` Button zone** (e.g., spanning console width + generous side/front reach padding so players approaching from the front or either side of the console register melee hits cleanly via `BossGimmickTarget` without colliding with the boss on the belt). Keep `Hitbox.PivotOffset` pointed back to `(0, 0, 0)` floor center so `Model:PivotTo(...)` remains exact!
  - **Target Base Dimensions (at Scale `1.0`, tune during B13/B15 fit check and record exact extents)**:
    - Width (`X`): `~10.0–11.5` studs (inner belt width wide enough for `Stage13/Boss` & `Stage15/Boss` stride without handrail clipping)
    - Deck Length (`Z`): `~14.0–16.0` studs (ample running deck + angled front console + clear rear exit lip)
    - Deck / Belt Top Height (`beltTopY`): `~1.0–1.4` studs above floor (`Y = 0`)
    - Console Top Height (`Y`): `~7.5–9.0` studs (angled display readable from `40°` top-down camera without hiding the boss's face!)
- **Visual Craft & Top-Down Readability (`TreadmillRole` attribute on EVERY visible `BasePart`)**:
  - `"Frame"`: Heavy gunmetal / charcoal gym steel deck chassis, side skirts, front motor hood, and sloped console uprights (high contrast against B13/B15 snow & royal ice floors).
  - `"Belt"`: Dark textured rubber belt base deck.
  - `"BeltSlat"`: **6–8 distinct transverse tread slats / chevron bars** evenly spaced along the running belt (each also tagged with integer attribute `BeltSlatIndex = 1..N`) so client VFX can visibly scroll/flash belt speed from `10 → 20 → 40 → 80 → 999`!
  - `"Rail"`: Left and right metallic/accent safety handrails flanking the front half of the belt (positioned outside the boss's arm swing envelope).
  - `"Console"`: Front control deck angled `~35–45°` upward toward the top-down camera.
  - `"Display"`: Dark glossy recessed LED screen plate on the console face (for top-down speed display readability).
  - `"SpeedButton"`: Oversized chunky glowing **SPEED `+` button pad** on the front/top of the console (neon lime-green default color at scale 1.0, designed for client VFX to tint lime → yellow → orange → hazard red as speed escalates `10 → 20 → 40 → 80 → 999`!).
  - `"Accent"`: High-contrast amber/gold Gymnimals hazard trim stripes along the rear deck lip and console edges.
- **Required Attachments (parented to `Hitbox`, with exact local positions relative to model floor pivot recorded)**:
  - `BossBeltAnchor`: centered on the running belt top surface (`(0, beltTopY, bossDeckOffsetZ)`, facing `-Z`) where the boss's feet plant while running.
  - `VFX_Console`: centered on the glowing `SpeedButton` face (for hit sparks, speed-up bursts, and overdrive arcs).
  - `VFX_BeltRear`: at the rear belt exit lip `(0, beltTopY, rearLipZ)` (for friction smoke, rubber sparks, and `999` launch blast).
  - `UI_Overhead`: above the console apex (e.g. `(0, consoleTopY + 1.8, consoleZ)`) for the stud-scaled speed readout `BillboardGui`.
- **Collision / Physics Flags**:
  - ALL visible parts: `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false`.
  - `Hitbox`: `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = true`, `CastShadow = false`, `Transparency = 1`.

### B. Native Play-Mode Animation Verification on `Stage13/Boss` & `Stage15/Boss` (CRITICAL)
Run Play-mode server verification on cloned skinned `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`) (`HumanoidRigDescription`, WITHOUT `AnimationDriver` or `LocalMonsterKFS`):
1. **Running / Sprinting Loop Candidates**:
   - `Boss_Common_Walk_Loop` (`rbxassetid://123942644802599`)
   - `Boss_Common_Chase_Loop` (`rbxassetid://78358193598999`)
   - `Boss_Common_Charge_Sprint_Loop` (`rbxassetid://92884287741841`)
   - Confirm **`HasARD = true`**, non-frozen bone motion, `lengthSec`, `looped` status, and foot-contact vertical excursion on BOTH `Stage13/Boss` and `Stage15/Boss`.
   - Recommend the best clip (or Walk/Chase -> Sprint transition) and exact `speedMult` progression for speed tiers **`10 → 20 → 40 → 80 → 999`** (e.g., light jog at `10`, brisk run at `20`, frantic sprint at `40`/`80`, cartoon overdrive blur right before `999` launch!).
2. **Backward Overdrive Launch / Flail Clip**:
   - `Boss_Common_Knockdown_Flail_Loop` (`rbxassetid://78645707892974`):
     - Confirm **`HasARD = true`**, non-frozen bone motion, `lengthSec`, and `looped` on BOTH `Stage13/Boss` and `Stage15/Boss`.
     - Confirm it reads clearly as comedic mid-air flailing while flying backward off the belt toward the arena wall before slamming into `Boss_Gym_Defeat_FallBack` (`124260347745807`).

### C. Foot Contact, Console Reachability & Top-Down Wall-Crash Trial
1. **Belt Fit & Foot Grounding (`Stage13/Boss` `1.30x` & `Stage15/Boss` `0.85x`)**:
   - Place `G06OverdriveTreadmill` on a simulated R=75 Glacier floor (`WH_RoyalIceTile`) at `treadmillDist = 28` studs from center (`28/75` of `R`), facing inward (`-Z` toward `(0, 0, 0)`, rear `+Z` pointing toward outer wall `47` studs behind).
   - Seat both `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`) on `BossBeltAnchor` (`floorY + beltTopY * treadmillScale`), step running frames, and verify:
     - Feet plant cleanly on the running belt (no floating gap or deep sink into the deck).
     - Handrails clear boss torso/arms without heavy clipping.
     - Console does NOT block the boss's face from a `40°` pitch / `48°` FOV top-down camera.
     - Front `Hitbox` (`SpeedButton` console) is clearly accessible to melee players on the front/sides without overlapping the boss's hurtbox center.
   - Record recommended **`treadmillScale`** (B13, B15, plus general `bossScale` formula), **`beltTopY`**, **`bossDeckOffsetZ`**, **`consoleHitboxCenterLocal`**, **`consoleHitboxSize`**, and **`treadmillDistRatio`** (`~28/75`).
2. **Rear Wall-Crash Launch Readability (`40°` pitch / `48°` FOV)**:
   - Stage a quick visual check of the boss mid-flight behind the belt (`+Z`, `Boss_Common_Knockdown_Flail_Loop`) and rebounding cleanly off the outer R=75 wall into `Boss_Gym_Defeat_FallBack` (`~10–14` studs inside wall so melee players have full access during `GroggyExpose`).
3. **Cleanup, Save & Verify**:
   - Confirm ALL pre-existing `GymProps` (`EgoMirror`, `EgoMirrorShard`, `G03OverloadBarbell`, `G03WeightPlate`, `G01ProteinShaker`, `G04DisasterKettlebell`, `Barbell`, `Kettlebell`, `OfflineGoldDumbbell`) are completely unmodified.
   - Remove ALL temporary preview clones/markers from `Workspace`, restore Edit camera, and call `save_place`.
   - Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` (must exit `0`).

## 5. Acceptance Criteria
- [ ] `ServerStorage.Prefabs.GymProps.G06OverdriveTreadmill` exists with bottom-center floor pivot `(0, 0, 0)` facing `-Z` (console front) / `+Z` (rear launch exit), invisible query-only `Hitbox` `PrimaryPart` (`CanQuery = true`, `CanCollide = false`), `TreadmillRole` attributes (`Frame`, `Belt`, `BeltSlat` + `BeltSlatIndex`, `Rail`, `Console`, `Display`, `SpeedButton`, `Accent`), `BossBeltAnchor`/`VFX_Console`/`VFX_BeltRear`/`UI_Overhead` attachments, and all visible parts `Anchored = true` + `CanCollide/CanTouch/CanQuery/CastShadow = false`.
- [ ] All pre-existing `ServerStorage.Prefabs.GymProps` remain completely untouched.
- [ ] Running clips (`Boss_Common_Walk_Loop`, `Boss_Common_Chase_Loop`, `Boss_Common_Charge_Sprint_Loop`) and `Boss_Common_Knockdown_Flail_Loop` verified natively (`HasARD = true`, non-frozen, without `LocalMonsterKFS`) on actual skinned `Stage13/Boss` and `Stage15/Boss`, with exact `lengthSec`, `looped`, and recommended speed-tier clip/playback mapping recorded.
- [ ] Per-rig `treadmillScale`, `beltTopY`, `bossDeckOffsetZ`, `Hitbox` local bounds/offset, `treadmillDistRatio`, and top-down (`40°` pitch / `48°` FOV) foot-contact / console-reachability / wall-crash readability recorded in `## Delivery Record`.
- [ ] All temporary Workspace objects removed, Edit camera restored, Cloud Place saved (`save_place`), and `scripts/verify.ps1` exits `0`.
- [ ] `## Delivery Record` below is filled out completely and `Status` updated to `DONE`.

## Delivery Record
### Cloud delivery

Roblox place `94325734099221`, **version 206** (save_place returned Saved). Blender MCP generated and checked a temporary mesh layout, then Studio MCP built native parts from its dimensions and transforms. The temporary Blender mesh was removed. Only `ServerStorage.Prefabs.GymProps.G06OverdriveTreadmill` was added. All ten prior siblings, including PullUpBar, retained their names and descendant counts. No writes targeted them.

- Identity floor pivot, inward −Z, open +Z. Visible XYZ bounds at 1× are 11.60 × 8.34392 × 15.60 studs including axle caps. Model bounds including query padding are 12 × 8.40 × 15.60, centered at (0, 4.20, 0).
- Checked all 74 visuals for anchored, collision/touch/query/shadow off. Frame 27, Belt 1, BeltSlat 8 (indices 1–8, 1.72 pitch), Rail 6, Console 5, Display 1, SpeedButton 1, Accent 25. Console tilt 40°. Tint Boost for speed changes.
- Transparent anchored query-only PrimaryPart `Hitbox` has `consoleHitboxCenterLocal = (0,4.3,-5.8)`, `consoleHitboxSize = (12,8.2,4)`, PivotOffset translation (0,−4.3,5.8). Front and both side rays at floor +3 hit the console on both scales, including a repeat after final bounds adjustment. Rear query plane at −3.8 leaves 5.35 scale units before the boss center. This verifies geometry only. Melee routing belongs to later tickets.
- Hitbox attachment positions in **model floor space** are BossBeltAnchor (0,1.28,1.55), VFX_Console (−2.72,7.290609,−6.916167), VFX_BeltRear (0,1.28,7.67), UI_Overhead (0,10.15,−5.76). Use scaled WorldCFrames directly.

### TASK-293 placement and motion

Use `treadmillDistRatio = 28/75` and aim at arena center. For these 20-stud source meshes use `treadmillScale = 2 * bossScale`. Scale the boss relative to its imported GetScale(). With identity body PivotOffset, add half the scaled body height above the belt anchor, then subtract the contact trim below. All distances are studs.

| Rig | bossScale | treadmillScale | beltTopY | bossDeckOffsetZ | Anchor radius | Walk / Chase / Sprint downward trim |
|---|---:|---:|---:|---:|---:|---|
| Base treadmill | — | 1 | 1.28 | +1.55 | 29.55 | — |
| B13 | 1.30 | 2.60 | 3.328 | +4.030 | 32.030 | 0.45 / 0.11 / 0.46 |
| B15 | 0.85 | 1.70 | 2.176 | +2.635 | 30.635 | 0.26 / 0.10 / 0.25 |

Direct Play server Animator:LoadAnimation on cloned Stage13/Boss and Stage15/Boss with HumanoidRigDescription. No AnimationDriver or LocalMonsterKFS lookup. Published KeyframeSequences each contained AnimationRigData. Sprint and Flail initially returned zero lengths after metadata inspection. Fresh Play with direct ID loading resolved both. Length and loop values below matched on both rigs.

| Boss_Common clip | Asset ID | lengthSec | Looped | HasARD | Left hand displacement B13 / B15 | Lower foot Y range B13 / B15 |
|---|---:|---:|---|---|---|---|
| Walk_Loop | 123942644802599 | 0.8666666746139526 | true | true | 7.237 / 4.104 | 1.308–2.514 / 0.759–1.547 |
| Chase_Loop | 78358193598999 | 0.8799999952316284 | true | true | 9.891 / 5.783 | 0.974–1.889 / 0.601–1.095 |
| Charge_Sprint_Loop | 92884287741841 | 1.0666667222976685 | true | true | 13.185 / 7.537 | 1.325–3.949 / 0.745–2.284 |
| Knockdown_Flail_Loop | 78645707892974 | 0.800000011920929 | true | true | 9.043 / 4.985 | 0.492–3.465 / 0.331–2.228 |

Sampled 58–77 Heartbeats per clip per rig at 1×. Displacement is maximum distance from the initial hand sample. Y is the lowest of both Foot and ToeBase bones each frame above the slats before trim. Trim estimates use the resting toe-to-sole offsets 0.863 / 0.498. Preserve airborne stride lift. Maximum running hand/forearm |X| was 11.516 / 6.746 versus inner cuff 12.259 / 8.016. No heavy rail intersection, obvious planted-foot gap or deep sinking in sampled running views.

Recommended tiers **10** Walk ×1.05, **20** Chase ×1.15, **40** Sprint ×1.35, **80** Sprint ×1.80, **999** Sprint ×2.20 until release, then Flail ×1.30 airborne and Boss_Gym_Defeat_FallBack (124260347745807) ×1.00 on impact. These are playback recommendations, not gameplay timers.

### Glacier trial and cleanup

Play client captures at 40° pitch / 48° FOV on WH_RoyalIceTile, R=75 with local circle and octagon wall segments. Front-quarter views kept the faces and luminous plus distinct. Rear lip radii 47.942 / 41.039 leave 27.058 / 33.961 to the wall. At radius 53 with 10 studs of lift, raised arms and bent legs read clearly against the ice. Trial wall contact used radius 75 minus half body depth.

**Rebound correction for TASK-293** — A straight root landing at radius 63 pushed hands through the wall. Turn along the wall and compensate animated Hips translation during FallBack. In arena-centered treadmill axes, tested late FallBack Hips targets were B13 (−3,3.4,61) with +101° Y rotation and B15 (0,2.2,63) with +90°. These leave about 14 / 12 studs to the wall. Furthest sampled bone radii were 71.73 / 68.69. Clear the machine after launch before GroggyExpose, especially on B13 where the inward hand otherwise reaches the rear corner. Corrected poses left the torso accessible. These were staged poses and a Play rebound trial. Runtime interpolation and combat are outside this ticket.

Play stopped, trial models absent, final query clones destroyed. Edit camera CFrame, Focus and 70° FOV matched the original. Full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` passed with exit 0, 1364/1364 tests across 131 files, including formatting, lint and content checks. The first sandbox attempt could not fetch Selene's API dump and the network-enabled retry passed.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`GPT-6.3 Astra`** (Codex with Roblox Studio MCP / Blender MCP)
```text
Read docs/tasks/TASK-292.md and docs/ASSET_SPEC.md (§1–§2) and execute strictly within TASK-292's Scope & Files and 3D Asset / Animation Contracts.
Use Roblox Studio MCP (`list_roblox_studios`, `execute_luau`, `screen_capture`, `save_place`; use Blender MCP first if connected, otherwise build high-craft multi-part geometry directly in Studio — zero manual Blender editing) to:
1. Build `ServerStorage.Prefabs.GymProps.G06OverdriveTreadmill` (bottom-center floor pivot `(0, 0, 0)`, console front facing `-Z`, open rear launch exit facing `+Z`, invisible query-only `Hitbox` PrimaryPart over the front Speed Console with `CanQuery=true` and `CanCollide=false`, `TreadmillRole` attributes `Frame`/`Belt`/`BeltSlat`(+`BeltSlatIndex`)/`Rail`/`Console`/`Display`/`SpeedButton`/`Accent`, `BossBeltAnchor`/`VFX_Console`/`VFX_BeltRear`/`UI_Overhead` attachments, and all visible parts `Anchored=true` + `CanCollide/CanTouch/CanQuery/CastShadow=false`). Do NOT modify any pre-existing `GymProps`.
2. Verify native Play-mode playback (`HasARD = true`, non-frozen, without `LocalMonsterKFS`) of `Boss_Common_Walk_Loop` (`123942644802599`), `Boss_Common_Chase_Loop` (`78358193598999`), `Boss_Common_Charge_Sprint_Loop` (`92884287741841`), and `Boss_Common_Knockdown_Flail_Loop` (`78645707892974`) on actual skinned `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`) rigs; record exact `lengthSec`, `looped`, and recommended clip + playback speeds for tiers `10 / 20 / 40 / 80 / 999`.
3. Verify belt foot-contact elevation (`beltTopY`), handrail clearance, front console reachability, per-rig `treadmillScale`, `bossDeckOffsetZ`, `Hitbox` local offset/size, and `40°` pitch / `48°` FOV Glacier R=75 readability (running on belt + rear launch flail + wall rebound).
4. Remove all temporary Workspace clones/markers, restore Edit camera, call `save_place`, run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, fill in `## Delivery Record` in `docs/tasks/TASK-292.md`, and update `Status` to `DONE`.
Do NOT edit any Luau scripts under `src/`, tests under `tests/`, `.xlsx`/`.csv` files, or `default.project.json` (handled by TASK-293..295). Do NOT update `docs/HANDOFF.md` unless recording an unresolved Studio watchlist item.
```
