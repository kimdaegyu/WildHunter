# TASK-288: G04 Kettlebell Disaster Prop Prefab, KettlebellSwing & Off-Balance Rig Verification (B13/B15)

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(Blender MCP / Roblox Studio MCP 3D combat kettlebell craft, native `HasARD = true` verification of `Boss_Gym_Exercise_KettlebellSwing` and off-balance stumble clips on skinned `Stage13/Boss` & `Stage15/Boss`, and two-hand `KettlebellGrip` / release-point / trajectory readability measurements)*
- **Fallback Escalation**: Report blockers (e.g., frozen clip with `HasARD = false`, severe floor/leg clipping on `Stage13/Boss` or `Stage15/Boss`, or Blender MCP issue) to Antigravity (`Gemini Neon`).
- **Status**: DONE
- **Pillar**: BossAction / Art

## 1. Goal (1-2 sentences)
Author the dedicated oversized combat kettlebell prefab (`ServerStorage.Prefabs.GymProps.G04DisasterKettlebell`) matching `BossCutsceneDriver`'s existing `BothKettlebell` / `KettlebellGrip` contract without modifying the Pen `Kettlebell`, and verify native Play-mode playback (`HasARD = true`), exact swing/slip-release timestamps, two-hand grip alignment, off-balance stumble clip suitability, and top-down trajectory readability on both skinned `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`) rigs so `TASK-289` has exact measured constants.

## 2. Scope & Files
### Create / Modify (Roblox Studio Cloud Place + Delivery Record)
- **Roblox Studio Cloud Place** (`ServerStorage.Prefabs.GymProps/` — automatically mirrored to `ReplicatedStorage.Prefabs.GymProps/` by `PrefabRegistry.init()`; NEVER map into `default.project.json`):
  1. `ServerStorage.Prefabs.GymProps.G04DisasterKettlebell` *(NEW dedicated combat kettlebell prefab for G04 Kettlebell Disaster — oversized, high-contrast iron + molten-amber/gold rune hazard band for top-down trajectory readability on icy B13/B15 floors)*
- **Repo (ONLY this ticket's Delivery Record — unless a clip lacks `HasARD = true` and requires a new published animation entry)**:
  - `docs/tasks/TASK-288.md` *(fill out `## Delivery Record` with saved place version, kettlebell extents / `restOffsetY` / `bodyRadiusStuds`, measured `Boss_Gym_Exercise_KettlebellSwing` duration & `swingBottomSec` / `swingReleaseSec` + release height/forward offset, off-balance stumble clip recommendation & native `HasARD` check, and per-species B13/B15 `kettlebellScale` & `KettlebellGrip` spec for `TASK-289`)*

### Out of Scope (Do NOT touch)
- Existing `ServerStorage.Prefabs.GymProps.Kettlebell` (1F Pen workout prop — Pen regression safety!), `Barbell`, `Dumbbell`, `EgoMirror`, `EgoMirrorShard`, `G03OverloadBarbell`, `G03WeightPlate`, `G01ProteinShaker`, or any Pen stations
- Any Luau code under `src/` or tests under `tests/` (`TASK-289`, `TASK-290`, `TASK-291`)
- Any Excel sheets (`*.xlsx`) or localization CSV (`src/localization/WildHunter.csv`)
- `default.project.json`, `PrefabRegistry.luau`, or `Boss.model.json` *(do NOT touch `Boss.model.json` unless a verified clip fails `HasARD = true` and needs a newly published replacement)*
- Any manual Blender editing by the user (use Blender MCP first if connected, otherwise build high-craft multi-part geometry directly via Roblox Studio MCP)

## 3. Reference
- Design & Art Direction: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 4 `G04 Kettlebell Disaster`, Section 5 `애니메이션과 모델 제작`)
- Rig & Animation Contract: `docs/ASSET_SPEC.md` (Skinned `MeshPart` + `mixamorig:*` `Bone` + `HumanoidRigDescription` + `AnimationRigData` `HasARD = true`)
- Existing Two-Hand Kettlebell Swing Contract (CRITICAL — already live in client driver!):
  - `src/ReplicatedStorage/Shared/Rules/BossCutsceneRules.luau` (`computeKettlebellSwingFrame`, lines 939–1010):
    - Expects handle width along local **`±X`** (`rightAxis`), heavy bell hanging below handle along **`-Y`** (`+Y` = handle top / `upAxis`), and front/back emblem faces along **`±Z`** (`backAxis`).
  - `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossCutsceneDriver.luau` (`pivotKettlebellToHands`, `GymHandSide = "BothKettlebell"`, attachment lookup `"KettlebellGrip"`).
- Target Boss Baseline (`DungeonDataSheet.txt` / `Boss.model.json`):
  - `Stage13/Boss` (monsterId `113`, Polar Bear): `BossScale = 1.30`, Arena `Circle`, `Diameter = 150` (`R = 75`)
  - `Stage15/Boss` (monsterId `115`, Cute Pomeranian): `BossScale = 0.85`, Arena `Octagon`, `Diameter = 150` (`R = 75`)
  - Existing clips to verify natively (`HasARD = true`):
    - `Boss_Gym_Exercise_KettlebellSwing` = `rbxassetid://129712148228984` (already registered in `Boss.model.json`)
    - Off-balance / stumble candidates (already registered in `Boss.model.json`):
      - `Boss_102_P002_TailBrokenStumble` = `rbxassetid://133340348846118`
      - `Boss_Common_Stun_Loop` = `rbxassetid://112182700239913`
      - `Boss_Common_Brake` = `rbxassetid://101378532572389`
    - Knockdown fall-back (already verified `HasARD = true` in `TASK-280`):
      - `Boss_Gym_Defeat_FallBack` = `rbxassetid://124260347745807`

## 4. Specification & 3D Asset / Animation Contracts

### A. Prefab — `ServerStorage.Prefabs.GymProps.G04DisasterKettlebell`
- **Hierarchy, Orientation & PrimaryPart Contract (CRITICAL for `BossCutsceneDriver`)**:
  - `Model.Name = "G04DisasterKettlebell"`
  - `Model.PrimaryPart = KettlebellBody` (heavy beveled cast-iron cannonball body with flat resting base at `-Y`, centered at local `(0, 0, 0)` in XZ, **`PivotOffset = CFrame.identity`** — do NOT shift `PrimaryPart.PivotOffset` away from identity!).
  - **Local Axis Alignment (MUST match `BossCutsceneRules.computeKettlebellSwingFrame`)**:
    - **`±X`**: Wide two-hand arched iron handle span (`rightAxis`).
    - **`+Y`**: Up through handle arch; **`-Y`**: Down to flat resting base of bell (`upAxis`).
    - **`±Z`**: Front & back emblem medallions (`Gymnimals` dumbbell/heavy-weight emblem, `backAxis`).
  - Record exact scale-1.0 bounding box XYZ, **`restOffsetY`** (distance from flat bottom base to `KettlebellBody` pivot center at scale `1.0` so placing upright at `floorY + restOffsetY * kettlebellScale` sits flush on the arena floor), and **`bodyRadiusStuds`** (visual/collision sphere radius of the bell body at scale `1.0`).
- **Visual Craft & Top-Down Combat Readability (`KettlebellRole` attribute on EVERY `BasePart`)**:
  - `"Body"`: Heavy dark cast-iron / gunmetal faceted kettlebell sphere with beveled flat base and embossed front/back weight medallions so it reads unmistakably as a dangerous heavy gym cannonball rather than a boulder.
  - `"Handle"`: Thick forged iron two-hand arch handle with high-visibility chalked/wrapped center grip zone wide enough for both boss hands.
  - `"Accent"`: High-contrast molten-amber / hazard-orange glowing rune ring or weight band around the bell equator (`Color3` warm amber/orange/gold with subtle neon/metallic pop) so the flying and bouncing kettlebell stands out sharply from `40°` top-down camera against icy white/blue B13 and B15 floors!
- **Required Attachments (parented to `KettlebellBody`)**:
  - `KettlebellGrip`: centered on the horizontal top bar of the handle, oriented with `CFrame.identity` rotation (local `+X` along handle, `+Y` up, `+Z` back) so `BossCutsceneDriver.pivotKettlebellToHands` (`targetCf * gripOffset:Inverse()`) hangs the bell cleanly from both palms with zero twist.
  - `VFX_Origin`: at local `(0, 0, 0)` (bell center — used for flying trail, slip sparks, wall-bounce flash, and ground-slam ring).
  - `UI_Overhead`: above the handle apex (e.g. `(0, topY + 1.4, 0)`).
- **Collision / Physics Flags on ALL Parts**:
  - `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false` (server rules handle projectile line & bounce hit detection deterministically; the visual prop must NEVER physically block players).

### B. Native Play-Mode Animation Verification on `Stage13/Boss` & `Stage15/Boss` (CRITICAL)
Run Play-mode server verification on cloned skinned `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`) (`HumanoidRigDescription`, WITHOUT `AnimationDriver` or `LocalMonsterKFS`):
1. **`Boss_Gym_Exercise_KettlebellSwing` (`rbxassetid://129712148228984`)**:
   - Confirm **`HasARD = true`** and non-frozen bone motion on BOTH `Stage13/Boss` and `Stage15/Boss`.
   - Measure and record exact:
     - `lengthSec` at `1.0x`, `looped` status, endpoint continuity (frame 0 vs last frame), and any existing `KeyframeMarker`s.
     - **`swingBottomSec`**: timestamp per cycle where hands/bell reach lowest point between the legs (check floor clearance at `swingBottomSec`).
     - **`swingReleaseSec`**: timestamp per cycle where arms swing forward-upward to peak forward momentum (optimal moment for the kettlebell to **slip out of the boss's hands and launch forward!**).
     - Record approximate release world offset in boss-local axes divided by `BossScale` (`releaseForwardOffset`, `releaseHeightOffset`) so server projectile launch originates cleanly from the hands at `swingReleaseSec`.
2. **Off-Balance Stumble Clip Evaluation (`Boss_102_P002_TailBrokenStumble`, `Boss_Common_Stun_Loop`, `Boss_Common_Brake`)**:
   - Verify `HasARD = true`, non-frozen bone motion, `lengthSec`, and `looped` on `Stage13/Boss` and `Stage15/Boss` for the stumble candidates.
   - Recommend the single clearest clip (or short entry + loop pair, e.g., `Boss_Common_Brake` recoil -> `Boss_Common_Stun_Loop` dizzy sway, or `Boss_102_P002_TailBrokenStumble`) that visually reads as **"lost balance after slipping the kettlebell — hit me to knock me down!"** without looking identical to death or tail break.

### C. Grip Fit, Floor Clearance & Top-Down Trajectory Trial
1. **Two-Hand Grip Alignment (`Stage13/Boss` `1.30x` & `Stage15/Boss` `0.85x`)**:
   - Drive `G04DisasterKettlebell` using the exact `BossCutsceneRules.computeKettlebellSwingFrame` + `KettlebellGrip` math at `swingBottomSec` and `swingReleaseSec` on both rigs.
   - Verify both hands sit cleanly on the handle, zero severe torso/leg/floor penetration, and record recommended per-rig **`kettlebellScale`** (B13, B15, plus general formula) and whether B15 needs any `KettlebellGrip` override on clone.
2. **Arena Floor Drop & Flight Readability (`40°` pitch / `48°` FOV)**:
   - Inspect `G04DisasterKettlebell` resting on a Glacier R=75 test floor (drop distance ~`36–44` studs from center, boss approaching from center) and mid-flight at `Y = floorY + 3..5` studs from `40°` pitch / `48°` FOV. Confirm the oversized iron silhouette + amber/orange hazard band reads cleanly against B13/B15 ice floors.
3. **Cleanup, Save & Verify**:
   - Confirm ALL existing `GymProps` (`Kettlebell`, `Barbell`, `Dumbbell`, `EgoMirror`, `EgoMirrorShard`, `G03OverloadBarbell`, `G03WeightPlate`, `G01ProteinShaker`) are completely unmodified.
   - Remove ALL temporary preview clones/markers from `Workspace`, restore Edit camera, and call `save_place`.
   - Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` (must exit `0`).

## 5. Acceptance Criteria
- [x] `ServerStorage.Prefabs.GymProps.G04DisasterKettlebell` exists with `PrimaryPart = KettlebellBody` (identity `PivotOffset`), local axis convention (`±X` handle, `-Y` bell base, `±Z` emblems), `KettlebellRole` attributes (`Body`, `Handle`, `Accent`), `KettlebellGrip`/`VFX_Origin`/`UI_Overhead` attachments, and all parts `Anchored = true` + `CanCollide/CanTouch/CanQuery/CastShadow = false`.
- [x] Existing `ServerStorage.Prefabs.GymProps.Kettlebell` (and all other `GymProps`) remain completely untouched.
- [x] `Boss_Gym_Exercise_KettlebellSwing` (`rbxassetid://129712148228984`) verified natively (`HasARD = true`, non-frozen, without `LocalMonsterKFS`) on actual skinned `Stage13/Boss` and `Stage15/Boss`, with exact `lengthSec`, `swingBottomSec`, `swingReleaseSec`, and normalized release hand offsets recorded.
- [x] Off-balance stumble clip candidates verified natively (`HasARD = true`) on `Stage13/Boss` and `Stage15/Boss`, with a clear recommendation and `lengthSec` recorded.
- [x] Per-rig `kettlebellScale`, `restOffsetY`, `bodyRadiusStuds`, `KettlebellGrip` fit (bottom & release frames), and top-down trajectory readability recorded in `## Delivery Record`.
- [x] All temporary Workspace objects removed, Edit camera restored, Cloud Place saved (`save_place`), and `scripts/verify.ps1` exits `0`.
- [x] `## Delivery Record` below is filled out completely and `Status` updated to `DONE`.

## Delivery Record
- Roblox Studio saved **Cloud version 205** of place `94325734099221` via `save_place`. Only `ServerStorage.Prefabs.GymProps.G04DisasterKettlebell` was added. Blender MCP generated the procedural assembly in memory. Studio uses native parts with refined bevels, grip wraps, twin dumbbell seals, a striped molten band and a crown ring.
- Scale 1 bounds XYZ **8.336008 × 3.005 × 3.140** studs, Y range −0.810 to +2.195. **`restOffsetY = 0.81`**, **`bodyRadiusStuds = 1.40`** (equatorial iron rim, excludes handle and raised seals reaching ±1.57 Z). Set upright pivot Y to `floorY + 0.81 * kettlebellScale`.
- `KettlebellBody` is the central core and PrimaryPart with identity pivot. Handle spans X, foot faces −Y, seals face ±Z. Identity-rotation children at local XYZ are `KettlebellGrip (0,1.76,0)`, `VFX_Origin (0,0,0)` and `UI_Overhead (0,3.595,0)`. All 71 parts passed flags and role assertions (16 Body, 27 Handle, 28 Accent).

### Native playback

Server Play used actual Stage13 and Stage15 skinned clones at prefab scale × 1.30 and × 0.85 with identity root PivotOffset, bounding-box feet at floor + 0.06 and direct Animator loads at 1×. No AnimationDriver or LocalMonsterKFS lookup. Published sequences contained AnimationRigData. Both rigs returned the same track lengths and loop flags. Wrist travel below is displacement in studs over an early ~0.33 s playback sample.

| Clip | HasARD | lengthSec | Looped | B13 / B15 wrist travel |
|---|---|---:|---|---:|
| Boss_Gym_Exercise_KettlebellSwing | true | 59/30 (1.9666667) | true | 7.173 / 4.261 |
| Boss_102_P002_TailBrokenStumble | true | 5.6 | false | 1.249 / 0.564 |
| Boss_Common_Stun_Loop | true | 2.2 | true | 0.624 / 0.318 |
| Boss_Common_Brake | true | 0.7 | false | 4.859 / 2.787 |

Recommend **Boss_Common_Brake → Boss_Common_Stun_Loop**. The quick dip and recoil lead into a bent-forward, swaying vulnerable pose on both rigs. TailBrokenStumble has a long twisting recovery and carries attack markers. Reserve FallBack for knockdown.

### TASK-289 measurements

Swing has 60 keys and **no markers**. Start vs end (length minus 0.00001 s) grip midpoint delta < 0.00004 stud and frame angle delta < 0.0003 rad on both rigs. Times below are measured sample choices at 1×. Lowest hand samples were refined at 1/240 s near the seam. **`swingReleaseSec = 11/30`** maximizes centered forward hand velocity on the rising stroke at 30 Hz (21.56 / 16.20 normalized studs/s).

| Rig | kettlebellScale | swingBottomSec | Bottom / release clearance (studs) | releaseForwardOffset | releaseHeightOffset | Right offset |
|---|---:|---:|---:|---:|---:|---:|
| B13 | 1.30 | 0 | 0.1401 / 3.5993 | 6.76662 | 5.53357 | 0.83035 |
| B15 | 0.85 | 1/30 | 0.6301 / 2.8304 | 6.47956 | 6.10707 | 0.54885 |

- Hand offsets use boss facing (forward = −Z), right = +X, height above arena floor, each divided by BossScale. Multiply once by BossScale. For a continuous **bell center** launch, normalized (right, height, forward) is B13 (0.96723, 3.87972, 7.35286) and B15 (0.63055, 4.47154, 7.12450).
- Use `kettlebellScale = BossScale` on the scale-1 prop. No B15 grip override. Live finger cradles and rig shoulders drove `computeKettlebellSwingFrame` and `targetCf * gripOffset:Inverse()`. Midpoint error was zero at all four checked poses. The horizontal bar accommodates uneven palms within the wrap radius (largest vertical deviation 0.458 / 0.187 stud at bottom, 0.045 / 0.037 at release). Both hands seated, close to the bear’s foot at bottom, no severe torso or leg overlap. Minimum part-box clearance across the cycle at 30 Hz exceeded the 0.02 floor margin without lift.
- Studio captures at 40° pitch and 48° FOV on a radius-75 Glacier floor with WH_RoyalIceTile showed both sizes upright at radius 40 and tilted in flight at floor + 4 with bosses near center. Dark arches, amber seals and orange band remained distinct. The crown ring helps when rotation hides the equator. These were staged poses, without projectile gameplay.
- Removed preview floor, clones and Play probes. Restored Edit camera CFrame, focus and 70° FOV. All nine pre-existing GymProps retained their descendant counts and sampled geometry/color checksums. The existing dumbbell is named `OfflineGoldDumbbell` in this place. Full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exited 0, 1345/1345 tests in 131 files.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`GPT-6.3 Astra`** (Codex with Roblox Studio MCP / Blender MCP)
```text
Read docs/tasks/TASK-288.md and docs/ASSET_SPEC.md (§1–§2) and execute strictly within TASK-288's Scope & Files and 3D Asset / Animation Contracts.
Use Roblox Studio MCP (`list_roblox_studios`, `execute_luau`, `screen_capture`, `save_place`; use Blender MCP first if connected, otherwise build high-craft multi-part geometry directly in Studio — zero manual Blender editing) to:
1. Build `ServerStorage.Prefabs.GymProps.G04DisasterKettlebell` (`PrimaryPart = KettlebellBody` with identity `PivotOffset`, handle along local `±X`, flat bell base at `-Y`, front/back emblems at `±Z`, `KettlebellRole` attributes `Body`/`Handle`/`Accent`, high-contrast amber/orange hazard rune band for B13/B15 ice readability, `KettlebellGrip`/`VFX_Origin`/`UI_Overhead` attachments, and all parts `Anchored=true` + `CanCollide/CanTouch/CanQuery/CastShadow=false`). Do NOT modify existing `GymProps.Kettlebell` or any other existing `GymProps`.
2. Verify native Play-mode playback (`HasARD = true`, non-frozen, without `LocalMonsterKFS`) of `Boss_Gym_Exercise_KettlebellSwing` (`rbxassetid://129712148228984`) and off-balance stumble candidates (`Boss_102_P002_TailBrokenStumble`, `Boss_Common_Stun_Loop`, `Boss_Common_Brake`) on actual skinned `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`) rigs; measure exact `lengthSec`, `swingBottomSec`, `swingReleaseSec`, and normalized release hand offsets.
3. Verify two-hand grip alignment (`computeKettlebellSwingFrame` + `KettlebellGrip`), floor clearance at `swingBottomSec`, resting drop `restOffsetY`, `bodyRadiusStuds`, per-rig `kettlebellScale`, and `40°` pitch / `48°` FOV Glacier arena readability.
4. Remove all temporary Workspace clones/markers, restore Edit camera, call `save_place`, run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, fill in `## Delivery Record` in `docs/tasks/TASK-288.md`, and update `Status` to `DONE`.
Do NOT edit any Luau scripts under `src/`, tests under `tests/`, `.xlsx`/`.csv` files, or `default.project.json` (handled by TASK-289..291). Do NOT update `docs/HANDOFF.md` unless recording an unresolved Studio watchlist item.
```
