# TASK-223: Gymnimals 2D/3D Art, 15-Tier Gym & Dummy Prefabs, Workout Props & Mixamo Boss Animations

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra`
- **Fallback Escalation**: Report blockers to Antigravity (`Gemini Neon`) for spec/script adjustment.
- **Status**: DONE
- **Pillar**: Idle / BossAction / Art

## 1. Goal (1-2 sentences)
Deliver all 2D/3D art, Studio prefabs, anchors, and Mixamo boss animations for the **Pen → Gym** overhaul: HUD dumbbell icon, 15-tier Gym (`PenFence_Lv1..15`), 15-tier Training Dummy (`TrainingDummy_Lv11..15`), Barbell/Kettlebell/Offline-Gold Dumbbell props, 8 boss exercise animations (`HasARD = true`), and Gym workout/offline-gold anchors.

## 2. Scope & Files
### Create / Modify (Art, Atlases, Studio Cloud Place, Utility Scripts)
- `assets/atlases/HudIcons/` (replace slot `9005` `Beasts` icon with Gym Dumbbell icon) + `scripts/sync-content.ps1 -AtlasesOnly`
- `ServerStorage.Prefabs` (Roblox Studio Cloud Place — NEVER map into `default.project.json`):
  - `PenFence_Lv1` .. `PenFence_Lv15` (Gym theme from `Concept/헬스장1~8_v2.png`, `Concept/헬스장9~15_v2.png`)
  - `TrainingDummy_Lv11` .. `TrainingDummy_Lv15` (also alias/keep `Dummy_Lv11..15` naming consistent with `TrainingDummy_Lv1..10`, from `Concept/목각인형11~15.png`)
  - `GymProps/Barbell`, `GymProps/Kettlebell`, `GymProps/OfflineGoldDumbbell`
  - `PlayerPlotTemplate` (add/verify workout anchors & `OfflineGoldPileAnchor`)
- `ReplicatedStorage.Animations` & `ReplicatedStorage.LocalMonsterKFS` (Studio):
  - Publish & register 8 exercise clips from `assets/animations/mixamo_boss_exercise/` with **`AnimationRigData` (`HasARD = true`)**
- `scripts/studio/` (any helper normalization/placement scripts)
- `docs/Dungeon_Art_Production_Master.xlsx` (update asset status/IDs if applicable)

### Out of Scope (Do NOT touch)
- `src/ReplicatedStorage/Shared/Rules/*`, `src/ServerScriptService/Server/Domain/*`, `src/ServerScriptService/Server/Adapters/*`, `src/StarterPlayer/*` (handled by `TASK-224`~`TASK-228`).
- `default.project.json` (`ServerStorage` `$ignoreUnknownInstances: true` MUST remain untouched).
- `assets/animations/mixamo_boss_exercise/Back Squat2.fbx` (reserve asset, do NOT publish or bind).

## 3. Visual References
- Gym 1~8 concept: `Concept/헬스장1~8_v2.png`
- Gym 9~15 concept: `Concept/헬스장9~15_v2.png`
- Training Dummy 11~15 concept: `Concept/목각인형11~15.png`
- Gym Workout Station Layout: `docs/references/gym_workout_layout.jpg`
  - Red Circle 1: `Push Up`
  - Red Circle 2: `Burpee`
  - Red Circle 3: `Air Squat`
  - Yellow Box 4: `Snatch` (with Barbell rack/placement)
  - Yellow Box 5: `Overhead Squat` (with Barbell rack/placement)
  - Yellow Box 6: `Back Squat` (with Barbell rack/placement)
  - Plus dedicated floor spot/prop for `Kettlebell Swing` (B15F unlock)
- Offline Gold Dumbbell Pile Spot: `docs/references/offline_gold_dumbbell_spot.jpg`
  - Front-right grass patch outside the Gym entrance, directly in front/right of the Pen Upgrade board.

## 4. Specification & Asset Contracts
1. **HUD Dumbbell Icon (`HudIcons` ID `9005`)**:
   - Replace the existing `Beasts` (fence/paw) HUD icon at ID `9005` with a crisp, readable, bold Gym Dumbbell icon matching the existing `HudIcons` style (128×128, transparent background).
   - Rebuild atlas via `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -AtlasesOnly` and record the uploaded Roblox image asset ID in `HudIconsPages.luau` if re-uploaded.
2. **Gym 1~15 Prefabs (`PenFence_Lv1` .. `PenFence_Lv15`)**:
   - Strictly preserve the `130`-stud depth × `50`-stud width footprint, entrance opening, `EggSlot_1..4` clearance, Training Dummy mount area, and `PenWorkout_*` anchors so existing collisions and spawns do not drift.
   - Match the visual progression in `Concept/헬스장1~8_v2.png` and `Concept/헬스장9~15_v2.png` (dumbbell arch entrance, warm wooden gym floor, tier-colored pillars/emblems, glowing trims for high tiers).
3. **Training Dummy 11~15 Prefabs (`TrainingDummy_Lv11` .. `TrainingDummy_Lv15`)**:
   - Match `Concept/목각인형11~15.png` (Lv11 Forest Antler, Lv12 Magma Horn, Lv13 Frost Viking, Lv14 Storm Ram, Lv15 Void Crown).
   - Must include `PrimaryPart`, `VFX_Origin`, `UI_Overhead` attachments matching `TrainingDummy_Lv1..10` scale and grounding.
4. **Gym Workout Props & Offline Gold Dumbbell (`ServerStorage.Prefabs/GymProps/`)**:
   - `Barbell`: Olympic barbell sized for 1F Pen companions & Dungeon Bosses (grip attachment `BarbellGripCenter` + left/right hand attachments `LeftHandGrip`, `RightHandGrip`), `CanCollide = false`, `Massless = true` when equipped.
   - `Kettlebell`: Heavy iron/rune kettlebell with `KettlebellGrip` attachment, `CanCollide = false`, `Massless = true` when equipped.
   - `OfflineGoldDumbbell`: Golden gleaming dumbbell prop for the stacked offline gold pile outside the Gym entrance (anchored, `CanCollide = false`, optional subtle glow/sparkle).
5. **Mixamo Boss Exercise Animations (8 Clips — CRITICAL Rig Contract)**:
   - Source folder: `assets/animations/mixamo_boss_exercise/`
   - Required 8 clips (skip `Back Squat2.fbx`):
     1. `Boss_Gym_Exercise_BicepCurl` ← `Bicep Curl.fbx` (B1F unlock, UpperBody, DualDumbbell)
     2. `Boss_Gym_Exercise_AirSquat` ← `Air Squat.fbx` (B3F unlock, FullBody, None)
     3. `Boss_Gym_Exercise_PushUp` ← `Push Up.fbx` (B5F unlock, FullBody, None)
     4. `Boss_Gym_Exercise_Burpee` ← `Burpee.fbx` (B7F unlock, FullBody, None)
     5. `Boss_Gym_Exercise_Snatch` ← `Snatch.fbx` (B9F unlock, FullBody, Barbell)
     6. `Boss_Gym_Exercise_OverheadSquat` ← `Overhead Squat.fbx` (B11F unlock, FullBody, Barbell)
     7. `Boss_Gym_Exercise_BackSquat` ← `Back Squat.fbx` (B13F unlock, FullBody, Barbell)
     8. `Boss_Gym_Exercise_KettlebellSwing` ← `Kettlebell Swing.fbx` (B15F unlock, FullBody, Kettlebell)
   - **CRITICAL**: Every published boss clip MUST include `AnimationRigData` (`HasARD = true`, same format as `Boss_Gym_Intro_Flex`) AND be registered in `ReplicatedStorage.LocalMonsterKFS` for Studio fallback. Verify playback on an actual skinned `HumanoidRigDescription` boss rig (`Stage2/Boss`), never only an R15 dummy.
   - Record all published `rbxassetid://...` IDs in a concise summary so `TASK-225`/`TASK-228` can wire them into `BossAnimationDataSheet` / `Boss.model.json`.
6. **Anchors in `PlayerPlotTemplate` / `PenFence_Lv1..15`**:
   - Add/verify named anchor parts/attachments matching `docs/references/gym_workout_layout.jpg`:
     - `PenWorkout_PushUp1` (Red Circle 1)
     - `PenWorkout_Burpee1` (Red Circle 2)
     - `PenWorkout_AirSquat1` (Red Circle 3)
     - `PenWorkout_Snatch1` (Yellow Box 4, resting Barbell prop)
     - `PenWorkout_OverheadSquat1` (Yellow Box 5, resting Barbell prop)
     - `PenWorkout_BackSquat1` (Yellow Box 6, resting Barbell prop)
     - `PenWorkout_Kettlebell1` (near center-right open lane, resting Kettlebell prop)
   - Add `OfflineGoldPileAnchor` part in the front-right grass zone matching `docs/references/offline_gold_dumbbell_spot.jpg`.

## 5. Acceptance Criteria
- [x] All 15 `PenFence_Lv1..15` and `TrainingDummy_Lv11..15` prefabs exist in `ServerStorage.Prefabs` with required attachments and `130×50` footprint preserved.
- [x] `GymProps/Barbell`, `GymProps/Kettlebell`, `GymProps/OfflineGoldDumbbell` exist in `ServerStorage.Prefabs`.
- [x] All 8 exercise animations verified playing smoothly on skinned `Stage2/Boss` (`HasARD = true` + `LocalMonsterKFS`).
- [x] HUD Dumbbell icon built into `HudIcons` atlas (`9005`).
- [x] Remove any temporary test/preview instances from Workspace before `save_place`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (if any repo files changed).

### Delivery record

Studio saved Wild Hunter cloud place version 170. The 15 fences measure 50 × 130 studs. The five dummies use the existing TrainingDummy naming and Lv10 rig. PlayerPlotTemplate was generated from the current lobby builder, retaining all eight cage pads. PlotGround holds the seven named workout attachments above. OfflineGoldPileAnchor sits at plot-local (-15, 0, -73).

HudIcons page 1 uses `rbxassetid://129365833038504`. Roblox loaded the 1024 × 1024 page with the 128 × 128 dumbbell in slot 9005.

| Boss_Gym_Exercise_ suffix | Published AnimationId |
| --- | --- |
| BicepCurl | rbxassetid://98790988579781 |
| AirSquat | rbxassetid://97175848360770 |
| PushUp | rbxassetid://110724821588254 |
| Burpee | rbxassetid://90468304876071 |
| Snatch | rbxassetid://128949260990578 |
| OverheadSquat | rbxassetid://117433357853472 |
| BackSquat | rbxassetid://72883013235971 |
| KettlebellSwing | rbxassetid://129712148228984 |

Each published clip was fetched back and checked for AnimationRigData and matching LocalMonsterKFS keyframe count. Playback tests stepped the published tracks on a skinned Stage2/Boss clone at 60 Hz and measured bone travel throughout each loop. OverheadSquat and BackSquat include a reversed return to the opening pose. The reserve FBX was excluded.

Automated gate passed 1,094/1,094 tests. After TASK-225/228 wiring, check equipped hand alignment and station occupancy in a populated 1F gym.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Codex (GPT-6.3 Astra)`**
```text
Read docs/tasks/TASK-223.md and execute the 2D/3D art, Studio prefab, prop, anchor, and Mixamo boss animation work strictly within its Scope & Files.
Use the visual references in Concept/헬스장1~8_v2.png, Concept/헬스장9~15_v2.png, Concept/목각인형11~15.png, docs/references/gym_workout_layout.jpg, and docs/references/offline_gold_dumbbell_spot.jpg.
CRITICAL: Every boss animation converted from assets/animations/mixamo_boss_exercise/ (8 clips, excluding Back Squat2.fbx) MUST include AnimationRigData (HasARD = true) and be verified on an actual skinned HumanoidRigDescription boss rig (e.g. Stage2/Boss), plus registered in ReplicatedStorage.LocalMonsterKFS.
Do NOT modify Luau game logic files under src/ (handled by TASK-224..228) and do NOT alter default.project.json.
Report all created prefab paths, anchor names, published AnimationIds, and atlas updates concisely, and update Status in docs/tasks/TASK-223.md to DONE when finished.
```
