# TASK-050: Anti-Z-Fighting Floor Layers, 1F/Dungeon 500×500 Flat Terrain Auto-Detection, Per-Floor Atmosphere Presets, and Studio Terrain Generator

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(pure-Luau elevation/biome contracts, 35-line ReadVoxels probe, adapter floor toggles, lightweight Lighting client script, and Studio Command Bar generator are all fully specified below)*
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE
- **Pillar**: Infra / Idle / HackAndSlash / BossAction (Phase 4.9 — Environment Polish & Terrain Readiness)

## 1. Goal (1-2 sentences)
Eliminate all coplanar floor Z-fighting in both 1F Lobby and B1F–B15F whitebox floors via a strictly monotonic floor-layer elevation contract, automatically detect authored `500×500` flat Smooth Terrain per floor (hiding overlapping whitebox floor slabs while preserving all gameplay anchors/colliders), add client-side per-floor `Atmosphere`/`Lighting` presets (Lobby + 5 dungeon biomes), and provide a ready-to-paste Studio Command Bar generator script (`scripts/studio/generate_flat_terrain.luau`).

## 2. Scope & Files
### Create — Pure Rules & Unit Tests (`--!strict`, ZERO Roblox globals)
- `src/ReplicatedStorage/Shared/Rules/EnvironmentRules.luau`
- `tests/unit/EnvironmentRules.spec.luau`

### Create — Server Core, Client Controller, & Studio Utility
- `src/ServerScriptService/Server/Core/TerrainFloorProbe.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/EnvironmentController.client.luau`
- `scripts/studio/generate_flat_terrain.luau` *(Roblox Studio Command Bar script; StyLua-clean, NOT under `src/`)*

### Modify — Server Adapters
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`

### Out of Scope (Do NOT touch)
- Excel data sheets (`src/ReplicatedStorage/Shared/Table/*.xlsx` / `.txt`), `src/localization/WildHunter.csv`, `default.project.json`.
- `DungeonLayoutRules.luau`, `LobbyLayoutRules.luau`, `FieldMobDomain.luau`, `BossPoseRules.luau`, `PrefabRegistry.luau`, `CombatController.client.luau`, `FieldMobController.client.luau`, `DungeonHudController.client.luau`, `IdleHudController.client.luau`.

## 3. Specification & Data Contracts

### 3.1 Pure `EnvironmentRules.luau` (100% Pure Luau — ZERO Roblox Globals)
Create `src/ReplicatedStorage/Shared/Rules/EnvironmentRules.luau`:

```luau
--!strict
export type BiomeId = "Lobby" | "ForestCavern" | "MossyMire" | "SunlitCanyon" | "VolcanicDepths" | "FrostAbyss"

export type ColorRgb = { r: number, g: number, b: number }

export type BiomeTerrainMaterials = {
	primary: string,
	path: string,
	arena: string,
	accent: string,
}

export type AtmospherePreset = {
	biomeId: BiomeId,
	clockTime: number,
	brightness: number,
	ambient: ColorRgb,
	outdoorAmbient: ColorRgb,
	density: number,
	offset: number,
	color: ColorRgb,
	decay: ColorRgb,
	glare: number,
	haze: number,
	sunRaysIntensity: number,
	sunRaysSpread: number,
	terrainMaterials: BiomeTerrainMaterials,
}

export type TerrainSlabBox = {
	topY: number,
	centerY: number,
	sizeX: number,
	sizeY: number,
	sizeZ: number,
}
```

Export constants:
- `EnvironmentRules.TERRAIN_VOXEL_SIZE = 4`
- `EnvironmentRules.TERRAIN_SLAB_THICKNESS = 8`
- `EnvironmentRules.DEFAULT_WORLD_SIZE = 500`
- `EnvironmentRules.LOBBY_FLOOR_LAYERS`:
  - `plazaTopOffset = -0.04` *(sits strictly below `PlotGround` top `0.00` — zero Z-fighting while keeping `PlotGround` attachments at exact `Y = 0`!)*
  - `plazaThickness = 1.0`
  - `plotGroundTopOffset = 0.0`
  - `plotGroundThickness = 1.0`
- `EnvironmentRules.DUNGEON_FLOOR_LAYERS` *(strictly ascending top-surface offsets above `originY` — zero coplanar overlap!)*:
  - `deckTopOffset = 0.0` (`deckThickness = 2.0`)
  - `fieldHuntTopOffset = 0.04` (`fieldHuntThickness = 0.04`)
  - `guidePathTopOffset = 0.08` (`guidePathThickness = 0.04`)
  - `bossArenaTopOffset = 0.10` (`bossArenaThickness = 0.04`)
  - `safePadTopOffset = 0.12` (`safePadThickness = 0.04` — used by `WarpSafePad` & `BossEntrancePad`, strictly above `GuidePath` `+0.08`!)
  - `telegraphBaseTopOffset = 0.18` (`telegraphBaseThickness = 0.06` — strictly above `BossArenaPlate` `+0.10` and Terrain `0.00`!)
  - `telegraphFillTopOffset = 0.24` (`telegraphFillThickness = 0.06` — strictly above `TelegraphBase` `+0.18`!)

Export pure functions:
1. `EnvironmentRules.computeSlabCenterY(originY: number, topOffset: number, thickness: number): number`
   - Returns `originY + topOffset - thickness * 0.5`.
   - Guards non-finite inputs by substituting `0` (for `originY`/`topOffset`) or `math.max(0, thickness)`.
2. `EnvironmentRules.computeTerrainSlabBox(originY: number, sizeStuds: number?, thicknessStuds: number?): TerrainSlabBox`
   - Snaps `topY` to the nearest 4-stud Terrain voxel boundary: `math.floor(safeOriginY / 4 + 0.5) * 4`.
   - Snaps `sizeX = sizeZ = math.max(4, math.ceil(safeSize / 4) * 4)` (defaults to `500`).
   - Snaps `sizeY = math.max(4, math.ceil(safeThickness / 4) * 4)` (defaults to `8`).
   - `centerY = topY - sizeY * 0.5` (e.g., `originY = 0` -> `topY = 0, centerY = -4, size = 500x8x500`; `originY = -500` -> `topY = -500, centerY = -504`).
3. `EnvironmentRules.hasAuthoredTerrainFloor(solidSampleCount: number, totalSampleCount: number): boolean`
   - Returns `false` if either input is non-finite or `totalSampleCount <= 0` or `solidSampleCount <= 0`.
   - Returns `solidSampleCount >= math.ceil(totalSampleCount * 0.6)` (for 5 probe points, requires `>= 3` solid Terrain samples).
4. `EnvironmentRules.resolveBiomeId(activeFloor: number?): BiomeId`
   - `nil`, non-finite, or `<= 0` -> `"Lobby"`
   - `1..3` -> `"ForestCavern"`
   - `4..6` -> `"MossyMire"`
   - `7..9` -> `"SunlitCanyon"`
   - `10..12` -> `"VolcanicDepths"`
   - `>= 13` -> `"FrostAbyss"`
5. `EnvironmentRules.getAtmospherePreset(activeFloor: number?): AtmospherePreset`
   - Returns a fresh defensive copy (never mutates internal tables!) for `resolveBiomeId(activeFloor)`:
     - **`Lobby`**: bright stylized sunlit grassland (`clockTime = 14.2`, `brightness = 2.6`, `ambient = {112, 126, 148}`, `outdoorAmbient = {138, 154, 174}`, `density = 0.24`, `offset = 0.15`, `color = {184, 218, 248}`, `decay = {112, 152, 206}`, `glare = 0.35`, `haze = 1.6`, `sunRaysIntensity = 0.08`, `sunRaysSpread = 0.85`, `terrainMaterials = { primary = "Grass", path = "Ground", arena = "Ground", accent = "Rock" }`).
     - **`ForestCavern` (B1F–B3F)**: crisp forest-glade dungeon (`clockTime = 13.5`, `brightness = 2.1`, `ambient = {92, 112, 108}`, `outdoorAmbient = {118, 138, 136}`, `density = 0.30`, `offset = 0.12`, `color = {152, 198, 206}`, `decay = {86, 124, 146}`, `glare = 0.25`, `haze = 1.8`, `sunRaysIntensity = 0.06`, `sunRaysSpread = 0.8`, `terrainMaterials = { primary = "Grass", path = "Ground", arena = "Rock", accent = "LeafyGrass" }`).
     - **`MossyMire` (B4F–B6F)**: misty emerald swamp (`clockTime = 16.0`, `brightness = 1.75`, `ambient = {74, 98, 88}`, `outdoorAmbient = {96, 122, 110}`, `density = 0.36`, `offset = 0.1`, `color = {126, 176, 156}`, `decay = {64, 104, 92}`, `glare = 0.15`, `haze = 2.1`, `sunRaysIntensity = 0.04`, `sunRaysSpread = 0.7`, `terrainMaterials = { primary = "LeafyGrass", path = "Mud", arena = "Limestone", accent = "Rock" }`).
     - **`SunlitCanyon` (B7F–B9F)**: warm sandstone gorge (`clockTime = 16.8`, `brightness = 2.3`, `ambient = {122, 104, 84}`, `outdoorAmbient = {158, 132, 104}`, `density = 0.28`, `offset = 0.15`, `color = {234, 196, 148}`, `decay = {168, 118, 76}`, `glare = 0.4`, `haze = 1.7`, `sunRaysIntensity = 0.08`, `sunRaysSpread = 0.9`, `terrainMaterials = { primary = "Sand", path = "Sandstone", arena = "Pavement", accent = "Rock" }`).
     - **`VolcanicDepths` (B10F–B12F)**: ember basalt forge (`clockTime = 18.2`, `brightness = 1.6`, `ambient = {110, 68, 56}`, `outdoorAmbient = {138, 86, 68}`, `density = 0.38`, `offset = 0.08`, `color = {216, 118, 78}`, `decay = {128, 48, 36}`, `glare = 0.3`, `haze = 2.2`, `sunRaysIntensity = 0.05`, `sunRaysSpread = 0.75`, `terrainMaterials = { primary = "Basalt", path = "Asphalt", arena = "CrackedLava", accent = "Rock" }`).
     - **`FrostAbyss` (B13F–B15F)**: glacial indigo abyss (`clockTime = 20.5`, `brightness = 1.85`, `ambient = {86, 108, 148}`, `outdoorAmbient = {112, 142, 188}`, `density = 0.34`, `offset = 0.12`, `color = {148, 196, 242}`, `decay = {68, 102, 168}`, `glare = 0.28`, `haze = 2.0`, `sunRaysIntensity = 0.05`, `sunRaysSpread = 0.8`, `terrainMaterials = { primary = "Snow", path = "Ice", arena = "Glacier", accent = "Slate" }`).

### 3.2 Server Terrain Floor Probe (`TerrainFloorProbe.luau`)
Create `src/ServerScriptService/Server/Core/TerrainFloorProbe.luau`:
- Export `TerrainFloorProbe.hasFloorAt(originY: number): boolean`:
  - Uses `Workspace.Terrain` (`ReadVoxels` at resolution `4`) to probe 5 XZ sample points: `(0, 0)`, `(-120, 0)`, `(120, 0)`, `(0, -110)`, `(0, 110)`.
  - For each point, builds a 4×4×4 grid-aligned `Region3` directly beneath `topY` (`min = (gx, topY - 4, gz)`, `max = (gx + 4, topY, gz + 4)`, where `topY = EnvironmentRules.computeTerrainSlabBox(originY).topY`), reads `materials, occupancies = terrain:ReadVoxels(region, 4)` inside `pcall`, and counts the sample as solid iff `materials[1][1][1] ~= Enum.Material.Air and materials[1][1][1] ~= Enum.Material.Water and occupancies[1][1][1] >= 0.5`.
  - Returns `EnvironmentRules.hasAuthoredTerrainFloor(solidCount, #SAMPLE_POINTS)`.

### 3.3 1F Lobby Anti-Z-Fighting & 500×500 Terrain Support (`LobbyWhiteboxAdapter.luau`)
In `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`:
- Require `EnvironmentRules` and `TerrainFloorProbe`.
- In `LobbyWhiteboxAdapter.init()`:
  - Compute `local hasTerrainFloor = TerrainFloorProbe.hasFloorAt(config.groundY or 0)`.
  - Store `folder:SetAttribute("HasTerrainFloor", hasTerrainFloor)`.
  - In `buildPlaza(folder, config, hasTerrainFloor)`:
    - If `hasTerrainFloor`:
      - Do NOT create the opaque circular `Lobby_Plaza` part (the `500×500` Terrain floor is the visible ground!).
      - Instead create 4 invisible anchored perimeter boundary walls (`LobbyWallNorth/South/East/West`, `Transparency = 1`, `CanCollide = true`, `CanQuery = false`, `CanTouch = false`, height `28`, thickness `4`) around `±250` (`EnvironmentRules.DEFAULT_WORLD_SIZE * 0.5`) so players stay cleanly inside the `500×500` Terrain bounds.
    - If `not hasTerrainFloor` (whitebox mode):
      - Keep `Lobby_Plaza` cylinder, but place its center Y using `EnvironmentRules.computeSlabCenterY(groundY, EnvironmentRules.LOBBY_FLOOR_LAYERS.plazaTopOffset, EnvironmentRules.LOBBY_FLOOR_LAYERS.plazaThickness)` (`groundY - 0.54`, top at `groundY - 0.04`) so it NEVER Z-fights with `PlotGround` (top at `groundY`)!
  - In `placePlot(...)`:
    - When `hasTerrainFloor == true` and `ground` (`PlotGround`) is found on the cloned plot:
      - Set `ground.Transparency = 1`, `ground.CanCollide = false`, `ground.CastShadow = false` (keep `PlotGround` alive as the invisible anchor part so `FenceMount`, `PenBoundsMin`, `PenBoundsMax`, `DummyAnchor`, `OwnerAvatarAnchor`, and `PrimaryPart` continue working unchanged!).

### 3.4 Dungeon Anti-Z-Fighting & 500×500 Terrain Support (`DungeonRuntimeAdapter.luau`)
In `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`:
- Require `EnvironmentRules` and `TerrainFloorProbe`.
- Use `EnvironmentRules.DUNGEON_FLOOR_LAYERS` + `EnvironmentRules.computeSlabCenterY(...)` for ALL floor and telegraph elevations:
  - `TelegraphBase`: `y = EnvironmentRules.computeSlabCenterY(floorY, L.telegraphBaseTopOffset, L.telegraphBaseThickness)`, thickness = `L.telegraphBaseThickness` (`0.06`, top `+0.18`).
  - `TelegraphFill`: `y = EnvironmentRules.computeSlabCenterY(floorY, L.telegraphFillTopOffset, L.telegraphFillThickness)`, thickness = `L.telegraphFillThickness` (`0.06`, top `+0.24`).
- In `buildFloor(floorNumber)` and `buildZoneLandmarks(visual, hasTerrainFloor)`:
  - Compute `local hasTerrainFloor = TerrainFloorProbe.hasFloorAt(layout.originY)` and set `model:SetAttribute("HasTerrainFloor", hasTerrainFloor)`.
  - **`Deck`**:
    - If `hasTerrainFloor`: create `Deck` as an invisible safety catcher (`Transparency = 1`, `CanCollide = true`, `CanQuery = false`, `CanTouch = false`) sitting slightly below Terrain at `layout.originY - 2.0` (thickness `2`) so StreamingEnabled can never drop players while Terrain renders cleanly with zero Z-fighting.
    - If `not hasTerrainFloor`: keep `Deck` visible at `EnvironmentRules.computeSlabCenterY(layout.originY, L.deckTopOffset, L.deckThickness)`.
  - **Outer walls (`WallNorth/South/East/West`)**:
    - If `hasTerrainFloor`: set `Transparency = 1`, `CastShadow = false`, `CanCollide = true` (invisible boundary so authored outer cliffs/trees around `±250` are visible!).
    - If `not hasTerrainFloor`: keep existing visible whitebox walls.
  - **Floor Slabs (`FieldHuntSlab`, `GuidePath`, `WarpSafePad`, `BossEntrancePad`, `BossArenaPlate`)**:
    - If `hasTerrainFloor`: **skip creating these 5 whitebox floor slabs** (the painted Terrain slab IS the floor!). Keep all interactive/landmark objects (`Prop_DungeonWarpGate`, `WarpArrivalSign`, `Prompt_ReturnLobby`, `Prop_BossEntranceGate`, `BossGateStatus`, `BossInfoSign`, `Prompt_InspectBossGate`, `DungeonEntrancePad`, `BossEntranceGate`, `Barrier_*`, `Boss`).
    - If `not hasTerrainFloor`: create all 5 slabs using `EnvironmentRules.computeSlabCenterY(deckY, ...)`:
      - `FieldHuntSlab`: top `+0.04`, thickness `0.04`
      - `GuidePath`: top `+0.08`, thickness `0.04`
      - `BossArenaPlate`: top `+0.10`, thickness `0.04`
      - `WarpSafePad` & `BossEntrancePad`: top `+0.12`, thickness `0.04`
      *(Guaranteed zero Z-fighting between `GuidePath`, `WarpSafePad`, `BossEntrancePad`, `FieldHuntSlab`, and `BossArenaPlate`!)*

### 3.5 Client-Side Per-Floor Atmosphere Controller (`EnvironmentController.client.luau`)
Create `src/StarterPlayer/StarterPlayerScripts/Client/EnvironmentController.client.luau`:
- Connects to `RemoteNames.DungeonStateSync` (same payload `activeFloor: number?`) and `ClientSettingsStore.onChanged`.
- Ensures `Lighting:FindFirstChild("WildHunterAtmosphere")` (`Atmosphere`) and `Lighting:FindFirstChild("WildHunterSunRays")` (`SunRaysEffect`).
- Applies `EnvironmentRules.getAtmospherePreset(activeFloor)` on boot (`nil` -> `"Lobby"`) and whenever `biomeId` changes (using `TweenService:Create(..., TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), ...)` for smooth transitions).
- Honors `ClientSettingsStore.get().reducedVfx` by setting `sunRays.Enabled = not reducedVfx`.
- Cleans up connections on `script.Destroying`.

### 3.6 Studio Command Bar Flat Terrain Generator (`scripts/studio/generate_flat_terrain.luau`)
Create `scripts/studio/generate_flat_terrain.luau` with clear Korean/English comments at top so the developer can paste it directly into **Roblox Studio Command Bar**:
- Top config flags:
  - `local BUILD_LOBBY = true`
  - `local DUNGEON_FLOORS = { 1 }` *(change to `{ 1, 2, 3 }` or build 1..15 anytime)*
  - `local CLEAR_TARGET_BANDS = true` *(clears only the targeted `500×500` floor band before filling)*
  - `local APPLY_STYLIZED_COLORS = true` *(enables `Terrain.Decoration = true` and applies bright stylized `Grass`, `Ground`, `Rock`, `Mud`, `LeafyGrass` colors matching the reference look)*
- Uses `EnvironmentRules.computeTerrainSlabBox(originY, 500, 8)` (exact 4-stud alignment!) and `DungeonLayoutRules.computeFloorLayout(...)` / `LobbyLayoutRules.computeAllPlots(...)` from `ReplicatedStorage.Shared.Rules` (with literal fallbacks if run before Rojo connects):
  - **1F Lobby (`Y = 0`)**:
    1. Fills `500×8×500` flat `Grass` slab (`topY = 0`).
    2. Paints central circular `Ground` plaza (`radius = 44`), 12 radial `Ground` dirt paths (`width = 10`) leading from `(0, 0)` to each of the 12 plots (`radius = 130`), and `Ground` pads (`radius = 10`) around each Training Dummy (`radius = 102`) so 3D grass never clutters paths/dummies while lush `Grass` covers the lawns and Pen yards.
  - **Each floor in `DUNGEON_FLOORS` (`originY = -500 * floor`)**:
    1. Fills `500×8×500` flat slab using the floor's `preset.terrainMaterials.primary` (`topY = originY`).
    2. Paints `path` material along `GuidePath` (`width = 12`, `Z = 122..-42`), `WarpSafePad` circle (`(0, 140)`, radius `22`), and `BossEntrancePad` circle (`(0, -32)`, radius `18`).
    3. Paints `arena` material (`Rock` on B1F–B3F — zero 3D grass blades so boss telegraphs stay 100% crisp!) across the circular `BossArena` (`(0, -110)`, radius `64`).
- Prints a concise summary of generated floors (`Lobby (Y=0)`, `B1F (Y=-500)`, etc.).

## 4. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/EnvironmentRules.spec.luau`:
  - Verifies `DUNGEON_FLOOR_LAYERS` top offsets are strictly ascending with zero coplanar collisions (`deck < fieldHunt < guidePath < bossArena < safePad < telegraphBase < telegraphFill`) and `LOBBY_FLOOR_LAYERS.plazaTopOffset < LOBBY_FLOOR_LAYERS.plotGroundTopOffset`.
  - Verifies `computeSlabCenterY` accuracy and NaN/negative guards.
  - Verifies `computeTerrainSlabBox` aligns `topY`, `centerY`, `sizeX/Y/Z` strictly to 4-stud voxel multiples (`0 -> topY=0, centerY=-4`; `-500 -> topY=-500, centerY=-504`; non-multiple `-501 -> topY=-500`; NaN/negative fallbacks).
  - Verifies `hasAuthoredTerrainFloor` threshold (`3/5 -> true`, `2/5 -> false`, `0/0 -> false`, `NaN -> false`).
  - Verifies `resolveBiomeId` & `getAtmospherePreset` across `nil`, `0`, `1..15`, `99`, and ensures returned tables are defensive copies (mutating returned preset does not mutate subsequent calls).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content checks + all `lune` tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 5. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-050.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (no .xlsx/.txt, no WildHunter.csv, no default.project.json, no DungeonLayoutRules/LobbyLayoutRules/FieldMobDomain changes).
Keep scripts/studio/generate_flat_terrain.luau StyLua-clean and outside src/ so Rojo never syncs it as a runtime script.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 6. Result
- `Status`: `DONE`. `verify.ps1` PASS `475/475` (67 files), Antigravity review `REVIEWED`.
- Flat floor layers, 500×500 terrain detection, per-floor atmosphere presets, and `scripts/studio/generate_flat_terrain.luau` are in place.
