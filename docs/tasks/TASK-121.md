# TASK-121: Boss Cutscene Polish — Skinned-Bone Dual Dumbbell Mount, Face Close-Up Framing & 3.2s Hold Timing

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex rig-constraint bug.
- **Status**: DONE
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Fix every defect observed in the live boss-encounter playtest video after `TASK-120`: mount `Prop_GymDumbbell` to **both hands** of skinned-bone (`HumanoidRigDescription`) and R15 bosses via `RigidConstraint`, re-aim the Intro Cutscene camera squarely onto the boss's **face** (never cropping the head) with an industry-standard **3.20s** timeline (`+1.2s` Face Close-Up Hold), fix skinned-bone `HeadBase` tracking for Defeat dizzy stars, and eliminate arena doorway camera clipping / stray floor `BillboardGui` overlap during cutscenes.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossCutsceneRules.luau` *(update Intro timeline to `3.20s` with `"FaceHold"` beat + `INTRO_FREEZE_SEC = 3.4`, add pure `computeFaceCloseUpFraming(bossHeight)` helper)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(replace single-BasePart `WeldConstraint` dumbbell mount with dual-hand `RightHand` + `LeftHand` `Bone`/`BasePart` `RigidConstraint` mount, delay prop hide by `0.30s` into intro freeze, nudge doorway-edge entrants `3.5` studs inside the arena on boss-zone entry so return camera clears the doorway lintel)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossCutsceneDriver.luau` *(aim Intro camera at `HumanoidRigDescription.HeadBase` / `Head` face position using `computeFaceCloseUpFraming`, fix Defeat `headPosition` to also resolve `HumanoidRigDescription.HeadBase` / `*Head*` bones, hide all floor-level `BillboardGui`s during cutscenes and restore on exit, and ensure clean return camera facing the boss)*
- `tests/unit/BossCutsceneRules.spec.luau` *(update Intro timing assertions to `3.20s` + `"FaceHold"` beat + `INTRO_FREEZE_SEC = 3.4` and add unit tests for `computeFaceCloseUpFraming`)*
- `tests/unit/DungeonRuntimeDomain.spec.luau` *(update `bossIntroFreezeUntil` duration test to match `BossCutsceneRules.INTRO_FREEZE_SEC = 3.4` if it hardcoded `2.2`)*

### Out of Scope (Do NOT touch)
- `IdleHudController.client.luau`, `DiabloHudBar.luau`, `CombatController.client.luau`, `LobbySignboardController.client.luau`, `EquipmentHudController.client.luau`, `LoadingScreen.client.luau`, `UiAssetPreloader.luau`.
- `DungeonRuntimeDomain.luau` logic (it already reads `BossCutsceneRules.INTRO_FREEZE_SEC` — verify and leave untouched unless it hardcoded `2.2`).
- `Boss.model.json`, Excel `.xlsx`/`.txt`, `WildHunter.csv`, `LocalizationKeys.luau`.

## 3. Root Causes Verified From Playtest Video
1. **No Dumbbells in Hands**: `Stage1/Boss` is a single skinned `MeshPart` with a `HumanoidRigDescription` + `Bone` hierarchy (NO `RightHand`/`LeftHand` `BasePart`s). `Present.findGymGrip` only checked `IsA("BasePart")`, fell back to `visual.bossRoot`, and welded one dumbbell inside the boss's pelvis/root! Also `Boss_Gym_Idle_DumbbellCurl` curls **both arms**, so both `RightHand` and `LeftHand` need a dumbbell.
2. **Camera Aimed at Chest/Abs (Head Cropped Off)**: `BossCutsceneDriver` aimed `CFrame.lookAt` at `chestPosition(model)` (`root.Position + (0, 1.4, 0)`) with `cameraHeightOffset = -1.5`, slicing the boss's head completely above the top of the viewport.
3. **Close-Up Hold Too Short**: `2.0s` total (`1.1s` HeroArc) snapped back before players could enjoy the boss's face, flex, and banner. Reference standard for action RPG boss intros is **`3.20s` total** (`0.45s` PushIn -> `0.90s` FaceSweep/Roar -> **`1.20s` FaceHold** -> `0.65s` Return).
4. **Skinned Head Missing in Defeat Dizzy VFX**: `headPosition(model)` only searched exact `"Head"`, missing `HumanoidRigDescription.HeadBase` / `mixamorig:Head` bones.
5. **Doorway Return Camera Clipping & Stray Floor Billboards**: Triggering the cutscene right on the doorway threshold left the player directly under the doorway lintel when the camera returned, and non-boss `BillboardGui`s in the floor model bled into the cinematic frame.

## 4. Specification & Data Contracts

### 4.1 `BossCutsceneRules.luau` (Pure Luau — Zero Roblox Globals)
1. **Updated Types & Constants**:
   ```luau
   export type IntroBeat = "PushIn" | "HeroArc" | "FaceHold" | "Return"

   export type FaceFramingSpec = {
       lookOffsetY: number, -- vertical offset from face center (slightly below eyes so ears + shoulders + banner fit)
       baseDistance: number, -- studs in front of face during HeroArc
       holdDistance: number, -- closer studs during FaceHold
       eyeHeightOffset: number, -- camera eye Y offset relative to look target (near eye-level / gentle hero tilt)
   }
   ```
   - `INTRO_DURATION_SEC = 3.2`
   - `INTRO_FREEZE_SEC = 3.4`
   - Keep `DEFEAT_DURATION_SEC = 2.2`, `DIZZY_VFX_LIFETIME_SEC = 3.6`.
2. **Updated `evaluateIntroShot(elapsedSec: number, durationSec: number?): IntroShotSample`**:
   - Default `durationSec = INTRO_DURATION_SEC` (`3.2`).
   - Normalized canonical beats across `0.00 .. 3.20s`:
     - **`0.00 .. 0.45s` (`PushIn`)**:
       - `cameraDistance` eases `22.0 -> 11.5` (used as multiplier reference `distance / 11.5` or direct fallback)
       - `cameraHeightOffset` eases `1.2 -> -0.25`
       - `arcAngleDeg = -12`
       - `fov` eases `70 -> 46`
       - `letterboxAlpha` eases `0 -> 1`, `bannerAlpha = 0`, `returnBlend = 0`.
     - **`0.45 .. 1.35s` (`HeroArc`, `0.90s`)**:
       - `cameraDistance = 11.5`
       - `cameraHeightOffset = -0.25`
       - `arcAngleDeg` eases `-12 -> +6`
       - `fov = 46`
       - `letterboxAlpha = 1`
       - `bannerAlpha` eases `0 -> 1` over `0.45 .. 0.70s`, then stays `1`.
     - **`1.35 .. 2.55s` (`FaceHold`, `1.20s` — dedicated face close-up hold!)**:
       - `cameraDistance` eases `11.5 -> 10.0` (gentle dramatic creep-in onto the boss's face!)
       - `cameraHeightOffset` eases `-0.25 -> 0.0` (level with eyes)
       - `arcAngleDeg` eases `+6 -> +10` (subtle living drift)
       - `fov` eases `46 -> 42`
       - `letterboxAlpha = 1`, `bannerAlpha = 1`, `returnBlend = 0`.
     - **`2.55 .. 3.20s` (`Return`, `0.65s`)**:
       - `returnBlend` cubic-out `0 -> 1`
       - `cameraDistance = 10.0`, `cameraHeightOffset = 0.0`, `arcAngleDeg = 10`
       - `fov` eases `42 -> 70`
       - `letterboxAlpha = 1 - returnBlend`, `bannerAlpha = 1 - returnBlend`.
   - `shouldTriggerRoar = t >= 0.55`, `shouldTriggerShake = t >= 0.60`.
3. **New Pure Helper `BossCutsceneRules.computeFaceCloseUpFraming(bossHeightStuds: number?): FaceFramingSpec`**:
   - Clamp `h`: if non-finite or `<= 0`, use default `10.0`; else `math.clamp(bossHeightStuds, 4.0, 28.0)`.
   - Return:
     - `lookOffsetY = -h * 0.05` *(centers the face in the upper-middle third so tall rabbit ears stay fully inside the top letterbox and the bottom banner never covers the chin/shoulders)*
     - `baseDistance = math.clamp(h * 0.92, 8.5, 16.0)`
     - `holdDistance = math.clamp(h * 0.80, 7.5, 14.0)`
     - `eyeHeightOffset = math.clamp(-h * 0.025, -0.45, 0)`

### 4.2 Dual-Hand Skinned-Bone Dumbbell Mount & Doorway Nudge (`DungeonRuntimeAdapter.luau`)
1. **Replace single `gymProp: Model?` with `gymProps: { Model }`**:
   - Clean up all entries in `visual.gymProps` on floor teardown, routine change, or hide (`for _, prop in visual.gymProps do prop.Parent = nil end`).
   - Add `gymPropHideAt: number?` (optional grace): when `frozen` (`now < bossIntroFreezeUntil`), keep dumbbells visible for the first `0.30s` (`now < (freezeUntil - BossCutsceneRules.INTRO_FREEZE_SEC + 0.30)`) so the player sees the boss holding dumbbells as the zoom-in begins, then hide them right as the flex starts!
2. **Skinned-Bone + R15 Dual-Hand Resolver (`Present.findGymHandAnchors(model: Model): { Attachment | Bone }`)**:
   - Helper `resolveRigAttachment(rigDesc: Instance, propNames: { string }): (Attachment | Bone)?`: safely reads `(rigDesc :: any)[prop]` via `pcall`; returns it if `typeof(v) == "Instance" and (v:IsA("Bone") or v:IsA("Attachment"))`.
   - For each side (`Right`, `Left`):
     1. If `rigDesc = model:FindFirstChildOfClass("HumanoidRigDescription")` exists:
        - Try `Right`: `{ "RightHand", "RightWrist", "RightElbow" }`; `Left`: `{ "LeftHand", "LeftWrist", "LeftElbow" }`.
     2. Fallback Bone scan over `model:GetDescendants()` (`desc:IsA("Bone")`): match case-insensitive `"righthand"` / `"lefthand"` (handles `mixamorig:RightHand`, `RightHand`, `Hand_R`, etc.).
     3. Fallback R15 BasePart (`RightHand` / `LeftHand` / `Right Arm` / `Left Arm`): find or create an `Attachment` named `"GymHandMount"` inside that `BasePart` (at `RightGripAttachment` / `LeftGripAttachment` local CFrame if present, else `CFrame.new(0, -0.35, 0)`).
   - Return all found anchors (1 or 2 — both hands when present!).
3. **RigidConstraint Mounting (`Present.mountDumbbellToAnchor(prop: Model, boss: Model, anchor: Attachment | Bone)`)**:
   - Ensure `handle = prop.PrimaryPart or prop:FindFirstChild("Handle", true) or prop:FindFirstChildWhichIsA("BasePart", true)`.
   - Ensure **every non-handle `BasePart`** inside `prop` is welded to `handle` via a `WeldConstraint` (so procedural models from Studio MCP never fall apart when unanchored!), and set **all** `BasePart`s inside `prop` to:
     - `Anchored = false`, `CanCollide = false`, `CanQuery = false`, `CanTouch = false`, `Massless = true`.
   - Find or create `gripAtt = handle:FindFirstChild("GymPropGrip")` (`Attachment`); if missing, create `Attachment` named `"GymPropGrip"` on `handle` at `CFrame.identity`.
   - Remove any stale `WeldConstraint` named `"GymPropWeld"` or `RigidConstraint` named `"GymPropRigid"` on `handle`.
   - Create `RigidConstraint`:
     - `rigid.Name = "GymPropRigid"`
     - `rigid.Attachment0 = anchor` *(works natively on BOTH `Bone` and `Attachment` in Roblox!)*
     - `rigid.Attachment1 = gripAtt`
     - `rigid.Enabled = true`
     - `rigid.Parent = handle`
   - Parent `prop` under `boss` (`prop.Parent = boss`).
   - Also scale whitebox fallback dumbbell to match boss proportions (`handle` length `2.6`, heads `0.85×1.35×1.35`, with bold gold/iron contrast) when `Prop_GymDumbbell` prefab is absent.
   - Note: Only if NO hand bone/part anchor is found at all (pure primitive whitebox boss), fall back to placing 1 dumbbell at `visual.bossRoot.CFrame * CFrame.new(2.2, 0.5, -1.6)` welded to `bossRoot`.
4. **Doorway-Threshold Anti-Clip Nudge on Boss Zone Entry**:
   - Inside `DungeonRuntimeAdapter.luau` where `DungeonRuntimeDomain.enterBossZone(...)` succeeds (lines ~3898):
     - If the player's horizontal distance from `layout.bossArenaCenter` is `> layout.bossArenaRadius - 3.5` (meaning they just triggered at the doorway lintel), smoothly step their `HumanoidRootPart` inward along the vector toward `layout.bossArenaCenter` by `3.5` studs (preserving `Y` and facing the boss) so they stand cleanly inside the arena floor when the cutscene plays and finishes!

### 4.3 Face-Aimed Intro Camera, Skinned Head Dizzy Tracking & Floor Billboard Suppression (`BossCutsceneDriver.luau`)
1. **Unified Skinned-Bone Face/Head Resolver (`resolveBossHeadAndHeight(model: Model): (Vector3, number)`)**:
   - Measure `bossHeight`:
     - Compute `boxCf, boxSize = model:GetBoundingBox()`.
     - `bossHeight = math.clamp(boxSize.Y, 4.0, 28.0)`.
   - Resolve `headPos`:
     1. Check `rigDesc = model:FindFirstChildOfClass("HumanoidRigDescription")`: safely read `(rigDesc :: any).HeadBase` (then `(rigDesc :: any).Head`). If it is a `Bone`, return `bone.TransformedWorldCFrame.Position + Vector3.new(0, bossHeight * 0.06, 0)` (note: `HeadBase` sits at neck/jaw base, so `+ 0.06 * bossHeight` lands squarely on the eyes/nose center!).
     2. Search `model:GetDescendants()` for a `BasePart` named `"Head"` (`part.Position`) or a `Bone` whose lowercase name contains `"head"` (excluding `"top"`/`"end"` tips if a primary `"head"` bone exists; use `bone.TransformedWorldCFrame.Position`).
     3. Fallback: `Vector3.new(boxCf.Position.X, boxCf.Position.Y + boxSize.Y * 0.34, boxCf.Position.Z)` (upper 84% of bounding box — always near the face even on untagged meshes!).
   - **Update `headPosition(model)` (for Defeat Dizzy Stars)**:
     - Call `resolveBossHeadAndHeight(model)` and return `headPos + Vector3.new(0, math.clamp(bossHeight * 0.22, 1.8, 3.2), 0)` so spinning dizzy stars orbit cleanly right above the knocked-out skinned boss's head!
2. **Intro Shot Face Framing (`stepIntro`)**:
   - Call `local facePos, bossHeight = resolveBossHeadAndHeight(shot.bossModel)`.
   - Call `local framing = BossCutsceneRules.computeFaceCloseUpFraming(bossHeight)`.
   - Compute `lookTarget = facePos + Vector3.new(0, framing.lookOffsetY, 0)`.
   - Scale distance smoothly from `sample.cameraDistance` (canonical `22.0 -> 11.5 -> 10.0`) onto the boss's actual height:
     - `local scale = sample.cameraDistance / 11.5` (so `HeroArc = 1.0 * framing.baseDistance`, `FaceHold` creeps in to `~0.87 * framing.baseDistance`, `PushIn` starts at `~1.91 * framing.baseDistance`).
     - `local dist = framing.baseDistance * scale`
     - `local eyeOffsetY = framing.eyeHeightOffset + (sample.cameraHeightOffset + 0.25)` *(keeps PushIn starting slightly above and settling cleanly at eye-level during `HeroArc` / `FaceHold`!)*
   - Build `bossCf = cameraShot(lookTarget, shot.forward, dist, eyeOffsetY, sample.arcAngleDeg)`.
   - When returning (`sample.returnBlend > 0`), recompute a clean post-cutscene `returnTargetCFrame` if the player was moved inward from the doorway (or fall back to `shot.savedCFrame`), looking from behind the player toward the boss so the doorway lintel never blocks the view!
3. **Hide Floor-Level Stray `BillboardGui`s During Cutscene (`hideBossBillboards`)**:
   - Search `local scope: Instance = shot.bossModel.Parent or shot.bossModel` (the floor folder under `WildHunterDungeons`, NEVER all of Workspace).
   - Temporarily disable all `BillboardGui` descendants of `scope` (saving previous `Enabled` state in `shot.billboards`) and restore all of them inside `restoreBossBillboards(shot)` on finish/cancel!

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossCutsceneRules.spec.luau` verifies:
  - `INTRO_DURATION_SEC == 3.2` and `INTRO_FREEZE_SEC == 3.4`.
  - `evaluateIntroShot` transitions cleanly through `"PushIn"` (`0.0..0.45`), `"HeroArc"` (`0.45..1.35`), `"FaceHold"` (`1.35..2.55`, distance decreases `11.5 -> 10.0`, FOV `46 -> 42`), and `"Return"` (`2.55..3.20`).
  - `computeFaceCloseUpFraming` scales sensibly across small (`5` studs), medium (`11` studs), giant (`22` studs), and invalid (`0`, `NaN`, `-5`) boss heights.
- [x] `tests/unit/DungeonRuntimeDomain.spec.luau` passes with `bossIntroFreezeUntil` honoring `BossCutsceneRules.INTRO_FREEZE_SEC` (`3.4s`).
- [x] `DungeonRuntimeAdapter.luau` mounts dumbbells to both `RightHand` and `LeftHand` `Bone`s via `RigidConstraint` (with `HumanoidRigDescription` + `*Hand*` bone fallback + R15 part fallback) and welds internal prop parts with `Anchored = false`, `CanCollide = false`, `Massless = true`.
- [x] `BossCutsceneDriver.luau` resolves `HumanoidRigDescription.HeadBase` for both Intro face framing and Defeat dizzy stars, hides/restores floor `BillboardGui`s, and stays under Luau's 200 local-register limit.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content-check + all `lune` tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/BossCutsceneRules.luau`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/BOSS_CUTSCENE_CONTI.md and docs/tasks/TASK-121.md, then implement strictly within Scope & Files and Data Contracts.
Fix all issues found in the boss encounter playtest video:
1) `BossCutsceneRules.luau` + `tests/unit/BossCutsceneRules.spec.luau`: extend Intro Cutscene to `3.20s` (`INTRO_FREEZE_SEC = 3.4`) adding a `1.20s` `"FaceHold"` beat (`1.35..2.55s`) for proper action-RPG face close-up readability, and add pure `computeFaceCloseUpFraming(bossHeight)`. Verify `DungeonRuntimeDomain.spec.luau` matches `INTRO_FREEZE_SEC`.
2) `DungeonRuntimeAdapter.luau`: fix skinned-bone dumbbell mounting so `Prop_GymDumbbell` attaches to BOTH `RightHand` and `LeftHand` bones (via `HumanoidRigDescription` / `*Hand*` `Bone` + `RigidConstraint` to `GymPropGrip`, welding all internal dumbbell parts unanchored/massless, with R15 part fallback); keep dumbbells visible for the first `0.30s` of the intro zoom-in before hiding; nudge doorway-edge entrants `3.5` studs inside the arena on boss-zone entry so return camera clears the doorway lintel.
3) `BossCutsceneDriver.luau`: resolve `HumanoidRigDescription.HeadBase` / `Head` bone (or bounding-box upper 84% fallback) to aim the Intro camera squarely at the boss's face (no head cropping!) AND position Defeat dizzy stars accurately above skinned boss heads; hide & restore all floor-folder `BillboardGui`s during cutscenes.
Do NOT modify IdleHudController, DiabloHudBar, CombatController, LobbySignboardController, LoadingScreen, EquipmentHudController, Boss.model.json, Excel sheets, or WildHunter.csv.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, confirm client/server scripts stay under 200 locals, and report changed files and test summary concisely.
```

## 7. Result
- `verify.ps1`: `PASS 685/685 (79 files)`. `luau.compile` succeeded for `BossCutsceneRules.luau`, `DungeonRuntimeAdapter.luau`, and `BossCutsceneDriver.luau` (under 200 locals).
- Intro is `3.20s` (`PushIn` 0.45 / `HeroArc` 0.90 / `FaceHold` 1.20 / `Return` 0.65) with `INTRO_FREEZE_SEC = 3.4` and `computeFaceCloseUpFraming`. The aggro seal test steps at the freeze end so the pattern still starts.
- Dumbbells mount to both hands with `RigidConstraint`, stay visible for the first `0.30s` of the intro freeze, and doorway-edge entrants step `3.5` studs inward. The intro camera aims at `HeadBase` / the upper 84% of the bounds, and floor `BillboardGui`s hide for the shot.
- Excel, `WildHunter.csv`, `LocalizationKeys.luau`, and `DungeonRuntimeDomain.luau` were not changed. Studio play was not run.
