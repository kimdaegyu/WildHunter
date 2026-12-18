# TASK-123: Lego Floor Contract, Ground-Flush Probe & 1F Lobby Lego Map with Outer Mountains

- **Owner**: Cursor (Implementation + Roblox Studio MCP Build) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Idle | Infra

## 1. Goal (1-2 sentences)
Replace Smooth Terrain in the 1F Lobby with a flat Lego-style 2×2 alternating stud floor (`목표지형1.png`) and an outer low-poly green mountain & rock ring (`목표지형2.png`), while establishing a single pure-Luau walk-plane contract (`WALK_SURFACE_Y = originY`) so players, companions, cages, and Training Dummies never sink into or float above the floor. Hide unoccupied plot dirt/dummy floors together with their plots (`TASK-089`).

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/LegoTerrainRules.luau` *(new pure-Luau module: single walk-plane constants, hex color parser, 2×2 stud/water texture specs, Lobby Lego zone & mountain-ring geometry)*
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` + `src/ReplicatedStorage/Shared/Table/ConstDataSheet.txt` *(add `LegoStudTextureId`, `CartoonWaterTextureId` string constants via `scripts/sync-content.ps1 -TablesOnly`)*
- `src/ServerScriptService/Server/Core/TerrainFloorProbe.luau` *(detect authored Part-based maps via `Workspace.WildHunterLobbyMap` / `AuthoredLegoFloor` attribute in addition to legacy Terrain so Smooth Terrain can be cleared without reviving old whitebox slabs)*
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau` *(style `PlotGround` + `DummyPad` inside `Plot_XX` as thin Lego dirt plates at exact `Top Y = 0.0` so unoccupied plots hide their dirt floors cleanly; skip Terrain-only raycast shifts when Lego map is present; keep invisible safety border walls)*
- `scripts/studio/build_lego_lobby.luau` *(new deterministic Studio script executed once via Roblox Studio MCP `execute_luau` to clear `Workspace.Terrain`, build `Workspace/WildHunterLobbyMap`, and save `WildHunter.rbxl`)*
- `tests/unit/LegoTerrainRules.spec.luau` *(new Lune unit tests)*

### Out of Scope (Do NOT touch)
- Dungeon B1F–B15F map generation, `DungeonDataSheet.xlsx`, `DungeonRuntimeAdapter.luau`, `FieldMobDomain.luau` (handled in `TASK-124`).
- First-join 200×200 Tutorial area and `DataConfig.luau` (handled in `TASK-125`).
- Combat rules, Pen economy, UI controllers, or `WildHunter.csv`.

## 3. Reference Assets (Already Generated)
- Seamless 512×512 2×2 Lego stud checkerboard PNG (neutral grayscale for `Texture.Color3` tinting): `assets/textures/lego_stud_checker_2x2.png`
- Seamless 512×512 cartoon water ripple PNG (neutral grayscale for `Texture.Color3` tinting): `assets/textures/cartoon_water_tile.png`
- During the Studio MCP step, upload both PNGs via Roblox Studio MCP (`upload_image`) — or if upload is unavailable in the active MCP session, leave `LegoStudTextureId` / `CartoonWaterTextureId` empty so the runtime gracefully falls back to `Part.TopSurface = Enum.SurfaceType.Studs` + `Enum.Material.SmoothPlastic` until asset IDs are pasted into `ConstDataSheet.xlsx`.

## 4. Specification & Data Contracts

### 4.1 Pure Ground-Plane & Lego Terrain Contract (`LegoTerrainRules.luau`)
Zero Roblox engine globals (`game`, `workspace`, `Instance`, `Color3`, `Vector3` forbidden).

```luau
export type RgbColor = { r: number, g: number, b: number }

export type PlateElevation = {
	topY: number,
	centerY: number,
	thickness: number,
}

export type LobbyLegoSpec = {
	worldSize: number,             -- 500
	grassTopY: number,             -- originY - 0.08
	grassThickness: number,        -- 1.0
	accentTopY: number,            -- originY (exact walk plane: plaza, paths, plot yard, dummy pad)
	accentThickness: number,       -- 0.2
	plazaRadius: number,           -- 75
	pathWidth: number,             -- 12
	dummyPadRadius: number,        -- 10
	studTileSizeStuds: number,     -- 8 (2x2 texture -> each individual Lego stud tile = 4x4 studs)
	mountainInnerRadius: number,   -- 258 (strictly outside 12-plot back wall radius ~207 & 500x500 edge)
	mountainOuterRadius: number,   -- 355
	colors: {
		grass: RgbColor,           -- (72, 186, 74) bright cartoon green matching 목표지형1.png
		plaza: RgbColor,           -- (182, 178, 168) warm light stone
		path: RgbColor,            -- (170, 165, 152) cobblestone path
		dirt: RgbColor,            -- (188, 138, 88) warm tan Lego dirt matching 목표지형1.png
		dirtRim: RgbColor,         -- (156, 108, 66) stepped border trim
		mountainGrass: RgbColor,   -- (64, 164, 78) green low-poly hills matching 목표지형2.png
		mountainRock: RgbColor,    -- (146, 156, 168) cool rock peaks matching 목표지형2.png
	},
}

-- Constants
LegoTerrainRules.BASE_GRASS_TOP_OFFSET = -0.08   -- 0.08-stud subtle Lego plate lip; zero sinking, zero Z-fighting
LegoTerrainRules.ACCENT_PLATE_TOP_OFFSET = 0.0   -- Exact WALK_SURFACE_Y = originY
LegoTerrainRules.BASE_GRASS_THICKNESS = 1.0
LegoTerrainRules.ACCENT_PLATE_THICKNESS = 0.2
LegoTerrainRules.DEFAULT_STUD_TILE_STUDS = 8
LegoTerrainRules.DEFAULT_WATER_TILE_STUDS = 24

-- Pure functions
function LegoTerrainRules.computePlateElevation(originY: number, isAccentPlate: boolean): PlateElevation
function LegoTerrainRules.parseHexColor(hex: string?, fallback: RgbColor): RgbColor
function LegoTerrainRules.isValidAssetUri(raw: string?): boolean
function LegoTerrainRules.getLobbyLegoSpec(originY: number?): LobbyLegoSpec
```

**Anti-Sinking & Z-Fighting Invariants (Mandatory)**:
1. Every accent plate (Lobby Plaza, Radial Paths, Plot Pen Dirt Floor, Dummy Dirt Pad) MUST have `topY = originY + 0.0`, `thickness = 0.2`, `centerY = originY - 0.1`.
2. The base green grass slab MUST have `topY = originY - 0.08`, `thickness = 1.0`, `centerY = originY - 0.58`.
   - Difference is strictly `0.08` studs: accent plates sit cleanly on top of grass with crisp Lego stepped edges (matching `목표지형1.png`), ZERO Z-fighting (`>= 0.08` gap), and ZERO visible foot sinking for players, companions, or dummies!
3. Every walkable floor `BasePart` MUST have:
   - `Anchored = true`, `CanCollide = true`, **`CanQuery = true`** (required for `BossCutsceneDriver` & raycast checks), `Material = Enum.Material.SmoothPlastic`.
   - Apply a `Texture` (`Face = Enum.NormalId.Top`, `StudsPerTileU = 8`, `StudsPerTileV = 8`, `Color3 = tileColor`) when `LegoStudTextureId` is a valid `rbxassetid://...` URI; otherwise set `TopSurface = Enum.SurfaceType.Studs` so Lego studs are always visible.
4. `parseHexColor` accepts `#RRGGBB` or `RRGGBB` (case-insensitive) and returns `fallback` on `nil`, invalid length, or non-hex input (never throws).

### 4.2 ConstDataSheet Additions (`ConstDataSheet.xlsx`)
Add two string rows and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`:
- `LegoStudTextureId`, value `""` (or `rbxassetid://<id>` once uploaded via MCP), type `string`, desc `2x2 alternating Lego stud checkerboard texture URI`
- `CartoonWaterTextureId`, value `""` (or `rbxassetid://<id>` once uploaded via MCP), type `string`, desc `Seamless stylized cartoon water ripple texture URI`

### 4.3 Authored Part-Map Detection (`TerrainFloorProbe.luau`)
Update `TerrainFloorProbe.hasFloorAt(originY: number): boolean`:
1. First check for an authored Part map at `originY`:
   - If `math.abs(originY) <= 1` and `Workspace:FindFirstChild("WildHunterLobbyMap") ~= nil`, return `true`.
   - Check if any direct child of `Workspace` or `Workspace:FindFirstChild("WildHunterDungeons")` has attribute `AuthoredLegoFloorY` matching `math.abs(attrY - originY) <= 1`; if found, return `true`.
2. Otherwise fall back to the existing `Workspace.Terrain:ReadVoxels` probe so backward compatibility is preserved.
3. Also add `TerrainFloorProbe.hasLegoLobbyMap(): boolean` returning `Workspace:FindFirstChild("WildHunterLobbyMap") ~= nil`.

### 4.4 Lobby Plot Dirt Floor & Unoccupied Slot Hiding (`LobbyWhiteboxAdapter.luau`)
1. In `buildWhiteboxTemplate(...)` & `placePlot(...)`:
   - Keep `PlotGround` as a thin Lego dirt plate (`Size = Vector3.new(side, 0.2, depth)`, `Center Y = -0.1` -> **`Top Y = 0.0`**, `CanCollide = true`, `CanQuery = true`, `Material = Enum.Material.SmoothPlastic`, Color = `LegoTerrainRules.getLobbyLegoSpec(0).colors.dirt`, with 2×2 Lego stud `Texture` or `TopSurface = Enum.SurfaceType.Studs`).
   - Add a stepped Lego dirt pad `DummyDirtPad` under the Training Dummy inside `Plot_XX` (`Size = Vector3.new(18, 0.2, 18)` + optional stepped inner plate `14×0.2×14` or oct/stepped 3-part cross matching `목표지형1.png`'s blocky stepped dirt patch, **`Top Y = 0.0`**, `CanCollide = true`, `CanQuery = true`, `Anchored = true`).
   - **Critical**: When `TerrainFloorProbe.hasLegoLobbyMap()` is `true`:
     - Do **NOT** make `PlotGround` transparent (`Transparency = 0`, `CanCollide = true`, `CanQuery = true`) so occupied plots show their Lego dirt Pen & Dummy floors cleanly, while unoccupied plots parked in `ServerStorage/WildHunterHiddenPlots` (`TASK-089`) hide both their fences AND their dirt floors, leaving clean green Lego grass!
     - Do **NOT** call `alignPlotToTerrain(clone, groundY)` (which only raycasts `Workspace.Terrain` and would shift parts inconsistently). Keep `Plot_XX` locked to `groundY = 0.0` exact plane.
   - Keep the 4 invisible 28-stud `LobbyWallNorth/South/East/West` boundary blockers in `buildPlaza` when `hasTerrainFloor == true` so players cannot climb into the outer mountains.
   - Ensure `PortalPit` (`groundY + 0.04`, thickness `0.08`) sits flush on the Lego plaza without burying players.

### 4.5 Roblox Studio MCP Build Script (`scripts/studio/build_lego_lobby.luau`)
Write a clean, idempotent Luau script (runs via Studio MCP `execute_luau` in one shot):
1. Clear legacy Smooth Terrain in Lobby (`Workspace.Terrain:Clear()` — safe since dungeons move to Part-based maps in `TASK-124`, or clear only Lobby band `Y = [-40, +80]` so Stage 1 stays intact until `TASK-124` completes!). **Clear only `Y ∈ [-40, +80]` in `TASK-123`** so existing B1F stays playable between tickets!
2. Remove any previous `Workspace/WildHunterLobbyMap` and create a fresh `Model` named `WildHunterLobbyMap` (`AuthoredLegoFloorY = 0` attribute):
   - **Base Green Lego Grass (`GrassFloor`)**: Single `520 × 1.0 × 520` anchored Part (`Center = (0, -0.58, 0)` → **`Top Y = -0.08`**), `CanCollide = true`, `CanQuery = true`, bright Lego green + 2×2 Lego stud `Texture` (`StudsPerTileU/V = 8`).
   - **Central Circular Lego Plaza (`CenterPlaza`)**: Stepped blocky Lego circular disc (center cylinder or layered blocky Lego rectangles approximating radius `75` studs with stepped perimeter rim matching `목표지형1.png`), **`Top Y = 0.0`**, `thickness = 0.2`, `CanCollide = true`, `CanQuery = true`, warm stone color + Lego stud `Texture`.
   - **12 Radial Lego Paths (`RadialPath_01..12`)**: Thin `12 × 0.2 × 36` Lego stone strips connecting plaza (`r = 72`) to each plot gate (`r = 106`), **`Top Y = 0.0`**, `CanCollide = true`, `CanQuery = true`.
   - **Outer Mountain Ring (`OuterMountains`, matching `목표지형2.png`)**:
     - Placed cleanly outside radius `258..360` studs (all `Anchored = true`, `CanCollide = false`, `CanQuery = false`, `CastShadow = false` for fast performance).
     - Layered low-poly aesthetic using `WedgePart` / tilted faceted `Part`s / `SpecialMesh` pyramids:
       - Inner tier (`r = 258..295`): vibrant green rolling low-poly hills (`height = 24..55` studs) with scattered dark-green stylized pine/blocky trees.
       - Outer tier (`r = 295..365`): taller grey-blue faceted rocky mountain peaks (`height = 65..135` studs) with subtle snow/light-stone upper caps matching `목표지형2.png`.
     - Total Part count for `WildHunterLobbyMap` MUST stay **under 220 Parts**.
3. Execute `scripts/studio/build_lego_lobby.luau` via Roblox Studio MCP (`execute_luau`), visually verify with `screen_capture` (check top-down & eye-level views of Lobby floor, central plaza, and outer mountains), and call `save_place`.

## 5. Acceptance Criteria (Automated Tests + Studio MCP Build)
- [x] `LegoTerrainRules.spec.luau` proves:
  - `computePlateElevation(0, true)` returns `topY = 0.0`, `thickness = 0.2`, `centerY = -0.1`.
  - `computePlateElevation(0, false)` returns `topY = -0.08`, `thickness = 1.0`, `centerY = -0.58`.
  - Accent top is strictly `0.08` studs above grass top (zero Z-fighting, <= `0.1` studs anti-sinking bound).
  - `parseHexColor` handles `#RRGGBB`, `RRGGBB`, lowercase, and falls back safely on invalid/nil strings.
  - `mountainInnerRadius > 240` (strictly outside 12-plot back wall radius).
- [x] `ConstDataSheet.xlsx` & `ConstDataSheet.txt` include `LegoStudTextureId` and `CartoonWaterTextureId`.
- [x] `Workspace/WildHunterLobbyMap` is built and saved in `WildHunter.rbxl` via Studio MCP (Part count `< 220`, Lobby Smooth Terrain band cleared).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content sync + `lune`).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-123.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
1. Implement LegoTerrainRules.luau, ConstDataSheet.xlsx (+ sync-content.ps1 -TablesOnly), TerrainFloorProbe.luau, LobbyWhiteboxAdapter.luau, scripts/studio/build_lego_lobby.luau, and tests/unit/LegoTerrainRules.spec.luau.
2. Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
3. Using Roblox Studio MCP: upload assets/textures/lego_stud_checker_2x2.png and assets/textures/cartoon_water_tile.png if supported (update ConstDataSheet.xlsx + sync-content.ps1 if IDs are obtained), run scripts/studio/build_lego_lobby.luau via execute_luau, verify via screen_capture that Lobby Lego floor + outer mountains look clean with zero Z-fighting, and save_place.
4. Re-run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 7. Result
- `verify.ps1`: `PASS 697/697 (81 files)`.
- Studio place version `80`. `WildHunterLobbyMap` is 101 parts. Grass top `-0.08`, accent top `0`. Lobby terrain `Y [-40, 80]` is air; B1F voxels at `Y=-500` are still solid.
- Textures: `LegoStudTextureId=rbxassetid://76344608851675`, `CartoonWaterTextureId=rbxassetid://112673744194176`.
- Paths run `r=75..104.5` (width 12) so they meet the plaza and the plot gate without a shared face. The portal pit is 0.08 thick with its bottom 0.08 above the walk plane.
