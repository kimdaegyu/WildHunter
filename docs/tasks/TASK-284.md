# TASK-284: G01 Protein Rush Shaker Prefab, Published Drinking Clip (`HasARD=true`) & B13/B15 Verification

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(Blender MCP / Roblox Studio MCP 3D shaker prop craft, `HasARD = true` boss drinking animation publishing, and skinned B13/B15 snout-clearance & readability verification)*
- **Fallback Escalation**: Report blockers (e.g., animation publish permission/API issue, `HasARD = false` retargeting failure, or snout/hand occlusion) to Antigravity (`Gemini Neon`).
- **Status**: DONE
- **Pillar**: BossAction / Art

## 1. Goal (1-2 sentences)
Author the stylized pink gym shaker prefab (`ServerStorage.Prefabs.GymProps.G01ProteinShaker`) with 4-stage drainable liquid (`LiquidStage = 1..4`) and `GymPropGrip`/`VFX_Spout`/`UI_Overhead` attachments, author and publish the looping boss drinking clip **`Boss_Gym_Comedy_ProteinDrink`** with **`AnimationRigData` (`HasARD = true`)** (registered in `LocalMonsterKFS` and `Boss.model.json`), and verify native playback, spout-to-snout grip alignment, empty-bottle toss (`Boss_Common_Throw_Dumbbell`), and arena visibility on both skinned `Stage13/Boss` and `Stage15/Boss` rigs.

## 2. Scope & Files
### Create / Modify (Roblox Studio Cloud Place + 1 Clip Entry in `Boss.model.json` + Delivery Record)
- **Roblox Studio Cloud Place**:
  1. `ServerStorage.Prefabs.GymProps.G01ProteinShaker` *(NEW dedicated pink protein shaker prefab — automatically mirrored to `ReplicatedStorage.Prefabs.GymProps/` by `PrefabRegistry.init()`; NEVER map into `default.project.json`)*
  2. `ReplicatedStorage.Animations` + `ReplicatedStorage.LocalMonsterKFS`: publish & register **`Boss_Gym_Comedy_ProteinDrink`** with **`AnimationRigData` (`HasARD = true`)**
- **Repo (ONLY this 1 animation entry + ticket Delivery Record)**:
  - `src/ReplicatedStorage/Animations/Boss.model.json` *(append ONLY the new `Boss_Gym_Comedy_ProteinDrink` child with its published `rbxassetid://...`)*
  - `docs/tasks/TASK-284.md` *(fill out `## Delivery Record` with saved place version, shaker extents & floor-rest offset, published `Boss_Gym_Comedy_ProteinDrink` ID/length/gulp timestamps, `Boss_Common_Throw_Dumbbell` native check, and per-species B13/B15 `shakerScale` & snout-clearance grip offset recommendations for `TASK-285`)*

### Out of Scope (Do NOT touch)
- Existing `ServerStorage.Prefabs.GymProps` (`Barbell`, `Dumbbell`, `EgoMirror`, `EgoMirrorShard`, `G03OverloadBarbell`, `G03WeightPlate`, etc.) or any Pen stations
- Any Luau code under `src/` or tests under `tests/` (`TASK-285`, `TASK-286`, `TASK-287`)
- Any Excel sheets (`*.xlsx`) or localization CSV (`src/localization/WildHunter.csv`)
- `default.project.json` or `PrefabRegistry.luau`
- Any manual Blender editing by the user (use Blender MCP if connected, otherwise author high-craft geometry directly via Roblox Studio MCP)

## 3. Reference
- Design & Art Direction: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 3 `G01 · Protein Rush`, Section 5 `애니메이션과 모델 제작`)
- Rig & Animation Contract: `docs/ASSET_SPEC.md` (Skinned `MeshPart` + `mixamorig:*` `Bone` + `HumanoidRigDescription` + `AnimationRigData` `HasARD = true`)
- Previous `HasARD = true` Publishing Precedent: `docs/tasks/TASK-233.md` & `docs/tasks/TASK-270.md`
- Existing Single-Hand Prop Attachment Contract: `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossCutsceneDriver.luau` (`pivotDumbbellToHand` via `GymHandSide = "Right"` and `PrimaryPart.GymPropGrip`)
- Target Boss Baseline (`DungeonDataSheet.txt` / `Boss.model.json`):
  - `Stage13/Boss` (monsterId `113`, Polar Bear, longer snout): `BossScale = 1.30`, Arena `Circle`, `Diameter = 150` (`R = 75`)
  - `Stage15/Boss` (monsterId `115`, Cute Pomeranian, shorter snout): `BossScale = 0.85`, Arena `Octagon`, `Diameter = 150` (`R = 75`)
  - Existing clips to reuse/verify:
    - `Boss_Common_Throw_Dumbbell` = `rbxassetid://74849853635213` (empty shaker toss at end of chug)
    - `Boss_Gym_Intro_Flex` = `rbxassetid://114998436495204` (already verified in `TASK-276` for post-chug boast)

## 4. Specification & 3D Asset / Animation Contracts

### A. Prefab — `ServerStorage.Prefabs.GymProps.G01ProteinShaker`
- **Hierarchy & PrimaryPart Contract**:
  - `Model.Name = "G01ProteinShaker"`
  - `Model.PrimaryPart = ShakerBody` (translucent stylized gym shaker cylinder/tapered cup standing upright along local **`+Y`**, centered at `(0, 0, 0)` in XZ).
  - **PrimaryPart Center Pivot & Exact `restOffsetY` (CRITICAL for `BossCutsceneDriver`)**:
    - Keep `ShakerBody.PivotOffset = CFrame.identity` (do NOT shift `PrimaryPart.PivotOffset` to the bottom!) so `BossCutsceneDriver.pivotDumbbellToHand` (`prop:PivotTo(palmCf * gripOffset:Inverse())`) seats `GymPropGrip` onto the boss palm with zero vertical offset error.
    - Record the exact `restOffsetY` (distance from the bottom of the shaker to `ShakerBody` center at scale `1.0`) in `## Delivery Record` so placing the upright shaker at `floorY + restOffsetY * shakerScale` rests flush on the arena floor during the ~1s discovery double-bounce!
  - **Required Visual Roles (`ShakerRole` string attribute on EVERY `BasePart`)**:
    - `"Body"`: Translucent clear/frosted gym shaker vessel (`Transparency ~0.45–0.55`) with bold rim/grip ribs so the bright pink shake inside pops clearly from a 40° top-down camera against icy B13/B15 floors.
    - `"Lid"`: Chunky hot-pink / magenta screw-on sport lid with carry handle loop.
    - `"Cap"`: Flipped-open sport spout cap.
    - `"Label"`: High-contrast wrap band with stylized `Gymnimals` dumbbell/protein emblem motif.
    - `"Liquid"`: **4 stacked pink strawberry-protein segments** organized as `LiquidStage = 1` (bottom) through `LiquidStage = 4` (top), each `BasePart` tagged with `ShakerRole = "Liquid"` AND numeric `LiquidStage` (`1..4`) so runtime drains the shake visibly in 4 steps (`4 -> 3 -> 2 -> 1 -> 0` empty) during the 5s chug without rescaling!
  - **Required Attachments (parented to `ShakerBody`)**:
    - `GymPropGrip`: positioned at the right-hand grip seat on the bottle body *(matches `BossCutsceneDriver.pivotDumbbellToHand` lookup contract — orient so holding it tilts the spout cleanly toward the boss's mouth during drinking!)*.
    - `VFX_Spout`: positioned at the open drinking spout tip (for client pink spit-take spray & chug splash VFX).
    - `UI_Overhead`: positioned above the lid (e.g. `(0, topY + 1.2, 0)`).
  - **Collision / Physics Flags on ALL Parts**:
    - `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false` (combat hits target the boss, NEVER the shaker).

### B. New Boss Drinking Animation — `Boss_Gym_Comedy_ProteinDrink`
- **Motion Craft**:
  - Smooth looping chug/gulp cycle (~`1.4–2.0s` per loop): boss lifts right hand holding the shaker toward the mouth/snout, tilts head/neck/upper torso back (`Spine`/`UpperTorso`/`Neck`/`Head` + `RightUpperArm`/`RightLowerArm`/`RightHand`), performs rhythmic gulp tilts, and returns cleanly to loop seam with zero root XZ drift.
  - Author from existing R15 exercise/curl rig pose or clean Blender/Studio R15 keyposes — NO manual Blender editing by user.
- **CRITICAL Skinned-Rig Publish Rule**:
  - Published clip MUST include **`AnimationRigData` (`HasARD = true`)** (verify via readback after publishing!).
  - Register matching `KeyframeSequence` in `ReplicatedStorage.LocalMonsterKFS.Boss_Gym_Comedy_ProteinDrink`.
  - Add `Boss_Gym_Comedy_ProteinDrink` with its published `rbxassetid://...` to `src/ReplicatedStorage/Animations/Boss.model.json`.

### C. Studio Verification on `Stage13/Boss` & `Stage15/Boss` (CRITICAL)
1. **Native Play-Mode Retargeting Verification (`Boss_Gym_Comedy_ProteinDrink` & `Boss_Common_Throw_Dumbbell`)**:
   - Load `Boss_Gym_Comedy_ProteinDrink` directly in Play-mode server test on cloned `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`) (`HumanoidRigDescription`, WITHOUT `AnimationDriver` or `LocalMonsterKFS`).
   - Confirm `HasARD = true`, non-frozen bone motion on both rigs (arms, head/neck tilt, torso), exact `lengthSec`, loop continuity, and recommended `gulpBeatsSec` timestamps per cycle for synchronized liquid drain / gulp SFX.
   - Also verify `Boss_Common_Throw_Dumbbell` (`rbxassetid://74849853635213`) plays natively (`HasARD = true`, non-frozen) on both `Stage13/Boss` and `Stage15/Boss` and record its exact `releaseTimeSec` for tossing the empty shaker!
2. **Snout Clearance, Per-Species Grip Offset & Top-Down Readability Trial**:
   - Attach `G01ProteinShaker` to the right hand of `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`) during `Boss_Gym_Comedy_ProteinDrink` and inspect from `40°` pitch / `48°` FOV.
   - Record recommended per-rig `shakerScale` (for B13 & B15 + general formula) and per-rig snout-clearance `gripOffset` (`Vector3` + Euler deg, if B13's polar-bear snout vs B15's pomeranian face needs offset compensation).
   - Verify the dropped pink shaker on the arena floor (`R = 75`, inset ~`48–54` studs = `0.64–0.72 * R`) reads clearly from arena center during the 1s discovery double-bounce and leaves ample melee attack space around the chugging boss.
3. **Cleanup, Save & Verify**:
   - Confirm existing `GymProps` (`Barbell`, `EgoMirror`, `EgoMirrorShard`, `G03OverloadBarbell`, `G03WeightPlate`) are untouched.
   - Remove ALL temporary preview instances from `Workspace`, restore camera, and call `save_place`.
   - Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` after updating `Boss.model.json` to ensure exit `0`.

## 5. Acceptance Criteria
- [x] `ServerStorage.Prefabs.GymProps.G01ProteinShaker` exists with `PrimaryPart = ShakerBody`, `ShakerRole` attributes (`Body`, `Lid`, `Cap`, `Label`, `Liquid`), 4 drainable liquid stages (`LiquidStage = 1..4`), `GymPropGrip`/`VFX_Spout`/`UI_Overhead` attachments, and all parts non-colliding (`CanCollide/CanTouch/CanQuery/CastShadow = false`).
- [x] `Boss_Gym_Comedy_ProteinDrink` published with `HasARD = true`, registered in `ReplicatedStorage.LocalMonsterKFS`, added to `src/ReplicatedStorage/Animations/Boss.model.json`, and verified animating natively on actual skinned `Stage13/Boss` and `Stage15/Boss` rigs.
- [x] `Boss_Common_Throw_Dumbbell` verified animating natively on `Stage13/Boss` and `Stage15/Boss` with release timestamp recorded.
- [x] Per-rig `shakerScale`, snout-clearance `gripOffset`, floor-drop readability, and `gulpBeatsSec` recorded in `## Delivery Record`.
- [x] Existing `GymProps` untouched, all temporary Workspace objects removed, Cloud Place saved (`save_place`), and `scripts/verify.ps1` exits `0`.
- [x] `## Delivery Record` below is filled out completely and `Status` updated to `DONE`.

## Delivery Record
Cloud place `94325734099221` saved as **version 203** for the Blender remake. Version 202 preserves the original 78-part shaker. Edit camera restored (Fixed, 70°), all trial rigs, bottles and floor fixtures removed. Other GymProps remain unchanged.

### Shaker and TASK-285 placement

- `ServerStorage.Prefabs.GymProps.G01ProteinShaker` has 9 anchored MeshParts with collision, touch, query and shadows disabled. Body 2, Lid 1, Cap 1, Label 1, Liquid 4. Upright `ShakerBody` uses identity pivot and 0.55 transparency. At scale 1, bounding size XYZ ≈ (3.0948, 5.7194, 3.8760) studs, bottom Y = −2.20, **restOffsetY = 2.20**. Set pivot Y to `floorY + 2.20 * shakerScale`.
- Blender source totals 2,940 triangles including the four liquid instances. Published mesh IDs are ShakerBody `96509466786757`, Grip `99249972907249`, Lid `116342629800631`, Cap `80099698534916`, Label `81034033116581` and shared liquid `131584070389870`. Colors and the lightning dumbbell emblem use mesh geometry and vertex colors. Preserve the saved Lid and Cap orientations when replacing meshes.
- Remake verification used the published drink track in Studio Edit on both scaled boss clones at 0.65 and 1.10 s. Grip and spout coordinates below were unchanged. The spout tip matched the attachment within 0.001 studs. At 40° pitch / 48° FOV on a Glacier test floor 51 studs away, the bottle remained distinct. The last liquid stage and empty bottle look similar at B15 scale. The Play results below refer to the original animation verification.
- `VFX_Spout` = (0, 3.36, 0.69), `UI_Overhead` = (0, 5.45, 0). Hide liquid stages 4 → 1, with centers at Y = 1.44, 0.48, −0.48, −1.44. Preserve the vessel transparency.
- Multiply the source rig's GetScale() by BossScale. Use `shakerScale = clamp(0.92 + (BossScale - 0.85) * 0.37 / 0.45, 0.92, 1.29)` as a two-rig interpolation only. On the prop clone use ScaleTo(shakerScale). The table gives absolute GymPropGrip transforms at scale 1, in shaker space, with XYZ Euler degrees. Scale translation once and use `palmCf * gripOffset:Inverse()`. ScaleTo already scales the default attachment. Override B15 on the clone only.

| Rig | shakerScale | Grip XYZ | Euler XYZ ° | Spout at first Gulp in boss-primary axes, divided by BossScale |
|---|---:|---|---|---|
| B13 Polar Bear 1.30× (prefab default grip) | 1.29 | (0, 0.17, 0.69) | (−25.85, 57.83, 57.40) | (0.348, 8.000, −2.317) |
| B15 Pomeranian 0.85× | 0.92 | (0, 0.19, 1.36) | (−31.10, 62.22, 63.14) | (0.162, 7.286, −1.833) |

Side views placed the lip at the muzzle with the flipped cap clear of the nose. At 40° pitch and 48° vertical FOV, the pink lid and dumbbell badge remained visible on both held bottles. Discovery trial used temporary R75 Glacier circle/octagon proxies, camera above center looking at the drop 51 studs out (0.68R). Both pink silhouettes stood out through a two-bounce preview, with projected collar widths about 39/27 px at 1232×545. At rest the circle leaves 24 studs to the boundary, the octagon at least 18.29. Approach from center and stop inward of the drop for melee room. This was a visual placement test, without runtime encounter logic.

### Published clips and native playback

- `Boss_Gym_Comedy_ProteinDrink` = `rbxassetid://131205038728761` v1, **lengthSec = 1.8**, looping, **gulpBeatsSec = [0.65, 1.10]** per cycle (Gulp markers 1 and 2). Published readback and LocalMonsterKFS each have 109 keys and AnimationRigData. First and last published pose transforms match exactly, no root XZ travel. Studio and Boss.model.json place this single additional action beside Throw under `Boss_AshWyvern_AshRoarSlam_01`, resolved recursively by AnimationDriver. The top-level Zone 1 contract remains unchanged.
- `Boss_Common_Throw_Dumbbell` = `rbxassetid://74849853635213`, non-looping, **lengthSec = 74/30**, **throwReleaseSec = 31/30 (1.033333… s)** using the published HitStart marker as the toss cue. No distinct Release marker exists. HitEnd is 34/30.
- Play server loaded both published IDs directly through Animator on scaled skinned HumanoidRigDescription clones with LocalMonsterKFS detached and no AnimationDriver. Both published clips had **HasARD = true**. Peak world rotation changes from the first sample in degrees (RightArm / RightHand / Head / Neck / Spine) follow.

| Clip | B13 | B15 |
|---|---|---|
| Drink | 32.2 / 64.4 / 23.4 / 23.4 / 3.8 | 32.7 / 64.4 / 23.4 / 23.4 / 3.8 |
| Throw | 176.5 / 178.2 / 42.3 / 42.3 / 111.5 | 176.4 / 178.2 / 42.3 / 42.3 / 111.5 |

Both tracks fired their expected markers. Drink crossed the loop seam with 0.0413/0.0212 studs of frame-to-frame palm travel. Full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exited 0, 1327/1327 tests in 131 files, stylua, selene and content checks passed.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`GPT-6.3 Astra`** (Codex with Roblox Studio MCP / Blender MCP)
```text
Read docs/tasks/TASK-284.md and docs/ASSET_SPEC.md (§1–§2) and execute strictly within TASK-284's Scope & Files and 3D Asset / Animation Contracts.
Use Roblox Studio MCP (`list_roblox_studios`, `execute_luau`, `screen_capture`, `save_place`; use Blender MCP first if connected, otherwise author high-craft geometry directly in Studio — zero manual Blender editing) to:
1. Build `ServerStorage.Prefabs.GymProps.G01ProteinShaker` (PrimaryPart `ShakerBody`, translucent body + hot-pink lid/open cap/label + 4 drainable pink liquid stages tagged `ShakerRole = "Liquid"` and `LiquidStage = 1..4`, `GymPropGrip`/`VFX_Spout`/`UI_Overhead` attachments, all parts `Anchored=true` and `CanCollide/CanTouch/CanQuery/CastShadow = false`). Do NOT modify any existing `GymProps` (`Barbell`, `EgoMirror`, `EgoMirrorShard`, `G03OverloadBarbell`, `G03WeightPlate`).
2. Author and publish the looping boss drinking clip `Boss_Gym_Comedy_ProteinDrink` with `AnimationRigData` (`HasARD = true`), register matching `KeyframeSequence` in `ReplicatedStorage.LocalMonsterKFS`, and append ONLY that entry to `src/ReplicatedStorage/Animations/Boss.model.json`.
3. Verify native Play-mode playback (`HasARD = true`, non-frozen, without `LocalMonsterKFS`) of `Boss_Gym_Comedy_ProteinDrink` and `Boss_Common_Throw_Dumbbell` on actual skinned `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`) rigs; measure exact `lengthSec`, `gulpBeatsSec`, `throwReleaseSec`, per-rig `shakerScale`, snout-clearance `gripOffset`, and floor-drop readability at 40° pitch / 48° FOV.
4. Remove all temporary Workspace clones, restore camera, call `save_place`, run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, fill in `## Delivery Record` in `docs/tasks/TASK-284.md`, and update `Status` to `DONE`.
Do NOT edit any Luau scripts under `src/`, tests under `tests/`, `.xlsx`/`.csv` files, or `default.project.json` (handled by TASK-285..287). Do NOT update `docs/HANDOFF.md` unless recording an unresolved Studio watchlist item.
```
