# TASK-094: Dummy Lobby-Center Facing Guard, Texture-Complete Upgrade Pop-In & 5x Full-Enclosure Fence Upgrade Poof VFX

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Ensure every 1F Training Dummy faces straight toward the central Lobby plaza on join (both whitebox and authored prefabs, with 4-way `FaceFrontAttachment` fallback), eliminate progressive gray/untextured part pop-in during Training Dummy upgrades by hiding the incoming model until full part replication and `ContentProvider:PreloadAsync` finish (with background next-tier asset warming), and upgrade the Pen Fence level-up Poof VFX to a ~5x-scale multi-layer cloud & particle burst covering the entire `50×100` enclosure.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/LobbyLayoutRules.luau`
- `src/ReplicatedStorage/Shared/Rules/PenWorldRules.luau`
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/VfxManager.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau`
- `tests/unit/LobbyLayoutRules.spec.luau`
- `tests/unit/PenWorldRules.spec.luau`

### Out of Scope (Do NOT touch)
- `PrefabContractRules.luau` (`shouldMirrorToClient("TrainingDummy") == false` MUST remain unchanged — share dummy preload asset IDs via lightweight lobby attributes instead of mirroring full models).
- Cage countdown timers, carry bar visibility, carry height offset, or auto-training banner (handled in `TASK-093`).
- `TrainingDummy_Lv5` 3D mesh regeneration, `TrainingDummy_Lv1..10` Studio prefab axis inspection, or `CaptureCage_G1..G5` 3D modeling (handled in `docs/prompts/CURSOR_MCP_DUMMY_LV5_AND_CAGES_1_5.md`).
- `DataConfig.luau`, Excel data sheets, or `WildHunter.csv`.

## 3. Reference (Optional — KDS Reuse)
- Reuse `VfxManager.spawnPoofCloud` handle contract (`PoofCloudHandle = { fadeOut, destroy }`) and `ClientSettingsStore.get().reducedVfx` budget checks.

## 4. Specification & Data Contracts

### 4.1 Pure Rules (`LobbyLayoutRules.luau` & `PenWorldRules.luau`)
1. **`LobbyLayoutRules.luau`** (zero Roblox globals):
   ```luau
   -- Computes the compensating yaw (degrees) needed so a dummy whose local front attachment
   -- sits at (faceLocalX, faceLocalZ) aligns with Roblox's standard -Z LookVector.
   function LobbyLayoutRules.inferDummyFrontYawDeg(
   	explicitFrontYawDeg: number?,
   	faceLocalX: number?,
   	faceLocalZ: number?
   ): number
   ```
   - Rules:
     1. If `explicitFrontYawDeg` is a finite number -> return it directly (honors explicit `FrontYawDeg` attribute on Studio prefabs).
     2. Otherwise, if `faceLocalX` and `faceLocalZ` are finite and `math.sqrt(x * x + z * z) > 0.05`:
        - Standard Roblox front is `(0, -1)` (`-Z`).
        - Snap to the nearest 90° cardinal direction:
          - If `math.abs(z) >= math.abs(x)`:
            - `z <= 0` -> `0` (already `-Z`)
            - `z > 0` -> `180` (`+Z` inverted)
          - Else (`math.abs(x) > math.abs(z)`):
            - `x > 0` -> `90` (rotates local `+X` onto `-Z` under right-handed `CFrame.Angles(0, yaw, 0)`)
            - `x < 0` -> `-90` (rotates local `-X` onto `-Z`)
     3. Otherwise return `LobbyLayoutRules.DEFAULT_DUMMY_FRONT_YAW_DEG` (`0`).

2. **`PenWorldRules.luau`** (zero Roblox globals):
   ```luau
   export type FencePoofNode = {
   	x: number,
   	y: number,
   	z: number,
   	diameter: number,
   	delaySec: number,
   	toneIndex: number, -- 1 = bright cream, 2 = warm white, 3 = soft gray shadow
   }

   export type FencePoofPlan = {
   	nodes: { FencePoofNode },
   	emitterOrigins: { { x: number, y: number, z: number } },
   	shockwaveDiameter: number,
   }

   function PenWorldRules.buildFencePoofPlan(
   	halfX: number,
   	halfZ: number,
   	wallHeight: number,
   	reducedVfx: boolean
   ): FencePoofPlan
   ```
   - Purpose: Deterministic layout for a rich ~5x-larger Poof cloud covering the entire `50×100` (or custom-sized) Pen enclosure walls, corners, entrance arch, and upper silhouette.
   - Rules & Budgets:
     1. Clamp `hx = math.clamp(finiteOr(halfX, 25), 8, 200)`, `hz = math.clamp(finiteOr(halfZ, 50), 8, 200)`, `wh = math.clamp(finiteOr(wallHeight, 12), 4, 40)`.
     2. Perimeter spacing & multi-tier coverage:
        - Normal (`reducedVfx == false`):
          - Place large overlapping cloud puff nodes along **all 4 walls** (e.g. `4` steps along X walls `±hz` and `6` steps along Z walls `±hx`, plus `4` reinforced corners, plus `2` elevated upper-arch / roof-band rows at `y ≈ wh * 0.45` and `y ≈ wh * 0.95..1.25` and `4` interior-fill puffs across `(0, wh * 0.65, ±hz * 0.45)` and `(±hx * 0.35, wh * 0.65, 0)` so the entire enclosure is blanketed from front, side, and overhead camera angles).
          - Node `diameter`: **`22` to `34` studs** (roughly `4x–5x` the old `~5–7` stud balls!) with slight deterministic variation per index so it looks billowy and cartoon-like rather than identical spheres.
          - Total `nodes` count MUST stay within **`40..68`** (rich coverage without mobile part-count lag).
          - `delaySec`: staggered `0` to `0.14` seconds (front-to-back or ground-to-top ripple).
          - `emitterOrigins`: `10..16` perimeter & center points for large smoke `ParticleEmitter` bursts.
        - Reduced (`reducedVfx == true`):
          - Keep full enclosure coverage using larger diameters (`26..36` studs) with **`16..28`** total nodes and `6..8` `emitterOrigins`.
     3. `shockwaveDiameter = math.max(hx, hz) * 2.4` (expands cleanly beyond the entire Pen footprint).

### 4.2 Dummy Facing Alignment & Preload Metadata (`LobbyWhiteboxAdapter.luau`)
1. **Facing Lobby Center on Join**:
   - In `LobbyWhiteboxAdapter.seatDummyVisual(visual, mountFrame)`:
     - Read `rawYaw = visual:GetAttribute("FrontYawDeg")` (`number?`).
     - Read `Head.FaceFrontAttachment` local `Position.X` and `Position.Z` (if present).
     - Compute `yawDeg = LobbyLayoutRules.inferDummyFrontYawDeg(rawYaw, faceX, faceZ)` and `yawRad = LobbyLayoutRules.resolveDummyFrontYawRad(yawDeg)`.
     - Compute `facing = (mountFrame - mountFrame.Position) * CFrame.Angles(0, yawRad, 0)`.
     - Reset `visual.PrimaryPart.PivotOffset = CFrame.identity` if `visual.PrimaryPart ~= nil` before pivoting so a stray Studio `PivotOffset` cannot twist the model away from `(0, y, 0)`.
     - Pivot `visual` to `facing` and ground its bounding-box bottom cleanly at `mountFrame.Position`.
   - In `placePlot(...)`:
     - Ensure the initial whitebox `TrainingDummy` (and its `HumanoidRootPart` / `Post`) faces toward the plot's `-Z` front (toward `(0, y, 0)`) and call `LobbyWhiteboxAdapter.setPlotDummyTier(plot.slotIndex, 1)` right after `setPlotPenTier(plot.slotIndex, 1, nil)` so every plot is already mounted with the properly oriented Lv1 dummy before it ever becomes visible when claimed!
   - In `getDummyMountFrame(plot, dummy)`:
     - Use `faceLobbyCenter(groundPos)` where `target = Vector3.new(0, groundPos.Y, 0)` (fallback to `plot:GetPivot().LookVector` if `groundPos` is near `(0, 0)`).
2. **Replication & Preload Metadata (for Item 7)**:
   - In `LobbyWhiteboxAdapter.init()`:
     - Scan `ServerStorage/Prefabs/TrainingDummy_Lv1..10` (if present) and collect all unique non-empty asset URI strings (`MeshPart.MeshId`, `MeshPart.TextureID`, `SurfaceAppearance.ColorMap`, `MetalnessMap`, `NormalMap`, `RoughnessMap`, `Decal.Texture`, `Texture.Texture`) per tier `1..10`.
     - Store each tier's deduplicated asset list as a newline-separated string attribute on `Workspace.WildHunterLobby`: `DummyAssets_Lv1` .. `DummyAssets_Lv10` (only when non-empty). This lets the client warm-preload upcoming dummy levels in the background without mirroring `TrainingDummy` models into `ReplicatedStorage.Prefabs`.
   - In `LobbyWhiteboxAdapter.setPlotDummyTier(slotIndex, dummyLevel)`:
     - Count `expectedMeshParts` (`desc:IsA("MeshPart")`), `expectedBaseParts` (`desc:IsA("BasePart")`), and `expectedSurfaces` (`desc:IsA("SurfaceAppearance") or desc:IsA("Decal") or desc:IsA("Texture")`) on `visual` BEFORE parenting `visual.Parent = dummy`.
     - Set attributes on `visual` before parenting:
       - `ExpectedMeshCount = expectedMeshParts`
       - `ExpectedBasePartCount = expectedBaseParts`
       - `ExpectedSurfaceCount = expectedSurfaces`
       - `DummyTierLevel = dummyLevel`

### 4.3 5x Full-Enclosure Fence Upgrade Poof VFX (`VfxManager.luau`)
Add a dedicated helper in `VfxManager.luau`:
```luau
function VfxManager.spawnFenceUpgradePoof(
	pivot: CFrame,
	halfX: number,
	halfZ: number,
	wallHeight: number,
	accentColor: Color3?
): PoofCloudHandle
```
Implementation requirements:
1. Build the deterministic layout via `PenWorldRules.buildFencePoofPlan(halfX, halfZ, wallHeight, ClientSettingsStore.get().reducedVfx)`.
2. **Multi-tone Billowy Cloud Blanket**:
   - Use 3 harmonious cartoon cloud tones (`toneIndex 1`: `Color3.fromRGB(255, 252, 244)`, `2`: `Color3.fromRGB(242, 238, 228)`, `3`: `Color3.fromRGB(224, 222, 218)`).
   - Spawn each `Ball` `Part` (`Material = Enum.Material.SmoothPlastic`, inert: `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false`) starting at `0.15x` size and popping up after `node.delaySec` with `TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out)` to a slightly squashed/organic ellipsoid `Vector3.new(d, d * 0.88, d)` (`Transparency = 0.04`, dense enough to fully obscure the fence swap behind it!).
3. **Thick Smoke Plume Emitters**:
   - At each `emitterOrigin`, emit thick `rbxasset://textures/particles/smoke_main.dds` puffs (`Size` growing from `8..14` to `18..28` studs, `Lifetime 0.9..1.4s`, `Speed 6..14`, upward lift + drag `2.5`, `Emit(if reduced then 4 else 9)`).
   - Emit accent-colored celebratory star/spark particles (`sparkles_main.dds`, `LightEmission = 0.85`) around the perimeter.
4. **Expanding Ground Shockwave Ring**:
   - Spawn a flat `Neon` cylinder ring centered at `pivot * CFrame.new(0, 0.5, 0)` expanding from `diameter * 0.25` to `plan.shockwaveDiameter` over `0.55s` (`Quad.Out`) fading to `Transparency = 1`.
5. **`fadeOut(durationSec)` & `destroy()`**:
   - `fadeOut` expands every cloud puff by `1.28x`, lifts it upward `+4.5` studs, and tweens `Transparency = 1` over `durationSec` (default `0.55s`) with a small outward/upward stagger before destroying the host `Folder`.
   - Safety auto-cleanup timeout (`7.0s`) prevents orphaned folders.

### 4.4 Zero-Leakage Dummy Upgrade Preload + Scale-Up Reveal & Fence Poof Wiring (`PenWorldController.client.luau`)
1. **Item 6 Wiring (`playFenceUpgradeTransition`)**:
   - Read the target pen tier's wall height via `PenWorldRules.getPenFenceTierSpec(nextTier).wallHeight` (and use `22` when `gateStyle == "TallArch"` so tall arches are covered too).
   - Replace `VfxManager.spawnPoofCloud(pivot.Position, 6.2, ...)` with `VfxManager.spawnFenceUpgradePoof(pivot, halfX, halfZ, coverHeight, accentColor)`.
   - Keep existing `CanCollide`-safe scale-up pop-in and `preloadModelWithBudget` logic intact.
2. **Item 7 — Complete Replication + Texture/Mesh Preload Before Scale-Up (`PenWorldController.client.luau`)**:
   - **Immediate Zero-Frame Concealment**:
     - Track `plot.dummyUpgradePending: boolean` and attach a persistent `ChildAdded` watcher on `plot`'s `TrainingDummy` model (`watchTrainingDummy(plot)`).
     - Whenever a new `DummyPrefabVisual` (`Model`) is added to `TrainingDummy` while `plot.dummyUpgradePending == true` (or when `DummyUpgradeSeq` just advanced):
       - Immediately hide **every existing and future `BasePart`** inside `DummyPrefabVisual` by setting `part.LocalTransparencyModifier = 1` (and connect `visual.DescendantAdded` to also set `LocalTransparencyModifier = 1` on every late-replicating `MeshPart` / `BasePart`!).
       - Do **NOT** allow a single frame where untextured or partial limbs are visible!
     - Store a `revealDummyVisual()` helper that disconnects the concealment `DescendantAdded` connection and resets `part.LocalTransparencyModifier = 0` on all `BasePart`s (excluding `HumanoidRootPart`, which stays invisible via its own `Transparency = 1`).
   - **Wait for Full Child Replication**:
     - Read `expectedMesh = targetVisual:GetAttribute("ExpectedMeshCount")`, `expectedParts = targetVisual:GetAttribute("ExpectedBasePartCount")`, `expectedSurfaces = targetVisual:GetAttribute("ExpectedSurfaceCount")`.
     - Wait (on `RunService.Heartbeat`, up to `2.5s`) until the replicated counts on `targetVisual:GetDescendants()` meet or exceed the expected counts (or stabilize unchanged for `0.2s` if attributes are absent).
   - **Full Mesh + PBR Texture Preload**:
     - Collect **both** Instances (`targetVisual`, all `MeshPart`, `SurfaceAppearance`, `Decal`, `Texture`) **and** all non-empty asset URI strings (`MeshPart.MeshId`, `MeshPart.TextureID`, `SurfaceAppearance.ColorMap`, `MetalnessMap`, `NormalMap`, `RoughnessMap`, `Decal.Texture`, `Texture.Texture`) into a deduplicated list.
     - Call `ContentProvider:PreloadAsync(preloadTargets)` inside a `task.spawn` + `pcall`, waiting until **both** `PreloadAsync` completes AND `minHoldSec` (`0.35s`) has elapsed, with a generous safety timeout of `5.5s` (never reveal early at `1.6s` while textures are still downloading!).
     - After `PreloadAsync` completes, wait `2` `RunService.RenderStepped` frames while still hidden so Roblox uploads the decoded textures to the GPU before the first visible frame!
   - **Scale-Up Pop-In Reveal**:
     - Set `targetVisual:ScaleTo(math.max(0.01, baseScale * 0.05))` and `seatScaledModelBottom(targetVisual, groundPos.Y)` **while still hidden**, then call `revealDummyVisual()` (`LocalTransparencyModifier = 0`) and run the `0.38s` `easeOutBack` scale-up tween while calling `cloud.fadeOut(0.48)`.
     - Always guarantee `revealDummyVisual()` runs on cancel/token-bump/cleanup so a dummy can never stay stuck invisible.
   - **Background Next-Tier Preload Warmup**:
     - When `ownedPlot` is assigned or `DummyLevel` changes, read `lobby:GetAttribute("DummyAssets_Lv" .. tostring(nextLv))` for `dummyLevel + 1` and `dummyLevel + 2` (clamped `<= 10`), split non-empty asset IDs, and call `ContentProvider:PreloadAsync(ids)` asynchronously in the background (deduplicated per tier so each tier warms once per session).

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/LobbyLayoutRules.spec.luau` verifies `inferDummyFrontYawDeg` for explicit `FrontYawDeg`, `-Z` (`0`), `+Z` (`180`), `+X` (`90`), `-X` (`-90`), near-zero/nil/`NaN`/`Inf` fallbacks.
- [x] `tests/unit/PenWorldRules.spec.luau` verifies `buildFencePoofPlan` for `50×100` (`halfX = 25, halfZ = 50`) in both normal and `reducedVfx` modes: node count within budget, node diameters `>= 22`, nodes span all 4 perimeter sides (`±halfX`, `±halfZ`) and elevated heights (`y > wallHeight * 0.5`), and `shockwaveDiameter > 100`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content sync + `lune`). Scoped tests pass. Full gate is `FAIL 2/604`: `CombatTableLoader.spec` and `CombatTimelines.spec` still expect `DodgeMoveDist=11` while the pre-existing working-tree `ConstDataSheet` value is `15`. Those files are outside this ticket.
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 7. Implementation Result
- Dummy front yaw uses explicit `FrontYawDeg`, otherwise snaps `FaceFrontAttachment` to `-Z/0`, `+Z/180`, `+X/90`, `-X/-90`. Whitebox dummies face plot `-Z`, and every plot mounts Lv1 on join. `PivotOffset` is cleared before seating.
- `DummyAssets_Lv1..10` and expected mesh/part/surface counts let the client hide a new dummy until replication, `PreloadAsync` (5.5s cap), and two rendered frames finish, then scale it up. The next two tiers warm in the background.
- Fence upgrades use `spawnFenceUpgradePoof` from `buildFencePoofPlan`, with tall arches covered to height 22.
- `verify.ps1`: stylua + selene passed. Lune `FAIL 2/604` on the pre-existing `DodgeMoveDist` mismatch above. TASK-094 cases are in the 602 passing tests.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-094.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
