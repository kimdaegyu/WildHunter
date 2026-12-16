# TASK-090: Rigid Overhead Cage-Carry Pose, Upright Boss Pen Roaming & Body-Aware Bounds

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Replace the wobbly Capture Cage carry animation and `Head`-weld with a rigid upright two-arm overhead carry pose (`UpperTorso` weld + locked upper body while legs walk cleanly), fix Boss companions lying flat/clipping in 1F Pens by normalizing Skinned-Mesh `-90° X` pivots and ground foot offsets at full `1.0x` scale, add upright Boss Walk/Idle animations, and clamp every companion's roaming bounds using its actual bounding radius plus wall clearance.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/PenWorldRules.luau`
- `src/ReplicatedStorage/Shared/Rules/AnimationContractRules.luau`
- `src/ReplicatedStorage/Animations/PlayerCommon.model.json`
- `src/ReplicatedStorage/Animations/Boss.model.json`
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/MobR15AnimFallback.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau`
- `tests/unit/PenWorldRules.spec.luau`
- `tests/unit/AnimationContractRules.spec.luau`

### Out of Scope (Do NOT touch)
- Unoccupied plot hiding, cage timer UI, or boss drop rates (handled in `TASK-089`).
- 10-tier Pen fences (`PenFence_Lv1..10`) and 20-stud gate geometry (handled in `TASK-091`).
- Dungeon boss combat AI, hitboxes, or `DungeonRuntimeAdapter.luau` (only reuse its pivot/foot-offset convention inside `PenWorldController.client.luau`).

## 3. Reference (Optional — KDS Reuse)
- Mirror the exact Skinned-Mesh Boss root & foot-offset normalization already proven in `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` (`adoptPrefab`, lines 1163–1186: `root.PivotOffset = CFrame.identity`, `model.PrimaryPart = root`, `footOffset = math.max(0.5, root.Position.Y - bodyMinY)`).

## 4. Specification & Data Contracts

### 4.1 Body-Aware Per-Agent Roam Bounds (`PenWorldRules.luau`)
Add pure helper functions (zero Roblox globals):
```luau
function PenWorldRules.computeAgentRoamBounds(
	boundsMin: Vec2,
	boundsMax: Vec2,
	bodyRadius: number?,
	wallClearance: number?
): RoamBounds
```
1. Compute `radius = math.max(0, finiteOr(bodyRadius, 1.5))` and `clearance = math.max(0, finiteOr(wallClearance, 2.0))`.
2. Total inset margin = `radius + clearance` (minimum `3.5` when both `bodyRadius` and `wallClearance` are omitted, preserving default behavior).
3. Shrink both X and Z axes via `shrinkAxis(boundsMin, boundsMax, totalMargin)`. If `lo > hi` (oversized body vs narrow pen), gracefully collapse to the axis midpoint so `minX <= maxX` and `minZ <= maxZ` always hold.
4. Add optional `PenWorldRules.bossWanderConfig(): WanderConfig` tuned for full `1.0x`-scale giant bosses:
   - `walkSpeedMin = 3.2`, `walkSpeedMax = 5.0`, `idleSecMin = 1.8`, `idleSecMax = 4.0`, `minStepDist = 6.0`, `arrivalRadius = 1.0`, `bobAmplitude = 0` (driven by skeletal walk animation, no cube hopping), `turnRateRad = 4.2`, `maxDt = 0.25`.

### 4.2 Rigid Overhead Cage Carry Weld & Animations (`IdleLoopAdapter.luau`, `MobR15AnimFallback.luau`, `CombatController.client.luau`, `PlayerCommon.model.json`)
**Root Causes Being Fixed**:
- Old uploaded clips (`123103416655292`, `75893084248008`) sway the torso/arms loosely.
- `IdleLoopAdapter.syncCarryVisual` welds `CarriedCaptureCage` to `Head`, amplifying every small neck/torso rotation into large overhead wobble.

**Required Changes**:
1. **`IdleLoopAdapter.syncCarryVisual`**:
   - Anchor to `UpperTorso` first (fallback `Torso` for R6, then `HumanoidRootPart` — **NEVER `Head`**).
   - Set overhead offset relative to `UpperTorso`: `CFrame.new(0, 3.6, 0)` (fallback `CFrame.new(0, 4.6, 0)` for `HumanoidRootPart`) so the cage bottom rests flush directly on top of both fully extended upward hands.
2. **Rigid Upright Carry KeyframeSequences (`MobR15AnimFallback.luau` + `PlayerCommon.model.json`)**:
   - Clear the legacy wobbly IDs in `PlayerCommon.model.json` (`Player_CarryCage_Idle` and `Player_CarryCage_Walk` -> `""`) until fresh published Roblox AnimationIds replace them (via `docs/prompts/CURSOR_MCP_PEN_FENCE_10TIERS.md`), so Studio immediately uses the new rigid KFS clips instead of the old wobbly assets.
   - In `MobR15AnimFallback.luau`, add Studio-only KFS builders for `Player_CarryCage_Idle` and `Player_CarryCage_Walk` under `ReplicatedStorage.LocalMonsterKFS`:
     - **`Player_CarryCage_Idle`** (Looped, `Enum.AnimationPriority.Action`):
       - `HumanoidRootPart`, `LowerTorso`, `UpperTorso`, `Head`: `0°` rigid upright (zero pitch/yaw/roll sway across all keyframes).
       - `LeftUpperArm` & `RightUpperArm`: `{ pitch = 178, roll = ±6 }` (arms stretched straight up overhead).
       - `LeftLowerArm` & `RightLowerArm`: `{ pitch = 2 }` (straight elbows, no droop).
       - `LeftHand` & `RightHand`: `{ pitch = -85 }` (palms flat supporting the cage base).
       - Legs (`Left/Right UpperLeg, LowerLeg, Foot`): `{}` neutral straight stance.
     - **`Player_CarryCage_Walk`** (Looped, `0.68s` cycle, `Enum.AnimationPriority.Action`):
       - **Upper body (`UpperTorso`, `Head`, `Left/Right UpperArm`, `LowerArm`, `Hand`)**: IDENTICAL rigid `0°` torso + `178°` straight overhead arms on EVERY keyframe (zero sway, zero arm bob, zero transition pop from Idle).
       - **Lower body (`LowerTorso` minimal `0°` yaw/roll, `Left/Right UpperLeg`, `LowerLeg`, `Foot`)**: Clean crisp alternating bipedal walk stride (`UpperLeg` `±30°` pitch, trailing `LowerLeg` `-32°` knee bend, `Foot` counter-pitch) so legs walk naturally while the torso and overhead cage stay rock-steady!
   - In `CombatController.client.luau`:
     - Extend `resolveAnimation(clipName)` to also check `ReplicatedStorage:FindFirstChild("LocalMonsterKFS")` (when `RunService:IsStudio()`) alongside `LocalGreatswordKFS`, so `updateCarryClip` seamlessly plays the new `Player_CarryCage_Idle` / `Player_CarryCage_Walk` KFS clips in Studio (and automatically switches to published `AnimationId`s once `PlayerCommon.model.json` is populated).
     - Ensure `MobR15AnimFallback.init()` is called on client boot (already called in `PenWorldController`, safe to call idempotently in `CombatController` as well).

### 4.3 Upright Full-Scale Boss Pen Visuals, Animations & Body-Aware Roaming (`PenWorldController.client.luau`, `AnimationContractRules.luau`, `MobR15AnimFallback.luau`)
**Root Causes Being Fixed**:
- `Stage1/Boss.rbxmx` has `PrimaryPart = nil` and a `-90° X` rotated `WorldPivotData` (Tripo/GLB export). `PenWorldController` never reset `PivotOffset` or resolved the Skinned `MeshPart` root, causing the Boss to slide sideways lying flat on the ground, half-buried, with zero animations and clipping outside walls (`3.5` fixed margin).

**Required Changes**:
1. **Boss Clip Candidates (`AnimationContractRules.luau`)**:
   - Update `resolveMobClipCandidates` (or add `resolvePenCompanionClips(prefabName: string, isBoss: boolean, isMoving: boolean): { string }`):
     - When `isBoss == true`: return priority-ordered candidates:
       - Moving: `{ "Boss_AshWyvern_Walk", prefix .. "_Walk", "Mob_R15_Move" }` (where `prefix` is derived cleanly from `prefabName` when `Boss_*`, or default `Boss_AshWyvern`).
       - Idle: `{ "Boss_AshWyvern_Idle", prefix .. "_Idle", "Mob_R15_Idle" }`.
     - When `isBoss == false`: keep existing `resolveMobClipCandidates` order (`prefix .. "_Walk"`, `"Mob_R15_Move"` / `prefix .. "_Idle"`, `"Mob_R15_Idle"`).
2. **Upright Boss Walk & Idle KFS (`MobR15AnimFallback.luau`)**:
   - Generate Studio-only upright R15/HumanoidRigDescription-compatible KFS clips in `LocalMonsterKFS` whenever `Boss_AshWyvern_Idle` / `Boss_AshWyvern_Walk` in `ReplicatedStorage.Animations.Boss` have blank `AnimationId`:
     - **`Boss_AshWyvern_Idle`** (Looped, `1.6s`, `Enum.AnimationPriority.Idle`): Standing fully upright (`LowerTorso/UpperTorso` upright `pitch = 0..4°` breathing, heavy shoulders relaxed, slight head glance, legs planted solidly).
     - **`Boss_AshWyvern_Walk`** (Looped, `1.0s`, `Enum.AnimationPriority.Movement`): Heavy upright bipedal patrol walk (`UpperTorso` upright `pitch = -4°` with subtle `±5°` stride roll, strong alternating `Left/Right UpperLeg ±26°` & `LowerLeg -28°` knee lift, heavy counter-swinging arms `±18°`, zero lying/prone tilt).
3. **Skinned Boss Normalization & Full-Scale Upright Placement (`PenWorldController.client.luau`)**:
   - Store `rawBoundsMin: PenWorldRules.Vec2` and `rawBoundsMax: PenWorldRules.Vec2` on each `Plot` (in addition to default `plot.bounds`).
   - In `findPrefabTemplate(prefabName)`: infer category via `PrefabContractRules.inferCategory(prefabName)` (`"Boss"` for `StageN/Boss`, else `"FieldMob"`) and pass that exact category to `PrefabContractRules.resolveCombatPrefabPath(category, prefabName, useTempCombatPrefabs)`.
   - Add `resolveVisualRoot(visual: Model): BasePart?`:
     1. `visual.PrimaryPart` if present
     2. `visual:FindFirstChild("HumanoidRootPart", true)` if `BasePart`
     3. First `MeshPart` descendant that contains a `Bone` (Skinned Mesh Boss body, e.g. `tripo_node_*`) or largest `MeshPart`/`BasePart` descendant.
   - Update `isRigged(model)`: return `true` if `AnimationController`, `Motor6D`, `HumanoidRigDescription`, or `Bone` exists inside `model`.
   - In `refreshCompanionVisual(part, companion)`:
     - Keep Boss at **actual full `1.0x` scale** (do NOT downscale Boss prefabs).
     - Resolve `root = resolveVisualRoot(visual)`. If `root ~= nil`:
       - **`root.PivotOffset = CFrame.identity`**
       - **`visual.PrimaryPart = root`**
       - **`visual.WorldPivot = root.CFrame`**
       - Normalize `visual:PivotTo(CFrame.new(0, 0, 0))` temporarily before measuring so bounding box is axis-aligned in upright standing pose!
     - Measure upright `boxCf, boxSize = visual:GetBoundingBox()`:
       - **`companion.footOffset = math.max(0.5, root.Position.Y - (boxCf.Position.Y - boxSize.Y * 0.5))`** (places feet flush on `PlotGround` at `Y = 0` relative to `plot:GetPivot()`, never sunk or floating!).
       - **`companion.bodyRadius = math.max(1.5, math.max(boxSize.X, boxSize.Z) * 0.5 * 1.1)`** (includes full torso/arms/tail horizontal footprint so nothing pokes through Pen walls!).
       - **`companion.isBoss = (PrefabContractRules.inferCategory(prefabName) == "Boss")`**
       - **`companion.rigged = (root ~= nil and isRigged(visual))`**
     - For rigged Skinned-Mesh Bosses: anchor ONLY `root` (`descendant == root`); keep attached `Tail` / child parts `Anchored = false`, `Massless = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false` (preserving existing `RigidConstraint` / `Motor6D` joints).
   - In `stepCompanions(plot, dynamic, pivot, dt)`:
     - Compute per-agent bounds:
       `local agentBounds = PenWorldRules.computeAgentRoamBounds(plot.rawMin, plot.rawMax, companion.bodyRadius, WALL_CLEARANCE)` (with `WALL_CLEARANCE = 2.0`, wall thickness `1.0` -> minimum `3.0` extra clearance beyond `bodyRadius`, or pass `wallClearance = 2.5`).
     - Select `cfg = if companion.isBoss then bossWanderConfig else wanderConfig`.
     - Step agent with `agentBounds` and `cfg`.
     - Place `visual`:
       - `local groundY = if companion.rigged then companion.footOffset else (companion.footOffset + nextAgent.bobY)`
       - `visual:PivotTo(pivot * CFrame.new(nextAgent.x, groundY, nextAgent.z) * CFrame.Angles(0, nextAgent.yaw, 0))`
       - Play clips from `AnimationContractRules.resolvePenCompanionClips(companion.prefabName, companion.isBoss, nextAgent.state == "Walk")`.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/PenWorldRules.spec.luau` verifies `computeAgentRoamBounds` shrinks bounds by `bodyRadius + wallClearance`, handles giant Boss radii (e.g. `radius = 10` inside `50×100` plot -> `[-12.5, 12.5]` × `[-37.5, 37.5]`), collapses oversized radii cleanly to center, and rejects `NaN`/`Inf`/negative inputs safely.
- [x] `tests/unit/AnimationContractRules.spec.luau` verifies `resolvePenCompanionClips` returns Boss walk/idle clips before R15 fallback for Bosses and normal mob clips for non-bosses.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

`verify.ps1` PASS 592/592 (74 files). Carry weld prefers `UpperTorso` at `(0, 3.6, 0)`, then R6 `Torso`, then `HumanoidRootPart` at `(0, 4.6, 0)`. Studio `KeyframeSequence`s lock the upper body while the legs walk. Boss pen visuals stay at `1.0x` with the pivot reset and a measured foot offset. Roam inset is `bodyRadius + 2.5`. `Boss.model.json` walk/idle ids were already blank. Localization stays `387` keys. DataStore schema is unchanged.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-090.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
