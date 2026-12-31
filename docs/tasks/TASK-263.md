# TASK-263: Training Dummy Lv.16..30 (`Dummy_Lv16..30.glb`) — Blender MCP Normalization (120% Scale, Uniform Post, Z-Fighting Clean) & Studio Prefab Registration

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(Blender MCP automated mesh normalization + Roblox Studio MCP upload, prefab assembly, multi-angle `screen_capture`, and `save_place` per `AGENTS.md`)*
- **Fallback Escalation**: Coordinate with Antigravity (`Gemini Neon`) if Studio mesh upload or `LobbyWhiteboxAdapter` mounting needs runtime adjustment.
- **Depends On**: `TASK-261` (DONE — 1:1 `Lv.1..30` mapping & `120%` training zone), `TASK-262` (DONE — `TrainingDummy_Lv1..15` Z-fighting audit & exact `120%` baseline table)
- **Status**: DONE
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Normalize all 15 newly generated Tripo3D Training Dummy meshes (`assets/meshes/Dummy/Dummy_Lv16.glb` .. `Dummy_Lv30.glb`) via Blender MCP—cleanly removing the baked pedestal from the 10 pedestal-bearing models, cleaning overlapping geometry, scaling to 120% of `TrainingDummy_Lv1..15`, and orienting to Roblox `-Z` front—then register `ServerStorage.Prefabs.TrainingDummy_Lv16` through `TrainingDummy_Lv30` with a unified 120% stationary `Post`, waist spin `Motor6D`, and zero Z-fighting.

## 2. Scope & Files
### Source Assets (Read-Only Inputs — All 15 Verified Present: ~3,000 tris, 1024×1024 texture)
- **Pedestal-bearing 10 models (MUST cleanly remove baked bottom pedestal in Blender)**:
  `assets/meshes/Dummy/Dummy_Lv16.glb`, `Lv17`, `Lv18`, `Lv19`, `Lv21`, `Lv22`, `Lv25`, `Lv26`, `Lv27`, `Lv28`
- **Pedestal-free 5 models (feet already flat at bottom — do NOT clip boot soles)**:
  `assets/meshes/Dummy/Dummy_Lv20.glb`, `Lv23`, `Lv24`, `Lv29`, `Lv30`

### Create / Modify
- `scripts/blender/normalize_dummies_16_30.py` *(reusable automated Blender Python script)*
- `assets/meshes/Dummy/normalized/TrainingDummy_Lv16.fbx` .. `TrainingDummy_Lv30.fbx` *(or `.glb` normalized outputs ready for Roblox import)*
- `scripts/studio/register_dummies_16_30.luau` *(Studio MCP / Command Bar prefab assembly, Z-fighting audit & preview script)*
- Roblox Studio Cloud Place: `ServerStorage.Prefabs.TrainingDummy_Lv16` .. `TrainingDummy_Lv30`

### Out of Scope (Do NOT touch)
- Do NOT edit `src/`, `tests/`, `.xlsx`, `.csv`, `default.project.json`, or `docs/HANDOFF.md`.
- Do NOT overwrite existing `ServerStorage.Prefabs.TrainingDummy_Lv1` .. `TrainingDummy_Lv15`.

## 3. Reference
- Baseline & 120% target specs measured in `docs/tasks/TASK-262.md` Section 7:
  - Existing Studio prefab naming: **`ServerStorage.Prefabs.TrainingDummy_Lv1` .. `TrainingDummy_Lv15`** (so new prefabs MUST be named **`TrainingDummy_Lv16` .. `TrainingDummy_Lv30`**).
  - Existing high-tier `Post B` (`Lv11..15`): `3.00 × 0.35 × 2.35`, `Material = Wood`, `Color = #996038` (`RGB(153, 96, 56)`).
  - Existing `Post`-vs-feet gap: **`0.008` studs** (`Post` top sits `0.008` studs below lowest foot Y).
- Runtime mounting & hit-spin contracts:
  - `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau` (`prepareDummyVisual`, `seatDummyVisual`, `resolveAvailableDummyPrefab`).
  - `src/StarterPlayer/StarterPlayerScripts/Client/LobbySignboardController.client.luau` (`ensureDummyMotors`, `applyDummyPose` — drives `Motor6D` named `"Waist"` directly!).
  - `src/ReplicatedStorage/Shared/Rules/PrefabContractRules.luau` (`REQUIRED_ATTACHMENTS.TrainingDummy = { "VFX_Origin", "UI_Overhead" }`).

## 4. Specification & Data Contracts

### 4.1 Blender MCP Normalization (`scripts/blender/normalize_dummies_16_30.py`)
Process all 15 `.glb` files (`Dummy_Lv16` .. `Dummy_Lv30`) automatically with zero manual Blender editing:
1. **Pedestal Removal (10 models only: `16, 17, 18, 19, 21, 22, 25, 26, 27, 28`)**:
   - Inspect bottom cross-section profile along the vertical axis to detect the exact top surface of the rectangular wooden base slab (where X/Z footprint narrows abruptly from the wide rectangular base to the two boots — typically around `5%–8%` of raw height).
   - Cleanly bisect (`bmesh.ops.bisect_plane`) at the boot-sole plane (`clear_inner=True`, `use_fill=True`), remove all detached/below-sole vertices, and verify boot soles are flat & intact without clipping the ankle trim.
   - Leave the 5 pedestal-free models (`20, 23, 24, 29, 30`) unsliced (only ensure flat bottom contact at `0`).
2. **Z-Fighting & Geometry Hygiene**:
   - Remove exact duplicate/degenerate/zero-area coincident triangles (without collapsing UV seams or distorting textures), ensure consistent outward-facing normals, and keep triangle count in `2,500 – 5,000` tris (current raw GLBs are already `2,942 – 3,168` tris, so no heavy decimation needed).
   - Preserve the embedded `1024×1024` texture and UV map intact.
3. **120% Scale & Canonical Orientation**:
   - Scale body height (excluding `Post`) uniformly to **`6.72` studs** (`120%` of `Lv.11..15` average body height `5.60` studs; resulting Total Y with `0.42` `Post` + `0.008` gap = **`7.148` studs**, right inside `TASK-262`'s `6.66–7.28` target band and safely `> 3.3` studs below `DummyUpgradeSign` bottom `Y = 10.5`).
   - Safety width check: verify `X` half-width `<= 3.35` studs on every dummy (especially wide models `Lv23` Kitsune `ratio 0.95` -> `3.19` half-width, `Lv29` Phoenix `0.88` -> `2.96`, `Lv30` Lion `0.86` -> `2.89`) so characters orbiting at `5.4` studs never clip the dummy.
   - Center XZ bounding box at `(0, 0)`, seat lowest foot vertex at `Y = 0` (Roblox Y-up), orient character front face to **Roblox `-Z`** (same front orientation as `TrainingDummy_Lv1..15` facing toward Lobby Plaza), and apply all object transforms (`Scale = 1, Rotation = 0`).
   - Export normalized meshes with embedded textures to `assets/meshes/Dummy/normalized/TrainingDummy_Lv16.fbx` .. `TrainingDummy_Lv30.fbx` (or `.glb` if Studio importer prefers `.glb`).

### 4.2 Roblox Studio Prefab Contract (`ServerStorage.Prefabs.TrainingDummy_Lv16..30`)
For each `N = 16..30`, assemble `Model` named **`TrainingDummy_Lv<N>`** directly under `ServerStorage.Prefabs`:
1. **`HumanoidRootPart`** (`Part`, `Model.PrimaryPart`):
   - `Size = Vector3.new(2, 2, 1)`, `Transparency = 1`, `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`.
   - Positioned at body XZ center `(0, 0)`, waist height (`Y ≈ bodyMinY + bodyHeight * 0.48`), facing `-Z` (`LookVector = (0, 0, -1)`).
   - Required child `Attachment`s:
     - `VFX_Origin`: at chest bullseye center (`Vector3.new(0, bodyHeight * 0.12, -0.5)` approx).
     - `UI_Overhead`: above head top (`Vector3.new(0, bodyTopY - rootY + 1.0, 0)`).
2. **`Body`** (`MeshPart` — imported normalized mesh):
   - `Anchored = false`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `Massless = true`, `DoubleSided = false`.
   - Connected to `HumanoidRootPart` via a single **`Motor6D` named `"Waist"`** (parented under `HumanoidRootPart`, `Part0 = HumanoidRootPart`, `Part1 = Body`, `C0 = root.CFrame:ToObjectSpace(body.CFrame)`, `C1 = CFrame.identity`).
   - *(This hooks directly into `LobbySignboardController`'s `ensureDummyMotors` / `applyDummyPose` so hits spin ONLY `Body` smoothly while `Post` stays 100% motionless on the floor!)*
3. **`Post`** (`Part` — unified 120% wooden pedestal):
   - `Size = Vector3.new(3.60, 0.42, 2.82)` *(exact `120%` of `TASK-262` `Post B`)*
   - `Material = Enum.Material.Wood`, `Color = Color3.fromRGB(153, 96, 56)` (`#996038`)
   - `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`
   - Centered under `HumanoidRootPart` XZ, with `Post` top face at **`bodyMinY - 0.008` studs** (exact `TASK-262` anti-Z-fighting clearance).
4. **Controller & Attributes**:
   - Direct child `AnimationController` containing `Animator` (matching `TrainingDummy_Lv1..15`).
   - Destroy any extraneous `Humanoid`, `Script`, `LocalScript`, `ModuleScript`, or `Sound` descendants.
   - Set numeric attribute `FrontYawDeg = 0` on the Model after confirming front faces `-Z` (identical to `TrainingDummy_Lv15`).

### 4.3 Z-Fighting & Multi-Angle Visual Verification (`screen_capture`)
1. Run `scripts/studio/fix_dummy_zfighting.luau` audit pass (or equivalent check in `scripts/studio/register_dummies_16_30.luau`) over all 15 new prefabs (`TrainingDummy_Lv16..30`) to verify **0 coplanar overlaps**, `DoubleSided == false`, `Post` gap `0.008` studs, `Waist` `Motor6D` valid, and `VFX_Origin`/`UI_Overhead` present.
2. Temporarily line up **`TrainingDummy_Lv15` (reference)** alongside **`TrainingDummy_Lv16..30`** in `Workspace` and capture `screen_capture` from **3 camera angles** (Front, 3/4 Left elevated, 3/4 Right low) to verify:
   - Visible `120%` scale step from `Lv15` -> `Lv16..30`
   - Clean pedestal removal on the 10 sliced models (no clipped boots, no floating gap, no double pedestal)
   - All 15 face the exact same `-Z` front direction as `TrainingDummy_Lv15`
   - Zero Z-fighting shimmer, clean textures, and clean `Post` contact
3. **Delete ALL temporary preview instances from `Workspace`** and restore editor camera before calling `save_place`.

## 5. Acceptance Criteria
- [x] `scripts/blender/normalize_dummies_16_30.py` and `scripts/studio/register_dummies_16_30.luau` committed cleanly in `1892458` (local).
- [x] All 15 prefabs `ServerStorage.Prefabs.TrainingDummy_Lv16` .. `TrainingDummy_Lv30` exist with `HumanoidRootPart` (`PrimaryPart`), `Body` (`MeshPart`), `Waist` `Motor6D`, unified 120% `Post` (`3.60 × 0.42 × 2.82`, `0.008` gap), `VFX_Origin`, `UI_Overhead`, and `AnimationController(Animator)`.
- [x] Multi-angle `screen_capture` lineup (including `Lv15` reference) confirms 120% scale, identical `-Z` facing, clean boot soles (no double pedestal), and zero Z-fighting.
- [x] All temporary Workspace previews removed and Roblox Studio `save_place` succeeded.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.

## 6. Handoff Prompt (Copy & Paste into Codex)
> Select model: **`Codex (GPT-6.3 Astra)`** *(Blender MCP + Roblox Studio MCP — ensure Studio is open with WildHunter place)*
```text
Read docs/tasks/TASK-263.md and docs/tasks/TASK-262.md (Section 7 baseline table) and execute strictly within TASK-263 Scope & Files and Data Contracts.
Do NOT modify src/, tests/, .xlsx, .csv, default.project.json, docs/HANDOFF.md, or existing TrainingDummy_Lv1..15 prefabs.

1. Run Blender MCP (`scripts/blender/normalize_dummies_16_30.py`) on all 15 source GLBs in `assets/meshes/Dummy/Dummy_Lv16.glb`..`Dummy_Lv30.glb`:
   - Cleanly bisect & remove the baked bottom pedestal ONLY on the 10 pedestal-bearing models (Lv16,17,18,19,21,22,25,26,27,28); keep the 5 pedestal-free models (Lv20,23,24,29,30) unsliced.
   - Clean any duplicate/coincident triangles, preserve 1024x1024 textures/UVs, orient front to Roblox -Z, scale body height to 6.72 studs (120% of Lv11..15 baseline; verify X half-width <= 3.35 studs), seat lowest foot at Y = 0, and export normalized meshes under `assets/meshes/Dummy/normalized/`.
2. Import all 15 meshes into Roblox Studio and assemble `ServerStorage.Prefabs.TrainingDummy_Lv16`..`TrainingDummy_Lv30` via `scripts/studio/register_dummies_16_30.luau` with `HumanoidRootPart` (PrimaryPart + `VFX_Origin` & `UI_Overhead`), `Body` (`DoubleSided = false`, `Anchored = false`), single `Waist` `Motor6D` (so hit-spin rotates ONLY `Body` while `Post` stays stationary), `AnimationController(Animator)`, unified 120% `Post` (`3.60 x 0.42 x 2.82`, Wood `#996038`, `0.008` studs below foot min Y), and `FrontYawDeg = 0`.
3. Audit all 15 prefabs for zero Z-fighting overlaps, capture multi-angle `screen_capture` lineup alongside `TrainingDummy_Lv15` to verify 120% scale, -Z facing, clean boot soles, and textures, then delete all temporary Workspace previews and call `save_place`.
4. Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, update `Status` in `docs/tasks/TASK-263.md` to `DONE`, and report the 15 prefab dimensions, cut heights, Cloud save version, and verify.ps1 totals concisely.
```

## 7. Normalization results and Studio handoff

Blender 5.3.1 ran in background mode because the Blender MCP bridge was unavailable. Rebuild from the repository root with `D:/Blender/blender.exe --background --factory-startup --python-exit-code 1 --python scripts/blender/normalize_dummies_16_30.py`. Source files are read-only. All 15 GLBs have one identity-transform mesh, centered XZ, lowest Y 0, body Y 6.72, front −Z, and byte-identical embedded 1024×1024 JPEGs. Geometry checks found no duplicate or zero-area triangles. All ten cut models have closed, downward-facing soles. Existing open trim away from the soles was retained.

Cuts are measured from the source bottom in original GLB units (raw height 1.0). Lv16 clears unfinished sole edges. Lv22 was cut in the gap just below its closed boots at Y 0.0489237. The five unsliced models retain their full source geometry. Width X is identical for mesh and planned prefab. Nominal overall Y is 7.148 with a 3.60 × 0.42 × 2.82 Post and 0.008 clearance. Widths and depths below are in studs.

| Lv | Cut Y | X | Body Z | Prefab Z | Triangles |
|---:|---:|---:|---:|---:|---:|
| 16 | 0.0493237 | 5.076703 | 2.351607 | 2.820000 | 3088 |
| 17 | 0.0493237 | 5.602357 | 3.098588 | 3.098588 | 3108 |
| 18 | 0.0493237 | 5.104369 | 2.157945 | 2.820000 | 2880 |
| 19 | 0.0454098 | 5.331414 | 2.727700 | 2.820000 | 2996 |
| 20 | unsliced | 4.352877 | 2.064658 | 2.820000 | 2976 |
| 21 | 0.0454098 | 5.055889 | 2.521056 | 2.820000 | 3041 |
| 22 | 0.0473667 | 5.046914 | 2.240000 | 2.820000 | 2932 |
| 23 | unsliced | 6.378083 | 3.169316 | 3.169316 | 3014 |
| 24 | unsliced | 4.642192 | 2.774795 | 2.820000 | 3092 |
| 25 | 0.0473667 | 4.652138 | 2.222534 | 2.820000 | 3130 |
| 26 | 0.0473667 | 5.259538 | 2.015466 | 2.820000 | 2985 |
| 27 | 0.0493237 | 5.906682 | 2.005782 | 2.820000 | 2993 |
| 28 | 0.0473667 | 4.734965 | 1.766984 | 2.820000 | 3064 |
| 29 | unsliced | 5.878357 | 2.143562 | 2.820000 | 3168 |
| 30 | unsliced | 5.773151 | 2.695891 | 2.820000 | 3141 |

## 8. Studio completion

Saved WildHunter place `94325734099221` to Roblox Cloud **version 186**. All 15 Model uploads for owner `3278423173` were approved. Each supplied one mesh and one texture. The registered prefabs live directly under `ServerStorage.Prefabs`. The uploaded packages contain the source models. The assembled rigs and orientation correction live in the place and the registration script.

- Corrected the imported meshes' reversed front with a 180° Body yaw in the Waist rest pose (`488577a`). Root look direction stays −Z and `FrontYawDeg` stays 0.
- Each imported mesh retained its source triangle count with no duplicate or zero-area triangles. Only Body and Post are visible, separated by 0.008 studs. All bodies are single-sided. All 15 rigs passed the attachment, controller, joint and part audits. Studio bounding boxes round by up to 0.000164 studs in height.
- Captured five groups alongside Lv15 from front, elevated left and low right. All 15 showed the intended size step, matching fronts, intact textures, single bases and no visible striped seams. A 60° Waist turn on each preview clone rotated Body alone. Continuous gameplay was not tested.
- Deleted all preview and import folders and restored the editor camera before the final audit and save. Full `verify.ps1` passed 1,244/1,244 tests across 125 files, exit 0.

| Lv | Studio bounding box XYZ (studs) | Model ID | Mesh ID | Texture ID |
|---:|---|---:|---:|---:|
| 16 | 5.076703 × 7.147836 × 2.820000 | 125912585661284 | 95609299966595 | 122103728844801 |
| 17 | 5.602357 × 7.148000 × 3.098588 | 117926988205222 | 98347710449724 | 137075479323909 |
| 18 | 5.104369 × 7.148000 × 2.820000 | 129462957165061 | 118012146292590 | 82355413294233 |
| 19 | 5.331415 × 7.147836 × 2.820000 | 76155427540642 | 120285589104325 | 130766673511381 |
| 20 | 4.352877 × 7.147836 × 2.820000 | 80961507522168 | 85606421360970 | 101283583238229 |
| 21 | 5.055889 × 7.147836 × 2.820000 | 99827299809545 | 95766611963053 | 79226499466980 |
| 22 | 5.046914 × 7.148000 × 2.820000 | 121518788198623 | 73297223639659 | 78519989111150 |
| 23 | 6.377928 × 7.148000 × 3.169317 | 97809477466441 | 107877218387989 | 115938492714115 |
| 24 | 4.642192 × 7.148000 × 2.820000 | 85171612551759 | 107670321862690 | 81342394836360 |
| 25 | 4.652138 × 7.147836 × 2.820000 | 106843658937575 | 123851528169001 | 140227911116766 |
| 26 | 5.259409 × 7.148000 × 2.820000 | 91608826452150 | 75163974017303 | 127881371591848 |
| 27 | 5.906682 × 7.147836 × 2.820000 | 80473060177328 | 86835942540247 | 115632228691452 |
| 28 | 4.734965 × 7.148000 × 2.820000 | 91207179464090 | 79908528823133 | 113251154158731 |
| 29 | 5.878357 × 7.148000 × 2.820000 | 88640856961319 | 79352718439267 | 77424779122479 |
| 30 | 5.773151 × 7.148000 × 2.820000 | 114758348780348 | 111684562853331 | 100952328898856 |
