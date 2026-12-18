# TASK-122: Skinned-Bone Client Dumbbell Sync, Ground-Flush Boss KO Fall-Back & Training Dummy Exit Button Placement

- **Owner**: Cursor (Implementation) / Antigravity (Video & Screenshot Review + Spec)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex skinned-bone transform bug.
- **Status**: DONE
- **Pillar**: BossAction | Idle

## 1. Goal (1-2 sentences)
Fix all three issues shown in `보스조우.mp4`, `보스클리어.mp4`, and `나가기버튼위치.png`: (1) scale up and drive `Prop_GymDumbbell` directly on the client at 60fps from `HumanoidRigDescription.RightWrist`/`LeftWrist` (`mixamorig:RightHand`/`LeftHand`) `Bone.TransformedWorldCFrame` so dumbbells are unmistakably visible in both hands during gym curls, (2) eliminate the double-drop ground sinking on `Boss_Gym_Defeat_FallBack` so the boss falls backward cleanly **on top of the arena floor** (never buried underground), and (3) relocate and enlarge the Training Dummy auto-attack `Exit` (`나가기`) button into the exact screen zone below the yellow auto-train circle and above the Diablo HUD bar.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau` *(add pure `resolveDeadFallBackGroundOffsetY` so animated `Dead` fall-back clips never double-drop underground and always keep the boss's back/limbs above floor level)*
- `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau` *(add pure `computeDummyExitButtonRect` placing the enlarged `Exit` button centered below the yellow Training Dummy ring and safely above the Diablo HUD bar on both PC and Touch)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(scale `Prop_GymDumbbell` proportionally to boss height, keep `Anchored = true` with `GymHandSide = "Right" | "Left"` attributes so physics/constraints never drop or hide it, use `resolveDeadFallBackGroundOffsetY` during `Dead` phase with full multi-bone bottom sampling including back surface padding, and keep `Boss_Gym_Defeat_FallBack` at `1.0x` playback speed frozen on its final lying pose)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossCutsceneDriver.luau` *(add lightweight `RenderStepped` client sync snapping `GymHandSide`-tagged dumbbells to live `Bone.TransformedWorldCFrame` at 60fps; suppress/hide stray floating loot popups during KO cutscene so they don't cover the boss)*
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau` *(keep client gym-prop bone sync active while the player is on a dungeon floor, not only during cutscenes, so dumbbells are visibly curling in both hands BEFORE the player even enters the boss room!)*
- `src/StarterPlayer/StarterPlayerScripts/Client/LobbySignboardController.client.luau` *(replace the center-overlapping 3D `BillboardGui` `DummyAutoExitGui` with a `ResponsiveCanvas` Style-1 `PopButton` (`Danger`) positioned via `ResponsiveUiRules.computeDummyExitButtonRect`, matching the red box in `나가기버튼위치.png`)*
- `tests/unit/BossPoseRules.spec.luau` *(unit tests for `resolveDeadFallBackGroundOffsetY`)*
- `tests/unit/ResponsiveUiRules.spec.luau` *(unit tests for `computeDummyExitButtonRect` on 16:9 PC, ultrawide mobile, and compact windowed viewports)*

### Out of Scope (Do NOT touch)
- `BossCutsceneRules.luau` Intro 3.2s timing & face close-up framing (confirmed working great in `보스조우.mp4`!).
- `IdleHudController.client.luau`, `DiabloHudBar.luau`, `CombatController.client.luau`, `EquipmentHudController.client.luau`, `LoadingScreen.client.luau`, `UiAssetPreloader.luau`.
- `Boss.model.json`, `ServerStorage/Prefabs/*`, Excel `.xlsx`/`.txt`, `WildHunter.csv`, `LocalizationKeys.luau`.

## 3. Root Causes Verified From Videos & Studio Inspection
1. **Dumbbells Invisible in `보스조우.mp4`**:
   - Studio inspection of `ServerStorage.Prefabs.Prop_GymDumbbell` showed `Handle.Size = (1.26, 0.31, 0.31)` studs — **smaller than the boss's 1.8-stud fist**, so it was hidden inside the fist mesh!
   - Furthermore, attaching an unanchored `RigidConstraint` on the server to a `Bone` inside an `Anchored = true` skinned `MeshPart` (`Stage1/Boss.tripo_node_d4306e76`) suffers from server-side bone evaluation & physics replication desync.
   - **Fix**: Scale the dumbbell up proportionally to boss height (`~2.5×`, ~6 studs wide so the hex weight plates clearly protrude on both sides of the giant fist!), keep parts `Anchored = true` + `CanCollide = false` + `Massless = true` with `GymHandSide = "Right" | "Left"`, and update `prop:PivotTo(handBone.TransformedWorldCFrame * gripRotation)` **client-side every `RenderStepped`** using `HumanoidRigDescription.RightWrist` (`mixamorig:RightHand`) and `LeftWrist` (`mixamorig:LeftHand`)!
2. **Boss Buried Underground During KO in `보스클리어.mp4`**:
   - `Boss_Gym_Defeat_FallBack` already animates `mixamorig:Hips` downward onto the floor as the boss flips onto its back.
   - However, `DungeonRuntimeAdapter` (`boss.phase == "Dead"`) called `BossPoseRules.resolveAnimatedGroundOffsetY`, which immediately dropped `bossRoot` by `clampedFallback - standingFootOffset` (~`-4.5` studs) on Frame 0 (before the boss even fell!) AND later dropped to raw bone center without adding back-surface thickness — causing a **double drop** that buried the boss's back and head underground while only its legs poked up!
   - **Fix**: Never force-drop `bossRoot` below `0` on Frame 0 of `Dead`. Instead sample the lowest animated bone across `Root (Hips)`, `Chest`, `HeadBase`, `LeftShoulder`, `RightShoulder`, `LeftAnkle`, `RightAnkle`, add `backSurfacePadding`, and apply `resolveDeadFallBackGroundOffsetY` so `lowestSurfaceY` ALWAYS stays flush at `floorSurfaceY` (lifted UP whenever a bone dips below floor, never buried!). Also play `Boss_Gym_Defeat_FallBack` at `1.0x` speed (skip `DEATH_SLOWMO_SPEED` drag) and freeze on the final lying frame when the track finishes so it doesn't snap back upright.
3. **Training Dummy `Exit` Button Overlapping Character in `나가기버튼위치.png`**:
   - The previous 3D `BillboardGui` (`StudsOffsetWorldSpace = (0, -3.2, 0)`, `4.6 × 1.5` studs) projected onto the middle of the yellow ring right over the player's body.
   - **Fix**: Mount an enlarged Style-1 `Danger` `PopButton` (`228 × 68` virtual px) on `ResponsiveCanvas` at the exact red-box area from `나가기버튼위치.png` — horizontally centered (`X = 0.5`), vertically nestled in the clean grass gap between the bottom of the yellow auto-train circle and the top of the bottom Diablo HUD bar!

## 4. Specification & Data Contracts

### 4.1 Pure Ground-Flush Boss Death Offset (`BossPoseRules.luau`)
Add exported function (zero Roblox globals):
```luau
-- Computes rootOffsetY during an authored animated Dead fall-back clip so the boss falls cleanly ON TOP of the floor
-- instead of double-dropping underground.
--   standingFootOffset: positive distance from root Y down to soles while standing.
--   lowestBoneDepth: (rootY - minAnimatedBoneY) measured live; nil if unavailable.
--   surfaceThickness: torso/back/sole surface radius (>= 0) added below the lowest bone center.
-- Rule:
--   lowestSurfaceDepth = lowestBoneDepth + surfaceThickness.
--   delta = lowestSurfaceDepth - standingFootOffset:
--     * If delta > 0 (any body surface would sink below floor): LIFT UP by +clamp(delta, 0, standingFootOffset).
--     * If delta < -0.20 (body is floating above floor after lying flat): LOWER gently by clamp(delta, -maxDrop, 0),
--       where maxDrop = math.max(0, standingFootOffset - math.max(0.6, surfaceThickness)).
--     * If lowestBoneDepth is nil: return 0 (never blind-drop underground on frame 0!).
function BossPoseRules.resolveDeadFallBackGroundOffsetY(
	standingFootOffset: number,
	lowestBoneDepth: number?,
	surfaceThickness: number?
): number
```
- **Edge Cases**:
  1. Non-finite or `<= 0` `standingFootOffset` -> return `0`.
  2. `lowestBoneDepth == nil` or non-finite -> return `0` (NEVER force-drop underground on frame 0!).
  3. Negative/non-finite `surfaceThickness` -> treat as `0`.
  4. When `lowestBoneDepth + surfaceThickness > standingFootOffset`, returned offset is strictly `> 0` (lifts boss UP out of the ground, clamped to `standingFootOffset`).
  5. When `lowestBoneDepth + surfaceThickness < standingFootOffset - 0.20`, returned offset is `<= 0` and strictly `>= -(standingFootOffset - math.max(0.6, surfaceThickness))` so `bossRoot` never sinks below `floorSurfaceY + surfaceThickness`.

### 4.2 Pure Training Dummy Exit Button Placement (`ResponsiveUiRules.luau`)
Add exported function (zero Roblox globals):
```luau
-- Places the enlarged Training Dummy auto-attack Exit button centered below the yellow training ring and
-- safely above the bottom Diablo HUD bar (matches 나가기버튼위치.png red rectangle).
function ResponsiveUiRules.computeDummyExitButtonRect(
	metrics: CanvasMetrics,
	isTouch: boolean
): { x: number, y: number, w: number, h: number }
```
- **Exact Formula** (in virtual `metrics.virtualWidth × metrics.virtualHeight` design space):
  - `w = if isTouch then 216 else 236`
  - `h = if isTouch then 64 else 68`
  - `barHeight = if isTouch then COMBAT_HUD.touchBarHeight else COMBAT_HUD.pcBarHeight`
  - `gapAboveHud = if isTouch then 88 else 104` *(sits cleanly in the grass strip directly under the yellow auto-train circle and well above the Diablo HUD orbs/EXP bar!)*
  - `x = math.floor((metrics.virtualWidth - w) * 0.5)`
  - `y = math.max(120, math.floor(metrics.virtualHeight - COMBAT_HUD.bottomMargin - barHeight - gapAboveHud - h))`
  - Return `{ x = x, y = y, w = w, h = h }`.
- **Invariants**:
  - Horizontally centered (`x + w * 0.5 ≈ virtualWidth * 0.5`).
  - Bottom edge `y + h <= virtualHeight - COMBAT_HUD.bottomMargin - barHeight - 80` (zero overlap with Diablo HUD bar!).
  - On 1920×1080 PC: `w = 236`, `h = 68`, `y = 1080 - 16 - 140 - 104 - 68 = 752` (`69.6% .. 75.9%` of screen height — dead-center of the red rectangle in `나가기버튼위치.png`!).

### 4.3 Server: Scaled Anchored Dumbbells & Ground-Flush KO (`DungeonRuntimeAdapter.luau`)
1. **Dumbbell Scaling & Anchored Tagging (`Present.acquireGymProp` / `Present.placeBossGymProp`)**:
   - Compute `bossScale` from `visual.bossFootOffset` (standing half-height; e.g., `bossHeight ≈ visual.bossFootOffset * 2`, default `11`):
     - `local dumbbellScale = math.clamp(bossHeight / 4.8, 1.9, 3.2)` *(scales the ~2.5-stud `Prop_GymDumbbell` up to ~6.0 studs wide so the dark-iron/gold hex plates protrude dramatically on both sides of the giant boss's hands!)*
     - Call `prop:ScaleTo(dumbbellScale)` once right after cloning (guarded by `prop:GetAttribute("GymScaled") ~= true`, then set `GymScaled = true`).
   - Do **NOT** use unanchored physics or `RigidConstraint` for dumbbells on skinned bosses:
     - Set **every `BasePart`** inside `prop` to `Anchored = true`, `CanCollide = false`, `CanQuery = false`, `CanTouch = false`, `Massless = true`.
     - Remove any `WeldConstraint`/`RigidConstraint` that tries to pull against the anchored boss root.
     - Tag each dumbbell `Model`:
       - `prop.Name = if side == "Right" then "Prop_GymDumbbell_Right" else "Prop_GymDumbbell_Left"`
       - `prop:SetAttribute("GymHandSide", side)` (`"Right"` or `"Left"`)
       - `prop:SetAttribute("GymPropVisible", true)`
     - Parent `prop` under `boss` (`prop.Parent = boss`) and place an initial server fallback CFrame near `anchor` (`TransformedWorldCFrame` / `WorldCFrame`) so even frame 0 is near the hand.
     - In `setBossGymPropVisible(visual, false)`: set `prop:SetAttribute("GymPropVisible", false)` and `prop.Parent = nil`.
2. **Ground-Flush Boss Death (`updateBossTargets` & `measureAnimatedGroundSample` & `applyDeathAnimSpeed`)**:
   - Add a multi-bone depth helper `measureBossDeadLowestBoneDepth(visual: FloorVisual): number?`:
     - When `rigDesc = visual.bossModel:FindFirstChildOfClass("HumanoidRigDescription")` exists, scan `Root`, `Chest`, `HeadBase`, `LeftShoulder`, `RightShoulder`, `LeftAnkle`, `RightAnkle`, plus `visual.bossFootBones` — return `rootY - minBoneY` across all valid `Bone`s (using `bone.TransformedWorldCFrame.Position.Y`).
   - Inside `updateBossTargets`:
     - When `boss.phase == "Dead"` and `isSkinnedBoss`:
       - Compute `local lowestDepth = measureBossDeadLowestBoneDepth(visual)`
       - Compute `local surfaceThickness = math.max(visual.bossBoneSolePadding, visual.bossLyingHalfHeight * 0.65, 1.2)`
       - Set `rootOffsetY = BossPoseRules.resolveDeadFallBackGroundOffsetY(visual.bossFootOffset, lowestDepth, surfaceThickness)`
       - (This completely replaces the old `resolveAnimatedGroundOffsetY` call for `boss.phase == "Dead"` on skinned bosses — **zero frame-0 plunge and zero underground clipping!**)
   - Inside `Present.applyDeathAnimSpeed`:
     - When `Boss_Gym_Defeat_FallBack` is active (`visual.bossModel:GetAttribute("BossAnimClip") == "Boss_Gym_Defeat_FallBack"`), keep animation speed at `1.0` (do NOT slow it down with `C.DEATH_SLOWMO_SPEED`), and when the track nears its end (`track.Length > 0 and track.TimePosition >= track.Length - 0.05`), call `track:AdjustSpeed(0)` so the boss stays flat on its back in the starfish KO pose instead of snapping upright!

### 4.4 Client: 60fps Skinned-Bone Dumbbell Tracker & Clean KO Cutscene (`BossCutsceneDriver.luau` + `DungeonHudController.client.luau`)
1. **Live 60fps Dumbbell-to-Hand Sync (`BossCutsceneDriver.syncBossGymProps(bossModel: Model?)`)**:
   - Export `BossCutsceneDriver.syncBossGymProps(bossModel: Model?)` (or run internally on `RenderStepped` for a tracked `bossModel` registered via `BossCutsceneDriver.setTrackedBoss(bossModel: Model?)`).
   - Every frame on `RenderStepped` while `bossModel ~= nil and bossModel.Parent ~= nil`:
     - Find direct children of `bossModel` that are `Model`s with `child:GetAttribute("GymHandSide") == "Right"` or `"Left"`.
     - If none exist, return immediately (zero cost during combat!).
     - Cache the `Right` and `Left` hand `Bone`s (from `HumanoidRigDescription.RightWrist` / `LeftWrist`, falling back to `*RightHand*`/`*LeftHand*` `Bone`s, or R15 `RightHand`/`LeftHand` `BasePart`s).
     - For each dumbbell:
       - Read `handCf = if anchor:IsA("Bone") then anchor.TransformedWorldCFrame else anchor.CFrame`.
       - Check `grip = handle:FindFirstChild("GymPropGrip")` (`Attachment`): compute local offset `local gripOffset = if grip ~= nil and grip:IsA("Attachment") then grip.CFrame else CFrame.identity`.
       - Align the dumbbell bar perpendicularly across the palm (`local palmAlign = CFrame.Angles(0, math.rad(90), 0)` — or `CFrame.identity` if `Handle.Size.X` is already along the hand grasp axis; verify `Handle` cylinder axis: in `Prop_GymDumbbell`, `Handle.Size = (1.26, 0.31, 0.31)` so the bar runs along local **X**, which aligns naturally across a fist whose fingers curl around local **X**! Apply `CFrame.new(0, 0.0, 0)` with slight palm-center offset `CFrame.new(0, -0.35, 0)` along hand bone local Y toward palm/fingers so the dumbbell rests squarely in the grip rather than the wrist!).
       - Call `dumbbell:PivotTo(handCf * CFrame.new(0, -0.35, 0) * gripOffset:Inverse())`.
   - In `DungeonHudController.client.luau`: whenever a dungeon floor is active (even while the player is still outside the boss room looking through the entrance!), call `BossCutsceneDriver.setTrackedBoss(findFloorBossModel(floor))`; clear with `setTrackedBoss(nil)` when leaving the dungeon or in `cleanup()`.
2. **Suppress Stray Loot Popups During Boss Cutscene (`BossCutsceneDriver.luau`)**:
   - In `hideBossBillboards(shot)`: in addition to hiding `BillboardGui`s under `shot.bossModel.Parent`, also scan `Workspace` direct children / temporary FX folders whose name contains `"Loot"` or `"Popup"` (or `PlayerGui` loot toast frames if any) and temporarily hide their `BillboardGui`s during the 2.2s KO cutscene, restoring them on `releaseLocks(shot)`! (Never hide `CoreGui` or permanent lobby boards.)

### 4.5 Enlarged Screen-Space Training Dummy `Exit` Button (`LobbySignboardController.client.luau`)
- Require `ResponsiveCanvas`, `ResponsiveUiRules`, `InputMode`, and `PopButton`.
- Replace `mountDummyExitGui()`'s 3D `BillboardGui` with a `ResponsiveCanvas` (`Name = "DummyAutoExitHud"`, `displayOrder = 25`, `resetOnSpawn = false`, `replaceExisting = true`) containing a single `PopButton.create({ name = "DummyAutoExitButton", parent = exitCanvas.root, variant = "Danger", text = Localization.getText(LocalizationKeys.Dummy_Auto_ExitBtn), maxTextSize = 32, minTextSize = 14, onActivated = ... })`.
- Position/size the button using `ResponsiveUiRules.computeDummyExitButtonRect(exitCanvas.getMetrics(), InputMode.get() == "Touch")`:
  - Update on `exitCanvas.onResized`, `InputMode.onChanged`, and initial mount.
  - Visible (`button.root.Visible = true`) **only** when `autoState.isTraining == true` and `player:GetAttribute("FullSafeModalOpen") ~= true`; hidden otherwise.
  - Keep `SoundManager.playCue("UiClick")` + `0.2s` debounce + `triggerExit()` on click/tap.
  - Cleanly destroy `exitCanvas` and `PopButton` + unsubscribe listeners in `cleanup()`.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossPoseRules.spec.luau` verifies `resolveDeadFallBackGroundOffsetY`:
  - Returns `0` when `lowestBoneDepth == nil` (no frame-0 underground plunge!).
  - Returns positive lift offset when `lowestBoneDepth + surfaceThickness > standingFootOffset` (prevents burying underground!).
  - Returns gentle negative drop (clamped above `-(standingFootOffset - surfaceThickness)`) when floating high above floor.
  - Handles `0`, negative, and `NaN` inputs safely.
- [x] `tests/unit/ResponsiveUiRules.spec.luau` verifies `computeDummyExitButtonRect`:
  - On 1920×1080 PC (`isTouch = false`): horizontally centered, `w = 236`, `h = 68`, bottom edge strictly above Diablo HUD bar (`y + h <= 1080 - 16 - 140 - 80`).
  - On 2305×976 Touch (`isTouch = true`) and 1280×720 compact PC: stays inside viewport with zero overlap against Diablo HUD bar.
- [x] All modified client/server scripts stay under Luau's 200 local-register limit.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content-check + all `lune` tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/BossPoseRules.luau` or `Shared/Rules/ResponsiveUiRules.luau`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-122.md and implement strictly within its Scope & Files and Data Contracts.
Fix the three issues confirmed from playtest videos and screenshot:
1) `BossPoseRules.luau` + `tests/unit/BossPoseRules.spec.luau`: add pure `resolveDeadFallBackGroundOffsetY(standingFootOffset, lowestBoneDepth, surfaceThickness)` so animated `Dead` fall-back clips never blind-drop underground on frame 0 and always lift any sinking bone + back-surface thickness cleanly onto the floor surface.
2) `DungeonRuntimeAdapter.luau` + `BossCutsceneDriver.luau` + `DungeonHudController.client.luau`:
   - Scale `Prop_GymDumbbell` up proportionally to boss height (`math.clamp(bossHeight / 4.8, 1.9, 3.2)`), keep parts `Anchored = true` / `CanCollide = false` / `Massless = true` tagged with `GymHandSide = "Right" | "Left"`, and drive both dumbbells client-side every `RenderStepped` from `HumanoidRigDescription.RightWrist` / `LeftWrist` (`Bone.TransformedWorldCFrame * CFrame.new(0, -0.35, 0) * gripOffset:Inverse()`) whenever the player is on the dungeon floor!
   - During `boss.phase == "Dead"` on skinned bosses, use `resolveDeadFallBackGroundOffsetY` with multi-bone lowest depth + back surface padding, keep `Boss_Gym_Defeat_FallBack` at `1.0x` speed (no slow-mo drag) and freeze on its final lying pose so it stays flat on top of the floor. Also hide stray floating loot `BillboardGui`s during the KO cutscene.
3) `ResponsiveUiRules.luau` + `tests/unit/ResponsiveUiRules.spec.luau` + `LobbySignboardController.client.luau`: add `computeDummyExitButtonRect(metrics, isTouch)` and replace the center-overlapping 3D `BillboardGui` Exit button with a larger `ResponsiveCanvas` Style-1 `Danger` `PopButton` (`236x68` PC / `216x64` Touch) centered below the yellow Training Dummy ring and safely above the Diablo HUD bar.
Do NOT touch BossCutsceneRules Intro 3.2s timing, IdleHudController, DiabloHudBar, CombatController, EquipmentHudController, LoadingScreen, Boss.model.json, Excel sheets, or WildHunter.csv.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, confirm client/server scripts stay under 200 locals, and report changed files and test summary concisely.
```

## 7. Result
- `verify.ps1`: `PASS 690/690 (80 files)`. `luau.compile` succeeded for `BossPoseRules.luau`, `ResponsiveUiRules.luau`, `DungeonRuntimeAdapter.luau`, `BossCutsceneDriver.luau`, `DungeonHudController.client.luau`, and `LobbySignboardController.client.luau` (under 200 locals).
- Skinned `Dead` uses `resolveDeadFallBackGroundOffsetY` (nil bone depth stays at 0). `Boss_Gym_Defeat_FallBack` plays at `1.0x` and freezes on the last frame. Dumbbells scale with boss height, stay anchored with `GymHandSide`, and the client snaps both to `RightWrist` / `LeftWrist` on `RenderStepped` while a dungeon floor is active. KO cutscenes also hide workspace/PlayerGui loot and popup `BillboardGui`s.
- The Training Dummy exit control is a `ResponsiveCanvas` Danger `PopButton` (`236×68` PC / `216×64` Touch) from `computeDummyExitButtonRect`. Intro 3.2s timing, Excel, and `WildHunter.csv` were not changed. Studio play was not run.
