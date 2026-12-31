# TASK-276: G02 Ego Mirror 3D Prop Prefab, Shatter Shard & B13/B15 Studio Clearance Verification

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(Blender MCP / Roblox Studio MCP 3D prop authoring, stylized mirror surface craft, and skinned boss clearance/animation verification)*
- **Fallback Escalation**: Report blockers (e.g., Blender MCP unavailable, frozen `Boss_Gym_Intro_Flex` retargeting, or wall/camera occlusion) to Antigravity (`Gemini Neon`).
- **Status**: DONE
- **Pillar**: BossAction / Art

## 1. Goal (1-2 sentences)
Author the stylized full-length gym mirror prop (`ServerStorage.Prefabs.GymProps.EgoMirror`) and non-colliding shatter shard visual (`ServerStorage.Prefabs.GymProps.EgoMirrorShard`) for **G02: Ego Mirror**, and verify `Boss_Gym_Intro_Flex` playback, top-down camera readability, wall clearance, and Tail exposure on both `Stage13/Boss` (B13 Polar Bear) and `Stage15/Boss` (B15 Cute Pomeranian) in Roblox Studio.

## 2. Scope & Files
### Create / Modify (Roblox Studio Cloud Place + Delivery Record)
- **Roblox Studio Cloud Place** (`ServerStorage.Prefabs.GymProps/` — already mirrored to `ReplicatedStorage.Prefabs.GymProps/` by `PrefabRegistry.init()`; NEVER map into `default.project.json`):
  1. `ServerStorage.Prefabs.GymProps.EgoMirror` (standing full-length gym mirror prefab)
  2. `ServerStorage.Prefabs.GymProps.EgoMirrorShard` (stylized non-colliding shatter shard prefab for client shatter VFX)
- **Ticket Delivery Record**:
  - Fill out `## Delivery Record` in `docs/tasks/TASK-276.md` with saved place version, `EgoMirror` dimensions, measured `Boss_Gym_Intro_Flex` duration & pose-change beat timestamps on `Stage13/Boss` & `Stage15/Boss`, and recommended `standOffsetStuds` / `mirrorScale` values for `TASK-277` (Cursor `Grok 4.7 High`).

### Out of Scope (Do NOT touch)
- Any Luau code under `src/` or tests under `tests/` (`TASK-277`, `TASK-278`, `TASK-279`)
- Any Excel sheets (`*.xlsx`) or localization CSV (`src/localization/WildHunter.csv`)
- `default.project.json` or `PrefabRegistry.luau`
- `G03` (Overhead Squat barbell) or `G01` (Protein Shaker) props (handled in subsequent tickets)
- Any manual Blender editing by the user (use Blender MCP if connected, otherwise build high-craft multi-part geometry directly via Roblox Studio MCP)

## 3. Reference
- Design & Art Direction: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 3 `G02 · Ego Mirror`, Section 5 `애니메이션과 모델 제작`)
- Rig & Animation Contract: `docs/ASSET_SPEC.md` (Skinned `MeshPart` + `HumanoidRigDescription` + `AnimationRigData` `HasARD = true`)
- Mirroring Contract: `src/ServerScriptService/Server/Core/PrefabRegistry.luau` (automatically mirrors `ServerStorage.Prefabs.GymProps` -> `ReplicatedStorage.Prefabs.GymProps`)
- Target Boss Baseline (`DungeonDataSheet.txt` / `Boss.model.json`):
  - `Stage13/Boss` (monsterId `113`, Polar Bear): `BossScale = 1.3`, Arena `Circle`, `Diameter = 150` (`R = 75`)
  - `Stage15/Boss` (monsterId `115`, Cute Pomeranian): `BossScale = 0.85`, Arena `Octagon`, `Diameter = 150` (`R = 75`)
  - Existing flex clip: `Boss_Gym_Intro_Flex` = `rbxassetid://114998436495204`

## 4. Specification & 3D Asset Contracts

### A. Prefab 1 — `ServerStorage.Prefabs.GymProps.EgoMirror`
- **Hierarchy & PrimaryPart Contract**:
  - `Model.Name = "EgoMirror"`
  - `Model.PrimaryPart = Hitbox` (invisible `Part`, `Transparency = 1`, `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = true`, `CastShadow = false`).
  - **Bottom-Center Pivot & Front Facing (CRITICAL)**:
    - Set `Model.WorldPivot` / `Hitbox.PivotOffset` so the model's pivot sits at the **bottom-center floor contact `(0, 0, 0)`** with the reflective mirror glass facing local **`-Z`**.
    - That way, server placement `CFrame.lookAt(Vector3.new(x, floorY, z), Vector3.new(arenaCenterX, floorY, arenaCenterZ))` stands the mirror flush on `floorY` facing inward toward the arena center and the boss.
  - **Target Base Dimensions** (adjust slightly if needed during B13/B15 fit check and record final extents):
    - Width (`X`): `~8.0` studs
    - Height (`Y`): `~14.5` studs (tall enough for `Stage13/Boss` @ `1.3` scale while framing `Stage15/Boss` @ `0.85` cleanly)
    - Depth (`Z`): `~2.2` studs (including weighted floor stand feet)
- **Visual Craft (Stylized — NO Real-Time Reflection / NO `ViewportFrame`)**:
  - Tag every visible `BasePart` with string attribute `MirrorRole`:
    - `"Glass"`: Bright stylized sky-blue / aqua reflective mirror pane (smooth high-contrast surface, slight cool tint so it pops cleanly against B13 snow/ice and B15 royal ice arenas).
    - `"Sheen"`: 2–3 crisp diagonal glossy white/ice-cyan highlight strips placed `0.03` studs proud of the glass front (`-Z`) with zero Z-fighting.
    - `"Frame"`: Chunky gym-themed full-length outer frame (warm brushed gold / dark metallic trim with chamfered silhouette so it contrasts cleanly against both icy floors and boss silhouettes).
    - `"Base"`: Sturdy weighted floor stand / feet with rear tilt brace (visual depth, non-colliding).
    - `"Accent"`: Subtle top crest motif (compact stylized dumbbell or sparkle crown emblem reinforcing the `Gymnimals` worldview).
  - **Collision / Physics Flags on ALL Visible Parts**:
    - `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false` (only `Hitbox` has `CanQuery = true`, `CanCollide = false`, so melee attacks register cleanly via `BossGimmickTarget` without ever snagging player movement).
- **Required Attachments (parented to `Hitbox`)**:
  - `VFX_Origin`: centered on the front mirror glass face (e.g., local `(0, 7.2, -0.9)`) for sparkle/heart bursts and shatter VFX.
  - `UI_Overhead`: centered above the top crest (e.g., local `(0, 16.0, 0)`) for the stud-scaled HP `BillboardGui`.

### B. Prefab 2 — `ServerStorage.Prefabs.GymProps.EgoMirrorShard`
- `Model.Name = "EgoMirrorShard"`, `PrimaryPart` = main beveled sky-blue crystal/glass shard `BasePart` (`~1.4 × 1.8 × 0.15` studs, `MirrorRole = "Shard"`, optional 1–2 subtle sheen accent parts welded/positioned cleanly).
- Every part MUST have: `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false` (client VFX clones & animates shards without ever blocking player movement).

### C. Studio Verification on `Stage13/Boss` & `Stage15/Boss` (CRITICAL)
1. **Skinned-Rig Animation Verification (`Boss_Gym_Intro_Flex`)**:
   - Test `Boss_Gym_Intro_Flex` (`rbxassetid://114998436495204`) directly on cloned `Stage13/Boss` (`HumanoidRigDescription`) and `Stage15/Boss` (`HumanoidRigDescription`) — NEVER only on an R15 dummy.
   - Verify bones animate cleanly (not frozen; confirm `HasARD = true` native retargeting without depending on Studio-only `LocalMonsterKFS`).
   - Measure and record exact clip `lengthSec`, whether any `KeyframeMarker`s exist, and the recommended timestamps (`poseBeatSec`) for flex pose changes so `TASK-277`/`TASK-279` can fire sparkles & hearts one beat (`~0.18–0.25s`) after each pose snap.
2. **Approach Angle, Wall Clearance & Camera Readability Trial**:
   - Simulate a `R = 75` perimeter placement (`mirrorDist = 54` studs = `0.72 * R`, mirror facing inward toward `(0, 0, 0)`).
   - Stand `Stage13/Boss` (`scale = 1.3`) and `Stage15/Boss` (`scale = 0.85`) facing the mirror at candidate `standOffsetStuds` along the mirror's `-Z` LookVector.
   - Inspect from a top-down third-person combat camera (`~35–45°` pitch, looking from arena center and oblique angles):
     - Confirm the mirror is NOT hidden behind the boss or wedged flush against the wall.
     - Confirm the boss's `Tail` points cleanly toward arena center with ample room for melee players to choose between hitting the mirror or flanking behind the boss to break the tail.
     - Confirm zero deep boss-into-mirror clipping during `Boss_Gym_Intro_Flex`.
   - Record final recommended `standOffsetStuds` (per boss + general `bossScale` formula) and `mirrorScale` in `## Delivery Record`.
3. **Cleanup & Save**:
   - Delete ALL temporary preview clones/markers from `Workspace`, restore camera, and call `save_place`.

## 5. Acceptance Criteria
- [x] `ServerStorage.Prefabs.GymProps.EgoMirror` exists with bottom-center pivot facing `-Z`, invisible `Hitbox` `PrimaryPart` (`CanQuery = true`, `CanCollide = false`), stylized sky-blue glass + diagonal sheen (no `ViewportFrame`), `MirrorRole` attributes on all visible parts, `VFX_Origin` & `UI_Overhead` attachments, and zero colliding visual parts.
- [x] `ServerStorage.Prefabs.GymProps.EgoMirrorShard` exists with all parts non-colliding (`CanCollide/CanTouch/CanQuery/CastShadow = false`).
- [x] `Boss_Gym_Intro_Flex` verified animating on actual skinned `Stage13/Boss` and `Stage15/Boss` rigs (not frozen), with exact `lengthSec` and `poseBeatSec` recorded.
- [x] Top-down camera, wall clearance, and Tail exposure verified on both `Stage13/Boss` (`1.3x`) and `Stage15/Boss` (`0.85x`), with recommended `standOffsetStuds` and `mirrorScale` recorded.
- [x] All temporary Workspace objects removed and Roblox Studio Cloud Place saved (`save_place`).
- [x] `## Delivery Record` below is filled out completely and `Status` updated to `DONE`.

## Delivery Record
**Cloud save** — WildHunter place `94325734099221`, version **198** confirmed by `save_place`. Replaced the version 197 pair using Blender MCP on port 19876. Transferred Blender face planes to native Studio CSG, grouped compatible solids by role and color, and retained the original Hitbox, attachments and kickstands. No separate asset uploads. Rechecked both scaled bosses at both camera angles with the published flex sequence, removed the Workspace previews and restored camera CFrame, focus and FOV.

**Prefab checks** — Both models are under `ServerStorage.Prefabs.GymProps`. Dimensions are X × Y × Z in studs.

- `EgoMirror` measures **8 × 14.5 × 2.2** with 26 BaseParts (dimensions rounded to 0.001). The invisible query-only Hitbox has `PivotOffset = CFrame.new(0,-7.25,0)`. The model pivot is at floor origin with glass facing −Z. The 25 visible parts comprise 5 Glass, 3 Sheen, 5 Frame, 6 Base and 6 Accent. Sheen centers sit 0.03 forward of the main pane. Hitbox attachment positions relative to the model pivot are `VFX_Origin = (0,7.2,-0.7)` and `UI_Overhead = (0,16,0)`.
- `EgoMirrorShard` measures **1.4 × 1.8 × 0.201** with 3 BaseParts. The beveled Crystal PrimaryPart spans 1.4 × 1.8 × 0.15 in pivot axes and carries role Shard. Two front facets carry role Sheen.
- Verified both models have anchored parts with collision, touch and shadows disabled. Only Hitbox is queryable. Every visual has a MirrorRole and neither model contains a ViewportFrame.

**Published flex** — `Boss_Gym_Intro_Flex` (`rbxassetid://114998436495204`) has `HasARD = true`, 60 keyframes at 30 Hz, **zero KeyframeMarkers** and `lengthSec = 1.9666666984558105` (59/30 s nominal) on both rigs. Edit mode initially returned a zero-length direct track. For frame inspection, Studio Animator stepped the unmodified published sequence with its AnimationRigData. A separate Studio Play server test loaded the ID directly on each cloned skinned HumanoidRigDescription rig without AnimationDriver or LocalMonsterKFS. LeftArm Transform.XVector.X moved from 0.571 to 0.989 on B13 and 0.585 to 0.997 on B15.

Use `poseBeatSec = {0.0, 1.2}` per cycle. Frame 0 enters the initial flex, frames 24–36 (0.80–1.20 s) exchange raised hands and frame 36 settles into the second flex. The first pose returns at the loop seam. These are measured pose cues, not embedded events. Recommend `vfxDelaySec = 0.20` for sparkle/heart bursts at 0.20 and 1.40 s at 1× playback.

**TASK-277 placement** — Use `mirrorDist = 0.72 * R = 54` at R = 75. Face the mirror inward and place the boss ground center at mirror pivot + mirror LookVector × standOffsetStuds, facing the pane. Multiply the original boss model scale by bossScale. Suggested interpolation for these two rigs is `standOffsetStuds = math.round(11 * bossScale + 3)` and `mirrorScale = math.max(1.4, math.round(15 * bossScale) / 10)`.

| Rig | bossScale | standOffsetStuds | mirrorScale | Mirror height | Boss radius from center | Wall clearance | Min. bone-to-hitbox depth gap |
|---|---:|---:|---:|---:|---:|---:|---:|
| B13 Polar Bear | 1.30 | 17 | 2.0 | 29 | 37 | >18 studs | 5.94 studs |
| B15 Cute Pomeranian | 0.85 | 12 | 1.4 | 20.3 | 42 | >13 studs | 5.47 studs |

Studio captures at 40° pitch, 48° FOV, centerline and 40–42° oblique yaw used simulated ice floors, a 64-sided circular wall and a regular octagon with a flat facing the mirror. The upper pane, diagonal highlights and dumbbell crest stayed visible over both bosses. Both arena tails faced the open center with clear flank routes. No deep clipping was visible. Wall margins include the scaled feet. Depth gaps use the furthest forward bone over all 60 frames (8.857 / 4.989 studs) and the near Hitbox face, not a skinned mesh surface measurement.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`GPT-6.3 Astra`** (Codex with Roblox Studio MCP / Blender MCP)
```text
Read docs/tasks/TASK-276.md and execute strictly within its Scope & Files and 3D Asset Contracts.
Use Roblox Studio MCP (`list_roblox_studios`, `execute_luau`, `screen_capture`, `save_place`; use Blender MCP first if connected, otherwise build high-craft multi-part geometry directly in Studio — zero manual Blender editing) to:
1. Build `ServerStorage.Prefabs.GymProps.EgoMirror` (bottom-center pivot, glass front facing `-Z`, invisible `Hitbox` PrimaryPart with `CanQuery = true` and `CanCollide = false`, stylized sky-blue glass + diagonal sheen with NO ViewportFrame, `MirrorRole` attributes on every visible part, `VFX_Origin` & `UI_Overhead` attachments, all visual parts `CanCollide/CanTouch/CanQuery/CastShadow = false`) and `ServerStorage.Prefabs.GymProps.EgoMirrorShard`.
2. Verify `Boss_Gym_Intro_Flex` (`rbxassetid://114998436495204`) plays cleanly on actual skinned `Stage13/Boss` and `Stage15/Boss` rigs (confirming native `HumanoidRigDescription` bone motion, exact `lengthSec`, and flex pose-change beat timestamps).
3. Test-place `EgoMirror` at `R = 75` perimeter inset (`54` studs from center, facing inward) with `Stage13/Boss` (`1.3x`) and `Stage15/Boss` (`0.85x`) facing it; verify top-down camera readability, wall clearance, and Tail exposure, then clean up all temporary Workspace clones and restore camera.
4. Call `save_place`, fill in `## Delivery Record` in `docs/tasks/TASK-276.md` with all measured constants for TASK-277, and update `Status` to `DONE`.
Do NOT edit any files under `src/`, `tests/`, `default.project.json`, or `.xlsx`/`.csv` files (handled by TASK-277..279). Do NOT update `docs/HANDOFF.md` unless recording an unresolved Studio watchlist item.
```
