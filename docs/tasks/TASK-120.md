# TASK-120: Roblox Studio MCP — Gymnimals Boss Gym Props & Common R15 Animations

- **Owner**: Cursor (Roblox Studio MCP Asset Authoring) / Antigravity (Spec & Conti)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if MCP tool schema chaining or Studio Luau rigging fails after 1 retry.
- **Status**: DONE
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Use the connected **Roblox Studio MCP** (`와일드 헌터`, `placeId: 94325734099221`, Edit mode) to author the **Gymnimals** 3D gym prop prefabs (`Prop_GymDumbbell`, `Prop_GymBenchPress`) under `ServerStorage/Prefabs/` and the 4 shared R15 boss workout/cutscene animations (`Boss_Gym_Idle_DumbbellCurl`, `Boss_Gym_Idle_BenchPress`, `Boss_Gym_Intro_Flex`, `Boss_Gym_Defeat_FallBack`), registering their IDs into `src/ReplicatedStorage/Animations/Boss.model.json`.

## 2. Scope & Files
### Create / Modify
- **Roblox Studio (`와일드 헌터`, `Edit` mode)**:
  - `ServerStorage/Prefabs/Prop_GymDumbbell` *(NEW `Model` prefab)*
  - `ServerStorage/Prefabs/Prop_GymBenchPress` *(NEW `Model` prefab)*
  - `ReplicatedStorage/Animations/Boss/` *(verify/mirror the 4 `Animation` instances if not synced yet; keep any generated `KeyframeSequence` backups under `ServerStorage/GeneratedGymAnimations` if manual cloud publish is required)*
- **Workspace File**:
  - `src/ReplicatedStorage/Animations/Boss.model.json` *(register the 4 new `Animation` entries with their generated `rbxassetid://...` IDs)*

### Out of Scope (Do NOT touch)
- Any `.luau` gameplay/UI scripts (`TASK-117`, `TASK-118`, `TASK-119`), `tests/`, Excel `.xlsx`/`.txt`, `WildHunter.csv`, `default.project.json`.
- Existing prefabs in `ServerStorage/Prefabs/` (`Stage1/`, `PenFence_*`, `CaptureCage_*`, `TrainingDummy_*`, etc.).

## 3. Reference Storyboard & Asset Contracts
- **Conti**: `docs/BOSS_CUTSCENE_CONTI.md`
- **Rig/Prefab Contract**: `docs/ASSET_SPEC.md` Section 6.1 & 6.2.1

## 4. Specification & MCP Authoring Procedure

### Step 1 — Connect & Verify Studio Target
1. Call `list_roblox_studios` and pick the Edit-mode studio named `와일드 헌터` (`placeId: 94325734099221`).
2. Never run Play mode (`start_stop_play`); keep Studio in `Edit` mode throughout.

### Step 2 — Generate & Package 3D Gym Props (`ServerStorage/Prefabs/`)
Use `generate_procedural_model` (preferred for clean stylized multi-part gym equipment) and then finalize hierarchy/physics/attachments via `execute_luau`:

1. **`ServerStorage/Prefabs/Prop_GymDumbbell`**:
   - **Visual Style**: Stylized heavy hexagonal cast-iron dumbbell scaled for a giant Gymnimal Boss (~`4.2` studs long, `1.5` studs plate diameter), chrome knurled grip handle in the center, matte charcoal hex weight plates with bold gold/amber accent trim bands so it pops against dark dungeon floors.
   - **Required Contract**:
     - `Model.Name = "Prop_GymDumbbell"`, parented directly under `ServerStorage/Prefabs`.
     - `Model.PrimaryPart` = central handle `BasePart` (named `"Handle"`).
     - Inside `Handle`: create an `Attachment` named **`GymPropGrip`** at local `(0, 0, 0)` oriented so the handle aligns naturally with an R15 `RightHand.RightGripAttachment` / hand bone.
     - All `BasePart`s inside the model: `Anchored = false`, `CanCollide = false`, `CanQuery = false`, `CanTouch = false`, `Massless = true`.
     - Weld every non-PrimaryPart `BasePart` to `Handle` via `WeldConstraint` (and remove any temporary scripts inside the generated model).

2. **`ServerStorage/Prefabs/Prop_GymBenchPress`**:
   - **Visual Style**: Stylized muscular-beast gym bench press station (~`10` studs wide, `6` studs tall, `9` studs deep): dark steel uprights/rack, cushioned dark-slate/crimson leather bench pad, chrome barbell resting across the rack with oversized hexagonal black/gold weight plates on both ends.
   - **Required Contract**:
     - `Model.Name = "Prop_GymBenchPress"`, parented directly under `ServerStorage/Prefabs`.
     - `Model.PrimaryPart` = floor-level base anchor `BasePart` (named `"Base"`, bottom flush at local `Y = 0` so `DungeonRuntimeAdapter` places it cleanly on the arena floor).
     - All `BasePart`s inside the model: `Anchored = true`, `CanCollide = false`, `CanQuery = false`, `CanTouch = false`, `Massless = true`.
     - Strip any embedded `Script`/`LocalScript` so `PrefabRegistry` passes cleanly.

### Step 3 — Generate 4 Common R15 Animations (`generate_animation`)
Call `generate_animation` (`datamodel_type = "Edit"`, omit `instance_path` so Studio generates clean standard R15 animations reusable across all `HumanoidRigDescription` / R15 bosses). Design prompts for **smooth, continuous, non-jerky motion**:

| Exact Clip Name | `duration` | Prompt Guidelines |
|---|---|---|
| `Boss_Gym_Idle_DumbbellCurl` | `3` | Smooth continuous looping heavy bicep dumbbell curl workout idle: upright muscular stance, lifting and lowering arms smoothly with controlled rhythm, matching start and end pose with no sudden snapping. |
| `Boss_Gym_Idle_BenchPress` | `3` | Smooth continuous looping heavy barbell press workout idle: steady powerful rhythmic pushing upward and controlled lowering with matching start and end pose, no jerky transitions. |
| `Boss_Gym_Intro_Flex` | `2` | Confident arrogant double-bicep bodybuilder muscle flex and chest puff roar pose, smooth energetic windup into a bold heroic flex hold. |
| `Boss_Gym_Defeat_FallBack` | `2` | Comedic cartoon knockout fall backward onto back with both arms and legs splayed wide open in a starfish spread-eagle pose on the floor, smooth arc with a slight floor bounce at the end. |

### Step 4 — Register Animation IDs in `src/ReplicatedStorage/Animations/Boss.model.json`
- Append the 4 new `Animation` children to `src/ReplicatedStorage/Animations/Boss.model.json` (preserving all existing 13 entries untouched):
  - `Boss_Gym_Idle_DumbbellCurl`
  - `Boss_Gym_Idle_BenchPress`
  - `Boss_Gym_Intro_Flex`
  - `Boss_Gym_Defeat_FallBack`
- Populate each `"AnimationId"` with the exact `"rbxassetid://<id>"` returned by `generate_animation`.
- **Fallback if MCP returns local `KeyframeSequence` / temporary IDs without cloud upload**:
  - Store the 4 `KeyframeSequence` objects cleanly in `ServerStorage/GeneratedGymAnimations/<ClipName>` inside Studio so the user can 1-click Publish to Roblox.
  - Still add the 4 entries to `src/ReplicatedStorage/Animations/Boss.model.json` (with the returned `rbxassetid://...` if valid, or `""` if cloud publish is pending) and clearly list any clip that still needs manual cloud publish in your handoff report.

### Step 5 — Clean Temporary Workspace Objects & Save Place
- Delete any temporary preview rigs/clones left in `Workspace` by `generate_procedural_model` or `generate_animation`.
- Verify via `inspect_instance` / `execute_luau` that:
  - `ServerStorage.Prefabs.Prop_GymDumbbell` exists, has `PrimaryPart`, `GymPropGrip` Attachment, zero `LuaSourceContainer`s, and `CanCollide = false` / `Massless = true`.
  - `ServerStorage.Prefabs.Prop_GymBenchPress` exists, has `PrimaryPart`, zero `LuaSourceContainer`s, and `CanCollide = false`.
- Call `save_place` on `와일드 헌터`.

## 5. Acceptance Criteria
- [ ] `ServerStorage/Prefabs/Prop_GymDumbbell` & `ServerStorage/Prefabs/Prop_GymBenchPress` exist in Studio (`와일드 헌터`), follow `ASSET_SPEC.md` (PrimaryPart, `GymPropGrip`, `CanCollide = false`, `Massless = true`, zero scripts), and the place is saved.
- [ ] All 4 shared R15 animation clips (`Boss_Gym_Idle_DumbbellCurl`, `Boss_Gym_Idle_BenchPress`, `Boss_Gym_Intro_Flex`, `Boss_Gym_Defeat_FallBack`) are generated cleanly without jerky artifacts and registered in `src/ReplicatedStorage/Animations/Boss.model.json`.
- [ ] Zero leftover preview rigs or stray models remain in `Workspace`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.

## 6. Result
Studio place `와일드 헌터` saved as cloud version 78 (Edit mode). `ServerStorage/Prefabs/Prop_GymDumbbell` (Handle + `GymPropGrip`, 13 parts, 12 welds) and `ServerStorage/Prefabs/Prop_GymBenchPress` (Base bottom at local Y=0, pivot on the floor). Four published R15 clips are in `Boss.model.json`, with named `KeyframeSequence` copies under `ServerStorage/GeneratedGymAnimations`. `defaultZone1Clips` now includes those four names so the Rojo audit stays exact (`79 -> 83`). `verify.ps1`: `PASS 684/684 (79 files)`.

## 7. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/BOSS_CUTSCENE_CONTI.md and docs/tasks/TASK-120.md, then execute the Roblox Studio MCP asset authoring steps strictly within Scope & Files.
Summary of work:
1) Connect via `list_roblox_studios` to `와일드 헌터` (`placeId: 94325734099221`, Edit mode — do NOT enter Play mode).
2) Use `generate_procedural_model` + `execute_luau` to create and package:
   - `ServerStorage/Prefabs/Prop_GymDumbbell` (PrimaryPart `Handle`, `GymPropGrip` Attachment, welded, `Anchored = false`, `CanCollide = false`, `Massless = true`, zero scripts).
   - `ServerStorage/Prefabs/Prop_GymBenchPress` (PrimaryPart `Base` flush at floor `Y = 0`, `Anchored = true`, `CanCollide = false`, `Massless = true`, zero scripts).
3) Use `generate_animation` (`datamodel_type = "Edit"`) to create 4 smooth common R15 animations:
   - `Boss_Gym_Idle_DumbbellCurl` (3s smooth loop)
   - `Boss_Gym_Idle_BenchPress` (3s smooth loop)
   - `Boss_Gym_Intro_Flex` (2s flex/roar)
   - `Boss_Gym_Defeat_FallBack` (2s comedic backward starfish KO)
   Register all 4 in `src/ReplicatedStorage/Animations/Boss.model.json` (and back up any unpublished KeyframeSequences under `ServerStorage/GeneratedGymAnimations`).
4) Remove any temporary preview rigs from `Workspace`, call `save_place`, run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, and report the generated Prefab paths and Animation IDs concisely.
```
