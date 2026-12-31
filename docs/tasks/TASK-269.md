# TASK-269: Redesign PenFence_Lv11..15 Top Ornaments (Olympia Weight Plate & Kettlebell Finials) & Author 3D PullUpBar Prefab

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(3D architectural visual polish, Roblox Studio MCP prefab authoring, lighting/material restraint, and high-craft Gym props)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) if code/verify integration issues arise.
- **Status**: DONE
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Redesign the perimeter pillar top ornaments on `PenFence_Lv11` through `PenFence_Lv15` in Roblox Studio by replacing the jarring neon-magenta diamond cubes with cohesive **Option A: Olympia Weight Plate & Kettlebell Finials** and dialing back excessive magenta neon bloom, and author the matching high-craft 3D **`PullUpBar`** prefab for `TASK-267`.

## 2. Scope & Files
### Create / Modify (Roblox Studio MCP + Fallback Sync)
- **Roblox Studio Cloud Place** (`ServerStorage.Prefabs`):
  - `ServerStorage.Prefabs.PenFence_Lv11` .. `ServerStorage.Prefabs.PenFence_Lv15` *(replace magenta neon top cubes with Olympia Weight Plate medallions & Corner Kettlebell/Dumbbell finials; refine pillar neon slits)*
  - `ServerStorage.Prefabs.GymProps.PullUpBar` & `ReplicatedStorage.Prefabs.GymProps.PullUpBar` *(new 3D heavy-duty Olympia Pull-Up Bar rack matching `TASK-267` dimensions)*
- **Code fallback alignment** (optional/small sync only if whitebox fallback in `LobbyWhiteboxAdapter.luau` builds `RuneCrystal` for `Lv11..15`):
  - `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau` *(replace `RuneCrystal` neon blocks on `tier >= 11` with Olympia Weight Plate / Kettlebell finial geometry so whitebox fallback never regresses to magenta cubes)*

### Out of Scope (Do NOT touch)
- `PenFence_Lv1` .. `PenFence_Lv10` prefabs
- `PenWorkoutRules.luau`, `PenWorkoutAdapter.luau`, `PenWorkoutDriver.luau` (`TASK-267`)
- `GradeDataSheet.xlsx`, `CompanionGradeVisualRules.luau`, `VfxManager.luau`, `PenWorldController.client.luau` (`TASK-268`)
- `default.project.json` (NEVER map `ServerStorage.Prefabs` in Rojo; preserve `"$ignoreUnknownInstances": true`)

## 3. Reference (Optional — KDS Reuse)
- Visual issues documented in user-supplied `헬스장테두리상단장식.png` (red circles highlighting the bright magenta neon rotated cubes atop every perimeter pillar of `PenFence_Lv11..15`).
- Layout & dimensions reference from `TASK-267`:
  - `PenFence` perimeter footprint: `50` wide (X) × `130` deep (Z), front gate on `-Z` with `>= 20` studs clear overhead passage height (`GateClearanceY >= 20`).
  - `PullUpBar` station (`Station 20`): centered at rear wall interior (`x = 0, z = +depth * 0.445`), width `18.0` studs along X, grip bar centerline at **`Y = 19.5` studs** above floor (`Attribute "BarHeightStuds" = 19.5`).

## 4. Specification & Data Contracts

### A. `PenFence_Lv11` .. `PenFence_Lv15` Top Ornament Redesign (Option A: Olympia Weight Plate & Kettlebell Finials)
1. **Remove Legacy Neon Cubes**:
   - Inspect every `PenFence_Lv11` through `PenFence_Lv15` model in `ServerStorage.Prefabs`.
   - Remove all magenta/pink rotated `Neon` diamond/cube parts (`RuneCrystal` or unnamed pink neon blocks) sitting on top of the perimeter wall pillars and corner pillars.
2. **Material & Lighting Restraint (High-Craft Gym Palette)**:
   - Primary structural palette:
     - Matte Dark Iron / Obsidian Steel: `Enum.Material.Metal`, `Color3.fromRGB(32, 36, 48)` (or deep navy-charcoal `#1E2233`)
     - Brushed Champion Gold: `Enum.Material.Metal`, `Color3.fromRGB(235, 190, 75)`
     - Royal Accent Trim (non-neon): `Enum.Material.SmoothPlastic`, deep royal purple `Color3.fromRGB(92, 45, 145)`
   - **Reduce `Neon` area by ~80%**:
     - Tone down overly wide/blinding magenta pillar neon slits (narrow width by >= 50%, recess inside gold/iron bezel, and shift harsh neon magenta to refined warm champagne gold `Color3.fromRGB(255, 224, 150)` or subtle controlled violet-gold accent).
     - Keep max `<= 4` lights per fence model, all `Shadows = false`.
3. **Replace Perimeter Top Ornaments with Option A Finials**:
   - **4 Corner Pillars (`CornerPillar` tops)**:
     - Mount an **Olympia Golden Kettlebell Trophy Finial** (or crossed-dumbbell pedestal crest): dark-iron stepped pedestal base + matte-black/champagne-gold sculpted kettlebell body with arched top handle and embossed gold band.
     - Scale proportionally to corner pillars (`~3.4–4.2` studs wide, `~4.5–5.5` studs tall).
   - **Intermediate Side & Back Wall Pillars (where the red-circled magenta cubes sit)**:
     - Mount an **Upright Olympia Weight Plate Medallion**: a circular matte-black iron weight plate standing upright in a brushed-gold saddle cradle on top of each pillar cap, featuring raised concentric gold outer rim, embossed spokes/notches, and a small recessed center hub (optional thin 0.12-stud warm-gold accent ring — NOT a glowing neon block).
     - Scale cleanly (`~2.8–3.4` studs diameter) and orient parallel to the wall edge so the plate faces outward/inward cleanly.
   - **Subtle Progression Across `Lv11` → `Lv15`**:
     - `Lv11–12`: Iron weight plate with brushed silver/gold rim + matte iron corner kettlebells.
     - `Lv13–14`: Double-layered dark-iron & gold weight plates + gold-rimmed corner kettlebells.
     - `Lv15`: Champion Gold & Obsidian Olympia weight plate medallions with crown/laurel saddle detail + full Golden Kettlebell corner trophies (harmonizing seamlessly with the Lv.15 Barbell-Crown entrance arch!).
4. **Collision & VFX Contract**:
   - Every decorative top finial part MUST have `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false`.
   - Any `ParticleEmitter` MUST set attributes `PenFenceVfx = true` and `BaseVfxRate = emitter.Rate`.
   - Preserve `PrimaryPart` pivot, `50×130` footprint, and `>= 20` studs gate clearance height.

### B. 3D `PullUpBar` Prefab (`ServerStorage.Prefabs.GymProps.PullUpBar` & `ReplicatedStorage.Prefabs.GymProps.PullUpBar`)
1. **Exact Dimensions & Contract (Matching `TASK-267`)**:
   - Model Name: `PullUpBar`, `PrimaryPart`: invisible `MountOrigin` at local `(0, 0, 0)` (floor level).
   - Attribute on Model: `BarHeightStuds = 19.5` (number).
   - Horizontal span: `18.0` studs between left/right heavy uprights (`X = -9.0` and `X = +9.0`), total rack depth `<= 5.5` studs along Z so it sits cleanly along the rear wall (`z = +depth * 0.445`) without intruding into the yellow patrol track.
   - Grip bar part named **`TopBar`**: horizontal cylinder along X at `Y = 19.5` studs, diameter `0.75` studs, brushed chrome/steel knurled grip feel, with brushed-gold collars and end caps.
   - Uprights & Bracing: heavy matte dark-iron power-rack uprights with chamfered/stepped base plates resting cleanly on `Y = 0`, diagonal gusset braces, lower weight-plate storage pegs on the outside of the posts (visual polish!), and a compact **gold dumbbell crest plate** above the top bar (`Y > 20.5`) so it stays clear of hanging monster heads/hands.
   - All parts: `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`.
2. **Replication & Save**:
   - Save `PullUpBar` under `ServerStorage.Prefabs.GymProps.PullUpBar` AND mirror into `ReplicatedStorage.Prefabs.GymProps.PullUpBar` (matching existing `Barbell` / `Kettlebell` layout).
   - Save the updated Cloud Place via `save_place`.

### C. Whitebox Fallback Sync (`LobbyWhiteboxAdapter.luau`)
- In `LobbyWhiteboxAdapter.luau`, for `spec.tier >= 11` when `spec.hasRuneCrystals` is true, build a clean matte-iron + gold upright Weight Plate medallion (`Cylinder` + gold rim) instead of a glowing crimson/magenta `Neon` `RuneCrystal` block, keeping `verify.ps1` green.

## 5. Acceptance Criteria
- [x] In Roblox Studio, `PenFence_Lv11`..`PenFence_Lv15` have zero magenta/pink neon cubes on perimeter pillars, replaced with Olympia Weight Plate medallions & corner Kettlebell trophies; gate clearance remains `>= 20` studs.
- [x] `PullUpBar` exists in `ServerStorage.Prefabs.GymProps` and `ReplicatedStorage.Prefabs.GymProps` with `BarHeightStuds = 19.5`, `TopBar` at `Y = 19.5`, width `18.0`, floor-seated base at `Y = 0`.
- [x] Studio place saved (`save_place`) and visual screenshot check confirms clean, cohesive Gym aesthetic without excessive neon bloom.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 if `LobbyWhiteboxAdapter.luau` was updated.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`GPT-6.3 Astra`** (Codex with Roblox Studio MCP)
```text
Read docs/tasks/TASK-269.md and execute strictly within its Scope & Files and Data Contracts.
Use Roblox Studio MCP (`list_roblox_studios`, `execute_luau`, `screen_capture`, `save_place`) to:
1. Redesign `ServerStorage.Prefabs.PenFence_Lv11` through `PenFence_Lv15` with Option A (Olympia Weight Plate medallions on intermediate pillars + Golden Kettlebell finials on corner pillars) and tone down harsh magenta neon slits into refined dark-iron + brushed-gold Olympia Gym styling.
2. Author the heavy-duty 3D `PullUpBar` prefab (`BarHeightStuds = 19.5`, `TopBar` at Y=19.5, span=18.0) under both `ServerStorage.Prefabs.GymProps.PullUpBar` and `ReplicatedStorage.Prefabs.GymProps.PullUpBar`.
3. Update `LobbyWhiteboxAdapter.luau` fallback for `tier >= 11` if needed, run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1`, call `save_place`, and update `Status` in `docs/tasks/TASK-269.md` to `DONE`.
Do NOT modify anything listed under Out of Scope. Report changed prefabs/files, measured heights/clearances, and verification results concisely.
```
