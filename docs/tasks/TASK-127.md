# TASK-127: Fix Lobby/Dungeon Floor Overlap (Z-Fighting), Center Training Dummy on Dirt Pad & Always Show All 12 Lv.1 Slots

- **Owner**: Cursor (Implementation + Roblox Studio MCP Rebuild & Visual Review) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(default tier: pure-Luau elevation/tile contracts, `ConstDataSheet.xlsx` tuning, deterministic adapter updates, and Studio MCP lobby rebuild)*
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification or Studio MCP `screen_capture` visual review after 1 retry.
- **Status**: DONE
- **Pillar**: Idle | HackAndSlash | BossAction | Infra

## 1. Goal (1-2 sentences)
Eliminate floor overlapping / texture bleed-through in the 1F Lobby (where `GrassFloor` bled through `PlotGround`, `RadialPath`, and `DummyDirtPad` at low camera angles) and Dungeons, center the Training Dummy + auto-train ring squarely on the 18×18 brown `DummyDirtPad` (matching the red circle in `울타리.png`), and keep all 12 Lobby plot slots visible at Lv.1 Fence + Lv.1 Training Dummy even when unoccupied.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/LegoTerrainRules.luau` *(widen floor layer separation for zero Texture depth-bias bleed-through, add `"AccentPath"` dungeon surface tier, add pure `computeLobbyGrassTiles` and non-overlapping 9-tile `computeDummyDirtPadTiles`, update `computeDungeonPropPlacements` ground Y)*
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` + `src/ReplicatedStorage/Shared/Table/ConstDataSheet.txt` *(update `LobbyPlotDummyLateralOffset = 16`, `DummyExitOffsetRightStuds = -14` via `scripts/sync-content.ps1 -TablesOnly`)*
- `scripts/studio/build_lego_lobby.luau` *(replace single 520×520 `GrassFloor` with 5×5 `104×104` grid tiles at `Top Y = -0.30`; remove `Transparency = 0.01` hack on all walkable floors and water; set `RadialPath` to `Top Y = -0.05` extending `r = 73.0..106.0` cleanly under `CenterPlaza` & `PlotGround`; tone down mossy wall brick color)*
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau` *(always parent all 12 plots to `Workspace/WildHunterLobby` with Lv.1 Fence + Lv.1 Dummy even when `OwnerUserId == 0`; hide `PenUpgradeSign`, `DummyUpgradeSign` + `SignBorderFrame`, and `DummyAutoRing` on unoccupied slots; replace stacked 3-plate `DummyDirtPad` with non-overlapping 9-tile `18×18` pad at `(lateral, -dummyOffset)`; remove `dummyPadCenterX` mismatch and sync dummy/anchor/ring/sign/pad X/Z in `placePlot`; thicken `PlotGround` to `0.4` at `Top Y = 0.0` with `Transparency = 0`; raise `PortalName` billboard to `Y = 12`)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(apply 3-tier non-overlapping elevation `Island -0.22 < AccentPath -0.04 < BossArenaPlate 0.0`, remove `Transparency = 0.01` hack on non-volcanic `WaterTile`, extend tutorial `SouthApproach` `startZ` by 2 studs under `BossArenaPlate` to close curved seam, tone down mossy wall brick color to `RGB(92, 134, 102)`)*
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau` *(update fallback constants for `LobbyPlotDummyLateralOffset` `12 -> 16` and `DummyExitOffsetRightStuds` `-10 -> -14`)*
- `tests/unit/LegoTerrainRules.spec.luau` *(update elevation assertions + add tests for 5×5 lobby grass grid, non-overlapping 9-tile `DummyDirtPad`, and 3-tier dungeon surface separation)*
- `tests/unit/LobbyLayoutRules.spec.luau` *(add test verifying `ConstDataSheet.txt` `LobbyPlotDummyLateralOffset == 16` and `DummyExitOffsetRightStuds == -14` yield spawn local X == `+2`)*

### Out of Scope (Do NOT touch)
- Combat formulas, Boss AI / patterns, Pen income / hatch economy, `DataConfig.luau`, `WildHunter.csv`, HUD ScreenGuis, `LobbyDummySignHeightY` (`12.5`), or `Env_*` Blender prefabs.
- Do NOT re-introduce `Transparency = 0.01` on any walkable floor Part (`GrassFloor`, `CenterPlaza`, `RadialPath`, `PlotGround`, `DummyDirtPad`, `BossArenaPlate`, `Bridge`, `StartPlaza`, `Island`).

## 3. Reference (Root Causes Diagnosed from Screenshots)
1. **Lobby Floor Overlap (`울타리.png`)**:
   - `GrassFloor` (`520×520`, `Top Y = -0.10`) sat only `0.10` studs below `PlotGround` (`Top Y = 0.0`) with `Transparency = 0`, causing Roblox's slope-scaled `Texture` depth bias on the huge single slab to draw green grass over 75% of the interior of `PlotGround` at low/oblique camera angles.
   - `CenterPlaza` & `RadialPath` used a `Transparency = 0.01` hack, pushing them into Roblox's transparent pass where back-to-front sorting clipped `RadialPath` ends against `GrassFloor` and left curved seams at `r = 75` and `r = 104.5`.
   - `DummyDirtPad` stacked 3 overlapping plates at `-0.06`, `-0.02`, `0.0` (`0.02..0.04` stud gaps) and overlapped `PlotGround` along `Z ∈ [-50, -49]`.
2. **Training Dummy Misalignment (`울타리.png` red circle)**:
   - `ConstDataSheet` had `LobbyPlotDummyLateralOffset = 12`, while `LobbyWhiteboxAdapter.dummyPadCenterX(12)` pushed ONLY `DummyDirtPad` to `X = 17` — leaving `TrainingDummy`, `DummyAnchor`, `DummyAutoRing`, and `DummyUpgradeSign` at `X = 12` (the right edge of the dirt pad, with the cyan ring spilling onto the gray path).
3. **Empty Slots Hidden**:
   - `LobbyWhiteboxAdapter` parked unoccupied plots (`OwnerUserId == 0`) in `ServerStorage/WildHunterHiddenPlots`.
4. **Dungeon Polish**:
   - Dungeon `Island` (`-0.08`) vs `Accent` (`0.0`) had only `0.08` studs of separation, and mossy wall bricks (`RGB(76, 172, 72)`) closely matched grass (`RGB(73, 186, 78)`), creating the optical illusion of a hole in the perimeter wall.

## 4. Specification & Data Contracts

### 4.1 Pure Floor Layer & Non-Overlapping Tile Rules (`LegoTerrainRules.luau`)
Zero Roblox engine globals.

```luau
export type GridTile2D = {
	name: string,
	centerX: number,
	centerZ: number,
	sizeX: number,
	sizeZ: number,
}

export type DummyPadTile = {
	name: string,
	kind: "Center" | "Tan" | "Rim",
	centerX: number,
	centerY: number,
	centerZ: number,
	sizeX: number,
	sizeY: number,
	sizeZ: number,
	topY: number,
}

export type DungeonSurfaceKind = "Island" | "AccentPath" | "Accent" | "Water"

-- Updated elevation constants (zero Z-fighting & zero Texture depth-bias bleed-through)
LegoTerrainRules.LOBBY_GRASS_TOP_OFFSET = -0.30
LegoTerrainRules.LOBBY_PATH_TOP_OFFSET = -0.05
LegoTerrainRules.LOBBY_PATH_THICKNESS = 0.35
LegoTerrainRules.LOBBY_ACCENT_TOP_OFFSET = 0.0
LegoTerrainRules.LOBBY_ACCENT_THICKNESS = 0.40

LegoTerrainRules.BASE_GRASS_TOP_OFFSET = -0.22       -- Dungeon/default island top (0.22 below Accent)
LegoTerrainRules.ACCENT_PATH_TOP_OFFSET = -0.04      -- Bridges, StartPlaza, Tutorial SouthApproach/SpawnPad
LegoTerrainRules.ACCENT_PLATE_TOP_OFFSET = 0.0       -- Exact WALK_SURFACE_Y = originY (BossArenaPlate, PlotGround, Plaza)
LegoTerrainRules.BASE_GRASS_THICKNESS = 1.0
LegoTerrainRules.ACCENT_PLATE_THICKNESS = 0.40

function LegoTerrainRules.computeLobbyGrassTiles(worldSize: number?, gridCount: number?): { GridTile2D }
function LegoTerrainRules.computeDummyDirtPadTiles(
	centerX: number,
	centerZ: number,
	originY: number?
): { DummyPadTile }
```

**Exact Formulas & Invariants**:
1. **`getLobbyLegoSpec(originY)`**:
   - `worldSize = 520`, `grassTopY = origin - 0.30`, `grassThickness = 2.6` (bottom `-2.90` dips cleanly below water `-2.2`).
   - `accentTopY = origin`, `accentThickness = 0.40`.
   - `dummyPadRadius = 9` (overall `18 × 18` square matching left front fence span `X ∈ [+7, +25]` and meeting `PlotGround` at `Z = -50` with 0 overlap).
2. **`computePlateElevation(originY, isAccentPlate)`**:
   - `isAccentPlate == true`: `topY = origin`, `thickness = 0.40`, `centerY = origin - 0.20`.
   - `isAccentPlate == false`: `topY = origin - 0.22`, `thickness = 1.0`, `centerY = origin - 0.72`.
3. **`dungeonSurface(originY, kind)`**:
   - `"Accent"` (`BossArenaPlate`): `topY = origin`, `thickness = 0.40`, `centerY = origin - 0.20`.
   - `"AccentPath"` (`StartPlaza`, `Bridge`, tutorial `SouthApproach`, `TutorialSpawnPad`): `topY = origin - 0.04`, `thickness = 0.36`, `centerY = origin - 0.22`.
   - `"Island"` (`CenterLane`, `LeftLane`, `RightLane`, `TutorialGrass`): `topY = origin - 0.22`, `thickness = 2.60`, `centerY = origin - 1.52` (bottom `-2.82 < -2.2` water).
   - `"Water"`: `topY = origin - 2.2`, `thickness = 0.50`, `centerY = origin - 2.45`.
   - Update `computeDungeonPropPlacements`: set `prop.y = map.originY + LegoTerrainRules.BASE_GRASS_TOP_OFFSET` (`originY - 0.22`) so trees/boulders sit flush on the lowered `Island` slab!
4. **`computeLobbyGrassTiles(520, 5)`**:
   - Splits `520 × 520` into a `5 × 5` grid of `25` tiles (`sizeX = 104, sizeZ = 104`, centers `{-208, -104, 0, 104, 208}`).
   - `104 % 4 == 0`, so every tile seam aligns on an exact `StudsPerTile = 4` boundary with zero texture offset.
5. **`computeDummyDirtPadTiles(centerX, centerZ, originY)`**:
   - Emits **9 strictly non-overlapping** `DummyPadTile`s covering `[centerX - 9, centerX + 9] × [centerZ - 9, centerZ + 9]` (`18 × 18`, total area `324`), all flush at `topY = originY`, `sizeY = 0.40`, `centerY = originY - 0.20`:
     - `PadCenter` (`"Center"`): `size = (10, 0.40, 10)` at `(centerX, centerZ)`
     - `PadTanN` / `PadTanS` (`"Tan"`): `size = (14, 0.40, 2)` at `(centerX, centerZ - 6)` / `(centerX, centerZ + 6)`
     - `PadTanW` / `PadTanE` (`"Tan"`): `size = (2, 0.40, 10)` at `(centerX - 6, centerZ)` / `(centerX + 6, centerZ)`
     - `PadRimN` / `PadRimS` (`"Rim"`): `size = (18, 0.40, 2)` at `(centerX, centerZ - 8)` / `(centerX, centerZ + 8)`
     - `PadRimW` / `PadRimE` (`"Rim"`): `size = (2, 0.40, 14)` at `(centerX - 8, centerZ)` / `(centerX + 8, centerZ)`

### 4.2 ConstDataSheet Tuning (`ConstDataSheet.xlsx` + `scripts/sync-content.ps1 -TablesOnly`)
- `LobbyPlotDummyLateralOffset`: `12` → **`16`** (exact center of the 18-stud front-left fence span `X ∈ [+7, +25]`).
- `DummyExitOffsetRightStuds`: `-10` → **`-14`** (keeps spawn & training exit at local `X = 16 + (-14) = +2`, directly on the front gate path!).
- Also update fallback literals in `IdleLoopAdapter.luau` (`2604`: `16`, `2619`: `-14`).

### 4.3 Lobby Map Rebuild (`scripts/studio/build_lego_lobby.luau`)
1. **Remove `Transparency = 0.01` hack**: Every walkable floor (`GrassFloor_*`, `CenterPlaza`, `RadialPath_*`) and `WaterTile` MUST have `Transparency = 0`!
2. **`GrassFloor` 5×5 Grid**: Build 25 tiles from `LegoTerrainRules.computeLobbyGrassTiles(spec.worldSize, 5)` at `Top Y = spec.grassTopY` (`-0.30`), `thickness = spec.grassThickness` (`2.6`), `CanCollide = true, CanQuery = true`.
3. **`CenterPlaza`**: Cylinder `Top Y = 0.0`, `thickness = 0.40`, `radius = 75`, `Transparency = 0`.
4. **`RadialPath_01..12`**:
   - Set `PATH_INNER = 73.0` (`2` studs inside `CenterPlaza` to close curved cylinder chord gaps) and `PATH_OUTER = 106.0` (`1` stud inside `PlotGround` front edge `105.0`).
   - Set `Top Y = rules.LOBBY_PATH_TOP_OFFSET` (`-0.05`), `thickness = rules.LOBBY_PATH_THICKNESS` (`0.35`, `Center Y = -0.225`), `Transparency = 0`.
   - Result: clean 3-step stack `Grass (-0.30) < RadialPath (-0.05) < CenterPlaza & PlotGround (0.00)` — zero gaps, zero Z-fighting!
5. **Mossy Perimeter Wall Brick Color**: Change `buildSide` `i % 5 == 0` cap color from bright grass green `RGB(76, 172, 72)` to muted mossy stone `Color3.fromRGB(92, 134, 102)`.

### 4.4 Lobby Plot Visibility, Dummy Centering & Floor Grounding (`LobbyWhiteboxAdapter.luau`)
1. **Always Show All 12 Slots at Lv.1**:
   - In `placePlot(...)`: set `clone.Parent = folder` (directly in `Workspace/WildHunterLobby`, NOT `hiddenPlotsFolder`).
   - In `setPlotOwner(slotIndex, userId, displayName)`: keep `plot.Parent = lobby` even when `ownerId == 0` (do NOT move back to `hiddenPlotsFolder`). Keep `setPlotPenTier(slotIndex, 1, nil)` and `setPlotDummyTier(slotIndex, 1)` on release so vacated slots cleanly reset to Lv.1 Fence + Lv.1 Training Dummy.
   - Add helper `setPlotInteractiveVisualsVisible(plot: Model, occupied: boolean)`:
     - Controls visibility of `PenUpgradeSign` (+ all BaseParts inside its `SignBorderFrame`), `DummyUpgradeSign` (+ all BaseParts inside its `SignBorderFrame`), and `DummyAutoRing`.
     - When `occupied == false` (`OwnerUserId == 0`): set `Transparency = 1` on those parts (so empty Lv.1 slots show clean fence + Lv.1 dummy + dirt pad without blank black signboards or blue rings).
     - When `occupied == true` (`OwnerUserId > 0`): restore `Transparency = 0` on signboards & border frames, and `Transparency = 0.72` on `DummyAutoRing`.
     - Call `setPlotInteractiveVisualsVisible(plot, ownerId > 0)` at the end of `placePlot` (`false`), inside `setPlotOwner`, and after `applySignboard3DFrame` (reading `plot:GetAttribute("OwnerUserId")`).
2. **Center Training Dummy & Dirt Pad on Single SSOT `(lateral, -dummyOffset)`**:
   - Remove `dummyPadCenterX(lateral)` clamping! Use `lateral` (`16`) directly for `DummyDirtPad`, `TrainingDummy`, `DummyAnchor`, `DummyAutoRing`, and `DummyUpgradeSign`.
   - Update `ensureDummyDirtPad(model, lateral, dummyOffset, textureId)` to build the 9 non-overlapping tiles from `LegoTerrainRules.computeDummyDirtPadTiles(lateral, -dummyOffset, 0)` with colors: `"Center" = RGB(231, 191, 131)`, `"Tan" = spec.colors.dirt`, `"Rim" = spec.colors.dirtRim`, `Transparency = 0`, `applyLegoWalkSurface(part, textureId)`.
   - In `placePlot(...)` (BEFORE `clone:PivotTo(...)`), explicitly re-center any template-cloned dummy parts to local `(lateral, -config.dummyOffset)` so even a cached `ServerStorage/Prefabs/PlayerPlotTemplate` cannot leave the dummy at old `X = 12`:
     - Update `ground:FindFirstChild("DummyAnchor")` to `Vector3.new(lateral, ground.Size.Y * 0.5, -config.dummyOffset)`.
     - Update `DummyAutoRing` CFrame to `CFrame.new(lateral, 0.04, -config.dummyOffset) * CFrame.Angles(0, 0, math.rad(90))`.
     - Update `DummyUpgradeSign` CFrame to `CFrame.new(lateral, dummySignHeightY, -config.dummyOffset)`.
     - Shift `TrainingDummy` (`HumanoidRootPart` + `Post` + rigid limbs if any) horizontally so `HumanoidRootPart.Position` X/Z equals `(lateral, -config.dummyOffset)`.
3. **`PlotGround` & `PortalName`**:
   - `PlotGround` uses `plate = LegoTerrainRules.computePlateElevation(0, true)` (`Top Y = 0.0`, `thickness = 0.40`, `Transparency = 0`).
   - Raise `PortalName` billboard in `buildPortal` from `Vector3.new(0, 6, 0)` to `Vector3.new(0, 12, 0)` so it sits cleanly above the 6 pillars of `Env_PortalAltar`.

### 4.5 Dungeon Floor Tier Separation (`DungeonRuntimeAdapter.luau`)
1. In `Present.tileFace`: do NOT set `part.Transparency = math.max(0.01, part.Transparency)` on water (keep `Transparency = 0` for non-volcanic water; Volcanic lava keeps `Neon + 0.35`).
2. In `Present.buildLegoIsland`:
   - `CenterLane`, `LeftLane`, `RightLane` → `LegoTerrainRules.dungeonSurface(originY, "Island")` (`Top Y = originY - 0.22`).
   - `StartPlaza`, `Bridge` → `LegoTerrainRules.dungeonSurface(originY, "AccentPath")` (`Top Y = originY - 0.04`).
   - `BossArenaPlate` → `LegoTerrainRules.dungeonSurface(originY, "Accent")` (`Top Y = originY`).
3. In `Present.buildTutorialLegoMap`:
   - `TutorialGrass` → `"Island"` (`Top Y = originY - 0.22`).
   - `SouthApproach` & `TutorialSpawnPad` → `"AccentPath"` (`Top Y = originY - 0.04`), with `startZ = layout.bossGatePos.z - 2` so the path tucks cleanly beneath the curved `BossArenaPlate` edge.
   - `BossArenaPlate` → `"Accent"` (`Top Y = originY`).
4. In `Present.buildCoast`: change mossy wall brick color (`palette.green and segment % 5 == 0`) from `Color3.fromRGB(76, 172, 72)` to `Color3.fromRGB(92, 134, 102)` so it clearly reads as mossy masonry rather than grass bleeding through the wall.

## 5. Acceptance Criteria (Automated Tests + Studio MCP Visual Verification)
- [ ] `LegoTerrainRules.spec.luau` proves:
  - Lobby 3-tier vertical gaps: `accentTopY - pathTopY == 0.05`, `pathTopY - grassTopY == 0.25`, `accentTopY - grassTopY == 0.30`.
  - Dungeon 3-tier vertical gaps: `Accent (0.0) > AccentPath (-0.04) > Island (-0.22) > Water (-2.2)`, and `Island` bottom dips below `-2.2`.
  - `computeLobbyGrassTiles(520, 5)` returns 25 non-overlapping `104×104` tiles (`104 % 4 == 0`) covering `[-260, +260]²`.
  - `computeDummyDirtPadTiles(16, -59, 0)` returns 9 strictly non-overlapping tiles at `topY == 0`, exact total area `324` (`18×18`), spanning `X ∈ [+7, +25]` (1 stud clear of `RadialPath` `[-6, +6]`) and `Z ∈ [-68, -50]` (0 overlap with `PlotGround` `Z ∈ [-50, +50]`).
  - `computeDungeonPropPlacements` returns `prop.y == map.originY - 0.22`.
- [ ] `LobbyLayoutRules.spec.luau` proves `ConstDataSheet.txt` has `LobbyPlotDummyLateralOffset == 16` and `DummyExitOffsetRightStuds == -14`, placing dummy center at local `X = +16` and lobby spawn at local `X = +2`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content sync + `lune`).
- [ ] Studio MCP rebuild & visual check:
  1. Run `scripts/studio/build_lego_lobby.luau` via `execute_luau` and verify `WildHunterLobbyMap` uses 25 `GrassFloor` tiles and `Transparency == 0` on all walkable floors.
  2. Verify via `screen_capture` (aerial + low-angle close-up on a plot fence & dummy) that:
     - ZERO green grass bleed-through inside `PlotGround` or on `RadialPath` / `CenterPlaza` / `DummyDirtPad`.
     - Training Dummy & cyan ring sit dead-center on the 18×18 brown `DummyDirtPad`.
     - All 12 slots show Lv.1 Fence + Lv.1 Training Dummy even with 1 player (empty slots have no black signboards / cyan ring / avatar).
  3. Call `save_place`.
- [ ] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
## 7. Result
`verify.ps1` PASS 731/731 (82 files). Studio place version 85. Lobby map has 25 opaque `GrassFloor` tiles. Play test showed 12 Lv.1 fences and dummies; the owned slot’s dummy, anchor, and ring share local `(16, -59)` on a 9-tile pad, and empty slots hide the signs and cyan ring. Grass did not bleed through the plaza, radial paths, or dirt pads at a low camera angle.

> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-127.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
1. Update ConstDataSheet.xlsx (`LobbyPlotDummyLateralOffset = 16`, `DummyExitOffsetRightStuds = -14`) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
2. Implement LegoTerrainRules.luau, LobbyWhiteboxAdapter.luau, DungeonRuntimeAdapter.luau, IdleLoopAdapter.luau, scripts/studio/build_lego_lobby.luau, tests/unit/LegoTerrainRules.spec.luau, and tests/unit/LobbyLayoutRules.spec.luau.
3. Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
4. Using Roblox Studio MCP: run `scripts/studio/build_lego_lobby.luau` via `execute_luau`, inspect the rebuilt Lobby (aerial + low-angle close-up on a plot + Play test if available) via `screen_capture` to confirm zero floor Z-fighting/bleed-through, Training Dummy dead-center on the 18×18 brown pad, and all 12 slots visible with Lv.1 fence + Lv.1 dummy, then call `save_place`.
5. Re-run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
