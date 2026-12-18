# TASK-128: Permanent Floor Overlap Fix via MaterialVariant (Zero Texture Depth Bias), Restore Owned Training Dummy Visibility & Remove Inner Pad Square

- **Owner**: Cursor (Implementation + Roblox Studio MCP Build & Multi-Angle Visual Review) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Claude Sonnet 5.5` *(escalation justified per `AGENTS.md`: (1) retry after `TASK-127` (`Grok 4.7 High`) still exhibited oblique/far-distance `Texture` bleed-through in the Lobby, (2) server-client replication race fix in `PenWorldController.client.luau` where initial save load permanently hid the player's own Training Dummy, and (3) `MaterialService` `MaterialVariant` migration + multi-angle Studio MCP visual verification)*
- **Status**: DONE
- **Pillar**: Idle | HackAndSlash | BossAction | Infra

## 1. Goal (1-2 sentences)
Permanently eliminate all camera-angle / distance-dependent floor overlap in the Lobby and Dungeons by replacing overlay `Texture` instances with native `MaterialService` `MaterialVariant`s (`WildHunterLegoStuds` & `WildHunterCartoonWater`, zero Texture depth bias), fix the `PenWorldController` replication bug that permanently hid the player's own Lv.2+ Training Dummy when all 12 plots became always-visible, and remove the inner pale square (`PadCenter`) overlapping the cyan `DummyAutoRing` on the brown `DummyDirtPad`.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Core/LegoMaterialUtil.luau` *(new thin Roblox helper: idempotently creates/configures `MaterialService.WildHunterLegoStuds` and `MaterialService.WildHunterCartoonWater` from `ConstDataSheet` texture URIs, applies `Material = SmoothPlastic` + `MaterialVariant` to floor/wall/water parts, and removes legacy `LegoStuds` / `CartoonWater` `Texture` children)*
- `src/ReplicatedStorage/Shared/Rules/LegoTerrainRules.luau` *(add canonical material-variant name constants `LEGO_STUD_MATERIAL_VARIANT = "WildHunterLegoStuds"`, `CARTOON_WATER_MATERIAL_VARIANT = "WildHunterCartoonWater"`; simplify `computeDummyDirtPadTiles` from 9 tiles / 3 tones to **5 non-overlapping tiles / 2 tones**: single `14×14` `"Tan"` inner slab + 4 outer `"Rim"` border strips covering `18×18`, removing the pale `10×10` inner square overlapping the cyan ring!)*
- `src/ReplicatedStorage/Shared/Rules/PenWorldRules.luau` *(add pure `PenWorldRules.shouldConcealDummyVisual(upgradePending: boolean, nextSeq: number?, lastSeq: number): boolean` so non-upgrade model swaps such as initial save-load Lv.1→Lv.N or vacate reset Lv.N→Lv.1 NEVER conceal the dummy)*
- `scripts/studio/build_lego_lobby.luau` *(ensure `MaterialService.WildHunterLegoStuds` & `WildHunterCartoonWater` exist and are persisted in `WildHunter.rbxl`; switch `GrassFloor_*`, `CenterPlaza`, `RadialPath_*`, `WaterTile`, and perimeter Lego wall bricks from `Texture` instances to `MaterialVariant` via `LegoMaterialUtil` so zero overlay `Texture` instances remain on Lobby terrain!)*
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau` *(switch `applyLegoWalkSurface` from `Texture` to `LegoMaterialUtil.applyLegoStuds`; update `ensureDummyDirtPad` to render the 5-tile 2-tone pad using `spec.colors.dirt` for the entire `14×14` interior and `spec.colors.dirtRim` for the 2-stud outer rim — zero pale inner square!)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(switch `Present.tileFace` on Lego islands, bridges, boss arena, walls, and non-volcanic water from `Texture` to `LegoMaterialUtil` so Dungeons also have zero overlay Texture depth bias)*
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau` *(fix `shouldConcealDummy` using `PenWorldRules.shouldConcealDummyVisual`; remove the buggy `visual ~= plot.lastDummyVisual` conceal branch; on non-upgrade `DummyPrefabVisual` replacement update `plot.lastDummyVisual = child` and call `revealDummyVisual(plot, child)`; also reveal & resync `plot.lastDummyVisual` when `OwnerUserId` changes)*
- `tests/unit/LegoTerrainRules.spec.luau` *(update `computeDummyDirtPadTiles` test for 5 non-overlapping 2-tone tiles: `14×14` `"Tan"` center + 4 `"Rim"` strips, total area `324`, `X ∈ [+7, +25]`, `Z ∈ [-68, -50]`, zero `"Center"` pale square; assert material variant constants)*
- `tests/unit/PenWorldRules.spec.luau` *(add unit tests for `PenWorldRules.shouldConcealDummyVisual`: returns `true` only when `upgradePending == true` or `nextSeq > lastSeq`, and `false` on initial save load / same seq / vacate reset / nil / NaN)*

### Out of Scope (Do NOT touch)
- Combat formulas, Boss AI, Pen economy, `DataConfig.luau`, `ConstDataSheet.xlsx` (keep `LobbyPlotDummyLateralOffset = 16`, `DummyExitOffsetRightStuds = -14`), `WildHunter.csv`, HUD ScreenGuis, or `Env_*` Blender prefabs.
- Keep all 12 Lobby plot slots visible at Lv.1 Fence + Lv.1 Dummy (`TASK-127` behavior).

## 3. Root Cause Analysis (Verified from Screenshots & Code)
1. **Why Lobby floors still overlapped at certain camera angles (even with `0.30` stud gap & `5×5` grid)**:
   - Roblox renders `Texture` instances in a separate Decal/Texture overlay pass with a large distance-scaled polygon depth bias. At aerial distances (250–450 studs), `GrassFloor` tiles (`[-156, -52]`) whose bounding center is closer to the camera than `PlotGround` (`r = 155`) have their `LegoStuds` `Texture` pushed forward past the `0.30`-stud gap and drawn on top of `PlotGround` (`11:00–2:00` plots in the aerial screenshot).
   - Replacing `Texture` instances with **`MaterialService` `MaterialVariant`** renders the 2×2 Lego stud pattern directly inside the opaque BasePass with **0.000 overlay depth bias** — hardware Z-buffer occlusion becomes exact at any distance and angle!
2. **Why the player's own Training Dummy disappeared (`목각인형.png`)**:
   - After `TASK-127` made all 12 plots live in `Workspace/WildHunterLobby` from boot, `PenWorldController.client.luau` tracks `Plot_01`'s initial Lv.1 `DummyPrefabVisual` as `plot.lastDummyVisual`.
   - When the player's save loads (e.g. `DummyLevel >= 2`), the server calls `setPlotDummyTier(1, savedLevel)` WITHOUT incrementing `DummyUpgradeSeq`.
   - `watchTrainingDummy`'s `ChildAdded` triggers `shouldConcealDummy(plot, child)`, where line 1338 (`if plot.lastDummyVisual ~= nil and visual ~= plot.lastDummyVisual then return true end`) calls `concealDummyVisual(plot, child)` (`LocalTransparencyModifier = 1`). Because `DummyUpgradeSeq` did not change, `playDummyUpgradeTransition` / `revealDummyVisual` is NEVER called — permanently hiding the player's own dummy!
3. **Square overlapping the cyan circle (`목각인형.png` red box)**:
   - `DummyDirtPad`'s pale `10×10` `PadCenter` (`RGB(231, 191, 131)`) had its 4 square corners visibly intersecting the diameter-12 cyan `DummyAutoRing`. Unifying the entire `14×14` interior to uniform `spec.colors.dirt` (`RGB(188, 138, 88)`) removes the clashing square cleanly.

## 4. Specification & Data Contracts

### 4.1 Pure Contracts (`LegoTerrainRules.luau` & `PenWorldRules.luau`)
Zero Roblox engine globals.

```luau
-- In LegoTerrainRules.luau
LegoTerrainRules.LEGO_STUD_MATERIAL_VARIANT = "WildHunterLegoStuds"
LegoTerrainRules.CARTOON_WATER_MATERIAL_VARIANT = "WildHunterCartoonWater"

export type DummyPadTile = {
	name: string,
	kind: "Tan" | "Rim",
	centerX: number,
	centerY: number,
	centerZ: number,
	sizeX: number,
	sizeY: number,
	sizeZ: number,
	topY: number,
}
```
- **`LegoTerrainRules.computeDummyDirtPadTiles(centerX, centerZ, originY)`** returns exactly **5 strictly non-overlapping tiles** at `topY = originY`, `sizeY = 0.40`, `centerY = originY - 0.20`:
  1. `PadInterior` (`"Tan"`): `size = (14, 0.40, 14)` at `(centerX, centerZ)` — covers `[centerX - 7, centerX + 7] × [centerZ - 7, centerZ + 7]` (area `196`; completely contains diameter-12 `DummyAutoRing` with 1-stud margin on all sides and zero interior seams!)
  2. `PadRimN` (`"Rim"`): `size = (18, 0.40, 2)` at `(centerX, centerZ - 8)` (area `36`)
  3. `PadRimS` (`"Rim"`): `size = (18, 0.40, 2)` at `(centerX, centerZ + 8)` (area `36`)
  4. `PadRimW` (`"Rim"`): `size = (2, 0.40, 14)` at `(centerX - 8, centerZ)` (area `28`)
  5. `PadRimE` (`"Rim"`): `size = (2, 0.40, 14)` at `(centerX + 8, centerZ)` (area `28`)
  - Total area = `196 + 72 + 56 = 324` (`18×18`), exact span `X ∈ [+7, +25]`, `Z ∈ [-68, -50]`.

```luau
-- In PenWorldRules.luau
function PenWorldRules.shouldConcealDummyVisual(
	upgradePending: boolean,
	nextSeq: number?,
	lastSeq: number
): boolean
```
- **Exact Rules**:
  1. If `upgradePending == true` → return `true`.
  2. If `type(nextSeq) == "number"` and finite (`nextSeq == nextSeq` and `math.abs(nextSeq) < math.huge`) and `type(lastSeq) == "number"` and finite and `nextSeq > lastSeq` → return `true`.
  3. Otherwise → return `false` (including initial save load where `nextSeq == nil` or `nextSeq == lastSeq`, and vacate reset!).

### 4.2 Native PBR MaterialVariant Helper (`src/ReplicatedStorage/Core/LegoMaterialUtil.luau`)
Thin Roblox helper using `MaterialService`:
```luau
function LegoMaterialUtil.ensureVariants(studTextureId: string?, waterTextureId: string?): (boolean, boolean)
function LegoMaterialUtil.applyLegoStuds(part: BasePart, studTextureId: string?)
function LegoMaterialUtil.applyCartoonWater(part: BasePart, waterTextureId: string?)
```
- **How `ensureVariants` configures `MaterialService`**:
  1. Creates/updates `MaterialVariant` named `"WildHunterLegoStuds"` under `MaterialService`:
     - `BaseMaterial = Enum.Material.SmoothPlastic`
     - `ColorMap = studTextureId` (`rbxassetid://76344608851675`)
     - `StudsPerTile = LegoTerrainRules.DEFAULT_STUD_TILE_STUDS` (`4`)
     - `MaterialPattern = Enum.MaterialPattern.Regular`
     - Set `AlphaMode` safely via `pcall` if supported (test in Studio MCP whether `Enum.AlphaMode.TintMask` vs `Enum.AlphaMode.Opaque` properly tints grayscale `76344608851675` with `Part.Color`!).
       - **CRITICAL STUDIO MCP VERIFICATION**: After applying `WildHunterLegoStuds` to Green `GrassFloor`, Gray `CenterPlaza`, and Brown `PlotGround`, visually inspect via `screen_capture` that **each Part keeps its crisp green / gray / brown `Part.Color` tint with visible 2×2 Lego studs**!
       - If Studio's `MaterialVariant.ColorMap` renders untinted gray with `Opaque` AND `AlphaMode.TintMask` does not tint fully opaque grayscale (e.g. if Roblox expects transparent alpha in `Overlay` mode): convert `assets/textures/lego_stud_checker_2x2.png` to an alpha-overlay PNG (`assets/textures/lego_stud_checker_2x2_alpha.png`, dark stud bevels/checker shade in alpha channel so `Part.Color` shines through with `AlphaMode = Overlay`), upload via Studio MCP `upload_image`, and wire it cleanly — OR verify `TintMask` works directly! **Do NOT fall back to overlay `Texture` on `GrassFloor`!**
  2. Creates/updates `MaterialVariant` named `"WildHunterCartoonWater"` under `MaterialService`:
     - `BaseMaterial = Enum.Material.SmoothPlastic`
     - `ColorMap = waterTextureId` (`rbxassetid://112673744194176`)
     - `StudsPerTile = LegoTerrainRules.DEFAULT_WATER_TILE_STUDS` (`24`)
     - `MaterialPattern = Enum.MaterialPattern.Regular`
  3. **`applyLegoStuds(part, studTextureId)` / `applyCartoonWater(part, waterTextureId)`**:
     - Destroys any existing `Texture` children named `"LegoStuds"` or `"CartoonWater"` on `part`.
     - Sets `part.Material = Enum.Material.SmoothPlastic`, `part.TopSurface = Enum.SurfaceType.Smooth`, `part.Transparency = 0` (unless caller explicitly overrides for volcanic neon lava).
     - Assigns `part.MaterialVariant = "WildHunterLegoStuds"` (or `"WildHunterCartoonWater"`).
     - Graceful fallback only if `studTextureId` is invalid/empty: sets `part.MaterialVariant = ""` and `part.TopSurface = Enum.SurfaceType.Studs`.
- **Note for Selene / `--!strict`**: Use `(variant :: any).AlphaMode = ...` inside `pcall` if needed so both `--!strict` and `selene` pass with 0 warnings.

### 4.3 `PenWorldController.client.luau` Fix (Owned Dummy Always Visible)
1. Replace `shouldConcealDummy(plot, visual)` with:
   ```luau
   local function shouldConcealDummy(plot: Plot): boolean
   	local seqAttr = plot.model:GetAttribute("DummyUpgradeSeq")
   	local nextSeq = if type(seqAttr) == "number" then seqAttr else nil
   	return PenWorldRules.shouldConcealDummyVisual(plot.dummyUpgradePending, nextSeq, plot.lastDummyLevel)
   end
   ```
2. In `watchTrainingDummy(plot)`:
   ```luau
   plot.dummyWatchConn = dummy.ChildAdded:Connect(function(child)
   	if not child:IsA("Model") or child.Name ~= "DummyPrefabVisual" then
   		return
   	end
   	if shouldConcealDummy(plot) then
   		concealDummyVisual(plot, child)
   	else
   		plot.lastDummyVisual = child
   		revealDummyVisual(plot, child)
   	end
   end)
   ```
3. In `trackPlot` `OwnerUserId` attribute-changed callback:
   - Reset `plot.dummyUpgradePending = false`, call `revealDummyVisual(plot, nil)`, resync `plot.lastDummyVisual` to the current live `DummyPrefabVisual` (and call `revealDummyVisual(plot, liveVisual)` if present), and ensure `watchTrainingDummy(plot)` is connected.
4. Also in `trackPlot` initial setup: call `watchTrainingDummy(plot)` if `initialDummy ~= nil` and ensure `initialDummyVisual` is revealed (`LocalTransparencyModifier = 0` on all parts except `HumanoidRootPart`).

### 4.4 Lobby & Dungeon Cleanup
- **`scripts/studio/build_lego_lobby.luau`**:
  - Call `LegoMaterialUtil.ensureVariants(STUD_TEXTURE_ID, WATER_TEXTURE_ID)` so both `MaterialVariant`s are authored directly into `MaterialService` inside `WildHunter.rbxl`.
  - Apply `LegoMaterialUtil.applyLegoStuds` to all 25 `GrassFloor` tiles, `CenterPlaza`, `RadialPath_01..12`, and coast wall bricks; apply `LegoMaterialUtil.applyCartoonWater` to `WaterTile`s.
  - Zero `Texture` instances left inside `Workspace/WildHunterLobbyMap`!
- **`LobbyWhiteboxAdapter.luau`**:
  - `applyLegoWalkSurface` delegates to `LegoMaterialUtil.applyLegoStuds(part, textureId)` (plus `Anchored = true, CanCollide = true, CanQuery = true`).
  - `ensureDummyDirtPad` uses the new 5-tile `computeDummyDirtPadTiles(lateral, -dummyOffset, 0)`: `"Tan"` → `rgbColor(spec.colors.dirt)`, `"Rim"` → `rgbColor(spec.colors.dirtRim)` (no pale `RGB(231, 191, 131)` inner square!).
- **`DungeonRuntimeAdapter.luau`**:
  - `Present.tileFace` delegates to `LegoMaterialUtil.applyCartoonWater` (for non-volcanic water) and `LegoMaterialUtil.applyLegoStuds` (for islands, paths, arena, walls) — removing `Texture` overlays on all dungeon floors & walls too!

## 5. Acceptance Criteria (Automated Tests + Studio MCP Visual Verification)
- [ ] `LegoTerrainRules.spec.luau` proves:
  - `LEGO_STUD_MATERIAL_VARIANT == "WildHunterLegoStuds"` and `CARTOON_WATER_MATERIAL_VARIANT == "WildHunterCartoonWater"`.
  - `computeDummyDirtPadTiles(16, -59, 0)` returns **5** strictly non-overlapping tiles (`1` `"Tan"` `14×14` interior + `4` `"Rim"` border strips), total area `324`, span `X ∈ [+7, +25]`, `Z ∈ [-68, -50]`, `topY == 0`, zero pale `"Center"` square.
- [ ] `PenWorldRules.spec.luau` proves `PenWorldRules.shouldConcealDummyVisual` returns `true` ONLY when `upgradePending == true` or `nextSeq > lastSeq`, and `false` for initial save load (`nextSeq == nil` or `nextSeq == lastSeq`), vacate reset, and non-finite inputs.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content sync + `lune`).
- [ ] Studio MCP rebuild & multi-angle visual verification (`screen_capture`):
  1. `MaterialService` contains `WildHunterLegoStuds` & `WildHunterCartoonWater`, and `Workspace/WildHunterLobbyMap` has **0 `Texture` descendants**.
  2. High aerial view looking across ALL 12 plots (specifically checking far `11:00–2:00` plots!) AND rotating the camera to 2+ different angles confirms **ZERO green grass bleed-through / floor overlap on any plot, path, or plaza**, with crisp tinted green/gray/brown 2×2 Lego studs!
  3. Close-up on the player's own occupied plot (Play test / simulated `OwnerUserId` + `setPlotDummyTier(1, 2)`) confirms:
     - The player's own Training Dummy is **clearly visible** dead-center on the brown dirt pad.
     - The cyan `DummyAutoRing` sits cleanly on uniform brown `14×14` dirt with **NO overlapping pale inner square**!
  4. Call `save_place`.
- [ ] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Claude Sonnet 5.5`**
```text
Read docs/tasks/TASK-128.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
1. Implement LegoTerrainRules.luau, PenWorldRules.luau, src/ReplicatedStorage/Core/LegoMaterialUtil.luau, LobbyWhiteboxAdapter.luau, DungeonRuntimeAdapter.luau, PenWorldController.client.luau, scripts/studio/build_lego_lobby.luau, tests/unit/LegoTerrainRules.spec.luau, and tests/unit/PenWorldRules.spec.luau.
2. Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
3. Using Roblox Studio MCP: run `scripts/studio/build_lego_lobby.luau` via `execute_luau` to author MaterialService.WildHunterLegoStuds & WildHunterCartoonWater and rebuild WildHunterLobbyMap with ZERO Texture instances. Verify via `screen_capture` from at least 2 opposite high-aerial angles (including far 11:00-2:00 plots) that (a) green/gray/brown 2x2 Lego studs tint crisply (if MaterialVariant AlphaMode needs adjustment or an alpha-overlay PNG upload, fix and re-verify before proceeding!), (b) ZERO floor overlap/bleed-through occurs at any camera angle, (c) the inner pale square under DummyAutoRing is completely gone (uniform 14x14 brown interior + 2-stud darker rim), and (d) the owned Training Dummy remains visible after a non-upgrade Lv.1->Lv.2+ tier swap. Call `save_place`.
4. Re-run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 7. Result (Cursor, 2026-12-18)
- Changed: `LegoTerrainRules.luau` (variant constants, 5-tile 2-tone pad), `PenWorldRules.luau` (`shouldConcealDummyVisual`), new `Core/LegoMaterialUtil.luau`, `LobbyWhiteboxAdapter.luau`, `DungeonRuntimeAdapter.luau` (volcanic lava stays Neon, no variant), `PenWorldController.client.luau`, `build_lego_lobby.luau`, `LegoTerrainRules.spec.luau`, `PenWorldRules.spec.luau`.
- `verify.ps1`: `PASS 733/733 (82 files)`.
- Studio (place version 86): `MaterialVariant` default `AlphaMode.Opaque` already tints grayscale studs with `Part.Color` (no alpha PNG needed). `MaterialVariant.ColorMap` needs Plugin capability, so runtime code only trusts variants authored in `MaterialService`; re-run `build_lego_lobby.luau` after any texture id change. 0 `Texture` instances in the place. Play test: no bleed-through from south/north/west aerials, uniform 14x14 pad, owned dummy visible after save-load (Lv.4) and after non-upgrade Lv.1 -> Lv.2 swap.
