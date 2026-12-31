# TASK-262: Audit & Fix Existing Training Dummy (`Dummy_Lv1..15`) Overlap Z-Fighting in Roblox Studio

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(Roblox Studio MCP 3D prefab visual inspection, overlap Z-fighting repair, and multi-angle `screen_capture` verification per `AGENTS.md`)*
- **Fallback Escalation**: Coordinate with Antigravity (`Gemini Neon`) if any prefab hierarchy change conflicts with `LobbyWhiteboxAdapter.luau`.
- **Status**: DONE
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Eliminate camera-rotation Z-fighting / surface shimmering (reference: `SampleMovie/목각인형지글거림.mp4`) across all existing authored Training Dummy prefabs (`Dummy_Lv1..15` / `TrainingDummy_Lv1..15`) in `ServerStorage.Prefabs`, and record baseline `Dummy_Lv1..15` height & `Post` dimensions for `TASK-263` (`Dummy_Lv16..30` 120% sizing).

## 2. Scope & Files
### Create / Modify
- `scripts/studio/fix_dummy_zfighting.luau` *(reusable Roblox Studio MCP / Command Bar audit & repair script)*
- Roblox Studio Cloud Place (`ServerStorage.Prefabs`: existing `Dummy_Lv1..15` / `TrainingDummy_Lv1..15` prefabs + `PlayerPlotTemplate`'s `TrainingDummy` / `DummyAutoRing` only if coplanar overlap exists inside the template)

### Out of Scope (Do NOT touch)
- Do NOT edit any Luau gameplay/UI files under `src/`, `tests/`, `.xlsx`, `.csv`, or `default.project.json`.
- Do NOT import `Dummy_Lv16..30` yet (handled in `TASK-263` once all 15 Tripo3D `.glb` files are placed in `assets/meshes/Dummy/`).
- Do NOT touch `docs/HANDOFF.md`.

## 3. Reference
- Z-fighting bug recording: `SampleMovie/목각인형지글거림.mp4` (shows shimmering on high-tier dummy parts when orbiting camera).
- Runtime dummy mounting contract: `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau` (`prepareDummyVisual`, `seatDummyVisual`, `setPlotDummyTier`).
- Runtime hit-spin contract: `src/StarterPlayer/StarterPlayerScripts/Client/LobbySignboardController.client.luau` (`ensureDummyMotors`, `applyDummyPose` — uses `Motor6D` joints `Root`, `Waist`, `Neck`, `LeftShoulder`, `RightShoulder` when present, or `PivotTo` fallback).

## 4. Specification & Audit Checklist

### 4.1 Studio Prefab Audit (`ServerStorage.Prefabs`)
Run an automated `execute_luau` audit (`scripts/studio/fix_dummy_zfighting.luau`) over every existing `Dummy_Lv*` / `TrainingDummy_Lv*` prefab in `ServerStorage.Prefabs` and log:
1. Exact prefab names found (confirm whether named `Dummy_Lv1..15` or `TrainingDummy_Lv1..15`).
2. **Coplanar / Overlapping BaseParts & MeshParts**:
   - Check pairs of visible (`Transparency < 1`) `BasePart` / `MeshPart` descendants whose oriented bounding faces sit within `<= 0.012` studs on the same plane while overlapping in the other two axes (e.g., `Post` top face vs foot bottom faces, armor/belt/target plates flush with torso surface, duplicate hidden-inside parts, overlapping decorative strips/rings).
   - Check `Decal` / `Texture` instances sharing the exact same face of a part without `ZIndex` separation or overlapping a coplanar neighbor part.
   - Check `DoubleSided = true` on closed solid `MeshPart`s where backfaces shimmer at grazing camera angles.
3. **Baseline Measurement Table (CRITICAL for `TASK-263`)**:
   - Measure and report each prefab's:
     - Total bounding-box height (studs) & width (X/Z studs)
     - Body-only height excluding `Post` (studs)
     - `Post` part `Size` (X, Y, Z), `Material`, and `Color`
   - Compute the canonical **120% target specs** for `Dummy_Lv16..30` (`targetTotalHeight = baselineHeight * 1.2`, `targetPostSize = baselinePostSize * 1.2`) and record them in this ticket's completion summary.

### 4.2 Z-Fighting Repair Rules
For every overlapping/shimmering pair discovered across `Dummy_Lv1..15`:
1. **`Post` vs Feet Overlap**: Ensure `Post` top Y sits cleanly `0.005–0.01` studs below (or flush without intersecting) the lowest foot geometry, and `Post` has `Anchored = true`, `CanCollide = false`, `CanQuery = false`. Never allow feet MeshParts to sink deeply inside `Post` creating coplanar bottom faces.
2. **Coplanar Armor / Trim / Target / Emblem Parts**: Offset outer decorative parts outward along their face normal by **`0.015–0.025` studs** (or slightly inset/scale by `1.015–1.02` on the offending axis) so depth-buffer precision holds cleanly at `15–120` studs camera distance.
3. **Duplicate / Redundant Parts**: Remove exact duplicate coplanar parts if any exist.
4. **Preserve Rigging & Visual Identity**:
   - Do NOT break existing `Motor6D` (`Root`, `Waist`, `Neck`, `LeftShoulder`, `RightShoulder`) `Part0`/`Part1` bindings or `PrimaryPart = HumanoidRootPart`.
   - Do NOT strip valid `SurfaceAppearance`, `AnimationController`/`Animator`, or required `Attachment`s (`VFX_Origin`, `UI_Overhead`).
5. **Template Check (`PlayerPlotTemplate`)**: Inspect `ServerStorage.Prefabs.PlayerPlotTemplate` for any coplanar overlap between `PlotGround`, `DummyDirtPad`, `DummyAutoRing`, and whitebox `TrainingDummy` parts; fix if coplanar inside the template (matching `TASK-261`'s vertical layering: `PlotGround <= 0.00` < `DummyDirtPad = 0.015` < `DummyAutoRing = 0.035..0.075` < `Dummy Post >= 0.085`).

### 4.3 Multi-Angle Visual Verification (`screen_capture`)
1. Temporarily spawn repaired problem dummies (definitely `Dummy_Lv15` from the bug video + every other tier that required fixes) onto a test pad in `Workspace`.
2. Capture `screen_capture` from **3 camera angles** (Front, 3/4 Left elevated, 3/4 Right low) to confirm zero dark/striped Z-fighting artifacts or flickering seams.
3. **Delete ALL temporary preview instances from `Workspace`** before calling `save_place`.

## 5. Acceptance Criteria
- [x] `scripts/studio/fix_dummy_zfighting.luau` saved and executed cleanly via Roblox Studio MCP.
- [x] Zero coplanar Z-fighting overlaps remain across `Dummy_Lv1..15` (verified by both geometric audit and multi-angle `screen_capture` on `Dummy_Lv15` + fixed tiers).
- [x] All temporary preview models removed from `Workspace` and `save_place` succeeded.
- [x] Baseline `Dummy_Lv1..15` height & `Post` size table + calculated 120% targets for `TASK-263` recorded concisely in completion report.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (confirming `scripts/studio/` addition passes StyLua/Selene/Lune if checked, or unaffected).

## 6. Handoff Prompt (Copy & Paste into Codex)
> Select model: **`Codex (GPT-6.3 Astra)`** *(Roblox Studio MCP — ensure Studio is open with WildHunter place)*
```text
Read docs/tasks/TASK-262.md and execute strictly within its Scope & Files and Audit Checklist.
Do NOT modify any files under src/, tests/, .xlsx, .csv, default.project.json, or docs/HANDOFF.md.

1. Connect to the active Roblox Studio session via Studio MCP (`list_roblox_studios`).
2. Author `scripts/studio/fix_dummy_zfighting.luau` and run it via `execute_luau` to audit all existing `Dummy_Lv1..15` / `TrainingDummy_Lv1..15` prefabs in `ServerStorage.Prefabs` (plus `PlayerPlotTemplate`'s dummy floor/ring area) for coplanar/overlapping Z-fighting parts (reference: `SampleMovie/목각인형지글거림.mp4`), duplicate faces, `DoubleSided` shimmer, and `Post`-vs-feet overlap.
3. Apply clean non-destructive Z-fighting fixes (offset coplanar trim/plates by 0.015–0.025 studs, clean `Post` vs feet contact, preserve all `Motor6D` joints and `PrimaryPart`), verify visually on `Dummy_Lv15` and any repaired tiers across 3 camera angles using `screen_capture`, remove all temporary Workspace previews, and call `save_place`.
4. Record the exact baseline height & `Post` size of `Dummy_Lv1..15` and the resulting 120% target dimensions for `TASK-263` (`Dummy_Lv16..30`), update `Status` in `docs/tasks/TASK-262.md` to `DONE`, and report concisely.
```

## 7. Studio audit and TASK-263 dimensions

Saved to Roblox Cloud version 185 after removing the 16 previews and 16 pads and restoring the editor camera. Full verification exited 0 with 1,244/1,244 tests passing in 125 files.

Studio screen captures covered every tier and the template dummy from the front, elevated left and low right. No striped seams were visible at those angles. Raw unanchored copies of Lv1 and Lv5 shifted above their posts in Workspace. Rechecked the authored poses with anchored preview parts and the correct front yaw. Live hit-spin and continuous orbit playback remain untested.

All 15 models are direct children named `ServerStorage.Prefabs.TrainingDummy_Lv1` through `TrainingDummy_Lv15`. No `Dummy_Lv*` aliases were present. Run the script in Edit mode with `AUDIT` (default), `MESH` (read-only triangle scan), `TEST` (detached copies) or `APPLY`.

- Of 49 same-facing planar overlaps across the tiers, 48 were shoulder spike faces on Lv12–15 and one was the Lv15 crown against the mask. Staggered adjacent spikes by 0.020 studs and moved the crown forward 0.020. Recheck found zero same-facing flat pairs within 0.012 studs. The report separates curved/mesh bounding planes and opposed contacts. No duplicate parts, stacked decal/texture conflicts or double-sided meshes were detected.
- Set all Post tops 0.008 below the lowest foot with anchoring on, collision and queries off. Primary parts and joint endpoints checked unchanged. Template ring spans 0.035–0.075, Post starts at 0.090, and foot width increased by 0.020 per side to clear the shins. The template pad stays at 0.000 under the file scope. TASK-261 supplies the runtime 0.015 pad.
- Mesh caveat — 149 unique mesh assets inspected. Coincident triangle counts by tier were Lv1 (2), Lv2 (310), Lv5 (190), Lv8 (44). Most have reversed winding. Same-facing samples were tiny (largest measured area 0.0002981 studs²). Preserved the published rig meshes. Removing internal faces would require asset replacement.

### Pre-repair measurements in studs

Use the original model bounding box and a second box without Post for body Y. Targets pair each source level with level + 15 and multiply original Y and Post XYZ by 1.2. The repair gap is excluded from the baseline. Lv15 → Lv30 gives the high-tier reference. No new tiers were created.

| Post | Wood color | Original XYZ | Target XYZ |
|---|---|---|---|
| A | #A8804E | 2.20 × 0.35 × 2.20 | 2.64 × 0.42 × 2.64 |
| B | #996038 | 3.00 × 0.35 × 2.35 | 3.60 × 0.42 × 2.82 |

| Lv | X | Total Y | Z | Body Y | Post | Target total Y |
|---|---:|---:|---:|---:|---|---:|
| 1 → 16 | 5.151247978210449 | 5.549999713897705 | 2.200000047683716 | 5.199999809265137 | A | 6.659999656677246 |
| 2 → 17 | 5.991896629333496 | 5.588264465332031 | 2.200000047683716 | 5.238265037536621 | A | 6.7059173583984375 |
| 3 → 18 | 2.6945157051086426 | 5.595706462860107 | 2.200000047683716 | 5.245706558227539 | A | 6.714847755432129 |
| 4 → 19 | 2.4128246307373047 | 5.550000190734863 | 2.728909492492676 | 5.199999809265137 | A | 6.660000228881835 |
| 5 → 20 | 3.5508790016174316 | 5.426088333129883 | 2.200000047683716 | 5.0760884284973145 | A | 6.5113059997558596 |
| 6 → 21 | 2.2790608406066895 | 5.549999237060547 | 2.200000047683716 | 5.199999809265137 | A | 6.659999084472656 |
| 7 → 22 | 2.5002894401550293 | 5.549999237060547 | 2.41243314743042 | 5.1999993324279785 | A | 6.659999084472656 |
| 8 → 23 | 4.422277450561523 | 5.550000190734863 | 2.200000047683716 | 5.200000286102295 | A | 6.660000228881835 |
| 9 → 24 | 2.201624870300293 | 5.549999713897705 | 2.200000047683716 | 5.199999809265137 | A | 6.659999656677246 |
| 10 → 25 | 3.408853530883789 | 5.549999713897705 | 2.2987356185913086 | 5.199999809265137 | A | 6.659999656677246 |
| 11 → 26 | 4.093389511108398 | 5.967243194580078 | 2.674999952316284 | 5.617242813110352 | B | 7.160691833496093 |
| 12 → 27 | 4.167881011962891 | 6.033927917480469 | 2.674999952316284 | 5.683928489685059 | B | 7.240713500976562 |
| 13 → 28 | 4.167881011962891 | 6.033927917480469 | 2.674999952316284 | 5.683928489685059 | B | 7.240713500976562 |
| 14 → 29 | 4.167881011962891 | 5.803844928741455 | 2.674999952316284 | 5.453845024108887 | B | 6.964613914489746 |
| 15 → 30 | 4.167881011962891 | 6.069927215576172 | 2.674999952316284 | 5.7199273109436035 | B | 7.283912658691406 |
